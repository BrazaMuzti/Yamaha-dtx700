// Complete Yamaha DTX-700 Module State covering all 7 hardware menus + Mixer:
//   A. Kit (Common, 4-Layer Voice [A/B/C/D + Vel Range], MIDI, Effect,
//           5-Band Parametric Master EQ + 4-Band Kit EQ, Pad, Job)
//   B. Song (Common [63 official songs], MIDI, Job, MemInfo)
//   C. Utility (General, MasterEQ [Presets 1-5], Pad, EffectSw, MIDI, FactSet)
//   D. Trigger (Name [20 official setups], Pad [Curve / PadType / CrssTalk], Job)
//   E. Click (Voice, OutputSel, MIDI In/Out/NoteAcc/Note, Start/Stop, Tempo, TimeSig)
//   F. Wave (Common, Job, MemInfo 64 MB, 001–500 Wave Manager with USB Folder Scan,
//            Inline Rename, Bulk TXT/CSV Import/Export, Persistent JSON Save, Reorder)
//   G. File (Save, Load, Rename, Delete, Format, MemInfo)
//   H. Mixer (Vol & Pan, Ambience, Fx Send, Master MFX & Master Comp)
//
// Plus:
//   - Two-Way Hardware Sync (App -> Module Bank Select + Program Change,
//     Module -> App incoming Program Change, & Auto-Select Pad on Hit / MIDI Learn)
//   - Pad Zone Mute / Solo, Per-Pad Muffling & Copy / Paste Zone Settings
//   - Quick Voice Navigation (Prev/Next, Favorites ★, Auto-Next Timer 2s/3s/5s)
//   - User Kit U01–U60 Drag-and-Drop / Move Up-Down reordering

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dtx700_app/core/audio_converter/offline_drum_synth.dart';
import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/foundation.dart';

import '../audio/external_wav_sampler.dart';
import '../audio/song_recorder_engine.dart';
import '../core/ui_layout_mode.dart';
import '../widgets/rotary_controls.dart' show DtxControlHoldConfig;
import '../kit_model.dart';
import '../midi/midi_service.dart';

/// Standard Yamaha DTX700 Mixer Group definition (Kick, Snare, Tom, Hi-Hat, Crash, Ride, Misc).
class StandardMixerGroupSpec {
  const StandardMixerGroupSpec({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.zoneIds,
  });

  final String id;
  final String name;
  final String subtitle;
  final List<String> zoneIds;
}

const List<StandardMixerGroupSpec> kStandardDtxMixerGroups =
    <StandardMixerGroupSpec>[
  StandardMixerGroupSpec(
    id: 'kick',
    name: 'Kick',
    subtitle: 'Bass Drum',
    zoneIds: <String>['Kick'],
  ),
  StandardMixerGroupSpec(
    id: 'snare',
    name: 'Snare',
    subtitle: 'Head · OpRim · ClRim',
    zoneIds: <String>['SnareHd', 'SnareOp', 'SnareCl'],
  ),
  StandardMixerGroupSpec(
    id: 'tom',
    name: 'Tom',
    subtitle: 'Tom 1 · Tom 2 · Tom 3',
    zoneIds: <String>[
      'Tom1Hd', 'Tom1Rm1', 'Tom1Rm2',
      'Tom2Hd', 'Tom2Rm1', 'Tom2Rm2',
      'Tom3Hd', 'Tom3Rm1', 'Tom3Rm2',
    ],
  ),
  StandardMixerGroupSpec(
    id: 'hihat',
    name: 'Hi-Hat',
    subtitle: 'Open · Close · Foot · Splash',
    zoneIds: <String>[
      'HHBwOp', 'HHEgOp', 'HHBwCl', 'HHEgCl', 'HHFtCl', 'HHSplsh',
    ],
  ),
  StandardMixerGroupSpec(
    id: 'crash',
    name: 'Crash',
    subtitle: 'Crash 1 · Crash 2',
    zoneIds: <String>[
      'Crash1Bw', 'Crash1Eg', 'Crash1Cp',
      'Crash2Bw', 'Crash2Eg', 'Crash2Cp',
    ],
  ),
  StandardMixerGroupSpec(
    id: 'ride',
    name: 'Ride',
    subtitle: 'Bow · Edge · Cup',
    zoneIds: <String>['RideBw', 'RideEg', 'RideCp'],
  ),
  StandardMixerGroupSpec(
    id: 'misc',
    name: 'Misc / Perc',
    subtitle: 'Pad 10–15 · HHKick',
    zoneIds: <String>[
      'Pad10', 'Pad11Hd', 'Pad11Rm1', 'Pad11Rm2', 'HHKick',
    ],
  ),
];

/// User-defined Custom Channel Group saved per Kit in the bottom Mixer tab.
class CustomMixerGroup {
  CustomMixerGroup({
    required this.id,
    required this.name,
    required List<String> zoneIds,
  }) : zoneIds = List<String>.from(zoneIds);

  factory CustomMixerGroup.fromJson(Map<String, dynamic> json) {
    final rawZones = json['zoneIds'];
    return CustomMixerGroup(
      id: (json['id'] as String?) ??
          'grp_${DateTime.now().microsecondsSinceEpoch}',
      name: (json['name'] as String?) ?? 'Custom Group',
      zoneIds: rawZones is List
          ? rawZones.whereType<String>().toList()
          : const <String>[],
    );
  }

  final String id;
  String name;
  List<String> zoneIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'zoneIds': zoneIds,
      };
}

/// Flexible split-view drum pad dock position (`Kiri` | `Tengah` | `Kanan`).
enum DrumPadDockPosition {
  left('Kiri'),
  center('Tengah'),
  right('Kanan');

  const DrumPadDockPosition(this.label);
  final String label;
}

/// Isolated metronome sound source modes so Click NEVER borrows custom snare/pad voices.
enum ClickSourceMode {
  dtxMetronome('Default (DTX Metronome)'),
  standardMetronome('Standard Metronome (Click/Bell)'),
  customVoice('Custom Voice');

  const ClickSourceMode(this.label);
  final String label;
}

// ---------------------------------------------------------------------------
// 4-LAYER AWM2 VOICE LAYER MODEL (LAYER A, B, C, D)
// ---------------------------------------------------------------------------

/// Labels for the 4 AWM2 voice layers per pad zone on Yamaha DTX-700.
const List<String> kVoiceLayerNames = <String>[
  'Layer A',
  'Layer B',
  'Layer C',
  'Layer D',
];

/// Special MIDI Note Assign values matching Yamaha DTX700 `Kit -> MIDI -> Assign`:
/// `-1` = `Off`, `0..127` = `C-2 / 0 .. G8 / 127`, `128` = `Skip` (Alternate mode).
const int kDtxMidiNoteOff = -1;
const int kDtxMidiNoteSkip = 128;

const List<String> kDtxMidiMessageTypes = <String>[
  'Note',
  'CC',
  'PC',
  'Start',
  'Continue',
  'Stop',
];

const List<String> kDtxMidiAssignModes = <String>[
  'Stack',
  'Alternate',
  'Hold',
];

/// Format a DTX700 MIDI Assign Note value (`Off`, `C-2 / 0`, `C#-2 / 1`, ..., `G8 / 127`, `Skip`).
String formatDtxMidiAssignNote(int value) {
  if (value <= kDtxMidiNoteOff) return 'Off';
  if (value >= kDtxMidiNoteSkip) return 'Skip';
  const names = <String>[
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
  ];
  final pitch = names[value % 12];
  final octave = (value ~/ 12) - 2;
  return '$pitch$octave / $value';
}

/// Represents one Pad Zone + Layer occupying a specific MIDI Note (0..127) in the active Kit.
class MidiNoteOccupant {
  const MidiNoteOccupant({
    required this.midiNote,
    required this.zoneId,
    required this.zoneDisplayName,
    required this.layerIndex,
    required this.voiceCategoryName,
    required this.voiceName,
  });

  final int midiNote;
  final String zoneId;
  final String zoneDisplayName;
  final int layerIndex; // 0=A, 1=B, 2=C, 3=D
  final String voiceCategoryName;
  final String voiceName;

  String get layerLetter => const <String>['A', 'B', 'C', 'D'][layerIndex.clamp(0, 3)];
  String get summary =>
      '$voiceCategoryName - $voiceName [$zoneDisplayName${layerIndex > 0 ? ' · L$layerLetter' : ''}]';
}

/// Snapshot of a Pad Zone's complete 4-layer state for `Layer Sound` Save / Discard confirmation.
class DtxZoneLayerEditSnapshot {
  const DtxZoneLayerEditSnapshot({
    required this.padMidiNote,
    required this.zoneId,
    required this.layers,
    required this.samplerSlots,
    required this.midiAssign,
    required this.voiceLayerSwitch,
  });

  final int padMidiNote;
  final String zoneId;
  final List<DtxVoiceLayerParams> layers;
  final List<ExternalSamplerSlot> samplerSlots;
  final KitMidiAssignState midiAssign;
  final String voiceLayerSwitch;
}

/// Independent settings for one AWM2 layer (A, B, C, or D) of a pad zone.
/// Mirrors Yamaha DTX-700 `0x16100A` (8-byte layer slot: assigned MIDI note,
/// Stack/Alternate step, velocity range) + `0x101A00` (voice params for that note).
class DtxVoiceLayerParams {
  const DtxVoiceLayerParams({
    required this.enabled,
    required this.voice,
    required this.minVelocity,
    required this.maxVelocity,
    this.assignedMidiNote,
    this.altStep = 0,
    this.isSkip = false,
  });

  factory DtxVoiceLayerParams.defaultForLayer(
    int layerIndex, {
    int? assignedMidiNote,
  }) {
    return DtxVoiceLayerParams(
      enabled: layerIndex == 0,
      voice: assignedMidiNote != null
          ? defaultVoiceForMidiNote(assignedMidiNote)
          : DtxVoiceParams.defaults,
      minVelocity: 1,
      maxVelocity: 127,
      assignedMidiNote: assignedMidiNote,
    );
  }

  final bool enabled;
  final DtxVoiceParams voice;
  final int minVelocity; // 1..127
  final int maxVelocity; // 1..127
  final int? assignedMidiNote; // MIDI note 0..127 mapped in 0x16100A -> 0x101A00
  final int altStep; // 0 = Stack, 1..3 = Alternate step
  final bool isSkip; // true when MIDI Assign Note = Skip

  /// Canonical MIDI Assign Note dropdown value: `-1` (Off), `0..127`, or `128` (Skip).
  int get midiAssignNoteValue {
    if (isSkip) return kDtxMidiNoteSkip;
    if (!enabled || assignedMidiNote == null) return kDtxMidiNoteOff;
    return assignedMidiNote!.clamp(0, 127);
  }

  DtxVoiceLayerParams copyWith({
    bool? enabled,
    DtxVoiceParams? voice,
    int? minVelocity,
    int? maxVelocity,
    int? assignedMidiNote,
    bool clearAssignedMidiNote = false,
    int? altStep,
    bool? isSkip,
  }) {
    return DtxVoiceLayerParams(
      enabled: enabled ?? this.enabled,
      voice: voice ?? this.voice,
      minVelocity: (minVelocity ?? this.minVelocity).clamp(1, 127),
      maxVelocity: (maxVelocity ?? this.maxVelocity).clamp(1, 127),
      assignedMidiNote: clearAssignedMidiNote
          ? null
          : (assignedMidiNote ?? this.assignedMidiNote),
      altStep: altStep ?? this.altStep,
      isSkip: isSkip ?? this.isSkip,
    );
  }
}

/// Snapshot of all 4 layers (A/B/C/D) for copy/paste zone clipboard.
class DtxZoneLayerBundle {
  const DtxZoneLayerBundle(this.layers);
  final List<DtxVoiceLayerParams> layers; // length 4
}

// ---------------------------------------------------------------------------
// USER WAVE SAMPLE TABLE ENTRY (001–500) + STATUS & USB SCAN RESULT
// ---------------------------------------------------------------------------

enum WaveSlotStatus {
  defaultSlot('Default'),
  renamed('Renamed'),
  linkedFile('Linked File');

  const WaveSlotStatus(this.label);
  final String label;
}

class WaveScanResult {
  const WaveScanResult({
    required this.wavCount,
    required this.kitCount,
    required this.message,
    this.isError = false,
  });

  final int wavCount;
  final int kitCount;
  final String message;
  final bool isError;
}

class DtxWaveItem {
  DtxWaveItem({
    required this.number,
    String? defaultName,
    this.customName,
    this.linkedFileName,
    this.linkedFilePath,
    this.durationSec = 0.0,
    this.format = '44.1 kHz · 16-bit Mono',
  }) : defaultName =
            defaultName ?? 'UserWave_${number.toString().padLeft(3, '0')}';

  int number; // 1..500
  String defaultName;
  String? customName;
  String? linkedFileName;
  String? linkedFilePath;
  double durationSec;
  String format;

  String get formattedNumber => number.toString().padLeft(3, '0');

  WaveSlotStatus get status {
    if (customName != null && customName!.trim().isNotEmpty) {
      return WaveSlotStatus.renamed;
    }
    if (linkedFileName != null && linkedFileName!.trim().isNotEmpty) {
      return WaveSlotStatus.linkedFile;
    }
    return WaveSlotStatus.defaultSlot;
  }

  /// Active display name shown across Wave List, Kit -> Voice, and Drum Kit.
  String get name {
    if (customName != null && customName!.trim().isNotEmpty) {
      return customName!.trim();
    }
    if (linkedFileName != null && linkedFileName!.trim().isNotEmpty) {
      return linkedFileName!.trim();
    }
    return defaultName;
  }

  set name(String value) {
    final clean = value.trim();
    customName = clean.isEmpty ? null : clean;
  }

  /// Original file name if scanned from USB, otherwise default placeholder name.
  String get originalOrDefaultLabel =>
      (linkedFileName != null && linkedFileName!.trim().isNotEmpty)
          ? linkedFileName!
          : defaultName;

  bool get isEmpty => status == WaveSlotStatus.defaultSlot;

  String get formattedWithName => '$formattedNumber - $name';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'customName': customName,
        'linkedFileName': linkedFileName,
        'linkedFilePath': linkedFilePath,
        'durationSec': durationSec,
        'format': format,
      };
}

// ---------------------------------------------------------------------------
// 5-BAND PARAMETRIC MASTER EQ & MASTER FX / AMBIENCE MODELS
// ---------------------------------------------------------------------------

class EqBandParams {
  EqBandParams({
    required this.label,
    required this.freq,
    required this.minFreq,
    required this.maxFreq,
    this.gain = 0.0,
    this.q = 1.0,
    this.isShelf = false,
  });

  final String label;
  double freq; // Hz
  final double minFreq;
  final double maxFreq;
  double gain; // -12.0 .. +12.0 dB
  double q; // 0.1 .. 12.0
  bool isShelf;

  String get freqLabel {
    if (freq >= 1000) {
      final khz = freq / 1000.0;
      return khz == khz.roundToDouble()
          ? '${khz.round()} kHz'
          : '${khz.toStringAsFixed(1)} kHz';
    }
    return '${freq.round()} Hz';
  }

  String get gainLabel {
    final rounded = gain.round();
    if (rounded == 0) return '0.0 dB';
    return '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB';
  }
}

/// Per-pad DSP Effect state matching Yamaha DTX Touch Effect page
/// (4 tabs: EQ 3-band, Transient, Comp, Insertion).
class PadEffectState {
  // 1. 3-Band Pad EQ
  double eqLowFreq = 100;
  double eqLowGain = 0;
  double eqMidFreq = 1000;
  double eqMidGain = 0;
  double eqMidWidth = 1.2;
  double eqHighFreq = 8000;
  double eqHighGain = 0;

  // 2. Transient
  int transientAttack = 0; // -64 .. +63
  int transientRelease = 0; // -64 .. +63
  String transientSense = 'HighMid'; // High, HighMid, LowMid, Low

  // 3. Pad Compressor
  String compType = 'Compressor';
  int compThreshold = -18; // -48 .. -6 dB
  double compRatio = 4.0; // 1.0 .. 20.0
  int compAttack = 10; // 1 .. 40 ms
  int compRelease = 120; // 10 .. 680 ms
  int compOutputLevel = 100; // 0 .. 127

  // 4. Pad Insertion Effect
  String insertionType = 'No Effect';
  int insertionDepth = 64; // 0 .. 127
}

class MasterFxState {
  String mfxType = 'Compressor';
  int mfxDepth = 64; // 0..127
  bool mfxEnabled = true;

  bool compEnabled = true;
  int compDepth = 50; // 0..127
  int compThreshold = -18; // -48..-6 dB
  double compRatio = 4.0; // 1.0..20.0
  int compOutLvl = 100; // 0..127
}

class AmbienceState {
  bool enabled = true;
  String roomType = 'R3 Hall';
  int realAmbienceAll = 50; // 0..127
  int sendLevel = 45; // Reverb Send for All (0..127)
  int returnLevel = 64; // Reverb Return (0..127)
  int reverbPan = 0; // -64..+63
  int decay = 64; // Legacy alias
  int tone = 0; // -64..+63
  int ambienceEqLowGain = 0; // -12..+12
  int ambienceEqHighGain = 0; // -12..+12

  // Official DTX700 Reverb Block Parameters (dtx700_en_dl_a0.pdf p.12)
  double revTime = 2.0; // 0.3s .. 30.0s
  double initDly = 12.0; // 0.1ms .. 99.3ms
  double revDly = 8.0; // 0.1ms .. 39.5ms
  int hpf = 100; // 20Hz .. 8000Hz
  int lpf = 8000; // 1000Hz .. 20000Hz
  int diffuse = 7; // 0 .. 10
  int density = 3; // 0 .. 4
  int erRev = 0; // -63 (E63>R) .. 0 (E=R) .. +63 (E<R63)
  int fbLevel = 0; // -63 .. +63
  double fbHiDmp = 0.5; // 0.1 .. 1.0

  // Official DTX700 Chorus Block Parameters (dtx700_en_dl_a0.pdf p.12)
  String fx1Type = 'SPX Chorus';
  int fx1SendAll = 32; // Chorus Send All (0..127)
  int fx1SendToAmbience = 20; // Send Chorus -> Reverb (0..127)
  int chorusReturn = 64; // 0..127
  int chorusPan = 0; // -64..+63
  double choLfoSpeed = 1.20; // 0.000Hz .. 39.70Hz
  int choLfoDepth = 48; // 0..127
  int choPmDepth = 36; // 0..127
  int choAmDepth = 20; // 0..127
  int choLfoDiff = 64; // 0..127
  String choInpMode = 'stereo'; // mono / stereo
  int choLFreq = 100; // 32Hz .. 2000Hz
  int choLGain = 0; // -12..+12 dB
  int choMFreq = 1000; // 100Hz .. 10000Hz
  int choMGain = 0; // -12..+12 dB
  double choMWidth = 1.2; // 0.1..12.0
  int choHFreq = 8000; // 500Hz .. 16000Hz
  int choHGain = 0; // -12..+12 dB
  double choDlyOfst = 12.0; // 0.0ms .. 50.0ms
  int choFbLevel = 0; // -63..+63

  // Official DTX700 Variation Block Parameters (dtx700_en_dl_a0.pdf p.11–15)
  String fx2Type = 'Compressor';
  int fx2SendAll = 24; // Variation Send All (0..127)
  int fx2SendToAmbience = 15; // Send Variation -> Reverb (0..127)
  int varSendToChorus = 0; // Send Variation -> Chorus (0..127)
  int varReturn = 64; // 0..127
  int varPan = 0; // -64..+63
  final Map<String, int> varParamValues = <String, int>{};

  AmbienceState clone() {
    final c = AmbienceState()
      ..enabled = enabled
      ..roomType = roomType
      ..realAmbienceAll = realAmbienceAll
      ..sendLevel = sendLevel
      ..returnLevel = returnLevel
      ..reverbPan = reverbPan
      ..decay = decay
      ..tone = tone
      ..ambienceEqLowGain = ambienceEqLowGain
      ..ambienceEqHighGain = ambienceEqHighGain
      ..revTime = revTime
      ..initDly = initDly
      ..revDly = revDly
      ..hpf = hpf
      ..lpf = lpf
      ..diffuse = diffuse
      ..density = density
      ..erRev = erRev
      ..fbLevel = fbLevel
      ..fbHiDmp = fbHiDmp
      ..fx1Type = fx1Type
      ..fx1SendAll = fx1SendAll
      ..fx1SendToAmbience = fx1SendToAmbience
      ..chorusReturn = chorusReturn
      ..chorusPan = chorusPan
      ..choLfoSpeed = choLfoSpeed
      ..choLfoDepth = choLfoDepth
      ..choPmDepth = choPmDepth
      ..choAmDepth = choAmDepth
      ..choLfoDiff = choLfoDiff
      ..choInpMode = choInpMode
      ..choLFreq = choLFreq
      ..choLGain = choLGain
      ..choMFreq = choMFreq
      ..choMGain = choMGain
      ..choMWidth = choMWidth
      ..choHFreq = choHFreq
      ..choHGain = choHGain
      ..choDlyOfst = choDlyOfst
      ..choFbLevel = choFbLevel
      ..fx2Type = fx2Type
      ..fx2SendAll = fx2SendAll
      ..fx2SendToAmbience = fx2SendToAmbience
      ..varSendToChorus = varSendToChorus
      ..varReturn = varReturn
      ..varPan = varPan;
    c.varParamValues.addAll(varParamValues);
    return c;
  }
}

// ---------------------------------------------------------------------------
// A. KIT MENU SUB-STATES
// ---------------------------------------------------------------------------

class KitCommonState {
  int volume = 110;
  int tempo = 120;
  String trgSetupLink = 'Off';
  String iconMode = 'Voice';
  int presetKitNumber = 1; // 1..50 from kDtxPresetKitList
  bool usingPresetKit = false; // false = User Kit U01-U60 when loaded

  // DTX Touch KIT MODIFIER 3 big knobs (0..127)
  int modifierAmbience = 50;
  int modifierComp = 45;
  int modifierEffect = 30;

  // DTX Touch Advance Kit Edit Common params
  bool effectKnobSwitch = true;
  String knobCurveType = 'Normal';
  String voiceLayerSwitch = 'Stack'; // Stack / Alternate
  bool voiceHoldMode = false;
  String layerMixType = 'Normal';

  // Acoustic Snare Buzz & Shell Resonance Simulation (Yamaha DTX700 Kit Common)
  int snareBuzzDepth = 36; // 0..127
  int snareBuzzTone = 0; // -64..+63
  int snareBuzzSens = 64; // 0..127
  int resonanceDepth = 32; // 0..127
  int resonanceDecay = 0; // -64..+63
}

/// Single Groove Check / Rhythm Gate timing hit measurement.
class TrainingHitSample {
  const TrainingHitSample({
    required this.padLabel,
    required this.deltaMs,
    required this.velocity,
    required this.inGate,
    required this.timestamp,
  });

  final String padLabel;
  final int deltaMs; // Negative = Early, 0 = Just, Positive = Late
  final int velocity; // 1..127
  final bool inGate;
  final DateTime timestamp;
}

/// Authentic Yamaha DTX700 Training Mode: Groove Check & Rhythm Gate + Measure Break.
class TrainingState {
  /// `0` = Groove Check (timing & dynamics meter), `1` = Rhythm Gate (window gate).
  int mode = 0;
  bool enabled = false;

  /// `'Easy'` (±60ms), `'Normal'` (±35ms), `'Strict'` (±18ms).
  String gateDifficulty = 'Normal';

  // Measure Break (Play N bars with click -> Mute click for M bars)
  bool measureBreakActive = false;
  int playBars = 4; // 1..8
  int breakBars = 1; // 1..4
  int barCounter = 0;

  int lastDeltaMs = 0;
  int lastVelocity = 0;
  String lastPadLabel = '-';
  bool lastInGate = true;
  int totalHits = 0;
  int inGateHits = 0;
  int _sumAbsDeltaMs = 0;
  final List<TrainingHitSample> history = <TrainingHitSample>[];

  int get gateWindowMs => switch (gateDifficulty) {
        'Easy' => 60,
        'Strict' => 18,
        _ => 35,
      };

  bool get isInBreakBar {
    if (!measureBreakActive) return false;
    final cycle = (playBars.clamp(1, 8) + breakBars.clamp(1, 4));
    return (barCounter % cycle) >= playBars.clamp(1, 8);
  }

  double get accuracyPercent =>
      totalHits == 0 ? 100.0 : (inGateHits / totalHits) * 100.0;

  double get avgAbsDeltaMs =>
      totalHits == 0 ? 0.0 : _sumAbsDeltaMs / totalHits;

  int get velocityConsistencyPercent {
    if (history.length < 2) return 100;
    final avg = history.fold<int>(0, (s, e) => s + e.velocity) / history.length;
    final meanDev = history.fold<double>(
          0.0,
          (s, e) => s + (e.velocity - avg).abs(),
        ) /
        history.length;
    return (100.0 - (meanDev / 64.0) * 100.0).round().clamp(0, 100);
  }

  void recordHit(TrainingHitSample sample) {
    lastDeltaMs = sample.deltaMs;
    lastVelocity = sample.velocity;
    lastPadLabel = sample.padLabel;
    lastInGate = sample.inGate;
    totalHits++;
    if (sample.inGate) inGateHits++;
    _sumAbsDeltaMs += sample.deltaMs.abs();
    history.insert(0, sample);
    if (history.length > 24) {
      history.removeRange(24, history.length);
    }
  }

  void resetStats() {
    lastDeltaMs = 0;
    lastVelocity = 0;
    lastPadLabel = '-';
    lastInGate = true;
    totalHits = 0;
    inGateHits = 0;
    _sumAbsDeltaMs = 0;
    barCounter = 0;
    history.clear();
  }
}

/// Authentic Yamaha DTX700 `Kit -> Pad Song` phrase trigger assignment per pad.
class PadSongAssignment {
  PadSongAssignment({
    this.enabled = false,
    this.songNumber = 1,
    this.playMode = 'Play',
    this.volume = 100,
    this.velocitySwitch = false,
  });

  bool enabled;
  int songNumber; // 1..63
  String playMode; // 'Play', 'Chase', 'Cutoff', 'Repeat'
  int volume; // 0..127
  bool velocitySwitch;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'songNumber': songNumber,
        'playMode': playMode,
        'volume': volume,
        'velocitySwitch': velocitySwitch,
      };

  static PadSongAssignment fromJson(Map<String, dynamic> m) =>
      PadSongAssignment(
        enabled: m['enabled'] == true,
        songNumber: (m['songNumber'] as num?)?.toInt().clamp(1, 63) ?? 1,
        playMode: (m['playMode'] as String?) ?? 'Play',
        volume: (m['volume'] as num?)?.toInt().clamp(0, 127) ?? 100,
        velocitySwitch: m['velocitySwitch'] == true,
      );
}

class KitMidiAssignState {
  /// MessageType: `'Note'`, `'CC'`, `'PC'`, `'Start'`, `'Continue'`, `'Stop'`.
  String messageType = 'Note';

  /// Note Trigger Mode: `'Stack'`, `'Alternate'`, `'Hold'`.
  String mode = 'Stack';

  /// Active layer MIDI Note (`-1` = Off, `0..127` = C-2..G8, `128` = Skip).
  int note = 38;
  int midiCh = 10; // 1..16
  double gateTime = 0.2; // 0.0s .. 9.9s
  bool rcvKeyOff = false; // on / off
  String trgLink = 'Off'; // 'Off', '1'..'8'
  int maskTime = 0; // 0..64
  int velLimitLo = 1; // 1..127
  int velLimitHi = 127; // 1..127
  int velCrossFade = 0; // 0..127
  int trgVel = 0; // 0 = variable, 1..127 = fix 1..127
  String trgMonoPoly = 'Poly'; // 'Mono' / 'Poly'
  int trgAltGrp = 0; // 0 = off, 1..15

  // CC (Control Change) parameters
  int ccNo = 1; // 001..095
  int ccVal = 64; // 0..127

  // PC (Program Change) parameters
  int pcMsb = -1; // -1 = off, 0..127
  int pcLsb = -1; // -1 = off, 0..127
  int pcNumber = 1; // 1..128

  KitMidiAssignState clone() {
    return KitMidiAssignState()..copyFrom(this);
  }

  void copyFrom(KitMidiAssignState other) {
    messageType = other.messageType;
    mode = other.mode;
    note = other.note;
    midiCh = other.midiCh;
    gateTime = other.gateTime;
    rcvKeyOff = other.rcvKeyOff;
    trgLink = other.trgLink;
    maskTime = other.maskTime;
    velLimitLo = other.velLimitLo;
    velLimitHi = other.velLimitHi;
    velCrossFade = other.velCrossFade;
    trgVel = other.trgVel;
    trgMonoPoly = other.trgMonoPoly;
    trgAltGrp = other.trgAltGrp;
    ccNo = other.ccNo;
    ccVal = other.ccVal;
    pcMsb = other.pcMsb;
    pcLsb = other.pcLsb;
    pcNumber = other.pcNumber;
  }
}

class KitMidiTgSwState {
  bool tgSwitch = true;
  bool midiSwitch = true;
}

class KitMidiOtherState {
  bool transmit = true;
  int volume = 100;
  int pan = 0;
  int msb = 125;
  int lsb = 1;
  int pc = 1;
  int varSend = 0;
  int choSend = 0;
  int revSend = 40;
  int ccNo = 1;
  int ccVal = 64;
}

class KitEffectMixerState {
  int varReturn = 64;
  int varPan = 0;
  int varToRev = 0;
  int varToCho = 0;
  int choSend = 0;
  int choReturn = 64;
  int choPan = 0;
  int choToRev = 0;
  int revSend = 40;
  int revReturn = 64;
  int revPan = 0;
}

class KitEffectTypesState {
  String varCategory = 'C&E';
  String varType = 'Compressor';
  String chorusType = 'SPX Chorus';
  String reverbType = 'SPX Hall';
}

class KitEq4BandState {
  int lowGain = 0;
  int lowFreq = 80;
  double lowQ = 1.0;
  String lowShape = 'Shelving';

  int lowMidGain = 0;
  int lowMidFreq = 400;
  double lowMidQ = 1.0;

  int highMidGain = 0;
  int highMidFreq = 2500;
  double highMidQ = 1.0;

  int highGain = 0;
  int highFreq = 8000;
  double highQ = 1.0;
  String highShape = 'Shelving';
}

class KitPadCtrlState {
  String padCtrlType = 'Normal';
  String hhFunc = 'Hi-Hat';
  int hhMidiCh = 10;
  String hhMidiType = 'CC4 (Foot)';
  bool snareOnOff = true;
  int snaresAdjust = 0;
  int snareBuzz = 20;
  int resonanceLevel = 25;
}

// ---------------------------------------------------------------------------
// B. SONG MENU STATE
// ---------------------------------------------------------------------------

class SongMenuState {
  bool loop = true;
  int tempo = 120;
  String name = 'Demo 01';
  int songNumber = 1; // 1..63 from kDtxSongList

  bool transmit = true;
  int volume = 100;
  int pan = 0;
  int msb = 0;
  int lsb = 0;
  int pc = 1;
  int varSend = 0;
  int choSend = 20;
  int revSend = 40;

  int usedKb = 48;
  int totalKb = 512;
  int userSongsCount = 3;
}

// ---------------------------------------------------------------------------
// C. UTILITY MENU STATE
// ---------------------------------------------------------------------------

class UtilityMenuState {
  // a. General
  int masterVolume = 115; // 0..127 (F0 7F 7F 04 01 00 mm F7)
  double masterTune = 440.0; // Legacy Hz mirror
  double masterTuneCents = 0.0; // -102.4 .. +102.3 cent
  int panDepth = 100; // 0..127
  String auxOutSel = 'Phones'; // Phones / L&R / All
  int playCount = 0; // 0 = off, 1..99
  String autoPowerOff = '30'; // off, 5, 10, 15, 30, 60, 120 (min)
  String lcdMode = 'Normal'; // Normal / Large / Contrast
  int lcdContrast = 8; // 1..16

  int masterEqPreset = 1; // 1..5 from kDtxMasterEqList
  int lowGain = 0;
  int lowFreq = 80;
  double lowQ = 1.0;
  String lowShape = 'Shelving';
  int midGain = 0;
  int midFreq = 1000;
  double midQ = 1.0;
  int highGain = 0;
  int highFreq = 8000;
  double highQ = 1.0;
  String highShape = 'Shelving';

  // b. Pad
  String padFunc = 'off'; // off, inc, dec, click, strt/stop, CC01..CC95
  int padFuncCcCh = 10; // 1..16
  int padFuncCcVal = 64; // 0..127
  int footClosePos = 0; // -32..+32
  int footSplashSens = 0; // 0 = off, 1..127
  int hhKickVelSens = 64; // 1..127
  int cymbalChokeRate = 64; // 1..127
  int hhHalfOpenOffset = 0; // -32..+32 (Hi-Hat Half-Open Calibration Offset)

  // c. Effect SW (Global Bypass Switches: Enable / Disable)
  bool variationOn = true;
  bool chorusOn = true;
  bool reverbOn = true;
  bool snareBuzzOn = true;
  bool resonanceOn = true;
  bool masterEqOn = true;

  // d. MIDI
  String midiInOut = 'USB'; // USB / MIDI
  String thruPort = 'off'; // off / MIDI / USB
  bool localCtrl = true; // on / off
  String midiSync = 'int'; // int / ext / auto
  bool clockOut = false; // on / off
  bool seqCtrl = true; // Legacy bool mirror
  String seqCtrlMode = 'in/out'; // off / in / out / in/out
  bool merge = false; // on / off
  bool rcv10ch = true; // on / off
  bool rcvPc = true; // on / off
  bool rcvPc10ch = true; // on / off
  bool polyAfter = true; // on / off
  bool sendHh = true; // on / off
  int deviceNo = 1; // 1..16 numeric mirror
  String deviceNoMode = '1'; // 1..16 / all / off

  // e. MIDI Filter & Note Map Presets (RX / TX Filtering + Note Remap)
  bool rxNotes = true;
  bool rxControlChange = true;
  bool rxProgramChange = true;
  bool rxPitchBend = true;
  bool rxPolyAftertouch = true;
  bool rxRealtime = true;
  bool txNotes = true;
  bool txControlChange = true;
  bool txProgramChange = true;
  String midiNoteMapPreset = 'DTX700 Default';

  bool powerOnAuto = false;

  // DTX Touch Extended Utility Parameters
  final Map<String, int> groupOutputLevels = <String, int>{
    'Kick': 100,
    'Snare': 100,
    'Tom': 100,
    'HiHat': 100,
    'Crash': 100,
    'Ride': 100,
    'Misc': 100,
  };
  bool clickOutLR = false;
  bool clickOutPhones = true;
  bool clickOutUsb = false;
  String humanize = 'Off'; // Off, 1, 2
  int auxVolume = 100;
  int usbVolume = 100;
  int recVolume = 100;
  int songVolume = 100;
  int xstickAdjust = 0; // -64..+63
  int snarePosition = 0; // -64..+63
  int ridePosition = 0; // -64..+63
  int outputGainLR = 0; // -18..+18 dB
  int outputGainPhones = 0; // -18..+18 dB
  int outputGainUsb = 0; // -18..+18 dB
  int hiHatPitchUp = 0; // 0..127
  String midiNoteMap = 'DTX700';
  String auxInputMode = 'Stereo';
  String usbInputMode = 'Stereo';
  bool sendAuxToPhones = true;
  bool sendAuxToLR = true;
  bool sendAuxToUsb = false;
  bool sendUsbToPhones = true;
  bool sendUsbToLR = true;
  bool sendUsbToUsb = false;
  int guideOutputLevel = 90;
  int auxInGainDb = 0; // 0, +6, +12
  String language = 'Indonesia';
}

// ---------------------------------------------------------------------------
// D. TRIGGER MENU STATE (20 PRESETS × 12 PHYSICAL PADS + 46 OFFICIAL PAD TYPES)
// ---------------------------------------------------------------------------

/// Official Yamaha DTX700 Velocity Curves in module order (`Loud2`..`hard2` +
/// custom curves `C1`–`C10`, `spline`, `fix`).
const List<String> kDtxTriggerCurves = <String>[
  'Loud2',
  'Loud1',
  'normal',
  'hard1',
  'hard2',
  'C1',
  'C2',
  'C3',
  'C4',
  'C5',
  'C6',
  'C7',
  'C8',
  'C9',
  'C10',
  'spline',
  'fix',
];

/// Complete 46 official Yamaha DTX700 Pad / Trigger Types + `--: OFF`.
const List<String> kDtxOfficialPadTypes = <String>[
  'KP125W/KP125',
  'KP100',
  'KP65',
  'KU100',
  'XP120/100 Snare',
  'XP100/100 Tom',
  'XP80 Snare',
  'XP80 Tom',
  'XP70 Snare',
  'XP70 Tom',
  'XP120/100/80 Snare',
  'XP80/70 Tom',
  'TP120/100 Snare',
  'TP120/100 Tom',
  'TP70S Snare',
  'TP70S Tom',
  'TP70S HiHat',
  'TP70',
  'TP65S Snare',
  'TP65S Tom',
  'TP65S Hat',
  'TP65',
  'PCY 155',
  'PCY 135',
  'PCY 150S',
  'PCY 130S',
  'PCY 130S/130',
  'PCY 100',
  'PCY 100 Hat',
  'PCY 90',
  'PCY65S/65',
  'PCY155/135',
  'RHH135',
  'RHH130',
  'DT50S(S) Snare',
  'DT50S(S) Tom',
  'DT50S(S) LoTom',
  'DT50K',
  'DT Snare',
  'DT HiTom',
  'DT LoTom',
  'DT Kick',
  'TRG Snare',
  'TRG HiTom',
  'TRG LoTom',
  'TRG Kick',
  '--: OFF',
];

/// 12 Physical Yamaha DTX700 Trigger Inputs (`0x21 0x00 .. 0x21 0x0B`).
const List<String> kDtxTriggerPadNames = <String>[
  'Snare (In 1)',
  'Tom1 / Pad3 (In 2)',
  'Tom2 / Pad5 (In 3)',
  'Tom3 / Pad7 (In 4)',
  'Ride (In 5)',
  'Crash1 (In 6)',
  'Crash2 (In 7)',
  'Hi-Hat (In 8)',
  'Kick (In 9)',
  'Pad10 (In 10)',
  'Pad11 (In 11)',
  'Pad12/HHKick (In 12)',
];

