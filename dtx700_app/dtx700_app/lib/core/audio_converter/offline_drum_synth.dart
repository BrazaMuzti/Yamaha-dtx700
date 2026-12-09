// Lightweight Offline Drum & Metronome PCM Synthesizer with 5-Band EQ DSP.
//
// Ensures that when previewing pads or metronome offline (without hardware
// audio monitoring), each Yamaha DTX700 voice category (Kick, Snare1/2, Tom1/2,
// Cymbal, Hi-Hat, Latin/Asia/AfAr/Orch/ElPc/EFX/Melody, User Wave) produces a
// distinct synthesized drum timbre — never the same snare sample for all pads —
// and applies tuning, muffling, and local 5-band parametric EQ DSP filtering
// without sending any unwanted MIDI messages.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Simple biquad EQ band specification for local offline audio preview DSP.
class SynthEqBandSpec {
  const SynthEqBandSpec({
    required this.freq,
    required this.gainDb,
    required this.q,
    this.isLowShelf = false,
    this.isHighShelf = false,
  });

  final double freq;
  final double gainDb;
  final double q;
  final bool isLowShelf;
  final bool isHighShelf;
}

/// Offline synthesizer & local preview player (zero external dependencies).
class OfflineDrumSynth {
  OfflineDrumSynth({this.enabled = true});

  static const int sampleRate = 22050;
  bool enabled;
  String? _cachedPlayerCmd;
  bool _checkedPlayer = false;
  int _tempCounter = 0;

  // Monophonic Single-Active Preview tracking (instant auto-stop on switch)
  Process? _activePreviewProcess;
  String? _activePreviewId;
  int _previewGeneration = 0;

  String? get activePreviewId => _activePreviewId;
  bool get isPreviewPlaying => _activePreviewId != null;

  /// Stop any currently playing audition preview process immediately.
  void stopActivePreview() {
    _previewGeneration++;
    _activePreviewId = null;
    final proc = _activePreviewProcess;
    _activePreviewProcess = null;
    if (proc != null) {
      try {
        proc.kill(ProcessSignal.sigkill);
      } catch (_) {
        try {
          proc.kill();
        } catch (_) {}
      }
    }
  }

