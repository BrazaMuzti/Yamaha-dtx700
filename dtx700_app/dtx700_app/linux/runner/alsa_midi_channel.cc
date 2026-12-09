#include "alsa_midi_channel.h"

#include <alsa/asoundlib.h>
#include <poll.h>

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

constexpr const char* kMethodChannelName = "dtx700_studio/midi";
constexpr const char* kEventChannelName = "dtx700_studio/midi_rx";
constexpr const char* kSeqClientName = "DTX700 Studio";

struct AlsaMidiState {
  FlMethodChannel* method_channel = nullptr;
  FlEventChannel* event_channel = nullptr;

  std::mutex state_mutex;
  std::mutex write_mutex;

  // Persistent ALSA Sequencer client & ports (visible in qpwgraph / PipeWire).
  snd_seq_t* seq_handle = nullptr;
  int seq_client_id = -1;
  int seq_in_port = -1;
  int seq_out_port = -1;

  // Active ALSA Sequencer subscriptions chosen via dropdown.
  int seq_subscribed_in_client = -1;
  int seq_subscribed_in_port = -1;
  int seq_subscribed_out_client = -1;
  int seq_subscribed_out_port = -1;

  // Optional ALSA RawMIDI handles (`hw:X,Y,Z`) when user selects RawMIDI.
  snd_rawmidi_t* raw_in_handle = nullptr;
  snd_rawmidi_t* raw_out_handle = nullptr;
  std::string connected_in_id;
  std::string connected_out_id;

  std::atomic<bool> seq_running{false};
  std::atomic<bool> raw_running{false};
  std::atomic<bool> listening{false};
  std::atomic<bool> disposed{false};
  std::thread seq_reader_thread;
  std::thread raw_reader_thread;
};

struct RxDispatchPayload {
  std::shared_ptr<AlsaMidiState> state;
  std::vector<uint8_t> bytes;
};

struct AlsaMidiHandle {
  std::shared_ptr<AlsaMidiState> state;
};

gboolean dispatch_rx_on_main_thread(gpointer user_data) {
  std::unique_ptr<RxDispatchPayload> payload(
      static_cast<RxDispatchPayload*>(user_data));
  auto state = payload->state;
  if (!state || state->disposed.load() || !state->listening.load() ||
      state->event_channel == nullptr || payload->bytes.empty()) {
    return G_SOURCE_REMOVE;
  }

  g_autoptr(FlValue) value = fl_value_new_uint8_list(
      payload->bytes.data(), payload->bytes.size());
  fl_event_channel_send(state->event_channel, value, nullptr, nullptr);
  return G_SOURCE_REMOVE;
}

void emit_rx_bytes(const std::shared_ptr<AlsaMidiState>& state,
                   const uint8_t* data,
                   size_t len) {
  if (!state || len == 0 || !state->listening.load() ||
      state->disposed.load()) {
    return;
  }
  auto* payload = new RxDispatchPayload();
  payload->state = state;
  payload->bytes.assign(data, data + len);
  g_idle_add(dispatch_rx_on_main_thread, payload);
}

// Parse `seq:<client>:<port>` into client & port integers.
bool parse_seq_port_id(const std::string& id, int* client_out, int* port_out) {
  if (id.compare(0, 4, "seq:") != 0) return false;
  int c = -1;
  int p = -1;
  if (std::sscanf(id.c_str() + 4, "%d:%d", &c, &p) != 2 || c < 0 || p < 0) {
    return false;
  }
  *client_out = c;
  *port_out = p;
  return true;
}

