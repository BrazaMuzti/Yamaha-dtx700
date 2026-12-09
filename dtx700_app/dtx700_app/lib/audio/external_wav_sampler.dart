// Cross-Platform External Low-Latency Polyphonic WAV Sampler Engine
// ==================================================================
// Breaks past the Yamaha DTX700's 64 MB internal Wave memory limit by playing
// unlimited local 16-bit & 24-bit (44.1 kHz / 48 kHz) `.wav` files directly
// through the host's low-latency audio output:
//   - Linux   : Native C++ ALSA / PipeWire PCM polyphonic mixer (`dtx700_studio/sampler`)
//   - Windows : WASAPI channel / low-latency fallback
//   - Android : AAudio / Oboe channel (USB OTG drum trigger -> zero-drop playback)
//
// Features:
//   - True polyphonic overlapping voices (up to 64 voices) with Mute / Alternate
//     Groups (e.g. Open/Close Hi-Hat, Cymbal Choke with click-free fade-out)
//   - 16-bit & 24-bit PCM + 32-bit IEEE Float WAV decoder (Mono & Stereo)
//   - Smooth Velocity-to-Volume dynamics curve (1..127 MIDI velocity)
//   - Master Volume + Soft-Knee tanh Limiter (zero digital clipping)
//   - Per-Zone & Per-Layer (A, B, C, D) Sound Source:
//       * Module Internal (DTX700)
//       * External App Sampler (Local WAV)
//       * Hybrid (Module + External)
//   - Automatic "Mute Module Pad Voice" option (silences internal DTX700 pad voice)
//   - Save / Load Sampler Bank (`.smp700`) per Kit!

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Sound source mode for each Pad Zone & Layer (A, B, C, D).
enum PadSoundSource {
  moduleInternal(
    'Module Internal (DTX700)',
    'Membunyikan mesin suara internal modul Yamaha DTX700',
  ),
  externalSampler(
    'External App Sampler (Local WAV)',
    'Memutar file .wav eksternal (16/24-bit) berlatensi rendah dari perangkat',
  ),
  hybrid(
    'Hybrid (Module + External)',
    'Membunyikan suara modul DTX700 dan sampel .wav eksternal bersamaan',
  );

  const PadSoundSource(this.label, this.description);
  final String label;
  final String description;

  String get shortLabel => switch (this) {
        PadSoundSource.moduleInternal => 'Module',
        PadSoundSource.externalSampler => 'External WAV',
        PadSoundSource.hybrid => 'Hybrid',
      };

  static PadSoundSource fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return PadSoundSource.moduleInternal;
  }
}

/// Available audio output device reported by Linux ALSA/PipeWire, Windows WASAPI,
/// or Android AAudio/Oboe.
class AudioOutputDevice {
  const AudioOutputDevice({
    required this.id,
    required this.name,
    required this.backend,
  });

  factory AudioOutputDevice.fromMap(Map<Object?, Object?> map) {
    return AudioOutputDevice(
      id: (map['id'] ?? 'default').toString(),
      name: (map['name'] ?? 'System Default').toString(),
      backend: (map['backend'] ?? 'Audio').toString(),
    );
  }

  final String id;
  final String name;
  final String backend;

  String get displayName => '$name [$backend]';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is AudioOutputDevice && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Decoded external WAV sample (normalized float32 stereo interleaved or mono)
/// supporting 16-bit PCM, 24-bit PCM, and 32-bit IEEE float at 44.1 / 48 kHz.
class DecodedExternalWav {
  const DecodedExternalWav({
    required this.samples,
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.filePath,
  });

  /// Normalized `-1.0 .. +1.0` interleaved float samples (`channels` per frame).
  final Float32List samples;
  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final String filePath;

  int get frameCount => channels > 0 ? samples.length ~/ channels : 0;
  double get durationSec => sampleRate > 0 ? frameCount / sampleRate : 0.0;

