// Native Linux Low-Latency Polyphonic WAV Sampler Engine (ALSA / PipeWire PCM)
// ---------------------------------------------------------------------------
// MethodChannel("dtx700_studio/sampler"):
//   - listDevices  -> enumerates ALSA/PipeWire playback outputs (default, pipewire, plughw:N,0)
//   - configure    -> opens PCM stream with chosen deviceId, sampleRate (44100/48000), bufferSize (64..1024)
//   - loadSample   -> decodes 16-bit / 24-bit PCM / 32-bit Float WAV (Mono/Stereo) into RAM cache
//   - unloadSample -> removes sample from RAM cache
//   - triggerVoice -> spawns polyphonic voice (up to 64 overlapping), respecting Mute Groups (4ms fade-out)
//   - stopGroup    -> chokes active voices in a Mute Group (Hi-Hat / Cymbal Choke)
//   - stopAll      -> immediate panic stop of all voices
//   - setMaster    -> adjusts Master Volume (0.0..1.5) & Soft-Knee tanh Limiter toggle

#include "alsa_sampler_channel.h"

#include <alsa/asoundlib.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

namespace {

constexpr int kMaxPolyphony = 64;
constexpr double kPi = 3.14159265358979323846;

struct SampleBuffer {
  // Always stored as stereo interleaved float32 (L, R, L, R...) at original rate.
  std::vector<float> stereo_samples;
  int sample_rate = 48000;
  size_t frame_count = 0;
};

struct ActiveVoice {
  std::shared_ptr<SampleBuffer> sample;
  double frame_pos = 0.0;
  double rate_ratio = 1.0;
  float gain_l = 1.0f;
  float gain_r = 1.0f;
  int mute_group = 0;
  bool fading_out = false;
  int fade_frames_left = 0;
  int fade_frames_total = 192;
};

uint16_t read_u16_le(const uint8_t* p) {
  return static_cast<uint16_t>(p[0] | (static_cast<uint16_t>(p[1]) << 8));
}

uint32_t read_u32_le(const uint8_t* p) {
  return static_cast<uint32_t>(p[0]) |
         (static_cast<uint32_t>(p[1]) << 8) |
         (static_cast<uint32_t>(p[2]) << 16) |
         (static_cast<uint32_t>(p[3]) << 24);
}

int16_t read_i16_le(const uint8_t* p) {
  return static_cast<int16_t>(read_u16_le(p));
}

int32_t read_i24_le(const uint8_t* p) {
  int32_t v = static_cast<int32_t>(p[0]) |
              (static_cast<int32_t>(p[1]) << 8) |
              (static_cast<int32_t>(p[2]) << 16);
  if (v & 0x800000) v |= ~0xFFFFFF;
  return v;
}

std::shared_ptr<SampleBuffer> decode_wav_file(const std::string& path) {
  std::ifstream ifs(path, std::ios::binary | std::ios::ate);
  if (!ifs.is_open()) return nullptr;
  const std::streamsize size = ifs.tellg();
  if (size < 44) return nullptr;
  ifs.seekg(0, std::ios::beg);
  std::vector<uint8_t> raw(static_cast<size_t>(size));
  if (!ifs.read(reinterpret_cast<char*>(raw.data()), size)) return nullptr;

  if (std::memcmp(raw.data(), "RIFF", 4) != 0 ||
      std::memcmp(raw.data() + 8, "WAVE", 4) != 0) {
    return nullptr;
  }

  uint16_t audio_format = 1;
  uint16_t channels = 1;
  uint32_t sample_rate = 44100;
  uint16_t bits_per_sample = 16;
  size_t data_offset = 0;
  size_t data_size = 0;

  size_t off = 12;
  while (off + 8 <= raw.size()) {
    const uint32_t chunk_sz = read_u32_le(raw.data() + off + 4);
    const size_t body = off + 8;
    if (body > raw.size()) break;

    if (std::memcmp(raw.data() + off, "fmt ", 4) == 0 && body + 16 <= raw.size()) {
      audio_format = read_u16_le(raw.data() + body);
      channels = read_u16_le(raw.data() + body + 2);
      if (channels < 1) channels = 1;
      if (channels > 2) channels = 2;
      sample_rate = read_u32_le(raw.data() + body + 4);
      bits_per_sample = read_u16_le(raw.data() + body + 14);
      if (audio_format == 0xFFFE && body + 26 <= raw.size()) {
        audio_format = read_u16_le(raw.data() + body + 24);
      }
    } else if (std::memcmp(raw.data() + off, "data", 4) == 0) {
      data_offset = body;
      data_size = std::min<size_t>(chunk_sz, raw.size() - body);
      break;
    }

    off = body + chunk_sz + (chunk_sz & 1U);
  }

  if (data_offset == 0 || data_size == 0) return nullptr;
  if (audio_format != 1 && audio_format != 3) return nullptr;
  const size_t bytes_per_sample = bits_per_sample / 8;
  if (bytes_per_sample == 0) return nullptr;

  const size_t bytes_per_frame = bytes_per_sample * channels;
  const size_t frame_count = data_size / bytes_per_frame;
  if (frame_count == 0) return nullptr;

  auto buf = std::make_shared<SampleBuffer>();
  buf->sample_rate = static_cast<int>(sample_rate > 0 ? sample_rate : 44100);
  buf->frame_count = frame_count;
  buf->stereo_samples.resize(frame_count * 2);

  const uint8_t* ptr = raw.data() + data_offset;
  auto read_norm = [&](size_t sample_idx) -> float {
    const uint8_t* p = ptr + sample_idx * bytes_per_sample;
    if (audio_format == 1 && bits_per_sample == 16) {
      return static_cast<float>(read_i16_le(p)) / 32768.0f;
    } else if (audio_format == 1 && bits_per_sample == 24) {
      return static_cast<float>(read_i24_le(p)) / 8388608.0f;
    } else if (audio_format == 1 && bits_per_sample == 8) {
      return (static_cast<float>(p[0]) - 128.0f) / 128.0f;
    } else if (audio_format == 3 && bits_per_sample == 32) {
      float f = 0.0f;
      std::memcpy(&f, p, 4);
      return std::max(-1.0f, std::min(1.0f, f));
    } else if (audio_format == 1 && bits_per_sample == 32) {
      const int32_t v = static_cast<int32_t>(read_u32_le(p));
      return static_cast<float>(v) / 2147483648.0f;
    }
    return 0.0f;
  };

  for (size_t f = 0; f < frame_count; ++f) {
    if (channels == 1) {
      const float m = read_norm(f);
      buf->stereo_samples[f * 2] = m;
      buf->stereo_samples[f * 2 + 1] = m;
    } else {
      buf->stereo_samples[f * 2] = read_norm(f * 2);
      buf->stereo_samples[f * 2 + 1] = read_norm(f * 2 + 1);
    }
  }
  return buf;
}

inline float soft_limit(float x, bool enabled) {
  if (!enabled) {
    return std::max(-1.0f, std::min(1.0f, x));
  }
  constexpr float kThresh = 0.85f;
  const float a = std::fabs(x);
  if (a <= kThresh) return x;
  const float excess = (a - kThresh) / (1.0f - kThresh);
  const float limited = kThresh + (1.0f - kThresh) * 0.96f * std::tanh(excess);
  return x >= 0.0f ? limited : -limited;
}

class AlsaSamplerEngine {
 public:
  AlsaSamplerEngine() = default;
  ~AlsaSamplerEngine() { StopThread(); }