// Dedicated ALSA Sequencer RX thread: receives MIDI & SysEx from any port
// connected either via our app dropdown OR externally in qpwgraph / PipeWire.
void seq_reader_loop(std::shared_ptr<AlsaMidiState> state, snd_seq_t* seq) {
  int npfds = snd_seq_poll_descriptors_count(seq, POLLIN);
  if (npfds <= 0) return;

  std::vector<struct pollfd> pfds(static_cast<size_t>(npfds));
  snd_seq_poll_descriptors(seq, pfds.data(),
                           static_cast<unsigned int>(pfds.size()), POLLIN);

  snd_midi_event_t* decoder = nullptr;
  if (snd_midi_event_new(4096, &decoder) < 0) {
    decoder = nullptr;
  } else {
    snd_midi_event_no_status(decoder, 1);
  }

  uint8_t decode_buf[4096];
  while (state->seq_running.load() && !state->disposed.load()) {
    int ready = poll(pfds.data(), pfds.size(), 50);
    if (ready < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (ready == 0) continue;

    while (state->seq_running.load() && !state->disposed.load()) {
      snd_seq_event_t* ev = nullptr;
      int res = snd_seq_event_input(seq, &ev);
      if (res == -EAGAIN) {
        break;
      }
      if (res < 0 || ev == nullptr) {
        break;
      }

      if (ev->type == SND_SEQ_EVENT_SYSEX) {
        if (ev->data.ext.ptr != nullptr && ev->data.ext.len > 0) {
          emit_rx_bytes(state, static_cast<const uint8_t*>(ev->data.ext.ptr),
                        ev->data.ext.len);
        }
      } else if (decoder != nullptr) {
        snd_midi_event_reset_decode(decoder);
        long n = snd_midi_event_decode(decoder, decode_buf, sizeof(decode_buf),
                                       ev);
        if (n > 0) {
          emit_rx_bytes(state, decode_buf, static_cast<size_t>(n));
        }
      }
      snd_seq_free_event(ev);
    }
  }

  if (decoder != nullptr) {
    snd_midi_event_free(decoder);
  }
}

// Dedicated ALSA RawMIDI RX thread for `hw:X,Y,Z` connections.
void raw_reader_loop(std::shared_ptr<AlsaMidiState> state,
                     snd_rawmidi_t* input_handle) {
  int npfds = snd_rawmidi_poll_descriptors_count(input_handle);
  if (npfds <= 0) return;

  std::vector<struct pollfd> pfds(static_cast<size_t>(npfds));
  snd_rawmidi_poll_descriptors(input_handle, pfds.data(),
                               static_cast<unsigned int>(pfds.size()));

  uint8_t buffer[1024];
  while (state->raw_running.load() && !state->disposed.load()) {
    int ready = poll(pfds.data(), pfds.size(), 50);
    if (ready < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (ready == 0) continue;

    unsigned short revents = 0;
    if (snd_rawmidi_poll_descriptors_revents(
            input_handle, pfds.data(),
            static_cast<unsigned int>(pfds.size()), &revents) < 0) {
      break;
    }
    if (revents & (POLLERR | POLLHUP | POLLNVAL)) break;
    if (!(revents & POLLIN)) continue;

    while (state->raw_running.load() && !state->disposed.load()) {
      ssize_t n = snd_rawmidi_read(input_handle, buffer, sizeof(buffer));
      if (n > 0) {
        emit_rx_bytes(state, buffer, static_cast<size_t>(n));
      } else if (n == -EAGAIN) {
        break;
      } else if (n == -EINTR) {
        continue;
      } else {
        state->raw_running.store(false);
        break;
      }
    }
  }
}

void disconnect_in_locked(const std::shared_ptr<AlsaMidiState>& state) {
  if (state->seq_handle != nullptr && state->seq_in_port >= 0 &&
      state->seq_subscribed_in_client >= 0 &&
      state->seq_subscribed_in_port >= 0) {
    snd_seq_disconnect_from(state->seq_handle, state->seq_in_port,
                            state->seq_subscribed_in_client,
                            state->seq_subscribed_in_port);
  }
  state->seq_subscribed_in_client = -1;
  state->seq_subscribed_in_port = -1;

  state->raw_running.store(false);
  if (state->raw_reader_thread.joinable()) {
    state->raw_reader_thread.join();
  }
  if (state->raw_in_handle != nullptr) {
    snd_rawmidi_close(state->raw_in_handle);
    state->raw_in_handle = nullptr;
  }
  state->connected_in_id.clear();
}

void disconnect_out_locked(const std::shared_ptr<AlsaMidiState>& state) {
  if (state->seq_handle != nullptr && state->seq_out_port >= 0 &&
      state->seq_subscribed_out_client >= 0 &&
      state->seq_subscribed_out_port >= 0) {
    snd_seq_disconnect_to(state->seq_handle, state->seq_out_port,
                          state->seq_subscribed_out_client,
                          state->seq_subscribed_out_port);
  }
  state->seq_subscribed_out_client = -1;
  state->seq_subscribed_out_port = -1;

  {
    std::lock_guard<std::mutex> write_lock(state->write_mutex);
    if (state->raw_out_handle != nullptr) {
      snd_rawmidi_close(state->raw_out_handle);
      state->raw_out_handle = nullptr;
    }
  }
  state->connected_out_id.clear();
}

void init_sequencer(const std::shared_ptr<AlsaMidiState>& state) {
  snd_seq_t* seq = nullptr;
  if (snd_seq_open(&seq, "default", SND_SEQ_OPEN_DUPLEX, SND_SEQ_NONBLOCK) <
      0) {
    return;
  }
  snd_seq_set_client_name(seq, kSeqClientName);

  int in_port = snd_seq_create_simple_port(
      seq, "MIDI IN",
      SND_SEQ_PORT_CAP_WRITE | SND_SEQ_PORT_CAP_SUBS_WRITE,
      SND_SEQ_PORT_TYPE_MIDI_GENERIC | SND_SEQ_PORT_TYPE_APPLICATION);

  int out_port = snd_seq_create_simple_port(
      seq, "MIDI OUT",
      SND_SEQ_PORT_CAP_READ | SND_SEQ_PORT_CAP_SUBS_READ,
      SND_SEQ_PORT_TYPE_MIDI_GENERIC | SND_SEQ_PORT_TYPE_APPLICATION);

  if (in_port < 0 || out_port < 0) {
    snd_seq_close(seq);
    return;
  }

  state->seq_handle = seq;
  state->seq_client_id = snd_seq_client_id(seq);
  state->seq_in_port = in_port;
  state->seq_out_port = out_port;
  state->seq_running.store(true);
  state->seq_reader_thread = std::thread(seq_reader_loop, state, seq);
}

FlValue* list_all_linux_midi_ports(const std::shared_ptr<AlsaMidiState>& state) {
  FlValue* list = fl_value_new_list();

  // 1. ALSA Sequencer ports (visible in qpwgraph / PipeWire / aconnect).
  if (state->seq_handle != nullptr) {
    snd_seq_client_info_t* cinfo = nullptr;
    snd_seq_port_info_t* pinfo = nullptr;
    snd_seq_client_info_alloca(&cinfo);
    snd_seq_port_info_alloca(&pinfo);

    snd_seq_client_info_set_client(cinfo, -1);
    while (snd_seq_query_next_client(state->seq_handle, cinfo) >= 0) {
      int client = snd_seq_client_info_get_client(cinfo);
      // Skip ALSA kernel System client (0) and our own client.
      if (client == 0 || client == state->seq_client_id) continue;

      const char* cname = snd_seq_client_info_get_name(cinfo);
      std::string client_name = cname != nullptr ? cname : "MIDI Client";

      snd_seq_port_info_set_client(pinfo, client);
      snd_seq_port_info_set_port(pinfo, -1);
      while (snd_seq_query_next_port(state->seq_handle, pinfo) >= 0) {
        unsigned int caps = snd_seq_port_info_get_capability(pinfo);
        if ((caps & SND_SEQ_PORT_CAP_NO_EXPORT) != 0) continue;

        bool can_read =
            (caps & (SND_SEQ_PORT_CAP_READ | SND_SEQ_PORT_CAP_SUBS_READ)) ==
            (SND_SEQ_PORT_CAP_READ | SND_SEQ_PORT_CAP_SUBS_READ);
        bool can_write =
            (caps & (SND_SEQ_PORT_CAP_WRITE | SND_SEQ_PORT_CAP_SUBS_WRITE)) ==
            (SND_SEQ_PORT_CAP_WRITE | SND_SEQ_PORT_CAP_SUBS_WRITE);
        if (!can_read && !can_write) continue;

        int port = snd_seq_port_info_get_port(pinfo);
        const char* pname = snd_seq_port_info_get_name(pinfo);
        std::string port_name =
            (pname != nullptr && pname[0] != '\0') ? pname : client_name;

        std::string id =
            "seq:" + std::to_string(client) + ":" + std::to_string(port);

        FlValue* entry = fl_value_new_map();
        fl_value_set_string_take(entry, "id", fl_value_new_string(id.c_str()));
        fl_value_set_string_take(entry, "name",
                                 fl_value_new_string(port_name.c_str()));
        fl_value_set_string_take(entry, "backend",
                                 fl_value_new_string("ALSA Seq"));
        // From app's perspective:
        //   canInput  = port emits MIDI that our app can read (CAP_READ)
        //   canOutput = port accepts MIDI that our app can write (CAP_WRITE)
        fl_value_set_string_take(entry, "canInput",
                                 fl_value_new_bool(can_read));
        fl_value_set_string_take(entry, "canOutput",
                                 fl_value_new_bool(can_write));
        fl_value_append_take(list, entry);
      }
    }
  }

  // 2. ALSA RawMIDI ports (`hw:card,dev,sub`, matching `amidi -l`).
  int card = -1;
  while (snd_card_next(&card) >= 0 && card >= 0) {
    std::string ctl_name = "hw:" + std::to_string(card);
    snd_ctl_t* ctl = nullptr;
    if (snd_ctl_open(&ctl, ctl_name.c_str(), 0) < 0) continue;

    int device = -1;
    while (snd_ctl_rawmidi_next_device(ctl, &device) >= 0 && device >= 0) {
      snd_rawmidi_info_t* info = nullptr;
      snd_rawmidi_info_alloca(&info);
      snd_rawmidi_info_set_device(info, static_cast<unsigned int>(device));

      snd_rawmidi_info_set_stream(info, SND_RAWMIDI_STREAM_INPUT);
      int in_subs = 0;
      if (snd_ctl_rawmidi_info(ctl, info) >= 0) {
        in_subs =
            static_cast<int>(snd_rawmidi_info_get_subdevices_count(info));
      }

      snd_rawmidi_info_set_stream(info, SND_RAWMIDI_STREAM_OUTPUT);
      int out_subs = 0;
      if (snd_ctl_rawmidi_info(ctl, info) >= 0) {
        out_subs =
            static_cast<int>(snd_rawmidi_info_get_subdevices_count(info));
      }

      int total_subs = std::max(in_subs, out_subs);
      for (int sub = 0; sub < total_subs; ++sub) {
        bool has_in = sub < in_subs;
        bool has_out = sub < out_subs;

        snd_rawmidi_info_set_stream(
            info,
            has_out ? SND_RAWMIDI_STREAM_OUTPUT : SND_RAWMIDI_STREAM_INPUT);
        snd_rawmidi_info_set_subdevice(info, static_cast<unsigned int>(sub));
        if (snd_ctl_rawmidi_info(ctl, info) < 0) continue;

        const char* sub_name = snd_rawmidi_info_get_subdevice_name(info);
        const char* dev_name = snd_rawmidi_info_get_name(info);
        std::string display_name =
            (sub_name != nullptr && sub_name[0] != '\0')
                ? sub_name
                : (dev_name != nullptr ? dev_name : "RawMIDI Port");

        std::string hw_id = "hw:" + std::to_string(card) + "," +
                            std::to_string(device) + "," + std::to_string(sub);

        FlValue* entry = fl_value_new_map();
        fl_value_set_string_take(entry, "id",
                                 fl_value_new_string(hw_id.c_str()));
        fl_value_set_string_take(entry, "name",
                                 fl_value_new_string(display_name.c_str()));
        fl_value_set_string_take(entry, "backend",
                                 fl_value_new_string("RawMIDI"));
        fl_value_set_string_take(entry, "canInput", fl_value_new_bool(has_in));
        fl_value_set_string_take(entry, "canOutput",
                                 fl_value_new_bool(has_out));
        fl_value_append_take(list, entry);
      }
    }

    snd_ctl_close(ctl);
  }

  return list;
}

bool extract_id_arg(FlValue* args, std::string* id_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return false;
  }
  FlValue* id_val = fl_value_lookup_string(args, "id");
  if (id_val == nullptr || fl_value_get_type(id_val) != FL_VALUE_TYPE_STRING) {
    return false;
  }
  *id_out = fl_value_get_string(id_val);
  return !id_out->empty();
}

FlMethodResponse* connect_in_impl(const std::shared_ptr<AlsaMidiState>& state,
                                  const std::string& port_id) {
  std::lock_guard<std::mutex> lock(state->state_mutex);
  disconnect_in_locked(state);

  int client = -1;
  int port = -1;
  if (parse_seq_port_id(port_id, &client, &port)) {
    if (state->seq_handle == nullptr || state->seq_in_port < 0) {
      return FL_METHOD_RESPONSE(fl_method_error_response_new(
          "SEQ_UNAVAILABLE", "ALSA Sequencer is not initialized.", nullptr));
    }
    int err = snd_seq_connect_from(state->seq_handle, state->seq_in_port,
                                   client, port);
    if (err < 0) {
      std::string msg = "Unable to subscribe ALSA Sequencer IN " + port_id +
                        ": " + snd_strerror(err);
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("CONNECT_FAILED", msg.c_str(), nullptr));
    }
    state->seq_subscribed_in_client = client;
    state->seq_subscribed_in_port = port;
    state->connected_in_id = port_id;
  } else {
    snd_rawmidi_t* in_h = nullptr;
    int err = snd_rawmidi_open(&in_h, nullptr, port_id.c_str(),
                               SND_RAWMIDI_NONBLOCK);
    if (err < 0) {
      std::string msg = "Unable to open RawMIDI IN " + port_id + ": " +
                        snd_strerror(err);
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("CONNECT_FAILED", msg.c_str(), nullptr));
    }
    state->raw_in_handle = in_h;
    state->connected_in_id = port_id;
    state->raw_running.store(true);
    state->raw_reader_thread = std::thread(raw_reader_loop, state, in_h);
  }

  g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
}