/// Complete per-pad Trigger Settings stored inside each of the 20 Trigger Setups,
/// serializing directly to/from the live 22-byte Yamaha DTX700 `0x21 <pad> 00` block.
class TriggerPadSettings {
  TriggerPadSettings({
    this.padType = 'XP80 Snare',
    this.velCurve = 'normal',
    this.gain = 50,
    this.rejectTime = 16,
    this.minLevel = 4,
    this.maxLevel = 99,
    this.minVelocity = 1,
    this.maxVelocity = 127,
    this.waitTimeHeadBow = 4,
    this.waitTimeOpenEdgeOffset = 0,
    this.waitTimeCloseCupOffset = 0,
    this.sensHeadBow = 50,
    this.sensOpenEdge = 50,
    this.sensCloseCup = 50,
    this.noiseFltrTbl = 2,
    this.rejectLevelAll = 10,
    this.rejectLevelSpecific = 15,
    this.crosstalkFrom = 'Kick',
    this.rimGain = 50,
    this.hrBalance = 0,
  });

  String padType;
  String velCurve;
  int gain;
  int rejectTime;
  int minLevel;
  int maxLevel;
  int minVelocity;
  int maxVelocity;
  int waitTimeHeadBow;
  int waitTimeOpenEdgeOffset;
  int waitTimeCloseCupOffset;
  int sensHeadBow;
  int sensOpenEdge;
  int sensCloseCup;
  int noiseFltrTbl;
  int rejectLevelAll;
  int rejectLevelSpecific;
  String crosstalkFrom;
  int rimGain;
  int hrBalance;

  TriggerPadSettings clone() => TriggerPadSettings(
        padType: padType,
        velCurve: velCurve,
        gain: gain,
        rejectTime: rejectTime,
        minLevel: minLevel,
        maxLevel: maxLevel,
        minVelocity: minVelocity,
        maxVelocity: maxVelocity,
        waitTimeHeadBow: waitTimeHeadBow,
        waitTimeOpenEdgeOffset: waitTimeOpenEdgeOffset,
        waitTimeCloseCupOffset: waitTimeCloseCupOffset,
        sensHeadBow: sensHeadBow,
        sensOpenEdge: sensOpenEdge,
        sensCloseCup: sensCloseCup,
        noiseFltrTbl: noiseFltrTbl,
        rejectLevelAll: rejectLevelAll,
        rejectLevelSpecific: rejectLevelSpecific,
        crosstalkFrom: crosstalkFrom,
        rimGain: rimGain,
        hrBalance: hrBalance,
      );

  /// Encode into exact 22-byte Yamaha DTX700 `0x21 <pad> 00` hardware payload.
  List<int> toHardwarePayload22() {
    final ptIdx = kDtxOfficialPadTypes.indexOf(padType);
    final cIdx = kDtxTriggerCurves.indexWhere(
      (c) => c.toLowerCase() == velCurve.toLowerCase(),
    );
    return <int>[
      (ptIdx < 0 ? 4 : ptIdx).clamp(0, 127), // 0: PadType
      1, // 1: Rim/Zone sub-type
      (cIdx < 0 ? 2 : cIdx).clamp(0, 127), // 2: Velocity Curve
      minLevel.clamp(1, 99), // 3: MinLevel
      maxLevel.clamp(1, 100), // 4: MaxLevel
      minVelocity.clamp(1, 127), // 5: MinVelocity
      maxVelocity.clamp(1, 127), // 6: MaxVelocity
      0, // 7: Curve Offset
      gain.clamp(0, 99), // 8: Gain
      rejectTime.clamp(0, 99), // 9: RejectTime
      waitTimeHeadBow.clamp(0, 32), // 10: WaitTime
      sensHeadBow.clamp(0, 99), // 11: Sens Head/Bow
      sensOpenEdge.clamp(0, 99), // 12: Sens Rim/Edge
      rejectLevelAll.clamp(0, 99), // 13: Crosstalk Reject All
      noiseFltrTbl.clamp(0, 10), // 14: Noise Filter
      (waitTimeOpenEdgeOffset + 16).clamp(0, 32), // 15: WaitTime OpenEdge
      (waitTimeCloseCupOffset + 16).clamp(0, 32), // 16: WaitTime CloseCup
      rimGain.clamp(0, 99), // 17: Rim Gain
      (hrBalance + 32).clamp(0, 64), // 18: H/R Balance
      sensCloseCup.clamp(0, 99), // 19: Sens Close/Cup
      rejectLevelSpecific.clamp(0, 99), // 20: Crosstalk Specific
      0, // 21: Reserved
    ];
  }

  /// Decode from exact 22-byte Yamaha DTX700 `0x21 <pad> 00` hardware payload.
  void applyHardwarePayload22(List<int> b) {
    if (b.length < 14) return;
    final ptIdx = b[0].clamp(0, kDtxOfficialPadTypes.length - 1);
    padType = kDtxOfficialPadTypes[ptIdx];
    final cIdx = b[2].clamp(0, kDtxTriggerCurves.length - 1);
    velCurve = kDtxTriggerCurves[cIdx];
    minLevel = b[3].clamp(1, 99);
    maxLevel = b[4].clamp(minLevel, 99);
    minVelocity = b[5].clamp(1, 127);
    maxVelocity = b[6].clamp(minVelocity, 127);
    gain = b[8].clamp(0, 99);
    rejectTime = b[9].clamp(0, 99);
    waitTimeHeadBow = b[10].clamp(0, 32);
    sensHeadBow = b[11].clamp(0, 99);
    sensOpenEdge = b[12].clamp(0, 99);
    rejectLevelAll = b[13].clamp(0, 99);
    if (b.length >= 21) {
      noiseFltrTbl = b[14].clamp(0, 10);
      rimGain = b[17].clamp(0, 99);
      hrBalance = (b[18] - 32).clamp(-32, 32);
      sensCloseCup = b[19].clamp(0, 99);
      rejectLevelSpecific = b[20].clamp(0, 99);
    }
  }
}

/// One of the 20 Yamaha DTX700 Trigger Setups (`01`–`20`), owning its own
/// ASCII `name` and independent `TriggerPadSettings` for all 12 pads (`0..11`).
class TriggerSetupSlot {
  TriggerSetupSlot({
    required this.number,
    required this.name,
    required this.pads,
  });

  final int number; // 1..20
  String name;
  final List<TriggerPadSettings> pads; // length 12
}

class TriggerMenuState {
  int setupPresetNumber = 1; // 1..20 from kDtxTriggerSetupList
  String setupName = 'Normal';
  String velCurve = 'normal'; // Loud2, Loud1, normal, hard1, hard2, C1..C10, spline, fix
  String padType = 'XP80 Snare';
  int gain = 40;
  int rejectTime = 16;
  int minLevel = 4;
  int maxLevel = 99;
  int minVelocity = 1;
  int maxVelocity = 127;
  int waitTimeHeadBow = 4;
  int waitTimeOpenEdgeOffset = 0;
  int waitTimeCloseCupOffset = 0;
  int sensHeadBow = 50;
  int sensOpenEdge = 50;
  int sensCloseCup = 50;
  int noiseFltrTbl = 2;
  int rejectLevelAll = 10;
  int rejectLevelSpecific = 15;
  String crosstalkFrom = 'Kick';

  // DTX Touch Extended Trigger Parameters
  String inputModeTom1Pad3 = 'paired'; // separate / paired
  String inputModeTom2Pad5 = 'paired';
  String inputModeTom3Pad7 = 'paired';
  String inputModeKickPad13 = 'separate';
  int rimGain = 50; // 0..99
  int hrBalance = 0; // -32..+32
  int curveX1 = 32;
  int curveY1 = 42;
  int curveX2 = 96;
  int curveY2 = 108;
  final Map<String, int> crosstalkLevels = <String, int>{
    'Snare': 10,
    'Tom1': 12,
    'Pad3': 8,
    'Tom2': 12,
    'Pad5': 8,
    'Tom3': 12,
    'Pad7': 8,
    'Ride': 15,
    'Crash1': 15,
    'Crash2': 15,
    'HiHat': 12,
    'Kick': 20,
    'Pad13': 10,
    'Pad14': 10,
  };
}

// ---------------------------------------------------------------------------
// E. CLICK MENU STATE
// ---------------------------------------------------------------------------

class ClickBeatCategoryState {
  ClickBeatCategoryState({
    this.volume = 100,
    this.voiceCategory = 10,
    this.voiceNumber = 59,
    this.tuning = 0.0,
  });

  int volume;
  int voiceCategory;
  int voiceNumber;
  double tuning;
}

class ClickMenuState {
  bool running = false;
  int tempo = 120;
  String timeSignature = '4/4';
  String voice = 'Metronome';
  String outputSel = 'Phones Only';
  bool midiIn = false;
  bool midiOut = true;
  // Isolated GM Metronome Click (33) & Metronome Bell (34) on dedicated Ch 16
  int midiNoteAcc = 34;
  int midiNote = 33;
  int currentBeat = 0;
  int countOffBarsRemaining = 0;

  // Isolated 3-mode Click sound source selector
  ClickSourceMode sourceMode = ClickSourceMode.dtxMetronome;

  // Active subdivision monitor ('Accent', 'Note 4th', 'Note 8th', 'Note 16th', 'Triplet')
  String activeSubdivision = 'Note 4th';

  // DTX Touch Extended Click Parameters
  String soundSet = 'Standard';
  int beat = 4; // 1..16
  String countOff = 'Off'; // Off, 1, 2
  int humanVoiceVolume = 90;
  String humanVoiceMode = '1'; // 1, 2
  final Map<String, ClickBeatCategoryState> beatCategories =
      <String, ClickBeatCategoryState>{
    'Accent': ClickBeatCategoryState(volume: 115, voiceCategory: 10, voiceNumber: 59),
    'Note 4th': ClickBeatCategoryState(volume: 95, voiceCategory: 10, voiceNumber: 60),
    'Note 8th': ClickBeatCategoryState(volume: 70, voiceCategory: 10, voiceNumber: 62),
    'Note 16th': ClickBeatCategoryState(volume: 55, voiceCategory: 10, voiceNumber: 62),
    'Triplet': ClickBeatCategoryState(volume: 65, voiceCategory: 10, voiceNumber: 61),
  };
}

// ---------------------------------------------------------------------------
// F. WAVE MENU STATE
// ---------------------------------------------------------------------------

class WaveMenuState {
  String name = 'UserWave_001';
  String playMode = 'OneShot';
  int start = 0;
  int loopPoint = 0;
  int end = 44100;
  int decay = 0;
  int hhCtrlSens = 0;
  double normalizeRatio = 97.0;
  String assignPadId = 'Pad11Hd';
  double usedMb = 4.2;
  static const double totalMb = 64.0;
  int userWaveCount = 0;
}

// ---------------------------------------------------------------------------
// G. FILE MENU STATE
// ---------------------------------------------------------------------------

class FileMenuState {
  String fileType = 'All Kit (.kit700)';
  String fileName = 'FACTORY.kit700';
  String renameTarget = 'MY_KITS.kit700';
  double usbUsedMb = 12.4;
  double usbTotalMb = 1024.0;
}

// ---------------------------------------------------------------------------
// UNDO / REDO & REVERT EDIT SNAPSHOT
// ---------------------------------------------------------------------------

class _StudioEditSnapshot {
  _StudioEditSnapshot({
    required this.label,
    required this.kitIndex,
    required this.activeKitRecordCopy,
    required this.scratchVoices,
    required this.noteLayers,
    required this.padMuffling,
    required this.kitVolume,
    required this.kitTempo,
    required this.modifierAmbience,
    required this.modifierComp,
    required this.modifierEffect,
    required this.voiceLayerSwitch,
    required this.masterEqGains,
    required this.masterEqFreqs,
    required this.masterEqQs,
    required this.masterEqShelf,
    required this.phonesEqGains,
    required this.phonesEqFreqs,
    required this.phonesEqQs,
    required this.phonesEqShelf,
    required this.customPadNamesForActiveKit,
  });

  final String label;
  final int kitIndex;
  final Uint8List? activeKitRecordCopy;
  final Map<int, DtxVoiceParams> scratchVoices;
  final Map<int, List<DtxVoiceLayerParams>> noteLayers;
  final Map<int, int> padMuffling;
  final int kitVolume;
  final int kitTempo;
  final int modifierAmbience;
  final int modifierComp;
  final int modifierEffect;
  final String voiceLayerSwitch;
  final List<double> masterEqGains;
  final List<double> masterEqFreqs;
  final List<double> masterEqQs;
  final List<bool> masterEqShelf;
  final List<double> phonesEqGains;
  final List<double> phonesEqFreqs;
  final List<double> phonesEqQs;
  final List<bool> phonesEqShelf;
  final Map<String, String> customPadNamesForActiveKit;
}

// ---------------------------------------------------------------------------
// UNIFIED STUDIO CONTROLLER
// ---------------------------------------------------------------------------

class Dtx700StudioController extends ChangeNotifier {
  Dtx700StudioController({
    required this.midi,
    ExternalWavSamplerController? sampler,
    Kit700Container? initialContainer,
    String? initialKitPath,
    this.persistWaveNames = true,
    String? waveNamesFilePath,
    String? projectStateFilePath,
    this.kitAutoLoadDelay = const Duration(milliseconds: 120),
    this.voicePreviewDelay = const Duration(milliseconds: 30),
  })  : sampler = sampler ?? ExternalWavSamplerController(),
        _ownsSampler = sampler == null,
        _container = initialContainer,
        _kitPath = initialKitPath,
        _waveNamesFilePath = waveNamesFilePath,
        _projectStateFilePath = projectStateFilePath,
        _selectedKitIndex =
            (initialContainer != null && initialContainer.records.isNotEmpty)
                ? 0
                : -1 {
    this.sampler.addListener(notifyListeners);
    UiLayoutConfig.mode.addListener(notifyListeners);
    _initWaveLibrary();
    _initTriggerSetups();
    if (persistWaveNames) {
      loadWaveNamesFromDisk();
      loadProjectStateFromDisk();
      unawaited(UiLayoutConfig.loadFromPreferences());
    }
    _syncCommonFromActiveKit();
    if (activeKitRecord != null) {
      _parseLayersFromKitRecord(activeKitRecord!);
    }
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();

    // Wire two-way MIDI listeners from hardware module -> app!
    midi.onIncomingProgramChange = selectKitFromHardware;
    midi.onIncomingBankProgramChange = selectKitFromHardwareWithBank;
    midi.onIncomingNoteOn = handleIncomingPadHit;
    midi.onIncomingHiHatControl = handleIncomingHiHatControl;
    midi.onAutoConnected = handleMidiAutoConnected;
  }

  final Dtx700MidiController midi;
  final ExternalWavSamplerController sampler;
  final bool _ownsSampler;
  final Map<String, int> _savedPreMuteVolumes = <String, int>{};
  final bool persistWaveNames;
  final String? _waveNamesFilePath;
  final String? _projectStateFilePath;

  /// Stabilization delay (~100ms, matching DTXTools_700.exe) between Kit Select
  /// Program Change and automatic Bulk Dump Request of the newly selected kit.
  final Duration kitAutoLoadDelay;

  /// Delay (~30ms) after sending Voice Assign SysEx so physical Yamaha DTX700
  /// loads the newly selected voice before the single audition Note-On fires.
  final Duration voicePreviewDelay;
  int _voicePreviewSeq = 0;
  final Set<String> _flashingZoneIds = <String>{};
  final Map<String, int> _flashingZoneVelocity = <String, int>{};
  final Map<String, Timer> _zoneFlashTimers = <String, Timer>{};

  bool isZoneFlashing(String zoneId) => _flashingZoneIds.contains(zoneId);
  bool isAnyZoneFlashing(Iterable<String> zoneIds) =>
      zoneIds.any(_flashingZoneIds.contains);
  int zoneFlashVelocity(String zoneId) => _flashingZoneVelocity[zoneId] ?? 0;

  void _flashZoneActivity(String zoneId, int velocity) {
    _flashingZoneIds.add(zoneId);
    _flashingZoneVelocity[zoneId] = velocity.clamp(1, 127);
    _zoneFlashTimers[zoneId]?.cancel();
    _zoneFlashTimers[zoneId] = Timer(const Duration(milliseconds: 220), () {
      _flashingZoneIds.remove(zoneId);
      _flashingZoneVelocity.remove(zoneId);
      _zoneFlashTimers.remove(zoneId);
      notifyListeners();
    });
  }

  /// Resolve the exact active hardware MIDI Note (`13..94`) for [zoneId] and
  /// [layerIndex] (`0=A..3=D`), honoring live `0x16100A` assignments first so
  /// Vol/Pan/Send SysEx ALWAYS targets the true note on the DTX700 module
  /// (whether Factory Voice or User Wave `.wav`)!
  int resolvedNoteForZoneLayer(String zoneId, int layerIndex) {
    final zone = findPadZoneById(zoneId);
    final idx = layerIndex.clamp(0, 3);
    final layers = layersForNote(zone.defaultMidiNote);
    final assigned = layers[idx].assignedMidiNote;
    if (assigned != null &&
        assigned >= kMinVoiceMidiNote &&
        assigned <= kMaxVoiceMidiNote) {
      return assigned;
    }
    return zone.defaultMidiNote;
  }

  /// Find the physical DTX700 Pad Zone corresponding to an incoming [midiNote],
  /// checking live `0x16100A` assigned Layer notes first and falling back to
  /// `kAll36PadZones` defaults.
  DtxPadZone? findZoneForMidiNote(int midiNote) {
    for (final z in kAll36PadZones) {
      final layers = _noteLayers[z.defaultMidiNote];
      if (layers != null &&
          layers.any((l) => l.enabled && l.assignedMidiNote == midiNote)) {
        return z;
      }
    }
    for (final z in kAll36PadZones) {
      if (z.defaultMidiNote == midiNote) return z;
    }
    return null;
  }

  int _padHitRevision = 0;
  int get padHitRevision => _padHitRevision;

  // Auto-Connect MIDI & Auto-Sync preferences (persisted in project state JSON)
  bool _autoConnectLastMidiDevice = true;
  bool _autoReceiveKitOnConnect = true;
  bool _autoSyncParameterChanges = true;
  bool _suppressStartupChecklistWhenAllGreen = false;
  bool _hasReceivedKitThisSession = false;
  bool _isAutoLoadingKit = false;
  String? _lastAutoLoadStatus;
  Timer? _kitAutoLoadDebounceTimer;
  int _autoLoadGeneration = 0;
  int _clickNextBeatIndex = 0;

  /// Count of total enabled layers across all 36 zones in the active kit
  /// (useful for Quick Setup Checklist status badge).
  int get activeKitTotalEnabledLayers {
    var count = 0;
    for (final z in kAll36PadZones) {
      final list = _noteLayers[z.defaultMidiNote];
      if (list != null) {
        count += list.where((l) => l.enabled).length;
      } else {
        count += 1;
      }
    }
    return count;
  }

  /// Cancel any pending or in-flight auto-load bulk transfer so a newer Kit
  /// selection executes immediately without being blocked.
  void _cancelActiveAutoLoad() {
    _kitAutoLoadDebounceTimer?.cancel();
    _kitAutoLoadDebounceTimer = null;
    _autoLoadGeneration++;
  }

  // Real-time Hi-Hat Pedal Controller (CC#4: 0=Open .. 127=Closed)
  int _hiHatCc4Value = 0;

  bool get autoConnectLastMidiDevice => _autoConnectLastMidiDevice;
  bool get autoReceiveKitOnConnect => _autoReceiveKitOnConnect;
  bool get autoSyncParameterChanges => _autoSyncParameterChanges;
  bool get suppressStartupChecklistWhenAllGreen =>
      _suppressStartupChecklistWhenAllGreen;
  bool get hasReceivedKitThisSession => _hasReceivedKitThisSession;
  bool get isAutoLoadingKit => _isAutoLoadingKit;
  String? get lastAutoLoadStatus => _lastAutoLoadStatus;
  int get hiHatCc4Value => _hiHatCc4Value;

  /// Checklist helper: true when all 5 startup diagnostic items are green.
  bool get allStartupChecklistItemsReady =>
      midi.isInConnected &&
      midi.isOutConnected &&
      midi.identityVerified &&
      _hasReceivedKitThisSession &&
      (utility.localCtrl && utility.rcvPc && utility.rcvPc10ch) &&
      waveLibrary.any((w) => !w.isEmpty);

  void setAutoConnectLastMidiDevice(bool value) {
    if (_autoConnectLastMidiDevice == value) return;
    _autoConnectLastMidiDevice = value;
    midi.setHotPlugAutoConnect(value);
    if (persistWaveNames) saveProjectStateToDisk();
    notifyListeners();
  }

  void setAutoReceiveKitOnConnect(bool value) {
    if (_autoReceiveKitOnConnect == value) return;
    _autoReceiveKitOnConnect = value;
    if (persistWaveNames) saveProjectStateToDisk();
    notifyListeners();
  }

  void setAutoSyncParameterChanges(bool value) {
    if (_autoSyncParameterChanges == value) return;
    _autoSyncParameterChanges = value;
    if (persistWaveNames) saveProjectStateToDisk();
    notifyListeners();
  }

  void setSuppressStartupChecklistWhenAllGreen(bool value) {
    if (_suppressStartupChecklistWhenAllGreen == value) return;
    _suppressStartupChecklistWhenAllGreen = value;
    if (persistWaveNames) saveProjectStateToDisk();
    notifyListeners();
  }

  /// Called automatically when MIDI CC#4 (Hi-Hat Foot Control) arrives or is simulated.
  void handleIncomingHiHatControl(int cc4) {
    _hiHatCc4Value = cc4.clamp(0, 127);
    notifyListeners();
  }

  /// Send & preview Hi-Hat Foot Control (`CC#4`) for calibration testing.
  void simulateHiHatPedal(int cc4) {
    final v = cc4.clamp(0, 127);
    _hiHatCc4Value = v;
    if (_autoSyncParameterChanges && midi.isOutConnected) {
      unawaited(
        midi.sendRaw(Uint8List.fromList(<int>[0xB9, 0x04, v])),
      );
    }
    notifyListeners();
  }

  /// Called when Hot-Plug / Auto-Connect connects to Yamaha DTX700.
  void handleMidiAutoConnected() {
    if (_autoReceiveKitOnConnect && midi.isOutConnected) {
      unawaited(midi.pingIdentity());
      scheduleAutoLoadActiveKit(reason: 'Auto-Receive on Connect');
    }
  }

  /// Schedule automatic 1-Kit full Bulk Request (~120ms after Kit switch),
  /// matching `DTXTools_700.exe` real-time workflow with generation cancellation.
  void scheduleAutoLoadActiveKit({String reason = 'Kit Switch'}) {
    if (!_autoReceiveKitOnConnect || !midi.isOutConnected || !midi.isInConnected) {
      return;
    }
    _kitAutoLoadDebounceTimer?.cancel();
    final gen = ++_autoLoadGeneration;
    if (kitAutoLoadDelay <= Duration.zero) {
      unawaited(_runAutoLoadActiveKit(reason, gen));
      return;
    }
    _kitAutoLoadDebounceTimer = Timer(kitAutoLoadDelay, () {
      unawaited(_runAutoLoadActiveKit(reason, gen));
    });
  }

  Future<void> _runAutoLoadActiveKit(String reason, int generation) async {
    if (generation != _autoLoadGeneration) return;
    if (!midi.isOutConnected || midi.isTransferring || _isAutoLoadingKit) return;
    _isAutoLoadingKit = true;
    _lastAutoLoadStatus = 'Auto-syncing Kit & Layers A–D ($reason)...';
    notifyListeners();
    try {
      final res = await syncActiveKitFromModule(
        isCancelled: () => generation != _autoLoadGeneration,
      );
      if (generation == _autoLoadGeneration) {
        _lastAutoLoadStatus = res.success
            ? 'Synced: $activeKitDisplayLabel ($activeKitTotalEnabledLayers layers)'
            : res.message;
      }
    } finally {
      _isAutoLoadingKit = false;
      notifyListeners();
    }
  }

  /// Offline PCM synthesizer + local 5-band EQ DSP preview engine.
  final OfflineDrumSynth offlineSynth = OfflineDrumSynth();

  /// Flexible drum pad dock position (`Kiri` | `Tengah` | `Kanan`) for Split-View.
  DrumPadDockPosition _drumPadDockPosition = DrumPadDockPosition.left;
  DrumPadDockPosition get drumPadDockPosition => _drumPadDockPosition;

  void setDrumPadDockPosition(DrumPadDockPosition pos) {
    if (_drumPadDockPosition == pos) return;
    _drumPadDockPosition = pos;
    notifyListeners();
  }

  // Undo / Redo & Revert snapshots
  static const int _maxUndoHistory = 50;
  final List<_StudioEditSnapshot> _undoStack = <_StudioEditSnapshot>[];
  final List<_StudioEditSnapshot> _redoStack = <_StudioEditSnapshot>[];
  _StudioEditSnapshot? _initialKitSnapshot;
  DateTime? _lastUndoPushAt;
  String? _lastUndoLabel;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  bool get canRevert => _initialKitSnapshot != null;
  int get undoCount => _undoStack.length;
  int get redoCount => _redoStack.length;

  // Per-Kit Custom Pad Rename map: kitStorageKey ('P001'..'P050' / 'U01'..'U60') -> (zoneId -> customName)
  final Map<String, Map<String, String>> _customPadNamesByKit =
      <String, Map<String, String>>{};

  // Auto-matched User Wave slot -> set of pad zone IDs referencing that slot
  final Map<int, Set<String>> _waveSlotLinkedZones = <int, Set<String>>{};

  // Live Layer A/B/C/D trigger detection & flash state (QWERTY + Tap + Hardware)
  final Set<int> _flashingLayers = <int>{};
  int _lastTriggeredLayerNote = 38;
  final Map<int, int> _alternateLayerCursor = <int, int>{};
  Timer? _layerFlashTimer;

  bool isLayerFlashing(int layerIndex, {int? midiNote}) {
    if (midiNote != null && midiNote != _lastTriggeredLayerNote) return false;
    return _flashingLayers.contains(layerIndex);
  }

  Set<int> get lastTriggeredLayers => Set<int>.unmodifiable(_flashingLayers);
  int get lastTriggeredLayerNote => _lastTriggeredLayerNote;

  /// Storage key for the active kit (`P001`..`P050` for Preset, `U01`..`U60` for User).
  String get activeKitStorageKey {
    if (kitCommon.usingPresetKit || activeKitRecord == null) {
      return 'P${kitCommon.presetKitNumber.clamp(1, 50).toString().padLeft(3, '0')}';
    }
    return activeKitNumber;
  }

  /// Friendly custom pad label for [zoneId] in the currently active Kit, or [fallback].
  String padDisplayName(String zoneId, {String? fallback}) {
    final map = _customPadNamesByKit[activeKitStorageKey];
    final custom = map?[zoneId];
    if (custom != null && custom.trim().isNotEmpty) {
      return custom.trim();
    }
    if (fallback != null && fallback.isNotEmpty) return fallback;
    final zone = findPadZoneById(zoneId);
    return zone.id;
  }

  bool hasCustomPadName(String zoneId) {
    final custom = _customPadNamesByKit[activeKitStorageKey]?[zoneId];
    return custom != null && custom.trim().isNotEmpty;
  }

  /// Concise Line 2 label for any pad showing active Category + Voice/Wave name,
  /// e.g. `Snare1: 14x6MplAHM` or `Wave 001: Kempul`.
  String padVoiceSummary(int midiNote) {
    final v = voiceParamsForNote(midiNote);
    final cat = v.voiceCategory.clamp(0, kVoiceCategories.length - 1);
    if (cat == kUserWaveCategoryIndex) {
      final numStr = v.voiceNumber.toString().padLeft(3, '0');
      return 'Wave $numStr: ${userWaveNameFor(v.voiceNumber)}';
    }
    final shortCat = switch (cat) {
      0 => 'Kick',
      1 => 'Snare1',
      2 => 'Snare2',
      3 => 'Tom1',
      4 => 'Tom2',
      5 => 'Cym',
      6 => 'HH',
      7 => 'Latin',
      8 => 'Asia',
      9 => 'AfAr',
      10 => 'Orch',
      11 => 'ElPc',
      12 => 'EFX',
      13 => 'Mldy',
      _ => 'Voice',
    };
    final voiceName = cat < kDtxVoiceCategories.length
        ? kDtxVoiceCategories[cat].nameForNumber(v.voiceNumber)
        : v.voiceNumber.toString().padLeft(3, '0');
    return '$shortCat: $voiceName';
  }

  /// Rename [zoneId] independently for the active Preset/User Kit.
  void renamePadForActiveKit(String zoneId, String newName) {
    _recordUndoCheckpoint('Rename Pad $zoneId', coalesce: false);
    final key = activeKitStorageKey;
    final clean = newName.trim();
    final map = _customPadNamesByKit.putIfAbsent(key, () => <String, String>{});
    if (clean.isEmpty) {
      map.remove(zoneId);
    } else {
      map[zoneId] = clean.length > 24 ? clean.substring(0, 24) : clean;
    }
    _hasUnsavedChanges = true;
    if (persistWaveNames) {
      saveProjectStateToDisk();
    }
    notifyListeners();
  }

  Set<String> linkedZonesForWaveSlot(int slotNumber) =>
      _waveSlotLinkedZones[slotNumber] ?? const <String>{};

  Kit700Container? _container;
  String? _kitPath;
  String? _kitError;
  int _selectedKitIndex;
  bool _hasUnsavedChanges = false;

  // Selected zone / note / layer (A=0, B=1, C=2, D=3) in Kit menu.
  String _selectedZoneId = 'SnareHd';
  int _selectedMidiNote = 38;
  bool _usingExtendedNote = false;
  int _activeLayerIndex = 0;

  // Auto-Select Pad on Hit (MIDI Learn) toggle.
  bool _autoSelectPadOnHit = true;

  // Last pad trigger state (for Horizontal Velocity indicator bar + strike line).
  String? _lastTriggeredZoneId;
  int _lastTriggeredMidiNote = 38;
  int _lastTriggeredVelocity = 0;
  double _lastTriggeredNormX = 0.5;

  // Mute / Solo, per-pad Muffling, Pad Effects, Real Ambience & Clipboard.
  final Set<String> _mutedZones = <String>{};
  final Set<String> _soloedZones = <String>{};
  final Map<int, int> _padMuffling = <int, int>{}; // midiNote -> 0..127
  final Map<int, int> _padRealAmbience = <int, int>{}; // midiNote -> 0..127
  final Map<int, PadEffectState> _padEffects = <int, PadEffectState>{};
  DtxZoneLayerBundle? _copiedZoneClipboard;

  // Per-note 4-layer storage (Layer A mirrors `.kit700` binary `0x101A00`;
  // Layers B/C/D and velocity ranges stored per note).
  final Map<int, List<DtxVoiceLayerParams>> _noteLayers =
      <int, List<DtxVoiceLayerParams>>{};

  // 500-slot User Wave library (001–500) + JSON persistence tracking.
  final List<DtxWaveItem> waveLibrary = <DtxWaveItem>[];
  bool _waveNamesDirty = false;
  String? _lastWaveNamesSavedPath;

  // 5-Band Parametric Master EQ (Low, Low-Mid, Mid, High-Mid, High).
  final List<EqBandParams> masterEqBands = <EqBandParams>[
    EqBandParams(
      label: 'Low',
      freq: 80,
      minFreq: 20,
      maxFreq: 500,
      q: 0.7,
      isShelf: true,
    ),
    EqBandParams(
      label: 'Low-Mid',
      freq: 320,
      minFreq: 100,
      maxFreq: 2000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'Mid',
      freq: 1000,
      minFreq: 250,
      maxFreq: 6000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'High-Mid',
      freq: 3200,
      minFreq: 1000,
      maxFreq: 12000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'High',
      freq: 10000,
      minFreq: 2000,
      maxFreq: 20000,
      q: 0.7,
      isShelf: true,
    ),
  ];
  int _masterEqPresetNumber = 1;
  bool _masterEqSwitchSynced = false;

  // Real-time EQ drag throttling (~30ms) + pending flush on drag end so fast
  // node drags never choke USB-MIDI while always transmitting final values.
  static const Duration kEqDragThrottleInterval = Duration(milliseconds: 30);
  DateTime? _lastMasterEqTxAt;
  Timer? _masterEqThrottleTimer;
  final Map<int, Set<int>> _pendingMasterEqParams = <int, Set<int>>{};
  DateTime? _lastPhonesEqTxAt;
  Timer? _phonesEqThrottleTimer;
  final Map<int, Set<int>> _pendingPhonesEqParams = <int, Set<int>>{};

  // 5-Band Parametric Phones EQ (Low, Low-Mid, Mid, High-Mid, High).
  final List<EqBandParams> phonesEqBands = <EqBandParams>[
    EqBandParams(
      label: 'Low',
      freq: 80,
      minFreq: 20,
      maxFreq: 500,
      q: 0.7,
      isShelf: true,
    ),
    EqBandParams(
      label: 'Low-Mid',
      freq: 320,
      minFreq: 100,
      maxFreq: 2000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'Mid',
      freq: 1000,
      minFreq: 250,
      maxFreq: 6000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'High-Mid',
      freq: 3200,
      minFreq: 1000,
      maxFreq: 12000,
      q: 1.2,
    ),
    EqBandParams(
      label: 'High',
      freq: 10000,
      minFreq: 2000,
      maxFreq: 20000,
      q: 0.7,
      isShelf: true,
    ),
  ];

  // Master FX (MFX + Comp) & Ambience Mixer states.
  final MasterFxState masterFx = MasterFxState();
  final AmbienceState ambience = AmbienceState();

  // Quick Voice Navigation: Favorites (★) & Auto-Next Audition Timer.
  final Set<String> _favoriteVoices = <String>{};
  bool _favoritesOnly = false;
  bool _autoNextRunning = false;
  int _autoNextIntervalSec = 3; // 2, 3, or 5 seconds
  Timer? _autoNextTimer;

  // All 7 menu states.
  final KitCommonState kitCommon = KitCommonState();
  final KitMidiAssignState kitMidiAssign = KitMidiAssignState();
  final Map<String, KitMidiAssignState> _zoneMidiAssign =
      <String, KitMidiAssignState>{};
  final KitMidiTgSwState kitMidiTgSw = KitMidiTgSwState();
  final KitMidiOtherState kitMidiOther = KitMidiOtherState();
  final KitEffectMixerState kitEffectMixer = KitEffectMixerState();
  final KitEffectTypesState kitEffectTypes = KitEffectTypesState();
  final KitEq4BandState kitEq = KitEq4BandState();
  final KitPadCtrlState kitPadCtrl = KitPadCtrlState();
  final SongMenuState song = SongMenuState();
  final UtilityMenuState utility = UtilityMenuState();
  final TriggerMenuState trigger = TriggerMenuState();
  final ClickMenuState click = ClickMenuState();
  final TrainingState training = TrainingState();
  static const List<String> kPadSongMainZoneIds = <String>[
    'Kick',
    'SnareHd',
    'Tom1Hd',
    'Tom2Hd',
    'Tom3Hd',
    'HHClose',
    'Crash1Bow',
    'Crash2Bow',
    'RideBow',
    'Pad10',
    'Pad11Hd',
    'HHKick',
    'Pad13',
    'Pad14',
    'Pad15',
  ];

  final Map<String, PadSongAssignment> _padSongs = <String, PadSongAssignment>{};
  final List<DateTime> _tapTempoStamps = <DateTime>[];
  DateTime? _lastClickBeatAt;
  int _tapTempoCount = 0;
  bool _isTestingPadSong = false;
  String? _padSongTestZoneId;
  Timer? _padSongTestTimer;
  int get tapTempoCount => _tapTempoCount;
  bool get padSongTestActive => _isTestingPadSong;
  String? get padSongTestZoneId => _padSongTestZoneId;
  int get enabledPadSongCount => kPadSongMainZoneIds
      .where((id) => _padSongs[id]?.enabled == true)
      .length;
  final WaveMenuState wave = WaveMenuState();
  final FileMenuState file = FileMenuState();

  Timer? _clickTimer;

  // Fallback voice cache when no `.kit700` file is loaded yet.
  final Map<int, DtxVoiceParams> _scratchVoices = <int, DtxVoiceParams>{};

  Kit700Container? get container => _container;
  String? get kitPath => _kitPath;
  String? get kitError => _kitError;
  int get selectedKitIndex => _selectedKitIndex;
  bool get hasUnsavedChanges => _hasUnsavedChanges;

  String get selectedZoneId => _selectedZoneId;
  DtxPadZone get selectedZone => findPadZoneById(_selectedZoneId);
  int get selectedMidiNote => _selectedMidiNote;
  bool get usingExtendedNote => _usingExtendedNote;
  int get activeLayerIndex => _activeLayerIndex;
  bool get autoSelectPadOnHit => _autoSelectPadOnHit;

  String? get lastTriggeredZoneId => _lastTriggeredZoneId;
  int get lastTriggeredMidiNote => _lastTriggeredMidiNote;
  int get lastTriggeredVelocity => _lastTriggeredVelocity;
  double get lastTriggeredNormX => _lastTriggeredNormX;

  bool get waveNamesDirty => _waveNamesDirty;
  String? get lastWaveNamesSavedPath => _lastWaveNamesSavedPath;
  int get masterEqPresetNumber => _masterEqPresetNumber;

  bool get favoritesOnly => _favoritesOnly;
  bool get autoNextRunning => _autoNextRunning;
  int get autoNextIntervalSec => _autoNextIntervalSec;
  int get favoriteCount => _favoriteVoices.length;

  bool get hasZoneClipboard => _copiedZoneClipboard != null;
  bool isZoneMuted(String zoneId) => _mutedZones.contains(zoneId);
  bool isZoneSoloed(String zoneId) => _soloedZones.contains(zoneId);

  bool isZoneAudible(String zoneId) {
    if (_soloedZones.isNotEmpty) {
      return _soloedZones.contains(zoneId) && !_mutedZones.contains(zoneId);
    }
    return !_mutedZones.contains(zoneId);
  }

  Uint8List? get activeKitRecord {
    final c = _container;
    if (c == null ||
        _selectedKitIndex < 0 ||
        _selectedKitIndex >= c.records.length) {
      return null;
    }
    return c.records[_selectedKitIndex];
  }

  String get activeKitNumber =>
      _selectedKitIndex >= 0 ? formatKitNumber(_selectedKitIndex) : 'U01';

  String get activeKitName {
    final rec = activeKitRecord;
    if (rec == null) return 'DTX700 (Init)';
    return readKitName(rec, fallbackIndex: _selectedKitIndex);
  }

  DtxVoiceParams get activeVoiceParams => activeLayerParams.voice;

  /// Active voice label using official DTX700 Data List or custom User Wave name.
  String get activeVoiceLabel => formatVoiceLabel(
        activeVoiceParams.voiceCategory,
        activeVoiceParams.voiceNumber,
      );