  String get formatBadge {
    final khz = (sampleRate / 1000.0).toStringAsFixed(1);
    final ch = channels == 1 ? 'Mono' : 'Stereo';
    return '$bitsPerSample-bit · $khz kHz $ch · ${durationSec.toStringAsFixed(2)}s';
  }
}

/// Parse a `.wav` file supporting 16-bit PCM, 24-bit PCM, 8-bit PCM, and
/// 32-bit IEEE Float (Mono or Stereo, 44.1 kHz / 48 kHz / any rate).
DecodedExternalWav decodeExternalWav(
  Uint8List bytes, {
  String filePath = '',
}) {
  if (bytes.length < 44) {
    throw const FormatException('File WAV terlalu pendek (< 44 byte).');
  }
  final bd = ByteData.sublistView(bytes);
  final riff = String.fromCharCodes(bytes.sublist(0, 4));
  final wave = String.fromCharCodes(bytes.sublist(8, 12));
  if (riff != 'RIFF' || wave != 'WAVE') {
    throw const FormatException('Header bukan file RIFF/WAVE yang valid.');
  }

  int audioFormat = 1;
  int channels = 1;
  int sampleRate = 44100;
  int bitsPerSample = 16;
  int dataOffset = -1;
  int dataSize = 0;

  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final chunkSize = bd.getUint32(offset + 4, Endian.little);
    final body = offset + 8;
    if (body > bytes.length) break;

    if (chunkId == 'fmt ' && body + 16 <= bytes.length) {
      audioFormat = bd.getUint16(body, Endian.little);
      channels = bd.getUint16(body + 2, Endian.little).clamp(1, 2);
      sampleRate = bd.getUint32(body + 4, Endian.little);
      bitsPerSample = bd.getUint16(body + 14, Endian.little);
      if (audioFormat == 0xFFFE && body + 26 <= bytes.length) {
        // WAVE_FORMAT_EXTENSIBLE: inspect sub-format GUID tag (1=PCM, 3=Float)
        audioFormat = bd.getUint16(body + 24, Endian.little);
      }
    } else if (chunkId == 'data') {
      dataOffset = body;
      dataSize = math.min(chunkSize, bytes.length - body);
      break;
    }

    offset = body + chunkSize + (chunkSize.isOdd ? 1 : 0);
  }

  if (dataOffset < 0 || dataSize <= 0) {
    throw const FormatException('Chunk "data" PCM tidak ditemukan dalam file WAV.');
  }
  if (audioFormat != 1 && audioFormat != 3) {
    throw FormatException(
      'Format WAV terkompresi (tag=$audioFormat) tidak didukung; gunakan PCM 16/24-bit atau Float 32-bit.',
    );
  }

  final bytesPerSample = bitsPerSample ~/ 8;
  if (bytesPerSample <= 0) {
    throw FormatException('Bit depth WAV tidak valid: $bitsPerSample-bit.');
  }
  final totalSamples = dataSize ~/ bytesPerSample;
  final out = Float32List(totalSamples);

  if (audioFormat == 1 && bitsPerSample == 16) {
    for (var i = 0; i < totalSamples; i++) {
      out[i] = bd.getInt16(dataOffset + i * 2, Endian.little) / 32768.0;
    }
  } else if (audioFormat == 1 && bitsPerSample == 24) {
    for (var i = 0; i < totalSamples; i++) {
      final pos = dataOffset + i * 3;
      var s = bytes[pos] | (bytes[pos + 1] << 8) | (bytes[pos + 2] << 16);
      if ((s & 0x800000) != 0) s |= ~0xFFFFFF; // sign-extend 24-bit signed int
      out[i] = s / 8388608.0;
    }
  } else if (audioFormat == 1 && bitsPerSample == 8) {
    for (var i = 0; i < totalSamples; i++) {
      out[i] = (bytes[dataOffset + i] - 128) / 128.0;
    }
  } else if (audioFormat == 3 && bitsPerSample == 32) {
    for (var i = 0; i < totalSamples; i++) {
      out[i] = bd.getFloat32(dataOffset + i * 4, Endian.little).clamp(-1.0, 1.0);
    }
  } else if (audioFormat == 1 && bitsPerSample == 32) {
    for (var i = 0; i < totalSamples; i++) {
      out[i] = bd.getInt32(dataOffset + i * 4, Endian.little) / 2147483648.0;
    }
  } else {
    throw FormatException('Bit depth WAV tidak didukung: $bitsPerSample-bit.');
  }

  return DecodedExternalWav(
    samples: out,
    sampleRate: sampleRate,
    channels: channels,
    bitsPerSample: bitsPerSample,
    filePath: filePath,
  );
}

/// Smooth musical Velocity-to-Volume gain curve (`1..127` -> `0.008..1.0`).
double velocityToSamplerGain(int velocity) {
  final norm = velocity.clamp(1, 127) / 127.0;
  // Slightly concave acoustic drum response (~1.55 exponent) feels natural on mesh/TCS pads
  return math.pow(norm, 1.55).toDouble().clamp(0.005, 1.0);
}

/// Soft-knee studio tanh limiter preventing harsh digital clipping on dense rolls.
double applySoftLimiter(double sample, {required bool enabled}) {
  if (!enabled) return sample.clamp(-1.0, 1.0);
  const double threshold = 0.85;
  final a = sample.abs();
  if (a <= threshold) return sample;
  final excess = (a - threshold) / (1.0 - threshold);
  // Smooth hyperbolic tangent saturation approaching 0.995
  final e2 = math.exp(-2.0 * excess);
  final tanhVal = (1.0 - e2) / (1.0 + e2);
  final limited = threshold + (1.0 - threshold) * 0.96 * tanhVal;
  return sample >= 0 ? limited : -limited;
}