FlMethodResponse* connect_out_impl(const std::shared_ptr<AlsaMidiState>& state,
                                   const std::string& port_id) {
  std::lock_guard<std::mutex> lock(state->state_mutex);
  disconnect_out_locked(state);

  int client = -1;
  int port = -1;
  if (parse_seq_port_id(port_id, &client, &port)) {
    if (state->seq_handle == nullptr || state->seq_out_port < 0) {
      return FL_METHOD_RESPONSE(fl_method_error_response_new(
          "SEQ_UNAVAILABLE", "ALSA Sequencer is not initialized.", nullptr));
    }
    int err = snd_seq_connect_to(state->seq_handle, state->seq_out_port, client,
                                 port);
    if (err < 0) {
      std::string msg = "Unable to subscribe ALSA Sequencer OUT " + port_id +
                        ": " + snd_strerror(err);
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("CONNECT_FAILED", msg.c_str(), nullptr));
    }
    state->seq_subscribed_out_client = client;
    state->seq_subscribed_out_port = port;
    state->connected_out_id = port_id;
  } else {
    snd_rawmidi_t* out_h = nullptr;
    int err = snd_rawmidi_open(nullptr, &out_h, port_id.c_str(),
                               SND_RAWMIDI_NONBLOCK);
    if (err < 0) {
      std::string msg = "Unable to open RawMIDI OUT " + port_id + ": " +
                        snd_strerror(err);
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("CONNECT_FAILED", msg.c_str(), nullptr));
    }
    {
      std::lock_guard<std::mutex> wlock(state->write_mutex);
      state->raw_out_handle = out_h;
    }
    state->connected_out_id = port_id;
  }

  g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
}