  FlMethodChannel* channel = nullptr;

  bool Configure(const std::string& device_id, int sample_rate, int buffer_frames) {
    StopThread();
    device_id_ = device_id.empty() ? "default" : device_id;
    sample_rate_ = (sample_rate == 44100 || sample_rate == 48000) ? sample_rate : 48000;
    buffer_frames_ = std::max(64, std::min(2048, buffer_frames));

    snd_pcm_t* pcm = nullptr;
    if (snd_pcm_open(&pcm, device_id_.c_str(), SND_PCM_STREAM_PLAYBACK, 0) < 0) {
      // Fall back to "default" ALSA/PipeWire sink if specific hw device is busy
      if (device_id_ != "default") {
        if (snd_pcm_open(&pcm, "default", SND_PCM_STREAM_PLAYBACK, 0) < 0) {
          return false;
        }
      } else {
        return false;
      }
    }

    snd_pcm_hw_params_t* hw = nullptr;
    snd_pcm_hw_params_alloca(&hw);
    if (snd_pcm_hw_params_any(pcm, hw) < 0 ||
        snd_pcm_hw_params_set_access(pcm, hw, SND_PCM_ACCESS_RW_INTERLEAVED) < 0 ||
        snd_pcm_hw_params_set_format(pcm, hw, SND_PCM_FORMAT_S16_LE) < 0 ||
        snd_pcm_hw_params_set_channels(pcm, hw, 2) < 0) {
      snd_pcm_close(pcm);
      return false;
    }

    unsigned int rate = static_cast<unsigned int>(sample_rate_);
    snd_pcm_hw_params_set_rate_near(pcm, hw, &rate, nullptr);
    sample_rate_ = static_cast<int>(rate);

    snd_pcm_uframes_t period = static_cast<snd_pcm_uframes_t>(buffer_frames_);
    snd_pcm_hw_params_set_period_size_near(pcm, hw, &period, nullptr);
    snd_pcm_uframes_t buf_sz = period * 2;
    snd_pcm_hw_params_set_buffer_size_near(pcm, hw, &buf_sz);

    if (snd_pcm_hw_params(pcm, hw) < 0) {
      snd_pcm_close(pcm);
      return false;
    }

    pcm_ = pcm;
    period_frames_ = static_cast<int>(period > 0 ? period : buffer_frames_);
    running_.store(true);
    audio_thread_ = std::thread(&AlsaSamplerEngine::AudioLoop, this);
    return true;
  }

