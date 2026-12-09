// Complete Yamaha DTX-700 Kit, 36-Zone Pad, and Extended MIDI Note (13–94)
// binary model layered directly on top of `lib/core/` (`dtx700_core`).
//
// Translates binary `.kit700` SysEx records into human-readable kit slots
// (U01–U60), 12-character ASCII kit names, full 82-note voice parameters
// (`0x101A00`), Kit Common (`0x141A00`), and Kit/Pad Jobs while preserving
// byte-accurate Yamaha SysEx framing and checksums.

import 'dart:typed_data';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

/// SysEx address of the kit header/main message carrying the 12-byte ASCII
/// kit name at payload offsets 2..14 (after the 2-byte sub-address).
const int kKitMainAddress = 0x141A00;

/// SysEx address of the 82 per-note drum voice parameter blocks.
/// Each message carries `subIndex = midiNote - 13` in `data[0]` and `0x00` in
/// `data[1]`, followed by the 26-byte voice parameter payload.
const int kVoiceParamAddress = 0x101A00;

/// SysEx address of the 36-zone x 4-layer (A, B, C, D) Trigger Input Source
/// mapping block (`1296` bytes = `144`-byte zone index table + `144 x 8`-byte
/// layer slots) verified byte-for-byte against `FACTORY.kit700` & `DTX700.dll`.
const int kLayerMapAddress = 0x16100A;

/// SysEx address of the 36 per-zone trigger/MIDI assign blocks (`0x111A00`).
const int kZoneAssignAddress = 0x111A00;

/// SysEx address of the Kit 4-Band EQ block (`0x141000`, `data[0]==0x50`).
const int kKitEq4BandAddress = 0x141000;

/// Minimum and maximum MIDI notes in the DTX-700 82-note voice table.
const int kMinVoiceMidiNote = 13; // C#-1
const int kMaxVoiceMidiNote = 94; // A#5

/// Category index for Melody (GM Instrument Voices 000–127).
const int kMelodyCategoryIndex = 13;

/// Category index reserved for User Waves (`001–500`).
const int kUserWaveCategoryIndex = 14;

/// Official Yamaha DTX-700 Voice Bank MSB bytes verified against `DTX700.dll`
/// `[Voices]` and `FACTORY.kit700`:
///   - `0x7C` (124) : Drum Categories `0..12` (`Kick..EFX`)
///   - `0x00` (0)   : Melody / GM Instrument Voices (`13 = Mldy`, `000..127`)
///   - `0x78` (120) : User Waves (`14 = Wave`, `001..500`, split across LSB `0..3`)
const int kDtxDrumVoiceBankMsb = 0x7C;
const int kDtxMelodyVoiceBankMsb = 0x00;
const int kDtxWaveVoiceBankMsb = 0x78;

/// Encode a UI `(voiceCategory, voiceNumber)` pair into the exact 3-byte
/// Yamaha DTX-700 Voice address `(bankMsb, bankLsb, program)` used in both
/// `0x101A00` Bulk Dumps and real-time Parameter Change SysEx!
({int bankMsb, int bankLsb, int program}) encodeDtxVoiceAddress(
  int voiceCategory,
  int voiceNumber,
) {
  final cat = voiceCategory.clamp(0, kUserWaveCategoryIndex);
  if (cat == kUserWaveCategoryIndex) {
    // Wave 001..500 -> Bank MSB = 120 (0x78), Bank LSB = 0..3 (2-bit MSB), Program = 0..127 (7-bit LSB)
    final zeroBased = (voiceNumber - 1).clamp(0, 499);
    return (
      bankMsb: kDtxWaveVoiceBankMsb,
      bankLsb: (zeroBased >> 7) & 0x03,
      program: zeroBased & 0x7F,
    );
  }
  if (cat == kMelodyCategoryIndex) {
    // Mldy 000..127 -> Bank MSB = 0 (0x00), Bank LSB = 0 (0x00), Program = 0..127
    return (
      bankMsb: kDtxMelodyVoiceBankMsb,
      bankLsb: 0x00,
      program: voiceNumber.clamp(0, 127),
    );
  }
  // Drum categories 0..12 -> Bank MSB = 124 (0x7C), Bank LSB = category (0..12), Program = 0..127
  return (
    bankMsb: kDtxDrumVoiceBankMsb,
    bankLsb: cat & 0x7F,
    program: voiceNumber.clamp(0, 127),
  );
}

/// Decode a 3-byte Yamaha DTX-700 Voice address `(bankMsb, bankLsb, program)`
/// from `0x101A00` into `(category 0..14, number)`.
({int category, int number}) decodeDtxVoiceAddress(
  int bankMsb,
  int bankLsb,
  int program,
) {
  if (bankMsb == kDtxWaveVoiceBankMsb || bankMsb == 0x3F) {
    final num = (((bankLsb & 0x03) << 7) | (program & 0x7F)) + 1;
    return (category: kUserWaveCategoryIndex, number: num.clamp(1, 500));
  }
  if (bankMsb == kDtxMelodyVoiceBankMsb) {
    return (category: kMelodyCategoryIndex, number: program.clamp(0, 127));
  }
  final cat = bankLsb.clamp(0, kMelodyCategoryIndex - 1);
  return (category: cat, number: program.clamp(0, maxVoiceNumberForCategory(cat)));
}