FlMethodResponse* send_via_rawmidi(snd_rawmidi_t* out_h,
                                   const uint8_t* data,
                                   size_t length) {
  size_t offset = 0;
  int retries = 0;
  constexpr int kMaxRetries = 500;
  while (offset < length) {
    ssize_t written = snd_rawmidi_write(out_h, data + offset, length - offset);
    if (written > 0) {
      offset += static_cast<size_t>(written);
      retries = 0;
    } else if (written == -EAGAIN) {
      if (++retries > kMaxRetries) {
        return FL_METHOD_RESPONSE(fl_method_error_response_new(
            "WRITE_TIMEOUT", "Timed out writing MIDI data to RawMIDI port.",
            nullptr));
      }
      std::this_thread::sleep_for(std::chrono::milliseconds(2));
    } else if (written == -EINTR) {
      continue;
    } else {
      std::string msg = std::string("ALSA RawMIDI write error: ") +
                        snd_strerror(static_cast<int>(written));
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("WRITE_FAILED", msg.c_str(), nullptr));
    }
  }
  snd_rawmidi_drain(out_h);
  return nullptr;
}

FlMethodResponse* send_via_sequencer(snd_seq_t* seq,
                                     int out_port,
                                     const uint8_t* data,
                                     size_t length) {
  if (length == 0) return nullptr;

  if (data[0] == 0xF0) {
    // SysEx packet: send as variable-length ALSA Sequencer event.
    snd_seq_event_t ev;
    snd_seq_ev_clear(&ev);
    snd_seq_ev_set_source(&ev, out_port);
    snd_seq_ev_set_subs(&ev);
    snd_seq_ev_set_direct(&ev);
    snd_seq_ev_set_sysex(&ev, static_cast<unsigned int>(length),
                         const_cast<uint8_t*>(data));
    int err = snd_seq_event_output_direct(seq, &ev);
    if (err < 0) {
      std::string msg = std::string("ALSA Sequencer SysEx error: ") +
                        snd_strerror(err);
      return FL_METHOD_RESPONSE(
          fl_method_error_response_new("WRITE_FAILED", msg.c_str(), nullptr));
    }
    snd_seq_drain_output(seq);
    return nullptr;
  }

  // Standard channel / real-time MIDI bytes (Note-On, Note-Off, CC, PC).
  snd_midi_event_t* encoder = nullptr;
  if (snd_midi_event_new(length + 16, &encoder) < 0) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "WRITE_FAILED", "Unable to allocate ALSA MIDI encoder.", nullptr));
  }
  snd_midi_event_no_status(encoder, 1);

  size_t offset = 0;
  while (offset < length) {
    snd_seq_event_t ev;
    snd_seq_ev_clear(&ev);
    long consumed = snd_midi_event_encode(
        encoder, data + offset, static_cast<long>(length - offset), &ev);
    if (consumed <= 0) break;
    offset += static_cast<size_t>(consumed);

    if (ev.type != SND_SEQ_EVENT_NONE) {
      snd_seq_ev_set_source(&ev, out_port);
      snd_seq_ev_set_subs(&ev);
      snd_seq_ev_set_direct(&ev);
      snd_seq_event_output_direct(seq, &ev);
    }
  }
  snd_seq_drain_output(seq);
  snd_midi_event_free(encoder);
  return nullptr;
}