  bool LoadSample(const std::string& slot_key, const std::string& file_path) {
    auto decoded = decode_wav_file(file_path);
    if (!decoded) return false;
    std::lock_guard<std::mutex> lock(samples_mutex_);
    samples_[slot_key] = decoded;
    return true;
  }

  void UnloadSample(const std::string& slot_key) {
    std::lock_guard<std::mutex> lock(samples_mutex_);
    samples_.erase(slot_key);
  }

  void TriggerVoice(const std::string& slot_key, float gain, float pan, int mute_group) {
    std::shared_ptr<SampleBuffer> sample;
    {
      std::lock_guard<std::mutex> lock(samples_mutex_);
      auto it = samples_.find(slot_key);
      if (it == samples_.end()) return;
      sample = it->second;
    }
    if (!sample || sample->frame_count == 0) return;

    // Lazy-open default ALSA/PipeWire stream if user triggers before explicit configure
    if (!running_.load()) {
      Configure(device_id_, sample_rate_, buffer_frames_);
    }

    const double clamped_pan = std::max(-1.0, std::min(1.0, static_cast<double>(pan)));
    const double angle = (clamped_pan + 1.0) * kPi * 0.25;
    ActiveVoice v;
    v.sample = sample;
    v.frame_pos = 0.0;
    v.rate_ratio = static_cast<double>(sample->sample_rate) /
                   static_cast<double>(std::max(8000, sample_rate_));
    v.gain_l = gain * static_cast<float>(std::cos(angle));
    v.gain_r = gain * static_cast<float>(std::sin(angle));
    v.mute_group = mute_group;
    v.fade_frames_total = std::max(64, sample_rate_ / 250);  // ~4ms click-free fade-out

    std::lock_guard<std::mutex> lock(voices_mutex_);
    if (mute_group > 0) {
      for (auto& existing : voices_) {
        if (existing.mute_group == mute_group && !existing.fading_out) {
          existing.fading_out = true;
          existing.fade_frames_left = existing.fade_frames_total;
        }
      }
    }
    if (static_cast<int>(voices_.size()) >= kMaxPolyphony) {
      voices_.erase(voices_.begin());
    }
    voices_.push_back(std::move(v));
  }

  void StopGroup(int mute_group) {
    if (mute_group <= 0) return;
    std::lock_guard<std::mutex> lock(voices_mutex_);
    for (auto& existing : voices_) {
      if (existing.mute_group == mute_group && !existing.fading_out) {
        existing.fading_out = true;
        existing.fade_frames_left = existing.fade_frames_total;
      }
    }
  }

  void StopAll() {
    std::lock_guard<std::mutex> lock(voices_mutex_);
    voices_.clear();
  }

  void SetMaster(float volume, bool limiter_enabled) {
    master_volume_.store(std::max(0.0f, std::min(1.5f, volume)));
    limiter_enabled_.store(limiter_enabled);
  }