/// Official Yamaha DTX-700 Voice categories matching `DTXTools_700.exe` and
/// `dtx700_en_dl_a0.pdf` 100% in exact order (0..13) plus `Wave` (`001–500`).
const List<String> kVoiceCategories = <String>[
  'Kick',
  'Snare1',
  'Snare2',
  'Tom1',
  'Tom2',
  'Cymbal',
  'Hi-Hat',
  'Latin',
  'Asia',
  'AfAr',
  'Orch',
  'ElPc',
  'EFX',
  'Mldy',
  'Wave',
];

/// Format the official Voice name (or custom User Wave name) for display.
String formatDtxVoiceName(
  int category,
  int number, {
  String Function(int waveNumber)? userWaveNameLookup,
}) {
  final numStr = number.toString().padLeft(3, '0');
  if (category == kUserWaveCategoryIndex) {
    final waveName = userWaveNameLookup != null
        ? userWaveNameLookup(number)
        : 'UserWave_$numStr';
    return '$numStr - $waveName';
  }
  if (category >= 0 && category < kDtxVoiceCategories.length) {
    return '$numStr - ${kDtxVoiceCategories[category].nameForNumber(number)}';
  }
  return '$numStr - Voice';
}

/// Maximum valid voice number for a given category index.
int maxVoiceNumberForCategory(int category) {
  if (category == kUserWaveCategoryIndex) return 500;
  if (category >= 0 && category < kDtxVoiceCategories.length) {
    final entries = kDtxVoiceCategories[category].entries;
    if (entries.isNotEmpty) return entries.last.number;
  }
  return 127;
}

/// Format a MIDI note number (13..94) into Yamaha notation (`C#-1 (13)`..`A#5 (94)`).
String formatMidiNoteName(int midiNote) {
  const names = <String>[
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];
  final clamped = midiNote.clamp(0, 127);
  final octave = (clamped ~/ 12) - 2; // MIDI 60 = C3 (Yamaha standard), 13 = C#-1
  final noteName = names[clamped % 12];
  return '$noteName$octave ($clamped)';
}

/// Visual grouping for the 36 physical DTX-700 pad inputs.
enum DtxPadGroup {
  snare('Snare', Icons.album_outlined),
  tom1('Tom 1', Icons.adjust),
  tom2('Tom 2', Icons.adjust),
  tom3('Tom 3', Icons.adjust),
  ride('Ride', Icons.trip_origin),
  crash1('Crash 1', Icons.brightness_high_outlined),
  crash2('Crash 2', Icons.brightness_high_outlined),
  hiHat('Hi-Hat', Icons.hdr_weak),
  kickAux('Kick & Aux Pads', Icons.radio_button_checked);

