// Unified Module Song MIDI Transport (0xF3/0xFA/0xFB/0xFC/0xF8 Clock),
// Local Audio Backing Track Player (.wav/.mp3/.ogg/.flac + Volume/Loop A-B/Tempo/Pitch),
// & Drum Performance Recorder with Standard MIDI (.mid) and Studio WAV (.wav) Export.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/audio_converter/offline_drum_synth.dart';
import 'external_wav_sampler.dart';

/// A single recorded drum trigger event captured from hardware MIDI IN or QWERTY/Pad UI.
class RecordedDrumEvent {
  const RecordedDrumEvent({
    required this.timestampMs,
    required this.midiNote,
    required this.velocity,
    this.channel = 9,
    this.voiceCategory = 1,
    this.voiceNumber = 1,
    this.externalWavPath,
  });

  final int timestampMs;
  final int midiNote;
  final int velocity;
  final int channel; // 0..15 (9 = Ch 10)
  final int voiceCategory;
  final int voiceNumber;
  final String? externalWavPath;
}

/// Pure-Dart Standard MIDI File (SMF Type 0 `.mid`) encoder.
Uint8List encodeRecordedEventsToSmf(
  List<RecordedDrumEvent> events, {
  required int tempoBpm,
  int ppqn = 480,
}) {
  final bpm = tempoBpm.clamp(30, 300);
  final usPerQuarter = (60000000 / bpm).round();

  List<int> encodeVlq(int value) {
    var v = value < 0 ? 0 : value;
    final bytes = <int>[v & 0x7F];
    v >>= 7;
    while (v > 0) {
      bytes.insert(0, (v & 0x7F) | 0x80);
      v >>= 7;
    }
    return bytes;
  }

  // Build sorted Note-On + Note-Off tick list
  final rawTrackEvents = <(int, List<int>)>[];
  // Set Tempo Meta Event at tick 0: FF 51 03 tt tt tt
  rawTrackEvents.add((
    0,
    <int>[
      0xFF,
      0x51,
      0x03,
      (usPerQuarter >> 16) & 0xFF,
      (usPerQuarter >> 8) & 0xFF,
      usPerQuarter & 0xFF,
    ],
  ));

  final ticksPerMs = (ppqn * bpm) / 60000.0;
  for (final ev in events) {
    final onTick = (ev.timestampMs * ticksPerMs).round();
    final offTick = onTick + (ppqn ~/ 8).clamp(16, 120);
    final ch = ev.channel & 0x0F;
    final note = ev.midiNote.clamp(0, 127);
    final vel = ev.velocity.clamp(1, 127);
    rawTrackEvents.add((onTick, <int>[0x90 | ch, note, vel]));
    rawTrackEvents.add((offTick, <int>[0x80 | ch, note, 0]));
  }
  rawTrackEvents.sort((a, b) => a.$1.compareTo(b.$1));

  final trackBytes = BytesBuilder(copy: false);
  var prevTick = 0;
  for (final item in rawTrackEvents) {
    final delta = (item.$1 - prevTick).clamp(0, 0x0FFFFFFF);
    prevTick = item.$1;
    trackBytes.add(encodeVlq(delta));
    trackBytes.add(item.$2);
  }
  // End of Track meta event: delta 0, FF 2F 00
  trackBytes.add(const <int>[0x00, 0xFF, 0x2F, 0x00]);
  final trackData = trackBytes.toBytes();

  final out = BytesBuilder(copy: false);
  // MThd header (14 bytes)
  out.add(const <int>[
    0x4D, 0x54, 0x68, 0x64, // 'MThd'
    0x00, 0x00, 0x00, 0x06, // header length = 6
    0x00, 0x00, // Format 0 (single track)
    0x00, 0x01, // 1 track
  ]);
  out.add(<int>[(ppqn >> 8) & 0xFF, ppqn & 0xFF]);

  // MTrk header + data
  out.add(const <int>[0x4D, 0x54, 0x72, 0x6B]); // 'MTrk'
  final len = trackData.length;
  out.add(<int>[
    (len >> 24) & 0xFF,
    (len >> 16) & 0xFF,
    (len >> 8) & 0xFF,
    len & 0xFF,
  ]);
  out.add(trackData);
  return out.toBytes();
}

