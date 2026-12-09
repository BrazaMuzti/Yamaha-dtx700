// RIFF/WAVE writer (16-bit PCM, mono) for Yamaha DTX-700 user sample exports.

import 'dart:typed_data';

/// Encode 16-bit PCM samples into a canonical 44-byte-header RIFF/WAVE file.
Uint8List encodeWav16(Int16List samples, int sampleRate, {int channels = 1}) {
  final dataBytes = samples.length * 2;
  final out = BytesBuilder(copy: false);

  void u32(int v) => out.add(<int>[
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ]);
  void u16(int v) => out.add(<int>[v & 0xFF, (v >> 8) & 0xFF]);
  void ascii(String s) => out.add(s.codeUnits);

  final byteRate = sampleRate * channels * 2;
  final blockAlign = channels * 2;

  ascii('RIFF');
  u32(36 + dataBytes);
  ascii('WAVE');
  ascii('fmt ');
  u32(16);
  u16(1); // PCM
  u16(channels);
  u32(sampleRate);
  u32(byteRate);
  u16(blockAlign);
  u16(16);
  ascii('data');
  u32(dataBytes);
  for (final s in samples) {
    out.add(<int>[s & 0xFF, (s >> 8) & 0xFF]);
  }
  return out.toBytes();
}