  /// Synthesize a distinct 16-bit mono PCM drum hit matching Yamaha DTX700
  /// [voiceCategory] (`0..14`), [voiceNumber], [velocity] (`1..127`),
  /// [tuningSemitones] (`-24..+24`), [muffling] (`0..127`), and optional
  /// 5-band [eqBands] DSP filter.
  Int16List synthesizePadHit({
    required int voiceCategory,
    required int voiceNumber,
    required int velocity,
    double tuningSemitones = 0.0,
    int muffling = 0,
    List<SynthEqBandSpec> eqBands = const <SynthEqBandSpec>[],
  }) {
    final velGain = (velocity.clamp(1, 127) / 127.0).clamp(0.08, 1.0);
    final pitchRatio = math.pow(2.0, tuningSemitones / 12.0).toDouble();
    final variant = (voiceNumber % 17) / 17.0;
    final muffFactor = (1.0 - (muffling.clamp(0, 127) / 160.0)).clamp(0.18, 1.0);

    final durationSec = switch (voiceCategory) {
      0 => 0.45, // Kick (full low-end tail)
      1 || 2 => 0.38, // Snare1 / Snare2
      3 || 4 => 0.52, // Tom1 / Tom2
      5 => 1.15, // Cymbal (full shimmer sustain)
      6 => (voiceNumber % 3 == 0 ? 0.72 : 0.14), // Hi-Hat (open vs closed)
      13 => 0.75, // Melody
      _ => 0.42, // Percussion / EFX / User Wave
    };

    final n = (sampleRate * durationSec).round();
    final buf = Float64List(n);
    final rng = math.Random(voiceCategory * 1009 + voiceNumber * 37);

    var phase = 0.0;
    var phase2 = 0.0;
    var lpState = 0.0;

    for (var i = 0; i < n; i++) {
      final t = i / sampleRate;
      double sample = 0.0;

      switch (voiceCategory) {
        case 0: // Kick: deep sub-bass pitch sweep + click beater transient
          final startF = (145.0 + variant * 35.0) * pitchRatio;
          final endF = (44.0 + variant * 14.0) * pitchRatio;
          final f = endF + (startF - endF) * math.exp(-t * 36.0);
          phase += 2 * math.pi * f / sampleRate;
          final env = math.exp(-t * (10.5 / muffFactor));
          final click = (t < 0.006 ? (rng.nextDouble() * 2 - 1) * 0.35 : 0.0);
          sample = (math.sin(phase) * 0.92 + click) * env;
        case 1: // Snare1: crisp acoustic body + bright snare wires
        case 2: // Snare2: tighter/higher piccolo or electronic snare
          final bodyF =
              (voiceCategory == 1 ? 185.0 : 230.0) * (0.9 + variant * 0.25) * pitchRatio;
          phase += 2 * math.pi * bodyF / sampleRate;
          final bodyEnv = math.exp(-t * 20.0);
          final noiseEnv = math.exp(-t * (13.0 / muffFactor));
          final noise = (rng.nextDouble() * 2 - 1);
          sample = math.sin(phase) * bodyEnv * 0.55 + noise * noiseEnv * 0.65;
        case 3: // Tom1: high/mid resonant tom
        case 4: // Tom2: low/floor tom
          final baseF = (voiceCategory == 3 ? 165.0 : 95.0) *
              (0.85 + variant * 0.35) *
              pitchRatio;
          final f = baseF * (1.0 + 0.38 * math.exp(-t * 24.0));
          phase += 2 * math.pi * f / sampleRate;
          final env = math.exp(-t * (8.5 / muffFactor));
          sample = math.sin(phase) * env * 0.9;
        case 5: // Cymbal (Crash / Ride): shimmering inharmonic metallic partials + air
          final f1 = (320.0 + variant * 80.0) * pitchRatio;
          final f2 = f1 * 1.483;
          phase += 2 * math.pi * f1 / sampleRate;
          phase2 += 2 * math.pi * f2 / sampleRate;
          final noise = (rng.nextDouble() * 2 - 1);
          final metal = (math.sin(phase) * math.sin(phase2)) * 0.45 + noise * 0.55;
          final env = math.exp(-t * (4.8 / muffFactor));
          sample = metal * env * 0.72;
        case 6: // Hi-Hat: tight high-frequency metallic noise
          final f1 = (540.0 + variant * 120.0) * pitchRatio;
          phase += 2 * math.pi * f1 / sampleRate;
          final noise = (rng.nextDouble() * 2 - 1);
          final env = math.exp(-t * (durationSec > 0.15 ? 9.0 : 38.0));
          sample = (noise * 0.78 + math.sin(phase * 3.1) * 0.22) * env * 0.7;
        case 7: // LatinPerc (Conga / Bongo / Cowbell)
        case 8: // AsiaPerc (Kendang / Gong / Taiko)
        case 9: // AfrcArbcPerc (Djembe / Darbuka)
          final baseF = (voiceCategory == 8 ? 140.0 : 260.0) *
              (0.75 + variant * 0.6) *
              pitchRatio;
          final f = baseF * (1.0 + 0.22 * math.exp(-t * 30.0));
          phase += 2 * math.pi * f / sampleRate;
          phase2 += 2 * math.pi * (f * 1.5) / sampleRate;
          final env = math.exp(-t * 14.0);
          sample = (math.sin(phase) * 0.7 + math.sin(phase2) * 0.3) * env;
        case 13: // Melody (pitched tone)
          final f = (220.0 + variant * 330.0) * pitchRatio;
          phase += 2 * math.pi * f / sampleRate;
          final env = math.exp(-t * 6.5);
          sample = (math.sin(phase) * 0.7 + math.sin(phase * 2) * 0.2) * env;
        default: // OrchPerc, ElectricPerc, EFX, User Wave fallback tone
          final f = (190.0 + variant * 280.0) * pitchRatio;
          phase += 2 * math.pi * f / sampleRate;
          final env = math.exp(-t * 14.0);
          final grit = (rng.nextDouble() * 2 - 1) * 0.18;
          sample = (math.sin(phase) * 0.8 + grit) * env;
      }

      // Simple one-pole lowpass muffling filter
      final alpha = (0.15 + 0.85 * muffFactor).clamp(0.15, 1.0);
      lpState = lpState + alpha * (sample - lpState);
      buf[i] = lpState * velGain;
    }

    // Apply local 5-band Master EQ DSP curve when any band gain != 0
    for (final band in eqBands) {
      if (band.gainDb.abs() >= 0.2) {
        _applyBiquadInPlace(buf, band);
      }
    }

    return _floatToInt16(buf);
  }