FlMethodResponse* handle_send(const std::shared_ptr<AlsaMidiState>& state,
                              FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "INVALID_ARGS", "Missing MIDI bytes.", nullptr));
  }
  FlValue* bytes_val = fl_value_lookup_string(args, "bytes");
  if (bytes_val == nullptr ||
      fl_value_get_type(bytes_val) != FL_VALUE_TYPE_UINT8_LIST) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "INVALID_ARGS", "MIDI payload must be a byte list.", nullptr));
  }

  const uint8_t* data = fl_value_get_uint8_list(bytes_val);
  size_t length = fl_value_get_length(bytes_val);

  std::lock_guard<std::mutex> write_lock(state->write_mutex);
  if (state->raw_out_handle != nullptr) {
    FlMethodResponse* err = send_via_rawmidi(state->raw_out_handle, data, length);
    if (err != nullptr) return err;
  } else if (state->seq_handle != nullptr && state->seq_out_port >= 0) {
    FlMethodResponse* err =
        send_via_sequencer(state->seq_handle, state->seq_out_port, data, length);
    if (err != nullptr) return err;
  } else {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "NOT_CONNECTED", "No hardware MIDI output port is available.",
        nullptr));
  }

  g_autoptr(FlValue) result = fl_value_new_bool(TRUE);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

