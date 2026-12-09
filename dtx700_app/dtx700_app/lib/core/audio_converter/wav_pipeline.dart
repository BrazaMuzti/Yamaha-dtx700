// WAV import pipeline for user-samples (DTX700 Studio & Touch).
//
// Pipeline: decode RIFF/WAVE → mono → trim (-60 dB RMS + hysteresis)
// → peak-normalize (-0.3 dBFS) → cubic Hermite resample to 44.1 kHz
// → TPDF dither on 16-bit quantize.

import 'dart:math' as math;
import 'dart:typed_data';

const double kTrimThresholdDb = -60.0;
const double kTrimHysteresisDb = 3.0;
const double kNormalizeCeilingDb = -0.3;
const int kTargetSampleRate = 44100;

class WavData {
  WavData(this.samples, this.sampleRate, this.channels);

  /// Interleaved samples, normalized to [-1.0, 1.0].
  final Float32List samples;
  final int sampleRate;
  final int channels;

  int get frameCount => channels > 0 ? samples.length ~/ channels : 0;

  WavData toMono() {
    if (channels == 1) return this;
    final mono = Float32List(frameCount);
    for (var f = 0; f < frameCount; f++) {
      var acc = 0.0;
      for (var c = 0; c < channels; c++) {
        acc += samples[f * channels + c];
      }
      mono[f] = acc / channels;
    }
    return WavData(mono, sampleRate, 1);
  }
}

class WavDecodeException implements Exception {
  WavDecodeException(this.message);
  final String message;
  @override
  String toString() => 'WavDecodeException: $message';
}

/// Decode a RIFF/WAVE file body (16/24/32-bit PCM int, 32-bit float).
WavData decodeWav(Uint8List bytes) {
  if (bytes.length < 44) throw WavDecodeException('file too short');

  final bd = ByteData.sublistView(bytes);
  if (bytes[0] != 0x52 || bytes[1] != 0x49) {
    throw WavDecodeException('missing RIFF');
  }
  var pos = 12; // skip RIFF header + WAVE tag
  int? fmtOff;
  Uint8List? dataChunk;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    final body = pos + 8;
    if (id == 'fmt ') {
      fmtOff = body;
    } else if (id == 'data') {
      dataChunk = Uint8List.sublistView(
          bytes, body, math.min(body + size, bytes.length));
    }
    pos = body + size + (size & 1); // chunks are word-aligned
  }
  if (fmtOff == null || dataChunk == null) {
    throw WavDecodeException('missing fmt or data chunk');
  }
  final audioFormat = bd.getUint16(fmtOff, Endian.little);
  if (audioFormat != 1 && audioFormat != 3 && audioFormat != 0xFFFE) {
    throw WavDecodeException('unsupported format tag $audioFormat');
  }
  final channels = bd.getUint16(fmtOff + 2, Endian.little);
  final sampleRate = bd.getUint32(fmtOff + 4, Endian.little);
  final bitsPerSample = bd.getUint16(fmtOff + 14, Endian.little);
  if (channels < 1 || channels > 8) {
    throw WavDecodeException('unsupported channel count $channels');
  }
  final bytesPerSample = bitsPerSample ~/ 8;
  if (bytesPerSample == 0 || dataChunk.length % bytesPerSample != 0) {
    throw WavDecodeException('misaligned data chunk');
  }
  final sampleCount = dataChunk.length ~/ bytesPerSample;
  final out = Float32List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    final o = i * bytesPerSample;
    switch (bitsPerSample) {
      case 16:
        out[i] = bd.getInt16(o, Endian.little) / 32768.0;
        break;
      case 24:
        final v =
            dataChunk[o] | (dataChunk[o + 1] << 8) | (dataChunk[o + 2] << 16);
        out[i] = ((v << 8).toSigned(32)) / 2147483648.0;
        break;
      case 32:
        out[i] = audioFormat == 3
            ? bd.getFloat32(o, Endian.little)
            : bd.getInt32(o, Endian.little) / 2147483648.0;
        break;
      case 8:
        out[i] = (dataChunk[o] - 128) / 128.0; // unsigned
        break;
      default:
        throw WavDecodeException('unsupported bit depth $bitsPerSample');
    }
  }
  return WavData(out, sampleRate, channels);
}