  const DtxPadGroup(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Definition of one of the 36 physical pad input zones on the Yamaha DTX-700.
class DtxPadZone {
  const DtxPadZone({
    required this.id,
    required this.shortLabel,
    required this.group,
    required this.defaultMidiNote,
    required this.padNumber,
  });

  /// Exact Yamaha DTX-700 zone identifier (e.g. `SnareHd`, `HHBwOp`, `RideCp`).
  final String id;

  /// Friendly sub-zone label shown inside multi-zone pad cards.
  final String shortLabel;

  /// Visual drum group.
  final DtxPadGroup group;

  /// Default Yamaha DTX-700 / GM MIDI note number (`13..94`).
  final int defaultMidiNote;

  /// Physical trigger input index (`0..11`).
  final int padNumber;

  int get subIndex => (defaultMidiNote - kMinVoiceMidiNote).clamp(0, 81);
}

/// Complete list of all 36 physical input zones of the Yamaha DTX-700,
/// with default MIDI notes verified byte-for-byte against `FACTORY.kit700`
/// and live Yamaha DTX700 hardware (`0x16100A`).
const List<DtxPadZone> kAll36PadZones = <DtxPadZone>[
  // Snare (Snares On & Off — 6 zones)
  DtxPadZone(id: 'SnareHd', shortLabel: 'Head', group: DtxPadGroup.snare, defaultMidiNote: 38, padNumber: 0),
  DtxPadZone(id: 'SnareOp', shortLabel: 'Open Rim', group: DtxPadGroup.snare, defaultMidiNote: 40, padNumber: 0),
  DtxPadZone(id: 'SnareCl', shortLabel: 'Closed Rim', group: DtxPadGroup.snare, defaultMidiNote: 37, padNumber: 0),
  DtxPadZone(id: 'SnrHdOff', shortLabel: 'Head (Off)', group: DtxPadGroup.snare, defaultMidiNote: 31, padNumber: 0),
  DtxPadZone(id: 'SnrOpOff', shortLabel: 'Open (Off)', group: DtxPadGroup.snare, defaultMidiNote: 34, padNumber: 0),
  DtxPadZone(id: 'SnrClOff', shortLabel: 'Closed (Off)', group: DtxPadGroup.snare, defaultMidiNote: 27, padNumber: 0),

  // Tom 1 (3 zones)
  DtxPadZone(id: 'Tom1Hd', shortLabel: 'Head', group: DtxPadGroup.tom1, defaultMidiNote: 48, padNumber: 1),
  DtxPadZone(id: 'Tom1Rm1', shortLabel: 'Rim 1', group: DtxPadGroup.tom1, defaultMidiNote: 14, padNumber: 1),
  DtxPadZone(id: 'Tom1Rm2', shortLabel: 'Rim 2', group: DtxPadGroup.tom1, defaultMidiNote: 15, padNumber: 1),

  // Tom 2 (3 zones)
  DtxPadZone(id: 'Tom2Hd', shortLabel: 'Head', group: DtxPadGroup.tom2, defaultMidiNote: 47, padNumber: 2),
  DtxPadZone(id: 'Tom2Rm1', shortLabel: 'Rim 1', group: DtxPadGroup.tom2, defaultMidiNote: 18, padNumber: 2),
  DtxPadZone(id: 'Tom2Rm2', shortLabel: 'Rim 2', group: DtxPadGroup.tom2, defaultMidiNote: 19, padNumber: 2),

  // Tom 3 (3 zones)
  DtxPadZone(id: 'Tom3Hd', shortLabel: 'Head', group: DtxPadGroup.tom3, defaultMidiNote: 43, padNumber: 3),
  DtxPadZone(id: 'Tom3Rm1', shortLabel: 'Rim 1', group: DtxPadGroup.tom3, defaultMidiNote: 20, padNumber: 3),
  DtxPadZone(id: 'Tom3Rm2', shortLabel: 'Rim 2', group: DtxPadGroup.tom3, defaultMidiNote: 23, padNumber: 3),

  // Ride (3 zones)
  DtxPadZone(id: 'RideBw', shortLabel: 'Bow', group: DtxPadGroup.ride, defaultMidiNote: 51, padNumber: 4),
  DtxPadZone(id: 'RideEg', shortLabel: 'Edge', group: DtxPadGroup.ride, defaultMidiNote: 52, padNumber: 4),
  DtxPadZone(id: 'RideCp', shortLabel: 'Cup', group: DtxPadGroup.ride, defaultMidiNote: 53, padNumber: 4),

  // Crash 1 (3 zones — verified DTX700 0x16100A: Bow=59, Edge=49, Cup=55)
  DtxPadZone(id: 'Crash1Bw', shortLabel: 'Bow', group: DtxPadGroup.crash1, defaultMidiNote: 59, padNumber: 5),
  DtxPadZone(id: 'Crash1Eg', shortLabel: 'Edge', group: DtxPadGroup.crash1, defaultMidiNote: 49, padNumber: 5),
  DtxPadZone(id: 'Crash1Cp', shortLabel: 'Cup', group: DtxPadGroup.crash1, defaultMidiNote: 55, padNumber: 5),

  // Crash 2 (3 zones — verified DTX700 0x16100A: Bow=17, Edge=57, Cup=16)
  DtxPadZone(id: 'Crash2Bw', shortLabel: 'Bow', group: DtxPadGroup.crash2, defaultMidiNote: 17, padNumber: 6),
  DtxPadZone(id: 'Crash2Eg', shortLabel: 'Edge', group: DtxPadGroup.crash2, defaultMidiNote: 57, padNumber: 6),
  DtxPadZone(id: 'Crash2Cp', shortLabel: 'Cup', group: DtxPadGroup.crash2, defaultMidiNote: 16, padNumber: 6),

  // Hi-Hat (6 zones — verified DTX700 0x16100A: EgOp=78, EgCl=79, Splsh=83)
  DtxPadZone(id: 'HHBwOp', shortLabel: 'Bow Open', group: DtxPadGroup.hiHat, defaultMidiNote: 46, padNumber: 7),
  DtxPadZone(id: 'HHEgOp', shortLabel: 'Edge Open', group: DtxPadGroup.hiHat, defaultMidiNote: 78, padNumber: 7),
  DtxPadZone(id: 'HHBwCl', shortLabel: 'Bow Close', group: DtxPadGroup.hiHat, defaultMidiNote: 42, padNumber: 7),
  DtxPadZone(id: 'HHEgCl', shortLabel: 'Edge Close', group: DtxPadGroup.hiHat, defaultMidiNote: 79, padNumber: 7),
  DtxPadZone(id: 'HHFtCl', shortLabel: 'Foot Close', group: DtxPadGroup.hiHat, defaultMidiNote: 44, padNumber: 7),
  DtxPadZone(id: 'HHSplsh', shortLabel: 'Foot Splash', group: DtxPadGroup.hiHat, defaultMidiNote: 83, padNumber: 7),

  // Kick & Aux Pads (6 zones — verified live DTX700 hw:3,0,0: Pad10=26, Pad11=35/28/29, HHKick=33)
  DtxPadZone(id: 'Kick', shortLabel: 'Kick', group: DtxPadGroup.kickAux, defaultMidiNote: 36, padNumber: 8),
  DtxPadZone(id: 'Pad10', shortLabel: 'Pad 10', group: DtxPadGroup.kickAux, defaultMidiNote: 26, padNumber: 9),
  DtxPadZone(id: 'Pad11Hd', shortLabel: 'Pad 11 Head', group: DtxPadGroup.kickAux, defaultMidiNote: 35, padNumber: 10),
  DtxPadZone(id: 'Pad11Rm1', shortLabel: 'Pad 11 Rim 1', group: DtxPadGroup.kickAux, defaultMidiNote: 28, padNumber: 10),
  DtxPadZone(id: 'Pad11Rm2', shortLabel: 'Pad 11 Rim 2', group: DtxPadGroup.kickAux, defaultMidiNote: 29, padNumber: 10),
  DtxPadZone(id: 'HHKick', shortLabel: 'HH Kick', group: DtxPadGroup.kickAux, defaultMidiNote: 33, padNumber: 11),
];

/// Lookup a pad zone by its exact Yamaha DTX-700 identifier.
DtxPadZone findPadZoneById(String id) {
  return kAll36PadZones.firstWhere(
    (z) => z.id == id,
    orElse: () => kAll36PadZones.first,
  );
}

/// Standard 6-pad convenience enum retained for quick-access helpers & tests.
enum DrumPad {
  kick(
    label: 'Kick',
    subtitle: 'Bass Drum',
    midiNote: 36,
    icon: Icons.radio_button_checked,
  ),
  snare(
    label: 'Snare',
    subtitle: 'Snare Head',
    midiNote: 38,
    icon: Icons.album_outlined,
  ),
  tom(
    label: 'Tom',
    subtitle: 'High Tom',
    midiNote: 48,
    icon: Icons.adjust,
  ),
  hiHat(
    label: 'Hi-Hat',
    subtitle: 'Closed Hi-Hat',
    midiNote: 42,
    icon: Icons.hdr_weak,
  ),
  crash(
    label: 'Crash',
    subtitle: 'Crash Cymbal',
    midiNote: 49,
    icon: Icons.brightness_high_outlined,
  ),
  ride(
    label: 'Ride',
    subtitle: 'Ride Cymbal',
    midiNote: 51,
    icon: Icons.trip_origin,
  );

  const DrumPad({
    required this.label,
    required this.subtitle,
    required this.midiNote,
    required this.icon,
  });

  final String label;
  final String subtitle;
  final int midiNote;
  final IconData icon;

  int get subIndex => midiNote - kMinVoiceMidiNote;
}

/// Authentic Yamaha DTX700 `Kit -> Voice` Slider Select targets (`0..9`).
const List<String> kDtxVoiceSliderSelectOptions = <String>[
  'off',
  'Volume',
  'Tuning',
  'Decay',
  'Filter',
  'Q',
  'VarSend',
  'ChoSend',
  'RevSend',
  'Pan',
];

/// Complete per-note Voice parameters matching `Kit > Voice` on Yamaha DTX-700,
/// mapped directly to the 26-byte payload of `0x101A00`.
class DtxVoiceParams {
  const DtxVoiceParams({
    required this.voiceCategory,
    required this.voiceNumber,
    required this.tune,
    required this.volume,
    required this.pan,
    required this.attack,
    required this.decay,
    required this.release,
    required this.filter,
    required this.q,
    required this.varSend,
    required this.choSend,
    required this.revSend,
    required this.monoPoly,
    required this.altGroup,
    required this.sliderSelect,
  });

  static const DtxVoiceParams defaults = DtxVoiceParams(
    voiceCategory: 0,
    voiceNumber: 1,
    tune: 0.0,
    volume: 100,
    pan: 0,
    attack: 0,
    decay: 0,
    release: 0,
    filter: 0,
    q: 0,
    varSend: 0,
    choSend: 0,
    revSend: 40,
    monoPoly: 0,
    altGroup: 0,
    sliderSelect: 0,
  );

  final int voiceCategory; // 0..12
  final int voiceNumber; // 1..127
  final double tune; // -24.0..+24.0 semitones
  final int volume; // 0..127
  final int pan; // -64..+63
  final int attack; // -64..+63
  final int decay; // -64..+63
  final int release; // -64..+63
  final int filter; // -64..+63 (Cutoff)
  final int q; // -64..+63 (Resonance)
  final int varSend; // 0..127 (VarSend/Dry)
  final int choSend; // 0..127
  final int revSend; // 0..127
  final int monoPoly; // 0 = Poly, 1 = Mono
  final int altGroup; // 0 = off, 1..15
  final int sliderSelect; // 0..9 (kDtxVoiceSliderSelectOptions)

  DtxVoiceParams copyWith({
    int? voiceCategory,
    int? voiceNumber,
    double? tune,
    int? volume,
    int? pan,
    int? attack,
    int? decay,
    int? release,
    int? filter,
    int? q,
    int? varSend,
    int? choSend,
    int? revSend,
    int? monoPoly,
    int? altGroup,
    int? sliderSelect,
  }) {
    return DtxVoiceParams(
      voiceCategory: voiceCategory ?? this.voiceCategory,
      voiceNumber: voiceNumber ?? this.voiceNumber,
      tune: tune ?? this.tune,
      volume: volume ?? this.volume,
      pan: pan ?? this.pan,
      attack: attack ?? this.attack,
      decay: decay ?? this.decay,
      release: release ?? this.release,
      filter: filter ?? this.filter,
      q: q ?? this.q,
      varSend: varSend ?? this.varSend,
      choSend: choSend ?? this.choSend,
      revSend: revSend ?? this.revSend,
      monoPoly: monoPoly ?? this.monoPoly,
      altGroup: altGroup ?? this.altGroup,
      sliderSelect: sliderSelect ?? this.sliderSelect,
    );
  }

  String get categoryName =>
      kVoiceCategories[voiceCategory.clamp(0, kVoiceCategories.length - 1)];

  String get panLabel => pan == 0 ? 'Center' : (pan < 0 ? 'L${-pan}' : 'R$pan');

  String get tuneLabel {
    final rounded = (tune * 10).round() / 10.0;
    if (rounded.abs() < 0.05) return '0.0 st';
    return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(1)} st';
  }
}

/// Core 4-parameter subset retained for quick helpers and unit tests.
class PadParameters {
  const PadParameters({
    required this.volume,
    required this.tuningSemitones,
    required this.pan,
    required this.decay,
  });