  FlValue* ListDevices() {
    FlValue* list = fl_value_new_list();

    auto append_device = [&](const std::string& id, const std::string& name,
                             const std::string& backend) {
      FlValue* m = fl_value_new_map();
      fl_value_set_string_take(m, "id", fl_value_new_string(id.c_str()));
      fl_value_set_string_take(m, "name", fl_value_new_string(name.c_str()));
      fl_value_set_string_take(m, "backend", fl_value_new_string(backend.c_str()));
      fl_value_append_take(list, m);
    };

    append_device("default", "System Default (PipeWire / ALSA)", "ALSA/PipeWire");
    append_device("pipewire", "PipeWire Low-Latency Audio", "PipeWire");

    int card = -1;
    while (snd_card_next(&card) >= 0 && card >= 0) {
      char ctl_name[32];
      std::snprintf(ctl_name, sizeof(ctl_name), "hw:%d", card);
      snd_ctl_t* ctl = nullptr;
      if (snd_ctl_open(&ctl, ctl_name, 0) < 0) continue;

      snd_ctl_card_info_t* info = nullptr;
      snd_ctl_card_info_alloca(&info);
      std::string card_name = ctl_name;
      if (snd_ctl_card_info(ctl, info) >= 0) {
        const char* nm = snd_ctl_card_info_get_name(info);
        if (nm != nullptr && nm[0] != '\0') card_name = nm;
      }

      int dev = -1;
      while (snd_ctl_pcm_next_device(ctl, &dev) >= 0 && dev >= 0) {
        snd_pcm_info_t* pcminfo = nullptr;
        snd_pcm_info_alloca(&pcminfo);
        snd_pcm_info_set_device(pcminfo, dev);
        snd_pcm_info_set_subdevice(pcminfo, 0);
        snd_pcm_info_set_stream(pcminfo, SND_PCM_STREAM_PLAYBACK);
        if (snd_ctl_pcm_info(ctl, pcminfo) < 0) continue;

        const char* pcm_name = snd_pcm_info_get_name(pcminfo);
        char dev_id[48];
        std::snprintf(dev_id, sizeof(dev_id), "plughw:%d,%d", card, dev);
        std::string label = card_name;
        if (pcm_name != nullptr && pcm_name[0] != '\0') {
          label += " — ";
          label += pcm_name;
        }
        append_device(dev_id, label, "ALSA Direct");
      }
      snd_ctl_close(ctl);
    }

    return list;
  }

 private:
  void StopThread() {
    running_.store(false);
    if (audio_thread_.joinable()) {
      audio_thread_.join();
    }
    if (pcm_ != nullptr) {
      snd_pcm_drop(pcm_);
      snd_pcm_close(pcm_);
      pcm_ = nullptr;
    }
  }

  void AudioLoop() {
    const int nframes = std::max(64, period_frames_);
    std::vector<float> mix(static_cast<size_t>(nframes) * 2, 0.0f);
    std::vector<int16_t> out(static_cast<size_t>(nframes) * 2, 0);

    while (running_.load() && pcm_ != nullptr) {
      std::fill(mix.begin(), mix.end(), 0.0f);
      const float master = master_volume_.load();
      const bool use_limiter = limiter_enabled_.load();

      {
        std::lock_guard<std::mutex> lock(voices_mutex_);
        for (auto it = voices_.begin(); it != voices_.end();) {
          ActiveVoice& v = *it;
          const SampleBuffer& sb = *v.sample;
          const size_t max_frame = sb.frame_count;
          bool done = false;

          for (int f = 0; f < nframes; ++f) {
            const size_t idx0 = static_cast<size_t>(v.frame_pos);
            if (idx0 >= max_frame) {
              done = true;
              break;
            }
            const size_t idx1 = std::min(idx0 + 1, max_frame - 1);
            const float frac = static_cast<float>(v.frame_pos - static_cast<double>(idx0));
            const float sL = sb.stereo_samples[idx0 * 2] * (1.0f - frac) +
                             sb.stereo_samples[idx1 * 2] * frac;
            const float sR = sb.stereo_samples[idx0 * 2 + 1] * (1.0f - frac) +
                             sb.stereo_samples[idx1 * 2 + 1] * frac;

            float env = 1.0f;
            if (v.fading_out) {
              if (v.fade_frames_left <= 0) {
                done = true;
                break;
              }
              env = static_cast<float>(v.fade_frames_left) /
                    static_cast<float>(v.fade_frames_total);
              v.fade_frames_left--;
            }

            mix[static_cast<size_t>(f) * 2] += sL * v.gain_l * env;
            mix[static_cast<size_t>(f) * 2 + 1] += sR * v.gain_r * env;
            v.frame_pos += v.rate_ratio;
          }

          if (done || static_cast<size_t>(v.frame_pos) >= max_frame) {
            it = voices_.erase(it);
          } else {
            ++it;
          }
        }
      }

      for (size_t i = 0; i < mix.size(); ++i) {
        const float s = soft_limit(mix[i] * master, use_limiter);
        const int scaled = static_cast<int>(std::lrint(s * 32767.0f));
        out[i] = static_cast<int16_t>(std::max(-32768, std::min(32767, scaled)));
      }

      const snd_pcm_sframes_t written = snd_pcm_writei(pcm_, out.data(), nframes);
      if (written < 0) {
        snd_pcm_recover(pcm_, static_cast<int>(written), 1);
      }
    }
  }