  /// Dedicated percussion metronome synthesizer matching each Yamaha DTX700
  /// Sound Set (`Standard`, `Woodblock`, `Cowbell`, `Stick`, `Human Voice`).
  Int16List synthesizeMetronomeTick({
    required bool isAccent,
    required int volume,
    String soundSet = 'Standard',
    double tuningSemitones = 0.0,
    int beatIndex = 0,
    String humanVoiceMode = '1',
  }) {
    final gain = (volume.clamp(0, 127) / 127.0).clamp(0.05, 1.0);
    final pitchRatio = math.pow(2.0, tuningSemitones / 12.0).toDouble();
    final rng = math.Random(beatIndex * 97 + (isAccent ? 1 : 0));

    final durationSec = switch (soundSet) {
      'Human Voice' => 0.14,
      'Cowbell' => 0.11,
      _ => 0.06,
    };
    final n = (sampleRate * durationSec).round();
    final buf = Float64List(n);
    var p1 = 0.0;
    var p2 = 0.0;

    for (var i = 0; i < n; i++) {
      final t = i / sampleRate;
      double s = 0.0;
      switch (soundSet) {
        case 'Woodblock':
          final f = (isAccent ? 1240.0 : 860.0) * pitchRatio;
          p1 += 2 * math.pi * f / sampleRate;
          s = math.sin(p1) * math.exp(-t * 58.0);
        case 'Cowbell':
          final f1 = (isAccent ? 560.0 : 540.0) * pitchRatio;
          final f2 = f1 * 1.48;
          p1 += 2 * math.pi * f1 / sampleRate;
          p2 += 2 * math.pi * f2 / sampleRate;
          final sq = ((math.sin(p1) >= 0 ? 0.5 : -0.5) +
                  (math.sin(p2) >= 0 ? 0.5 : -0.5)) *
              0.55;
          s = sq * math.exp(-t * (isAccent ? 24.0 : 32.0));
        case 'Stick':
          final f = (isAccent ? 2350.0 : 1680.0) * pitchRatio;
          p1 += 2 * math.pi * f / sampleRate;
          final snap = (rng.nextDouble() * 2 - 1) * math.exp(-t * 140.0) * 0.45;
          s = (math.sin(p1) * math.exp(-t * 85.0) * 0.7 + snap);
        case 'Human Voice':
          // Distinct vocal formant pitch contour for counts 1, 2, 3, 4...
          final baseF0 = (humanVoiceMode == '2' ? 215.0 : 145.0) *
              (1.0 + (beatIndex % 4) * 0.09) *
              pitchRatio;
          final formant = (600.0 + (beatIndex % 4) * 240.0) * pitchRatio;
          p1 += 2 * math.pi * baseF0 / sampleRate;
          p2 += 2 * math.pi * formant / sampleRate;
          final env = math.sin(math.pi * (t / durationSec).clamp(0.0, 1.0));
          s = (math.sin(p1) * 0.6 + math.sin(p2) * 0.4) * env;
        default: // Standard Metronome (Bell / Click)
          final f = (isAccent ? 1760.0 : 1175.0) * pitchRatio;
          p1 += 2 * math.pi * f / sampleRate;
          s = (math.sin(p1) * 0.82 + math.sin(p1 * 2.02) * 0.18) *
              math.exp(-t * (isAccent ? 46.0 : 72.0));
      }
      buf[i] = s * gain;
    }
    return _floatToInt16(buf);
  }