  static const PadParameters defaults = PadParameters(
    volume: 100,
    tuningSemitones: 0.0,
    pan: 0,
    decay: 0,
  );

  final int volume;
  final double tuningSemitones;
  final int pan;
  final int decay;

  PadParameters copyWith({
    int? volume,
    double? tuningSemitones,
    int? pan,
    int? decay,
  }) {
    return PadParameters(
      volume: volume ?? this.volume,
      tuningSemitones: tuningSemitones ?? this.tuningSemitones,
      pan: pan ?? this.pan,
      decay: decay ?? this.decay,
    );
  }

  int get volumePercent => ((volume.clamp(0, 127) / 127.0) * 100).round();
  String get volumeLabel => '${volume.clamp(0, 127)} ($volumePercent%)';
  String get tuningLabel {
    final rounded = (tuningSemitones * 10).round() / 10.0;
    if (rounded.abs() < 0.05) return '0.0 st';
    return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(1)} st';
  }

  String get panLabel => pan == 0 ? 'Center' : (pan < 0 ? 'L${-pan}' : 'R$pan');
  String get decayLabel =>
      decay == 0 ? 'Normal' : (decay < 0 ? '$decay (Tight)' : '+$decay (Long)');
}

/// Format a zero-based kit index into Yamaha User Kit notation (`U01`–`U60`).
String formatKitNumber(int index) =>
    'U${(index + 1).toString().padLeft(2, '0')}';