  /// Lookup active name for User Wave slot `1..500`.
  String userWaveNameFor(int number) {
    final idx = number - 1;
    if (idx >= 0 && idx < waveLibrary.length) {
      return waveLibrary[idx].name;
    }
    return 'UserWave_${number.toString().padLeft(3, '0')}';
  }

  /// Format any DTX700 Voice (category + number) using official names & live
  /// User Wave names (e.g. `001 - Kendang Kempul`).
  String formatVoiceLabel(int category, int number) {
    return formatDtxVoiceName(
      category,
      number,
      userWaveNameLookup: userWaveNameFor,
    );
  }

  /// Per-pad muffling value (`0..127`).
  int mufflingForNote(int midiNote) => _padMuffling[midiNote] ?? 0;
  int get activeMuffling => mufflingForNote(_selectedMidiNote);

  void setActiveMuffling(int value) {
    _recordUndoCheckpoint('Muffling');
    final v = value.clamp(0, 127);
    _padMuffling[_selectedMidiNote] = v;
    // Map muffling to Yamaha DTX700 filter cutoff / decay darkening SysEx.
    midi.sendLayerParamChange(
      midiNote: _selectedMidiNote,
      layerIndex: _activeLayerIndex,
      paramOffset: 0x14,
      data: <int>[v],
      description: 'Muffling ($v)',
    );
    notifyListeners();
  }

  /// Retrieve the 4 AWM2 layers (A, B, C, D) for [midiNote].
  List<DtxVoiceLayerParams> layersForNote(int midiNote) {
    final baseVoice = voiceParamsForNote(midiNote);
    final stored = _noteLayers.putIfAbsent(
      midiNote,
      () => List<DtxVoiceLayerParams>.generate(
        4,
        (i) => i == 0
            ? DtxVoiceLayerParams(
                enabled: true,
                voice: baseVoice,
                minVelocity: 1,
                maxVelocity: 127,
              )
            : DtxVoiceLayerParams(
                enabled: false,
                voice: defaultVoiceForMidiNote(midiNote),
                minVelocity: 1,
                maxVelocity: 127,
              ),
      ),
    );
    // Keep Layer A's voice synchronized with the binary `.kit700` record.
    stored[0] = stored[0].copyWith(voice: baseVoice);
    return stored;
  }

  /// Currently selected layer (`0=A, 1=B, 2=C, 3=D`) for the active pad/note.
  DtxVoiceLayerParams get activeLayerParams =>
      layersForNote(_selectedMidiNote)[_activeLayerIndex.clamp(0, 3)];

  DtxVoiceParams voiceParamsForNote(int midiNote) {
    final rec = activeKitRecord;
    if (rec != null) {
      return readVoiceParamsForNote(rec, midiNote);
    }
    return _scratchVoices[midiNote] ?? defaultVoiceForMidiNote(midiNote);
  }

  void _initWaveLibrary() {
    waveLibrary.clear();
    for (var i = 0; i < 500; i++) {
      waveLibrary.add(DtxWaveItem(number: i + 1));
    }
    _refreshWaveStats();
  }

  void _refreshWaveStats() {
    wave.userWaveCount = waveLibrary.where((w) => !w.isEmpty).length;
  }

  @override
  void dispose() {
    _clickTimer?.cancel();
    _autoNextTimer?.cancel();
    _layerFlashTimer?.cancel();
    for (final timer in _zoneFlashTimers.values) {
      timer.cancel();
    }
    _zoneFlashTimers.clear();
    _kitAutoLoadDebounceTimer?.cancel();
    _midiClockTimer?.cancel();
    _padSongTestTimer?.cancel();
    _masterEqThrottleTimer?.cancel();
    _phonesEqThrottleTimer?.cancel();
    offlineSynth.stopActivePreview();
    backingAndRecorder.dispose();
    sampler.removeListener(notifyListeners);
    UiLayoutConfig.mode.removeListener(notifyListeners);
    if (_ownsSampler) {
      sampler.dispose();
    }
    if (midi.onIncomingProgramChange == selectKitFromHardware) {
      midi.onIncomingProgramChange = null;
    }
    if (midi.onIncomingBankProgramChange == selectKitFromHardwareWithBank) {
      midi.onIncomingBankProgramChange = null;
    }
    if (midi.onIncomingNoteOn == handleIncomingPadHit) {
      midi.onIncomingNoteOn = null;
    }
    if (midi.onIncomingHiHatControl == handleIncomingHiHatControl) {
      midi.onIncomingHiHatControl = null;
    }
    if (midi.onAutoConnected == handleMidiAutoConnected) {
      midi.onAutoConnected = null;
    }
    super.dispose();
  }

  void _syncCommonFromActiveKit() {
    final rec = activeKitRecord;
    if (rec != null) {
      kitCommon.volume = readKitVolume(rec);
    }
  }

  // -------------------------------------------------------------------------
  // WAVE 001–500 PERSISTENCE (dtx700_wave_names.json), USB SCAN & BULK IO
  // -------------------------------------------------------------------------

  String resolveWaveNamesFilePath() {
    if (_waveNamesFilePath != null && _waveNamesFilePath.isNotEmpty) {
      return _waveNamesFilePath;
    }
    try {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Platform.environment['APPDATA'];
      if (home != null && home.isNotEmpty) {
        final sep = Platform.pathSeparator;
        return '$home$sep.dtx700_studio${sep}dtx700_wave_names.json';
      }
    } catch (_) {
      // Fallback below.
    }
    return '${Directory.systemTemp.path}${Platform.pathSeparator}dtx700_wave_names.json';
  }

  /// Load previously saved custom wave names from `dtx700_wave_names.json`.
  bool loadWaveNamesFromDisk() {
    if (kIsWeb) return false;
    try {
      final filePath = resolveWaveNamesFilePath();
      final f = File(filePath);
      if (!f.existsSync()) return false;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return false;
      final slots = decoded['slots'];
      if (slots is! Map<String, dynamic>) return false;

      for (final entry in slots.entries) {
        final slotNum = int.tryParse(entry.key);
        if (slotNum == null || slotNum < 1 || slotNum > waveLibrary.length) {
          continue;
        }
        final data = entry.value;
        final item = waveLibrary[slotNum - 1];
        if (data is String) {
          item.customName = data.trim().isEmpty ? null : data.trim();
        } else if (data is Map<String, dynamic>) {
          final cn = data['customName'] as String?;
          final lf = data['linkedFileName'] as String?;
          final lp = data['linkedFilePath'] as String?;
          final dur = data['durationSec'];
          final fmt = data['format'] as String?;
          item
            ..customName = (cn != null && cn.trim().isNotEmpty) ? cn.trim() : null
            ..linkedFileName =
                (lf != null && lf.trim().isNotEmpty) ? lf.trim() : null
            ..linkedFilePath =
                (lp != null && lp.trim().isNotEmpty) ? lp.trim() : null
            ..durationSec = dur is num ? dur.toDouble() : item.durationSec
            ..format = (fmt != null && fmt.isNotEmpty) ? fmt : item.format;
        }
      }
      _waveNamesDirty = false;
      _lastWaveNamesSavedPath = filePath;
      _refreshWaveStats();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Persist all renamed / linked Wave slots (001–500) to `dtx700_wave_names.json`.
  bool saveWaveNamesToDisk() {
    if (kIsWeb) return false;
    try {
      final filePath = resolveWaveNamesFilePath();
      final f = File(filePath);
      f.parent.createSync(recursive: true);

      final slotsMap = <String, dynamic>{};
      for (final item in waveLibrary) {
        if (!item.isEmpty) {
          slotsMap[item.formattedNumber] = item.toJson();
        }
      }
      final payload = <String, dynamic>{
        'version': 1,
        'updatedAt': DateTime.now().toIso8601String(),
        'slots': slotsMap,
      };
      f.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(payload),
      );
      _waveNamesDirty = false;
      _lastWaveNamesSavedPath = filePath;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  void renameWaveSlot(int index, String newName, {bool autoSave = false}) {
    if (index < 0 || index >= waveLibrary.length) return;
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final clipped = clean.length > 24 ? clean.substring(0, 24) : clean;
    waveLibrary[index].customName = clipped;
    _waveNamesDirty = true;
    _refreshWaveStats();
    if (autoSave && persistWaveNames) {
      saveWaveNamesToDisk();
    } else {
      notifyListeners();
    }
  }

  /// Backward-compatible alias for [renameWaveSlot].
  void renameWaveItem(int index, String newName) =>
      renameWaveSlot(index, newName);

  void resetWaveSlotToDefault(int index) {
    if (index < 0 || index >= waveLibrary.length) return;
    waveLibrary[index]
      ..customName = null
      ..linkedFileName = null
      ..linkedFilePath = null
      ..durationSec = 0.0;
    _waveNamesDirty = true;
    _refreshWaveStats();
    notifyListeners();
  }

  void resetAllWavesToDefault() {
    for (final item in waveLibrary) {
      item
        ..customName = null
        ..linkedFileName = null
        ..linkedFilePath = null
        ..durationSec = 0.0;
    }
    _waveNamesDirty = true;
    _refreshWaveStats();
    notifyListeners();
  }

  /// Import / Paste bulk wave names from `.txt` or `.csv` text.
  /// Supports `001,Kendang Kempul`, `001 - Kendang`, `1: Kendang`, or plain
  /// line-by-line names starting from slot `001`.
  int importWaveNamesFromText(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    var updated = 0;
    var sequentialSlot = 1;
    final numberedPattern =
        RegExp(r'^\s*(\d{1,3})\s*[,;:\-\t]+\s*(.+?)\s*$');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final lower = line.toLowerCase();
      if (lower.startsWith('slot,') ||
          lower.startsWith('no,') ||
          lower.startsWith('number,')) {
        continue;
      }

      final match = numberedPattern.firstMatch(line);
      if (match != null) {
        final slot = int.tryParse(match.group(1)!);
        var namePart = match.group(2)!.trim();
        // If CSV has extra columns, take the first non-empty column.
        if (namePart.contains(',')) {
          namePart = namePart.split(',').first.trim();
        }
        namePart = namePart.replaceAll('"', '').trim();
        if (slot != null &&
            slot >= 1 &&
            slot <= waveLibrary.length &&
            namePart.isNotEmpty) {
          final clipped =
              namePart.length > 24 ? namePart.substring(0, 24) : namePart;
          waveLibrary[slot - 1].customName = clipped;
          sequentialSlot = slot + 1;
          updated++;
        }
      } else {
        if (sequentialSlot <= waveLibrary.length) {
          final clean = line.replaceAll('"', '').trim();
          if (clean.isNotEmpty) {
            final clipped =
                clean.length > 24 ? clean.substring(0, 24) : clean;
            waveLibrary[sequentialSlot - 1].customName = clipped;
            sequentialSlot++;
            updated++;
          }
        }
      }
    }

    if (updated > 0) {
      _waveNamesDirty = true;
      _refreshWaveStats();
      notifyListeners();
    }
    return updated;
  }

  /// Export wave names in CSV format (`slot,custom_name,default_or_file,status`).
  String exportWaveNamesAsCsv({bool includeDefault = false}) {
    final buf = StringBuffer('slot,name,original_or_default,status\n');
    for (final item in waveLibrary) {
      if (!includeDefault && item.isEmpty) continue;
      buf.writeln(
        '${item.formattedNumber},${item.name},${item.originalOrDefaultLabel},${item.status.label}',
      );
    }
    return buf.toString();
  }

  /// Scan a local / USB flash drive folder of `.wav` files (and `.kit700`) and
  /// automatically map them to Wave slots `001`–`500`.
  Future<WaveScanResult> scanUsbFolderForWavs(String folderPath) async {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) {
      return const WaveScanResult(
        wavCount: 0,
        kitCount: 0,
        message: 'Masukkan path folder USB DTX700 terlebih dahulu.',
        isError: true,
      );
    }
    if (kIsWeb) {
      return const WaveScanResult(
        wavCount: 0,
        kitCount: 0,
        message: 'Scan folder USB tidak tersedia di web browser.',
        isError: true,
      );
    }
    try {
      final dir = Directory(trimmed);
      if (!dir.existsSync()) {
        return WaveScanResult(
          wavCount: 0,
          kitCount: 0,
          message: 'Folder tidak ditemukan: $trimmed',
          isError: true,
        );
      }
      final entities = dir.listSync(recursive: false, followLinks: false);
      final wavFiles = <File>[];
      var kitCount = 0;
      for (final e in entities) {
        if (e is! File) continue;
        final lower = e.path.toLowerCase();
        if (lower.endsWith('.wav')) {
          wavFiles.add(e);
        } else if (lower.endsWith('.kit700')) {
          kitCount++;
        }
      }
      wavFiles.sort(
        (a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()),
      );

      final limit = wavFiles.length.clamp(0, waveLibrary.length);
      final numberedPrefix = RegExp(r'^0*(\d{1,3})[_\-\s]+(.+)$');
      final usedSlots = <int>{};
      var sequentialIdx = 0;

      for (var i = 0; i < limit; i++) {
        final f = wavFiles[i];
        final base = f.path.split(RegExp(r'[/\\]')).last;
        final stem = base.replaceAll(
          RegExp(r'\.wav$', caseSensitive: false),
          '',
        );
        int targetIndex = -1;
        final m = numberedPrefix.firstMatch(stem);
        if (m != null) {
          final parsedSlot = int.tryParse(m.group(1)!);
          if (parsedSlot != null &&
              parsedSlot >= 1 &&
              parsedSlot <= waveLibrary.length &&
              !usedSlots.contains(parsedSlot - 1)) {
            targetIndex = parsedSlot - 1;
          }
        }
        if (targetIndex < 0) {
          while (sequentialIdx < waveLibrary.length &&
              usedSlots.contains(sequentialIdx)) {
            sequentialIdx++;
          }
          if (sequentialIdx >= waveLibrary.length) break;
          targetIndex = sequentialIdx++;
        }
        usedSlots.add(targetIndex);

        var durSec = 0.0;
        var fmt = '44.1 kHz · 16-bit Mono';
        try {
          final bytes = f.readAsBytesSync();
          final decoded = decodeWav(bytes);
          durSec = decoded.samples.length /
              (decoded.sampleRate * decoded.channels).clamp(1, 1000000);
          final ch = decoded.channels == 1 ? 'Mono' : 'Stereo';
          fmt =
              '${(decoded.sampleRate / 1000.0).toStringAsFixed(1)} kHz · 16-bit $ch';
        } catch (_) {
          // Non-standard WAV header still links cleanly by filename.
        }
        waveLibrary[targetIndex]
          ..linkedFileName = stem
          ..linkedFilePath = f.path
          ..durationSec = durSec
          ..format = fmt;
      }

      if (limit > 0) {
        _waveNamesDirty = true;
        _refreshWaveStats();
        notifyListeners();
      }
      return WaveScanResult(
        wavCount: limit,
        kitCount: kitCount,
        message: limit > 0
            ? 'Terdeteksi $limit file .wav (dan $kitCount .kit700) — slot 001–${limit.toString().padLeft(3, '0')} terisi.'
            : 'Tidak ditemukan file .wav di $trimmed ($kitCount file .kit700).',
        isError: limit == 0 && kitCount == 0,
      );
    } catch (e) {
      return WaveScanResult(
        wavCount: 0,
        kitCount: 0,
        message: 'Gagal membaca folder: $e',
        isError: true,
      );
    }
  }

  /// Reorder a Wave item in the 001–500 table and automatically update any
  /// `User Wave` (`voiceCategory == kUserWaveCategoryIndex`) references across
  /// loaded `.kit700` kits!
  void reorderWaveItem(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= waveLibrary.length ||
        newIndex < 0 ||
        newIndex >= waveLibrary.length ||
        oldIndex == newIndex) {
      return;
    }

    final oldNumbers = <DtxWaveItem, int>{
      for (final item in waveLibrary) item: item.number,
    };

    final moved = waveLibrary.removeAt(oldIndex);
    waveLibrary.insert(newIndex, moved);

    final remap = <int, int>{};
    for (var i = 0; i < waveLibrary.length; i++) {
      final prev = oldNumbers[waveLibrary[i]]!;
      final nextNum = i + 1;
      waveLibrary[i]
        ..number = nextNum
        ..defaultName = 'UserWave_${nextNum.toString().padLeft(3, '0')}';
      if (prev != nextNum) {
        remap[prev] = nextNum;
      }
    }

    if (remap.isNotEmpty) {
      _remapUserWaveReferences(remap);
    }
    _waveNamesDirty = true;
    notifyListeners();
  }

  void _remapUserWaveReferences(Map<int, int> oldToNewWaveNum) {
    final c = _container;
    if (c != null) {
      var anyChanged = false;
      final nextRecords = List<Uint8List>.from(c.records);
      for (var k = 0; k < nextRecords.length; k++) {
        final msgs = decodeKitRecord(nextRecords[k]);
        var recChanged = false;
        for (var m = 0; m < msgs.length; m++) {
          final msg = msgs[m];
          if (msg.address == kVoiceParamAddress && msg.data.length >= 6) {
            if (msg.data[2] == kDtxWaveVoiceBankMsb || msg.data[2] == 0x3F) {
              final currentWave =
                  (((msg.data[3] & 0x03) << 7) | (msg.data[4] & 0x7F)) + 1;
              final updatedWave = oldToNewWaveNum[currentWave];
              if (updatedWave != null && updatedWave >= 1 && updatedWave <= 500) {
                final zb = updatedWave - 1;
                final nextData = Uint8List.fromList(msg.data);
                nextData[2] = kDtxWaveVoiceBankMsb;
                nextData[3] = (zb >> 7) & 0x03;
                nextData[4] = zb & 0x7F;
                msgs[m] = DtxSysex.bulkDump(
                  msg.address,
                  nextData,
                  device: msg.device,
                );
                recChanged = true;
              }
            }
          }
        }
        if (recChanged) {
          nextRecords[k] = encodeKitRecord(msgs);
          anyChanged = true;
        }
      }
      if (anyChanged) {
        _container = Kit700Container(c.header, nextRecords);
        _hasUnsavedChanges = true;
      }
    }

    // Also update in-memory Layer A/B/C/D references (supports 1..500).
    for (final entry in _noteLayers.entries) {
      for (var l = 0; l < entry.value.length; l++) {
        final layer = entry.value[l];
        if (layer.voice.voiceCategory == kUserWaveCategoryIndex) {
          final remapped = oldToNewWaveNum[layer.voice.voiceNumber];
          if (remapped != null && remapped <= 500) {
            entry.value[l] = layer.copyWith(
              voice: layer.voice.copyWith(voiceNumber: remapped),
            );
          }
        }
      }
    }
  }

  // -------------------------------------------------------------------------
  // 5-BAND PARAMETRIC MASTER EQ + MASTER FX + AMBIENCE
  // -------------------------------------------------------------------------

  void applyMasterEqPreset(int presetNumber) {
    _recordUndoCheckpoint('Master EQ Preset');
    final preset = kDtxMasterEqList.firstWhere(
      (p) => p.number == presetNumber,
      orElse: () => kDtxMasterEqList.first,
    );
    _masterEqPresetNumber = preset.number;
    utility.masterEqPreset = preset.number;
    for (var i = 0; i < masterEqBands.length && i < preset.gains.length; i++) {
      masterEqBands[i].gain = preset.gains[i].toDouble().clamp(-12.0, 12.0);
    }
    utility.lowGain = masterEqBands[0].gain.round();
    utility.midGain = masterEqBands[2].gain.round();
    utility.highGain = masterEqBands[4].gain.round();
    // Hardware-verified on live Yamaha DTX700 (`hw:3,0,0`):
    // Auto-enable Master EQ switch, then send Master EQ Preset (`00 20 14`)
    // plus all 5 band gain SysEx frames — NEVER MIDI CC!
    _ensureMasterEqEnabled();
    midi.sendParameterChange(
      0x00,
      0x20,
      0x14,
      <int>[preset.number - 1],
      description: 'Master EQ Preset (${preset.formatted})',
    );
    for (var i = 0; i < masterEqBands.length; i++) {
      midi.sendSystemEqParam(
        isPhonesEq: false,
        bandIndex: i,
        paramOffset: 0,
        value: (masterEqBands[i].gain.round() + 64).clamp(0, 127),
        description: 'Master EQ Preset ${masterEqBands[i].label} Gain',
      );
    }
    notifyListeners();
  }

  int _freqTo7BitIndex(double freq, double minFreq, double maxFreq) {
    final norm = ((freq - minFreq) / (maxFreq - minFreq)).clamp(0.0, 1.0);
    return (norm * 64).round().clamp(0, 64);
  }

  bool get masterEqEnabled => utility.masterEqOn;

  /// Explicitly enable or bypass hardware Master EQ via System SysEx.
  void setMasterEqEnabled(bool enabled) {
    utility.masterEqOn = enabled;
    _masterEqSwitchSynced = enabled;
    midi.sendMasterEqSwitch(
      enabled,
      description: 'Master EQ Switch (${enabled ? 'Enable' : 'Disable'})',
    );
    notifyListeners();
  }

  void _ensureMasterEqEnabled() {
    if (!utility.masterEqOn || !_masterEqSwitchSynced) {
      utility.masterEqOn = true;
      _masterEqSwitchSynced = true;
      midi.sendMasterEqSwitch(
        true,
        description: 'Master EQ Switch Auto-Enable',
      );
    }
  }

  void _transmitEqBandParams({
    required bool isPhonesEq,
    required int bandIndex,
    required Set<int> offsets, // 0=Gain, 1=Freq, 2=Q
  }) {
    final list = isPhonesEq ? phonesEqBands : masterEqBands;
    if (bandIndex < 0 || bandIndex >= list.length || offsets.isEmpty) return;
    final b = list[bandIndex];
    final prefix = isPhonesEq ? 'Phones EQ' : 'Master EQ';
    if (!isPhonesEq) {
      _ensureMasterEqEnabled();
    }
    if (offsets.contains(0)) {
      midi.sendSystemEqParam(
        isPhonesEq: isPhonesEq,
        bandIndex: bandIndex,
        paramOffset: 0, // 0 = Gain
        value: (b.gain.round() + 64).clamp(0, 127),
        description: '$prefix ${b.label} Gain (${b.gainLabel})',
      );
    }
    if (offsets.contains(1)) {
      midi.sendSystemEqParam(
        isPhonesEq: isPhonesEq,
        bandIndex: bandIndex,
        paramOffset: 1, // 1 = Freq
        value: _freqTo7BitIndex(b.freq, b.minFreq, b.maxFreq),
        description: '$prefix ${b.label} Freq (${b.freqLabel})',
      );
    }
    if (offsets.contains(2)) {
      midi.sendSystemEqParam(
        isPhonesEq: isPhonesEq,
        bandIndex: bandIndex,
        paramOffset: 2, // 2 = Q
        value: (b.q * 10).round().clamp(1, 120),
        description: '$prefix ${b.label} Q (${b.q.toStringAsFixed(1)})',
      );
    }
  }

  void _scheduleOrSendEqBand({
    required bool isPhonesEq,
    required int bandIndex,
    required Set<int> offsets,
    required bool throttle,
  }) {
    if (offsets.isEmpty) return;
    final pendingMap =
        isPhonesEq ? _pendingPhonesEqParams : _pendingMasterEqParams;
    final now = DateTime.now();

    if (!throttle) {
      pendingMap.remove(bandIndex);
      if (isPhonesEq) {
        _lastPhonesEqTxAt = now;
      } else {
        _lastMasterEqTxAt = now;
      }
      _transmitEqBandParams(
        isPhonesEq: isPhonesEq,
        bandIndex: bandIndex,
        offsets: offsets,
      );
      return;
    }

    final lastTx = isPhonesEq ? _lastPhonesEqTxAt : _lastMasterEqTxAt;
    if (lastTx == null || now.difference(lastTx) >= kEqDragThrottleInterval) {
      final merged = <int>{...offsets, ...?pendingMap.remove(bandIndex)};
      if (isPhonesEq) {
        _lastPhonesEqTxAt = now;
      } else {
        _lastMasterEqTxAt = now;
      }
      _transmitEqBandParams(
        isPhonesEq: isPhonesEq,
        bandIndex: bandIndex,
        offsets: merged,
      );
      return;
    }

    pendingMap.putIfAbsent(bandIndex, () => <int>{}).addAll(offsets);
    final activeTimer =
        isPhonesEq ? _phonesEqThrottleTimer : _masterEqThrottleTimer;
    if (activeTimer == null || !activeTimer.isActive) {
      final wait = kEqDragThrottleInterval - now.difference(lastTx);
      final timer = Timer(
        wait.isNegative ? Duration.zero : wait,
        () => isPhonesEq ? flushPhonesEqBand() : flushMasterEqBand(),
      );
      if (isPhonesEq) {
        _phonesEqThrottleTimer = timer;
      } else {
        _masterEqThrottleTimer = timer;
      }
    }
  }

  /// Flush any throttled Master EQ band edits immediately (called on drag end).
  void flushMasterEqBand([int? bandIndex]) {
    _masterEqThrottleTimer?.cancel();
    _masterEqThrottleTimer = null;
    if (_pendingMasterEqParams.isEmpty) {
      if (bandIndex != null &&
          bandIndex >= 0 &&
          bandIndex < masterEqBands.length) {
        _lastMasterEqTxAt = DateTime.now();
        _transmitEqBandParams(
          isPhonesEq: false,
          bandIndex: bandIndex,
          offsets: const <int>{0, 1},
        );
      }
      return;
    }
    _lastMasterEqTxAt = DateTime.now();
    if (bandIndex != null) {
      final offsets = _pendingMasterEqParams.remove(bandIndex);
      if (offsets != null && offsets.isNotEmpty) {
        _transmitEqBandParams(
          isPhonesEq: false,
          bandIndex: bandIndex,
          offsets: offsets,
        );
      }
      return;
    }
    final snapshot = Map<int, Set<int>>.from(_pendingMasterEqParams);
    _pendingMasterEqParams.clear();
    for (final entry in snapshot.entries) {
      _transmitEqBandParams(
        isPhonesEq: false,
        bandIndex: entry.key,
        offsets: entry.value,
      );
    }
  }

  /// Flush any throttled Phones EQ band edits immediately (called on drag end).
  void flushPhonesEqBand([int? bandIndex]) {
    _phonesEqThrottleTimer?.cancel();
    _phonesEqThrottleTimer = null;
    if (_pendingPhonesEqParams.isEmpty) {
      if (bandIndex != null &&
          bandIndex >= 0 &&
          bandIndex < phonesEqBands.length) {
        _lastPhonesEqTxAt = DateTime.now();
        _transmitEqBandParams(
          isPhonesEq: true,
          bandIndex: bandIndex,
          offsets: const <int>{0, 1},
        );
      }
      return;
    }
    _lastPhonesEqTxAt = DateTime.now();
    if (bandIndex != null) {
      final offsets = _pendingPhonesEqParams.remove(bandIndex);
      if (offsets != null && offsets.isNotEmpty) {
        _transmitEqBandParams(
          isPhonesEq: true,
          bandIndex: bandIndex,
          offsets: offsets,
        );
      }
      return;
    }
    final snapshot = Map<int, Set<int>>.from(_pendingPhonesEqParams);
    _pendingPhonesEqParams.clear();
    for (final entry in snapshot.entries) {
      _transmitEqBandParams(
        isPhonesEq: true,
        bandIndex: entry.key,
        offsets: entry.value,
      );
    }
  }

  void updateMasterEqBand(
    int bandIndex, {
    double? freq,
    double? gain,
    double? q,
    bool throttle = false,
  }) {
    if (bandIndex < 0 || bandIndex >= masterEqBands.length) return;
    _recordUndoCheckpoint('Master EQ Band $bandIndex');
    final b = masterEqBands[bandIndex];
    if (freq != null) b.freq = freq.clamp(b.minFreq, b.maxFreq);
    if (gain != null) b.gain = gain.clamp(-12.0, 12.0);
    if (q != null) b.q = q.clamp(0.1, 12.0);

    // Keep Utility 3-band mirror aligned for Low / Mid / High.
    if (bandIndex == 0) {
      utility.lowFreq = b.freq.round();
      utility.lowGain = b.gain.round();
      utility.lowQ = b.q;
    } else if (bandIndex == 2) {
      utility.midFreq = b.freq.round();
      utility.midGain = b.gain.round();
      utility.midQ = b.q;
    } else if (bandIndex == 4) {
      utility.highFreq = b.freq.round();
      utility.highGain = b.gain.round();
      utility.highQ = b.q;
    }

    // Strictly Yamaha DTX700 System Master EQ (`0x00 0x20`) + Kit EQ (`0x14 0x50`)
    // in exact Yamaha parameter order: 0=Gain, 1=Freq, 2=Q, 3=Shape — NEVER MIDI CC!
    final changed = <int>{
      if (gain != null) 0,
      if (freq != null) 1,
      if (q != null) 2,
    };
    _scheduleOrSendEqBand(
      isPhonesEq: false,
      bandIndex: bandIndex,
      offsets: changed,
      throttle: throttle,
    );
    notifyListeners();
  }

  void resetMasterEq() {
    _recordUndoCheckpoint('Reset Master EQ', coalesce: false);
    _masterEqThrottleTimer?.cancel();
    _pendingMasterEqParams.clear();
    const defaultFreqs = <double>[80, 320, 1000, 3200, 10000];
    const defaultQs = <double>[0.7, 1.2, 1.2, 1.2, 0.7];
    for (var i = 0; i < masterEqBands.length; i++) {
      masterEqBands[i]
        ..freq = defaultFreqs[i]
        ..gain = 0.0
        ..q = defaultQs[i]
        ..isShelf = (i == 0 || i == 4);
    }
    applyMasterEqPreset(1);
  }

  void toggleMasterEqShape(int bandIndex) {
    if (bandIndex != 0 && bandIndex != masterEqBands.length - 1) return;
    _recordUndoCheckpoint('Master EQ Shape', coalesce: false);
    masterEqBands[bandIndex].isShelf = !masterEqBands[bandIndex].isShelf;
    if (bandIndex == 0) {
      utility.lowShape =
          masterEqBands[0].isShelf ? 'Shelving' : 'Peaking';
    } else {
      utility.highShape =
          masterEqBands[4].isShelf ? 'Shelving' : 'Peaking';
    }
    _ensureMasterEqEnabled();
    midi.sendSystemEqParam(
      isPhonesEq: false,
      bandIndex: bandIndex,
      paramOffset: 3,
      value: masterEqBands[bandIndex].isShelf ? 1 : 0,
      description:
          'Master EQ ${masterEqBands[bandIndex].label} Shape (${masterEqBands[bandIndex].isShelf ? 'Shelving' : 'Peaking'})',
    );
    notifyListeners();
  }

  void updatePhonesEqBand(
    int bandIndex, {
    double? freq,
    double? gain,
    double? q,
    bool throttle = false,
  }) {
    if (bandIndex < 0 || bandIndex >= phonesEqBands.length) return;
    _recordUndoCheckpoint('Phones EQ Band $bandIndex');
    final b = phonesEqBands[bandIndex];
    if (freq != null) b.freq = freq.clamp(b.minFreq, b.maxFreq);
    if (gain != null) b.gain = gain.clamp(-12.0, 12.0);
    if (q != null) b.q = q.clamp(0.1, 12.0);
    final changed = <int>{
      if (gain != null) 0,
      if (freq != null) 1,
      if (q != null) 2,
    };
    _scheduleOrSendEqBand(
      isPhonesEq: true,
      bandIndex: bandIndex,
      offsets: changed,
      throttle: throttle,
    );
    notifyListeners();
  }

  void togglePhonesEqShape(int bandIndex) {
    if (bandIndex != 0 && bandIndex != phonesEqBands.length - 1) return;
    _recordUndoCheckpoint('Phones EQ Shape', coalesce: false);
    phonesEqBands[bandIndex].isShelf = !phonesEqBands[bandIndex].isShelf;
    midi.sendSystemEqParam(
      isPhonesEq: true,
      bandIndex: bandIndex,
      paramOffset: 3,
      value: phonesEqBands[bandIndex].isShelf ? 1 : 0,
      description:
          'Phones EQ ${phonesEqBands[bandIndex].label} Shape (${phonesEqBands[bandIndex].isShelf ? 'Shelving' : 'Peaking'})',
    );
    notifyListeners();
  }

  void resetPhonesEq() {
    const defaultFreqs = <double>[80, 320, 1000, 3200, 10000];
    const defaultQs = <double>[0.7, 1.2, 1.2, 1.2, 0.7];
    for (var i = 0; i < phonesEqBands.length; i++) {
      phonesEqBands[i]
        ..freq = defaultFreqs[i]
        ..gain = 0.0
        ..q = defaultQs[i]
        ..isShelf = (i == 0 || i == 4);
    }
    notifyListeners();
  }

  // Per-pad Effect & Real Ambience accessors
  PadEffectState padEffectForNote(int midiNote) =>
      _padEffects.putIfAbsent(midiNote, PadEffectState.new);

  PadEffectState get activePadEffect => padEffectForNote(_selectedMidiNote);

  int realAmbienceForNote(int midiNote) => _padRealAmbience[midiNote] ?? 40;

  void setRealAmbienceForNote(int midiNote, int value) {
    _padRealAmbience[midiNote] = value.clamp(0, 127);
    notifyListeners();
  }

  /// Display badge matching DTX Touch (`P001: DTX700` or `U01: CustomKit`).
  String get activeKitDisplayLabel {
    if (kitCommon.usingPresetKit || activeKitRecord == null) {
      final preset = kDtxPresetKitList.firstWhere(
        (p) => p.number == kitCommon.presetKitNumber,
        orElse: () => kDtxPresetKitList.first,
      );
      return 'P${preset.number.toString().padLeft(3, '0')}: ${preset.name}';
    }
    return '$activeKitNumber: $activeKitName';
  }

  /// Step forward or backward through active kit bank (Preset P001–P050 or User U01–U10).
  void stepActiveKit(int delta) {
    if (kitCommon.usingPresetKit || activeKitRecord == null) {
      final count = kDtxPresetKitList.length;
      final nextIdx =
          ((kitCommon.presetKitNumber - 1 + delta) % count + count) % count;
      selectPresetKit(kDtxPresetKitList[nextIdx]);
    } else {
      final count = kDtxUserKitCount;
      final nextIdx = ((_selectedKitIndex + delta) % count + count) % count;
      selectKit(nextIdx);
    }
  }

  /// Update the 3 DTX Touch KIT MODIFIER big knobs (`AMBIENCE`, `COMP`, `EFFECT`).
  void setKitModifier({int? ambienceVal, int? compVal, int? effectVal}) {
    _recordUndoCheckpoint('Kit Modifier');
    if (ambienceVal != null) {
      final v = ambienceVal.clamp(0, 127);
      kitCommon.modifierAmbience = v;
      ambience.sendLevel = v;
      midi.sendParameterChange(
        0x14,
        0x20,
        0x01,
        <int>[v],
        description: 'Kit Modifier Ambience ($v)',
      );
    }
    if (compVal != null) {
      final v = compVal.clamp(0, 127);
      kitCommon.modifierComp = v;
      masterFx.compDepth = v;
      midi.sendParameterChange(
        0x12,
        0x04,
        0x00,
        <int>[v],
        description: 'Kit Modifier Comp ($v)',
      );
    }
    if (effectVal != null) {
      final v = effectVal.clamp(0, 127);
      kitCommon.modifierEffect = v;
      masterFx.mfxDepth = v;
      midi.sendParameterChange(
        0x12,
        0x01,
        0x01,
        <int>[v],
        description: 'Kit Modifier Effect ($v)',
      );
    }
    notifyListeners();
  }

  /// Assign a specific Yamaha DTX700 Voice (Category + Voice Number) to the
  /// active layer (A/B/C/D) of the selected pad, sending complete Voice Assign
  /// SysEx (Bank MSB + Category + Voice Number) BEFORE auditioning the pad!
  void assignVoiceToActiveLayer(
    int category,
    int voiceNumber, {
    bool previewHit = true,
    bool enableLayer = true,
  }) {
    _recordUndoCheckpoint('Assign Voice', coalesce: false);
    final cat = category.clamp(0, kVoiceCategories.length - 1);
    final maxNum = maxVoiceNumberForCategory(cat);
    final num = voiceNumber.clamp(cat == kUserWaveCategoryIndex ? 1 : 0, maxNum);
    final currentLayer = activeLayerParams;
    final nextVoice = currentLayer.voice.copyWith(
      voiceCategory: cat,
      voiceNumber: num,
    );
    final layers = layersForNote(_selectedMidiNote);
    final idx = _activeLayerIndex.clamp(0, 3);
    int layerNote = idx == 0
        ? _selectedMidiNote
        : (currentLayer.assignedMidiNote ??
            _allocateLayerMidiNote(_selectedMidiNote, idx));
    final enabled = enableLayer ? true : currentLayer.enabled;
    final resolved = currentLayer.copyWith(
      enabled: enabled,
      voice: nextVoice,
      assignedMidiNote: layerNote,
    );
    layers[idx] = resolved;

    final zoneIdx =
        kAll36PadZones.indexWhere((z) => z.defaultMidiNote == _selectedMidiNote);
    final rec = activeKitRecord;
    if (rec != null) {
      var updated = writeVoiceParamsForNote(rec, layerNote, nextVoice);
      if (zoneIdx >= 0) {
        updated = writeZoneLayerSlot(
          updated,
          zoneIdx,
          idx,
          DtxHardwareLayerSlot(
            zoneIndex: zoneIdx,
            layerIndex: idx,
            altStep: kitCommon.voiceLayerSwitch == 'Alternate' ? idx : 0,
            midiChannel: (kitMidiAssign.midiCh - 1).clamp(0, 15),
            midiNote: enabled ? layerNote : 0,
            minVelocity: resolved.minVelocity,
            maxVelocity: resolved.maxVelocity,
          ),
        );
      }
      replaceRecord(_selectedKitIndex, updated);
    } else {
      _scratchVoices[layerNote] = nextVoice;
      _hasUnsavedChanges = true;
    }

    autoMatchUserWavesFromActiveKit();

    final seq = ++_voicePreviewSeq;
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    final auditionVel =
        ((resolved.minVelocity + resolved.maxVelocity) ~/ 2).clamp(1, 127);

    if (previewHit) {
      // Stop any lingering hardware/local preview immediately so only the new
      // authentic Yamaha DTX700 hardware voice sounds (NO internal synth preview!).
      stopAllAudition(silent: true, bumpPreviewSeq: false);
      _activeAuditionKey = 'voice:$cat:$num';
      _lastAuditionHardwareNote = layerNote;
      _flashTriggeredLayers(_selectedMidiNote, <int>[idx]);
    }
    notifyListeners();

    // Sequential hardware protocol:
    //   1. Send Voice Assign SysEx (Category + Voice Number) to DTX700
    //   2. Wait ~30ms for the DTX700 module to load the new Voice
    //   3. Send 1x MIDI Note-On on Channel 10 -> pure hardware DTX700 sound only!
    unawaited(
      _transmitVoiceAssignAndPreview(
        seq: seq,
        layerIdx: idx,
        zoneIdx: zoneIdx,
        layerNote: layerNote,
        cat: cat,
        num: num,
        nextVoice: nextVoice,
        resolved: resolved,
        enabled: enabled,
        previewHit: previewHit,
        auditionVel: auditionVel,
        channel: ch,
      ),
    );
  }