/// Per-Pad + Per-Layer (`A=0, B=1, C=2, D=3`) External WAV Sampler slot.
class ExternalSamplerSlot {
  const ExternalSamplerSlot({
    this.soundSource = PadSoundSource.moduleInternal,
    this.wavFilePath,
    this.volume = 110,
    this.pan = 0,
    this.muteGroup = 0,
    this.muteModuleVoice = true,
    this.formatBadge,
  });

  factory ExternalSamplerSlot.fromJson(Map<String, dynamic> json) {
    return ExternalSamplerSlot(
      soundSource: PadSoundSource.fromName(json['soundSource'] as String?),
      wavFilePath: json['wavFilePath'] as String?,
      volume: (json['volume'] as num?)?.round().clamp(0, 127) ?? 110,
      pan: (json['pan'] as num?)?.round().clamp(-64, 63) ?? 0,
      muteGroup: (json['muteGroup'] as num?)?.round().clamp(0, 10) ?? 0,
      muteModuleVoice: json['muteModuleVoice'] != false,
      formatBadge: json['formatBadge'] as String?,
    );
  }

  final PadSoundSource soundSource;
  final String? wavFilePath;
  final int volume; // 0..127
  final int pan; // -64..+63
  final int muteGroup; // 0=Off, 1=Hi-Hat, 2..10=Choke/Alt Groups
  final bool muteModuleVoice;
  final String? formatBadge;

  bool get hasWav => wavFilePath != null && wavFilePath!.trim().isNotEmpty;

  String get wavFileName {
    if (!hasWav) return 'Belum ada file .wav';
    return wavFilePath!.split(RegExp(r'[/\\]')).last;
  }

  ExternalSamplerSlot copyWith({
    PadSoundSource? soundSource,
    String? wavFilePath,
    bool clearWavPath = false,
    int? volume,
    int? pan,
    int? muteGroup,
    bool? muteModuleVoice,
    String? formatBadge,
    bool clearFormatBadge = false,
  }) {
    return ExternalSamplerSlot(
      soundSource: soundSource ?? this.soundSource,
      wavFilePath: clearWavPath ? null : (wavFilePath ?? this.wavFilePath),
      volume: volume ?? this.volume,
      pan: pan ?? this.pan,
      muteGroup: muteGroup ?? this.muteGroup,
      muteModuleVoice: muteModuleVoice ?? this.muteModuleVoice,
      formatBadge: clearFormatBadge ? null : (formatBadge ?? this.formatBadge),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'soundSource': soundSource.name,
        if (wavFilePath != null) 'wavFilePath': wavFilePath,
        'volume': volume,
        'pan': pan,
        'muteGroup': muteGroup,
        'muteModuleVoice': muteModuleVoice,
        if (formatBadge != null) 'formatBadge': formatBadge,
      };
}

/// Active polyphonic voice tracked for UI telemetry & pure-Dart mixing verification.
class ActiveSamplerVoice {
  ActiveSamplerVoice({
    required this.slotKey,
    required this.muteGroup,
    required this.gain,
    required this.pan,
    required this.startedAt,
    required this.durationSec,
    this.sample,
  });

  final String slotKey;
  final int muteGroup;
  final double gain;
  final double pan; // -1.0 .. +1.0
  final DateTime startedAt;
  final double durationSec;
  final DecodedExternalWav? sample;
  int framePosition = 0;
  bool fadingOut = false;
  int fadeFramesRemaining = 0;

  bool isExpiredAt(DateTime now) {
    final elapsedSec = now.difference(startedAt).inMicroseconds / 1e6;
    return elapsedSec >= durationSec.clamp(0.05, 60.0);
  }
}

/// Low-level audio backend abstraction (implemented by native C++ ALSA/PipeWire
/// on Linux, AAudio/Oboe on Android, WASAPI on Windows, and fake in unit tests).
abstract class ExternalSamplerBackend {
  Future<List<AudioOutputDevice>> listDevices();
  Future<bool> configure({
    required String deviceId,
    required int sampleRate,
    required int bufferSizeFrames,
  });
  Future<bool> loadSample({
    required String slotKey,
    required String filePath,
  });
  Future<void> unloadSample(String slotKey);
  Future<void> triggerVoice({
    required String slotKey,
    required double gain,
    required double pan,
    required int muteGroup,
  });
  Future<void> stopGroup(int muteGroup);
  Future<void> stopAll();
  Future<void> setMaster({
    required double masterVolume,
    required bool limiterEnabled,
  });
}

/// Platform MethodChannel implementation (`dtx700_studio/sampler`) backed by
/// our native C++ real-time ALSA/PipeWire polyphonic mixer on Linux (and
/// Android AAudio/Oboe & Windows WASAPI hooks).
class PlatformExternalSamplerBackend implements ExternalSamplerBackend {
  static const MethodChannel _channel = MethodChannel('dtx700_studio/sampler');

  bool _nativeAvailable = true;