/// Split a concatenated-SysEx kit record into decoded DTX messages.
List<DtxSysex> decodeKitRecord(Uint8List record) {
  final out = <DtxSysex>[];
  SysexSplitter(onMessage: out.add).add(record);
  return out;
}

/// Re-encode a list of DTX SysEx messages back into a raw kit record blob.
Uint8List encodeKitRecord(List<DtxSysex> messages) {
  final out = BytesBuilder(copy: false);
  for (final m in messages) {
    out.add(m.toWire());
  }
  return out.toBytes();
}

/// Decode the 12-character ASCII kit name stored in a `.kit700` kit record.
String readKitName(Uint8List record, {int fallbackIndex = 0}) {
  final messages = decodeKitRecord(record);
  for (final msg in messages) {
    if (msg.address == kKitMainAddress &&
        msg.data.length >= 14 &&
        msg.data[0] == 0x00 &&
        msg.data[1] == 0x00) {
      final chars = <int>[];
      for (var i = 2; i < 14; i++) {
        final b = msg.data[i];
        chars.add((b >= 0x20 && b <= 0x7E) ? b : 0x20);
      }
      final decoded = String.fromCharCodes(chars).trim();
      if (decoded.isNotEmpty) return decoded;
    }
  }
  return 'User Kit ${fallbackIndex + 1}';
}

/// Read Kit Volume (`0..127`) from `0x141A00` byte offset 18.
int readKitVolume(Uint8List record) {
  final messages = decodeKitRecord(record);
  for (final msg in messages) {
    if (msg.address == kKitMainAddress &&
        msg.data.length >= 20 &&
        msg.data[0] == 0x00 &&
        msg.data[1] == 0x00) {
      final vol = msg.data[18];
      if (vol > 0 && vol <= 127) return vol;
    }
  }
  return 100;
}

/// Write Kit Volume (`0..127`) into `0x141A00` byte offset 18 with checksum.
Uint8List writeKitVolume(Uint8List record, int volume) {
  final messages = decodeKitRecord(record);
  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    if (msg.address == kKitMainAddress &&
        msg.data.length >= 20 &&
        msg.data[0] == 0x00 &&
        msg.data[1] == 0x00) {
      final next = Uint8List.fromList(msg.data);
      next[18] = volume.clamp(0, 127);
      messages[i] = DtxSysex.bulkDump(msg.address, next, device: msg.device);
      return encodeKitRecord(messages);
    }
  }
  return record;
}

/// Sanitize a kit name to at most 12 printable ASCII characters.
String sanitizeKitName(String input) {
  final buf = StringBuffer();
  for (final code in input.codeUnits) {
    if (buf.length >= 12) break;
    if (code >= 0x20 && code <= 0x7E) {
      buf.writeCharCode(code);
    }
  }
  return buf.toString().trim();
}

/// Write a new 12-character ASCII kit name into a kit record, recomputing the
/// SysEx checksum automatically.
Uint8List writeKitName(Uint8List record, String newName) {
  final clean = sanitizeKitName(newName);
  final padded = clean.padRight(12, ' ');
  final messages = decodeKitRecord(record);
  var updated = false;

  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    if (msg.address == kKitMainAddress &&
        msg.data.length >= 14 &&
        msg.data[0] == 0x00 &&
        msg.data[1] == 0x00) {
      final nextData = Uint8List.fromList(msg.data);
      for (var c = 0; c < 12; c++) {
        nextData[2 + c] = padded.codeUnitAt(c) & 0x7F;
      }
      messages[i] = DtxSysex.bulkDump(
        msg.address,
        nextData,
        device: msg.device,
      );
      updated = true;
      break;
    }
  }

  if (!updated) return record;
  return encodeKitRecord(messages);
}

