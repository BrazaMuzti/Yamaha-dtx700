#include "winmm_midi_channel.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <cstdio>
#include <cstring>
#include <map>
#include <utility>

namespace {

constexpr const char* kMethodChannelName = "dtx700_studio/midi";
constexpr const char* kEventChannelName = "dtx700_studio/midi_rx";

std::string WideToUtf8(const wchar_t* wstr) {
  if (!wstr || wstr[0] == L'\0') return "";
  const int needed = WideCharToMultiByte(CP_UTF8, 0, wstr, -1, nullptr, 0,
                                         nullptr, nullptr);
  if (needed <= 1) return "";
  std::string out(static_cast<size_t>(needed - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wstr, -1, out.data(), needed, nullptr,
                      nullptr);
  return out;
}

std::string FormatMmError(MMRESULT rc, bool is_input) {
  wchar_t wbuf[256] = {};
  if (is_input) {
    midiInGetErrorTextW(rc, wbuf, 256);
  } else {
    midiOutGetErrorTextW(rc, wbuf, 256);
  }
  const std::string text = WideToUtf8(wbuf);
  if (!text.empty()) return text;
  char fallback[64];
  std::snprintf(fallback, sizeof(fallback), "WinMM error code %u",
                static_cast<unsigned int>(rc));
  return std::string(fallback);
}

size_t ShortMessageLength(uint8_t status) {
  if (status >= 0xF8) return 1;  // Real-time
  if (status >= 0xF0) {
    switch (status) {
      case 0xF1:
      case 0xF3:
        return 2;
      case 0xF2:
        return 3;
      case 0xF6:
        return 1;
      default:
        return 0;
    }
  }
  const uint8_t high = status & 0xF0;
  if (high == 0xC0 || high == 0xD0) return 2;
  if (high >= 0x80 && high <= 0xE0) return 3;
  return 0;
}

}  // namespace

WinmmMidiChannel::WinmmMidiChannel(flutter::BinaryMessenger* messenger,
                                   HWND hwnd)
    : hwnd_(hwnd) {
  for (auto& buf : sysex_buffers_) {
    buf.data.resize(kSysExBufferSize);
  }

  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kMethodChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  method_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          messenger, kEventChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto stream_handler = std::make_unique<
      flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue*,
             std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                 events)
          -> std::unique_ptr<
              flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_ = std::move(events);
        return nullptr;
      },
      [this](const flutter::EncodableValue*)
          -> std::unique_ptr<
              flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_.reset();
        return nullptr;
      });
  event_channel_->SetStreamHandler(std::move(stream_handler));
}

WinmmMidiChannel::~WinmmMidiChannel() {
  DisconnectIn();
  DisconnectOut();
  {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    event_sink_.reset();
  }
}