void method_call_cb(FlMethodChannel* /*channel*/,
                    FlMethodCall* method_call,
                    gpointer user_data) {
  auto* handle = static_cast<AlsaMidiHandle*>(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;
  if (std::strcmp(method, "listPorts") == 0) {
    g_autoptr(FlValue) ports = list_all_linux_midi_ports(handle->state);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(ports));
  } else if (std::strcmp(method, "connectIn") == 0) {
    std::string id;
    if (!extract_id_arg(args, &id)) {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "INVALID_ARGS", "Missing MIDI IN port id.", nullptr));
    } else {
      response = connect_in_impl(handle->state, id);
    }
  } else if (std::strcmp(method, "connectOut") == 0) {
    std::string id;
    if (!extract_id_arg(args, &id)) {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "INVALID_ARGS", "Missing MIDI OUT port id.", nullptr));
    } else {
      response = connect_out_impl(handle->state, id);
    }
  } else if (std::strcmp(method, "connect") == 0) {
    // Duplex helper: connect both IN and OUT to the same port id.
    std::string id;
    if (!extract_id_arg(args, &id)) {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "INVALID_ARGS", "Missing MIDI port id.", nullptr));
    } else {
      g_autoptr(FlMethodResponse) out_res = connect_out_impl(handle->state, id);
      g_autoptr(FlMethodResponse) in_res = connect_in_impl(handle->state, id);
      if (FL_IS_METHOD_ERROR_RESPONSE(out_res) &&
          FL_IS_METHOD_ERROR_RESPONSE(in_res)) {
        response = FL_METHOD_RESPONSE(g_object_ref(out_res));
      } else {
        g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
        response = FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
      }
    }
  } else if (std::strcmp(method, "disconnectIn") == 0) {
    {
      std::lock_guard<std::mutex> lock(handle->state->state_mutex);
      disconnect_in_locked(handle->state);
    }
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
  } else if (std::strcmp(method, "disconnectOut") == 0) {
    {
      std::lock_guard<std::mutex> lock(handle->state->state_mutex);
      disconnect_out_locked(handle->state);
    }
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
  } else if (std::strcmp(method, "disconnect") == 0) {
    {
      std::lock_guard<std::mutex> lock(handle->state->state_mutex);
      disconnect_in_locked(handle->state);
      disconnect_out_locked(handle->state);
    }
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(ok));
  } else if (std::strcmp(method, "send") == 0) {
    response = handle_send(handle->state, args);
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}