  List<AudioOutputDevice> _defaultPlatformDevices() {
    if (!kIsWeb && Platform.isAndroid) {
      return const <AudioOutputDevice>[
        AudioOutputDevice(
          id: 'default',
          name: 'Android Low-Latency Output (AAudio / Oboe)',
          backend: 'AAudio/Oboe',
        ),
      ];
    }
    if (!kIsWeb && Platform.isWindows) {
      return const <AudioOutputDevice>[
        AudioOutputDevice(
          id: 'default',
          name: 'Windows Low-Latency Output (WASAPI Shared)',
          backend: 'WASAPI',
        ),
        AudioOutputDevice(
          id: 'wasapi_exclusive',
          name: 'Windows WASAPI Exclusive (Ultra Low-Latency)',
          backend: 'WASAPI',
        ),
      ];
    }
    return const <AudioOutputDevice>[
      AudioOutputDevice(
        id: 'default',
        name: 'System Default (PipeWire / ALSA)',
        backend: 'ALSA/PipeWire',
      ),
    ];
  }

  @override
  Future<List<AudioOutputDevice>> listDevices() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('listDevices');
      if (raw != null && raw.isNotEmpty) {
        _nativeAvailable = true;
        return raw
            .whereType<Map<Object?, Object?>>()
            .map(AudioOutputDevice.fromMap)
            .toList(growable: false);
      }
    } on MissingPluginException {
      _nativeAvailable = false;
    } catch (_) {
      _nativeAvailable = false;
    }
    return _defaultPlatformDevices();
  }

  @override
  Future<bool> configure({
    required String deviceId,
    required int sampleRate,
    required int bufferSizeFrames,
  }) async {
    if (!_nativeAvailable) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('configure', <String, Object>{
        'deviceId': deviceId,
        'sampleRate': sampleRate,
        'bufferSize': bufferSizeFrames,
      });
      return ok ?? true;
    } on MissingPluginException {
      _nativeAvailable = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> loadSample({
    required String slotKey,
    required String filePath,
  }) async {
    if (!_nativeAvailable) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('loadSample', <String, Object>{
        'slotKey': slotKey,
        'filePath': filePath,
      });
      return ok ?? true;
    } on MissingPluginException {
      _nativeAvailable = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> unloadSample(String slotKey) async {
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('unloadSample', <String, Object>{
        'slotKey': slotKey,
      });
    } catch (_) {}
  }

  @override
  Future<void> triggerVoice({
    required String slotKey,
    required double gain,
    required double pan,
    required int muteGroup,
  }) async {
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('triggerVoice', <String, Object>{
        'slotKey': slotKey,
        'gain': gain,
        'pan': pan,
        'muteGroup': muteGroup,
      });
    } catch (_) {}
  }

  @override
  Future<void> stopGroup(int muteGroup) async {
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('stopGroup', <String, Object>{
        'muteGroup': muteGroup,
      });
    } catch (_) {}
  }

  @override
  Future<void> stopAll() async {
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('stopAll');
    } catch (_) {}
  }

  @override
  Future<void> setMaster({
    required double masterVolume,
    required bool limiterEnabled,
  }) async {
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('setMaster', <String, Object>{
        'masterVolume': masterVolume,
        'limiterEnabled': limiterEnabled,
      });
    } catch (_) {}
  }
}

/// Complete External Low-Latency Polyphonic WAV Sampler Controller.
class ExternalWavSamplerController extends ChangeNotifier {
  ExternalWavSamplerController({
    ExternalSamplerBackend? backend,
    this.maxPolyphony = 64,
  }) : _backend = backend ?? PlatformExternalSamplerBackend();

  final ExternalSamplerBackend _backend;
  final int maxPolyphony;

  static const int kMaxPolyphonyVoices = 64;
  static const List<int> kSupportedBufferSizes = <int>[64, 128, 256, 512, 1024];
  static const List<int> kSupportedSampleRates = <int>[44100, 48000];

  static const List<String> kMuteGroupLabels = <String>[
    'Off (Polyphonic)',
    'Group 1 (Hi-Hat)',
    'Group 2 (Crash 1 Choke)',
    'Group 3 (Crash 2 Choke)',
    'Group 4 (Ride Choke)',
    'Group 5 (Custom)',
    'Group 6 (Custom)',
    'Group 7 (Custom)',
    'Group 8 (Custom)',
    'Group 9 (Custom)',
    'Group 10 (Custom)',
  ];

  // Audio engine settings
  List<AudioOutputDevice> _devices = const <AudioOutputDevice>[
    AudioOutputDevice(
      id: 'default',
      name: 'System Default (ALSA / PipeWire)',
      backend: 'ALSA/PipeWire',
    ),
  ];
  String _selectedDeviceId = 'default';
  int _sampleRate = 48000;
  int _bufferSizeFrames = 128; // ~2.7 ms @ 48 kHz!
  double _masterVolume = 1.0; // 0.0 .. 1.5
  bool _limiterEnabled = true;
  bool _engineReady = false;
  String? _lastStatus;
  String? _lastBankPath;
  double _lastPeakLevel = 0.0;