  snd_pcm_t* pcm_ = nullptr;
  std::string device_id_ = "default";
  int sample_rate_ = 48000;
  int buffer_frames_ = 128;
  int period_frames_ = 128;
  std::atomic<bool> running_{false};
  std::atomic<float> master_volume_{1.0f};
  std::atomic<bool> limiter_enabled_{true};
  std::thread audio_thread_;

  std::mutex samples_mutex_;
  std::unordered_map<std::string, std::shared_ptr<SampleBuffer>> samples_;

  std::mutex voices_mutex_;
  std::vector<ActiveVoice> voices_;
};

std::string get_string_arg(FlValue* args, const char* key, const char* fallback = "") {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* v = fl_value_lookup_string(args, key);
  if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
    return fl_value_get_string(v);
  }
  return fallback;
}

int get_int_arg(FlValue* args, const char* key, int fallback = 0) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* v = fl_value_lookup_string(args, key);
  if (v == nullptr) return fallback;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
    return static_cast<int>(fl_value_get_int(v));
  }
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) {
    return static_cast<int>(fl_value_get_float(v));
  }
  return fallback;
}

double get_double_arg(FlValue* args, const char* key, double fallback = 0.0) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* v = fl_value_lookup_string(args, key);
  if (v == nullptr) return fallback;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) {
    return fl_value_get_float(v);
  }
  if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
    return static_cast<double>(fl_value_get_int(v));
  }
  return fallback;
}

bool get_bool_arg(FlValue* args, const char* key, bool fallback = false) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* v = fl_value_lookup_string(args, key);
  if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL) {
    return fl_value_get_bool(v);
  }
  return fallback;
}

void method_call_cb(FlMethodChannel* channel,
                    FlMethodCall* method_call,
                    gpointer user_data) {
  (void)channel;
  auto* engine = static_cast<AlsaSamplerEngine*>(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;

  if (std::strcmp(method, "listDevices") == 0) {
    g_autoptr(FlValue) devs = engine->ListDevices();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(devs));
  } else if (std::strcmp(method, "configure") == 0) {
    const std::string dev = get_string_arg(args, "deviceId", "default");
    const int rate = get_int_arg(args, "sampleRate", 48000);
    const int buf = get_int_arg(args, "bufferSize", 128);
    const bool ok = engine->Configure(dev, rate, buf);
    g_autoptr(FlValue) res = fl_value_new_bool(ok);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(res));
  } else if (std::strcmp(method, "loadSample") == 0) {
    const std::string key = get_string_arg(args, "slotKey");
    const std::string path = get_string_arg(args, "filePath");
    const bool ok = engine->LoadSample(key, path);
    g_autoptr(FlValue) res = fl_value_new_bool(ok);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(res));
  } else if (std::strcmp(method, "unloadSample") == 0) {
    engine->UnloadSample(get_string_arg(args, "slotKey"));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "triggerVoice") == 0) {
    const std::string key = get_string_arg(args, "slotKey");
    const float gain = static_cast<float>(get_double_arg(args, "gain", 1.0));
    const float pan = static_cast<float>(get_double_arg(args, "pan", 0.0));
    const int group = get_int_arg(args, "muteGroup", 0);
    engine->TriggerVoice(key, gain, pan, group);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "stopGroup") == 0) {
    engine->StopGroup(get_int_arg(args, "muteGroup", 0));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "stopAll") == 0) {
    engine->StopAll();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "setMaster") == 0) {
    const float mv = static_cast<float>(get_double_arg(args, "masterVolume", 1.0));
    const bool lim = get_bool_arg(args, "limiterEnabled", true);
    engine->SetMaster(mv, lim);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}

}  // namespace

void* alsa_sampler_channel_register(FlBinaryMessenger* messenger) {
  auto* engine = new AlsaSamplerEngine();
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  engine->channel = fl_method_channel_new(
      messenger, "dtx700_studio/sampler", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      engine->channel, method_call_cb, engine, nullptr);
  return engine;
}

void alsa_sampler_channel_dispose(void* handle) {
  if (handle == nullptr) return;
  auto* engine = static_cast<AlsaSamplerEngine*>(handle);
  if (engine->channel != nullptr) {
    fl_method_channel_set_method_call_handler(
        engine->channel, nullptr, nullptr, nullptr);
    g_object_unref(engine->channel);
    engine->channel = nullptr;
  }
  delete engine;
}