void WinmmMidiChannel::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "listPorts") {
    result->Success(flutter::EncodableValue(ListPorts()));
    return;
  }

  if (method == "disconnectIn") {
    DisconnectIn();
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "disconnectOut") {
    DisconnectOut();
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "disconnect") {
    DisconnectIn();
    DisconnectOut();
    result->Success(flutter::EncodableValue(true));
    return;
  }

  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (method == "connectIn" || method == "connectOut" || method == "connect") {
    if (!args) {
      result->Error("INVALID_ARGS", "Missing MIDI port arguments.");
      return;
    }
    const auto id_it = args->find(flutter::EncodableValue("id"));
    if (id_it == args->end()) {
      result->Error("INVALID_ARGS", "Missing MIDI port id.");
      return;
    }
    const auto* id_str = std::get_if<std::string>(&id_it->second);
    if (!id_str || id_str->empty()) {
      result->Error("INVALID_ARGS", "Empty MIDI port id.");
      return;
    }

    int in_idx = -1;
    int out_idx = -1;
    if (!ParsePortId(*id_str, &in_idx, &out_idx)) {
      result->Error("INVALID_ARGS", "Invalid WinMM port id: " + *id_str);
      return;
    }

    std::string err;
    const bool want_in = (method == "connectIn" || method == "connect");
    const bool want_out = (method == "connectOut" || method == "connect");

    if (want_in) {
      if (in_idx < 0) {
        if (method == "connectIn") {
          result->Error("UNSUPPORTED", "Selected port has no MIDI IN endpoint.");
          return;
        }
      } else if (!ConnectIn(in_idx, &err)) {
        result->Error("CONNECT_FAILED", err);
        return;
      }
    }

    if (want_out) {
      if (out_idx < 0) {
        if (method == "connectOut") {
          result->Error("UNSUPPORTED",
                        "Selected port has no MIDI OUT endpoint.");
          return;
        }
      } else if (!ConnectOut(out_idx, &err)) {
        if (method == "connect") DisconnectIn();
        result->Error("CONNECT_FAILED", err);
        return;
      }
    }

    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "send") {
    if (!args) {
      result->Error("INVALID_ARGS", "Missing MIDI bytes.");
      return;
    }
    const auto bytes_it = args->find(flutter::EncodableValue("bytes"));
    if (bytes_it == args->end()) {
      result->Error("INVALID_ARGS", "Missing MIDI bytes.");
      return;
    }
    const auto* data = std::get_if<std::vector<uint8_t>>(&bytes_it->second);
    if (!data) {
      result->Error("INVALID_ARGS", "MIDI bytes must be Uint8List.");
      return;
    }
    std::string err;
    if (!SendBytes(*data, &err)) {
      result->Error("WRITE_FAILED", err);
      return;
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

flutter::EncodableList WinmmMidiChannel::ListPorts() {
  struct PairedPort {
    std::string name;
    int in_idx = -1;
    int out_idx = -1;
  };

  std::vector<PairedPort> entries;
  std::map<std::string, size_t> by_name;

  const UINT in_count = midiInGetNumDevs();
  for (UINT i = 0; i < in_count; ++i) {
    MIDIINCAPSW caps{};
    if (midiInGetDevCapsW(i, &caps, sizeof(caps)) != MMSYSERR_NOERROR) {
      continue;
    }
    std::string name = WideToUtf8(caps.szPname);
    if (name.empty()) {
      name = "Windows MIDI IN #" + std::to_string(i);
    }
    auto it = by_name.find(name);
    if (it == by_name.end()) {
      by_name[name] = entries.size();
      entries.push_back(PairedPort{name, static_cast<int>(i), -1});
    } else if (entries[it->second].in_idx < 0) {
      entries[it->second].in_idx = static_cast<int>(i);
    } else {
      entries.push_back(PairedPort{name, static_cast<int>(i), -1});
    }
  }

  const UINT out_count = midiOutGetNumDevs();
  for (UINT i = 0; i < out_count; ++i) {
    MIDIOUTCAPSW caps{};
    if (midiOutGetDevCapsW(i, &caps, sizeof(caps)) != MMSYSERR_NOERROR) {
      continue;
    }
    std::string name = WideToUtf8(caps.szPname);
    if (name.empty()) {
      name = "Windows MIDI OUT #" + std::to_string(i);
    }
    auto it = by_name.find(name);
    if (it != by_name.end() && entries[it->second].out_idx < 0) {
      entries[it->second].out_idx = static_cast<int>(i);
    } else {
      entries.push_back(PairedPort{name, -1, static_cast<int>(i)});
    }
  }

  flutter::EncodableList list;
  for (const auto& entry : entries) {
    char id_buf[64];
    std::snprintf(id_buf, sizeof(id_buf), "winmm:in=%d:out=%d", entry.in_idx,
                  entry.out_idx);
    flutter::EncodableMap map;
    map[flutter::EncodableValue("id")] =
        flutter::EncodableValue(std::string(id_buf));
    map[flutter::EncodableValue("name")] = flutter::EncodableValue(entry.name);
    map[flutter::EncodableValue("backend")] =
        flutter::EncodableValue(std::string("Windows WinMM"));
    map[flutter::EncodableValue("canInput")] =
        flutter::EncodableValue(entry.in_idx >= 0);
    map[flutter::EncodableValue("canOutput")] =
        flutter::EncodableValue(entry.out_idx >= 0);
    list.push_back(flutter::EncodableValue(map));
  }
  return list;
}

bool WinmmMidiChannel::ParsePortId(const std::string& port_id, int* out_in_idx,
                                   int* out_out_idx) const {
  int in_val = -1;
  int out_val = -1;
  if (std::sscanf(port_id.c_str(), "winmm:in=%d:out=%d", &in_val, &out_val) ==
      2) {
    *out_in_idx = in_val;
    *out_out_idx = out_val;
    return true;
  }
  return false;
}

bool WinmmMidiChannel::ConnectIn(int in_idx, std::string* error_out) {
  DisconnectIn();
  std::lock_guard<std::mutex> lock(io_mutex_);

  closing_in_.store(false);
  HMIDIIN handle = nullptr;
  const MMRESULT rc = midiInOpen(
      &handle, static_cast<UINT>(in_idx),
      reinterpret_cast<DWORD_PTR>(&WinmmMidiChannel::MidiInProc),
      reinterpret_cast<DWORD_PTR>(this), CALLBACK_FUNCTION);
  if (rc != MMSYSERR_NOERROR) {
    if (error_out) {
      *error_out = "midiInOpen failed: " + FormatMmError(rc, true);
    }
    return false;
  }

  midi_in_ = handle;
  for (auto& buf : sysex_buffers_) {
    std::memset(&buf.header, 0, sizeof(MIDIHDR));
    buf.header.lpData = reinterpret_cast<LPSTR>(buf.data.data());
    buf.header.dwBufferLength = static_cast<DWORD>(buf.data.size());
    buf.header.dwFlags = 0;
    if (midiInPrepareHeader(midi_in_, &buf.header, sizeof(MIDIHDR)) ==
        MMSYSERR_NOERROR) {
      buf.prepared = true;
      midiInAddBuffer(midi_in_, &buf.header, sizeof(MIDIHDR));
    }
  }

  const MMRESULT start_rc = midiInStart(midi_in_);
  if (start_rc != MMSYSERR_NOERROR) {
    if (error_out) {
      *error_out = "midiInStart failed: " + FormatMmError(start_rc, true);
    }
    closing_in_.store(true);
    midiInReset(midi_in_);
    for (auto& buf : sysex_buffers_) {
      if (buf.prepared) {
        midiInUnprepareHeader(midi_in_, &buf.header, sizeof(MIDIHDR));
        buf.prepared = false;
      }
    }
    midiInClose(midi_in_);
    midi_in_ = nullptr;
    return false;
  }

  return true;
}

bool WinmmMidiChannel::ConnectOut(int out_idx, std::string* error_out) {
  DisconnectOut();
  std::lock_guard<std::mutex> lock(io_mutex_);

  HMIDIOUT handle = nullptr;
  const MMRESULT rc =
      midiOutOpen(&handle, static_cast<UINT>(out_idx), 0, 0, CALLBACK_NULL);
  if (rc != MMSYSERR_NOERROR) {
    if (error_out) {
      *error_out = "midiOutOpen failed: " + FormatMmError(rc, false);
    }
    return false;
  }

  midi_out_ = handle;
  return true;
}

void WinmmMidiChannel::DisconnectIn() {
  std::lock_guard<std::mutex> lock(io_mutex_);
  if (!midi_in_) return;
  closing_in_.store(true);
  midiInStop(midi_in_);
  midiInReset(midi_in_);
  for (auto& buf : sysex_buffers_) {
    if (buf.prepared) {
      midiInUnprepareHeader(midi_in_, &buf.header, sizeof(MIDIHDR));
      buf.prepared = false;
    }
  }
  midiInClose(midi_in_);
  midi_in_ = nullptr;
}

void WinmmMidiChannel::DisconnectOut() {
  std::lock_guard<std::mutex> lock(io_mutex_);
  if (!midi_out_) return;
  midiOutReset(midi_out_);
  midiOutClose(midi_out_);
  midi_out_ = nullptr;
}

bool WinmmMidiChannel::SendBytes(const std::vector<uint8_t>& bytes,
                                 std::string* error_out) {
  if (bytes.empty()) return true;
  std::lock_guard<std::mutex> lock(io_mutex_);
  if (!midi_out_) {
    if (error_out) *error_out = "No Windows MIDI OUT port is connected.";
    return false;
  }

  // Fast path for short channel / real-time MIDI messages (<= 3 bytes, non-SysEx)
  if (bytes.size() <= 3 && bytes[0] != 0xF0) {
    DWORD packed = static_cast<DWORD>(bytes[0]);
    if (bytes.size() > 1) packed |= (static_cast<DWORD>(bytes[1]) << 8);
    if (bytes.size() > 2) packed |= (static_cast<DWORD>(bytes[2]) << 16);
    const MMRESULT rc = midiOutShortMsg(midi_out_, packed);
    if (rc != MMSYSERR_NOERROR) {
      if (error_out) {
        *error_out = "midiOutShortMsg failed: " + FormatMmError(rc, false);
      }
      return false;
    }
    return true;
  }

  // Long SysEx / Bulk Dump transmission via prepared MIDIHDR
  std::vector<uint8_t> mutable_copy = bytes;
  MIDIHDR hdr{};
  hdr.lpData = reinterpret_cast<LPSTR>(mutable_copy.data());
  hdr.dwBufferLength = static_cast<DWORD>(mutable_copy.size());
  hdr.dwFlags = 0;

  MMRESULT rc = midiOutPrepareHeader(midi_out_, &hdr, sizeof(MIDIHDR));
  if (rc != MMSYSERR_NOERROR) {
    if (error_out) {
      *error_out = "midiOutPrepareHeader failed: " + FormatMmError(rc, false);
    }
    return false;
  }

  rc = midiOutLongMsg(midi_out_, &hdr, sizeof(MIDIHDR));
  if (rc != MMSYSERR_NOERROR) {
    midiOutUnprepareHeader(midi_out_, &hdr, sizeof(MIDIHDR));
    if (error_out) {
      *error_out = "midiOutLongMsg failed: " + FormatMmError(rc, false);
    }
    return false;
  }

  // Wait briefly for driver to finish sending the SysEx buffer
  for (int wait_ms = 0; wait_ms < 2000 && (hdr.dwFlags & MHDR_DONE) == 0;
       wait_ms += 2) {
    Sleep(2);
  }
  midiOutUnprepareHeader(midi_out_, &hdr, sizeof(MIDIHDR));
  return true;
}

void WinmmMidiChannel::EnqueueIncoming(std::vector<uint8_t> packet) {
  if (packet.empty()) return;
  {
    std::lock_guard<std::mutex> lock(rx_mutex_);
    rx_queue_.push_back(std::move(packet));
  }
  if (hwnd_) {
    PostMessage(hwnd_, kMidiRxMessage, 0, 0);
  }
}

void WinmmMidiChannel::DrainIncomingEvents() {
  std::vector<std::vector<uint8_t>> batch;
  {
    std::lock_guard<std::mutex> lock(rx_mutex_);
    batch.swap(rx_queue_);
  }
  if (batch.empty()) return;

  std::lock_guard<std::mutex> sink_lock(sink_mutex_);
  if (!event_sink_) return;
  for (const auto& pkt : batch) {
    event_sink_->Success(flutter::EncodableValue(pkt));
  }
}

void CALLBACK WinmmMidiChannel::MidiInProc(HMIDIIN hMidiIn, UINT wMsg,
                                           DWORD_PTR dwInstance,
                                           DWORD_PTR dwParam1,
                                           DWORD_PTR /*dwParam2*/) {
  auto* self = reinterpret_cast<WinmmMidiChannel*>(dwInstance);
  if (!self) return;

  if (wMsg == MIM_DATA) {
    const uint8_t b0 = static_cast<uint8_t>(dwParam1 & 0xFF);
    const uint8_t b1 = static_cast<uint8_t>((dwParam1 >> 8) & 0xFF);
    const uint8_t b2 = static_cast<uint8_t>((dwParam1 >> 16) & 0xFF);
    const size_t len = ShortMessageLength(b0);
    if (len == 1) {
      self->EnqueueIncoming(std::vector<uint8_t>{b0});
    } else if (len == 2) {
      self->EnqueueIncoming(std::vector<uint8_t>{b0, b1});
    } else if (len == 3) {
      self->EnqueueIncoming(std::vector<uint8_t>{b0, b1, b2});
    }
    return;
  }

  if (wMsg == MIM_LONGDATA) {
    auto* hdr = reinterpret_cast<MIDIHDR*>(dwParam1);
    if (!hdr) return;
    if (!self->closing_in_.load()) {
      if (hdr->dwBytesRecorded > 0 && hdr->lpData) {
        const auto* raw = reinterpret_cast<const uint8_t*>(hdr->lpData);
        std::vector<uint8_t> packet(raw, raw + hdr->dwBytesRecorded);
        self->EnqueueIncoming(std::move(packet));
      }
      hdr->dwBytesRecorded = 0;
      midiInAddBuffer(hMidiIn, hdr, sizeof(MIDIHDR));
    }
  }
}