  // Per-Kit mappings: kitStorageKey ('U01'..'U60' / 'P001'..'P050') ->
  //   slotKey ('<midiNote>:<layerIndex>') -> ExternalSamplerSlot
  final Map<String, Map<String, ExternalSamplerSlot>> _slotsByKit =
      <String, Map<String, ExternalSamplerSlot>>{};

  // Decoded sample cache (slotKey -> DecodedExternalWav) for metadata, software
  // mixing verification, and zero-GC trigger dispatch
  final Map<String, DecodedExternalWav> _decodedSamples =
      <String, DecodedExternalWav>{};

  // Active polyphonic voices (tracked for Mute Groups + live voice meter)
  final List<ActiveSamplerVoice> _activeVoices = <ActiveSamplerVoice>[];

  List<AudioOutputDevice> get devices => List<AudioOutputDevice>.unmodifiable(_devices);
  String get selectedDeviceId => _selectedDeviceId;
  int get sampleRate => _sampleRate;
  int get bufferSizeFrames => _bufferSizeFrames;
  double get masterVolume => _masterVolume;
  bool get limiterEnabled => _limiterEnabled;
  bool get engineReady => _engineReady;
  String? get lastStatus => _lastStatus;
  String? get lastBankPath => _lastBankPath;
  double get lastPeakLevel => _lastPeakLevel;

  /// Estimated hardware audio output latency in milliseconds.
  double get estimatedLatencyMs => (_bufferSizeFrames / _sampleRate) * 1000.0;

  int get activeVoiceCount {
    final now = DateTime.now();
    _activeVoices.removeWhere((v) => v.isExpiredAt(now));
    return _activeVoices.length;
  }

  /// Total loaded external WAV samples in memory (unlimited beyond DTX700 64 MB!).
  int get loadedSampleCount => _decodedSamples.length;

  /// Total RAM consumed by loaded WAV samples in megabytes.
  double get loadedSamplesMb {
    var totalBytes = 0;
    for (final s in _decodedSamples.values) {
      totalBytes += s.samples.length * 4; // float32
    }
    return totalBytes / (1024 * 1024);
  }

  static String slotKey(int midiNote, int layerIndex) =>
      '$midiNote:${layerIndex.clamp(0, 3)}';

  ExternalSamplerSlot slotFor(String kitKey, int midiNote, int layerIndex) {
    return _slotsByKit[kitKey]?[slotKey(midiNote, layerIndex)] ??
        const ExternalSamplerSlot();
  }

  Map<String, ExternalSamplerSlot> slotsForKit(String kitKey) {
    return Map<String, ExternalSamplerSlot>.unmodifiable(
      _slotsByKit[kitKey] ?? const <String, ExternalSamplerSlot>{},
    );
  }

  /// Count of slots using External or Hybrid sampler in [kitKey].
  int externalSlotCountForKit(String kitKey) {
    final map = _slotsByKit[kitKey];
    if (map == null) return 0;
    return map.values
        .where((s) => s.soundSource != PadSoundSource.moduleInternal || s.hasWav)
        .length;
  }

  /// Initialize audio backend, enumerate output devices, and open low-latency stream.
  Future<void> initialize() async {
    await refreshDevices();
    final ok = await _backend.configure(
      deviceId: _selectedDeviceId,
      sampleRate: _sampleRate,
      bufferSizeFrames: _bufferSizeFrames,
    );
    await _backend.setMaster(
      masterVolume: _masterVolume,
      limiterEnabled: _limiterEnabled,
    );
    _engineReady = ok;
    _lastStatus = ok
        ? 'Sampler siap (${estimatedLatencyMs.toStringAsFixed(1)} ms · $_bufferSizeFrames frames @ ${_sampleRate ~/ 1000} kHz)'
        : 'Gagal membuka perangkat audio $_selectedDeviceId';
    notifyListeners();
  }

  Future<void> refreshDevices() async {
    final found = await _backend.listDevices();
    if (found.isNotEmpty) {
      _devices = found;
      if (!_devices.any((d) => d.id == _selectedDeviceId)) {
        _selectedDeviceId = _devices.first.id;
      }
      notifyListeners();
    }
  }

  Future<void> selectAudioDevice(String deviceId) async {
    _selectedDeviceId = deviceId;
    final ok = await _backend.configure(
      deviceId: _selectedDeviceId,
      sampleRate: _sampleRate,
      bufferSizeFrames: _bufferSizeFrames,
    );
    _engineReady = ok;
    _lastStatus = ok
        ? 'Output audio aktif: $deviceId (${estimatedLatencyMs.toStringAsFixed(1)} ms)'
        : 'Gagal beralih ke output audio $deviceId';
    notifyListeners();
  }

