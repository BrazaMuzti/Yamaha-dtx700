#ifndef RUNNER_WINMM_MIDI_CHANNEL_H_
#define RUNNER_WINMM_MIDI_CHANNEL_H_

#include <windows.h>
#include <mmsystem.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/method_channel.h>

#include <array>
#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// Native Windows WinMM MIDI IN/OUT & SysEx Bulk Dump bridge for Yamaha DTX700.
// Separates HMIDIIN and HMIDIOUT handles completely so bidirectional ports
// (such as "YAMAHA DTX700-1") never suffer duplicate-handle conflicts.
class WinmmMidiChannel {
 public:
  static constexpr UINT kMidiRxMessage = WM_APP + 0x70;
  static constexpr size_t kSysExBufferCount = 8;
  static constexpr size_t kSysExBufferSize = 8192;

  WinmmMidiChannel(flutter::BinaryMessenger* messenger, HWND hwnd);
  ~WinmmMidiChannel();

  WinmmMidiChannel(const WinmmMidiChannel&) = delete;
  WinmmMidiChannel& operator=(const WinmmMidiChannel&) = delete;

  // Must be called on the UI thread when FlutterWindow receives kMidiRxMessage.
  void DrainIncomingEvents();

 private:
  struct SysExBuffer {
    MIDIHDR header{};
    std::vector<uint8_t> data;
    bool prepared = false;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableList ListPorts();
  bool ParsePortId(const std::string& port_id, int* out_in_idx,
                   int* out_out_idx) const;

  bool ConnectIn(int in_idx, std::string* error_out);
  bool ConnectOut(int out_idx, std::string* error_out);
  void DisconnectIn();
  void DisconnectOut();
  bool SendBytes(const std::vector<uint8_t>& bytes, std::string* error_out);

  void EnqueueIncoming(std::vector<uint8_t> packet);

  static void CALLBACK MidiInProc(HMIDIIN hMidiIn, UINT wMsg,
                                  DWORD_PTR dwInstance, DWORD_PTR dwParam1,
                                  DWORD_PTR dwParam2);

  HWND hwnd_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      method_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>>
      event_channel_;

  std::mutex sink_mutex_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;

  std::mutex rx_mutex_;
  std::vector<std::vector<uint8_t>> rx_queue_;

  std::mutex io_mutex_;
  HMIDIIN midi_in_ = nullptr;
  HMIDIOUT midi_out_ = nullptr;
  std::atomic<bool> closing_in_{false};
  std::array<SysExBuffer, kSysExBufferCount> sysex_buffers_;
};

#endif  // RUNNER_WINMM_MIDI_CHANNEL_H_