/// Pure-Dart Stereo 16-bit 44.1 kHz WAV renderer mixing recorded drum events
/// (using external WAV files when mapped, or OfflineDrumSynth hits) + optional
/// local `.wav` backing track!
Uint8List renderRecordedSessionToStereoWav({
  required List<RecordedDrumEvent> events,
  required OfflineDrumSynth synth,
  String? backingTrackPath,
  double backingVolume = 0.85,
  int outputSampleRate = 44100,
}) {
  DecodedExternalWav? backingWav;
  if (backingTrackPath != null &&
      backingTrackPath.toLowerCase().endsWith('.wav') &&
      !kIsWeb &&
      File(backingTrackPath).existsSync()) {
    try {
      backingWav = decodeExternalWav(
        File(backingTrackPath).readAsBytesSync(),
        filePath: backingTrackPath,
      );
    } catch (_) {
      backingWav = null;
    }
  }

  var maxDurationSec = 1.0;
  if (backingWav != null) {
    maxDurationSec = math.max(maxDurationSec, backingWav.durationSec);
  }
  for (final ev in events) {
    maxDurationSec = math.max(maxDurationSec, (ev.timestampMs / 1000.0) + 1.2);
  }
  // Cap offline mix render at 10 minutes to protect RAM
  final totalFrames = (maxDurationSec.clamp(0.5, 600.0) * outputSampleRate).round();
  final mix = Float32List(totalFrames * 2);

  // 1. Mix backing WAV if loaded
  if (backingWav != null && backingVolume > 0.0) {
    final ratio = backingWav.sampleRate / outputSampleRate;
    final srcFrames = backingWav.frameCount;
    final ch = backingWav.channels;
    final gain = backingVolume.clamp(0.0, 1.5);
    for (var f = 0; f < totalFrames; f++) {
      final srcPos = (f * ratio).floor();
      if (srcPos >= srcFrames) break;
      final l = backingWav.samples[srcPos * ch] * gain;
      final r = backingWav.samples[srcPos * ch + (ch > 1 ? 1 : 0)] * gain;
      mix[f * 2] += l;
      mix[f * 2 + 1] += r;
    }
  }

  // 2. Mix each recorded drum hit
  final wavCache = <String, DecodedExternalWav>{};
  for (final ev in events) {
    final startFrame = ((ev.timestampMs / 1000.0) * outputSampleRate).round();
    if (startFrame < 0 || startFrame >= totalFrames) continue;

    DecodedExternalWav? ext;
    if (ev.externalWavPath != null &&
        ev.externalWavPath!.isNotEmpty &&
        !kIsWeb &&
        File(ev.externalWavPath!).existsSync()) {
      final wavPath = ev.externalWavPath!;
      ext = wavCache.putIfAbsent(wavPath, () {
        return decodeExternalWav(
          File(wavPath).readAsBytesSync(),
          filePath: wavPath,
        );
      });
    }

    if (ext != null) {
      final gain = velocityToSamplerGain(ev.velocity);
      final ratio = ext.sampleRate / outputSampleRate;
      final srcFrames = ext.frameCount;
      final ch = ext.channels;
      final outLen = (srcFrames / ratio).floor();
      for (var i = 0; i < outLen; i++) {
        final dst = startFrame + i;
        if (dst >= totalFrames) break;
        final srcIdx = (i * ratio).floor().clamp(0, srcFrames - 1);
        mix[dst * 2] += ext.samples[srcIdx * ch] * gain;
        mix[dst * 2 + 1] += ext.samples[srcIdx * ch + (ch > 1 ? 1 : 0)] * gain;
      }
    } else {
      final pcm = synth.synthesizePadHit(
        voiceCategory: ev.voiceCategory,
        voiceNumber: ev.voiceNumber,
        velocity: ev.velocity,
      );
      final ratio = OfflineDrumSynth.sampleRate / outputSampleRate;
      final outLen = (pcm.length / ratio).floor();
      for (var i = 0; i < outLen; i++) {
        final dst = startFrame + i;
        if (dst >= totalFrames) break;
        final srcIdx = (i * ratio).floor().clamp(0, pcm.length - 1);
        final sample = pcm[srcIdx] / 32768.0;
        mix[dst * 2] += sample;
        mix[dst * 2 + 1] += sample;
      }
    }
  }

  // 3. Soft-knee limit & encode 16-bit Stereo RIFF WAVE
  final dataBytes = totalFrames * 4; // 2 channels * 2 bytes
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
  out.setUint16(22, 2, Endian.little); // Stereo
  out.setUint32(24, outputSampleRate, Endian.little);
  out.setUint32(28, outputSampleRate * 4, Endian.little);
  out.setUint16(32, 4, Endian.little);
  out.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  out.setUint32(40, dataBytes, Endian.little);

  for (var i = 0; i < mix.length; i++) {
    final limited = applySoftLimiter(mix[i], enabled: true);
    final v = (limited * 32767.0).round().clamp(-32768, 32767);
    out.setInt16(44 + i * 2, v, Endian.little);
  }
  return out.buffer.asUint8List();
}