FlMethodErrorResponse* event_listen_cb(FlEventChannel* /*channel*/,
                                       FlValue* /*args*/,
                                       gpointer user_data) {
  auto* handle = static_cast<AlsaMidiHandle*>(user_data);
  handle->state->listening.store(true);
  return nullptr;
}

FlMethodErrorResponse* event_cancel_cb(FlEventChannel* /*channel*/,
                                       FlValue* /*args*/,
                                       gpointer user_data) {
  auto* handle = static_cast<AlsaMidiHandle*>(user_data);
  handle->state->listening.store(false);
  return nullptr;
}

}  // namespace

void* alsa_midi_channel_register(FlBinaryMessenger* messenger) {
  auto* handle = new AlsaMidiHandle();
  handle->state = std::make_shared<AlsaMidiState>();

  // Open persistent ALSA Sequencer client immediately so `DTX700 Studio`
  // shows up right away in qpwgraph / PipeWire patchbay.
  init_sequencer(handle->state);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();

  handle->state->method_channel = fl_method_channel_new(
      messenger, kMethodChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(handle->state->method_channel,
                                            method_call_cb, handle, nullptr);

  handle->state->event_channel = fl_event_channel_new(
      messenger, kEventChannelName, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(handle->state->event_channel,
                                       event_listen_cb, event_cancel_cb,
                                       handle, nullptr);

  return handle;
}

void alsa_midi_channel_dispose(void* raw_handle) {
  if (raw_handle == nullptr) return;
  auto* handle = static_cast<AlsaMidiHandle*>(raw_handle);
  auto state = handle->state;
  if (state) {
    state->disposed.store(true);
    state->listening.store(false);
    {
      std::lock_guard<std::mutex> lock(state->state_mutex);
      disconnect_in_locked(state);
      disconnect_out_locked(state);
    }
    state->seq_running.store(false);
    if (state->seq_reader_thread.joinable()) {
      state->seq_reader_thread.join();
    }
    {
      std::lock_guard<std::mutex> wlock(state->write_mutex);
      if (state->seq_handle != nullptr) {
        snd_seq_close(state->seq_handle);
        state->seq_handle = nullptr;
      }
    }
    if (state->method_channel != nullptr) {
      fl_method_channel_set_method_call_handler(state->method_channel, nullptr,
                                                nullptr, nullptr);
      g_clear_object(&state->method_channel);
    }
    if (state->event_channel != nullptr) {
      fl_event_channel_set_stream_handlers(state->event_channel, nullptr,
                                           nullptr, nullptr, nullptr);
      g_clear_object(&state->event_channel);
    }
  }
  delete handle;
}