/// Trim silence at both ends using a sliding RMS window at
/// [kTrimThresholdDb] with [kTrimHysteresisDb] hysteresis, then
/// peak-normalize to [kNormalizeCeilingDb]. Window = 5 ms.
WavData trimAndNormalize(WavData wav) {
  final s = wav.samples;
  final n = s.length;
  if (n == 0) return wav;
  final win = math.max(1, (wav.sampleRate * 0.005).round());
  final hystLin =
      math.pow(10.0, (kTrimThresholdDb + kTrimHysteresisDb) / 20.0).toDouble();

  // Forward pass: first window whose RMS clears the hysteresis gate.
  var start = 0;
  var runSum = 0.0;
  for (var i = 0; i < n; i++) {
    runSum += s[i] * s[i];
    if (i >= win) runSum -= s[i - win] * s[i - win];
    if (i >= win - 1) {
      if (math.sqrt(runSum / win) > hystLin) {
        start = math.max(0, i - win);
        break;
      }
    }
  }

  // Backward pass.
  var end = n;
  runSum = 0.0;
  for (var i = n - 1; i >= 0; i--) {
    runSum += s[i] * s[i];
    final back = n - 1 - i;
    if (back >= win) runSum -= s[i + win] * s[i + win];
    if (back >= win - 1) {
      if (math.sqrt(runSum / win) > hystLin) {
        end = math.min(n, i + win + 1);
        break;
      }
    }
  }
  if (end <= start) {
    return WavData(Float32List(0), wav.sampleRate, wav.channels);
  }

  final trimmed = Float32List.fromList(s.sublist(start, end));
  var peak = 0.0;
  for (final v in trimmed) {
    final a = v.abs();
    if (a > peak) peak = a;
  }
  if (peak > 0) {
    final gain = math.pow(10.0, kNormalizeCeilingDb / 20.0) / peak;
    for (var i = 0; i < trimmed.length; i++) {
      trimmed[i] *= gain;
    }
  }
  return WavData(trimmed, wav.sampleRate, wav.channels);
}

/// Cubic Hermite resampler (4-point, Catmull-Rom tangents).
Float32List resample(Float32List input, int fromRate, int toRate) {
  if (fromRate == toRate || input.isEmpty) return input;
  final ratio = fromRate / toRate;
  final outLen = (input.length / ratio).floor();
  final out = Float32List(outLen);
  for (var i = 0; i < outLen; i++) {
    final srcPos = i * ratio;
    final i1 = srcPos.floor();
    final t = srcPos - i1;
    final p0 = input[math.max(0, i1 - 1)];
    final p1 = input[i1.clamp(0, input.length - 1)];
    final p2 = input[(i1 + 1).clamp(0, input.length - 1)];
    final p3 = input[(i1 + 2).clamp(0, input.length - 1)];
    final a = -0.5 * p0 + 1.5 * p1 - 1.5 * p2 + 0.5 * p3;
    final b = p0 - 2.5 * p1 + 2.0 * p2 - 0.5 * p3;
    final c = -0.5 * p0 + 0.5 * p2;
    out[i] = ((a * t + b) * t + c) * t + p1;
  }
  return out;
}

/// TPDF dither + quantize to 16-bit PCM.
Int16List quantize16(Float32List input, {int seed = 0x1D7B}) {
  var rng = seed;
  final out = Int16List(input.length);
  for (var i = 0; i < input.length; i++) {
    rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF;
    final r1 = (rng / 0x7FFFFFFF) * 2.0 - 1.0;
    rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF;
    final r2 = (rng / 0x7FFFFFFF) * 2.0 - 1.0;
    final dither = (r1 + r2) * 0.5; // TPDF, ~1 LSB total
    var v = input[i] * 32767.0 + dither;
    v = v.clamp(-32768.0, 32767.0);
    out[i] = v.roundToDouble().toInt();
  }
  return out;
}

/// Full import pipeline: decode → mono → trim+normalize → resample.
WavData importPipeline(Uint8List wavBytes) {
  final wav = decodeWav(wavBytes).toMono();
  final trimmed = trimAndNormalize(wav);
  final resampled =
      resample(trimmed.samples, trimmed.sampleRate, kTargetSampleRate);
  return WavData(resampled, kTargetSampleRate, 1);
}