  Future<void> setBufferSize(int frames) async {
    if (!kSupportedBufferSizes.contains(frames)) return;
    _bufferSizeFrames = frames;
    final ok = await _backend.configure(
      deviceId: _selectedDeviceId,
      sampleRate: _sampleRate,
      bufferSizeFrames: _bufferSizeFrames,
    );
    _engineReady = ok;
    _lastStatus =
        'Buffer: $_bufferSizeFrames frames (~${estimatedLatencyMs.toStringAsFixed(1)} ms)';
    notifyListeners();
  }

  Future<void> setSampleRate(int rate) async {
    if (!kSupportedSampleRates.contains(rate)) return;
    _sampleRate = rate;
    final ok = await _backend.configure(
      deviceId: _selectedDeviceId,
      sampleRate: _sampleRate,
      bufferSizeFrames: _bufferSizeFrames,
    );
    _engineReady = ok;
    _lastStatus =
        'Sample Rate: ${(_sampleRate / 1000.0).toStringAsFixed(1)} kHz (~${estimatedLatencyMs.toStringAsFixed(1)} ms)';
    notifyListeners();
  }

  Future<void> setMasterVolume(double vol) async {
    _masterVolume = vol.clamp(0.0, 1.5);
    await _backend.setMaster(
      masterVolume: _masterVolume,
      limiterEnabled: _limiterEnabled,
    );
    notifyListeners();
  }

  Future<void> setLimiterEnabled(bool enabled) async {
    if (_limiterEnabled == enabled) return;
    _limiterEnabled = enabled;
    await _backend.setMaster(
      masterVolume: _masterVolume,
      limiterEnabled: _limiterEnabled,
    );
    notifyListeners();
  }

  /// Update slot configuration for a specific Kit, MIDI note, and Layer (A–D).
  void updateSlot(
    String kitKey,
    int midiNote,
    int layerIndex,
    ExternalSamplerSlot slot,
  ) {
    final kitMap = _slotsByKit.putIfAbsent(
      kitKey,
      () => <String, ExternalSamplerSlot>{},
    );
    kitMap[slotKey(midiNote, layerIndex)] = slot;
    notifyListeners();
  }