/// Manages Audio Backing Track playback (.wav/.mp3/.ogg/.flac) & Drum Recording.
class BackingTrackAndRecorderEngine {
  Process? _backingProcess;
  bool _backingPlaying = false;
  String? backingTrackPath;
  double backingVolume = 0.85; // 0.0..1.5
  bool loopAbEnabled = false;
  double loopStartSec = 0.0;
  double loopEndSec = 30.0;
  double tempoScale = 1.0; // 0.50 .. 1.50
  int pitchSemitones = 0; // -12 .. +12

  // Recorder state
  bool _recording = false;
  DateTime? _recordStartTime;
  final List<RecordedDrumEvent> recordedEvents = <RecordedDrumEvent>[];

  bool get isBackingPlaying => _backingPlaying;
  bool get isRecording => _recording;
  int get recordedEventCount => recordedEvents.length;

  Duration get recordingElapsed => _recordStartTime == null
      ? Duration.zero
      : DateTime.now().difference(_recordStartTime!);

  String get backingTrackName {
    final p = backingTrackPath;
    if (p == null || p.trim().isEmpty) return 'Belum ada Backing Track dipilih';
    return p.split(RegExp(r'[/\\]')).last;
  }

  void startRecording() {
    recordedEvents.clear();
    _recordStartTime = DateTime.now();
    _recording = true;
  }

  void stopRecording() {
    _recording = false;
  }

  void captureDrumHit({
    required int midiNote,
    required int velocity,
    int channel = 9,
    int voiceCategory = 1,
    int voiceNumber = 1,
    String? externalWavPath,
  }) {
    if (!_recording || _recordStartTime == null) return;
    final elapsedMs =
        DateTime.now().difference(_recordStartTime!).inMilliseconds.clamp(0, 3600000);
    recordedEvents.add(
      RecordedDrumEvent(
        timestampMs: elapsedMs,
        midiNote: midiNote,
        velocity: velocity,
        channel: channel,
        voiceCategory: voiceCategory,
        voiceNumber: voiceNumber,
        externalWavPath: externalWavPath,
      ),
    );
  }

  Future<void> startBackingPlayback({VoidCallback? onStopped}) async {
    stopBackingPlayback();
    final path = backingTrackPath;
    if (path == null || path.trim().isEmpty) return;
    _backingPlaying = true;
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (!Platform.isLinux || !File(path).existsSync()) return;

    try {
      // Prefer ffplay (supports .wav, .mp3, .ogg, .flac + volume/loop/tempo/pitch!)
      final hasFfplay = (await Process.run('which', const <String>['ffplay'])).exitCode == 0;
      if (hasFfplay) {
        final volPct = (backingVolume * 100).round().clamp(0, 150);
        final args = <String>[
          '-nodisp',
          '-autoexit',
          '-loglevel',
          'quiet',
          '-volume',
          '$volPct',
          if (loopAbEnabled && loopStartSec > 0) ...<String>[
            '-ss',
            loopStartSec.toStringAsFixed(2),
          ],
          if (loopAbEnabled && loopEndSec > loopStartSec) ...<String>[
            '-t',
            (loopEndSec - loopStartSec).toStringAsFixed(2),
            '-loop',
            '0',
          ],
        ];
        final filters = <String>[];
        if ((tempoScale - 1.0).abs() >= 0.02) {
          filters.add('atempo=${tempoScale.clamp(0.5, 1.5).toStringAsFixed(2)}');
        }
        if (pitchSemitones != 0) {
          final pitchFactor = math.pow(2.0, pitchSemitones / 12.0).toDouble();
          filters.add(
            'asetrate=44100*${pitchFactor.toStringAsFixed(4)},aresample=44100,atempo=${(1.0 / pitchFactor).clamp(0.5, 2.0).toStringAsFixed(4)}',
          );
        }
        if (filters.isNotEmpty) {
          args.addAll(<String>['-af', filters.join(',')]);
        }
        args.add(path);
        final proc = await Process.start('ffplay', args);
        _backingProcess = proc;
        proc.exitCode.then((_) {
          if (_backingProcess == proc) {
            _backingProcess = null;
            _backingPlaying = false;
            onStopped?.call();
          }
        });
        return;
      }

      // Fallback for WAV/OGG/FLAC via pw-play / paplay / aplay
      for (final cmd in const <String>['pw-play', 'paplay', 'aplay']) {
        if ((await Process.run('which', <String>[cmd])).exitCode == 0) {
          final proc = await Process.start(cmd, <String>[path]);
          _backingProcess = proc;
          proc.exitCode.then((_) {
            if (_backingProcess == proc) {
              _backingProcess = null;
              _backingPlaying = false;
              onStopped?.call();
            }
          });
          return;
        }
      }
    } catch (_) {
      _backingPlaying = false;
      onStopped?.call();
    }
  }

  void stopBackingPlayback() {
    _backingPlaying = false;
    final proc = _backingProcess;
    _backingProcess = null;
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

  void dispose() {
    stopBackingPlayback();
  }
}