/// Read complete [DtxVoiceParams] for any MIDI note (`13..94`) from `0x101A00`.
DtxVoiceParams readVoiceParamsForNote(Uint8List record, int midiNote) {
  final subIndex = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
  final messages = decodeKitRecord(record);
  for (final msg in messages) {
    if (msg.address == kVoiceParamAddress &&
        msg.data.length >= 24 &&
        msg.data[0] == subIndex &&
        msg.data[1] == 0x00) {
      final rawTuning = ((msg.data[10] & 0x7F) << 7) | (msg.data[11] & 0x7F);
      final decoded = decodeDtxVoiceAddress(
        msg.data[2],
        msg.data[3],
        msg.data[4],
      );
      return DtxVoiceParams(
        voiceCategory: decoded.category,
        voiceNumber: decoded.number.clamp(
          decoded.category == kUserWaveCategoryIndex ? 1 : 0,
          maxVoiceNumberForCategory(decoded.category),
        ),
        volume: msg.data[5].clamp(0, 127),
        pan: (msg.data[6] - 64).clamp(-64, 63),
        revSend: msg.data[7].clamp(0, 127),
        choSend: msg.data[8].clamp(0, 127),
        varSend: msg.data[9].clamp(0, 127),
        tune: ((rawTuning - 2400) / 100.0).clamp(-24.0, 24.0),
        filter: (msg.data[14] - 64).clamp(-64, 63),
        q: (msg.data[15] - 64).clamp(-64, 63),
        attack: (msg.data[16] - 64).clamp(-64, 63),
        decay: (msg.data[17] - 64).clamp(-64, 63),
        release: (msg.data[18] - 64).clamp(-64, 63),
        monoPoly: msg.data[20].clamp(0, 1),
        altGroup: msg.data[21].clamp(0, 15),
        sliderSelect: msg.data[23].clamp(0, 9),
      );
    }
  }
  return defaultVoiceForMidiNote(midiNote);
}

/// Write complete [DtxVoiceParams] for any MIDI note (`13..94`) into `0x101A00`,
/// creating the note block if absent and recomputing the SysEx checksum.
Uint8List writeVoiceParamsForNote(
  Uint8List record,
  int midiNote,
  DtxVoiceParams params,
) {
  final subIndex = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
  final messages = decodeKitRecord(record);

  void applyToBuffer(Uint8List buf) {
    buf[0] = subIndex;
    buf[1] = 0x00;
    final encoded = encodeDtxVoiceAddress(
      params.voiceCategory,
      params.voiceNumber,
    );
    buf[2] = encoded.bankMsb;
    buf[3] = encoded.bankLsb;
    buf[4] = encoded.program;
    buf[5] = params.volume.clamp(0, 127);
    buf[6] = (params.pan + 64).clamp(0, 127);
    buf[7] = params.revSend.clamp(0, 127);
    buf[8] = params.choSend.clamp(0, 127);
    buf[9] = params.varSend.clamp(0, 127);
    final rawTuning = ((params.tune * 100.0).round() + 2400).clamp(0, 4800);
    buf[10] = (rawTuning >> 7) & 0x7F;
    buf[11] = rawTuning & 0x7F;
    buf[14] = (params.filter + 64).clamp(0, 127);
    buf[15] = (params.q + 64).clamp(0, 127);
    buf[16] = (params.attack + 64).clamp(0, 127);
    buf[17] = (params.decay + 64).clamp(0, 127);
    buf[18] = (params.release + 64).clamp(0, 127);
    buf[20] = params.monoPoly.clamp(0, 1);
    buf[21] = params.altGroup.clamp(0, 15);
    buf[23] = params.sliderSelect.clamp(0, 9);
  }

  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    if (msg.address == kVoiceParamAddress &&
        msg.data.length >= 24 &&
        msg.data[0] == subIndex &&
        msg.data[1] == 0x00) {
      final nextData = Uint8List.fromList(msg.data);
      applyToBuffer(nextData);
      messages[i] = DtxSysex.bulkDump(
        msg.address,
        nextData,
        device: msg.device,
      );
      return encodeKitRecord(messages);
    }
  }

  // Note block wasn't present (e.g. compact synthetic record): append it.
  final fresh = Uint8List(28);
  fresh[12] = 60;
  applyToBuffer(fresh);
  messages.add(DtxSysex.bulkDump(kVoiceParamAddress, fresh));
  return encodeKitRecord(messages);
}

/// Copy voice data from [srcNote] to [dstNote] inside a kit record (`Kit > Job > CopyPad`).
Uint8List copyVoiceNoteInRecord(Uint8List record, int srcNote, int dstNote) {
  final params = readVoiceParamsForNote(record, srcNote);
  return writeVoiceParamsForNote(record, dstNote, params);
}

/// Swap voice data between [noteA] and [noteB] (`Kit > Job > ExchgPad`).
Uint8List exchangeVoiceNotesInRecord(Uint8List record, int noteA, int noteB) {
  final a = readVoiceParamsForNote(record, noteA);
  final b = readVoiceParamsForNote(record, noteB);
  var out = writeVoiceParamsForNote(record, noteA, b);
  out = writeVoiceParamsForNote(out, noteB, a);
  return out;
}

/// Reset a single voice note back to neutral studio defaults (`Kit > Job > ClearPad`).
Uint8List clearVoiceNoteInRecord(Uint8List record, int note) {
  return writeVoiceParamsForNote(record, note, DtxVoiceParams.defaults);
}

/// Read musical parameters (Volume, Tuning, Pan, Decay) for [pad] from a kit.
PadParameters readPadParameters(Uint8List record, DrumPad pad) {
  final v = readVoiceParamsForNote(record, pad.midiNote);
  return PadParameters(
    volume: v.volume,
    tuningSemitones: v.tune,
    pan: v.pan,
    decay: v.decay,
  );
}

/// Write musical parameters for [pad] back into the kit record, recomputing
/// the SysEx checksum automatically.
Uint8List writePadParameters(
  Uint8List record,
  DrumPad pad,
  PadParameters params,
) {
  final current = readVoiceParamsForNote(record, pad.midiNote);
  return writeVoiceParamsForNote(
    record,
    pad.midiNote,
    current.copyWith(
      volume: params.volume,
      tune: params.tuningSemitones,
      pan: params.pan,
      decay: params.decay,
    ),
  );
}