  /// Load a local 16-bit or 24-bit `.wav` file into [kitKey] -> [midiNote]:[layerIndex].
  Future<String> assignWavFile({
    required String kitKey,
    required int midiNote,
    required int layerIndex,
    required String filePath,
    PadSoundSource? switchSourceTo,
  }) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) return 'Path file .wav kosong.';
    final key = slotKey(midiNote, layerIndex);
    final nativeKey = '$kitKey|$key';

    String badge = 'WAV';
    if (!kIsWeb) {
      final f = File(trimmed);
      if (!f.existsSync()) {
        _lastStatus = 'File .wav tidak ditemukan: $trimmed';
        notifyListeners();
        return _lastStatus!;
      }
      try {
        final raw = await f.readAsBytes();
        final decoded = decodeExternalWav(raw, filePath: trimmed);
        _decodedSamples[nativeKey] = decoded;
        badge = decoded.formatBadge;
      } catch (e) {
        _lastStatus = 'Gagal decode WAV: $e';
        notifyListeners();
        return _lastStatus!;
      }
    }

    await _backend.loadSample(slotKey: nativeKey, filePath: trimmed);
    final prev = slotFor(kitKey, midiNote, layerIndex);
    final nextSource = switchSourceTo ??
        (prev.soundSource == PadSoundSource.moduleInternal
            ? PadSoundSource.externalSampler
            : prev.soundSource);
    updateSlot(
      kitKey,
      midiNote,
      layerIndex,
      prev.copyWith(
        soundSource: nextSource,
        wavFilePath: trimmed,
        formatBadge: badge,
      ),
    );
    _lastStatus = 'Loaded ${trimmed.split(RegExp(r'[/\\]')).last} ($badge)';
    notifyListeners();
    return _lastStatus!;
  }

  /// Clear WAV assignment for a specific slot.
  Future<void> clearSlotWav(String kitKey, int midiNote, int layerIndex) async {
    final key = slotKey(midiNote, layerIndex);
    final nativeKey = '$kitKey|$key';
    _decodedSamples.remove(nativeKey);
    await _backend.unloadSample(nativeKey);
    final prev = slotFor(kitKey, midiNote, layerIndex);
    updateSlot(
      kitKey,
      midiNote,
      layerIndex,
      prev.copyWith(
        soundSource: PadSoundSource.moduleInternal,
        clearWavPath: true,
        clearFormatBadge: true,
      ),
    );
  }

  /// Trigger an External WAV sample with smooth Velocity-to-Volume dynamics
  /// and polyphonic Mute / Alternate Group handling.
  Future<bool> triggerSlot({
    required String kitKey,
    required int midiNote,
    required int layerIndex,
    required int velocity,
  }) async {
    final slot = slotFor(kitKey, midiNote, layerIndex);
    if (slot.soundSource == PadSoundSource.moduleInternal || !slot.hasWav) {
      return false;
    }

    final key = slotKey(midiNote, layerIndex);
    final nativeKey = '$kitKey|$key';

    // Ensure sample is loaded into native backend if loaded from `.smp700`
    if (!_decodedSamples.containsKey(nativeKey) && !kIsWeb && slot.hasWav) {
      final f = File(slot.wavFilePath!);
      if (f.existsSync()) {
        try {
          final decoded =
              decodeExternalWav(await f.readAsBytes(), filePath: slot.wavFilePath!);
          _decodedSamples[nativeKey] = decoded;
          await _backend.loadSample(
            slotKey: nativeKey,
            filePath: slot.wavFilePath!,
          );
        } catch (_) {}
      }
    }

    final velGain = velocityToSamplerGain(velocity);
    final slotGain = (slot.volume.clamp(0, 127) / 127.0);
    final finalGain = (velGain * slotGain).clamp(0.0, 1.5);
    final panNorm = (slot.pan / 64.0).clamp(-1.0, 1.0);

    // Enforce Mute / Alternate Group (choke active voices in same non-zero group!)
    if (slot.muteGroup > 0) {
      _activeVoices.removeWhere((v) => v.muteGroup == slot.muteGroup);
    }

    // Evict oldest voice only when exceeding maxPolyphony (64 simultaneous voices)
    final now = DateTime.now();
    _activeVoices.removeWhere((v) => v.isExpiredAt(now));
    while (_activeVoices.length >= maxPolyphony) {
      _activeVoices.removeAt(0);
    }

    final sample = _decodedSamples[nativeKey];
    _activeVoices.add(
      ActiveSamplerVoice(
        slotKey: nativeKey,
        muteGroup: slot.muteGroup,
        gain: finalGain,
        pan: panNorm,
        startedAt: now,
        durationSec: sample?.durationSec ?? 0.6,
        sample: sample,
      ),
    );
    _lastPeakLevel = applySoftLimiter(
      finalGain * _masterVolume,
      enabled: _limiterEnabled,
    ).abs();

    await _backend.triggerVoice(
      slotKey: nativeKey,
      gain: finalGain,
      pan: panNorm,
      muteGroup: slot.muteGroup,
    );
    notifyListeners();
    return true;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Choke all active voices in [muteGroup] (e.g., Cymbal Choke via Poly Aftertouch
  /// or Hi-Hat Foot Close).
  Future<void> chokeMuteGroup(int muteGroup) async {
    if (muteGroup <= 0) return;
    _activeVoices.removeWhere((v) => v.muteGroup == muteGroup);
    await _backend.stopGroup(muteGroup);
    if (!_disposed) notifyListeners();
  }

  /// Stop all sounding external sampler voices immediately (Panic / All Sound Off).
  Future<void> stopAllVoices() async {
    _activeVoices.clear();
    _lastPeakLevel = 0.0;
    await _backend.stopAll();
    if (!_disposed) notifyListeners();
  }

  /// Pure-Dart polyphonic float mixer (used for testing & software verification
  /// of overlapping voices + velocity-to-volume + Mute Group choke + soft limiter).
  Float32List renderMixBlock(int frameCount) {
    final out = Float32List(frameCount * 2);
    for (final v in _activeVoices) {
      final s = v.sample;
      if (s == null || s.frameCount == 0) continue;
      final panL = math.cos((v.pan + 1.0) * math.pi * 0.25);
      final panR = math.sin((v.pan + 1.0) * math.pi * 0.25);
      for (var f = 0; f < frameCount; f++) {
        final pos = v.framePosition + f;
        if (pos >= s.frameCount) break;
        final double sampleL;
        final double sampleR;
        if (s.channels == 1) {
          final m = s.samples[pos];
          sampleL = m;
          sampleR = m;
        } else {
          sampleL = s.samples[pos * 2];
          sampleR = s.samples[pos * 2 + 1];
        }
        out[f * 2] += sampleL * v.gain * panL * _masterVolume;
        out[f * 2 + 1] += sampleR * v.gain * panR * _masterVolume;
      }
      v.framePosition += frameCount;
    }
    for (var i = 0; i < out.length; i++) {
      out[i] = applySoftLimiter(out[i], enabled: _limiterEnabled);
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // SAVE / LOAD SAMPLER BANK (`.smp700`) PER KIT
  // -------------------------------------------------------------------------

  String resolveDefaultBankPath() {
    try {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Platform.environment['APPDATA'];
      if (home != null && home.isNotEmpty) {
        final sep = Platform.pathSeparator;
        return '$home$sep.dtx700_studio${sep}default_bank.smp700';
      }
    } catch (_) {}
    return '${Directory.systemTemp.path}${Platform.pathSeparator}default_bank.smp700';
  }

  Map<String, dynamic> toBankJson() {
    final kitsPayload = <String, dynamic>{};
    for (final kitEntry in _slotsByKit.entries) {
      final slotPayload = <String, dynamic>{};
      for (final slotEntry in kitEntry.value.entries) {
        if (slotEntry.value.soundSource != PadSoundSource.moduleInternal ||
            slotEntry.value.hasWav) {
          slotPayload[slotEntry.key] = slotEntry.value.toJson();
        }
      }
      if (slotPayload.isNotEmpty) {
        kitsPayload[kitEntry.key] = slotPayload;
      }
    }
    return <String, dynamic>{
      'format': 'DTX700_SMP700',
      'version': 1,
      'updatedAt': DateTime.now().toIso8601String(),
      'audio': <String, dynamic>{
        'deviceId': _selectedDeviceId,
        'sampleRate': _sampleRate,
        'bufferSizeFrames': _bufferSizeFrames,
        'masterVolume': _masterVolume,
        'limiterEnabled': _limiterEnabled,
      },
      'kits': kitsPayload,
    };
  }

  Future<String> saveBankToFile(String path) async {
    if (kIsWeb) return 'Simpan .smp700 tidak didukung di web.';
    final target = path.trim().endsWith('.smp700')
        ? path.trim()
        : '${path.trim()}.smp700';
    try {
      final f = File(target);
      f.parent.createSync(recursive: true);
      await f.writeAsString(
        const JsonEncoder.withIndent('  ').convert(toBankJson()),
      );
      _lastBankPath = target;
      _lastStatus = 'Sampler Bank tersimpan: ${f.path.split(Platform.pathSeparator).last}';
      notifyListeners();
      return _lastStatus!;
    } catch (e) {
      _lastStatus = 'Gagal menyimpan .smp700: $e';
      notifyListeners();
      return _lastStatus!;
    }
  }

  Future<String> loadBankFromFile(String path) async {
    if (kIsWeb) return 'Muat .smp700 tidak didukung di web.';
    try {
      final f = File(path.trim());
      if (!f.existsSync()) {
        return 'File .smp700 tidak ditemukan: $path';
      }
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return 'Format file .smp700 tidak valid.';
      }
      final audio = decoded['audio'];
      if (audio is Map<String, dynamic>) {
        final dev = audio['deviceId'] as String?;
        if (dev != null && dev.isNotEmpty) _selectedDeviceId = dev;
        final sr = (audio['sampleRate'] as num?)?.round();
        if (sr != null && kSupportedSampleRates.contains(sr)) _sampleRate = sr;
        final buf = (audio['bufferSizeFrames'] as num?)?.round();
        if (buf != null && kSupportedBufferSizes.contains(buf)) {
          _bufferSizeFrames = buf;
        }
        final mv = (audio['masterVolume'] as num?)?.toDouble();
        if (mv != null) _masterVolume = mv.clamp(0.0, 1.5);
        if (audio['limiterEnabled'] is bool) {
          _limiterEnabled = audio['limiterEnabled'] as bool;
        }
      }

      _slotsByKit.clear();
      _decodedSamples.clear();
      var loadedCount = 0;

      final kits = decoded['kits'];
      if (kits is Map<String, dynamic>) {
        for (final kitEntry in kits.entries) {
          if (kitEntry.value is! Map) continue;
          final kitMap = <String, ExternalSamplerSlot>{};
          for (final slotEntry in (kitEntry.value as Map).entries) {
            if (slotEntry.value is! Map) continue;
            final slot = ExternalSamplerSlot.fromJson(
              Map<String, dynamic>.from(slotEntry.value as Map),
            );
            kitMap[slotEntry.key.toString()] = slot;
            if (slot.hasWav) {
              final wf = File(slot.wavFilePath!);
              if (wf.existsSync()) {
                final nativeKey = '${kitEntry.key}|${slotEntry.key}';
                try {
                  _decodedSamples[nativeKey] = decodeExternalWav(
                    await wf.readAsBytes(),
                    filePath: slot.wavFilePath!,
                  );
                  await _backend.loadSample(
                    slotKey: nativeKey,
                    filePath: slot.wavFilePath!,
                  );
                  loadedCount++;
                } catch (_) {}
              }
            }
          }
          if (kitMap.isNotEmpty) {
            _slotsByKit[kitEntry.key] = kitMap;
          }
        }
      }

      await _backend.configure(
        deviceId: _selectedDeviceId,
        sampleRate: _sampleRate,
        bufferSizeFrames: _bufferSizeFrames,
      );
      await _backend.setMaster(
        masterVolume: _masterVolume,
        limiterEnabled: _limiterEnabled,
      );
      _lastBankPath = f.path;
      _lastStatus =
          'Sampler Bank dimuat (${f.path.split(Platform.pathSeparator).last} · $loadedCount WAV aktif)';
      notifyListeners();
      return _lastStatus!;
    } catch (e) {
      _lastStatus = 'Gagal memuat .smp700: $e';
      notifyListeners();
      return _lastStatus!;
    }
  }
}