  Future<void> _transmitVoiceAssignAndPreview({
    required int seq,
    required int layerIdx,
    required int zoneIdx,
    required int layerNote,
    required int cat,
    required int num,
    required DtxVoiceParams nextVoice,
    required DtxVoiceLayerParams resolved,
    required bool enabled,
    required bool previewHit,
    required int auditionVel,
    required int channel,
  }) async {
    if (_autoSyncParameterChanges) {
      await midi.sendVoiceAssign(
        midiNote: layerNote,
        layerIndex: 0,
        voiceCategory: cat,
        voiceNumber: num,
        fullVoiceParams: nextVoice,
        description:
            '${kVoiceCategories[cat]} / ${formatVoiceLabel(cat, num)}',
      );
      if (layerIdx > 0 && zoneIdx >= 0) {
        await midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: layerIdx,
          slot: DtxHardwareLayerSlot(
            zoneIndex: zoneIdx,
            layerIndex: layerIdx,
            altStep: kitCommon.voiceLayerSwitch == 'Alternate' ? layerIdx : 0,
            midiChannel: channel,
            midiNote: enabled ? layerNote : 0,
            minVelocity: resolved.minVelocity,
            maxVelocity: resolved.maxVelocity,
          ),
          description:
              '${kAll36PadZones[zoneIdx].id} ${kVoiceLayerNames[layerIdx]} Note $layerNote',
        );
      }
    }
    if (!previewHit) return;
    if (voicePreviewDelay > Duration.zero) {
      await Future<void>.delayed(voicePreviewDelay);
    }
    if (_voicePreviewSeq != seq) return;
    // Pure hardware Yamaha DTX700 audition: 1x MIDI Note-On on Channel 10
    await midi.triggerNote(layerNote, auditionVel, channel: channel);
  }

  // -------------------------------------------------------------------------
  // QUICK VOICE NAVIGATION, FAVORITES (★) & AUTO-NEXT AUDITION TIMER
  // -------------------------------------------------------------------------

  String _voiceKey(int category, int number) => '$category:$number';

  bool isVoiceFavorite(int category, int number) =>
      _favoriteVoices.contains(_voiceKey(category, number));

  bool get isActiveVoiceFavorite => isVoiceFavorite(
        activeVoiceParams.voiceCategory,
        activeVoiceParams.voiceNumber,
      );

  void toggleFavoriteActiveVoice() {
    final v = activeVoiceParams;
    final key = _voiceKey(v.voiceCategory, v.voiceNumber);
    if (_favoriteVoices.contains(key)) {
      _favoriteVoices.remove(key);
    } else {
      _favoriteVoices.add(key);
    }
    notifyListeners();
  }

  void setFavoritesOnly(bool enabled) {
    if (_favoritesOnly == enabled) return;
    _favoritesOnly = enabled;
    notifyListeners();
  }

  /// Step forward (`delta > 0`) or backward (`delta < 0`) through voices in the
  /// active category (or favorite voices when [favoritesOnly] is active) and
  /// optionally fire a preview MIDI Note-On hit.
  void stepActiveVoice(int delta, {bool previewHit = true}) {
    final current = activeVoiceParams;
    int nextCat = current.voiceCategory;
    int nextNum = current.voiceNumber;

    if (_favoritesOnly && _favoriteVoices.isNotEmpty) {
      final sorted = _favoriteVoices.toList()..sort();
      final curKey = _voiceKey(current.voiceCategory, current.voiceNumber);
      final curIdx = sorted.indexOf(curKey);
      final targetIdx = curIdx < 0
          ? 0
          : (curIdx + (delta >= 0 ? 1 : -1)) % sorted.length;
      final parts = sorted[targetIdx].split(':');
      nextCat = int.tryParse(parts[0]) ?? current.voiceCategory;
      nextNum = int.tryParse(parts[1]) ?? current.voiceNumber;
    } else if (current.voiceCategory == kUserWaveCategoryIndex) {
      // Step through 1..500 User Waves.
      final maxW = waveLibrary.length;
      nextNum = ((current.voiceNumber - 1 + delta) % maxW + maxW) % maxW + 1;
    } else if (current.voiceCategory >= 0 &&
        current.voiceCategory < kDtxVoiceCategories.length) {
      final entries = kDtxVoiceCategories[current.voiceCategory].entries;
      if (entries.isNotEmpty) {
        var idx = entries.indexWhere((e) => e.number == current.voiceNumber);
        if (idx < 0) idx = 0;
        final target = (idx + delta) % entries.length;
        nextNum = entries[target < 0 ? target + entries.length : target].number;
      }
    } else {
      final maxN = maxVoiceNumberForCategory(current.voiceCategory);
      nextNum = ((current.voiceNumber + delta) % (maxN + 1) + (maxN + 1)) %
          (maxN + 1);
    }

    assignVoiceToActiveLayer(
      nextCat,
      nextNum,
      previewHit: previewHit,
    );
  }

  void setAutoNextInterval(int seconds) {
    final clamped = seconds.clamp(1, 15);
    if (_autoNextIntervalSec == clamped) return;
    _autoNextIntervalSec = clamped;
    if (_autoNextRunning) {
      startAutoNext();
    } else {
      notifyListeners();
    }
  }

  void toggleAutoNext() {
    if (_autoNextRunning) {
      stopAutoNext();
    } else {
      startAutoNext();
    }
  }

  void startAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextRunning = true;
    _autoNextTimer = Timer.periodic(
      Duration(seconds: _autoNextIntervalSec),
      (_) => stepActiveVoice(1, previewHit: true),
    );
    notifyListeners();
  }

  void stopAutoNext() {
    _autoNextTimer?.cancel();
    _autoNextTimer = null;
    if (!_autoNextRunning) return;
    _autoNextRunning = false;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // MIXER PER-CHANNEL HELPERS (Vol, Pan, Var/Cho/Rev Send)
  // -------------------------------------------------------------------------

  void updateNoteVolume(int midiNote, int volume) {
    final vol = volume.clamp(0, 127);
    final v = voiceParamsForNote(midiNote).copyWith(volume: vol);
    _writeNoteVoice(midiNote, v);
    final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
    midi.sendParameterChange(
      0x10,
      sub,
      0x03,
      <int>[vol],
      description: 'Mixer Vol Note $midiNote ($vol)',
    );
  }

  void updateNotePan(int midiNote, int pan) {
    final p = pan.clamp(-64, 63);
    final v = voiceParamsForNote(midiNote).copyWith(pan: p);
    _writeNoteVoice(midiNote, v);
    final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
    midi.sendParameterChange(
      0x10,
      sub,
      0x04,
      <int>[(p + 64).clamp(0, 127)],
      description: 'Mixer Pan Note $midiNote (${v.panLabel})',
    );
  }

  void updateNoteSends(
    int midiNote, {
    int? varSend,
    int? choSend,
    int? revSend,
  }) {
    final cur = voiceParamsForNote(midiNote);
    final v = cur.copyWith(
      varSend: varSend?.clamp(0, 127),
      choSend: choSend?.clamp(0, 127),
      revSend: revSend?.clamp(0, 127),
    );
    _writeNoteVoice(midiNote, v);
    final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    if (varSend != null) {
      midi.sendParameterChange(
        0x10,
        sub,
        0x07,
        <int>[v.varSend],
        description: 'Variation Send Note $midiNote (${v.varSend})',
      );
      midi.sendControlChange(
        94,
        v.varSend,
        channel: ch,
        description: 'CC#94 Variation Send (${v.varSend})',
      );
    }
    if (choSend != null) {
      midi.sendParameterChange(
        0x10,
        sub,
        0x06,
        <int>[v.choSend],
        description: 'Chorus Send Note $midiNote (${v.choSend})',
      );
      midi.sendControlChange(
        93,
        v.choSend,
        channel: ch,
        description: 'CC#93 Chorus Send (${v.choSend})',
      );
    }
    if (revSend != null) {
      midi.sendParameterChange(
        0x10,
        sub,
        0x05,
        <int>[v.revSend],
        description: 'Reverb Send Note $midiNote (${v.revSend})',
      );
      midi.sendControlChange(
        91,
        v.revSend,
        channel: ch,
        description: 'CC#91 Reverb Send (${v.revSend})',
      );
    }
  }

  // -------------------------------------------------------------------------
  // REVERB (0x14 0x20), CHORUS (0x14 0x30), VARIATION (0x14 0x40) & INSERTION
  // -------------------------------------------------------------------------

  void setReverbType(String effectName) {
    ambience.roomType = effectName;
    kitEffectTypes.reverbType = effectName;
    if (_autoSyncParameterChanges) {
      midi.sendEffectType(
        blockMid: 0x20,
        effectName: effectName,
        description: 'Reverb Type ($effectName)',
      );
    }
    notifyListeners();
  }

  void setReverbParam(int paramIndex, int wireValue, VoidCallback apply, {String? label}) {
    apply();
    if (_autoSyncParameterChanges) {
      midi.sendEffectParam(
        blockMid: 0x20,
        paramIndex: paramIndex,
        value: wireValue,
        description: label ?? 'Reverb Param #$paramIndex',
      );
    }
    notifyListeners();
  }

  void setReverbReturn(int value) {
    final v = value.clamp(0, 127);
    ambience.returnLevel = v;
    kitEffectMixer.revReturn = v;
    if (_autoSyncParameterChanges) {
      midi.sendParameterChange(
        0x14,
        0x20,
        0x24,
        <int>[v],
        description: 'Reverb Return ($v)',
      );
    }
    notifyListeners();
  }

  void setChorusType(String effectName) {
    ambience.fx1Type = effectName;
    kitEffectTypes.chorusType = effectName;
    if (_autoSyncParameterChanges) {
      midi.sendEffectType(
        blockMid: 0x30,
        effectName: effectName,
        description: 'Chorus Type ($effectName)',
      );
    }
    notifyListeners();
  }

  void setChorusParam(int paramIndex, int wireValue, VoidCallback apply, {String? label}) {
    apply();
    if (_autoSyncParameterChanges) {
      midi.sendEffectParam(
        blockMid: 0x30,
        paramIndex: paramIndex,
        value: wireValue,
        description: label ?? 'Chorus Param #$paramIndex',
      );
    }
    notifyListeners();
  }

  void setChorusReturn(int value) {
    final v = value.clamp(0, 127);
    ambience.chorusReturn = v;
    kitEffectMixer.choReturn = v;
    if (_autoSyncParameterChanges) {
      midi.sendParameterChange(
        0x14,
        0x30,
        0x24,
        <int>[v],
        description: 'Chorus Return ($v)',
      );
    }
    notifyListeners();
  }

  void setVariationType(String effectName) {
    ambience.fx2Type = effectName;
    kitEffectTypes.varType = effectName;
    masterFx.mfxType = effectName;
    if (_autoSyncParameterChanges) {
      midi.sendEffectType(
        blockMid: 0x40,
        effectName: effectName,
        description: 'Variation Type ($effectName)',
      );
    }
    notifyListeners();
  }

  void setVariationParam(int paramIndex, int wireValue, {String? paramKey, String? label}) {
    if (paramKey != null) {
      ambience.varParamValues[paramKey] = wireValue;
    }
    if (_autoSyncParameterChanges) {
      midi.sendEffectParam(
        blockMid: 0x40,
        paramIndex: paramIndex,
        value: wireValue,
        description: label ?? 'Variation Param #$paramIndex',
      );
    }
    notifyListeners();
  }

  void setVariationReturn(int value) {
    final v = value.clamp(0, 127);
    ambience.varReturn = v;
    kitEffectMixer.varReturn = v;
    masterFx.mfxDepth = v;
    if (_autoSyncParameterChanges) {
      midi.sendParameterChange(
        0x14,
        0x40,
        0x24,
        <int>[v],
        description: 'Variation Return ($v)',
      );
    }
    notifyListeners();
  }

  /// Kit Edit -> Effect -> Insertion (Per-Pad Variation Type & Depth):
  /// Sends Variation Effect Type (`0x14 0x40 0x00`), per-pad Variation Send
  /// (`0x10 <subIndex> 0x07` + `CC#94`), and Variation Return (`0x14 0x40 0x24`).
  void setPadInsertionEffect({String? effectType, int? depth}) {
    final fx = activePadEffect;
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    if (effectType != null) {
      fx.insertionType = effectType;
      ambience.fx2Type = effectType;
      kitEffectTypes.varType = effectType;
      if (_autoSyncParameterChanges) {
        midi.sendEffectType(
          blockMid: 0x40,
          effectName: effectType,
          description: '${selectedZone.id} Insertion Type ($effectType)',
        );
      }
    }
    if (depth != null) {
      final d = depth.clamp(0, 127);
      fx.insertionDepth = d;
      final cur = voiceParamsForNote(_selectedMidiNote);
      _writeNoteVoice(_selectedMidiNote, cur.copyWith(varSend: d));
      if (_autoSyncParameterChanges) {
        final sub = (_selectedMidiNote - kMinVoiceMidiNote).clamp(0, 81);
        midi.sendParameterChange(
          0x10,
          sub,
          0x07,
          <int>[d],
          description: '${selectedZone.id} Insertion Depth ($d)',
        );
        midi.sendParameterChange(
          0x14,
          0x40,
          0x24,
          <int>[d],
          description: 'Variation Return ($d)',
        );
        midi.sendControlChange(
          94,
          d,
          channel: ch,
          description: 'CC#94 Variation Depth ($d)',
        );
      }
    }
    notifyListeners();
  }

  void _writeNoteVoice(int midiNote, DtxVoiceParams voice) {
    final layers = layersForNote(midiNote);
    layers[0] = layers[0].copyWith(voice: voice);
    final rec = activeKitRecord;
    if (rec != null) {
      replaceRecord(
        _selectedKitIndex,
        writeVoiceParamsForNote(rec, midiNote, voice),
      );
    } else {
      _scratchVoices[midiNote] = voice;
      notifyListeners();
    }
  }

  // --- Layer Selection & Multi-Layer Editing ---

  void selectVoiceLayer(int layerIndex) {
    final clamped = layerIndex.clamp(0, 3);
    if (_activeLayerIndex == clamped) return;
    _activeLayerIndex = clamped;
    _syncActiveMidiAssignView();
    notifyListeners();
  }

  int _allocateLayerMidiNote(int padNote, int layerIndex) {
    if (layerIndex == 0) return padNote;
    // Pick an unused high MIDI note slot (63..94) matching Yamaha DTX700 Layer B/C/D mapping.
    final used = <int>{
      for (final z in kAll36PadZones) z.defaultMidiNote,
      for (final list in _noteLayers.values)
        for (final l in list)
          if (l.assignedMidiNote != null && l.assignedMidiNote! >= kMinVoiceMidiNote)
            l.assignedMidiNote!,
    };
    for (var n = 63; n <= kMaxVoiceMidiNote; n++) {
      if (!used.contains(n)) return n;
    }
    return (63 + layerIndex).clamp(kMinVoiceMidiNote, kMaxVoiceMidiNote);
  }

  void updateActiveLayer(
    DtxVoiceLayerParams nextLayer, {
    int? sysexOffset,
    List<int>? sysexData,
    String? description,
  }) {
    _recordUndoCheckpoint(description ?? 'Layer Edit');
    final layers = layersForNote(_selectedMidiNote);
    final idx = _activeLayerIndex.clamp(0, 3);
    final prevLayer = layers[idx];

    // Resolve exact hardware MIDI note slot for this layer (A = pad note,
    // B/C/D = assigned note in 0x16100A -> voice block in 0x101A00).
    int? layerNote = nextLayer.assignedMidiNote ?? prevLayer.assignedMidiNote;
    if (idx == 0 && layerNote == null) {
      layerNote = _selectedMidiNote;
    } else if (nextLayer.enabled &&
        !nextLayer.isSkip &&
        (layerNote == null || layerNote < 0 || layerNote > 127)) {
      layerNote = _allocateLayerMidiNote(_selectedMidiNote, idx);
    }
    final resolvedLayer = nextLayer.copyWith(assignedMidiNote: layerNote);
    layers[idx] = resolvedLayer;

    final zoneIdx =
        kAll36PadZones.indexWhere((z) => z.defaultMidiNote == _selectedMidiNote);
    final targetVoiceNote =
        (layerNote != null && layerNote >= kMinVoiceMidiNote && layerNote <= kMaxVoiceMidiNote)
            ? layerNote
            : _selectedMidiNote;
    final zoneAssign = midiAssignForZone(selectedZone.id);
    zoneAssign
      ..note = resolvedLayer.midiAssignNoteValue
      ..velLimitLo = resolvedLayer.minVelocity
      ..velLimitHi = resolvedLayer.maxVelocity;
    kitMidiAssign.copyFrom(zoneAssign);

    // Persist voice block (`0x101A00`) + 8-byte Layer Slot (`0x16100A`) into `.kit700`
    final rec = activeKitRecord;
    if (rec != null) {
      var updated =
          writeVoiceParamsForNote(rec, targetVoiceNote, resolvedLayer.voice);
      if (zoneIdx >= 0) {
        final hwSlot = _buildHwLayerSlot(
          zoneIdx: zoneIdx,
          layerIdx: idx,
          layer: resolvedLayer,
          assign: zoneAssign,
        );
        updated = writeZoneLayerSlot(updated, zoneIdx, idx, hwSlot);
      }
      replaceRecord(_selectedKitIndex, updated);
    } else {
      if (idx == 0) {
        _scratchVoices[_selectedMidiNote] = resolvedLayer.voice;
      } else if (layerNote != null) {
        _scratchVoices[layerNote] = resolvedLayer.voice;
      }
      _hasUnsavedChanges = true;
      notifyListeners();
    }

    autoMatchUserWavesFromActiveKit();
    if (!_autoSyncParameterChanges) return;

    final voiceChanged =
        prevLayer.voice.voiceCategory != resolvedLayer.voice.voiceCategory ||
            prevLayer.voice.voiceNumber != resolvedLayer.voice.voiceNumber;
    final noteSlotChanged = prevLayer.enabled != resolvedLayer.enabled ||
        prevLayer.isSkip != resolvedLayer.isSkip ||
        prevLayer.assignedMidiNote != resolvedLayer.assignedMidiNote ||
        prevLayer.minVelocity != resolvedLayer.minVelocity ||
        prevLayer.maxVelocity != resolvedLayer.maxVelocity ||
        (idx > 0 && resolvedLayer.enabled && voiceChanged);

    // Transmit 8-byte Layer Slot (`0x16` MIDI Assign Note 1–4) whenever Enable,
    // assigned Note, Velocity Range, or Layer B/C/D Voice changes!
    if (zoneIdx >= 0 && noteSlotChanged) {
      final hwSlot = _buildHwLayerSlot(
        zoneIdx: zoneIdx,
        layerIdx: idx,
        layer: resolvedLayer,
        assign: zoneAssign,
      );
      unawaited(
        midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: idx,
          slot: hwSlot,
          description:
              '${kAll36PadZones[zoneIdx].id} ${kVoiceLayerNames[idx]} -> ${formatDtxMidiAssignNote(resolvedLayer.midiAssignNoteValue)} (Vel ${resolvedLayer.minVelocity}–${resolvedLayer.maxVelocity})',
        ),
      );
    }

    // If category or voice number changed (or newly enabled B/C/D layer),
    // send complete Voice Assign SysEx + 26B Bulk to target note!
    if (voiceChanged || (idx > 0 && !prevLayer.enabled && resolvedLayer.enabled)) {
      unawaited(
        midi.sendVoiceAssign(
          midiNote: targetVoiceNote,
          layerIndex: 0, // targetVoiceNote directly addresses 0x10 <subIndex>
          voiceCategory: resolvedLayer.voice.voiceCategory,
          voiceNumber: resolvedLayer.voice.voiceNumber,
          fullVoiceParams: resolvedLayer.voice,
          description: description,
        ),
      );
      return;
    }

    if (sysexOffset != null && sysexData != null) {
      unawaited(
        midi.sendLayerParamChange(
          midiNote: targetVoiceNote,
          layerIndex: idx == 0 ? 0 : idx,
          paramOffset: sysexOffset,
          data: sysexData,
          description: '${kVoiceLayerNames[idx]} ${description ?? ''}'.trim(),
        ),
      );
    }
  }

  DtxHardwareLayerSlot _buildHwLayerSlot({
    required int zoneIdx,
    required int layerIdx,
    required DtxVoiceLayerParams layer,
    required KitMidiAssignState assign,
  }) {
    final msgTypeIdx = kDtxMidiMessageTypes.indexOf(assign.messageType);
    final rawNote = layer.isSkip
        ? 0x7F
        : (layer.enabled && layer.assignedMidiNote != null)
            ? layer.assignedMidiNote!.clamp(0, 127)
            : 0;
    final altStep = assign.mode == 'Alternate'
        ? layerIdx
        : (assign.mode == 'Hold' ? 4 : 0);
    return DtxHardwareLayerSlot(
      zoneIndex: zoneIdx,
      layerIndex: layerIdx,
      messageType: msgTypeIdx < 0 ? 0 : msgTypeIdx,
      altStep: altStep,
      midiChannel: (assign.midiCh - 1).clamp(0, 15),
      midiNote: rawNote,
      gateTime: (assign.gateTime * 10).round().clamp(0, 99),
      minVelocity: layer.minVelocity,
      maxVelocity: layer.maxVelocity,
      flags: (assign.rcvKeyOff ? 1 : 0) |
          ((assign.trgMonoPoly == 'Mono' ? 1 : 0) << 1),
    );
  }

  // -------------------------------------------------------------------------
  // FULL YAMAHA DTX700 MIDI -> ASSIGN + NOTE (0..127) OCCUPANCY BOARD +
  // LAYER SOUND SAVE / DISCARD SNAPSHOT ENGINE
  // -------------------------------------------------------------------------

  KitMidiAssignState midiAssignForZone(String zoneId) {
    return _zoneMidiAssign.putIfAbsent(zoneId, () {
      final zone = findPadZoneById(zoneId);
      final layers = layersForNote(zone.defaultMidiNote);
      final l0 = layers.first;
      return KitMidiAssignState()
        ..note = l0.midiAssignNoteValue
        ..mode = kitCommon.voiceLayerSwitch == 'Alternate'
            ? 'Alternate'
            : (kitCommon.voiceHoldMode ? 'Hold' : 'Stack')
        ..velLimitLo = l0.minVelocity
        ..velLimitHi = l0.maxVelocity;
    });
  }

  void _syncActiveMidiAssignView() {
    final zone = selectedZone;
    final assign = midiAssignForZone(zone.id);
    final layers = layersForNote(_selectedMidiNote);
    final activeL = layers[_activeLayerIndex.clamp(0, 3)];
    assign
      ..note = activeL.midiAssignNoteValue
      ..velLimitLo = activeL.minVelocity
      ..velLimitHi = activeL.maxVelocity;
    kitMidiAssign.copyFrom(assign);
  }

  /// Update any field of the active Pad Zone's `MIDI -> Assign` configuration
  /// and synchronize with `Layer A–D` + send SysEx Parameter Change to DTX700.
  void updateActiveMidiAssign(
    void Function(KitMidiAssignState assign) mutate, {
    int? paramOffset,
    List<int>? paramData,
    String? description,
  }) {
    _recordUndoCheckpoint(description ?? 'MIDI Assign Edit');
    final zone = selectedZone;
    final assign = midiAssignForZone(zone.id);
    mutate(assign);
    // Clamp authentic DTX700 ranges
    assign
      ..midiCh = assign.midiCh.clamp(1, 16)
      ..gateTime = (assign.gateTime.clamp(0.0, 9.9) * 10).round() / 10.0
      ..maskTime = assign.maskTime.clamp(0, 64)
      ..velLimitLo = assign.velLimitLo.clamp(1, 127)
      ..velLimitHi = assign.velLimitHi.clamp(assign.velLimitLo, 127)
      ..velCrossFade = assign.velCrossFade.clamp(0, 127)
      ..trgVel = assign.trgVel.clamp(0, 127)
      ..trgAltGrp = assign.trgAltGrp.clamp(0, 15)
      ..ccNo = assign.ccNo.clamp(1, 95)
      ..ccVal = assign.ccVal.clamp(0, 127)
      ..pcMsb = assign.pcMsb < 0 ? -1 : assign.pcMsb.clamp(0, 127)
      ..pcLsb = assign.pcLsb < 0 ? -1 : assign.pcLsb.clamp(0, 127)
      ..pcNumber = assign.pcNumber.clamp(1, 128);

    // Sync Stack / Alternate / Hold mode back to Kit Common
    if (assign.mode == 'Alternate') {
      kitCommon
        ..voiceLayerSwitch = 'Alternate'
        ..voiceHoldMode = false;
    } else if (assign.mode == 'Hold') {
      kitCommon
        ..voiceLayerSwitch = 'Stack'
        ..voiceHoldMode = true;
    } else {
      kitCommon
        ..voiceLayerSwitch = 'Stack'
        ..voiceHoldMode = false;
    }

    // Sync VelLimitLo/Hi into the currently selected Layer
    final layers = layersForNote(_selectedMidiNote);
    final layerIdx = _activeLayerIndex.clamp(0, 3);
    layers[layerIdx] = layers[layerIdx].copyWith(
      minVelocity: assign.velLimitLo,
      maxVelocity: assign.velLimitHi,
    );

    kitMidiAssign.copyFrom(assign);
    _hasUnsavedChanges = true;
    notifyListeners();

    if (!_autoSyncParameterChanges) return;

    final zoneIdx = kAll36PadZones.indexWhere((z) => z.id == zone.id);
    if (zoneIdx >= 0) {
      final hwSlot = _buildHwLayerSlot(
        zoneIdx: zoneIdx,
        layerIdx: layerIdx,
        layer: layers[layerIdx],
        assign: assign,
      );
      unawaited(
        midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: layerIdx,
          slot: hwSlot,
          description: description ?? 'MIDI Assign (${assign.messageType})',
        ),
      );
    }
    if (paramOffset != null && paramData != null) {
      unawaited(
        midi.sendParameterChange(
          0x11,
          zone.padNumber,
          paramOffset,
          paramData,
          description: description ?? 'MIDI Assign Param',
        ),
      );
    }
  }

  /// Directly bind a MIDI Assign Note value (`kDtxMidiNoteOff` = Off, `0..127`,
  /// or `kDtxMidiNoteSkip` = Skip) to Layer A/B/C/D (`0..3`) of the target pad,
  /// updating `0x16100A` + mapping the Voice to that note + transmitting SysEx!
  void assignMidiNoteToLayer(
    int noteValue, {
    int? padMidiNote,
    int? layerIndex,
  }) {
    final targetPadNote = padMidiNote ?? _selectedMidiNote;
    final idx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final layers = layersForNote(targetPadNote);
    final prev = layers[idx];

    if (noteValue <= kDtxMidiNoteOff) {
      final updated = prev.copyWith(
        enabled: false,
        isSkip: false,
        clearAssignedMidiNote: true,
      );
      _applySpecificLayerUpdate(
        targetPadNote,
        idx,
        updated,
        description: '${kVoiceLayerNames[idx]} Note -> Off',
      );
      return;
    }

    if (noteValue >= kDtxMidiNoteSkip) {
      final updated = prev.copyWith(
        enabled: false,
        isSkip: true,
        clearAssignedMidiNote: true,
      );
      _applySpecificLayerUpdate(
        targetPadNote,
        idx,
        updated,
        description: '${kVoiceLayerNames[idx]} Note -> Skip',
      );
      return;
    }

    final clamped = noteValue.clamp(0, 127);
    final updated = prev.copyWith(
      enabled: true,
      isSkip: false,
      assignedMidiNote: clamped,
    );
    _applySpecificLayerUpdate(
      targetPadNote,
      idx,
      updated,
      description:
          '${kVoiceLayerNames[idx]} Note -> ${formatDtxMidiAssignNote(clamped)}',
      forceSendVoice: true,
    );
  }

  void _applySpecificLayerUpdate(
    int targetPadNote,
    int idx,
    DtxVoiceLayerParams resolvedLayer, {
    String? description,
    bool forceSendVoice = false,
  }) {
    _recordUndoCheckpoint(description ?? 'Layer Note Assign');
    final layers = layersForNote(targetPadNote);
    layers[idx] = resolvedLayer;

    final zoneIdx =
        kAll36PadZones.indexWhere((z) => z.defaultMidiNote == targetPadNote);
    final zone = zoneIdx >= 0 ? kAll36PadZones[zoneIdx] : selectedZone;
    final assign = midiAssignForZone(zone.id);
    if (targetPadNote == _selectedMidiNote && idx == _activeLayerIndex) {
      assign.note = resolvedLayer.midiAssignNoteValue;
      kitMidiAssign.copyFrom(assign);
    }

    final voiceNote = (resolvedLayer.assignedMidiNote != null &&
            resolvedLayer.assignedMidiNote! >= kMinVoiceMidiNote &&
            resolvedLayer.assignedMidiNote! <= kMaxVoiceMidiNote)
        ? resolvedLayer.assignedMidiNote!
        : targetPadNote;

    final rec = activeKitRecord;
    if (rec != null) {
      var updated = writeVoiceParamsForNote(rec, voiceNote, resolvedLayer.voice);
      if (zoneIdx >= 0) {
        final hwSlot = _buildHwLayerSlot(
          zoneIdx: zoneIdx,
          layerIdx: idx,
          layer: resolvedLayer,
          assign: assign,
        );
        updated = writeZoneLayerSlot(updated, zoneIdx, idx, hwSlot);
      }
      replaceRecord(_selectedKitIndex, updated);
    } else {
      _scratchVoices[voiceNote] = resolvedLayer.voice;
      _hasUnsavedChanges = true;
      notifyListeners();
    }

    if (!_autoSyncParameterChanges) return;
    if (zoneIdx >= 0) {
      final hwSlot = _buildHwLayerSlot(
        zoneIdx: zoneIdx,
        layerIdx: idx,
        layer: resolvedLayer,
        assign: assign,
      );
      unawaited(
        midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: idx,
          slot: hwSlot,
          description: description,
        ),
      );
    }
    if (forceSendVoice && resolvedLayer.enabled) {
      unawaited(
        midi.sendVoiceAssign(
          midiNote: voiceNote,
          layerIndex: 0,
          voiceCategory: resolvedLayer.voice.voiceCategory,
          voiceNumber: resolvedLayer.voice.voiceNumber,
          fullVoiceParams: resolvedLayer.voice,
          description: description,
        ),
      );
    }
  }

  /// Build complete MIDI Note Occupancy Map (`0..127`) across all 36 Pad Zones
  /// and all 4 Layers (`A, B, C, D`) of the active Kit!
  Map<int, List<MidiNoteOccupant>> computeMidiNoteOccupancyMap() {
    final map = <int, List<MidiNoteOccupant>>{};
    for (final zone in kAll36PadZones) {
      final layers = layersForNote(zone.defaultMidiNote);
      final dispZone = padDisplayName(zone.id, fallback: zone.id);
      for (var li = 0; li < layers.length; li++) {
        final l = layers[li];
        if (!l.enabled || l.isSkip) continue;
        final assigned = l.assignedMidiNote ?? (li == 0 ? zone.defaultMidiNote : null);
        if (assigned == null || assigned < 0 || assigned > 127) continue;
        final catIdx = l.voice.voiceCategory.clamp(0, kVoiceCategories.length - 1);
        final catName = kVoiceCategories[catIdx];
        final vName = formatVoiceLabel(catIdx, l.voice.voiceNumber);
        map.putIfAbsent(assigned, () => <MidiNoteOccupant>[]).add(
              MidiNoteOccupant(
                midiNote: assigned,
                zoneId: zone.id,
                zoneDisplayName: dispZone,
                layerIndex: li,
                voiceCategoryName: catName,
                voiceName: vName,
              ),
            );
      }
    }
    return map;
  }

  /// Capture a complete snapshot of all 4 Layers (A/B/C/D), External Sampler slots,
  /// and MIDI Assign config for [padMidiNote] before opening `Layer Sound`.
  DtxZoneLayerEditSnapshot captureZoneLayerSnapshot(int padMidiNote) {
    final zone = kAll36PadZones
            .where((z) => z.defaultMidiNote == padMidiNote)
            .cast<DtxPadZone?>()
            .firstOrNull ??
        selectedZone;
    final layers = layersForNote(padMidiNote)
        .map((l) => l.copyWith(voice: l.voice.copyWith()))
        .toList(growable: false);
    final slots = List<ExternalSamplerSlot>.generate(
      4,
      (i) => samplerSlotFor(padMidiNote, i),
      growable: false,
    );
    return DtxZoneLayerEditSnapshot(
      padMidiNote: padMidiNote,
      zoneId: zone.id,
      layers: layers,
      samplerSlots: slots,
      midiAssign: midiAssignForZone(zone.id).clone(),
      voiceLayerSwitch: kitCommon.voiceLayerSwitch,
    );
  }

  /// Commit all 4 Layers (A/B/C/D) of [padMidiNote] into the Kit state and
  /// transmit complete Layer Slot (`0x16`) + Voice Assign (`0x10`) SysEx to DTX700.
  Future<String> saveZoneLayersToHardware(int padMidiNote) async {
    final layers = layersForNote(padMidiNote);
    final zoneIdx =
        kAll36PadZones.indexWhere((z) => z.defaultMidiNote == padMidiNote);
    final zone = zoneIdx >= 0 ? kAll36PadZones[zoneIdx] : selectedZone;
    final assign = midiAssignForZone(zone.id);

    var rec = activeKitRecord;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      final voiceNote = (l.assignedMidiNote != null &&
              l.assignedMidiNote! >= kMinVoiceMidiNote &&
              l.assignedMidiNote! <= kMaxVoiceMidiNote)
          ? l.assignedMidiNote!
          : padMidiNote;
      if (rec != null) {
        rec = writeVoiceParamsForNote(rec, voiceNote, l.voice);
        if (zoneIdx >= 0) {
          rec = writeZoneLayerSlot(
            rec,
            zoneIdx,
            i,
            _buildHwLayerSlot(
              zoneIdx: zoneIdx,
              layerIdx: i,
              layer: l,
              assign: assign,
            ),
          );
        }
      } else {
        _scratchVoices[voiceNote] = l.voice;
      }

      if (midi.isOutConnected && zoneIdx >= 0) {
        await midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: i,
          slot: _buildHwLayerSlot(
            zoneIdx: zoneIdx,
            layerIdx: i,
            layer: l,
            assign: assign,
          ),
          description: 'Save ${zone.id} ${kVoiceLayerNames[i]}',
        );
        if (l.enabled) {
          await midi.sendVoiceAssign(
            midiNote: voiceNote,
            layerIndex: 0,
            voiceCategory: l.voice.voiceCategory,
            voiceNumber: l.voice.voiceNumber,
            fullVoiceParams: l.voice,
            description: 'Save ${zone.id} ${kVoiceLayerNames[i]} Voice',
          );
        }
      }
    }
    if (rec != null) {
      replaceRecord(_selectedKitIndex, rec);
    }
    if (persistWaveNames) {
      saveProjectStateToDisk();
    }
    notifyListeners();
    return 'Perubahan Layer ${zone.id} berhasil disimpan & disinkronkan ke modul DTX700.';
  }

  /// Discard unsaved Layer Sound edits by restoring [snapshot] verbatim and
  /// re-transmitting the original values to the connected DTX700 module.
  Future<void> restoreZoneLayerSnapshot(
    DtxZoneLayerEditSnapshot snapshot, {
    bool syncToHardware = true,
  }) async {
    _noteLayers[snapshot.padMidiNote] = snapshot.layers
        .map((l) => l.copyWith(voice: l.voice.copyWith()))
        .toList();
    kitCommon.voiceLayerSwitch = snapshot.voiceLayerSwitch;
    final assign = midiAssignForZone(snapshot.zoneId);
    assign.copyFrom(snapshot.midiAssign);
    if (selectedZone.id == snapshot.zoneId) {
      kitMidiAssign.copyFrom(assign);
    }
    for (var i = 0; i < snapshot.samplerSlots.length; i++) {
      final slot = snapshot.samplerSlots[i];
      sampler.updateSlot(activeKitStorageKey, snapshot.padMidiNote, i, slot);
      _syncModuleMuteForSlot(snapshot.padMidiNote, i, slot);
    }

    final zoneIdx = kAll36PadZones
        .indexWhere((z) => z.defaultMidiNote == snapshot.padMidiNote);
    var rec = activeKitRecord;
    for (var i = 0; i < snapshot.layers.length; i++) {
      final l = snapshot.layers[i];
      final voiceNote = (l.assignedMidiNote != null &&
              l.assignedMidiNote! >= kMinVoiceMidiNote &&
              l.assignedMidiNote! <= kMaxVoiceMidiNote)
          ? l.assignedMidiNote!
          : snapshot.padMidiNote;
      if (rec != null) {
        rec = writeVoiceParamsForNote(rec, voiceNote, l.voice);
        if (zoneIdx >= 0) {
          rec = writeZoneLayerSlot(
            rec,
            zoneIdx,
            i,
            _buildHwLayerSlot(
              zoneIdx: zoneIdx,
              layerIdx: i,
              layer: l,
              assign: assign,
            ),
          );
        }
      } else {
        _scratchVoices[voiceNote] = l.voice;
      }
      if (syncToHardware && midi.isOutConnected && zoneIdx >= 0) {
        await midi.sendLayerSlotSysex(
          zoneIndex: zoneIdx,
          layerIndex: i,
          slot: _buildHwLayerSlot(
            zoneIdx: zoneIdx,
            layerIdx: i,
            layer: l,
            assign: assign,
          ),
          description: 'Discard Revert ${snapshot.zoneId} ${kVoiceLayerNames[i]}',
        );
        if (l.enabled) {
          await midi.sendVoiceAssign(
            midiNote: voiceNote,
            layerIndex: 0,
            voiceCategory: l.voice.voiceCategory,
            voiceNumber: l.voice.voiceNumber,
            fullVoiceParams: l.voice,
            description: 'Discard Revert ${snapshot.zoneId} ${kVoiceLayerNames[i]}',
          );
        }
      }
    }
    if (rec != null) {
      replaceRecord(_selectedKitIndex, rec);
    }
    autoMatchUserWavesFromActiveKit();
    notifyListeners();
  }

  /// Pull the currently active Kit & Layer A/B/C/D parameters directly from the
  /// connected Yamaha DTX700 module via SysEx Bulk Dump Request and auto-match
  /// any User Wave references (`Wave 001..500`) to `waveLibrary`.
  Future<MidiTransferResult> syncActiveKitFromModule({
    void Function(double progress, String status)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final res = await midi.receiveCurrentKit(
      onProgress: onProgress ?? (_, __) {},
      isCancelled: isCancelled ?? () => false,
    );
    if (res.success && res.singleKitRecord != null) {
      _hasReceivedKitThisSession = true;
      final targetIdx = _selectedKitIndex >= 0 ? _selectedKitIndex : 0;
      setReceivedSingleKit(targetIdx, res.singleKitRecord!);
      _parseLayersFromKitRecord(res.singleKitRecord!);
      autoMatchUserWavesFromActiveKit();
      _captureInitialKitSnapshot();
      notifyListeners();
    }
    return res;
  }

  /// Parse all 36 Pad Zones x 4 Layers (A, B, C, D) byte-accurately from Yamaha
  /// DTX-700 Bulk Dump blocks `0x16100A` (layer note/velocity/mode map) and
  /// `0x101A00` (82 per-note voice parameter blocks), verified against `FACTORY.kit700`.
  void _parseLayersFromKitRecord(Uint8List record) {
    var sawAlternate = false;
    for (var z = 0; z < kAll36PadZones.length; z++) {
      final zone = kAll36PadZones[z];
      final slots = readZoneLayerSlots(record, z);
      final parsed = <DtxVoiceLayerParams>[];
      for (var l = 0; l < 4; l++) {
        final slot = slots[l];
        final enabled = l == 0 ? true : slot.isEnabled;
        final voiceNote = slot.isEnabled ? slot.midiNote : zone.defaultMidiNote;
        final voice = readVoiceParamsForNote(record, voiceNote);
        if (l > 0 && slot.isEnabled && slot.altStep > 0) {
          sawAlternate = true;
        }
        parsed.add(
          DtxVoiceLayerParams(
            enabled: enabled,
            voice: voice,
            minVelocity: slot.minVelocity,
            maxVelocity: slot.maxVelocity,
            assignedMidiNote: slot.isEnabled
                ? slot.midiNote
                : (l == 0 ? zone.defaultMidiNote : null),
            altStep: slot.altStep,
          ),
        );
      }
      _noteLayers[zone.defaultMidiNote] = parsed;
    }
    if (sawAlternate) {
      kitCommon.voiceLayerSwitch = 'Alternate';
    }
  }

  /// Auto-Match Index: Scan active kit & all Layers A–D for `User Wave #NNN`
  /// references and link them to slots `001`–`500` in Wave Manager!
  void autoMatchUserWavesFromActiveKit() {
    _waveSlotLinkedZones.clear();
    for (final zone in kAll36PadZones) {
      final layers = _noteLayers[zone.defaultMidiNote];
      if (layers != null) {
        for (var l = 0; l < layers.length; l++) {
          final v = layers[l].voice;
          if (v.voiceCategory == kUserWaveCategoryIndex &&
              v.voiceNumber >= 1 &&
              v.voiceNumber <= waveLibrary.length) {
            _waveSlotLinkedZones
                .putIfAbsent(v.voiceNumber, () => <String>{})
                .add('${zone.id} (${kVoiceLayerNames[l]})');
          }
        }
      } else {
        final v = voiceParamsForNote(zone.defaultMidiNote);
        if (v.voiceCategory == kUserWaveCategoryIndex &&
            v.voiceNumber >= 1 &&
            v.voiceNumber <= waveLibrary.length) {
          _waveSlotLinkedZones
              .putIfAbsent(v.voiceNumber, () => <String>{})
              .add(zone.id);
        }
      }
    }
  }

  // --- Two-Way MIDI Sync + Auto-Select Pad on Hit (MIDI Learn) ---

  void setAutoSelectPadOnHit(bool enabled) {
    if (_autoSelectPadOnHit == enabled) return;
    _autoSelectPadOnHit = enabled;
    notifyListeners();
  }

  /// Called automatically when hardware DTX-700 sends Bank Select + Program Change
  /// (e.g., turning the `+ / -` dial on the physical module).
  /// Uses hardware-verified linear 60-Kit mapping:
  ///   - `program 0..49`  -> Preset Kit `P001`–`P050` (Kit 01–50)
  ///   - `program 50..59` -> User Kit   `U01`–`U10`   (Kit 51–60)
  void selectKitFromHardwareWithBank(
    int? bankMsb,
    int? bankLsb,
    int program,
  ) {
    selectKitFromHardware(program);
  }

  /// Called automatically when hardware DTX-700 sends a MIDI Program Change (`0..59`).
  /// Maps `0..49` -> Preset Kits `P001`–`P050` and `50..59` -> User Kits `U01`–`U10`.
  void selectKitFromHardware(int program) {
    if (program < 0 || program >= kDtxPresetKitCount + kDtxUserKitCount) return;

    // 0..49 -> Preset Kit P001..P050 (Kit 01–50 on module)
    if (program < kDtxPresetKitCount) {
      final presetNum = (program + 1).clamp(1, kDtxPresetKitList.length);
      if (kitCommon.usingPresetKit && kitCommon.presetKitNumber == presetNum) {
        return;
      }
      kitCommon.usingPresetKit = true;
      kitCommon.presetKitNumber = presetNum;
      autoMatchUserWavesFromActiveKit();
      _captureInitialKitSnapshot();
      notifyListeners();
      scheduleAutoLoadActiveKit(
        reason: 'Hardware Preset P${presetNum.toString().padLeft(3, '0')}',
      );
      return;
    }

    // 50..59 -> User Kit U01..U10 (Kit 51–60 on module)
    final userIdx = (program - kDtxPresetKitCount).clamp(0, kDtxUserKitCount - 1);
    if (_container == null || userIdx >= _container!.records.length) {
      ensureUserKitBank();
    }
    final c = _container;
    if (c == null || userIdx >= c.records.length) return;
    if (!kitCommon.usingPresetKit && _selectedKitIndex == userIdx) return;
    kitCommon.usingPresetKit = false;
    _selectedKitIndex = userIdx;
    _syncCommonFromActiveKit();
    if (activeKitRecord != null) {
      _parseLayersFromKitRecord(activeKitRecord!);
    }
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();
    notifyListeners();
    scheduleAutoLoadActiveKit(
      reason: 'Hardware ${formatKitNumber(userIdx)} (Kit ${51 + userIdx})',
    );
  }

  /// Evaluate which Layers (A=0, B=1, C=2, D=3) fire for [midiNote] at [velocity]
  /// according to each layer's `enabled`, `minVelocity..maxVelocity`, and the
  /// Kit Common `Stack / Alternate` setting.
  List<int> evaluateTriggeredLayers(int midiNote, int velocity) {
    final layers = layersForNote(midiNote);
    final vel = velocity.clamp(1, 127);
    final matching = <int>[];
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (l.enabled && vel >= l.minVelocity && vel <= l.maxVelocity) {
        matching.add(i);
      }
    }
    if (matching.isEmpty) return const <int>[];
    if (kitCommon.voiceLayerSwitch == 'Alternate' && matching.length > 1) {
      final cursor = _alternateLayerCursor[midiNote] ?? 0;
      final picked = matching[cursor % matching.length];
      _alternateLayerCursor[midiNote] = (cursor + 1) % matching.length;
      return <int>[picked];
    }
    return matching;
  }

  void _flashTriggeredLayers(int midiNote, List<int> layerIndices) {
    _lastTriggeredLayerNote = midiNote;
    _flashingLayers
      ..clear()
      ..addAll(layerIndices);
    _layerFlashTimer?.cancel();
    _layerFlashTimer = Timer(const Duration(milliseconds: 240), () {
      _flashingLayers.clear();
      notifyListeners();
    });
  }

  /// Build current 5-band Master EQ DSP specs for local offline audio preview.
  List<SynthEqBandSpec> _buildMasterEqSynthSpecs() {
    return <SynthEqBandSpec>[
      for (var i = 0; i < masterEqBands.length; i++)
        SynthEqBandSpec(
          freq: masterEqBands[i].freq,
          gainDb: masterEqBands[i].gain,
          q: masterEqBands[i].q,
          isLowShelf: i == 0 && masterEqBands[i].isShelf,
          isHighShelf: i == masterEqBands.length - 1 && masterEqBands[i].isShelf,
        ),
    ];
  }

  /// Trigger distinct offline audio preview for each triggered layer when not
  /// relying purely on hardware audio (never sends MIDI).
  void _playOfflinePreviewForLayers(
    int midiNote,
    int velocity,
    List<int> triggeredLayerIndices,
  ) {
    if (!offlineSynth.enabled || midi.isOutConnected) return;
    final layers = layersForNote(midiNote);
    final eqSpecs = _buildMasterEqSynthSpecs();
    final muff = mufflingForNote(midiNote);
    for (final idx in triggeredLayerIndices) {
      if (idx < 0 || idx >= layers.length) continue;
      final v = layers[idx].voice;
      final scaledVel = ((velocity * v.volume) / 127.0).round().clamp(1, 127);
      String? linkedWav;
      if (v.voiceCategory == kUserWaveCategoryIndex &&
          v.voiceNumber >= 1 &&
          v.voiceNumber <= waveLibrary.length) {
        linkedWav = waveLibrary[v.voiceNumber - 1].linkedFilePath;
      }
      final pcm = offlineSynth.synthesizePadHit(
        voiceCategory: v.voiceCategory,
        voiceNumber: v.voiceNumber,
        velocity: scaledVel,
        tuningSemitones: v.tune,
        muffling: muff,
        eqBands: eqSpecs,
      );
      unawaited(
        offlineSynth.playPcmNonBlocking(pcm, linkedWavPath: linkedWav),
      );
    }
  }

  // -------------------------------------------------------------------------
  // EXTERNAL LOW-LATENCY POLYPHONIC WAV SAMPLER INTEGRATION
  // -------------------------------------------------------------------------

  ExternalSamplerSlot samplerSlotFor(int midiNote, int layerIndex) =>
      sampler.slotFor(activeKitStorageKey, midiNote, layerIndex);

  ExternalSamplerSlot get activeLayerSamplerSlot =>
      samplerSlotFor(_selectedMidiNote, _activeLayerIndex);

  int get activeKitExternalWavCount =>
      sampler.externalSlotCountForKit(activeKitStorageKey);

  /// Whether any enabled layer on [midiNote] uses External or Hybrid WAV Sampler.
  bool noteHasExternalSampler(int midiNote) {
    final layers = layersForNote(midiNote);
    for (var i = 0; i < layers.length; i++) {
      if (!layers[i].enabled) continue;
      final slot = samplerSlotFor(midiNote, i);
      if (slot.soundSource != PadSoundSource.moduleInternal) {
        return true;
      }
    }
    return false;
  }

  /// Synchronize automatic DTX700 module voice mute (`10 <sub> 03 00`) when a
  /// pad layer is set to `External App Sampler` with `muteModuleVoice == true`,
  /// and automatically restore the original hardware voice volume when switched
  /// back to `Module Internal` / `Hybrid` or unmuted.
  void _syncModuleMuteForSlot(
    int midiNote,
    int layerIndex,
    ExternalSamplerSlot slot,
  ) {
    final kitKey = activeKitStorageKey;
    final key = '$kitKey|${ExternalWavSamplerController.slotKey(midiNote, layerIndex)}';
    final layers = layersForNote(midiNote);
    final layer = layers[layerIndex.clamp(0, 3)];
    final targetNote = layer.assignedMidiNote ?? midiNote;
    final shouldMute =
        slot.soundSource == PadSoundSource.externalSampler && slot.muteModuleVoice;

    if (shouldMute) {
      if (!_savedPreMuteVolumes.containsKey(key)) {
        final prevVol = layer.voice.volume > 0 ? layer.voice.volume : 100;
        _savedPreMuteVolumes[key] = prevVol;
        midi.sendVoiceParamChange(
          targetNote,
          0x03,
          const <int>[0],
          description: 'Mute Module Pad Voice (External Sampler)',
        );
      }
    } else if (_savedPreMuteVolumes.containsKey(key)) {
      final restoreVol = _savedPreMuteVolumes.remove(key)!.clamp(1, 127);
      midi.sendVoiceParamChange(
        targetNote,
        0x03,
        <int>[restoreVol],
        description: 'Restore Module Pad Voice Volume ($restoreVol)',
      );
    }
  }

  void setLayerSoundSource(
    PadSoundSource source, {
    int? midiNote,
    int? layerIndex,
  }) {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final prev = samplerSlotFor(note, layerIdx);
    final next = prev.copyWith(soundSource: source);
    sampler.updateSlot(activeKitStorageKey, note, layerIdx, next);
    _syncModuleMuteForSlot(note, layerIdx, next);
    notifyListeners();
  }

  void setLayerMuteModuleVoice(
    bool mute, {
    int? midiNote,
    int? layerIndex,
  }) {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final prev = samplerSlotFor(note, layerIdx);
    final next = prev.copyWith(muteModuleVoice: mute);
    sampler.updateSlot(activeKitStorageKey, note, layerIdx, next);
    _syncModuleMuteForSlot(note, layerIdx, next);
    notifyListeners();
  }

  void setLayerMuteGroup(
    int muteGroup, {
    int? midiNote,
    int? layerIndex,
  }) {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final prev = samplerSlotFor(note, layerIdx);
    final next = prev.copyWith(muteGroup: muteGroup.clamp(0, 10));
    sampler.updateSlot(activeKitStorageKey, note, layerIdx, next);
    notifyListeners();
  }

  void setLayerSamplerMix({
    int? volume,
    int? pan,
    int? midiNote,
    int? layerIndex,
  }) {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final prev = samplerSlotFor(note, layerIdx);
    final next = prev.copyWith(
      volume: volume?.clamp(0, 127),
      pan: pan?.clamp(-64, 63),
    );
    sampler.updateSlot(activeKitStorageKey, note, layerIdx, next);
    notifyListeners();
  }

  Future<String> assignExternalWavToLayer(
    String filePath, {
    int? midiNote,
    int? layerIndex,
    PadSoundSource? switchSourceTo,
  }) async {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    final msg = await sampler.assignWavFile(
      kitKey: activeKitStorageKey,
      midiNote: note,
      layerIndex: layerIdx,
      filePath: filePath,
      switchSourceTo: switchSourceTo,
    );
    final updated = samplerSlotFor(note, layerIdx);
    _syncModuleMuteForSlot(note, layerIdx, updated);
    notifyListeners();
    return msg;
  }

  Future<void> clearExternalWavOnLayer({
    int? midiNote,
    int? layerIndex,
  }) async {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    await sampler.clearSlotWav(activeKitStorageKey, note, layerIdx);
    final updated = samplerSlotFor(note, layerIdx);
    _syncModuleMuteForSlot(note, layerIdx, updated);
    notifyListeners();
  }

  Future<bool> auditionExternalWavLayer({
    int? midiNote,
    int? layerIndex,
    int velocity = 100,
  }) {
    final note = midiNote ?? _selectedMidiNote;
    final layerIdx = (layerIndex ?? _activeLayerIndex).clamp(0, 3);
    return sampler.triggerSlot(
      kitKey: activeKitStorageKey,
      midiNote: note,
      layerIndex: layerIdx,
      velocity: velocity,
    );
  }

  /// Dispatches any External/Hybrid WAV samples for [firedLayers] and returns
  /// the subset of layers that should still trigger internal module/offline sound.
  List<int> _dispatchExternalSamplerLayers(
    int midiNote,
    int velocity,
    List<int> firedLayers,
  ) {
    // Closed Hi-Hat (42/22) or Foot Close (44) automatically chokes Mute Group 1
    // (Open Hi-Hat external samples) even if the closed hit itself uses Module sound.
    if (midiNote == 42 || midiNote == 22 || midiNote == 44) {
      unawaited(sampler.chokeMuteGroup(1));
    }

    final internalLayers = <int>[];
    for (final layerIdx in firedLayers) {
      final slot = samplerSlotFor(midiNote, layerIdx);
      final layers = layersForNote(midiNote);
      final layerVoice = layers[layerIdx.clamp(0, 3)].voice;
      backingAndRecorder.captureDrumHit(
        midiNote: midiNote,
        velocity: velocity,
        channel: (kitMidiAssign.midiCh - 1).clamp(0, 15),
        voiceCategory: layerVoice.voiceCategory,
        voiceNumber: layerVoice.voiceNumber,
        externalWavPath: slot.soundSource != PadSoundSource.moduleInternal
            ? slot.wavFilePath
            : null,
      );
      if (slot.soundSource != PadSoundSource.moduleInternal && slot.hasWav) {
        unawaited(
          sampler.triggerSlot(
            kitKey: activeKitStorageKey,
            midiNote: midiNote,
            layerIndex: layerIdx,
            velocity: velocity,
          ),
        );
      }
      if (slot.soundSource != PadSoundSource.externalSampler) {
        internalLayers.add(layerIdx);
      }
    }
    return internalLayers;
  }

  /// Called automatically when a physical drum pad sends MIDI Note-On.
  void handleIncomingPadHit(int midiNote, int velocity) {
    final vel = velocity.clamp(1, 127);
    final matchingZone = findZoneForMidiNote(midiNote);
    final zoneNoteKey = matchingZone?.defaultMidiNote ?? midiNote;
    final firedLayers = evaluateTriggeredLayers(zoneNoteKey, vel);
    _flashTriggeredLayers(zoneNoteKey, firedLayers);
    if (matchingZone != null) {
      _flashZoneActivity(matchingZone.id, vel);
      _recordTrainingHitIfActive(padDisplayName(matchingZone.id), vel);
      _maybeTriggerPadSong(matchingZone.id, vel);
    } else {
      _recordTrainingHitIfActive('Note $midiNote', vel);
    }
    _dispatchExternalSamplerLayers(zoneNoteKey, vel, firedLayers);

    if (!_autoSelectPadOnHit) {
      _padHitRevision++;
      notifyListeners();
      return;
    }
    if (matchingZone != null) {
      _lastTriggeredZoneId = matchingZone.id;
      if (_shouldAllowFocusSwitch(matchingZone)) {
        _selectedZoneId = matchingZone.id;
        _selectedMidiNote = matchingZone.defaultMidiNote;
        _usingExtendedNote = false;
        _mirrorActiveTriggerPadToLegacyState();
        kitMidiAssign.note = _selectedMidiNote;
      }
    } else if (midiNote >= kMinVoiceMidiNote && midiNote <= kMaxVoiceMidiNote) {
      _lastTriggeredZoneId = null;
      if (!_lockPad && !_lockZone) {
        _selectedMidiNote = midiNote;
        _usingExtendedNote = true;
        kitMidiAssign.note = _selectedMidiNote;
      }
    } else {
      notifyListeners();
      return;
    }
    _lastTriggeredMidiNote = midiNote;
    _lastTriggeredVelocity = vel;
    _lastTriggeredNormX = ((vel - 20) / 107.0).clamp(0.15, 0.85);
    _padHitRevision++;
    notifyListeners();
  }

  // --- Kit Container / Librarian / Reordering operations ---

  void setLoadedContainer(Kit700Container container, String path) {
    _container = container;
    _kitPath = path;
    _kitError = null;
    _hasUnsavedChanges = false;
    _selectedKitIndex = container.records.isEmpty ? -1 : 0;
    kitCommon.usingPresetKit = false;
    _syncCommonFromActiveKit();
    if (activeKitRecord != null) {
      _parseLayersFromKitRecord(activeKitRecord!);
    }
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();
    notifyListeners();
  }

  void setReceivedBank(Kit700Container container, String sourceLabel) {
    _container = container;
    _kitPath = sourceLabel;
    _kitError = null;
    _hasUnsavedChanges = true;
    _hasReceivedKitThisSession = true;
    _selectedKitIndex = container.records.isEmpty ? -1 : 0;
    kitCommon.usingPresetKit = false;
    _syncCommonFromActiveKit();
    if (activeKitRecord != null) {
      _parseLayersFromKitRecord(activeKitRecord!);
    }
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();
    notifyListeners();
  }

  void setReceivedSingleKit(int targetIndex, Uint8List record) {
    _hasReceivedKitThisSession = true;
    final current = _container;
    if (current == null || current.records.isEmpty) {
      _container = Kit700Container(
        Uint8List.fromList(kDefaultKit700Header),
        <Uint8List>[record],
      );
      _kitPath = 'DTX700 Hardware';
      _kitError = null;
      _hasUnsavedChanges = true;
      _selectedKitIndex = 0;
      kitCommon.usingPresetKit = false;
      _syncCommonFromActiveKit();
      _parseLayersFromKitRecord(record);
      autoMatchUserWavesFromActiveKit();
      _captureInitialKitSnapshot();
      notifyListeners();
      return;
    }
    replaceRecord(targetIndex.clamp(0, current.records.length - 1), record);
    _parseLayersFromKitRecord(record);
    autoMatchUserWavesFromActiveKit();
  }

  void setLoadError(String message) {
    _kitError = message;
    notifyListeners();
  }

  void markSaved() {
    _hasUnsavedChanges = false;
    notifyListeners();
  }

  /// Ensure the 10-slot User Kit bank (`U01`–`U10`, module kits 51–60) exists
  /// so switching to any User Kit always succeeds even before loading `.kit700`.
  void ensureUserKitBank() {
    final c = _container;
    if (c != null && c.records.length >= kDtxUserKitCount) return;
    final existing = c?.records ?? const <Uint8List>[];
    final records = List<Uint8List>.generate(
      kDtxUserKitCount,
      (i) => i < existing.length
          ? existing[i]
          : buildDefaultKitRecord(name: 'User Kit ${i + 1}'),
    );
    _container = Kit700Container(
      c?.header ?? Uint8List.fromList(kDefaultKit700Header),
      records,
    );
  }

  /// Select User Kit `U01`–`U10` (module Kit 51–60) in the app, sync hardware
  /// on MIDI Channel 10 (`CC#0=125, CC#32=1, PC=0..9`), and automatically trigger
  /// a 1-Kit Bulk Dump Request (~120ms stabilization) matching `DTXTools_700.exe`!
  void selectKit(
    int index, {
    bool sendToHardware = true,
    bool autoLoadFromModule = true,
  }) {
    if (index < 0 || index >= kDtxUserKitCount) return;
    if (_container == null || index >= _container!.records.length) {
      ensureUserKitBank();
    }
    final c = _container;
    if (c == null || index >= c.records.length) return;
    _cancelActiveAutoLoad();
    kitCommon.usingPresetKit = false;
    _selectedKitIndex = index;
    _syncCommonFromActiveKit();
    if (activeKitRecord != null) {
      _parseLayersFromKitRecord(activeKitRecord!);
    }
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();
    notifyListeners();
    if (sendToHardware && midi.isOutConnected) {
      unawaited(
        midi.selectKit(index, true, channel: 9).then((_) {
          if (autoLoadFromModule) {
            scheduleAutoLoadActiveKit(
              reason: 'User ${formatKitNumber(index)} (Kit ${51 + index})',
            );
          }
        }),
      );
    }
  }

  /// Select official Preset Kit `001`–`050` on MIDI Channel 10 (`CC#0=125,
  /// CC#32=0, PC=0..49`), and automatically request 1 Kit full dump after ~120ms!
  void selectPresetKit(
    DtxPresetKitEntry entry, {
    bool sendToHardware = true,
    bool autoLoadFromModule = true,
  }) {
    _cancelActiveAutoLoad();
    kitCommon.usingPresetKit = true;
    kitCommon.presetKitNumber = entry.number;
    autoMatchUserWavesFromActiveKit();
    _captureInitialKitSnapshot();
    notifyListeners();
    if (sendToHardware && midi.isOutConnected) {
      unawaited(
        midi.selectKit(entry.number - 1, false, channel: 9).then((_) {
          if (autoLoadFromModule) {
            scheduleAutoLoadActiveKit(
              reason: 'Preset P${entry.number.toString().padLeft(3, '0')}',
            );
          }
        }),
      );
    }
  }

  /// Reorder User Kits (`U01`–`U60`) inside the `.kit700` container.
  void reorderKit(int oldIndex, int newIndex) {
    final c = _container;
    if (c == null || c.records.length < 2) return;
    if (oldIndex < 0 || oldIndex >= c.records.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    target = target.clamp(0, c.records.length - 1);
    if (oldIndex == target) return;

    final records = List<Uint8List>.from(c.records);
    final moved = records.removeAt(oldIndex);
    records.insert(target, moved);

    if (_selectedKitIndex == oldIndex) {
      _selectedKitIndex = target;
    } else if (oldIndex < _selectedKitIndex && target >= _selectedKitIndex) {
      _selectedKitIndex--;
    } else if (oldIndex > _selectedKitIndex && target <= _selectedKitIndex) {
      _selectedKitIndex++;
    }

    _container = Kit700Container(c.header, records);
    _hasUnsavedChanges = true;
    _syncCommonFromActiveKit();
    notifyListeners();
  }

  void replaceRecord(int index, Uint8List bytes) {
    final c = _container;
    if (c == null || index < 0 || index >= c.records.length) return;
    final next = List<Uint8List>.from(c.records);
    next[index] = bytes;
    _container = Kit700Container(c.header, next);
    _hasUnsavedChanges = true;
    if (index == _selectedKitIndex) {
      _syncCommonFromActiveKit();
    }
    notifyListeners();
  }

  void renameKit(int index, String newName) {
    final c = _container;
    if (c == null || index < 0 || index >= c.records.length) return;
    final updated = writeKitName(c.records[index], newName);
    replaceRecord(index, updated);
    final padded = sanitizeKitName(newName).padRight(12, ' ');
    midi.sendParameterChange(
      0x14,
      0x00,
      0x00,
      padded.codeUnits,
      description: 'Kit Name "$newName"',
    );
  }

  // --- Pad / Note Selection, Context Menu Actions & Velocity Trigger ---

  void selectPadZone(DtxPadZone zone) {
    _selectedZoneId = zone.id;
    _selectedMidiNote = zone.defaultMidiNote;
    _usingExtendedNote = false;
    _syncActiveMidiAssignView();
    _mirrorActiveTriggerPadToLegacyState();
    notifyListeners();
  }

  void selectExtendedNote(int midiNote) {
    final clamped = midiNote.clamp(kMinVoiceMidiNote, kMaxVoiceMidiNote);
    _selectedMidiNote = clamped;
    _usingExtendedNote = true;
    kitMidiAssign.note = clamped;
    notifyListeners();
  }

  void copyZoneSettings(String zoneId) {
    final zone = findPadZoneById(zoneId);
    final layers = layersForNote(zone.defaultMidiNote);
    _copiedZoneClipboard = DtxZoneLayerBundle(
      List<DtxVoiceLayerParams>.from(layers),
    );
    notifyListeners();
  }

  bool pasteZoneSettings(String zoneId) {
    final clip = _copiedZoneClipboard;
    if (clip == null) return false;
    final zone = findPadZoneById(zoneId);
    _noteLayers[zone.defaultMidiNote] =
        List<DtxVoiceLayerParams>.from(clip.layers);
    final rec = activeKitRecord;
    if (rec != null) {
      replaceRecord(
        _selectedKitIndex,
        writeVoiceParamsForNote(
          rec,
          zone.defaultMidiNote,
          clip.layers.first.voice,
        ),
      );
    } else {
      _scratchVoices[zone.defaultMidiNote] = clip.layers.first.voice;
      notifyListeners();
    }
    return true;
  }

  void toggleMuteZone(String zoneId) {
    if (_mutedZones.contains(zoneId)) {
      _mutedZones.remove(zoneId);
    } else {
      _mutedZones.add(zoneId);
    }
    notifyListeners();
  }

  void toggleSoloZone(String zoneId) {
    if (_soloedZones.contains(zoneId)) {
      _soloedZones.remove(zoneId);
    } else {
      _soloedZones.add(zoneId);
    }
    notifyListeners();
  }

  void resetZoneToDefault(String zoneId) {
    final zone = findPadZoneById(zoneId);
    _noteLayers[zone.defaultMidiNote] = List<DtxVoiceLayerParams>.generate(
      4,
      DtxVoiceLayerParams.defaultForLayer,
    );
    _mutedZones.remove(zoneId);
    _soloedZones.remove(zoneId);
    _padMuffling.remove(zone.defaultMidiNote);
    final rec = activeKitRecord;
    if (rec != null) {
      replaceRecord(
        _selectedKitIndex,
        clearVoiceNoteInRecord(rec, zone.defaultMidiNote),
      );
    } else {
      _scratchVoices[zone.defaultMidiNote] = DtxVoiceParams.defaults;
      notifyListeners();
    }
  }

  /// Trigger a pad zone with calibrated horizontal velocity (or QWERTY velocity),
  /// evaluating Layers A/B/C/D velocity limits & Stack/Alternate mode, flashing
  /// the active layer quadrants in the UI, sending MIDI Note-On, and rendering
  /// distinct offline preview audio per category.
  void triggerPadZone(
    DtxPadZone zone,
    int velocity, {
    double normX = 0.5,
    bool fromQwerty = false,
  }) {
    final vel = velocity.clamp(1, 127);
    final allowFocusSwitch = !fromQwerty || _shouldAllowFocusSwitch(zone);
    if (allowFocusSwitch) {
      _selectedZoneId = zone.id;
      _selectedMidiNote = zone.defaultMidiNote;
      _usingExtendedNote = false;
    }
    _lastTriggeredZoneId = zone.id;
    _lastTriggeredMidiNote = zone.defaultMidiNote;
    _lastTriggeredVelocity = vel;
    _lastTriggeredNormX = normX.clamp(0.0, 1.0);
    _padHitRevision++;
    final assign = midiAssignForZone(zone.id);
    if (allowFocusSwitch) {
      kitMidiAssign.copyFrom(assign);
    }
    final effectiveVel = assign.trgVel > 0 ? assign.trgVel.clamp(1, 127) : vel;

    final firedLayers = evaluateTriggeredLayers(zone.defaultMidiNote, effectiveVel);
    _flashTriggeredLayers(zone.defaultMidiNote, firedLayers);
    _flashZoneActivity(zone.id, effectiveVel);
    _recordTrainingHitIfActive(padDisplayName(zone.id), effectiveVel);
    _maybeTriggerPadSong(zone.id, effectiveVel);
    if (allowFocusSwitch) {
      _mirrorActiveTriggerPadToLegacyState();
    }
    notifyListeners();

    if (!isZoneAudible(zone.id)) return;
    final ch = (assign.midiCh - 1).clamp(0, 15);

    // Dispatch according to Yamaha DTX700 MIDI Assign MessageType!
    switch (assign.messageType) {
      case 'CC':
        unawaited(
          midi.sendControlChange(
            assign.ccNo,
            assign.ccVal,
            channel: ch,
            description: 'MIDI Assign CC#${assign.ccNo} (${assign.ccVal})',
          ),
        );
        return;
      case 'PC':
        unawaited(
          midi.sendProgramChangeMessage(
            program1Based: assign.pcNumber,
            bankMsb: assign.pcMsb >= 0 ? assign.pcMsb : null,
            bankLsb: assign.pcLsb >= 0 ? assign.pcLsb : null,
            channel: ch,
          ),
        );
        return;
      case 'Start':
        unawaited(midi.sendRealTimeCommand(0xFA));
        return;
      case 'Continue':
        unawaited(midi.sendRealTimeCommand(0xFB));
        return;
      case 'Stop':
        unawaited(midi.sendRealTimeCommand(0xFC));
        return;
      default:
        break;
    }

    if (firedLayers.isEmpty) return;
    final internalLayers = _dispatchExternalSamplerLayers(
      zone.defaultMidiNote,
      effectiveVel,
      firedLayers,
    );
    if (internalLayers.isNotEmpty) {
      final layers = layersForNote(zone.defaultMidiNote);
      final sentNotes = <int>{};
      for (final li in internalLayers) {
        final l = layers[li];
        final outNote =
            l.assignedMidiNote ?? (li == 0 ? zone.defaultMidiNote : null);
        if (outNote != null &&
            outNote >= 0 &&
            outNote <= 127 &&
            sentNotes.add(outNote)) {
          midi.triggerNote(outNote, effectiveVel, channel: ch);
        }
      }
      if (sentNotes.isEmpty) {
        midi.triggerNote(zone.defaultMidiNote, effectiveVel, channel: ch);
      }
      _playOfflinePreviewForLayers(
        zone.defaultMidiNote,
        effectiveVel,
        internalLayers,
      );
    }
  }

  void triggerExtendedNote(
    int midiNote,
    int velocity, {
    double normX = 0.5,
  }) {
    final clampedNote = midiNote.clamp(kMinVoiceMidiNote, kMaxVoiceMidiNote);
    final vel = velocity.clamp(1, 127);
    _selectedMidiNote = clampedNote;
    _usingExtendedNote = true;
    _lastTriggeredZoneId = null;
    _lastTriggeredMidiNote = clampedNote;
    _lastTriggeredVelocity = vel;
    _lastTriggeredNormX = normX.clamp(0.0, 1.0);
    kitMidiAssign.note = clampedNote;

    final firedLayers = evaluateTriggeredLayers(clampedNote, vel);
    _flashTriggeredLayers(clampedNote, firedLayers);
    notifyListeners();

    if (firedLayers.isEmpty) return;
    final internalLayers =
        _dispatchExternalSamplerLayers(clampedNote, vel, firedLayers);
    if (internalLayers.isNotEmpty) {
      midi.triggerNote(
        clampedNote,
        vel,
        channel: (kitMidiAssign.midiCh - 1).clamp(0, 15),
      );
      _playOfflinePreviewForLayers(clampedNote, vel, internalLayers);
    }
  }

  // --- Kit Common / Voice / Generic Parameter Updates ---

  void updateKitCommon({
    int? volume,
    int? tempo,
    String? trgSetupLink,
    String? iconMode,
  }) {
    if (volume != null) {
      kitCommon.volume = volume.clamp(0, 127);
      final rec = activeKitRecord;
      if (rec != null) {
        replaceRecord(_selectedKitIndex, writeKitVolume(rec, kitCommon.volume));
      }
      midi.sendParameterChange(
        0x14,
        0x00,
        0x10,
        <int>[kitCommon.volume],
        description: 'Kit Volume (${kitCommon.volume})',
      );
    }
    if (tempo != null) {
      kitCommon.tempo = tempo.clamp(30, 300);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x12,
        <int>[(kitCommon.tempo >> 7) & 0x7F, kitCommon.tempo & 0x7F],
        description: 'Kit Tempo (${kitCommon.tempo} BPM)',
      );
    }
    if (trgSetupLink != null) {
      kitCommon.trgSetupLink = trgSetupLink;
    }
    if (iconMode != null) {
      kitCommon.iconMode = iconMode;
    }
    notifyListeners();
  }

  void updateActiveVoice(
    DtxVoiceParams next, {
    int? sysexOffset,
    List<int>? sysexData,
    String? description,
  }) {
    final currentLayer = activeLayerParams;
    updateActiveLayer(
      currentLayer.copyWith(voice: next),
      sysexOffset: sysexOffset,
      sysexData: sysexData,
      description: description,
    );
  }

  /// Authentic Yamaha DTX700 `Kit -> Voice` **EG & Filter** update for the
  /// active pad zone + active Layer (A/B/C/D), synchronized via BOTH:
  ///   - Yamaha DTX700 Voice Parameter Change SysEx (`0x10 <sub> 0x0C..0x10`)
  ///   - Standard MIDI Control Change on the active pad MIDI channel:
  ///       * `Attack`  (-64..+63) -> `0x0E` + **CC#73 (`0x49`)**
  ///       * `Decay`   (-64..+63) -> `0x0F` + **CC#75 (`0x4B`)**
  ///       * `Release` (-64..+63) -> `0x10` + **CC#72 (`0x48`)**
  ///       * `Filter`  (-64..+63) -> `0x0C` + **CC#74 (`0x4A`)**
  ///       * `Q`       (-64..+63) -> `0x0D` + **CC#71 (`0x47`)**
  void updateActiveVoiceEgFilter({
    int? attack,
    int? decay,
    int? release,
    int? filter,
    int? q,
  }) {
    final cur = activeVoiceParams;
    final next = cur.copyWith(
      attack: attack?.clamp(-64, 63),
      decay: decay?.clamp(-64, 63),
      release: release?.clamp(-64, 63),
      filter: filter?.clamp(-64, 63),
      q: q?.clamp(-64, 63),
    );
    updateActiveLayer(
      activeLayerParams.copyWith(voice: next),
      description: '${padDisplayName(selectedZone.id)} Voice EG & Filter',
    );
    final layer = activeLayerParams;
    final targetNote = (layer.assignedMidiNote != null &&
            layer.assignedMidiNote! >= kMinVoiceMidiNote &&
            layer.assignedMidiNote! <= kMaxVoiceMidiNote)
        ? layer.assignedMidiNote!
        : _selectedMidiNote;
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    final layerTag = const <String>['A', 'B', 'C', 'D'][_activeLayerIndex.clamp(0, 3)];
    final zoneLabel = '${padDisplayName(selectedZone.id)} L$layerTag';

    if (attack != null) {
      final wire = (next.attack + 64).clamp(0, 127);
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x0E,
        data: <int>[wire],
        description: '$zoneLabel Attack (${next.attack >= 0 ? '+${next.attack}' : next.attack})',
      );
      midi.sendControlChange(
        73,
        wire,
        channel: ch,
        description: 'CC#73 Attack ($zoneLabel = $wire)',
      );
    }
    if (decay != null) {
      final wire = (next.decay + 64).clamp(0, 127);
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x0F,
        data: <int>[wire],
        description: '$zoneLabel Decay (${next.decay >= 0 ? '+${next.decay}' : next.decay})',
      );
      midi.sendControlChange(
        75,
        wire,
        channel: ch,
        description: 'CC#75 Decay ($zoneLabel = $wire)',
      );
    }
    if (release != null) {
      final wire = (next.release + 64).clamp(0, 127);
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x10,
        data: <int>[wire],
        description: '$zoneLabel Release (${next.release >= 0 ? '+${next.release}' : next.release})',
      );
      midi.sendControlChange(
        72,
        wire,
        channel: ch,
        description: 'CC#72 Release ($zoneLabel = $wire)',
      );
    }
    if (filter != null) {
      final wire = (next.filter + 64).clamp(0, 127);
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x0C,
        data: <int>[wire],
        description: '$zoneLabel Filter Cutoff (${next.filter >= 0 ? '+${next.filter}' : next.filter})',
      );
      midi.sendControlChange(
        74,
        wire,
        channel: ch,
        description: 'CC#74 Filter Cutoff ($zoneLabel = $wire)',
      );
    }
    if (q != null) {
      final wire = (next.q + 64).clamp(0, 127);
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x0D,
        data: <int>[wire],
        description: '$zoneLabel Filter Q (${next.q >= 0 ? '+${next.q}' : next.q})',
      );
      midi.sendControlChange(
        71,
        wire,
        channel: ch,
        description: 'CC#71 Filter Q ($zoneLabel = $wire)',
      );
    }
  }

  /// Reset active zone/layer Voice EG & Filter (`Attack/Decay/Release/Filter/Q`)
  /// back to nominal `0` (wire `64`) via SysEx + MIDI CC#71–75.
  void resetActiveVoiceEgFilter() {
    updateActiveVoiceEgFilter(
      attack: 0,
      decay: 0,
      release: 0,
      filter: 0,
      q: 0,
    );
  }

  /// Authentic Yamaha DTX700 `Kit -> Voice` **Effect Send** update for active
  /// zone + Layer (A/B/C/D), synchronized via Voice SysEx (`0x05..0x07`) AND
  /// MIDI CC (`CC#94` VarSend, `CC#93` ChoSend, `CC#91` RevSend).
  void updateActiveVoiceEffectSends({
    int? varSend,
    int? choSend,
    int? revSend,
  }) {
    final cur = activeVoiceParams;
    final next = cur.copyWith(
      varSend: varSend?.clamp(0, 127),
      choSend: choSend?.clamp(0, 127),
      revSend: revSend?.clamp(0, 127),
    );
    updateActiveLayer(
      activeLayerParams.copyWith(voice: next),
      description: '${padDisplayName(selectedZone.id)} Effect Send',
    );
    final layer = activeLayerParams;
    final targetNote = (layer.assignedMidiNote != null &&
            layer.assignedMidiNote! >= kMinVoiceMidiNote &&
            layer.assignedMidiNote! <= kMaxVoiceMidiNote)
        ? layer.assignedMidiNote!
        : _selectedMidiNote;
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    final layerTag = const <String>['A', 'B', 'C', 'D'][_activeLayerIndex.clamp(0, 3)];
    final zoneLabel = '${padDisplayName(selectedZone.id)} L$layerTag';

    if (varSend != null) {
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x07,
        data: <int>[next.varSend],
        description: '$zoneLabel VarSend (${next.varSend})',
      );
      midi.sendControlChange(
        94,
        next.varSend,
        channel: ch,
        description: 'CC#94 VarSend ($zoneLabel = ${next.varSend})',
      );
    }
    if (choSend != null) {
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x06,
        data: <int>[next.choSend],
        description: '$zoneLabel ChoSend (${next.choSend})',
      );
      midi.sendControlChange(
        93,
        next.choSend,
        channel: ch,
        description: 'CC#93 ChoSend ($zoneLabel = ${next.choSend})',
      );
    }
    if (revSend != null) {
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x05,
        data: <int>[next.revSend],
        description: '$zoneLabel RevSend (${next.revSend})',
      );
      midi.sendControlChange(
        91,
        next.revSend,
        channel: ch,
        description: 'CC#91 RevSend ($zoneLabel = ${next.revSend})',
      );
    }
  }

  /// Reset active zone/layer Voice Effect Sends (`VarSend=0, ChoSend=0, RevSend=32`).
  void resetActiveVoiceEffectSends() {
    updateActiveVoiceEffectSends(varSend: 0, choSend: 0, revSend: 32);
  }

  /// Authentic Yamaha DTX700 `Kit -> Voice` **Play Mode & Slider** update:
  ///   - `monoPoly`: `0 = Poly`, `1 = Mono` -> Voice SysEx `0x10 <sub> 0x12`
  ///   - `altGroup`: `0 = off`, `1..15` -> Voice SysEx `0x10 <sub> 0x13`
  ///   - `sliderSelect`: `0..9` (`kDtxVoiceSliderSelectOptions`) -> Voice SysEx
  ///     `0x10 <sub> 0x15` + Kit Common Slider Select `0x14 0x00 0x18`
  void updateActiveVoicePlayMode({
    int? monoPoly,
    int? altGroup,
    int? sliderSelect,
  }) {
    final cur = activeVoiceParams;
    final next = cur.copyWith(
      monoPoly: monoPoly?.clamp(0, 1),
      altGroup: altGroup?.clamp(0, 15),
      sliderSelect: sliderSelect?.clamp(0, kDtxVoiceSliderSelectOptions.length - 1),
    );
    updateActiveLayer(
      activeLayerParams.copyWith(voice: next),
      description: '${padDisplayName(selectedZone.id)} Play Mode & Slider',
    );
    final layer = activeLayerParams;
    final targetNote = (layer.assignedMidiNote != null &&
            layer.assignedMidiNote! >= kMinVoiceMidiNote &&
            layer.assignedMidiNote! <= kMaxVoiceMidiNote)
        ? layer.assignedMidiNote!
        : _selectedMidiNote;
    final layerTag = const <String>['A', 'B', 'C', 'D'][_activeLayerIndex.clamp(0, 3)];
    final zoneLabel = '${padDisplayName(selectedZone.id)} L$layerTag';

    if (monoPoly != null) {
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x12,
        data: <int>[next.monoPoly],
        description: '$zoneLabel Play Mode (${next.monoPoly == 1 ? 'Mono' : 'Poly'})',
      );
    }
    if (altGroup != null) {
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x13,
        data: <int>[next.altGroup],
        description: '$zoneLabel AltGroup (${next.altGroup == 0 ? 'off' : next.altGroup})',
      );
    }
    if (sliderSelect != null) {
      final targetName = kDtxVoiceSliderSelectOptions[
          next.sliderSelect.clamp(0, kDtxVoiceSliderSelectOptions.length - 1)];
      midi.sendLayerParamChange(
        midiNote: targetNote,
        layerIndex: _activeLayerIndex,
        paramOffset: 0x15,
        data: <int>[next.sliderSelect],
        description: '$zoneLabel Slider Select ($targetName)',
      );
      midi.sendParameterChange(
        0x14,
        0x00,
        0x18,
        <int>[next.sliderSelect],
        description: 'Kit Slider Select ($targetName)',
      );
    }
  }

  void mutateParam(
    VoidCallback apply, {
    int? addrHi,
    int? addrMid,
    int? addrLo,
    List<int>? data,
    String? description,
  }) {
    apply();
    notifyListeners();
    if (addrHi != null && addrMid != null && addrLo != null && data != null) {
      midi.sendParameterChange(
        addrHi,
        addrMid,
        addrLo,
        data,
        description: description,
      );
    }
  }

  // --- Kit Jobs ---

  String jobCopyPad(String srcZoneId, String dstZoneId) {
    final src = findPadZoneById(srcZoneId);
    final dst = findPadZoneById(dstZoneId);
    _noteLayers[dst.defaultMidiNote] =
        List<DtxVoiceLayerParams>.from(layersForNote(src.defaultMidiNote));
    final rec = activeKitRecord;
    if (rec != null) {
      replaceRecord(
        _selectedKitIndex,
        copyVoiceNoteInRecord(rec, src.defaultMidiNote, dst.defaultMidiNote),
      );
    } else {
      _scratchVoices[dst.defaultMidiNote] =
          voiceParamsForNote(src.defaultMidiNote);
      notifyListeners();
    }
    return 'Copied ${src.id} → ${dst.id}.';
  }

  String jobExchangePad(String zoneAId, String zoneBId) {
    final a = findPadZoneById(zoneAId);
    final b = findPadZoneById(zoneBId);
    final la = List<DtxVoiceLayerParams>.from(layersForNote(a.defaultMidiNote));
    final lb = List<DtxVoiceLayerParams>.from(layersForNote(b.defaultMidiNote));
    _noteLayers[a.defaultMidiNote] = lb;
    _noteLayers[b.defaultMidiNote] = la;

    final rec = activeKitRecord;
    if (rec != null) {
      replaceRecord(
        _selectedKitIndex,
        exchangeVoiceNotesInRecord(rec, a.defaultMidiNote, b.defaultMidiNote),
      );
    } else {
      final va = voiceParamsForNote(a.defaultMidiNote);
      final vb = voiceParamsForNote(b.defaultMidiNote);
      _scratchVoices[a.defaultMidiNote] = vb;
      _scratchVoices[b.defaultMidiNote] = va;
      notifyListeners();
    }
    return 'Exchanged ${a.id} ↔ ${b.id}.';
  }

  String jobClearPad(String zoneId) {
    resetZoneToDefault(zoneId);
    return 'Cleared $zoneId to studio defaults.';
  }

  String jobCopyKit(int srcKitIdx, int dstKitIdx) {
    final c = _container;
    if (c == null ||
        srcKitIdx < 0 ||
        srcKitIdx >= c.records.length ||
        dstKitIdx < 0 ||
        dstKitIdx >= c.records.length) {
      return 'Load a .kit700 bank first to copy kits.';
    }
    replaceRecord(dstKitIdx, Uint8List.fromList(c.records[srcKitIdx]));
    return 'Copied ${formatKitNumber(srcKitIdx)} → ${formatKitNumber(dstKitIdx)}.';
  }

  String jobExchangeKit(int kitA, int kitB) {
    final c = _container;
    if (c == null ||
        kitA < 0 ||
        kitA >= c.records.length ||
        kitB < 0 ||
        kitB >= c.records.length) {
      return 'Load a .kit700 bank first to exchange kits.';
    }
    final next = List<Uint8List>.from(c.records);
    final tmp = next[kitA];
    next[kitA] = next[kitB];
    next[kitB] = tmp;
    _container = Kit700Container(c.header, next);
    _hasUnsavedChanges = true;
    _syncCommonFromActiveKit();
    notifyListeners();
    return 'Exchanged ${formatKitNumber(kitA)} ↔ ${formatKitNumber(kitB)}.';
  }

  String jobClearActiveKit() {
    final c = _container;
    if (c == null || _selectedKitIndex < 0) {
      _scratchVoices.clear();
      _noteLayers.clear();
      notifyListeners();
      return 'Cleared scratch kit to defaults.';
    }
    replaceRecord(
      _selectedKitIndex,
      buildDefaultKitRecord(name: 'Init ${formatKitNumber(_selectedKitIndex)}'),
    );
    return 'Cleared ${formatKitNumber(_selectedKitIndex)} to Init Kit.';
  }

  // -------------------------------------------------------------------------
  // UNDO / REDO / REVERT / SAVE / STORE / PROJECT PERSISTENCE
  // -------------------------------------------------------------------------

  _StudioEditSnapshot _takeSnapshot(String label) {
    final rec = activeKitRecord;
    return _StudioEditSnapshot(
      label: label,
      kitIndex: _selectedKitIndex,
      activeKitRecordCopy: rec == null ? null : Uint8List.fromList(rec),
      scratchVoices: Map<int, DtxVoiceParams>.from(_scratchVoices),
      noteLayers: <int, List<DtxVoiceLayerParams>>{
        for (final e in _noteLayers.entries)
          e.key: List<DtxVoiceLayerParams>.from(e.value),
      },
      padMuffling: Map<int, int>.from(_padMuffling),
      kitVolume: kitCommon.volume,
      kitTempo: kitCommon.tempo,
      modifierAmbience: kitCommon.modifierAmbience,
      modifierComp: kitCommon.modifierComp,
      modifierEffect: kitCommon.modifierEffect,
      voiceLayerSwitch: kitCommon.voiceLayerSwitch,
      masterEqGains: masterEqBands.map((b) => b.gain).toList(),
      masterEqFreqs: masterEqBands.map((b) => b.freq).toList(),
      masterEqQs: masterEqBands.map((b) => b.q).toList(),
      masterEqShelf: masterEqBands.map((b) => b.isShelf).toList(),
      phonesEqGains: phonesEqBands.map((b) => b.gain).toList(),
      phonesEqFreqs: phonesEqBands.map((b) => b.freq).toList(),
      phonesEqQs: phonesEqBands.map((b) => b.q).toList(),
      phonesEqShelf: phonesEqBands.map((b) => b.isShelf).toList(),
      customPadNamesForActiveKit: Map<String, String>.from(
        _customPadNamesByKit[activeKitStorageKey] ?? const <String, String>{},
      ),
    );
  }

  void _restoreSnapshot(_StudioEditSnapshot snap) {
    final c = _container;
    if (c != null &&
        snap.activeKitRecordCopy != null &&
        snap.kitIndex >= 0 &&
        snap.kitIndex < c.records.length) {
      final next = List<Uint8List>.from(c.records);
      next[snap.kitIndex] = Uint8List.fromList(snap.activeKitRecordCopy!);
      _container = Kit700Container(c.header, next);
    }
    _scratchVoices
      ..clear()
      ..addAll(snap.scratchVoices);
    _noteLayers
      ..clear()
      ..addAll(<int, List<DtxVoiceLayerParams>>{
        for (final e in snap.noteLayers.entries)
          e.key: List<DtxVoiceLayerParams>.from(e.value),
      });
    _padMuffling
      ..clear()
      ..addAll(snap.padMuffling);
    kitCommon
      ..volume = snap.kitVolume
      ..tempo = snap.kitTempo
      ..modifierAmbience = snap.modifierAmbience
      ..modifierComp = snap.modifierComp
      ..modifierEffect = snap.modifierEffect
      ..voiceLayerSwitch = snap.voiceLayerSwitch;
    ambience.sendLevel = snap.modifierAmbience;
    masterFx.compDepth = snap.modifierComp;
    masterFx.mfxDepth = snap.modifierEffect;
    for (var i = 0; i < masterEqBands.length; i++) {
      masterEqBands[i]
        ..gain = snap.masterEqGains[i]
        ..freq = snap.masterEqFreqs[i]
        ..q = snap.masterEqQs[i]
        ..isShelf = snap.masterEqShelf[i];
    }
    for (var i = 0; i < phonesEqBands.length; i++) {
      phonesEqBands[i]
        ..gain = snap.phonesEqGains[i]
        ..freq = snap.phonesEqFreqs[i]
        ..q = snap.phonesEqQs[i]
        ..isShelf = snap.phonesEqShelf[i];
    }
    _customPadNamesByKit[activeKitStorageKey] =
        Map<String, String>.from(snap.customPadNamesForActiveKit);
    autoMatchUserWavesFromActiveKit();
    notifyListeners();
  }

  AmbienceState? _initialAmbienceSnapshot;

  void _captureInitialKitSnapshot() {
    _initialKitSnapshot = _takeSnapshot('Initial Kit');
    _initialAmbienceSnapshot = ambience.clone();
    _undoStack.clear();
    _redoStack.clear();
    _lastUndoPushAt = null;
    _lastUndoLabel = null;
  }

  void _recordUndoCheckpoint(String label, {bool coalesce = true}) {
    final now = DateTime.now();
    if (coalesce &&
        _lastUndoPushAt != null &&
        _lastUndoLabel == label &&
        now.difference(_lastUndoPushAt!).inMilliseconds < 450) {
      _lastUndoPushAt = now;
      return;
    }
    _undoStack.add(_takeSnapshot(label));
    if (_undoStack.length > _maxUndoHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    _lastUndoPushAt = now;
    _lastUndoLabel = label;
  }

  /// Undo the most recent parameter / voice / layer / EQ / pad rename change.
  bool undo() {
    if (_undoStack.isEmpty) return false;
    final current = _takeSnapshot('Redo');
    _redoStack.add(current);
    final prev = _undoStack.removeLast();
    _restoreSnapshot(prev);
    _hasUnsavedChanges = true;
    return true;
  }

  /// Redo a previously undone change.
  bool redo() {
    if (_redoStack.isEmpty) return false;
    final current = _takeSnapshot('Undo');
    _undoStack.add(current);
    final next = _redoStack.removeLast();
    _restoreSnapshot(next);
    _hasUnsavedChanges = true;
    return true;
  }

  /// Revert active Kit/Pad parameters back to the snapshot captured when the
  /// Kit was opened (before edits).
  bool revertActiveKit() {
    final snap = _initialKitSnapshot;
    if (snap == null) return false;
    _recordUndoCheckpoint('Before Revert', coalesce: false);
    _restoreSnapshot(snap);
    _hasUnsavedChanges = false;
    notifyListeners();
    return true;
  }

  String resolveProjectStateFilePath() {
    if (_projectStateFilePath != null && _projectStateFilePath.isNotEmpty) {
      return _projectStateFilePath;
    }
    try {
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Platform.environment['APPDATA'];
      if (home != null && home.isNotEmpty) {
        final sep = Platform.pathSeparator;
        return '$home$sep.dtx700_studio${sep}dtx700_project_state.json';
      }
    } catch (_) {}
    return '${Directory.systemTemp.path}${Platform.pathSeparator}dtx700_project_state.json';
  }

  bool loadProjectStateFromDisk() {
    if (kIsWeb) return false;
    try {
      final f = File(resolveProjectStateFilePath());
      if (!f.existsSync()) return false;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return false;
      final padNames = decoded['customPadNamesByKit'];
      if (padNames is Map<String, dynamic>) {
        _customPadNamesByKit.clear();
        for (final kitEntry in padNames.entries) {
          if (kitEntry.value is Map) {
            final map = <String, String>{};
            for (final z in (kitEntry.value as Map).entries) {
              final k = z.key.toString();
              final v = z.value.toString().trim();
              if (v.isNotEmpty) map[k] = v;
            }
            if (map.isNotEmpty) {
              _customPadNamesByKit[kitEntry.key] = map;
            }
          }
        }
      }
      if (decoded['autoConnectLastMidiDevice'] is bool) {
        _autoConnectLastMidiDevice = decoded['autoConnectLastMidiDevice'] as bool;
      }
      if (decoded['autoReceiveKitOnConnect'] is bool) {
        _autoReceiveKitOnConnect = decoded['autoReceiveKitOnConnect'] as bool;
      }
      if (decoded['autoSyncParameterChanges'] is bool) {
        _autoSyncParameterChanges = decoded['autoSyncParameterChanges'] as bool;
      }
      if (decoded['suppressStartupChecklistWhenAllGreen'] is bool) {
        _suppressStartupChecklistWhenAllGreen =
            decoded['suppressStartupChecklistWhenAllGreen'] as bool;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  bool saveProjectStateToDisk() {
    if (kIsWeb) return false;
    try {
      final f = File(resolveProjectStateFilePath());
      f.parent.createSync(recursive: true);
      final payload = <String, dynamic>{
        'version': 2,
        'updatedAt': DateTime.now().toIso8601String(),
        'autoConnectLastMidiDevice': _autoConnectLastMidiDevice,
        'autoReceiveKitOnConnect': _autoReceiveKitOnConnect,
        'autoSyncParameterChanges': _autoSyncParameterChanges,
        'suppressStartupChecklistWhenAllGreen':
            _suppressStartupChecklistWhenAllGreen,
        'customPadNamesByKit': _customPadNamesByKit,
      };
      f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Global Save action: writes `.kit700` file (when loaded) + Wave names JSON +
  /// local project state JSON (custom per-kit pad names, etc.).
  Future<String> saveProjectToDisk({String? overridePath}) async {
    final savedParts = <String>[];
    if (!kIsWeb) {
      if (persistWaveNames) {
        if (saveWaveNamesToDisk()) savedParts.add('Wave Names');
        if (saveProjectStateToDisk()) savedParts.add('Pad Names & State');
      }
      final c = _container;
      final targetPath = (overridePath ?? _kitPath)?.trim();
      if (c != null &&
          targetPath != null &&
          targetPath.isNotEmpty &&
          targetPath.endsWith('.kit700')) {
        try {
          final f = File(targetPath);
          f.parent.createSync(recursive: true);
          await f.writeAsBytes(c.toBytes());
          savedParts.insert(0, f.path.split(Platform.pathSeparator).last);
        } catch (e) {
          return 'Gagal menyimpan file .kit700: $e';
        }
      }
    }
    _hasUnsavedChanges = false;
    _captureInitialKitSnapshot();
    notifyListeners();
    return savedParts.isEmpty
        ? 'Project state tersimpan.'
        : 'Tersimpan: ${savedParts.join(' + ')}.';
  }

  /// Global Store action: transmits active Kit & sends Yamaha DTX700 Kit Store
  /// SysEx command to persist edits permanently into User Kit slot `U01–U60`.
  Future<String> storeActiveKitToModule({required int targetSlotIndex}) async {
    final slot = targetSlotIndex.clamp(0, 59);
    if (!midi.isOutConnected) {
      return 'Hubungkan port MIDI OUT Yamaha DTX700 terlebih dahulu untuk Store ke ${formatKitNumber(slot)}.';
    }
    final rec = activeKitRecord;
    if (rec != null) {
      await midi.transmitKit(
        rec,
        targetKitIndex: slot,
        onProgress: (_, __) {},
        isCancelled: () => false,
      );
    } else {
      await midi.sendUserKitSelect(slot, channel: 9);
    }
    final ok = await midi.sendKitStore(slot);
    if (ok) {
      _hasUnsavedChanges = false;
      notifyListeners();
      return 'Kit berhasil di-Store permanen ke modul DTX700 slot ${formatKitNumber(slot)}.';
    }
    return midi.lastError ?? 'Gagal mengirim perintah Kit Store.';
  }

  // -------------------------------------------------------------------------
  // CLICK (METRONOME) ENGINE — CH 10 PERCUSSION SOUND SETS & BEAT-1 START
  // -------------------------------------------------------------------------

  /// Resolve the exact MIDI Percussion Note (GM/DTX700 Channel 10) and velocity
  /// for the active Click `soundSet` (`Standard`, `Woodblock`, `Cowbell`,
  /// `Stick`, `Human Voice`, `Custom`).
  ({int note, int velocity}) resolveClickMidiNoteAndVelocity({
    required bool isAccent,
    required ClickBeatCategoryState beatState,
    int beatIndex = 0,
  }) {
    final baseVol = beatState.volume.clamp(1, 127);
    if (click.sourceMode == ClickSourceMode.customVoice ||
        click.soundSet == 'Custom') {
      return (
        note: (isAccent ? click.midiNoteAcc : click.midiNote).clamp(0, 127),
        velocity: baseVol,
      );
    }
    switch (click.soundSet) {
      case 'Woodblock':
        return (
          note: isAccent ? 76 : 77, // Hi Wood Block (76) / Low Wood Block (77)
          velocity: baseVol,
        );
      case 'Cowbell':
        return (
          note: 56, // Cowbell (56), Accent vel 127 / Regular vel 80
          velocity: isAccent ? 127 : 80,
        );
      case 'Stick':
        return (
          note: isAccent ? 31 : 37, // Sticks (31) vel 127 / Side Stick (37) vel 95
          velocity: isAccent ? 127 : 95,
        );
      case 'Human Voice':
        return (
          note: isAccent ? 34 : 33,
          velocity: click.humanVoiceVolume.clamp(1, 127),
        );
      case 'Standard':
      default:
        return (
          note: isAccent ? 34 : 33, // Metronome Bell (34) / Metronome Click (33)
          velocity: baseVol,
        );
    }
  }

  void setClickSourceMode(ClickSourceMode mode) {
    if (click.sourceMode == mode) return;
    click.sourceMode = mode;
    if (mode == ClickSourceMode.customVoice) {
      click.soundSet = 'Custom';
    } else if (click.soundSet == 'Custom') {
      click.soundSet = 'Standard';
    }
    midi.sendParameterChange(
      0x05,
      0x00,
      0x01,
      <int>[mode.index],
      description: 'Click Source (${mode.label})',
    );
    notifyListeners();
  }

  void updateClickParam(
    VoidCallback apply, {
    int? paramLo,
    List<int>? data,
    String? description,
  }) {
    apply();
    if (click.soundSet == 'Custom' &&
        click.sourceMode != ClickSourceMode.customVoice) {
      click.sourceMode = ClickSourceMode.customVoice;
    } else if (click.soundSet != 'Custom' &&
        click.sourceMode == ClickSourceMode.customVoice) {
      click.sourceMode = ClickSourceMode.dtxMetronome;
    }
    if (paramLo != null && data != null) {
      midi.sendParameterChange(
        0x05,
        0x00,
        paramLo,
        data,
        description: description ?? 'Click Param',
      );
    }
    notifyListeners();
  }

  void updateClickBeatCategory(
    String categoryKey,
    VoidCallback apply, {
    int? paramOffset,
    List<int>? data,
    String? description,
  }) {
    apply();
    final catIdx = click.beatCategories.keys.toList().indexOf(categoryKey);
    if (catIdx >= 0 && paramOffset != null && data != null) {
      midi.sendParameterChange(
        0x05,
        (0x10 + catIdx) & 0x7F,
        paramOffset,
        data,
        description: description ?? 'Click $categoryKey',
      );
    }
    notifyListeners();
  }

  /// Audition a specific Click Beat Category (`Accent`, `Note 4th`, `Note 8th`,
  /// `Note 16th`, `Triplet`) immediately on MIDI Channel 10 / offline synth.
  void previewClickBeatCategory(String categoryKey) {
    final beatState = click.beatCategories[categoryKey];
    if (beatState == null) return;
    final isAccent = categoryKey == 'Accent';
    _emitIsolatedClickSound(
      isAccent: isAccent,
      beatState: beatState,
      beatIndex: isAccent ? 0 : 1,
    );
  }

  void toggleClick() {
    if (click.running) {
      stopClick();
    } else {
      startClick();
    }
  }

  void startClick() {
    _clickTimer?.cancel();
    click.running = true;
    click.currentBeat = 0;
    _clickNextBeatIndex = 0;
    click.countOffBarsRemaining = switch (click.countOff) {
      '1' => 1,
      '2' => 2,
      _ => 0,
    };

    // Enable hardware DTX700 internal metronome & sync Tempo / Human Voice params
    if (midi.isOutConnected) {
      if (click.sourceMode == ClickSourceMode.dtxMetronome) {
        unawaited(
          midi.sendParameterChange(
            0x05,
            0x00,
            0x00,
            <int>[1],
            description: 'DTX Metronome START (${click.tempo} BPM)',
          ),
        );
      }
      unawaited(
        midi.sendParameterChange(
          0x05,
          0x00,
          0x02,
          <int>[(click.tempo >> 7) & 0x7F, click.tempo & 0x7F],
          description: 'DTX Click Tempo (${click.tempo} BPM)',
        ),
      );
      if (click.soundSet == 'Human Voice') {
        unawaited(
          midi.sendParameterChange(
            0x05,
            0x00,
            0x07,
            <int>[click.humanVoiceMode == '2' ? 1 : 0],
            description: 'Click Human Voice Mode ${click.humanVoiceMode}',
          ),
        );
        unawaited(
          midi.sendParameterChange(
            0x05,
            0x00,
            0x06,
            <int>[click.humanVoiceVolume.clamp(0, 127)],
            description: 'Click Human Voice Vol (${click.humanVoiceVolume})',
          ),
        );
      }
    }

    // Fire Beat 1 (index 0, Accent) immediately and display Beat 1 BEFORE advancing!
    _fireClickBeat();
    final intervalMs = (60000 / click.tempo.clamp(30, 300)).round();
    _clickTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _fireClickBeat(),
    );
  }

  void stopClick() {
    _clickTimer?.cancel();
    _clickTimer = null;
    click.running = false;
    click.currentBeat = 0;
    _clickNextBeatIndex = 0;
    click.countOffBarsRemaining = 0;
    if (click.sourceMode == ClickSourceMode.dtxMetronome && midi.isOutConnected) {
      unawaited(
        midi.sendParameterChange(
          0x05,
          0x00,
          0x00,
          <int>[0],
          description: 'DTX Metronome STOP',
        ),
      );
    }
    notifyListeners();
  }

  void setClickTempo(int bpm) {
    click.tempo = bpm.clamp(30, 300);
    if (midi.isOutConnected) {
      unawaited(
        midi.sendParameterChange(
          0x05,
          0x00,
          0x02,
          <int>[(click.tempo >> 7) & 0x7F, click.tempo & 0x7F],
          description: 'Click Tempo (${click.tempo} BPM)',
        ),
      );
    }
    if (click.running) {
      startClick();
    } else {
      notifyListeners();
    }
  }

  void _emitIsolatedClickSound({
    required bool isAccent,
    required ClickBeatCategoryState beatState,
    int beatIndex = 0,
  }) {
    final resolved = resolveClickMidiNoteAndVelocity(
      isAccent: isAccent,
      beatState: beatState,
      beatIndex: beatIndex,
    );
    final isCustom = click.sourceMode == ClickSourceMode.customVoice ||
        click.soundSet == 'Custom';

    // Route ALL MIDI Click triggers strictly to MIDI Channel 10 (`channel: 9`,
    // `0x99`/`0x89` GM/DTX700 Percussion channel) — NEVER Channel 1/16 Piano!
    if (click.midiOut && midi.isOutConnected) {
      if (isCustom) {
        midi.sendParameterChange(
          0x05,
          0x01,
          isAccent ? 0x00 : 0x04,
          <int>[
            beatState.voiceCategory.clamp(0, 14),
            beatState.voiceNumber.clamp(0, 127),
            resolved.velocity,
          ],
          description: 'Click Custom Voice',
        );
      } else if (click.soundSet == 'Human Voice') {
        midi.sendParameterChange(
          0x05,
          0x00,
          0x07,
          <int>[click.humanVoiceMode == '2' ? 1 : 0],
          description: 'Click Human Voice Mode ${click.humanVoiceMode}',
        );
      }
      midi.triggerNote(resolved.note, resolved.velocity, channel: 9);
    }

    // Offline local preview: render distinct percussion/vocal tick per Sound Set
    // (or custom category voice synth when in Custom mode).
    if (offlineSynth.enabled && !midi.isOutConnected) {
      final pcm = isCustom
          ? offlineSynth.synthesizePadHit(
              voiceCategory: beatState.voiceCategory,
              voiceNumber: beatState.voiceNumber,
              velocity: resolved.velocity,
              tuningSemitones: beatState.tuning,
            )
          : offlineSynth.synthesizeMetronomeTick(
              isAccent: isAccent,
              volume: resolved.velocity,
              soundSet: click.soundSet,
              tuningSemitones: beatState.tuning,
              beatIndex: beatIndex,
              humanVoiceMode: click.humanVoiceMode,
            );
      unawaited(offlineSynth.playPcmNonBlocking(pcm));
    }
  }

  void _fireClickBeat() {
    final beatsPerBar = click.beat.clamp(1, 16);
    final beatIdx = _clickNextBeatIndex % beatsPerBar;
    click.currentBeat = beatIdx;
    _lastClickBeatAt = DateTime.now();
    if (beatIdx == 0 && training.measureBreakActive) {
      training.barCounter++;
    }

    final isAccent = beatIdx == 0;
    final activeCatKey = isAccent ? 'Accent' : click.activeSubdivision;
    final beatState = click.beatCategories[activeCatKey] ??
        click.beatCategories['Note 4th'] ??
        ClickBeatCategoryState();

    // During Measure Break silent bars, keep beat clock accurate without audible click!
    if (!training.isInBreakBar) {
      _emitIsolatedClickSound(
        isAccent: isAccent,
        beatState: beatState,
        beatIndex: beatIdx,
      );
    }

    final nextIdx = (beatIdx + 1) % beatsPerBar;
    if (nextIdx == 0 && click.countOffBarsRemaining > 0) {
      click.countOffBarsRemaining--;
    }
    _clickNextBeatIndex = nextIdx;
    notifyListeners();
  }

  // --- Utility & Global Factory Reset ---

  void executeFactoryReset() {
    _recordUndoCheckpoint('Before Factory Reset', coalesce: false);
    utility.masterVolume = 115;
    utility.masterTune = 440.0;
    utility.panDepth = 100;
    utility.variationOn = true;
    utility.chorusOn = true;
    utility.reverbOn = true;
    utility.snareBuzzOn = true;
    utility.resonanceOn = true;
    utility.localCtrl = true;
    utility.deviceNo = 1;

    // Reset active kit modifiers, muffling, layers, EQ & pad names
    kitCommon
      ..volume = 110
      ..tempo = 120
      ..modifierAmbience = 50
      ..modifierComp = 45
      ..modifierEffect = 30
      ..voiceLayerSwitch = 'Stack';
    _scratchVoices.clear();
    _noteLayers.clear();
    _padMuffling.clear();
    _padEffects.clear();
    _customPadNamesByKit.remove(activeKitStorageKey);

    resetMasterEq();
    resetPhonesEq();
    midi.setDeviceId(0);
    midi.sendParameterChange(
      0x00,
      0x00,
      0x7F,
      const <int>[0x00],
      description: 'Factory Reset',
    );
    autoMatchUserWavesFromActiveKit();
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // 1. GLOBAL UI ZOOM (70% – 150%)
  // -------------------------------------------------------------------------
  double _uiZoom = 1.0; // 0.70 .. 1.50

  double get uiZoom => _uiZoom;
  int get uiZoomPercent => (_uiZoom * 100).round();

  void setUiZoom(double scale) {
    final clamped = ((scale.clamp(0.70, 1.50)) * 20).round() / 20.0;
    if ((_uiZoom - clamped).abs() < 0.001) return;
    _uiZoom = clamped;
    notifyListeners();
  }

  void zoomIn() => setUiZoom(_uiZoom + 0.10);
  void zoomOut() => setUiZoom(_uiZoom - 0.10);
  void resetUiZoom() => setUiZoom(1.0);

  // -------------------------------------------------------------------------
  // 1b. HOLD-TO-ADJUST TOUCH PROTECTION DELAY (0 ms .. 1000 ms, default 250 ms)
  // -------------------------------------------------------------------------
  int _faderHoldDelayMs = 250;

  int get faderHoldDelayMs => _faderHoldDelayMs;

  void setFaderHoldDelayMs(int ms) {
    final clamped = (ms.clamp(0, 1000) / 50).round() * 50;
    if (_faderHoldDelayMs == clamped &&
        DtxControlHoldConfig.holdDelayMs.value == clamped) {
      return;
    }
    _faderHoldDelayMs = clamped;
    DtxControlHoldConfig.holdDelayMs.value = clamped;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // 1c. EDIT TARGET LOCK (Lock Pad / Lock Zone / Lock Layer / Lock All)
  // -------------------------------------------------------------------------
  bool _lockPad = false;
  bool _lockZone = false;
  bool _lockLayer = false;

  bool get lockPad => _lockPad;
  bool get lockZone => _lockZone;
  bool get lockLayer => _lockLayer;
  bool get lockAll => _lockPad && _lockZone && _lockLayer;
  bool get hasAnyTargetLock => _lockPad || _lockZone || _lockLayer;

  String get targetLockBadgeLabel {
    if (lockAll) return 'ALL';
    final parts = <String>[];
    if (_lockPad) parts.add('PAD');
    if (_lockZone) parts.add('ZONE');
    if (_lockLayer) parts.add('LAYER');
    return parts.join('+');
  }

  void setLockPad(bool v) {
    if (_lockPad == v) return;
    _lockPad = v;
    notifyListeners();
  }

  void setLockZone(bool v) {
    if (_lockZone == v) return;
    _lockZone = v;
    notifyListeners();
  }

  void setLockLayer(bool v) {
    if (_lockLayer == v) return;
    _lockLayer = v;
    notifyListeners();
  }

  void toggleLockAll() {
    final next = !lockAll;
    _lockPad = next;
    _lockZone = next;
    _lockLayer = next;
    notifyListeners();
  }

  void unlockAllTargets() {
    if (!hasAnyTargetLock) return;
    _lockPad = false;
    _lockZone = false;
    _lockLayer = false;
    notifyListeners();
  }

  /// Evaluates whether an incoming physical pad hit or QWERTY press is allowed
  /// to move the active Pad/Zone focus according to [lockPad] and [lockZone].
  bool _shouldAllowFocusSwitch(DtxPadZone hitZone) {
    final cur = selectedZone;
    final samePad = hitZone.padNumber == cur.padNumber;
    if (_lockPad && !samePad) return false;
    if (_lockZone && samePad && hitZone.id != cur.id) return false;
    return true;
  }

  // -------------------------------------------------------------------------
  // 1d. APPLICATION LANGUAGE (`English` / `Indonesia`)
  // -------------------------------------------------------------------------
  bool get isEnglish => utility.language.trim().toLowerCase().startsWith('en');

  void setAppLanguage(String language) {
    final normalized =
        language.trim().toLowerCase().startsWith('en') ? 'English' : 'Indonesia';
    if (utility.language == normalized) return;
    utility.language = normalized;
    notifyListeners();
  }

  void toggleAppLanguage() {
    setAppLanguage(isEnglish ? 'Indonesia' : 'English');
  }

  // -------------------------------------------------------------------------
  // 1e. UI LAYOUT MODE (`Auto` / `Compact` / `Studio Wide` via SharedPreferences)
  // -------------------------------------------------------------------------
  UiLayoutMode get uiLayoutMode => UiLayoutConfig.mode.value;

  Future<void> setUiLayoutMode(UiLayoutMode next) async {
    await UiLayoutConfig.setMode(next, persist: true);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // 2. KIT MIXER LAYOUT (1 / 2 / 3 ROWS), HIDE/SHOW CHANNELS & LAYER A–D VOL/PAN
  // -------------------------------------------------------------------------
  int _mixerGridRows = 1; // 1, 2, or 3 rows
  int _mixerActiveLayer = 0; // 0=A, 1=B, 2=C, 3=D
  bool _mixerShowAllZones = false; // false = Grouped 15-Pad Zone Picker, true = Show All 36 Zones
  final Set<String> _hiddenMixerChannelIds = <String>{};

  int get mixerGridRows => _mixerGridRows;
  int get mixerActiveLayer => _mixerActiveLayer;
  bool get mixerShowAllZones => _mixerShowAllZones;
  Set<String> get hiddenMixerChannelIds =>
      Set<String>.unmodifiable(_hiddenMixerChannelIds);

  void setMixerShowAllZones(bool showAll) {
    if (_mixerShowAllZones == showAll) return;
    _mixerShowAllZones = showAll;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // GRANULAR RESET (REVERT AWAL BUKA vs FACTORY DEFAULT) + SYSEX SYNC
  // -------------------------------------------------------------------------

  /// Reset one specific Pad Zone + Layer (`A=0..D=3`) Volume & Pan to either
  /// initial pre-edit snapshot (`factoryDefault == false`) or factory defaults
  /// (`Volume = 100`, `Pan = 0 / C`) and resend SysEx to hardware DTX700.
  void resetZoneLayerVolPan(
    String zoneId,
    int layerIndex, {
    required bool factoryDefault,
  }) {
    _recordUndoCheckpoint(
      'Reset $zoneId ${kVoiceLayerNames[layerIndex.clamp(0, 3)]}',
      coalesce: false,
    );
    final zone = findPadZoneById(zoneId);
    final idx = layerIndex.clamp(0, 3);
    int targetVol = 100;
    int targetPan = 0;
    if (!factoryDefault && _initialKitSnapshot != null) {
      final initLayers = _initialKitSnapshot!.noteLayers[zone.defaultMidiNote];
      if (initLayers != null && idx < initLayers.length) {
        targetVol = initLayers[idx].voice.volume;
        targetPan = initLayers[idx].voice.pan;
      } else {
        final sv = _initialKitSnapshot!.scratchVoices[zone.defaultMidiNote];
        if (sv != null && idx == 0) {
          targetVol = sv.volume;
          targetPan = sv.pan;
        }
      }
    }
    setLayerVolumePanForZone(zoneId, idx, volume: targetVol, pan: targetPan);
  }

  /// Reset a multi-zone Pad's Vol & Pan (for `All` zone mode on Grouped Pad cards).
  void resetZonesLayerVolPan(
    List<String> zoneIds,
    int layerIndex, {
    required bool factoryDefault,
  }) {
    for (final z in zoneIds) {
      resetZoneLayerVolPan(z, layerIndex, factoryDefault: factoryDefault);
    }
  }

  /// Reset all pads' Volume & Pan for the chosen Layer (`A=0..D=3`) in Mixer.
  void resetMixerLayerAllChannels(
    int layerIndex, {
    required bool factoryDefault,
  }) {
    final idx = layerIndex.clamp(0, 3);
    _recordUndoCheckpoint(
      'Reset ${kVoiceLayerNames[idx]} (${factoryDefault ? 'Factory' : 'Revert'})',
      coalesce: false,
    );
    for (final zone in kAll36PadZones) {
      int targetVol = 100;
      int targetPan = 0;
      if (!factoryDefault && _initialKitSnapshot != null) {
        final initLayers = _initialKitSnapshot!.noteLayers[zone.defaultMidiNote];
        if (initLayers != null && idx < initLayers.length) {
          targetVol = initLayers[idx].voice.volume;
          targetPan = initLayers[idx].voice.pan;
        }
      }
      setLayerVolumePanForZone(
        zone.id,
        idx,
        volume: targetVol,
        pan: targetPan,
      );
    }
  }

  /// Reset a single channel's Reverb, Chorus, or Variation Send (`0..127`)
  /// and transmit updated SysEx + CC#91/93/94 to DTX700.
  void resetChannelEffectSend(
    int midiNote, {
    required String effectKind,
    required bool factoryDefault,
  }) {
    _recordUndoCheckpoint('Reset $effectKind send', coalesce: false);
    final initVoice = (!factoryDefault && _initialKitSnapshot != null)
        ? (_initialKitSnapshot!.noteLayers[midiNote]?.firstOrNull?.voice ??
            _initialKitSnapshot!.scratchVoices[midiNote])
        : null;
    switch (effectKind) {
      case 'reverb':
        final v = factoryDefault ? 40 : (initVoice?.revSend ?? 40);
        updateNoteSends(midiNote, revSend: v);
      case 'chorus':
        final v = factoryDefault ? 0 : (initVoice?.choSend ?? 0);
        updateNoteSends(midiNote, choSend: v);
      default:
        final v = factoryDefault ? 0 : (initVoice?.varSend ?? 0);
        updateNoteSends(midiNote, varSend: v);
    }
  }

  /// Reset the entire Reverb effect block to initial snapshot or Factory Default
  /// and transmit Reverb Type, Return & core params via SysEx to DTX700.
  void resetReverbBlock({required bool factoryDefault}) {
    _recordUndoCheckpoint(
      'Reset Reverb (${factoryDefault ? 'Factory' : 'Revert'})',
      coalesce: false,
    );
    final src = factoryDefault
        ? AmbienceState()
        : (_initialAmbienceSnapshot ?? AmbienceState());
    ambience
      ..roomType = src.roomType
      ..returnLevel = src.returnLevel
      ..revTime = src.revTime
      ..initDly = src.initDly
      ..revDly = src.revDly
      ..hpf = src.hpf
      ..lpf = src.lpf
      ..diffuse = src.diffuse
      ..density = src.density
      ..erRev = src.erRev
      ..fbLevel = src.fbLevel
      ..fbHiDmp = src.fbHiDmp;
    setReverbType(ambience.roomType);
    setReverbReturn(ambience.returnLevel);
    notifyListeners();
  }

  /// Reset the entire Chorus effect block to initial snapshot or Factory Default
  /// and transmit Chorus Type & Return via SysEx to DTX700.
  void resetChorusBlock({required bool factoryDefault}) {
    _recordUndoCheckpoint(
      'Reset Chorus (${factoryDefault ? 'Factory' : 'Revert'})',
      coalesce: false,
    );
    final src = factoryDefault
        ? AmbienceState()
        : (_initialAmbienceSnapshot ?? AmbienceState());
    ambience
      ..fx1Type = src.fx1Type
      ..chorusReturn = src.chorusReturn
      ..fx1SendToAmbience = src.fx1SendToAmbience
      ..choLfoSpeed = src.choLfoSpeed
      ..choLfoDepth = src.choLfoDepth
      ..choPmDepth = src.choPmDepth
      ..choAmDepth = src.choAmDepth
      ..choLfoDiff = src.choLfoDiff
      ..choInpMode = src.choInpMode
      ..choLFreq = src.choLFreq
      ..choLGain = src.choLGain
      ..choMFreq = src.choMFreq
      ..choMGain = src.choMGain
      ..choMWidth = src.choMWidth
      ..choHFreq = src.choHFreq
      ..choHGain = src.choHGain
      ..choDlyOfst = src.choDlyOfst
      ..choFbLevel = src.choFbLevel;
    setChorusType(ambience.fx1Type);
    setChorusReturn(ambience.chorusReturn);
    notifyListeners();
  }

  /// Reset the entire Variation effect block to initial snapshot or Factory Default
  /// and transmit Variation Type & Return via SysEx to DTX700.
  void resetVariationBlock({required bool factoryDefault}) {
    _recordUndoCheckpoint(
      'Reset Variation (${factoryDefault ? 'Factory' : 'Revert'})',
      coalesce: false,
    );
    final src = factoryDefault
        ? AmbienceState()
        : (_initialAmbienceSnapshot ?? AmbienceState());
    ambience
      ..fx2Type = src.fx2Type
      ..varReturn = src.varReturn
      ..fx2SendToAmbience = src.fx2SendToAmbience
      ..varSendToChorus = src.varSendToChorus
      ..varParamValues.clear()
      ..varParamValues.addAll(src.varParamValues);
    setVariationType(ambience.fx2Type);
    setVariationReturn(ambience.varReturn);
    notifyListeners();
  }

  bool isMixerChannelHidden(String channelId) =>
      _hiddenMixerChannelIds.contains(channelId);

  void setMixerGridRows(int rows) {
    final clamped = rows.clamp(1, 3);
    if (_mixerGridRows == clamped) return;
    _mixerGridRows = clamped;
    notifyListeners();
  }

  void setMixerActiveLayer(int layerIndex) {
    final clamped = layerIndex.clamp(0, 3);
    if (_mixerActiveLayer == clamped) return;
    _mixerActiveLayer = clamped;
    notifyListeners();
  }

  void setMixerChannelVisible(String channelId, bool visible) {
    if (visible) {
      _hiddenMixerChannelIds.remove(channelId);
    } else {
      _hiddenMixerChannelIds.add(channelId);
    }
    notifyListeners();
  }

  void showAllMixerChannels() {
    if (_hiddenMixerChannelIds.isEmpty) return;
    _hiddenMixerChannelIds.clear();
    notifyListeners();
  }

  /// Read Volume & Pan for a specific Pad Zone and Layer (`A=0..D=3`).
  DtxVoiceLayerParams layerParamsForZone(String zoneId, int layerIndex) {
    final zone = findPadZoneById(zoneId);
    final layers = layersForNote(zone.defaultMidiNote);
    return layers[layerIndex.clamp(0, 3)];
  }

  /// Update Volume and/or Pan for a specific Pad Zone & Layer (`A=0..D=3`)
  /// directly from the Kit Mixer and transmit real-time SysEx (`0x10 <subIndex> 0x03/0x04`)
  /// to the Yamaha DTX700 hardware module!
  ///
  /// Uses `resolvedNoteForZoneLayer` so ALL 15+ pads & 36 zones (including
  /// Crash1, Crash2, Ride, Hi-Hat, Pad 10–15, custom kits, and User Wave `.wav`)
  /// target their exact live hardware MIDI note (`0x10 <subIndex> 0x03/0x04`),
  /// AND also mirrors Volume & Pan to External WAV Sampler slots when active.
  void setLayerVolumePanForZone(
    String zoneId,
    int layerIndex, {
    int? volume,
    int? pan,
  }) {
    final zone = findPadZoneById(zoneId);
    final idx = layerIndex.clamp(0, 3);
    final layers = layersForNote(zone.defaultMidiNote);
    final prev = layers[idx];
    final nextVoice = prev.voice.copyWith(
      volume: volume?.clamp(0, 127),
      pan: pan?.clamp(-64, 63),
    );
    final targetNote = resolvedNoteForZoneLayer(zoneId, idx);
    final resolved = prev.copyWith(voice: nextVoice);
    layers[idx] = resolved;

    // Mirror Volume & Pan to External WAV Sampler slot if `.wav` external sample is assigned
    final extSlot = samplerSlotFor(zone.defaultMidiNote, idx);
    if (extSlot.soundSource != PadSoundSource.moduleInternal) {
      sampler.updateSlot(
        activeKitStorageKey,
        zone.defaultMidiNote,
        idx,
        extSlot.copyWith(
          volume: nextVoice.volume,
          pan: nextVoice.pan,
        ),
      );
    }

    final rec = activeKitRecord;
    if (targetNote >= kMinVoiceMidiNote && targetNote <= kMaxVoiceMidiNote) {
      if (rec != null) {
        replaceRecord(
          _selectedKitIndex,
          writeVoiceParamsForNote(rec, targetNote, nextVoice),
        );
      } else {
        _scratchVoices[targetNote] = nextVoice;
        _hasUnsavedChanges = true;
      }
    } else {
      _hasUnsavedChanges = true;
    }

    if (_autoSyncParameterChanges) {
      if (volume != null) {
        unawaited(
          midi.sendVoiceParamChange(
            targetNote,
            0x03,
            <int>[nextVoice.volume],
            description:
                '${zone.id} ${kVoiceLayerNames[idx]} Volume (${nextVoice.volume})',
          ),
        );
      }
      if (pan != null) {
        unawaited(
          midi.sendVoiceParamChange(
            targetNote,
            0x04,
            <int>[(nextVoice.pan + 64).clamp(0, 127)],
            description:
                '${zone.id} ${kVoiceLayerNames[idx]} Pan (${nextVoice.panLabel})',
          ),
        );
      }
    }
    notifyListeners();
  }

  /// Update Reverb/Chorus/Variation Send for a Pad Zone using its live resolved
  /// hardware MIDI note (works identically for Factory Voices & User Wave `.wav`).
  void updateZoneEffectSends(
    String zoneId, {
    int? revSend,
    int? choSend,
    int? varSend,
  }) {
    final targetNote = resolvedNoteForZoneLayer(zoneId, 0);
    updateNoteSends(
      targetNote,
      revSend: revSend,
      choSend: choSend,
      varSend: varSend,
    );
  }

  /// Read Voice params for a Pad Zone via its live resolved hardware MIDI note.
  DtxVoiceParams voiceParamsForZone(String zoneId) =>
      voiceParamsForNote(resolvedNoteForZoneLayer(zoneId, 0));

  // -------------------------------------------------------------------------
  // 2B. 20-PRESET HARDWARE-SYNCED TRIGGER SETUP ENGINE + COPYPAD / COPYTRG
  // -------------------------------------------------------------------------
  final List<TriggerSetupSlot> _triggerSetups = <TriggerSetupSlot>[];

  List<TriggerSetupSlot> get triggerSetups =>
      List<TriggerSetupSlot>.unmodifiable(_triggerSetups);

  TriggerSetupSlot get activeTriggerSetup {
    if (_triggerSetups.isEmpty) _initTriggerSetups();
    final idx = (trigger.setupPresetNumber - 1).clamp(0, _triggerSetups.length - 1);
    return _triggerSetups[idx];
  }

  TriggerPadSettings triggerPadSettings(int setupNumber, int padNumber) {
    if (_triggerSetups.isEmpty) _initTriggerSetups();
    final sIdx = (setupNumber - 1).clamp(0, _triggerSetups.length - 1);
    final pIdx = padNumber.clamp(0, 11);
    return _triggerSetups[sIdx].pads[pIdx];
  }

  static String _defaultPadTypeForInput(int padNumber) {
    return switch (padNumber) {
      0 => 'XP80 Snare',
      1 || 2 || 3 => 'XP70 Tom',
      4 => 'PCY 155',
      5 || 6 => 'PCY 135',
      7 => 'RHH135',
      8 => 'KP65',
      9 => 'TP70',
      10 => 'TP70S Snare',
      _ => 'KU100',
    };
  }

  void _initTriggerSetups() {
    if (_triggerSetups.isNotEmpty) return;
    for (var i = 0; i < 20; i++) {
      final presetEntry = i < kDtxTriggerSetupList.length
          ? kDtxTriggerSetupList[i]
          : null;
      final name = presetEntry?.name ?? 'UserTrg${i + 1}';
      final defaultCurve = switch (i) {
        1 => 'Loud1',
        2 => 'Loud2',
        3 => 'hard1',
        4 => 'hard2',
        _ => 'normal',
      };
      final pads = List<TriggerPadSettings>.generate(
        12,
        (p) => TriggerPadSettings(
          padType: _defaultPadTypeForInput(p),
          velCurve: defaultCurve,
        ),
      );
      _triggerSetups.add(
        TriggerSetupSlot(number: i + 1, name: name, pads: pads),
      );
    }
    _mirrorActiveTriggerPadToLegacyState();
  }

  void _mirrorActiveTriggerPadToLegacyState() {
    if (_triggerSetups.isEmpty) return;
    final setup = activeTriggerSetup;
    final p = setup.pads[selectedZone.padNumber.clamp(0, 11)];
    trigger
      ..setupPresetNumber = setup.number
      ..setupName = setup.name
      ..padType = p.padType
      ..velCurve = p.velCurve
      ..gain = p.gain
      ..rejectTime = p.rejectTime
      ..minLevel = p.minLevel
      ..maxLevel = p.maxLevel
      ..minVelocity = p.minVelocity
      ..maxVelocity = p.maxVelocity
      ..waitTimeHeadBow = p.waitTimeHeadBow
      ..waitTimeOpenEdgeOffset = p.waitTimeOpenEdgeOffset
      ..waitTimeCloseCupOffset = p.waitTimeCloseCupOffset
      ..sensHeadBow = p.sensHeadBow
      ..sensOpenEdge = p.sensOpenEdge
      ..sensCloseCup = p.sensCloseCup
      ..noiseFltrTbl = p.noiseFltrTbl
      ..rejectLevelAll = p.rejectLevelAll
      ..rejectLevelSpecific = p.rejectLevelSpecific
      ..crosstalkFrom = p.crosstalkFrom
      ..rimGain = p.rimGain
      ..hrBalance = p.hrBalance;
  }

  /// Switch active Trigger Setup (`1..20`) and sync with hardware DTX700.
  void selectTriggerSetup(int setupNumber) {
    if (_triggerSetups.isEmpty) _initTriggerSetups();
    final num = setupNumber.clamp(1, 20);
    trigger.setupPresetNumber = num;
    _mirrorActiveTriggerPadToLegacyState();
    _hasUnsavedChanges = true;
    notifyListeners();
    if (_autoSyncParameterChanges) {
      unawaited(midi.sendTriggerSetupSelect(num));
    }
  }

  /// Edit active Trigger Setup Name (ASCII, up to 12 chars) and transmit
  /// `0x20 00 00` Bulk Dump directly to the Yamaha DTX700 module.
  void updateTriggerSetupName(String name) {
    final setup = activeTriggerSetup;
    final trimmed = name.length > 12 ? name.substring(0, 12) : name;
    setup.name = trimmed;
    trigger.setupName = trimmed;
    _hasUnsavedChanges = true;
    notifyListeners();
    if (_autoSyncParameterChanges) {
      unawaited(midi.sendTriggerSetupName(trimmed));
    }
  }

  /// Update one or more Per-Pad Trigger parameters inside the active Trigger Setup
  /// and transmit live hardware SysEx (`0x21 <pad> <offset>`) to Yamaha DTX700!
  void updateTriggerPadSetting({
    int? padNumber,
    String? padType,
    String? velCurve,
    int? gain,
    int? rejectTime,
    int? minLevel,
    int? maxLevel,
    int? minVelocity,
    int? maxVelocity,
    int? waitTimeHeadBow,
    int? waitTimeOpenEdgeOffset,
    int? waitTimeCloseCupOffset,
    int? sensHeadBow,
    int? sensOpenEdge,
    int? sensCloseCup,
    int? noiseFltrTbl,
    int? rejectLevelAll,
    int? rejectLevelSpecific,
    String? crosstalkFrom,
    int? rimGain,
    int? hrBalance,
  }) {
    final pIdx = (padNumber ?? selectedZone.padNumber).clamp(0, 11);
    final p = activeTriggerSetup.pads[pIdx];

    if (padType != null) {
      p.padType = padType;
      final ptIdx = kDtxOfficialPadTypes.indexOf(padType);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x00,
            value: ptIdx < 0 ? 4 : ptIdx,
            description: 'PadType ($padType)',
          ),
        );
      }
    }
    if (velCurve != null) {
      p.velCurve = velCurve;
      final cIdx = kDtxTriggerCurves.indexWhere(
        (c) => c.toLowerCase() == velCurve.toLowerCase(),
      );
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x02,
            value: cIdx < 0 ? 2 : cIdx,
            description: 'Velocity Curve ($velCurve)',
          ),
        );
      }
    }
    if (minLevel != null) {
      p.minLevel = minLevel.clamp(1, p.maxLevel);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x03,
            value: p.minLevel,
            description: 'MinLevel (${p.minLevel}%)',
          ),
        );
      }
    }
    if (maxLevel != null) {
      p.maxLevel = maxLevel.clamp(p.minLevel, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x04,
            value: p.maxLevel,
            description: 'MaxLevel (${p.maxLevel}%)',
          ),
        );
      }
    }
    if (minVelocity != null) {
      p.minVelocity = minVelocity.clamp(1, p.maxVelocity);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x05,
            value: p.minVelocity,
            description: 'MinVelocity (${p.minVelocity})',
          ),
        );
      }
    }
    if (maxVelocity != null) {
      p.maxVelocity = maxVelocity.clamp(p.minVelocity, 127);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x06,
            value: p.maxVelocity,
            description: 'MaxVelocity (${p.maxVelocity})',
          ),
        );
      }
    }
    if (gain != null) {
      p.gain = gain.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x08,
            value: p.gain,
            description: 'Trigger Gain (${p.gain})',
          ),
        );
      }
    }
    if (rejectTime != null) {
      p.rejectTime = rejectTime.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x09,
            value: p.rejectTime,
            description: 'RejectTime (${p.rejectTime}ms)',
          ),
        );
      }
    }
    if (waitTimeHeadBow != null) {
      p.waitTimeHeadBow = waitTimeHeadBow.clamp(0, 32);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0A,
            value: p.waitTimeHeadBow,
            description: 'WaitTime (${p.waitTimeHeadBow})',
          ),
        );
      }
    }
    if (waitTimeOpenEdgeOffset != null) {
      p.waitTimeOpenEdgeOffset = waitTimeOpenEdgeOffset.clamp(-16, 16);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0F,
            value: p.waitTimeOpenEdgeOffset + 16,
            description: 'WaitTime OpenEdge (${p.waitTimeOpenEdgeOffset})',
          ),
        );
      }
    }
    if (waitTimeCloseCupOffset != null) {
      p.waitTimeCloseCupOffset = waitTimeCloseCupOffset.clamp(-16, 16);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x10,
            value: p.waitTimeCloseCupOffset + 16,
            description: 'WaitTime CloseCup (${p.waitTimeCloseCupOffset})',
          ),
        );
      }
    }
    if (sensHeadBow != null) {
      p.sensHeadBow = sensHeadBow.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0B,
            value: p.sensHeadBow,
            description: 'Sens Head/Bow (${p.sensHeadBow})',
          ),
        );
      }
    }
    if (sensOpenEdge != null) {
      p.sensOpenEdge = sensOpenEdge.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0C,
            value: p.sensOpenEdge,
            description: 'Sens Open/Edge (${p.sensOpenEdge})',
          ),
        );
      }
    }
    if (sensCloseCup != null) {
      p.sensCloseCup = sensCloseCup.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x13,
            value: p.sensCloseCup,
            description: 'Sens Close/Cup (${p.sensCloseCup})',
          ),
        );
      }
    }
    if (noiseFltrTbl != null) {
      p.noiseFltrTbl = noiseFltrTbl.clamp(0, 10);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0E,
            value: p.noiseFltrTbl,
            description: 'NoiseFilter (${p.noiseFltrTbl})',
          ),
        );
      }
    }
    if (rejectLevelAll != null) {
      p.rejectLevelAll = rejectLevelAll.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x0D,
            value: p.rejectLevelAll,
            description: 'Crosstalk All (${p.rejectLevelAll}%)',
          ),
        );
      }
    }
    if (rejectLevelSpecific != null) {
      p.rejectLevelSpecific = rejectLevelSpecific.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x14,
            value: p.rejectLevelSpecific,
            description: 'Crosstalk Specific (${p.rejectLevelSpecific}%)',
          ),
        );
      }
    }
    if (crosstalkFrom != null) {
      p.crosstalkFrom = crosstalkFrom;
    }
    if (rimGain != null) {
      p.rimGain = rimGain.clamp(0, 99);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x11,
            value: p.rimGain,
            description: 'Rim Gain (${p.rimGain})',
          ),
        );
      }
    }
    if (hrBalance != null) {
      p.hrBalance = hrBalance.clamp(-32, 32);
      if (_autoSyncParameterChanges) {
        unawaited(
          midi.sendTriggerPadParam(
            padNumber: pIdx,
            paramOffset: 0x12,
            value: p.hrBalance + 32,
            description: 'H/R Balance (${p.hrBalance})',
          ),
        );
      }
    }

    _mirrorActiveTriggerPadToLegacyState();
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  /// Pull active Trigger Setup Name (`0x20 00 00`) and all 12 Pad blocks
  /// (`0x21 00 00` .. `0x21 0B 00`) directly from hardware DTX700!
  Future<String> syncTriggerSetupFromModule() async {
    if (!midi.isOutConnected) {
      return 'Hubungkan port MIDI Yamaha DTX700 terlebih dahulu.';
    }
    final res = await midi.requestTriggerSetupFromModule();
    final setup = activeTriggerSetup;
    if (res.name != null && res.name!.isNotEmpty) {
      setup.name = res.name!;
    }
    for (final entry in res.pads.entries) {
      if (entry.key >= 0 && entry.key < setup.pads.length) {
        setup.pads[entry.key].applyHardwarePayload22(entry.value);
      }
    }
    _mirrorActiveTriggerPadToLegacyState();
    notifyListeners();
    if (res.name == null && res.pads.isEmpty) {
      return 'Tidak ada balasan SysEx Trigger dari modul (pastikan MIDI IN & OUT aktif).';
    }
    return 'Trigger Setup "${setup.name}" tersinkron (${res.pads.length}/12 pad) dari modul DTX700.';
  }

  /// Trigger Job: `CopyPad` — copy ALL parameters of source pad (from [srcSetup])
  /// into destination pad (in [dstSetup]) and transmit exact 22-byte `0x21` Bulk Dump!
  Future<String> executeTriggerCopyPad({
    required int srcSetup,
    required int srcPad,
    required int dstSetup,
    required int dstPad,
  }) async {
    final sSetup = srcSetup.clamp(1, 20);
    final dSetup = dstSetup.clamp(1, 20);
    final sPad = srcPad.clamp(0, 11);
    final dPad = dstPad.clamp(0, 11);
    final copied = triggerPadSettings(sSetup, sPad).clone();
    _triggerSetups[dSetup - 1].pads[dPad] = copied;
    if (dSetup == trigger.setupPresetNumber) {
      _mirrorActiveTriggerPadToLegacyState();
    }
    _hasUnsavedChanges = true;
    notifyListeners();

    if (_autoSyncParameterChanges) {
      await midi.sendTriggerPadBulk(
        padNumber: dPad,
        payload22: copied.toHardwarePayload22(),
        description:
            'CopyPad Trg#${sSetup.toString().padLeft(2, '0')} ${kDtxTriggerPadNames[sPad]} -> Trg#${dSetup.toString().padLeft(2, '0')} ${kDtxTriggerPadNames[dPad]}',
      );
    }
    return 'CopyPad berhasil: Trg#${sSetup.toString().padLeft(2, '0')} ${kDtxTriggerPadNames[sPad]} → Trg#${dSetup.toString().padLeft(2, '0')} ${kDtxTriggerPadNames[dPad]}.';
  }

  /// Trigger Job: `CopyTrg` — copy an entire Trigger Setup (`01`–`20`, including
  /// Trigger Name & all 12 pads) into destination Trigger Setup (`01`–`20`) and
  /// transmit `0x20 00 00` Name Bulk + all 12 `0x21 <pad> 00` Bulk Dumps to DTX700!
  Future<String> executeTriggerCopyTrg({
    required int srcSetup,
    required int dstSetup,
  }) async {
    final sIdx = (srcSetup - 1).clamp(0, 19);
    final dIdx = (dstSetup - 1).clamp(0, 19);
    final src = _triggerSetups[sIdx];
    final dst = _triggerSetups[dIdx];
    dst.name = src.name;
    for (var p = 0; p < 12; p++) {
      dst.pads[p] = src.pads[p].clone();
    }
    if (dst.number == trigger.setupPresetNumber) {
      _mirrorActiveTriggerPadToLegacyState();
    }
    _hasUnsavedChanges = true;
    notifyListeners();

    if (_autoSyncParameterChanges) {
      await midi.sendTriggerSetupSelect(dst.number);
      await midi.sendTriggerSetupName(dst.name);
      for (var p = 0; p < 12; p++) {
        await midi.sendTriggerPadBulk(
          padNumber: p,
          payload22: dst.pads[p].toHardwarePayload22(),
          description: 'CopyTrg #${src.number} -> #${dst.number} Pad ${p + 1}',
        );
      }
    }
    return 'CopyTrg berhasil: Trigger #${src.number.toString().padLeft(2, '0')} (${src.name}) → Trigger #${dst.number.toString().padLeft(2, '0')}.';
  }

  // -------------------------------------------------------------------------
  // 3. GROUPED & CUSTOM CHANNEL MIXER (SAVED PER KIT)
  // -------------------------------------------------------------------------
  final Map<String, List<CustomMixerGroup>> _customMixerGroupsByKit =
      <String, List<CustomMixerGroup>>{};

  List<CustomMixerGroup> get customMixerGroupsForActiveKit =>
      List<CustomMixerGroup>.unmodifiable(
        _customMixerGroupsByKit[activeKitStorageKey] ??
            const <CustomMixerGroup>[],
      );

  CustomMixerGroup addCustomMixerGroup({
    required String name,
    required List<String> zoneIds,
  }) {
    final cleanName = name.trim().isEmpty ? 'Custom Group' : name.trim();
    final grp = CustomMixerGroup(
      id: 'grp_${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      zoneIds: zoneIds.isEmpty ? const <String>['SnareHd'] : zoneIds,
    );
    _customMixerGroupsByKit
        .putIfAbsent(activeKitStorageKey, () => <CustomMixerGroup>[])
        .add(grp);
    _hasUnsavedChanges = true;
    notifyListeners();
    return grp;
  }

  void updateCustomMixerGroup(
    String groupId, {
    String? name,
    List<String>? zoneIds,
  }) {
    final list = _customMixerGroupsByKit[activeKitStorageKey];
    if (list == null) return;
    for (final g in list) {
      if (g.id == groupId) {
        if (name != null && name.trim().isNotEmpty) g.name = name.trim();
        if (zoneIds != null && zoneIds.isNotEmpty) {
          g.zoneIds = List<String>.from(zoneIds);
        }
        _hasUnsavedChanges = true;
        notifyListeners();
        return;
      }
    }
  }

  void removeCustomMixerGroup(String groupId) {
    final list = _customMixerGroupsByKit[activeKitStorageKey];
    if (list == null) return;
    list.removeWhere((g) => g.id == groupId);
    _hasUnsavedChanges = true;
    notifyListeners();
  }

  int groupAverageVolume(List<String> zoneIds, {int layerIndex = 0}) {
    if (zoneIds.isEmpty) return 100;
    final idx = layerIndex.clamp(0, 3);
    var sum = 0;
    for (final id in zoneIds) {
      sum += layerParamsForZone(id, idx).voice.volume;
    }
    return (sum / zoneIds.length).round().clamp(0, 127);
  }

  int groupAveragePan(List<String> zoneIds, {int layerIndex = 0}) {
    if (zoneIds.isEmpty) return 0;
    final idx = layerIndex.clamp(0, 3);
    var sum = 0;
    for (final id in zoneIds) {
      sum += layerParamsForZone(id, idx).voice.pan;
    }
    return (sum / zoneIds.length).round().clamp(-64, 63);
  }

  /// Proportionally scale the volume of every zone in [zoneIds] so their
  /// relative balance is preserved while tracking [targetAvgVolume] (`0..127`).
  void setGroupVolume(
    List<String> zoneIds,
    int targetAvgVolume, {
    int layerIndex = 0,
  }) {
    if (zoneIds.isEmpty) return;
    final idx = layerIndex.clamp(0, 3);
    final target = targetAvgVolume.clamp(0, 127);
    final currentAvg = groupAverageVolume(zoneIds, layerIndex: idx);
    final delta = target - currentAvg;
    for (final id in zoneIds) {
      final prevVol = layerParamsForZone(id, idx).voice.volume;
      final nextVol = currentAvg == 0
          ? target
          : (prevVol + delta).clamp(0, 127);
      setLayerVolumePanForZone(id, idx, volume: nextVol);
    }
  }

  /// Shift pan across every zone in [zoneIds] simultaneously.
  void setGroupPan(
    List<String> zoneIds,
    int targetPan, {
    int layerIndex = 0,
  }) {
    if (zoneIds.isEmpty) return;
    final idx = layerIndex.clamp(0, 3);
    final clamped = targetPan.clamp(-64, 63);
    for (final id in zoneIds) {
      setLayerVolumePanForZone(id, idx, pan: clamped);
    }
  }

  // -------------------------------------------------------------------------
  // 4. MONOPHONIC AUTO-STOP FULL-DURATION AUDITION (VOICE / WAVE / SAMPLER)
  // -------------------------------------------------------------------------
  String? _activeAuditionKey;
  int? _lastAuditionHardwareNote;

  String? get activeAuditionKey => _activeAuditionKey;
  bool get isAnyAuditionPlaying => _activeAuditionKey != null;

  bool isAuditionPlaying(String key) => _activeAuditionKey == key;

  /// Immediately stop any active preview (hardware Note-Off + All Sound Off CC#120,
  /// External WAV Sampler, and offline WAV preview).
  void stopAllAudition({bool silent = false, bool bumpPreviewSeq = true}) {
    if (bumpPreviewSeq) {
      _voicePreviewSeq++;
    }
    offlineSynth.stopActivePreview();
    unawaited(sampler.stopAllVoices());
    if (midi.isOutConnected) {
      unawaited(
        midi.sendAuditionStop(
          midiNote: _lastAuditionHardwareNote,
          channel: (kitMidiAssign.midiCh - 1).clamp(0, 15),
        ),
      );
    }
    _lastAuditionHardwareNote = null;
    _activeAuditionKey = null;
    if (!silent) {
      notifyListeners();
    }
  }

  /// Play/Stop toggle for a single row in `Details -> Wave (001–500)`.
  /// Plays full original WAV duration and auto-stops any previous audition.
  Future<void> toggleWaveSlotPlayStop(int waveIndex) async {
    if (waveIndex < 0 || waveIndex >= waveLibrary.length) return;
    final key = 'wave:$waveIndex';
    if (_activeAuditionKey == key) {
      stopAllAudition();
      return;
    }
    stopAllAudition(silent: true);
    _activeAuditionKey = key;
    final item = waveLibrary[waveIndex];

    final linkedPath = item.linkedFilePath;
    final hasFile = linkedPath != null &&
        linkedPath.isNotEmpty &&
        !kIsWeb &&
        File(linkedPath).existsSync();
    final pcm = hasFile
        ? null
        : offlineSynth.synthesizePadHit(
            voiceCategory: kUserWaveCategoryIndex,
            voiceNumber: item.number,
            velocity: 110,
          );
    notifyListeners();
    await offlineSynth.playMonophonicPreview(
      previewId: key,
      pcm: pcm,
      linkedWavPath: hasFile ? linkedPath : null,
      onFinished: () {
        if (_activeAuditionKey == key) {
          _activeAuditionKey = null;
          notifyListeners();
        }
      },
    );
  }

  /// Play/Stop toggle for an External WAV Sampler Bank row with instant auto-stop
  /// and full original WAV duration!
  Future<void> toggleSamplerSlotPlayStop({
    required int midiNote,
    required int layerIndex,
    int velocity = 110,
  }) async {
    final key =
        'sampler:$activeKitStorageKey|${ExternalWavSamplerController.slotKey(midiNote, layerIndex)}';
    if (_activeAuditionKey == key) {
      stopAllAudition();
      return;
    }
    stopAllAudition(silent: true);
    final slot = samplerSlotFor(midiNote, layerIndex);
    if (!slot.hasWav) {
      notifyListeners();
      return;
    }
    _activeAuditionKey = key;
    notifyListeners();

    await sampler.triggerSlot(
      kitKey: activeKitStorageKey,
      midiNote: midiNote,
      layerIndex: layerIndex,
      velocity: velocity,
    );
    // Also play full original WAV file via monophonic local player if native
    // ALSA channel isn't attached (e.g., fallback / offline preview)
    if (!sampler.engineReady && !kIsWeb && File(slot.wavFilePath!).existsSync()) {
      await offlineSynth.playMonophonicPreview(
        previewId: key,
        linkedWavPath: slot.wavFilePath,
        onFinished: () {
          if (_activeAuditionKey == key) {
            _activeAuditionKey = null;
            notifyListeners();
          }
        },
      );
    }
  }

  // -------------------------------------------------------------------------
  // 5. UNIFIED SONG (MODULE MIDI CLOCK 0xF3/0xFA/0xFB/0xFC/0xF8 + BACKING TRACK + RECORDER)
  // -------------------------------------------------------------------------
  final BackingTrackAndRecorderEngine backingAndRecorder =
      BackingTrackAndRecorderEngine();
  bool _moduleSongPlaying = false;
  bool _pinMiniTransportBar = false;
  Timer? _midiClockTimer;
  int _songClockTicks = 0;

  bool get moduleSongPlaying => _moduleSongPlaying;
  bool get pinMiniTransportBar => _pinMiniTransportBar;
  int get songClockTicks => _songClockTicks;

  void setPinMiniTransportBar(bool pinned) {
    if (_pinMiniTransportBar == pinned) return;
    _pinMiniTransportBar = pinned;
    notifyListeners();
  }

  /// Select official DTX700 Song (`01`–`63`) via MIDI Song Select (`0xF3`) + SysEx.
  void selectModuleSong(int songNumber) {
    final entry = kDtxSongList.firstWhere(
      (e) => e.number == songNumber,
      orElse: () => kDtxSongList.first,
    );
    song
      ..songNumber = entry.number
      ..name = entry.name;
    unawaited(midi.sendSongSelect(entry.number));
    unawaited(
      midi.sendParameterChange(
        0x05,
        0x00,
        0x03,
        <int>[entry.number],
        description: 'Song #${entry.number} (${entry.name})',
      ),
    );
    notifyListeners();
  }

  void _startMidiClockTimer() {
    _midiClockTimer?.cancel();
    // 24 PPQN MIDI Clock (0xF8): interval = 60,000 ms / (BPM * 24)
    final bpm = song.tempo.clamp(30, 300);
    final intervalUs = (60000000 / (bpm * 24)).round().clamp(5000, 100000);
    _midiClockTimer = Timer.periodic(
      Duration(microseconds: intervalUs),
      (_) {
        _songClockTicks++;
        unawaited(midi.sendRealTimeCommand(0xF8));
      },
    );
  }

  void playModuleSong() {
    _moduleSongPlaying = true;
    _songClockTicks = 0;
    unawaited(midi.sendSongSelect(song.songNumber));
    unawaited(midi.sendRealTimeCommand(0xFA)); // MIDI Real-Time Start
    _startMidiClockTimer();
    notifyListeners();
  }

  void continueModuleSong() {
    _moduleSongPlaying = true;
    unawaited(midi.sendRealTimeCommand(0xFB)); // MIDI Real-Time Continue
    _startMidiClockTimer();
    notifyListeners();
  }

  void stopModuleSong() {
    _midiClockTimer?.cancel();
    _midiClockTimer = null;
    _moduleSongPlaying = false;
    unawaited(midi.sendRealTimeCommand(0xFC)); // MIDI Real-Time Stop
    notifyListeners();
  }

  void updateSongTempo(int bpm) {
    song.tempo = bpm.clamp(30, 300);
    unawaited(
      midi.sendParameterChange(
        0x05,
        0x00,
        0x01,
        <int>[(song.tempo >> 7) & 0x7F, song.tempo & 0x7F],
        description: 'Song Tempo (${song.tempo} BPM)',
      ),
    );
    if (_moduleSongPlaying) {
      _startMidiClockTimer();
    }
    notifyListeners();
  }

  void setBackingTrackPath(String path) {
    backingAndRecorder.stopBackingPlayback();
    backingAndRecorder.backingTrackPath = path.trim();
    notifyListeners();
  }

  void updateBackingTrackSettings({
    double? volume,
    bool? loopAbEnabled,
    double? loopStartSec,
    double? loopEndSec,
    double? tempoScale,
    int? pitchSemitones,
  }) {
    if (volume != null) backingAndRecorder.backingVolume = volume.clamp(0.0, 1.5);
    if (loopAbEnabled != null) backingAndRecorder.loopAbEnabled = loopAbEnabled;
    if (loopStartSec != null) {
      backingAndRecorder.loopStartSec = loopStartSec.clamp(0.0, 3600.0);
    }
    if (loopEndSec != null) {
      backingAndRecorder.loopEndSec =
          loopEndSec.clamp(backingAndRecorder.loopStartSec + 1.0, 3600.0);
    }
    if (tempoScale != null) {
      backingAndRecorder.tempoScale = tempoScale.clamp(0.5, 1.5);
    }
    if (pitchSemitones != null) {
      backingAndRecorder.pitchSemitones = pitchSemitones.clamp(-12, 12);
    }
    notifyListeners();
  }

  Future<void> toggleBackingTrackPlayback() async {
    if (backingAndRecorder.isBackingPlaying) {
      backingAndRecorder.stopBackingPlayback();
      notifyListeners();
      return;
    }
    await backingAndRecorder.startBackingPlayback(onStopped: notifyListeners);
    notifyListeners();
  }

  Future<void> toggleDrumRecording() async {
    if (backingAndRecorder.isRecording) {
      backingAndRecorder.stopRecording();
      if (backingAndRecorder.isBackingPlaying) {
        backingAndRecorder.stopBackingPlayback();
      }
      notifyListeners();
      return;
    }
    backingAndRecorder.startRecording();
    if (backingAndRecorder.backingTrackPath != null &&
        backingAndRecorder.backingTrackPath!.isNotEmpty) {
      await backingAndRecorder.startBackingPlayback(onStopped: notifyListeners);
    }
    notifyListeners();
  }

  Future<String> exportRecordingToMidi(String outputPath) async {
    final target = outputPath.trim().endsWith('.mid')
        ? outputPath.trim()
        : '${outputPath.trim()}.mid';
    try {
      final bytes = encodeRecordedEventsToSmf(
        backingAndRecorder.recordedEvents,
        tempoBpm: song.tempo,
      );
      final f = File(target);
      f.parent.createSync(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      return 'Rekaman MIDI berhasil diekspor (${backingAndRecorder.recordedEventCount} hit) -> $target';
    } catch (e) {
      return 'Gagal ekspor MIDI (.mid): $e';
    }
  }

  Future<String> exportRecordingToWav(String outputPath) async {
    final target = outputPath.trim().endsWith('.wav')
        ? outputPath.trim()
        : '${outputPath.trim()}.wav';
    try {
      final bytes = renderRecordedSessionToStereoWav(
        events: backingAndRecorder.recordedEvents,
        synth: offlineSynth,
        backingTrackPath: backingAndRecorder.backingTrackPath,
        backingVolume: backingAndRecorder.backingVolume,
      );
      final f = File(target);
      f.parent.createSync(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      return 'Rekaman Audio WAV berhasil diekspor (${(bytes.length / 1024).toStringAsFixed(0)} KB) -> $target';
    } catch (e) {
      return 'Gagal ekspor WAV (.wav): $e';
    }
  }

  // -------------------------------------------------------------------------
  // GAP-AUDIT ADDITIONS:
  //   1. TAP TEMPO (30–300 BPM rolling average + Click & Kit Tempo SysEx)
  //   2. GROOVE CHECK & RHYTHM GATE TRAINING + MEASURE BREAK
  //   3. PAD SONG / PHRASE TRIGGER (Kit -> Pad Song)
  //   4. SNARE BUZZ & SHELL RESONANCE ACOUSTIC SIMULATION
  //   5. HI-HAT HALF-OPEN OFFSET & LIVE CC#4 CALIBRATION
  //   6. MIDI FILTER & NOTE MAP PRESETS (GM / DTX700 / VSTi)
  //   7. KIT JOB (Copy / Exchange / Initialize) & NATIVE .T7A / .T7K / .T7T
  // -------------------------------------------------------------------------

  /// Tap Tempo (`30–300 BPM`): averages the last 4 intervals within 2.5 s,
  /// updates both Click Tempo (`0x05 0x00 0x02`) & Kit Tempo (`0x14 0x00 0x12`).
  int tapTempo({DateTime? now}) {
    final ts = now ?? DateTime.now();
    if (_tapTempoStamps.isNotEmpty &&
        ts.difference(_tapTempoStamps.last).inMilliseconds > 2500) {
      _tapTempoStamps.clear();
      _tapTempoCount = 0;
    }
    _tapTempoStamps.add(ts);
    if (_tapTempoStamps.length > 5) {
      _tapTempoStamps.removeAt(0);
    }
    _tapTempoCount = _tapTempoStamps.length;
    if (_tapTempoStamps.length >= 2) {
      var totalMs = 0;
      for (var i = 1; i < _tapTempoStamps.length; i++) {
        totalMs += _tapTempoStamps[i]
            .difference(_tapTempoStamps[i - 1])
            .inMilliseconds;
      }
      final avgMs = totalMs / (_tapTempoStamps.length - 1);
      if (avgMs > 100) {
        final bpm = (60000.0 / avgMs).round().clamp(30, 300);
        setClickTempo(bpm);
        updateKitCommon(tempo: bpm);
        return bpm;
      }
    }
    notifyListeners();
    return click.tempo;
  }

  // --- Groove Check & Rhythm Gate Training ---

  void setTrainingEnabled(bool enabled) {
    training.enabled = enabled;
    midi.sendParameterChange(
      0x00,
      0x06,
      0x00,
      <int>[enabled ? 1 : 0],
      description: 'Training ${enabled ? 'ON' : 'OFF'}',
    );
    notifyListeners();
  }

  void setTrainingMode(int mode) {
    training.mode = mode.clamp(0, 1);
    midi.sendParameterChange(
      0x00,
      0x06,
      0x01,
      <int>[training.mode],
      description:
          'Training Mode (${training.mode == 0 ? 'Groove Check' : 'Rhythm Gate'})',
    );
    notifyListeners();
  }

  void setTrainingDifficulty(String difficulty) {
    training.gateDifficulty = difficulty;
    final idx = switch (difficulty) {
      'Easy' => 0,
      'Strict' => 2,
      _ => 1,
    };
    midi.sendParameterChange(
      0x00,
      0x06,
      0x02,
      <int>[idx],
      description: 'Rhythm Gate Difficulty ($difficulty)',
    );
    notifyListeners();
  }

  void setMeasureBreak({bool? active, int? playBars, int? breakBars}) {
    if (active != null) training.measureBreakActive = active;
    if (playBars != null) training.playBars = playBars.clamp(1, 8);
    if (breakBars != null) training.breakBars = breakBars.clamp(1, 4);
    training.barCounter = 0;
    midi.sendParameterChange(
      0x00,
      0x06,
      0x03,
      <int>[
        training.measureBreakActive ? 1 : 0,
        training.playBars,
        training.breakBars,
      ],
      description:
          'Measure Break (${training.measureBreakActive ? '${training.playBars} Play / ${training.breakBars} Break' : 'OFF'})',
    );
    notifyListeners();
  }

  void resetTrainingStats() {
    training.resetStats();
    notifyListeners();
  }

  void _recordTrainingHitIfActive(String padLabel, int velocity, {DateTime? now}) {
    if (!training.enabled) return;
    final ts = now ?? DateTime.now();
    final beatPeriodMs = (60000.0 / click.tempo.clamp(30, 300));
    int deltaMs = 0;
    if (_lastClickBeatAt != null) {
      final elapsed = ts.difference(_lastClickBeatAt!).inMicroseconds / 1000.0;
      var mod = elapsed % beatPeriodMs;
      if (mod > beatPeriodMs / 2.0) {
        mod -= beatPeriodMs; // Negative = Early before next beat!
      }
      deltaMs = mod.round().clamp(-120, 120);
    }
    final inGate = deltaMs.abs() <= training.gateWindowMs;
    training.recordHit(
      TrainingHitSample(
        padLabel: padLabel,
        deltaMs: deltaMs,
        velocity: velocity.clamp(1, 127),
        inGate: inGate,
        timestamp: ts,
      ),
    );
  }

  /// Record a manual/test training hit with explicit signed offset in ms.
  void recordSimulatedTrainingHit({
    required String padLabel,
    required int deltaMs,
    required int velocity,
  }) {
    final clamped = deltaMs.clamp(-120, 120);
    final inGate = clamped.abs() <= training.gateWindowMs;
    training.recordHit(
      TrainingHitSample(
        padLabel: padLabel,
        deltaMs: clamped,
        velocity: velocity.clamp(1, 127),
        inGate: inGate,
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  // --- Pad Song / Phrase Trigger (`Kit -> Pad Song`) ---

  PadSongAssignment padSongForZone(String zoneId) =>
      _padSongs.putIfAbsent(zoneId, PadSongAssignment.new);

  void updatePadSongForZone(
    String zoneId, {
    bool? enabled,
    int? songNumber,
    String? playMode,
    int? volume,
    bool? velocitySwitch,
  }) {
    final cfg = padSongForZone(zoneId);
    if (enabled != null) cfg.enabled = enabled;
    if (songNumber != null) cfg.songNumber = songNumber.clamp(1, 63);
    if (playMode != null) cfg.playMode = playMode;
    if (volume != null) cfg.volume = volume.clamp(0, 127);
    if (velocitySwitch != null) cfg.velocitySwitch = velocitySwitch;

    final zoneIdx =
        kAll36PadZones.indexWhere((z) => z.id == zoneId).clamp(0, 35);
    final modeIdx = const <String>['Play', 'Chase', 'Cutoff', 'Repeat']
        .indexOf(cfg.playMode)
        .clamp(0, 3);
    midi.sendParameterChange(
      0x14,
      0x15,
      zoneIdx,
      <int>[
        cfg.enabled ? 1 : 0,
        (cfg.songNumber - 1).clamp(0, 62),
        modeIdx,
        cfg.volume.clamp(0, 127),
        cfg.velocitySwitch ? 1 : 0,
      ],
      description:
          'Pad Song $zoneId (${cfg.enabled ? 'S${cfg.songNumber.toString().padLeft(2, '0')} ${cfg.playMode}' : 'Off'})',
    );
    notifyListeners();
  }

  void _maybeTriggerPadSong(String zoneId, int velocity) {
    // Strictly require explicit user opt-in on this pad — NEVER leak Test state!
    if (_isTestingPadSong) return;
    final cfg = _padSongs[zoneId];
    if (cfg == null || !cfg.enabled) return;
    if (cfg.velocitySwitch && velocity < 48) return;
    if (cfg.playMode == 'Cutoff' &&
        _moduleSongPlaying &&
        song.songNumber == cfg.songNumber) {
      stopPadSongTest();
      return;
    }
    selectModuleSong(cfg.songNumber);
    if (cfg.playMode == 'Repeat') {
      song.loop = true;
    }
    if (cfg.playMode == 'Chase' && _moduleSongPlaying) {
      continueModuleSong();
    } else {
      unawaited(midi.sendSongSelect(cfg.songNumber));
      unawaited(midi.sendRealTimeCommand(0xFA));
    }
  }

  /// Enable or disable Pad Song / Phrase Trigger for ALL 15 main pads at once.
  /// When disabling all pads, also halts any active playback (`0xFC` + CC#120/123)
  /// so physical pads and QWERTY keys strictly play normal drum voices!
  void setAllPadSongsEnabled(bool enabled) {
    for (final zoneId in kPadSongMainZoneIds) {
      final cfg = padSongForZone(zoneId);
      cfg.enabled = enabled;
      final zoneIdx =
          kAll36PadZones.indexWhere((z) => z.id == zoneId).clamp(0, 35);
      final modeIdx = const <String>['Play', 'Chase', 'Cutoff', 'Repeat']
          .indexOf(cfg.playMode)
          .clamp(0, 3);
      midi.sendParameterChange(
        0x14,
        0x15,
        zoneIdx,
        <int>[
          enabled ? 1 : 0,
          (cfg.songNumber - 1).clamp(0, 62),
          modeIdx,
          cfg.volume.clamp(0, 127),
          cfg.velocitySwitch ? 1 : 0,
        ],
        description:
            'Pad Song All ($zoneId -> ${enabled ? 'Enabled' : 'Disabled'})',
      );
    }
    if (!enabled) {
      stopPadSongTest();
    } else {
      notifyListeners();
    }
  }

  /// Isolated 1-shot single-trigger preview for `Pad Song / Phrase Trigger`:
  ///   - NEVER mutates `cfg.enabled` (leaves pad's actual Pad Song opt-in untouched!)
  ///   - Runs under an isolated `_isTestingPadSong = true` state with a single
  ///     bounded safety timer (`_padSongTestTimer`) that auto-stops cleanly.
  ///   - Sends Song Select (0xF3) + 1x Pad Note-On without starting any runaway
  ///     sequencer loop or MIDI Clock timer.
  void testTriggerPadSong(
    String zoneId, {
    Duration autoStopDuration = const Duration(seconds: 6),
  }) {
    final cfg = padSongForZone(zoneId);
    // Cancel any previous timers first so nothing ever stacks or loops wildly
    _padSongTestTimer?.cancel();
    _padSongTestTimer = null;
    _midiClockTimer?.cancel();
    _midiClockTimer = null;
    _moduleSongPlaying = false;

    _isTestingPadSong = true;
    _padSongTestZoneId = zoneId;

    selectModuleSong(cfg.songNumber);
    final zone = findPadZoneById(zoneId);
    final ch = (midiAssignForZone(zoneId).midiCh - 1).clamp(0, 15);
    unawaited(midi.sendSongSelect(cfg.songNumber));
    unawaited(midi.triggerNote(zone.defaultMidiNote, 110, channel: ch));

    if (autoStopDuration > Duration.zero) {
      _padSongTestTimer = Timer(autoStopDuration, () {
        if (_isTestingPadSong) {
          stopPadSongTest();
        }
      });
    }
    notifyListeners();
  }

  /// Immediately halts any active Pad Song Test or Module Song playback:
  ///   1. Cancels `_padSongTestTimer` & `_midiClockTimer`.
  ///   2. Resets `_isTestingPadSong = false` and `_moduleSongPlaying = false`.
  ///   3. Sends MIDI Real-Time Stop (`0xFC`), All Sound Off (`CC#120`), and
  ///      All Notes Off (`CC#123`) on Channel 10 (`channel: 9`) so the DTX700
  ///      module stops completely and returns to normal pad trigger mode!
  void stopPadSongTest({bool notify = true}) {
    _padSongTestTimer?.cancel();
    _padSongTestTimer = null;
    _isTestingPadSong = false;
    _padSongTestZoneId = null;
    _midiClockTimer?.cancel();
    _midiClockTimer = null;
    _moduleSongPlaying = false;
    unawaited(midi.sendRealTimeCommand(0xFC)); // MIDI Real-Time Stop
    unawaited(
      midi.sendControlChange(
        120,
        0,
        channel: 9, // MIDI Channel 10
        description: 'All Sound Off Ch10 (Stop Pad Song Test)',
      ),
    );
    unawaited(
      midi.sendControlChange(
        123,
        0,
        channel: 9, // MIDI Channel 10
        description: 'All Notes Off Ch10 (Stop Pad Song Test)',
      ),
    );
    final activeCh = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    if (activeCh != 9) {
      unawaited(
        midi.sendControlChange(
          120,
          0,
          channel: activeCh,
          description: 'All Sound Off Ch${activeCh + 1} (Stop Pad Song Test)',
        ),
      );
      unawaited(
        midi.sendControlChange(
          123,
          0,
          channel: activeCh,
          description: 'All Notes Off Ch${activeCh + 1} (Stop Pad Song Test)',
        ),
      );
    }
    offlineSynth.stopActivePreview();
    if (notify) notifyListeners();
  }

  /// Preview a single MIDI Note (`0..127`) without modifying ANY Pad/Layer
  /// Note assignment (used for Left-Click audition on the 0–127 Occupancy Board).
  void previewMidiNote(int midiNote, {int velocity = 100}) {
    final clamped = midiNote.clamp(0, 127);
    final vel = velocity.clamp(1, 127);
    final ch = (kitMidiAssign.midiCh - 1).clamp(0, 15);
    midi.triggerNote(clamped, vel, channel: ch);
    if (!midi.isOutConnected && offlineSynth.enabled) {
      final v = voiceParamsForNote(clamped);
      final pcm = offlineSynth.synthesizePadHit(
        voiceCategory: v.voiceCategory,
        voiceNumber: v.voiceNumber,
        velocity: vel,
        tuningSemitones: v.tune,
      );
      unawaited(offlineSynth.playPcmNonBlocking(pcm));
    }
  }

  // --- Snare Buzz & Shell Resonance Kit Simulation ---

  void updateSnareBuzzResonance({
    int? snareBuzzDepth,
    int? snareBuzzTone,
    int? snareBuzzSens,
    int? resonanceDepth,
    int? resonanceDecay,
  }) {
    if (snareBuzzDepth != null) {
      kitCommon.snareBuzzDepth = snareBuzzDepth.clamp(0, 127);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x20,
        <int>[kitCommon.snareBuzzDepth],
        description: 'Snare Buzz Depth (${kitCommon.snareBuzzDepth})',
      );
    }
    if (snareBuzzTone != null) {
      kitCommon.snareBuzzTone = snareBuzzTone.clamp(-64, 63);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x21,
        <int>[(kitCommon.snareBuzzTone + 64).clamp(0, 127)],
        description: 'Snare Buzz Tone (${kitCommon.snareBuzzTone})',
      );
    }
    if (snareBuzzSens != null) {
      kitCommon.snareBuzzSens = snareBuzzSens.clamp(0, 127);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x22,
        <int>[kitCommon.snareBuzzSens],
        description: 'Snare Buzz Sensitivity (${kitCommon.snareBuzzSens})',
      );
    }
    if (resonanceDepth != null) {
      kitCommon.resonanceDepth = resonanceDepth.clamp(0, 127);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x23,
        <int>[kitCommon.resonanceDepth],
        description: 'Shell Resonance Depth (${kitCommon.resonanceDepth})',
      );
    }
    if (resonanceDecay != null) {
      kitCommon.resonanceDecay = resonanceDecay.clamp(-64, 63);
      midi.sendParameterChange(
        0x14,
        0x00,
        0x24,
        <int>[(kitCommon.resonanceDecay + 64).clamp(0, 127)],
        description: 'Shell Resonance Decay (${kitCommon.resonanceDecay})',
      );
    }
    notifyListeners();
  }

  // --- Hi-Hat Calibration Helper (Live CC#4 Capture) ---

  void calibrateHiHatFromCurrentCc4({required bool isClosed}) {
    final cc4 = hiHatCc4Value.clamp(0, 127);
    if (isClosed) {
      // Target close threshold is 96 + footClosePos / 2 => solve for footClosePos
      final offset = ((cc4 - 96) * 2).clamp(-32, 32);
      utility.footClosePos = offset;
      midi.sendParameterChange(
        0x00,
        0x01,
        0x03,
        <int>[(offset + 64).clamp(32, 96)],
        description: 'Hi-Hat Calibrate Closed (CC#4=$cc4 -> $offset)',
      );
    } else {
      // Half-open center defaults around CC#4=48
      final offset = ((cc4 - 48) ~/ 2).clamp(-32, 32);
      utility.hhHalfOpenOffset = offset;
      midi.sendParameterChange(
        0x00,
        0x01,
        0x07,
        <int>[(offset + 64).clamp(32, 96)],
        description: 'Hi-Hat Calibrate Half-Open (CC#4=$cc4 -> $offset)',
      );
    }
    notifyListeners();
  }

  void resetHiHatCalibration() {
    utility
      ..footClosePos = 0
      ..hhHalfOpenOffset = 0
      ..footSplashSens = 0
      ..hhKickVelSens = 64;
    midi.sendParameterChange(0x00, 0x01, 0x03, <int>[64], description: 'HH Foot Close Reset');
    midi.sendParameterChange(0x00, 0x01, 0x04, <int>[0], description: 'HH Foot Splash Reset');
    midi.sendParameterChange(0x00, 0x01, 0x05, <int>[64], description: 'HH Kick Vel Reset');
    midi.sendParameterChange(0x00, 0x01, 0x07, <int>[64], description: 'HH Half-Open Reset');
    notifyListeners();
  }

  // --- MIDI Filter & Note Map Presets (`Utility -> MIDI`) ---

  static const Map<String, Map<String, int>> kMidiNoteMapPresets =
      <String, Map<String, int>>{
    'DTX700 Default': <String, int>{
      'Kick': 36,
      'SnareHd': 38,
      'SnareRm1': 40,
      'SnareRm2': 37,
      'Tom1Hd': 48,
      'Tom2Hd': 45,
      'Tom3Hd': 41,
      'HHClose': 42,
      'HHOpen': 46,
      'HHFoot': 44,
      'Crash1Bow': 49,
      'Crash2Bow': 57,
      'RideBow': 51,
      'RideCup': 53,
    },
    'General MIDI (GM)': <String, int>{
      'Kick': 36,
      'SnareHd': 38,
      'SnareRm1': 40,
      'SnareRm2': 37,
      'Tom1Hd': 50,
      'Tom2Hd': 47,
      'Tom3Hd': 43,
      'HHClose': 42,
      'HHOpen': 46,
      'HHFoot': 44,
      'Crash1Bow': 49,
      'Crash2Bow': 57,
      'RideBow': 51,
      'RideCup': 53,
    },
    'Addictive Drums / EZdrummer': <String, int>{
      'Kick': 36,
      'SnareHd': 38,
      'SnareRm1': 40,
      'SnareRm2': 42,
      'Tom1Hd': 71,
      'Tom2Hd': 69,
      'Tom3Hd': 65,
      'HHClose': 49,
      'HHOpen': 55,
      'HHFoot': 48,
      'Crash1Bow': 77,
      'Crash2Bow': 79,
      'RideBow': 60,
      'RideCup': 61,
    },
    'Superior Drummer 3': <String, int>{
      'Kick': 36,
      'SnareHd': 38,
      'SnareRm1': 40,
      'SnareRm2': 37,
      'Tom1Hd': 48,
      'Tom2Hd': 45,
      'Tom3Hd': 43,
      'HHClose': 22,
      'HHOpen': 26,
      'HHFoot': 21,
      'Crash1Bow': 49,
      'Crash2Bow': 57,
      'RideBow': 51,
      'RideCup': 53,
    },
  };

  void updateMidiFilter({
    bool? rxNotes,
    bool? rxControlChange,
    bool? rxProgramChange,
    bool? rxPitchBend,
    bool? rxPolyAftertouch,
    bool? rxRealtime,
    bool? txNotes,
    bool? txControlChange,
    bool? txProgramChange,
  }) {
    if (rxNotes != null) utility.rxNotes = rxNotes;
    if (rxControlChange != null) utility.rxControlChange = rxControlChange;
    if (rxProgramChange != null) {
      utility.rxProgramChange = rxProgramChange;
      utility.rcvPc = rxProgramChange;
    }
    if (rxPitchBend != null) utility.rxPitchBend = rxPitchBend;
    if (rxPolyAftertouch != null) {
      utility.rxPolyAftertouch = rxPolyAftertouch;
      utility.polyAfter = rxPolyAftertouch;
    }
    if (rxRealtime != null) utility.rxRealtime = rxRealtime;
    if (txNotes != null) utility.txNotes = txNotes;
    if (txControlChange != null) utility.txControlChange = txControlChange;
    if (txProgramChange != null) utility.txProgramChange = txProgramChange;

    final rxMask = (utility.rxNotes ? 1 : 0) |
        (utility.rxControlChange ? 2 : 0) |
        (utility.rxProgramChange ? 4 : 0) |
        (utility.rxPitchBend ? 8 : 0) |
        (utility.rxPolyAftertouch ? 16 : 0) |
        (utility.rxRealtime ? 32 : 0);
    final txMask = (utility.txNotes ? 1 : 0) |
        (utility.txControlChange ? 2 : 0) |
        (utility.txProgramChange ? 4 : 0);
    midi.sendParameterChange(
      0x00,
      0x05,
      0x20,
      <int>[rxMask & 0x7F, txMask & 0x7F],
      description: 'MIDI Filter (RX=0x${rxMask.toRadixString(16)}, TX=0x${txMask.toRadixString(16)})',
    );
    notifyListeners();
  }

  void applyMidiNoteMapPreset(String presetName) {
    utility.midiNoteMapPreset = presetName;
    final map = kMidiNoteMapPresets[presetName];
    if (map != null) {
      for (final entry in map.entries) {
        final assign = midiAssignForZone(entry.key);
        assign.note = entry.value.clamp(0, 127);
      }
      final activeAssign = midiAssignForZone(selectedZone.id);
      kitMidiAssign.copyFrom(activeAssign);
    }
    final presetIdx =
        kMidiNoteMapPresets.keys.toList().indexOf(presetName).clamp(0, 15);
    midi.sendParameterChange(
      0x00,
      0x05,
      0x22,
      <int>[presetIdx],
      description: 'MIDI Note Map ($presetName)',
    );
    notifyListeners();
  }

  // --- Kit Job: Copy Kit / Exchange Kit / Initialize Kit ---

  bool copyKit(int srcIndex, int dstIndex) {
    final c = _container;
    if (c == null ||
        srcIndex < 0 ||
        srcIndex >= c.records.length ||
        dstIndex < 0 ||
        dstIndex >= c.records.length ||
        srcIndex == dstIndex) {
      return false;
    }
    _recordUndoCheckpoint('Copy Kit ${formatKitNumber(srcIndex)} -> ${formatKitNumber(dstIndex)}', coalesce: false);
    final copied = Uint8List.fromList(c.records[srcIndex]);
    replaceRecord(dstIndex, copied);
    midi.sendParameterChange(
      0x14,
      0x70,
      0x00,
      <int>[srcIndex.clamp(0, 59), dstIndex.clamp(0, 59)],
      description:
          'Kit Job Copy ${formatKitNumber(srcIndex)} -> ${formatKitNumber(dstIndex)}',
    );
    notifyListeners();
    return true;
  }

  bool exchangeKits(int idxA, int idxB) {
    final c = _container;
    if (c == null ||
        idxA < 0 ||
        idxA >= c.records.length ||
        idxB < 0 ||
        idxB >= c.records.length ||
        idxA == idxB) {
      return false;
    }
    _recordUndoCheckpoint('Exchange Kits ${formatKitNumber(idxA)} <-> ${formatKitNumber(idxB)}', coalesce: false);
    final recA = Uint8List.fromList(c.records[idxA]);
    final recB = Uint8List.fromList(c.records[idxB]);
    c.records[idxA] = recB;
    c.records[idxB] = recA;
    _hasUnsavedChanges = true;
    _syncCommonFromActiveKit();
    midi.sendParameterChange(
      0x14,
      0x70,
      0x01,
      <int>[idxA.clamp(0, 59), idxB.clamp(0, 59)],
      description:
          'Kit Job Exchange ${formatKitNumber(idxA)} <-> ${formatKitNumber(idxB)}',
    );
    notifyListeners();
    return true;
  }

  bool initializeKit(int index, {String name = 'Init Kit'}) {
    final c = _container;
    if (c == null || index < 0 || index >= c.records.length) return false;
    _recordUndoCheckpoint('Initialize Kit ${formatKitNumber(index)}', coalesce: false);
    var rec = Uint8List.fromList(c.records[index]);
    rec = writeKitName(rec, name);
    rec = writeKitVolume(rec, 100);
    for (final z in kAll36PadZones) {
      rec = writeVoiceParamsForNote(
        rec,
        z.defaultMidiNote,
        defaultVoiceForMidiNote(z.defaultMidiNote),
      );
    }
    replaceRecord(index, rec);
    if (index == _selectedKitIndex) {
      _syncCommonFromActiveKit();
      _parseLayersFromKitRecord(rec);
    }
    midi.sendParameterChange(
      0x14,
      0x70,
      0x02,
      <int>[index.clamp(0, 59)],
      description: 'Kit Job Initialize ${formatKitNumber(index)}',
    );
    notifyListeners();
    return true;
  }

  // --- Native DTX700 File Export / Import (.T7K / .kit, .T7T Trigger, .T7A All Data) ---

  String exportSingleKitFile(int index, String path) {
    final c = _container;
    if (c == null || index < 0 || index >= c.records.length) {
      return 'Tidak ada Kit yang aktif untuk diekspor.';
    }
    try {
      final f = File(path.trim());
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(c.records[index], flush: true);
      return 'Kit ${formatKitNumber(index)} (${readKitName(c.records[index], fallbackIndex: index)}) disimpan ke ${f.path}';
    } catch (e) {
      return 'Gagal ekspor Single Kit: $e';
    }
  }

  String importSingleKitFile(int targetIndex, String path) {
    final c = _container;
    if (c == null || targetIndex < 0 || targetIndex >= c.records.length) {
      return 'Slot Kit tujuan tidak valid.';
    }
    try {
      final bytes = File(path.trim()).readAsBytesSync();
      final decoded = decodeKitRecord(bytes);
      if (decoded.isEmpty) {
        return 'File bukan dump SysEx DTX700 (.kit/.T7K/.syx) yang valid.';
      }
      replaceRecord(targetIndex, bytes);
      if (targetIndex == _selectedKitIndex) {
        _syncCommonFromActiveKit();
        _parseLayersFromKitRecord(bytes);
      }
      return 'Single Kit dimuat ke ${formatKitNumber(targetIndex)} (${decoded.length} SysEx pesan).';
    } catch (e) {
      return 'Gagal impor Single Kit: $e';
    }
  }

  String exportTriggerSetupFile(String path) {
    try {
      final payload = <String, dynamic>{
        'format': 'YAMAHA_DTX700_T7T_TRIGGER_V1',
        'exportedAt': DateTime.now().toIso8601String(),
        'activePresetNumber': trigger.setupPresetNumber,
        'presets': <Map<String, dynamic>>[
          for (final setup in _triggerSetups)
            <String, dynamic>{
              'number': setup.number,
              'name': setup.name,
              'pads': <Map<String, dynamic>>[
                for (final p in setup.pads)
                  <String, dynamic>{
                    'padType': p.padType,
                    'velCurve': p.velCurve,
                    'gain': p.gain,
                    'rejectTime': p.rejectTime,
                    'minLevel': p.minLevel,
                    'maxLevel': p.maxLevel,
                    'minVelocity': p.minVelocity,
                    'maxVelocity': p.maxVelocity,
                    'waitTimeHeadBow': p.waitTimeHeadBow,
                    'waitTimeOpenEdgeOffset': p.waitTimeOpenEdgeOffset,
                    'waitTimeCloseCupOffset': p.waitTimeCloseCupOffset,
                    'sensHeadBow': p.sensHeadBow,
                    'sensOpenEdge': p.sensOpenEdge,
                    'sensCloseCup': p.sensCloseCup,
                    'noiseFltrTbl': p.noiseFltrTbl,
                    'rejectLevelAll': p.rejectLevelAll,
                    'rejectLevelSpecific': p.rejectLevelSpecific,
                    'rimGain': p.rimGain,
                    'hrBalance': p.hrBalance,
                  },
              ],
            },
        ],
      };
      final f = File(path.trim());
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
      return '20 Trigger Presets (.T7T) berhasil diekspor ke ${f.path}';
    } catch (e) {
      return 'Gagal ekspor Trigger Setup (.T7T): $e';
    }
  }

  String importTriggerSetupFile(String path) {
    try {
      final raw = jsonDecode(File(path.trim()).readAsStringSync());
      if (raw is! Map<String, dynamic> || raw['presets'] is! List) {
        return 'Format file Trigger Setup (.T7T) tidak valid.';
      }
      final presets = raw['presets'] as List;
      for (var i = 0; i < presets.length && i < _triggerSetups.length; i++) {
        final pm = presets[i];
        if (pm is! Map<String, dynamic>) continue;
        final dst = _triggerSetups[i];
        dst.name = (pm['name'] as String?) ?? dst.name;
        final padsList = pm['pads'];
        if (padsList is List) {
          for (var j = 0; j < padsList.length && j < dst.pads.length; j++) {
            final srcPad = padsList[j];
            if (srcPad is! Map<String, dynamic>) continue;
            final dstPad = dst.pads[j];
            dstPad
              ..padType = (srcPad['padType'] as String?) ?? dstPad.padType
              ..velCurve = (srcPad['velCurve'] as String?) ?? dstPad.velCurve
              ..gain = (srcPad['gain'] as num?)?.toInt() ?? dstPad.gain
              ..rejectTime = (srcPad['rejectTime'] as num?)?.toInt() ?? dstPad.rejectTime
              ..minLevel = (srcPad['minLevel'] as num?)?.toInt() ?? dstPad.minLevel
              ..maxLevel = (srcPad['maxLevel'] as num?)?.toInt() ?? dstPad.maxLevel
              ..minVelocity = (srcPad['minVelocity'] as num?)?.toInt() ?? dstPad.minVelocity
              ..maxVelocity = (srcPad['maxVelocity'] as num?)?.toInt() ?? dstPad.maxVelocity
              ..waitTimeHeadBow = (srcPad['waitTimeHeadBow'] as num?)?.toInt() ?? dstPad.waitTimeHeadBow
              ..waitTimeOpenEdgeOffset = (srcPad['waitTimeOpenEdgeOffset'] as num?)?.toInt() ?? dstPad.waitTimeOpenEdgeOffset
              ..waitTimeCloseCupOffset = (srcPad['waitTimeCloseCupOffset'] as num?)?.toInt() ?? dstPad.waitTimeCloseCupOffset
              ..sensHeadBow = (srcPad['sensHeadBow'] as num?)?.toInt() ?? dstPad.sensHeadBow
              ..sensOpenEdge = (srcPad['sensOpenEdge'] as num?)?.toInt() ?? dstPad.sensOpenEdge
              ..sensCloseCup = (srcPad['sensCloseCup'] as num?)?.toInt() ?? dstPad.sensCloseCup
              ..noiseFltrTbl = (srcPad['noiseFltrTbl'] as num?)?.toInt() ?? dstPad.noiseFltrTbl
              ..rejectLevelAll = (srcPad['rejectLevelAll'] as num?)?.toInt() ?? dstPad.rejectLevelAll
              ..rejectLevelSpecific = (srcPad['rejectLevelSpecific'] as num?)?.toInt() ?? dstPad.rejectLevelSpecific
              ..rimGain = (srcPad['rimGain'] as num?)?.toInt() ?? dstPad.rimGain
              ..hrBalance = (srcPad['hrBalance'] as num?)?.toInt() ?? dstPad.hrBalance;
          }
        }
      }
      _mirrorActiveTriggerPadToLegacyState();
      notifyListeners();
      return 'Trigger Setup (.T7T) berhasil dimuat (${presets.length} preset).';
    } catch (e) {
      return 'Gagal impor Trigger Setup (.T7T): $e';
    }
  }

  String exportNativeAllData(String path) {
    try {
      final payload = <String, dynamic>{
        'format': 'YAMAHA_DTX700_T7A_ALL_DATA_V1',
        'exportedAt': DateTime.now().toIso8601String(),
        'kitBankBase64': _container != null
            ? base64Encode(_container!.toBytes())
            : null,
        'selectedKitIndex': _selectedKitIndex,
        'masterEqEnabled': masterEqEnabled,
        'masterEqPreset': masterEqPresetNumber,
        'masterEqBands': <Map<String, dynamic>>[
          for (final b in masterEqBands)
            <String, dynamic>{
              'freq': b.freq,
              'gain': b.gain,
              'q': b.q,
              'isShelf': b.isShelf,
            },
        ],
        'utility': <String, dynamic>{
          'masterVolume': utility.masterVolume,
          'masterTuneCents': utility.masterTuneCents,
          'autoPowerOff': utility.autoPowerOff,
          'lcdMode': utility.lcdMode,
          'lcdContrast': utility.lcdContrast,
          'footClosePos': utility.footClosePos,
          'hhHalfOpenOffset': utility.hhHalfOpenOffset,
          'footSplashSens': utility.footSplashSens,
          'hhKickVelSens': utility.hhKickVelSens,
          'cymbalChokeRate': utility.cymbalChokeRate,
          'midiNoteMapPreset': utility.midiNoteMapPreset,
        },
        'padSongs': <String, dynamic>{
          for (final e in _padSongs.entries)
            if (e.value.enabled) e.key: e.value.toJson(),
        },
      };
      final f = File(path.trim());
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
      return 'All Data (.T7A: Kits + Master EQ + Utility + Pad Songs) diekspor ke ${f.path}';
    } catch (e) {
      return 'Gagal ekspor All Data (.T7A): $e';
    }
  }

  String importNativeAllData(String path) {
    try {
      final raw = jsonDecode(File(path.trim()).readAsStringSync());
      if (raw is! Map<String, dynamic>) {
        return 'File All Data (.T7A) tidak valid.';
      }
      final kitB64 = raw['kitBankBase64'];
      if (kitB64 is String && kitB64.isNotEmpty) {
        final bytes = base64Decode(kitB64);
        final loaded = Kit700Container.parse(bytes);
        setLoadedContainer(loaded, path.trim());
      }
      final eqList = raw['masterEqBands'];
      if (eqList is List) {
        for (var i = 0; i < eqList.length && i < masterEqBands.length; i++) {
          final m = eqList[i];
          if (m is Map<String, dynamic>) {
            masterEqBands[i]
              ..freq = (m['freq'] as num?)?.toDouble() ?? masterEqBands[i].freq
              ..gain = (m['gain'] as num?)?.toDouble() ?? masterEqBands[i].gain
              ..q = (m['q'] as num?)?.toDouble() ?? masterEqBands[i].q
              ..isShelf = (m['isShelf'] as bool?) ?? masterEqBands[i].isShelf;
          }
        }
      }
      final utilMap = raw['utility'];
      if (utilMap is Map<String, dynamic>) {
        utility
          ..masterVolume = (utilMap['masterVolume'] as num?)?.toInt() ?? utility.masterVolume
          ..autoPowerOff = (utilMap['autoPowerOff'] as String?) ?? utility.autoPowerOff
          ..lcdMode = (utilMap['lcdMode'] as String?) ?? utility.lcdMode
          ..lcdContrast = (utilMap['lcdContrast'] as num?)?.toInt() ?? utility.lcdContrast
          ..footClosePos = (utilMap['footClosePos'] as num?)?.toInt() ?? utility.footClosePos
          ..hhHalfOpenOffset = (utilMap['hhHalfOpenOffset'] as num?)?.toInt() ?? utility.hhHalfOpenOffset
          ..footSplashSens = (utilMap['footSplashSens'] as num?)?.toInt() ?? utility.footSplashSens
          ..hhKickVelSens = (utilMap['hhKickVelSens'] as num?)?.toInt() ?? utility.hhKickVelSens
          ..cymbalChokeRate = (utilMap['cymbalChokeRate'] as num?)?.toInt() ?? utility.cymbalChokeRate
          ..midiNoteMapPreset = (utilMap['midiNoteMapPreset'] as String?) ?? utility.midiNoteMapPreset;
      }
      final psMap = raw['padSongs'];
      if (psMap is Map<String, dynamic>) {
        _padSongs.clear();
        for (final e in psMap.entries) {
          if (e.value is Map<String, dynamic>) {
            _padSongs[e.key] =
                PadSongAssignment.fromJson(e.value as Map<String, dynamic>);
          }
        }
      }
      notifyListeners();
      return 'All Data (.T7A) berhasil dimuat dari $path';
    } catch (e) {
      return 'Gagal impor All Data (.T7A): $e';
    }
  }
}