/// Verify checksum integrity of every SysEx dump message inside a kit record.
({int total, int valid}) verifyKitRecord(Uint8List record) {
  final messages = decodeKitRecord(record);
  var valid = 0;
  for (final msg in messages) {
    if (msg.kind != SysexKind.dump || verifyChecksum(msg)) {
      valid++;
    }
  }
  return (total: messages.length, valid: valid);
}

/// Return sensible category-accurate default DTX700 voice parameters for any
/// MIDI note (Kick->Kick, Snare->Snare1, Tom->Tom1/Tom2, Cymbal->Cymbal,
/// Hi-Hat->Hi-Hat, Aux->LatinPerc) instead of defaulting all pads to the same sound.
DtxVoiceParams defaultVoiceForMidiNote(int midiNote) {
  final zone = kAll36PadZones
      .where((z) => z.defaultMidiNote == midiNote)
      .cast<DtxPadZone?>()
      .firstOrNull;
  if (zone == null) return DtxVoiceParams.defaults;
  final (int cat, int num) = switch (zone.group) {
    DtxPadGroup.snare => (1, zone.id == 'SnareHd' ? 13 : 14), // Snare1
    DtxPadGroup.tom1 => (3, 1), // Tom1
    DtxPadGroup.tom2 => (3, 2), // Tom1 (Mid)
    DtxPadGroup.tom3 => (4, 1), // Tom2 (Floor)
    DtxPadGroup.ride => (5, 31), // Cymbal (Ride)
    DtxPadGroup.crash1 => (5, 1), // Cymbal (Crash 1)
    DtxPadGroup.crash2 => (5, 5), // Cymbal (Crash 2)
    DtxPadGroup.hiHat => (6, zone.id.contains('Op') ? 2 : 1), // Hi-Hat
    DtxPadGroup.kickAux => zone.id == 'Kick' || zone.id == 'HHKick'
        ? (0, 1) // Kick
        : (7, 1), // LatinPerc for Pad10/Pad11
  };
  return DtxVoiceParams.defaults.copyWith(
    voiceCategory: cat,
    voiceNumber: num,
  );
}

/// Exact 8-byte hardware Layer slot inside Yamaha DTX-700 block `0x16100A`
/// (`data[2 + 144 + (zoneIndex * 4 + layerIndex) * 8]`):
///   `[0] msgType (0=Note), [1] altStep (0=Stack, 1..3=Alternate),
///    [2] midiCh (0..15, 9=Ch10), [3] midiNote (0=Off, 13..94=Active),
///    [4] gateTime, [5] minVelocity (0/1..127), [6] maxVelocity (0..127), [7] flags`
class DtxHardwareLayerSlot {
  const DtxHardwareLayerSlot({
    required this.zoneIndex,
    required this.layerIndex,
    this.messageType = 0,
    this.altStep = 0,
    this.midiChannel = 9,
    required this.midiNote,
    this.gateTime = 3,
    this.minVelocity = 1,
    this.maxVelocity = 127,
    this.flags = 0,
  });

  final int zoneIndex; // 0..35
  final int layerIndex; // 0=A, 1=B, 2=C, 3=D
  final int messageType;
  final int altStep; // 0 = Stack, >0 = Alternate step
  final int midiChannel; // 0..15 (9 = Ch 10)
  final int midiNote; // 0 = Off, 13..94 = assigned voice note in 0x101A00
  final int gateTime;
  final int minVelocity; // 1..127
  final int maxVelocity; // 1..127
  final int flags;

  bool get isEnabled =>
      midiNote >= kMinVoiceMidiNote && midiNote <= kMaxVoiceMidiNote;

  DtxHardwareLayerSlot copyWith({
    int? messageType,
    int? altStep,
    int? midiChannel,
    int? midiNote,
    int? gateTime,
    int? minVelocity,
    int? maxVelocity,
    int? flags,
  }) {
    return DtxHardwareLayerSlot(
      zoneIndex: zoneIndex,
      layerIndex: layerIndex,
      messageType: messageType ?? this.messageType,
      altStep: altStep ?? this.altStep,
      midiChannel: midiChannel ?? this.midiChannel,
      midiNote: midiNote ?? this.midiNote,
      gateTime: gateTime ?? this.gateTime,
      minVelocity: (minVelocity ?? this.minVelocity).clamp(1, 127),
      maxVelocity: (maxVelocity ?? this.maxVelocity).clamp(1, 127),
      flags: flags ?? this.flags,
    );
  }
}