  /// Apply RBJ peaking / shelving biquad EQ directly to [samples] in-place.
  void _applyBiquadInPlace(Float64List samples, SynthEqBandSpec band) {
    final f0 = band.freq.clamp(25.0, sampleRate * 0.45);
    final q = band.q.clamp(0.2, 10.0);
    final a = math.pow(10.0, band.gainDb / 40.0).toDouble();
    final w0 = 2.0 * math.pi * f0 / sampleRate;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha = sinW0 / (2.0 * q);

    double b0, b1, b2, a0, a1, a2;
    if (band.isLowShelf) {
      final sq = 2.0 * math.sqrt(a) * alpha;
      b0 = a * ((a + 1) - (a - 1) * cosW0 + sq);
      b1 = 2 * a * ((a - 1) - (a + 1) * cosW0);
      b2 = a * ((a + 1) - (a - 1) * cosW0 - sq);
      a0 = (a + 1) + (a - 1) * cosW0 + sq;
      a1 = -2 * ((a - 1) + (a + 1) * cosW0);
      a2 = (a + 1) + (a - 1) * cosW0 - sq;
    } else if (band.isHighShelf) {
      final sq = 2.0 * math.sqrt(a) * alpha;
      b0 = a * ((a + 1) + (a - 1) * cosW0 + sq);
      b1 = -2 * a * ((a - 1) + (a + 1) * cosW0);
      b2 = a * ((a + 1) + (a - 1) * cosW0 - sq);
      a0 = (a + 1) - (a - 1) * cosW0 + sq;
      a1 = 2 * ((a - 1) - (a + 1) * cosW0);
      a2 = (a + 1) - (a - 1) * cosW0 - sq;
    } else {
      b0 = 1.0 + alpha * a;
      b1 = -2.0 * cosW0;
      b2 = 1.0 - alpha * a;
      a0 = 1.0 + alpha / a;
      a1 = -2.0 * cosW0;
      a2 = 1.0 - alpha / a;
    }

    b0 /= a0;
    b1 /= a0;
    b2 /= a0;
    a1 /= a0;
    a2 /= a0;

    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final x0 = samples[i];
      final y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x0;
      y2 = y1;
      y1 = y0;
      samples[i] = y0.clamp(-1.0, 1.0);
    }
  }

  Int16List _floatToInt16(Float64List buf) {
    final out = Int16List(buf.length);
    for (var i = 0; i < buf.length; i++) {
      out[i] = (buf[i].clamp(-1.0, 1.0) * 32000.0).round();
    }
    return out;
  }

  /// Wrap mono 16-bit PCM into a minimal RIFF WAVE byte buffer.
  Uint8List encodeMonoWav(Int16List pcm) {
    final dataBytes = pcm.length * 2;
    final out = ByteData(44 + dataBytes);
    void writeAscii(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        out.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    out.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little); // PCM
    out.setUint16(22, 1, Endian.little); // Mono
    out.setUint32(24, sampleRate, Endian.little);
    out.setUint32(28, sampleRate * 2, Endian.little);
    out.setUint16(32, 2, Endian.little);
    out.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    out.setUint32(40, dataBytes, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      out.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return out.buffer.asUint8List();
  }

  Future<String?> _resolveLinuxPlayer() async {
    if (!_checkedPlayer) {
      _checkedPlayer = true;
      for (final cmd in const <String>['pw-play', 'paplay', 'aplay']) {
        final res = await Process.run('which', <String>[cmd]);
        if (res.exitCode == 0) {
          _cachedPlayerCmd = cmd;
          break;
        }
      }
    }
    return _cachedPlayerCmd;
  }

  /// Play a single active monophonic preview (auto-stopping any previous
  /// audition immediately so previews never overlap) for its full original duration.
  Future<void> playMonophonicPreview({
    required String previewId,
    Int16List? pcm,
    String? linkedWavPath,
    VoidCallback? onFinished,
  }) async {
    stopActivePreview();
    _activePreviewId = previewId;
    final gen = ++_previewGeneration;

    if (!enabled || kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    if (!Platform.isLinux) return;

    try {
      final cmd = await _resolveLinuxPlayer();
      if (cmd == null || gen != _previewGeneration) return;

      String targetPath;
      if (linkedWavPath != null &&
          linkedWavPath.isNotEmpty &&
          File(linkedWavPath).existsSync()) {
        targetPath = linkedWavPath;
      } else if (pcm != null) {
        _tempCounter = (_tempCounter + 1) % 8;
        final tmp = File(
          '${Directory.systemTemp.path}/dtx700_mono_preview_$_tempCounter.wav',
        );
        await tmp.writeAsBytes(encodeMonoWav(pcm), flush: false);
        targetPath = tmp.path;
      } else {
        return;
      }

      if (gen != _previewGeneration) return;
      final proc = await Process.start(cmd, <String>[targetPath]);
      if (gen != _previewGeneration) {
        proc.kill(ProcessSignal.sigkill);
        return;
      }
      _activePreviewProcess = proc;
      proc.exitCode.then((_) {
        if (gen == _previewGeneration) {
          _activePreviewProcess = null;
          _activePreviewId = null;
          onFinished?.call();
        }
      });
    } catch (_) {
      if (gen == _previewGeneration) {
        _activePreviewProcess = null;
        _activePreviewId = null;
        onFinished?.call();
      }
    }
  }

  /// Non-blocking local audio playback on Linux/desktop when offline (skipped
  /// automatically during headless unit/widget tests).
  Future<void> playPcmNonBlocking(Int16List pcm, {String? linkedWavPath}) async {
    if (!enabled || kIsWeb) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (!Platform.isLinux) return;

    try {
      final cmd = await _resolveLinuxPlayer();
      if (cmd == null) return;

      if (linkedWavPath != null &&
          linkedWavPath.isNotEmpty &&
          File(linkedWavPath).existsSync()) {
        await Process.start(cmd, <String>[linkedWavPath]);
        return;
      }

      _tempCounter = (_tempCounter + 1) % 8;
      final tmp = File(
        '${Directory.systemTemp.path}/dtx700_preview_$_tempCounter.wav',
      );
      await tmp.writeAsBytes(encodeMonoWav(pcm), flush: false);
      await Process.start(cmd, <String>[tmp.path]);
    } catch (_) {
      // Silently ignore if audio server is unavailable.
    }
  }
}