/// Read the 4 hardware Layer slots (A, B, C, D) for pad zone [zoneIndex] (`0..35`)
/// directly from Yamaha DTX-700 SysEx block `0x16100A` (verified against `FACTORY.kit700`).
List<DtxHardwareLayerSlot> readZoneLayerSlots(Uint8List record, int zoneIndex) {
  final z = zoneIndex.clamp(0, kAll36PadZones.length - 1);
  final defaultNote = kAll36PadZones[z].defaultMidiNote;
  final messages = decodeKitRecord(record);
  for (final msg in messages) {
    // Wire payload after `0A 10 16`: `data[0..1]` is sub-address `00 00`,
    // followed by 144-byte zone index table, then 36 * 4 * 8 = 1152 bytes.
    if (msg.address == kLayerMapAddress && msg.data.length >= 2 + 144 + 1152) {
      final out = <DtxHardwareLayerSlot>[];
      for (var l = 0; l < 4; l++) {
        final off = 2 + 144 + (z * 4 + l) * 8;
        final note = msg.data[off + 3];
        final rawLo = msg.data[off + 5];
        final rawHi = msg.data[off + 6];
        final minVel = rawLo == 0 ? 1 : rawLo.clamp(1, 127);
        final maxVel = rawHi == 0 ? 127 : rawHi.clamp(minVel, 127);
        out.add(
          DtxHardwareLayerSlot(
            zoneIndex: z,
            layerIndex: l,
            messageType: msg.data[off],
            altStep: msg.data[off + 1],
            midiChannel: msg.data[off + 2].clamp(0, 15),
            midiNote: note,
            gateTime: msg.data[off + 4],
            minVelocity: minVel,
            maxVelocity: maxVel,
            flags: msg.data[off + 7],
          ),
        );
      }
      return out;
    }
  }

  // Fallback for synthetic compact records without a 0x16100A block.
  return List<DtxHardwareLayerSlot>.generate(
    4,
    (l) => DtxHardwareLayerSlot(
      zoneIndex: z,
      layerIndex: l,
      midiNote: l == 0 ? defaultNote : 0,
    ),
  );
}

/// Write one hardware Layer slot (A, B, C, or D) for pad zone [zoneIndex] into
/// Yamaha DTX-700 SysEx block `0x16100A` (creating the block if absent) and
/// recomputing the SysEx checksum.
Uint8List writeZoneLayerSlot(
  Uint8List record,
  int zoneIndex,
  int layerIndex,
  DtxHardwareLayerSlot slot,
) {
  final z = zoneIndex.clamp(0, kAll36PadZones.length - 1);
  final l = layerIndex.clamp(0, 3);
  final messages = decodeKitRecord(record);

  void writeEntry(Uint8List data) {
    final off = 2 + 144 + (z * 4 + l) * 8;
    data[off] = slot.messageType & 0x7F;
    data[off + 1] = slot.altStep & 0x7F;
    data[off + 2] = slot.midiChannel.clamp(0, 15);
    data[off + 3] = slot.midiNote.clamp(0, 127);
    data[off + 4] = slot.gateTime.clamp(0, 127);
    data[off + 5] = slot.minVelocity <= 1 ? 0 : slot.minVelocity.clamp(1, 127);
    data[off + 6] = slot.maxVelocity.clamp(1, 127);
    data[off + 7] = slot.flags & 0x7F;
  }

  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    if (msg.address == kLayerMapAddress && msg.data.length >= 2 + 144 + 1152) {
      final next = Uint8List.fromList(msg.data);
      writeEntry(next);
      messages[i] = DtxSysex.bulkDump(msg.address, next, device: msg.device);
      return encodeKitRecord(messages);
    }
  }

  // Create a fresh valid 0x16100A block mirroring FACTORY.kit700 structure.
  final fresh = Uint8List(2 + 144 + 1152);
  for (var zi = 0; zi < kAll36PadZones.length; zi++) {
    final hdr = 2 + zi * 4;
    final startIdx = zi * 4;
    fresh[hdr] = (startIdx >> 7) & 0x7F;
    fresh[hdr + 1] = startIdx & 0x7F;
    fresh[hdr + 2] = 0x00;
    fresh[hdr + 3] = 0x04;
    for (var li = 0; li < 4; li++) {
      final off = 2 + 144 + (zi * 4 + li) * 8;
      fresh[off + 2] = 0x09; // Ch 10
      fresh[off + 3] = li == 0 ? kAll36PadZones[zi].defaultMidiNote : 0x00;
      fresh[off + 4] = 0x03;
      fresh[off + 6] = 0x7F;
    }
  }
  writeEntry(fresh);
  messages.add(DtxSysex.bulkDump(kLayerMapAddress, fresh));
  return encodeKitRecord(messages);
}

/// Build a valid kit record containing the main kit header and all 36 pad zones.
Uint8List buildDefaultKitRecord({String name = 'User Kit'}) {
  final padded = sanitizeKitName(name).padRight(12, ' ');
  final mainData = Uint8List(28);
  for (var i = 0; i < 12; i++) {
    mainData[2 + i] = padded.codeUnitAt(i);
  }
  mainData[18] = 110; // kit volume
  final messages = <DtxSysex>[
    DtxSysex.bulkDump(kKitMainAddress, mainData),
  ];

  final seenSubs = <int>{};
  for (final zone in kAll36PadZones) {
    if (!seenSubs.add(zone.subIndex)) continue;
    final defVoice = defaultVoiceForMidiNote(zone.defaultMidiNote);
    final voiceData = Uint8List(28);
    voiceData[0] = zone.subIndex;
    voiceData[1] = 0x00;
    voiceData[2] = 124; // preset bank
    voiceData[3] = defVoice.voiceCategory;
    voiceData[4] = defVoice.voiceNumber;
    voiceData[5] = 100; // volume
    voiceData[6] = 64; // center pan
    voiceData[7] = 40; // reverb send
    voiceData[10] = (2400 >> 7) & 0x7F; // 0.0 st tuning
    voiceData[11] = 2400 & 0x7F;
    voiceData[12] = 60;
    for (var k = 14; k <= 18; k++) {
      voiceData[k] = 64; // filter, Q, attack, decay, release = 0
    }
    messages.add(DtxSysex.bulkDump(kVoiceParamAddress, voiceData));
  }

  return encodeKitRecord(messages);
}
