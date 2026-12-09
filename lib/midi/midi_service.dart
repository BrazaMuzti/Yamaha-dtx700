// Hardware USB-MIDI service for Yamaha DTX-700
// (Linux ALSA Sequencer [qpwgraph/PipeWire] + ALSA RawMIDI + Android USB MIDI).
//
// Platform channels:
//   - MethodChannel('dtx700_studio/midi')   : listPorts, connectIn, disconnectIn,
//                                             connectOut, disconnectOut, connect,
//                                             disconnect, send
//   - EventChannel('dtx700_studio/midi_rx') : incoming raw MIDI / SysEx bytes
//
// Features:
//   - Independent MIDI IN and MIDI OUT port selection
//   - Real-time TX / RX activity counters for header LEDs
//   - Live MIDI Note-On / Note-Off triggering (Horizontal Velocity Trigger)
//   - Universal Yamaha DTX-700 SysEx Parameter Change (F0 43 1n 7F 16 ...)
//   - Full 60-kit Receive & Transmit via SysEx Bulk Dump Request

import 'dart:async';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../kit_model.dart';

/// Official Yamaha DTX700 kit bank counts:
/// - 50 Factory Preset Kits (`P001`–`P050`, Bank MSB=125, LSB=0, PC=0..49)
/// - 10 Internal User Kits (`U01`–`U10`, module indices 51–60, Bank MSB=125, LSB=1, PC=0..9)
const int kDtxPresetKitCount = 50;
const int kDtxUserKitCount = 10;

/// Identifies which core pad parameter changed during live slider editing.
enum PadParamKind {
  volume,
  tuning,
  pan,
  decay,
}

/// A discovered hardware or virtual MIDI port (ALSA Sequencer, RawMIDI, or Android).
class MidiPort {
  const MidiPort({
    required this.id,
    required this.name,
    this.backend = 'MIDI',
    this.canInput = true,
    this.canOutput = true,
  });

  factory MidiPort.fromMap(Map<Object?, Object?> map) {
    return MidiPort(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? 'MIDI Port').toString(),
      backend: (map['backend'] ?? 'MIDI').toString(),
      canInput: map['canInput'] != false,
      canOutput: map['canOutput'] != false,
    );
  }

  final String id;
  final String name;
  final String backend;
  final bool canInput;
  final bool canOutput;

  bool get isAlsaSeq => id.startsWith('seq:');
  bool get isRawMidi => id.startsWith('hw:');
  bool get isAndroidUsbRaw => id.startsWith('usbraw:');
  bool get isWinMm => id.startsWith('winmm:');

  /// Friendly dropdown label, e.g. `YAMAHA DTX700 MIDI 1 (hw:3,0,0)`,
  /// `YAMAHA DTX700 MIDI 1 [Seq 28:0]`, `YAMAHA DTX700 [USB OTG Raw]`,
  /// or `YAMAHA DTX700-1 [WinMM]`.
  String get displayName {
    if (isRawMidi) return '$name ($id)';
    if (isAlsaSeq) return '$name [Seq ${id.substring(4)}]';
    if (isAndroidUsbRaw) return name;
    if (isWinMm) return '$name [WinMM]';
    return '$name ($id)';
  }

  /// True if this port looks like a Yamaha DTX700 USB-MIDI interface.
  bool get isYamahaDtx {
    final upper = name.toUpperCase();
    return upper.contains('DTX700') || upper.contains('YAMAHA');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MidiPort && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Low-level transport abstraction implemented by Linux ALSA Sequencer/RawMIDI
/// and Android MidiManager platform channels (mockable in tests).
abstract class MidiTransport {
  Future<List<MidiPort>> listPorts();
  Future<void> connect(MidiPort port);
  Future<void> disconnect();
  Future<void> connectIn(MidiPort port) => connect(port);
  Future<void> disconnectIn() => disconnect();
  Future<void> connectOut(MidiPort port) => connect(port);
  Future<void> disconnectOut() => disconnect();
  Future<void> send(Uint8List bytes);
  Stream<Uint8List> get incomingBytes;
}

/// Default transport backed by native Linux ALSA Sequencer + RawMIDI and Android.
class PlatformMidiTransport implements MidiTransport {
  static const MethodChannel _method = MethodChannel('dtx700_studio/midi');
  static const EventChannel _events = EventChannel('dtx700_studio/midi_rx');

  Stream<Uint8List>? _rxStream;

  @override
  Future<List<MidiPort>> listPorts() async {
    try {
      final raw = await _method.invokeMethod<List<Object?>>('listPorts');
      if (raw == null) return <MidiPort>[];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(MidiPort.fromMap)
          .where((p) => p.id.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return <MidiPort>[];
    } on PlatformException {
      return <MidiPort>[];
    }
  }

  @override
  Future<void> connect(MidiPort port) async {
    await _method.invokeMethod<void>('connect', <String, Object>{'id': port.id});
  }

  @override
  Future<void> disconnect() async {
    try {
      await _method.invokeMethod<void>('disconnect');
    } on MissingPluginException {
      // Ignore on unsupported platforms / headless tests.
    } on PlatformException {
      // Ignore gracefully when USB/MIDI is unavailable or already detached.
    }
  }

  @override
  Future<void> connectIn(MidiPort port) async {
    await _method
        .invokeMethod<void>('connectIn', <String, Object>{'id': port.id});
  }

  @override
  Future<void> disconnectIn() async {
    try {
      await _method.invokeMethod<void>('disconnectIn');
    } on MissingPluginException {
      // Ignore on unsupported platforms / headless tests.
    } on PlatformException {
      // Ignore gracefully when USB/MIDI is unavailable or already detached.
    }
  }

  @override
  Future<void> connectOut(MidiPort port) async {
    await _method
        .invokeMethod<void>('connectOut', <String, Object>{'id': port.id});
  }

  @override
  Future<void> disconnectOut() async {
    try {
      await _method.invokeMethod<void>('disconnectOut');
    } on MissingPluginException {
      // Ignore on unsupported platforms / headless tests.
    } on PlatformException {
      // Ignore gracefully when USB/MIDI is unavailable or already detached.
    }
  }

  @override
  Future<void> send(Uint8List bytes) async {
    await _method.invokeMethod<void>('send', <String, Object>{'bytes': bytes});
  }

  @override
  Stream<Uint8List> get incomingBytes {
    _rxStream ??= _events
        .receiveBroadcastStream()
        .where((event) => event is Uint8List)
        .cast<Uint8List>()
        .handleError((Object _) {});
    return _rxStream!;
  }
}

// ---------------------------------------------------------------------------
// Yamaha DTX-700 Hardware Wire Message Builders
// ---------------------------------------------------------------------------

/// Build a Yamaha DTX-700 Bulk Dump Request in big-endian `%A3` wire order:
/// `F0 43 2n 7F 16 <addr_hi> <addr_mid> <addr_lo> F7`.
Uint8List buildHardwareBulkRequest(int address, {int device = 0}) {
  return Uint8List.fromList(<int>[
    kSysexStart,
    kYamahaId,
    0x20 | (device & 0x0F),
    kDtxGroupId,
    kDtxModelId,
    (address >> 16) & 0x7F,
    (address >> 8) & 0x7F,
    address & 0x7F,
    kSysexEnd,
  ]);
}

/// Build a universal Yamaha DTX-700 Parameter Change SysEx message:
/// `F0 43 1n 7F 16 <addr_hi> <addr_mid> <addr_lo> <data...> F7`.
Uint8List buildDtxParamChangeSysex(
  int addrHi,
  int addrMid,
  int addrLo,
  List<int> data, {
  int device = 0,
}) {
  return Uint8List.fromList(<int>[
    kSysexStart,
    kYamahaId,
    0x10 | (device & 0x0F),
    kDtxGroupId,
    kDtxModelId,
    addrHi & 0x7F,
    addrMid & 0x7F,
    addrLo & 0x7F,
    for (final b in data) b & 0x7F,
    kSysexEnd,
  ]);
}

/// Build Yamaha DTX Extended Trigger Input Source / Layer SysEx message:
/// `F0 43 1n 7F 1C 02 <addr_hi> <addr_mid> <addr_lo> <data...> F7`.
Uint8List buildDtxExtendedLayerSysex(
  int addrHi,
  int addrMid,
  int addrLo,
  List<int> data, {
  int device = 0,
}) {
  return Uint8List.fromList(<int>[
    kSysexStart,
    kYamahaId,
    0x10 | (device & 0x0F),
    kDtxGroupId,
    0x1C,
    0x02,
    addrHi & 0x7F,
    addrMid & 0x7F,
    addrLo & 0x7F,
    for (final b in data) b & 0x7F,
    kSysexEnd,
  ]);
}

/// Build Yamaha DTX-700 Kit Store SysEx command to persist the current Edit
/// Buffer permanently into User Kit slot `0..59` (`U01`–`U60`).
Uint8List buildDtxKitStoreSysex(int userSlotIndex, {int device = 0}) {
  final slot = userSlotIndex.clamp(0, 59) & 0x7F;
  return buildDtxParamChangeSysex(
    0x14,
    0x00,
    0x7E,
    <int>[0x01, slot],
    device: device,
  );
}

/// Official Yamaha DTX-700 Reverb Effect Type 2-byte `(MSB, LSB)` codes
/// verified from `DTX700.dll` `[REVERB_TYPES]` & `dtx700_en_dl_a0.pdf` p.12.
const Map<String, (int, int)> kDtxReverbTypeBytes = <String, (int, int)>{
  'No Effect': (0x00, 0x00),
  'R3 Hall': (0x01, 0x01),
  'SPX Hall': (0x01, 0x02),
  'R3 Room': (0x01, 0x11),
  'SPX Room': (0x01, 0x12),
  'R3 Plate': (0x01, 0x20),
  'R3Plate': (0x01, 0x20),
  'SPX Stage': (0x01, 0x30),
};

/// Official Yamaha DTX-700 Chorus Effect Type 2-byte `(MSB, LSB)` codes
/// verified from `DTX700.dll` `[CHORUS_TYPES]` & `dtx700_en_dl_a0.pdf` p.12.
const Map<String, (int, int)> kDtxChorusTypeBytes = <String, (int, int)>{
  'No Effect': (0x00, 0x00),
  'G Chorus': (0x03, 0x00),
  '2 Modulator': (0x03, 0x10),
  'SPX Chorus': (0x03, 0x20),
  'Symphonic': (0x03, 0x30),
  'SPX Flanger': (0x04, 0x40),
  'TempoFlanger': (0x04, 0x20),
  'Tempo Flanger': (0x04, 0x20),
};

/// Official Yamaha DTX-700 Variation Effect Type 2-byte `(MSB, LSB)` codes
/// verified from `DTX700.dll` `[VAR_TYPES]` (all 43 types) & `dtx700_en_dl_a0.pdf` p.11.
const Map<String, (int, int)> kDtxVariationTypeBytes = <String, (int, int)>{
  'No Effect': (0x00, 0x00),
  'Compressor': (0x08, 0x10),
  'MltBndComp': (0x08, 0x20),
  '3 Band EQ': (0x0D, 0x70),
  'Vintage EQ': (0x0D, 0x00),
  'Enhancer': (0x0D, 0x10),
  'SPX Flanger': (0x04, 0x40),
  'TempoFlanger': (0x04, 0x20),
  'PhaserMono': (0x05, 0x00),
  'PhaserStereo': (0x05, 0x10),
  'TempoPhaser': (0x05, 0x20),
  'AmpSim 1': (0x07, 0x00),
  'AmpSim 2': (0x07, 0x10),
  'CompDist': (0x07, 0x20),
  'CompDistDly': (0x07, 0x30),
  'AutoWah': (0x0A, 0x00),
  'TouchWah': (0x0A, 0x10),
  'TouchWahDist': (0x0A, 0x30),
  'SPX Hall': (0x01, 0x02),
  'SPX Room': (0x01, 0x12),
  'SPX Stage': (0x01, 0x30),
  'R3 Hall': (0x01, 0x01),
  'R3 Room': (0x01, 0x11),
  'R3 Plate': (0x01, 0x20),
  'EarlyRef': (0x0D, 0x50),
  'GateReverb': (0x0D, 0x52),
  'ReverseGate': (0x0D, 0x51),
  'G Chorus': (0x03, 0x00),
  '2 Modulator': (0x03, 0x10),
  'SPX Chorus': (0x03, 0x20),
  'Symphonic': (0x03, 0x30),
  'Ensemble': (0x03, 0x40),
  'AutoPan': (0x06, 0x00),
  'Tremolo': (0x06, 0x10),
  'RotarySp': (0x06, 0x20),
  'CrossDelay': (0x02, 0x00),
  'TempoCrosDly': (0x02, 0x10),
  'TempoDlyMono': (0x02, 0x20),
  'TempoDlySt': (0x02, 0x28),
  'Delay LR': (0x02, 0x40),
  'Delay LCR': (0x02, 0x50),
  'Delay LR St': (0x02, 0x48),
  'Isolator': (0x0C, 0x40),
  'Telephone': (0x0D, 0x71),
  'Talking Mod': (0x0D, 0x20),
  'TalkingMod': (0x0D, 0x20),
  'PitchChange': (0x0D, 0x40),
};

/// Build Yamaha DTX-700 Effect Type Parameter Change SysEx (`0x14 <blockMid> 0x00 <msb> <lsb>`):
///   - `blockMid = 0x20` -> Reverb Block
///   - `blockMid = 0x30` -> Chorus Block
///   - `blockMid = 0x40` -> Variation Block
Uint8List buildDtxEffectTypeSysex({
  required int blockMid,
  required int typeMsb,
  required int typeLsb,
  int device = 0,
}) {
  return buildDtxParamChangeSysex(
    0x14,
    blockMid & 0x7F,
    0x00,
    <int>[typeMsb & 0x7F, typeLsb & 0x7F],
    device: device,
  );
}

/// Build Yamaha DTX-700 Effect Parameter Change SysEx using the exact
/// `DTX::getIndexedAddress` layout (`AL = 0x02 + paramIndex * 2`, 2-byte MSB/LSB).
Uint8List buildDtxEffectParamSysex({
  required int blockMid,
  required int paramIndex,
  required int value,
  int device = 0,
}) {
  final addrLo = (0x02 + (paramIndex.clamp(0, 15) * 2)) & 0x7F;
  final v = value.clamp(0, 16383);
  return buildDtxParamChangeSysex(
    0x14,
    blockMid & 0x7F,
    addrLo,
    <int>[(v >> 7) & 0x7F, v & 0x7F],
    device: device,
  );
}

/// Build Yamaha DTX-700 Voice Assign SysEx messages for a specific MIDI note
/// and Layer (`0=A, 1=B, 2=C, 3=D`). Uses exact verified DTX700 bank encoding:
///   - `0..12` (`Kick..EFX`): Bank MSB `0x7C` (124), Bank LSB `0..12`, Num `0..127`
///   - `13` (`Mldy`)        : Bank MSB `0x00` (0),   Bank LSB `0x00`,  Num `0..127`
///   - `14` (`Wave 1..500`) : Bank MSB `0x78` (120), Bank LSB `(n-1)>>7` (0..3), Num `(n-1)&0x7F`
List<Uint8List> buildVoiceAssignSysexMessages({
  required int midiNote,
  required int layerIndex,
  required int voiceCategory,
  required int voiceNumber,
  int device = 0,
}) {
  final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
  final layer = layerIndex.clamp(0, 3);
  final encoded = encodeDtxVoiceAddress(voiceCategory, voiceNumber);

  if (layer == 0) {
    // Hardware-verified on live Yamaha DTX700 (`hw:3,0,0`):
    // `10 <subIndex> 00/01/02` MUST be transmitted as 3 separate 1-byte
    // Parameter Change messages (multi-byte write at AL=00 is ignored by firmware!):
    //   AL=0x00: Bank MSB (`0x7C` Drum, `0x00` Mldy, `0x78` Wave)
    //   AL=0x01: Bank LSB (`0..12` Drum, `0x00` Mldy, `0..3` Wave Bank)
    //   AL=0x02: Program  (`0..127`)
    return <Uint8List>[
      buildDtxParamChangeSysex(
        0x10,
        sub,
        0x00,
        <int>[encoded.bankMsb],
        device: device,
      ),
      buildDtxParamChangeSysex(
        0x10,
        sub,
        0x01,
        <int>[encoded.bankLsb],
        device: device,
      ),
      buildDtxParamChangeSysex(
        0x10,
        sub,
        0x02,
        <int>[encoded.program],
        device: device,
      ),
    ];
  }

  // Layers B, C, D use Trigger Input Source / Layer addressing (never colliding
  // with Master EQ `0x00 0x02`), emitting both DTX700 native (`0x16`) and
  // Yamaha DTX extended layer SysEx (`7F 1C 02`).
  final layerSub = ((sub & 0x1F) | ((layer & 0x03) << 5)) & 0x7F;
  return <Uint8List>[
    buildDtxParamChangeSysex(
      0x16,
      layerSub,
      0x00,
      <int>[encoded.bankMsb, encoded.bankLsb, encoded.program],
      device: device,
    ),
    buildDtxExtendedLayerSysex(
      0x31,
      sub,
      (layer * 0x20) & 0x7F,
      <int>[encoded.bankMsb, encoded.bankLsb, encoded.program],
      device: device,
    ),
  ];
}

/// Build Yamaha DTX-700 Master EQ / Phones EQ 5-Band Parametric SysEx message
/// verified directly on live Yamaha DTX700 hardware (`hw:3,0,0`):
///   - Master EQ (`00 20 00..13`): 5 bands x 4 bytes (`0=Gain, 1=Freq, 2=Q, 3=Shape`)
///   - Phones EQ (`00 21 00..13`): 5 bands x 4 bytes (`0=Gain, 1=Freq, 2=Q, 3=Shape`)
/// Strictly SysEx — NEVER sends general MIDI CC messages!
Uint8List buildSystemEqParamSysex({
  required bool isPhonesEq,
  required int bandIndex,
  required int paramOffset, // 0=Gain, 1=Freq, 2=Q, 3=Shape
  required int value,
  int device = 0,
}) {
  final addrMid = isPhonesEq ? 0x21 : 0x20;
  final addrLo = ((bandIndex.clamp(0, 4) * 4) + paramOffset.clamp(0, 3)) & 0x7F;
  return buildDtxParamChangeSysex(
    0x00,
    addrMid,
    addrLo,
    <int>[value.clamp(0, 127)],
    device: device,
  );
}

/// Build Yamaha DTX-700 Kit 4-Band Master EQ SysEx (`0x14 0x50 <band*4+offset>`)
/// verified byte-for-byte from `FACTORY.kit700` `0x141000` (`50 00` block):
///   `0 = Gain (val+64)`, `1 = Freq Index`, `2 = Q Index`, `3 = Shape (0=Shelf, 1=Peak)`.
Uint8List buildKitEqParamSysex({
  required int bandIndex, // 0=Low, 1=LowMid, 2=HighMid, 3=High
  required int paramOffset, // 0=Gain, 1=Freq, 2=Q, 3=Shape
  required int value,
  int device = 0,
}) {
  final addrLo = ((bandIndex.clamp(0, 3) * 4) + paramOffset.clamp(0, 3)) & 0x7F;
  return buildDtxParamChangeSysex(
    0x14,
    0x50,
    addrLo,
    <int>[value.clamp(0, 127)],
    device: device,
  );
}

/// Build Yamaha DTX-700 Master EQ Switch SysEx (`0x00 0x20 0x7F` + `0x14 0x50 0x7F`
/// + `0x00 0x04 0x05`) to ensure hardware Master EQ is active whenever edited.
/// Strictly SysEx — NEVER sends general MIDI CC messages!
List<Uint8List> buildMasterEqSwitchSysex({
  required bool enabled,
  int device = 0,
}) {
  final v = enabled ? 1 : 0;
  return <Uint8List>[
    buildDtxParamChangeSysex(0x00, 0x20, 0x7F, <int>[v], device: device),
    buildDtxParamChangeSysex(0x14, 0x50, 0x7F, <int>[v], device: device),
    buildDtxParamChangeSysex(0x00, 0x04, 0x05, <int>[v], device: device),
  ];
}

/// Build a real-time Yamaha DTX-700 Parameter Change SysEx for a drum pad.
Uint8List buildPadParamChangeSysex(
  DrumPad pad,
  PadParamKind kind,
  PadParameters params, {
  int device = 0,
}) {
  final List<int> payload;
  final int paramOffset;
  switch (kind) {
    case PadParamKind.volume:
      paramOffset = 0x03;
      payload = <int>[params.volume.clamp(0, 127) & 0x7F];
    case PadParamKind.pan:
      paramOffset = 0x04;
      payload = <int>[(params.pan + 64).clamp(0, 127) & 0x7F];
    case PadParamKind.tuning:
      paramOffset = 0x08;
      final raw =
          ((params.tuningSemitones * 100.0).round() + 2400).clamp(0, 4800);
      payload = <int>[(raw >> 7) & 0x7F, raw & 0x7F];
    case PadParamKind.decay:
      paramOffset = 0x0F;
      payload = <int>[(params.decay + 64).clamp(0, 127) & 0x7F];
  }
  return buildDtxParamChangeSysex(
    0x10,
    pad.subIndex,
    paramOffset,
    payload,
    device: device,
  );
}

/// Build MIDI Note-On message (`0x90 | ch, note, velocity`).
Uint8List buildNoteOnMidi(int midiNote, int velocity, {int channel = 9}) {
  return Uint8List.fromList(<int>[
    0x90 | (channel & 0x0F),
    midiNote.clamp(0, 127),
    velocity.clamp(1, 127),
  ]);
}

/// Build MIDI Note-Off message (`0x80 | ch, note, 0`).
Uint8List buildNoteOffMidi(int midiNote, {int channel = 9}) {
  return Uint8List.fromList(<int>[
    0x80 | (channel & 0x0F),
    midiNote.clamp(0, 127),
    0x00,
  ]);
}

/// Build MIDI Bank Select + Program Change messages to select a Preset Kit
/// (`presetNumber` 1..50 -> P001..P050, hardware Kit 01–50) on Yamaha DTX-700
/// MIDI Channel 10 (`0x09`) using linear 60-kit addressing:
/// `CC#0 (MSB) = 125 (0x7D)`, `CC#32 (LSB) = 1 (0x01)`, `Program Change = 0..49`.
List<Uint8List> buildPresetKitSelectMidi(int presetNumber, {int channel = 9}) {
  final ch = channel & 0x0F;
  final program = (presetNumber - 1).clamp(0, kDtxPresetKitCount - 1) & 0x7F;
  return <Uint8List>[
    Uint8List.fromList(<int>[0xB0 | ch, 0x00, 125]), // CC#0 MSB = 125 (0x7D)
    Uint8List.fromList(<int>[0xB0 | ch, 0x20, 0x01]), // CC#32 LSB = 1 (DTX700 linear 60-kit bank)
    Uint8List.fromList(<int>[0xC0 | ch, program]),
  ];
}

/// Build MIDI Bank Select + Program Change messages to select a User Kit
/// (`kitIndex` 0..9 -> U01..U10, hardware Kit 51–60) on Yamaha DTX-700
/// MIDI Channel 10 (`0x09`) using linear 60-kit addressing:
/// `CC#0 (MSB) = 125 (0x7D)`, `CC#32 (LSB) = 1 (0x01)`, `Program Change = 50..59`.
List<Uint8List> buildUserKitSelectMidi(int kitIndex, {int channel = 9}) {
  final ch = channel & 0x0F;
  final program =
      (kDtxPresetKitCount + kitIndex.clamp(0, kDtxUserKitCount - 1)) & 0x7F;
  return <Uint8List>[
    Uint8List.fromList(<int>[0xB0 | ch, 0x00, 125]), // CC#0 MSB = 125 (0x7D)
    Uint8List.fromList(<int>[0xB0 | ch, 0x20, 0x01]), // CC#32 LSB = 1 (DTX700 linear 60-kit bank)
    Uint8List.fromList(<int>[0xC0 | ch, program]),
  ];
}

/// Split a `.kit700` kit record into individual SysEx frames patched with the
/// selected MIDI [device] id (`0..15`).
List<Uint8List> extractKitSysexFrames(Uint8List record, {int device = 0}) {
  final frames = <Uint8List>[];
  final devByte = device & 0x0F;
  var i = 0;
  while (i < record.length) {
    if (record[i] != kSysexStart) {
      i++;
      continue;
    }
    var j = i + 1;
    while (j < record.length && record[j] != kSysexEnd) {
      j++;
    }
    if (j >= record.length) break;
    final frame = Uint8List.fromList(record.sublist(i, j + 1));
    if (frame.length >= 11 &&
        frame[1] == kYamahaId &&
        frame[3] == kDtxGroupId &&
        frame[4] == kDtxModelId) {
      frame[2] = (frame[2] & 0xF0) | devByte;
    }
    frames.add(frame);
    i = j + 1;
  }
  return frames;
}

/// Direction of a logged MIDI packet in the real-time MIDI Monitor.
enum MidiMonitorDirection { tx, rx }

/// One logged MIDI / SysEx packet with raw hex & human-readable translation.
class MidiMonitorEntry {
  const MidiMonitorEntry({
    required this.timestamp,
    required this.direction,
    required this.bytes,
    required this.decodedSummary,
    required this.isSysex,
  });

  final DateTime timestamp;
  final MidiMonitorDirection direction;
  final Uint8List bytes;
  final String decodedSummary;
  final bool isSysex;

  String get hexString {
    final limit = bytes.length > 32 ? 32 : bytes.length;
    final hex = bytes
        .take(limit)
        .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
        .join(' ');
    return bytes.length > 32 ? '$hex ... (${bytes.length} B)' : hex;
  }

  String get fullHexString => bytes
      .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
      .join(' ');
}

/// Human-readable decoder for Yamaha DTX-700 MIDI & SysEx packets used by the
/// MIDI Monitor & SysEx Inspector.
String describeMidiPacket(Uint8List bytes) {
  if (bytes.isEmpty) return 'Empty packet';
  final b0 = bytes[0];
  if (b0 == kSysexStart) {
    // Universal Identity Request / Reply
    if (bytes.length >= 6 &&
        bytes[1] == 0x7E &&
        bytes[3] == 0x06 &&
        bytes[4] == 0x01) {
      return 'Identity Request (Handshake F0 7E 7F 06 01 F7)';
    }
    if (bytes.length >= 10 &&
        bytes[1] == 0x7E &&
        bytes[3] == 0x06 &&
        bytes[4] == 0x02) {
      final isYamaha = bytes[5] == 0x43;
      return isYamaha
          ? 'Identity Reply: Yamaha DTX700 Verified'
          : 'Universal Identity Reply';
    }
    // Yamaha DTX-700 Native SysEx (7F 16)
    if (bytes.length >= 9 &&
        bytes[1] == kYamahaId &&
        bytes[3] == kDtxGroupId &&
        bytes[4] == kDtxModelId) {
      final hiNib = bytes[2] & 0xF0;
      final ah = bytes[5];
      final am = bytes[6];
      final al = bytes[7];
      if (hiNib == 0x20) {
        return 'Bulk Request @ 0x${ah.toRadixString(16).padLeft(2, '0')}${am.toRadixString(16).padLeft(2, '0')}${al.toRadixString(16).padLeft(2, '0')}';
      }
      if (hiNib == 0x00) {
        return 'Bulk Dump (${bytes.length} bytes)';
      }
      if (hiNib == 0x10) {
        if (ah == 0x00 && am == 0x20) {
          return 'Master EQ 5-Band SysEx (offset 0x${al.toRadixString(16)})';
        }
        if (ah == 0x00 && am == 0x21) {
          return 'Phones EQ 5-Band SysEx (offset 0x${al.toRadixString(16)})';
        }
        if (ah == 0x05) {
          return 'Click / Metronome SysEx (0x${am.toRadixString(16)}:0x${al.toRadixString(16)})';
        }
        if (ah == 0x10) {
          final note = am + kMinVoiceMidiNote;
          final pName = switch (al) {
            0x00 => 'Voice Bank+Cat+Num',
            0x01 => 'Voice Category',
            0x02 => 'Voice Number',
            0x03 => 'Volume',
            0x04 => 'Pan',
            0x05 => 'RevSend',
            0x06 => 'ChoSend',
            0x07 => 'VarSend',
            0x08 => 'Tuning',
            0x0F => 'Decay',
            0x14 => 'Muffling',
            _ => 'Voice Param 0x${al.toRadixString(16)}',
          };
          return 'Voice ${formatMidiNoteName(note)} → $pName';
        }
        if (ah == 0x14 && am == 0x00 && al == 0x7E) {
          final slot = bytes.length > 9 ? formatKitNumber(bytes[9]) : '';
          return 'Kit Store → $slot';
        }
        if (ah == 0x16) {
          return 'Layer A–D Slot SysEx (sub 0x${am.toRadixString(16)}, off 0x${al.toRadixString(16)})';
        }
        return 'DTX700 ParamChange 0x${ah.toRadixString(16).padLeft(2, '0')}:${am.toRadixString(16).padLeft(2, '0')}:${al.toRadixString(16).padLeft(2, '0')}';
      }
    }
    if (bytes.length >= 10 &&
        bytes[1] == kYamahaId &&
        bytes[3] == kDtxGroupId &&
        bytes[4] == 0x1C &&
        bytes[5] == 0x02) {
      return 'Yamaha DTX Layer SysEx (7F 1C 02)';
    }
    return 'SysEx (${bytes.length} bytes)';
  }

  final type = b0 & 0xF0;
  final ch = (b0 & 0x0F) + 1;
  if (type == 0x90 && bytes.length >= 3) {
    return bytes[2] == 0
        ? 'Ch$ch Note-Off ${formatMidiNoteName(bytes[1])}'
        : 'Ch$ch Note-On ${formatMidiNoteName(bytes[1])} · Vel ${bytes[2]}';
  }
  if (type == 0x80 && bytes.length >= 3) {
    return 'Ch$ch Note-Off ${formatMidiNoteName(bytes[1])}';
  }
  if (type == 0xB0 && bytes.length >= 3) {
    final cc = bytes[1];
    final val = bytes[2];
    if (cc == 0) return 'Ch$ch CC#0 Bank MSB = $val';
    if (cc == 32) {
      return 'Ch$ch CC#32 Bank LSB = $val (${val == 0 ? 'Preset' : val == 1 ? 'User' : 'Bank'})';
    }
    if (cc == 4) return 'Ch$ch CC#4 Hi-Hat Foot = $val';
    return 'Ch$ch CC#$cc = $val';
  }
  if (type == 0xC0 && bytes.length >= 2) {
    return 'Ch$ch Program Change = ${bytes[1]} (Kit #${bytes[1] + 1})';
  }
  return 'MIDI 0x${b0.toRadixString(16).toUpperCase()} (${bytes.length} B)';
}

/// Result of a Receive or Transmit hardware MIDI transfer.
class MidiTransferResult {
  const MidiTransferResult({
    required this.success,
    required this.message,
    this.container,
    this.singleKitRecord,
    this.rawSysexBytes,
    this.kitsTransferred = 0,
  });

  final bool success;
  final String message;
  final Kit700Container? container;
  final Uint8List? singleKitRecord;
  final Uint8List? rawSysexBytes;
  final int kitsTransferred;
}

/// Shared hardware MIDI controller supporting independent MIDI IN / MIDI OUT
/// selection (ALSA Sequencer qpwgraph, RawMIDI, Android), TX/RX indicators,
/// Note-On/Off triggers, real-time Parameter Change, and Bulk Dump transfers.
class Dtx700MidiController extends ChangeNotifier {
  Dtx700MidiController({
    MidiTransport? transport,
    this.requestPacing = const Duration(milliseconds: 12),
    this.transmitPacing = const Duration(milliseconds: 8),
    this.patchSelectDelay = const Duration(milliseconds: 150),
    this.kitReplyTimeout = const Duration(milliseconds: 1800),
    this.noteOffDelay = const Duration(milliseconds: 120),
    this.kitSelectInterMessageDelay = const Duration(milliseconds: 15),
    this.programmaticKitGuardDuration = const Duration(milliseconds: 300),
  }) : _transport = transport ?? PlatformMidiTransport() {
    _rxActivitySub = _transport.incomingBytes.listen(_handleIncomingMidiChunk);
  }

  /// Inter-message pacing (~15ms) between CC#0 MSB, CC#32 LSB, and Program Change
  /// during Kit Select so Yamaha DTX700 reliably accepts rapid repeated switches.
  final Duration kitSelectInterMessageDelay;

  /// Guard window (~300ms) during which MIDI IN Program Change echo is ignored
  /// after programmatic Kit Select so feedback never blocks or reverts switches.
  final Duration programmaticKitGuardDuration;

  bool _isProgrammaticallyChangingKit = false;
  Timer? _programmaticKitGuardTimer;

  bool get isProgrammaticallyChangingKit => _isProgrammaticallyChangingKit;

  /// Callback invoked when the hardware DTX-700 sends a MIDI Program Change
  /// (`0xC0..0xCF`, program `0..59`), keeping the app's active User Kit synced.
  void Function(int program)? onIncomingProgramChange;

  /// Callback invoked when the hardware DTX-700 sends Bank Select (`CC#0` MSB +
  /// `CC#32` LSB) + Program Change (`0xC0..0xCF`), distinguishing Preset Kits
  /// (`MSB=125, LSB=0, PC=0..49`) from User Kits (`MSB=125, LSB=1, PC=0..59`).
  void Function(int? bankMsb, int? bankLsb, int program)?
      onIncomingBankProgramChange;

  /// Callback invoked when a physical drum pad sends a MIDI Note-On
  /// (`0x90..0x9F`, velocity > 0), enabling Auto-Select Pad on Hit (MIDI Learn).
  void Function(int midiNote, int velocity)? onIncomingNoteOn;

  /// Callback invoked when Hi-Hat Controller `CC#4` (`0..127`) arrives from the
  /// hardware module for real-time pedal position & calibration monitoring.
  void Function(int cc4Value)? onIncomingHiHatControl;

  /// Callback invoked when Hot-Plug / Auto-Connect establishes a DTX700 connection.
  VoidCallback? onAutoConnected;

  bool _inSysexRx = false;
  final List<int> _rxSysexBuf = <int>[];
  int _runningStatus = 0;
  final List<int> _channelData = <int>[];
  final Map<int, int> _rxBankMsbByCh = <int, int>{};
  final Map<int, int> _rxBankLsbByCh = <int, int>{};

  // Identity handshake state (`F0 7E 7F 06 01 F7` -> `F0 7E 7F 06 02 43 ... F7`)
  bool _identityVerified = false;
  String? _identitySummary;
  Completer<bool>? _identityCompleter;

  // Real-time Hi-Hat CC#4 (0=Open .. 127=Closed)
  int _lastHiHatCc4 = 0;

  // MIDI Monitor Ring Buffer (max 250 entries) + last sent SysEx hex
  static const int _maxMonitorEntries = 250;
  final List<MidiMonitorEntry> _monitorLog = <MidiMonitorEntry>[];
  String? _lastSentSysexHex;

  // Hot-plug auto-connect monitor
  Timer? _hotPlugTimer;
  bool _hotPlugAutoConnectEnabled = false;
  String? _lastPreferredPortName;

  bool get identityVerified => _identityVerified;
  String? get identitySummary => _identitySummary;
  int get lastHiHatCc4 => _lastHiHatCc4;
  List<MidiMonitorEntry> get monitorLog =>
      List<MidiMonitorEntry>.unmodifiable(_monitorLog);
  String? get lastSentSysexHex => _lastSentSysexHex;

  void clearMonitorLog() {
    _monitorLog.clear();
    notifyListeners();
  }

  void _appendMonitorLog(MidiMonitorDirection dir, Uint8List bytes) {
    if (bytes.isEmpty) return;
    final isSysex = bytes.first == kSysexStart;
    final entry = MidiMonitorEntry(
      timestamp: DateTime.now(),
      direction: dir,
      bytes: Uint8List.fromList(bytes),
      decodedSummary: describeMidiPacket(bytes),
      isSysex: isSysex,
    );
    _monitorLog.add(entry);
    if (_monitorLog.length > _maxMonitorEntries) {
      _monitorLog.removeRange(0, _monitorLog.length - _maxMonitorEntries);
    }
    if (dir == MidiMonitorDirection.tx && isSysex) {
      _lastSentSysexHex = entry.fullHexString;
    }
  }

  void _handleIncomingMidiChunk(Uint8List bytes) {
    if (bytes.isEmpty) return;
    _rxCount++;
    _lastRxAt = DateTime.now();

    for (final b in bytes) {
      if (b >= 0xF8) continue; // System Real-Time bytes can appear anywhere.
      if (b == kSysexStart) {
        _inSysexRx = true;
        _rxSysexBuf
          ..clear()
          ..add(b);
        _channelData.clear();
        continue;
      }
      if (b == kSysexEnd) {
        if (_inSysexRx) {
          _rxSysexBuf.add(b);
          final frame = Uint8List.fromList(_rxSysexBuf);
          _rxSysexBuf.clear();
          _inSysexRx = false;
          _appendMonitorLog(MidiMonitorDirection.rx, frame);
          _checkIdentityReply(frame);
        }
        continue;
      }
      if (_inSysexRx) {
        if (_rxSysexBuf.length < 4096) {
          _rxSysexBuf.add(b);
        }
        continue;
      }

      if ((b & 0x80) != 0) {
        // Status byte.
        if (b >= 0xF0) {
          _runningStatus = 0;
          _channelData.clear();
        } else {
          _runningStatus = b;
          _channelData.clear();
        }
        continue;
      }

      if (_runningStatus == 0) continue;
      final type = _runningStatus & 0xF0;
      final ch = _runningStatus & 0x0F;
      _channelData.add(b & 0x7F);

      if (type == 0xC0) {
        // Program Change: 1 data byte (program 0..127).
        final program = _channelData[0];
        _channelData.clear();
        _appendMonitorLog(
          MidiMonitorDirection.rx,
          Uint8List.fromList(<int>[_runningStatus, program]),
        );
        // Ignore hardware echo during programmatic Kit Select guard window (~300ms)
        if (_isProgrammaticallyChangingKit) {
          continue;
        }
        final msb = _rxBankMsbByCh[ch];
        final lsb = _rxBankLsbByCh[ch];
        if (onIncomingBankProgramChange != null) {
          onIncomingBankProgramChange!.call(msb, lsb, program);
        } else {
          onIncomingProgramChange?.call(program);
        }
      } else if (type == 0xD0) {
        // Channel Pressure: 1 data byte.
        _channelData.clear();
      } else if (_channelData.length >= 2) {
        // 2-data-byte channel voice messages (Note-On, Note-Off, CC, etc.).
        final d1 = _channelData[0];
        final d2 = _channelData[1];
        _channelData.clear();
        _appendMonitorLog(
          MidiMonitorDirection.rx,
          Uint8List.fromList(<int>[_runningStatus, d1, d2]),
        );
        if (type == 0xB0) {
          if (d1 == 0) {
            _rxBankMsbByCh[ch] = d2;
          } else if (d1 == 32) {
            _rxBankLsbByCh[ch] = d2;
          } else if (d1 == 4) {
            _lastHiHatCc4 = d2;
            onIncomingHiHatControl?.call(d2);
          }
        } else if (type == 0x90 && d2 > 0) {
          onIncomingNoteOn?.call(d1, d2);
        }
      }
    }

    notifyListeners();
  }

  void _checkIdentityReply(Uint8List frame) {
    // Universal Identity Reply: F0 7E <dev> 06 02 <mfg...> F7
    if (frame.length >= 10 &&
        frame[0] == kSysexStart &&
        frame[1] == 0x7E &&
        frame[3] == 0x06 &&
        frame[4] == 0x02) {
      final isYamaha = frame[5] == kYamahaId;
      _identityVerified = true;
      _identitySummary = isYamaha
          ? 'Yamaha DTX700 Verified (Device ID ${_deviceId + 1})'
          : 'MIDI Device Verified (Mfg 0x${frame[5].toRadixString(16)})';
      if (_identityCompleter != null && !_identityCompleter!.isCompleted) {
        _identityCompleter!.complete(true);
      }
    }
  }

  /// Send Universal Identity Request (`F0 7E 7F 06 01 F7`) to verify handshake
  /// & Device ID with the connected Yamaha DTX700 module.
  Future<bool> pingIdentity({
    Duration timeout = const Duration(milliseconds: 900),
  }) async {
    if (!isOutConnected) {
      _identityVerified = false;
      _identitySummary = 'Port MIDI OUT belum tersambung.';
      notifyListeners();
      return false;
    }
    _identityCompleter = Completer<bool>();
    final req = Uint8List.fromList(const <int>[0xF0, 0x7E, 0x7F, 0x06, 0x01, 0xF7]);
    try {
      await _sendRaw(req);
      final ok = await _identityCompleter!.future.timeout(
        timeout,
        onTimeout: () => false,
      );
      if (!ok) {
        _identityVerified = false;
        _identitySummary =
            'Belum ada Identity Reply dari modul (cek MIDI IN & Device ID).';
      }
      notifyListeners();
      return ok;
    } catch (e) {
      _identityVerified = false;
      _identitySummary = 'Ping gagal: $e';
      notifyListeners();
      return false;
    } finally {
      _identityCompleter = null;
    }
  }

  /// Start periodic USB-MIDI / ALSA hot-plug scanner (every 3 seconds).
  void setHotPlugAutoConnect(bool enabled, {String? preferredPortName}) {
    _hotPlugAutoConnectEnabled = enabled;
    if (preferredPortName != null && preferredPortName.isNotEmpty) {
      _lastPreferredPortName = preferredPortName;
    }
    _hotPlugTimer?.cancel();
    if (!enabled) return;
    _hotPlugTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_isScanning || _isConnecting || _isTransferring) return;
      if (isInConnected && isOutConnected) return;
      final wasConnected = isConnected;
      await refreshPorts(autoConnectDtx: true);
      if (!wasConnected && isConnected) {
        onAutoConnected?.call();
      }
    });
  }

  /// Send exact Yamaha DTX-700 8-byte Layer Slot SysEx (`0x16`) + optional
  /// extended layer frame (`7F 1C 02`) when Layer A, B, C, or D changes.
  Future<void> sendLayerSlotSysex({
    required int zoneIndex,
    required int layerIndex,
    required DtxHardwareLayerSlot slot,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final z = zoneIndex.clamp(0, kAll36PadZones.length - 1);
    final l = layerIndex.clamp(0, 3);
    final layerOffset = (144 + (z * 4 + l) * 8);
    final payload = <int>[
      slot.messageType & 0x7F,
      slot.altStep & 0x7F,
      slot.midiChannel.clamp(0, 15),
      slot.midiNote.clamp(0, 127),
      slot.gateTime.clamp(0, 127),
      slot.minVelocity <= 1 ? 0 : slot.minVelocity.clamp(1, 127),
      slot.maxVelocity.clamp(1, 127),
      slot.flags & 0x7F,
    ];
    try {
      await _sendRaw(
        buildDtxParamChangeSysex(
          0x16,
          (layerOffset >> 7) & 0x7F,
          layerOffset & 0x7F,
          payload,
          device: _deviceId,
        ),
      );
      await _sendRaw(
        buildDtxExtendedLayerSysex(
          0x31,
          z,
          (l * 8) & 0x7F,
          payload,
          device: _deviceId,
        ),
      );
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Layer Slot SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Reliable repeatable Kit Select on MIDI Channel 10 (`0x09`) matching
  /// hardware Yamaha DTX700 linear 60-Kit addressing:
  /// Always sends complete 3-message sequence with ~15ms inter-message pacing:
  ///   1. `0xB9, 0x00, 0x7D` (Bank Select MSB = 125)
  ///   2. `0xB9, 0x20, 0x01` (Bank Select LSB = 1, linear 60-Kit bank)
  ///   3. `0xC9, programNumber`:
  ///        - Preset Kits `P001`–`P050` (`isUserKit == false`): `PC = 0..49` (Kit 01–50)
  ///        - User Kits   `U01`–`U10`   (`isUserKit == true`) : `PC = 50..59` (Kit 51–60)
  /// And arms `_isProgrammaticallyChangingKit` (~300ms) to suppress MIDI IN echo.
  Future<void> selectKit(
    int kitIndex,
    bool isUserKit, {
    int channel = 9,
  }) async {
    if (!isOutConnected) return;
    final ch = channel & 0x0F;
    final userIdx = kitIndex.clamp(0, kDtxUserKitCount - 1);
    final presetIdx = kitIndex.clamp(0, kDtxPresetKitCount - 1);
    final program = isUserKit
        ? (kDtxPresetKitCount + userIdx) & 0x7F // 50..59 -> User Kit U01..U10 (Kit 51..60)
        : presetIdx & 0x7F; // 0..49 -> Preset Kit P001..P050 (Kit 01..50)
    final label = isUserKit
        ? '${formatKitNumber(userIdx)} (Kit ${51 + userIdx} · PC $program)'
        : 'P${(presetIdx + 1).toString().padLeft(3, '0')} (Kit ${presetIdx + 1} · PC $program)';

    // Arm programmatic Kit Select guard (~300ms) so echo never blocks/reverts switches
    _isProgrammaticallyChangingKit = true;
    _programmaticKitGuardTimer?.cancel();
    if (programmaticKitGuardDuration > Duration.zero) {
      _programmaticKitGuardTimer = Timer(programmaticKitGuardDuration, () {
        _isProgrammaticallyChangingKit = false;
      });
    } else {
      _isProgrammaticallyChangingKit = false;
    }

    final seq = <Uint8List>[
      Uint8List.fromList(<int>[0xB0 | ch, 0x00, 0x7D]), // CC#0 MSB = 125
      Uint8List.fromList(<int>[0xB0 | ch, 0x20, 0x01]), // CC#32 LSB = 1 (Linear 60-Kit bank)
      Uint8List.fromList(<int>[0xC0 | ch, program]),
    ];

    try {
      for (var i = 0; i < seq.length; i++) {
        await _sendRaw(seq[i]);
        if (i < seq.length - 1 && kitSelectInterMessageDelay > Duration.zero) {
          await Future<void>.delayed(kitSelectInterMessageDelay);
        }
      }
      _lastLiveParamStatus = 'Switched ${_connectedOutPort!.name} to $label';
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Kit Select ($label) failed: $e';
      notifyListeners();
    }
  }

  /// Send MIDI Bank Select (`MSB=125, LSB=0`) + Program Change (`0..49`) on
  /// MIDI Channel 10 (`0x09`) to switch hardware to Preset Kit `P001`–`P050`.
  Future<void> sendPresetKitSelect(int presetNumber, {int channel = 9}) {
    return selectKit((presetNumber - 1).clamp(0, 49), false, channel: channel);
  }

  /// Send MIDI Bank Select (`MSB=125, LSB=1`) + Program Change (`0..9`) on
  /// MIDI Channel 10 (`0x09`) to switch hardware to User Kit `U01`–`U10` (Kit 51–60).
  Future<void> sendUserKitSelect(int kitIndex, {int channel = 9}) {
    return selectKit(kitIndex.clamp(0, kDtxUserKitCount - 1), true, channel: channel);
  }

  /// Send MIDI Program Change with optional Bank Select MSB (`0..127` / null)
  /// and LSB (`0..127` / null) for `MIDI Assign -> PC`.
  Future<void> sendProgramChangeMessage({
    required int program1Based,
    int? bankMsb,
    int? bankLsb,
    int channel = 9,
  }) async {
    if (!isOutConnected) return;
    final ch = channel & 0x0F;
    if (bankMsb != null && bankMsb >= 0 && bankMsb <= 127) {
      await _sendRaw(Uint8List.fromList(<int>[0xB0 | ch, 0x00, bankMsb & 0x7F]));
    }
    if (bankLsb != null && bankLsb >= 0 && bankLsb <= 127) {
      await _sendRaw(Uint8List.fromList(<int>[0xB0 | ch, 0x20, bankLsb & 0x7F]));
    }
    final pcZero = (program1Based - 1).clamp(0, 127);
    await _sendRaw(Uint8List.fromList(<int>[0xC0 | ch, pcZero]));
  }

  /// Send a single-byte MIDI System Real-Time message (`0xFA` Start,
  /// `0xFB` Continue, `0xFC` Stop, `0xF8` Clock).
  Future<void> sendRealTimeCommand(int statusByte) async {
    if (!isOutConnected) return;
    await _sendRaw(Uint8List.fromList(<int>[statusByte & 0xFF]));
  }

  /// Send MIDI Song Select (`0xF3, songIndex`) where [songNumber1Based] is `1..63`.
  Future<void> sendSongSelect(int songNumber1Based) async {
    if (!isOutConnected) return;
    final idx = (songNumber1Based - 1).clamp(0, 127);
    await _sendRaw(Uint8List.fromList(<int>[0xF3, idx]));
  }

  /// Send MIDI Note-Off (`0x8n, note, 0`) + CC#120 All Sound Off for instant
  /// monophonic audition stop on hardware DTX700.
  Future<void> sendAuditionStop({int? midiNote, int channel = 9}) async {
    if (!isOutConnected) return;
    final ch = channel & 0x0F;
    if (midiNote != null) {
      await _sendRaw(
        Uint8List.fromList(<int>[0x80 | ch, midiNote.clamp(0, 127), 0x00]),
      );
    }
    await _sendRaw(Uint8List.fromList(<int>[0xB0 | ch, 120, 0x00]));
  }

  /// Send complete Voice Assign SysEx (Parameter Change Bank MSB + Category +
  /// Voice Number AND optional exact 26-byte `0x101A00` Voice Bulk Dump frame
  /// matching `FACTORY.kit700` & `Sync from Module`) so hardware immediately
  /// switches instrument voice before audition Note-On fires.
  Future<void> sendVoiceAssign({
    required int midiNote,
    required int layerIndex,
    required int voiceCategory,
    required int voiceNumber,
    DtxVoiceParams? fullVoiceParams,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final frames = buildVoiceAssignSysexMessages(
      midiNote: midiNote,
      layerIndex: layerIndex,
      voiceCategory: voiceCategory,
      voiceNumber: voiceNumber,
      device: _deviceId,
    );
    try {
      for (final f in frames) {
        await _sendRaw(f);
      }
      if (fullVoiceParams != null) {
        // Also transmit exact 26-byte `0x101A00` Voice Bulk Dump frame (verified
        // byte-for-byte with DTX700 hardware Edit Buffer!)
        final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
        final buf = Uint8List(28);
        buf[0] = sub;
        buf[1] = 0x00;
        final encoded = encodeDtxVoiceAddress(voiceCategory, voiceNumber);
        buf[2] = encoded.bankMsb;
        buf[3] = encoded.bankLsb;
        buf[4] = encoded.program;
        buf[5] = fullVoiceParams.volume.clamp(0, 127);
        buf[6] = (fullVoiceParams.pan + 64).clamp(0, 127);
        buf[7] = fullVoiceParams.revSend.clamp(0, 127);
        buf[8] = fullVoiceParams.choSend.clamp(0, 127);
        buf[9] = fullVoiceParams.varSend.clamp(0, 127);
        final rawTune =
            ((fullVoiceParams.tune * 100.0).round() + 2400).clamp(0, 4800);
        buf[10] = (rawTune >> 7) & 0x7F;
        buf[11] = rawTune & 0x7F;
        buf[12] = 60;
        buf[14] = (fullVoiceParams.filter + 64).clamp(0, 127);
        buf[15] = (fullVoiceParams.q + 64).clamp(0, 127);
        buf[16] = (fullVoiceParams.attack + 64).clamp(0, 127);
        buf[17] = (fullVoiceParams.decay + 64).clamp(0, 127);
        buf[18] = (fullVoiceParams.release + 64).clamp(0, 127);
        buf[20] = fullVoiceParams.monoPoly.clamp(0, 1);
        buf[21] = fullVoiceParams.altGroup.clamp(0, 15);
        buf[23] = fullVoiceParams.sliderSelect.clamp(0, 9);
        await _sendRaw(
          DtxSysex.bulkDump(kVoiceParamAddress, buf, device: _deviceId)
              .toWire(),
        );
      }
      if (description != null) {
        _lastLiveParamStatus =
            'Assigned $description on ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Voice Assign SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Send Yamaha DTX Layer A–D parameter change SysEx without colliding with
  /// System Master EQ addresses.
  Future<void> sendLayerParamChange({
    required int midiNote,
    required int layerIndex,
    required int paramOffset,
    required List<int> data,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final sub = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
    final layer = layerIndex.clamp(0, 3);
    try {
      if (layer == 0) {
        await _sendRaw(
          buildDtxParamChangeSysex(
            0x10,
            sub,
            paramOffset,
            data,
            device: _deviceId,
          ),
        );
      } else {
        final layerSub = ((sub & 0x1F) | ((layer & 0x03) << 5)) & 0x7F;
        await _sendRaw(
          buildDtxParamChangeSysex(
            0x16,
            layerSub,
            paramOffset,
            data,
            device: _deviceId,
          ),
        );
        await _sendRaw(
          buildDtxExtendedLayerSysex(
            0x31,
            sub,
            ((layer * 0x20) + paramOffset) & 0x7F,
            data,
            device: _deviceId,
          ),
        );
      }
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Layer SysEx send failed: $e';
      notifyListeners();
    }
  }

  /// Enable or bypass the Yamaha DTX-700 Master EQ Switch strictly via SysEx.
  Future<void> sendMasterEqSwitch(bool enabled, {String? description}) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      for (final frame in buildMasterEqSwitchSysex(
        enabled: enabled,
        device: _deviceId,
      )) {
        await _sendRaw(frame);
      }
      _lastLiveParamStatus =
          description ?? 'Master EQ Switch: ${enabled ? 'Enable' : 'Disable'}';
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Master EQ Switch SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Send Master EQ or Phones EQ parameter strictly via System EQ SysEx
  /// (`0x00 0x02` / `0x00 0x03`, `0=Gain, 1=Freq, 2=Q, 3=Shape`), plus Kit EQ
  /// mirror (`0x14 0x50`) for Master EQ so the DTX700 output reacts live!
  /// Strictly SysEx — NEVER sends MIDI CC messages!
  Future<void> sendSystemEqParam({
    required bool isPhonesEq,
    required int bandIndex,
    required int paramOffset, // 0=Gain, 1=Freq, 2=Q, 3=Shape
    required int value,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      await _sendRaw(
        buildSystemEqParamSysex(
          isPhonesEq: isPhonesEq,
          bandIndex: bandIndex,
          paramOffset: paramOffset,
          value: value,
          device: _deviceId,
        ),
      );
      if (!isPhonesEq) {
        // Mirror to DTX700 Kit 4-Band Master EQ (`0x14 0x50`):
        // Low(0)->0, Low-Mid(1)/Mid(2)->1, High-Mid(3)->2, High(4)->3
        final kitBand = switch (bandIndex) {
          0 => 0,
          1 || 2 => 1,
          3 => 2,
          _ => 3,
        };
        await _sendRaw(
          buildKitEqParamSysex(
            bandIndex: kitBand,
            paramOffset: paramOffset,
            value: value,
            device: _deviceId,
          ),
        );
      }
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'EQ SysEx send failed: $e';
      notifyListeners();
    }
  }

  /// Send Yamaha DTX-700 Effect Type SysEx (`0x14 <blockMid> 0x00 <msb> <lsb>`)
  /// for Reverb (`0x20`), Chorus (`0x30`), or Variation (`0x40`).
  Future<void> sendEffectType({
    required int blockMid,
    required String effectName,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final table = switch (blockMid) {
      0x20 => kDtxReverbTypeBytes,
      0x30 => kDtxChorusTypeBytes,
      _ => kDtxVariationTypeBytes,
    };
    final pair = table[effectName] ?? const (0x00, 0x00);
    try {
      await _sendRaw(
        buildDtxEffectTypeSysex(
          blockMid: blockMid,
          typeMsb: pair.$1,
          typeLsb: pair.$2,
          device: _deviceId,
        ),
      );
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Effect Type SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Send Yamaha DTX-700 Effect Parameter SysEx (`0x14 <blockMid> <2+idx*2>`).
  Future<void> sendEffectParam({
    required int blockMid,
    required int paramIndex,
    required int value,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      await _sendRaw(
        buildDtxEffectParamSysex(
          blockMid: blockMid,
          paramIndex: paramIndex,
          value: value,
          device: _deviceId,
        ),
      );
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Effect Param SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Send MIDI Control Change (e.g., `CC#91` Reverb, `CC#93` Chorus, `CC#94` Variation).
  Future<void> sendControlChange(
    int ccNumber,
    int value, {
    int channel = 9,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      await _sendRaw(
        Uint8List.fromList(<int>[
          0xB0 | (channel & 0x0F),
          ccNumber & 0x7F,
          value.clamp(0, 127) & 0x7F,
        ]),
      );
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'MIDI CC send failed: $e';
      notifyListeners();
    }
  }

  /// Send Universal Real-Time Master Volume SysEx (`F0 7F 7F 04 01 00 <vol> F7`).
  Future<void> sendMasterVolume(int volume) async {
    if (!isOutConnected || _isTransferring) return;
    final v = volume.clamp(0, 127);
    try {
      await _sendRaw(buildDtxMasterVolumeSysex(v));
      _lastLiveParamStatus = 'Master Volume ($v) sent to ${_connectedOutPort!.name}';
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Master Volume SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Send Kit Store SysEx command to persist Edit Buffer into User Kit `U01–U60`.
  Future<bool> sendKitStore(int targetUserSlotIndex) async {
    if (!isOutConnected || _isTransferring) return false;
    try {
      await _sendRaw(
        buildDtxKitStoreSysex(targetUserSlotIndex, device: _deviceId),
      );
      _lastLiveParamStatus =
          'Stored Kit permanently to ${formatKitNumber(targetUserSlotIndex)} on ${_connectedOutPort!.name}';
      _lastError = null;
      notifyListeners();
      return true;
    } catch (e) {
      _lastError = 'Kit Store SysEx failed: $e';
      notifyListeners();
      return false;
    }
  }

  final MidiTransport _transport;
  final Duration requestPacing;
  final Duration transmitPacing;
  final Duration patchSelectDelay;
  final Duration kitReplyTimeout;
  final Duration noteOffDelay;

  StreamSubscription<Uint8List>? _rxActivitySub;

  List<MidiPort> _ports = <MidiPort>[];
  MidiPort? _selectedInPort;
  MidiPort? _selectedOutPort;
  MidiPort? _connectedInPort;
  MidiPort? _connectedOutPort;

  int _deviceId = 0;
  bool _isScanning = false;
  bool _isConnecting = false;
  bool _isTransferring = false;
  String? _lastError;
  String? _lastLiveParamStatus;

  int _txCount = 0;
  int _rxCount = 0;
  DateTime? _lastTxAt;
  DateTime? _lastRxAt;

  List<MidiPort> get ports => List<MidiPort>.unmodifiable(_ports);
  List<MidiPort> get inputPorts =>
      _ports.where((p) => p.canInput).toList(growable: false);
  List<MidiPort> get outputPorts =>
      _ports.where((p) => p.canOutput).toList(growable: false);

  MidiPort? get selectedInPort => _selectedInPort;
  MidiPort? get selectedOutPort => _selectedOutPort;
  MidiPort? get connectedInPort => _connectedInPort;
  MidiPort? get connectedOutPort => _connectedOutPort;

  // Backward-compatible single-port aliases.
  MidiPort? get selectedPort => _selectedOutPort ?? _selectedInPort;
  MidiPort? get connectedPort => _connectedOutPort ?? _connectedInPort;
  bool get isConnected => _connectedOutPort != null || _connectedInPort != null;
  bool get isInConnected => _connectedInPort != null;
  bool get isOutConnected => _connectedOutPort != null;

  int get deviceId => _deviceId;
  bool get isScanning => _isScanning;
  bool get isConnecting => _isConnecting;
  bool get isTransferring => _isTransferring;
  String? get lastError => _lastError;
  String? get lastLiveParamStatus => _lastLiveParamStatus;

  int get txCount => _txCount;
  int get rxCount => _rxCount;
  DateTime? get lastTxAt => _lastTxAt;
  DateTime? get lastRxAt => _lastRxAt;

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _hotPlugTimer?.cancel();
    _programmaticKitGuardTimer?.cancel();
    unawaited(_rxActivitySub?.cancel());
    super.dispose();
  }

  void setDeviceId(int id) {
    final clamped = id.clamp(0, 15);
    if (_deviceId == clamped) return;
    _deviceId = clamped;
    notifyListeners();
  }

  bool get hotPlugAutoConnectEnabled => _hotPlugAutoConnectEnabled;

  MidiPort? _pickPreferredPort(List<MidiPort> candidates) {
    if (candidates.isEmpty) return null;
    if (_lastPreferredPortName != null && _lastPreferredPortName!.isNotEmpty) {
      for (final p in candidates) {
        if (p.name == _lastPreferredPortName) return p;
      }
    }
    // Prefer Yamaha DTX700 over ALSA Sequencer first (plays nicely with qpwgraph),
    // then any Yamaha DTX700 RawMIDI port, then first available port.
    for (final p in candidates) {
      if (p.isYamahaDtx && p.isAlsaSeq) return p;
    }
    for (final p in candidates) {
      if (p.isYamahaDtx) return p;
    }
    return candidates.first;
  }

  /// Auto-detect ALSA Sequencer (qpwgraph/PipeWire), RawMIDI, and Android ports.
  Future<void> refreshPorts({bool autoConnectDtx = false}) async {
    _isScanning = true;
    _lastError = null;
    notifyListeners();

    try {
      final discovered = await _transport.listPorts();
      _ports = discovered;

      if (_connectedInPort != null && !_ports.contains(_connectedInPort)) {
        await disconnectIn();
      }
      if (_connectedOutPort != null && !_ports.contains(_connectedOutPort)) {
        await disconnectOut();
      }

      if (_selectedInPort != null && !_ports.contains(_selectedInPort)) {
        _selectedInPort = null;
      }
      if (_selectedOutPort != null && !_ports.contains(_selectedOutPort)) {
        _selectedOutPort = null;
      }

      _selectedInPort ??= _pickPreferredPort(inputPorts);
      _selectedOutPort ??= _pickPreferredPort(outputPorts);
    } catch (e) {
      _lastError = 'Unable to scan hardware MIDI ports: $e';
    } finally {
      _isScanning = false;
      notifyListeners();
    }

    if (autoConnectDtx) {
      if (!isInConnected &&
          _selectedInPort != null &&
          _selectedInPort!.isYamahaDtx) {
        await connectInPort(_selectedInPort!);
      }
      if (!isOutConnected &&
          _selectedOutPort != null &&
          _selectedOutPort!.isYamahaDtx) {
        await connectOutPort(_selectedOutPort!);
      }
    }
  }

  Future<bool> selectInPort(MidiPort? port) async {
    _selectedInPort = port;
    _lastError = null;
    notifyListeners();
    if (port == null) {
      await disconnectIn();
      return false;
    }
    return connectInPort(port);
  }

  Future<bool> selectOutPort(MidiPort? port) async {
    _selectedOutPort = port;
    _lastError = null;
    notifyListeners();
    if (port == null) {
      await disconnectOut();
      return false;
    }
    return connectOutPort(port);
  }

  Future<bool> connectInPort(MidiPort port) async {
    _isConnecting = true;
    _lastError = null;
    notifyListeners();
    try {
      await _transport.connectIn(port);
      _selectedInPort = port;
      _connectedInPort = port;
      return true;
    } catch (e) {
      _connectedInPort = null;
      _lastError = 'Could not connect MIDI IN (${port.displayName}): $e';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  Future<bool> connectOutPort(MidiPort port) async {
    _isConnecting = true;
    _lastError = null;
    notifyListeners();
    try {
      await _transport.connectOut(port);
      _selectedOutPort = port;
      _connectedOutPort = port;
      return true;
    } catch (e) {
      _connectedOutPort = null;
      _lastError = 'Could not connect MIDI OUT (${port.displayName}): $e';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  /// Backward-compatible duplex select + connect helper.
  Future<bool> selectPort(
    MidiPort? port, {
    bool connectImmediately = true,
  }) async {
    _selectedInPort = port;
    _selectedOutPort = port;
    _lastError = null;
    notifyListeners();
    if (port == null) {
      await disconnect();
      return false;
    }
    if (connectImmediately) {
      return connectPort(port);
    }
    return true;
  }

  /// Connect both MIDI IN and MIDI OUT to [port].
  Future<bool> connectPort(MidiPort port) async {
    _isConnecting = true;
    _lastError = null;
    notifyListeners();
    try {
      await _transport.connect(port);
      _selectedInPort = port;
      _selectedOutPort = port;
      _connectedInPort = port;
      _connectedOutPort = port;
      return true;
    } catch (e) {
      _connectedInPort = null;
      _connectedOutPort = null;
      _lastError = 'Could not connect to ${port.displayName}: $e';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> disconnectIn() async {
    try {
      await _transport.disconnectIn();
    } catch (_) {}
    _connectedInPort = null;
    notifyListeners();
  }

  Future<void> disconnectOut() async {
    try {
      await _transport.disconnectOut();
    } catch (_) {}
    _connectedOutPort = null;
    _lastLiveParamStatus = null;
    notifyListeners();
  }

  Future<void> disconnect() async {
    try {
      await _transport.disconnect();
    } catch (_) {}
    _connectedInPort = null;
    _connectedOutPort = null;
    _lastLiveParamStatus = null;
    notifyListeners();
  }

  Future<void> _sendRaw(Uint8List bytes) async {
    await _transport.send(bytes);
    _txCount++;
    _lastTxAt = DateTime.now();
    _appendMonitorLog(MidiMonitorDirection.tx, bytes);
  }

  /// Trigger a MIDI Note-On followed by Note-Off on the connected MIDI OUT port
  /// (used by the interactive 36-zone horizontal-velocity drum pads & Click).
  Future<void> triggerNote(
    int midiNote,
    int velocity, {
    int channel = 9,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      await _sendRaw(buildNoteOnMidi(midiNote, velocity, channel: channel));
      _lastLiveParamStatus =
          'Triggered ${formatMidiNoteName(midiNote)} · Vel $velocity';
      _lastError = null;
      notifyListeners();
      if (noteOffDelay > Duration.zero) {
        Future<void>.delayed(noteOffDelay, () {
          if (!isOutConnected || _isTransferring) return;
          unawaited(
            _sendRaw(buildNoteOffMidi(midiNote, channel: channel))
                .catchError((Object _) {}),
          );
        });
      } else {
        await _sendRaw(buildNoteOffMidi(midiNote, channel: channel));
      }
    } catch (e) {
      _lastError = 'MIDI note trigger failed: $e';
      notifyListeners();
    }
  }

  /// Send a raw MIDI or SysEx packet directly when MIDI OUT is connected.
  Future<void> sendRaw(Uint8List bytes) async {
    if (!isOutConnected || _isTransferring) return;
    try {
      await _sendRaw(bytes);
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'MIDI send failed: $e';
      notifyListeners();
    }
  }

  /// Send MIDI Bank Select (CC0 MSB, CC32 LSB) + Program Change on [channel].
  Future<void> sendProgramChange(
    int program, {
    int? bankMsb,
    int? bankLsb,
    int channel = 9,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final ch = channel & 0x0F;
    try {
      if (bankMsb != null) {
        await _sendRaw(Uint8List.fromList(<int>[0xB0 | ch, 0x00, bankMsb & 0x7F]));
      }
      if (bankLsb != null) {
        await _sendRaw(Uint8List.fromList(<int>[0xB0 | ch, 0x20, bankLsb & 0x7F]));
      }
      await _sendRaw(Uint8List.fromList(<int>[0xC0 | ch, program & 0x7F]));
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Program Change failed: $e';
      notifyListeners();
    }
  }

  /// Send a universal Yamaha DTX-700 SysEx Parameter Change message when any
  /// menu parameter changes while connected to MIDI OUT.
  Future<void> sendParameterChange(
    int addrHi,
    int addrMid,
    int addrLo,
    List<int> data, {
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final sysex = buildDtxParamChangeSysex(
      addrHi,
      addrMid,
      addrLo,
      data,
      device: _deviceId,
    );
    try {
      await _sendRaw(sysex);
      if (description != null) {
        _lastLiveParamStatus =
            'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Live MIDI send failed: $e';
      notifyListeners();
    }
  }

  /// Send a real-time Yamaha DTX-700 Voice Parameter Change for [midiNote].
  /// Works identically for Factory Preset Voices (`MSB=0x7C`), Melody (`0x00`),
  /// AND User Wave `.wav` (`MSB=0x78`) — offset `0x03` = Volume, `0x04` = Pan.
  Future<void> sendVoiceParamChange(
    int midiNote,
    int paramOffset,
    List<int> data, {
    String? description,
  }) {
    final subIndex = (midiNote - kMinVoiceMidiNote).clamp(0, 81);
    return sendParameterChange(
      0x10,
      subIndex,
      paramOffset,
      data,
      description: description,
    );
  }

  /// Select one of the 20 Yamaha DTX700 Trigger Setups (`1..20`, wire `0..19`)
  /// via System Parameter Change (`0x00 0x00 0x05`) + legacy Trigger Setup alias.
  Future<void> sendTriggerSetupSelect(
    int setupNumber1Based, {
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final idx = (setupNumber1Based - 1).clamp(0, 19);
    await sendParameterChange(
      0x00,
      0x00,
      0x05,
      <int>[idx],
      description: description ?? 'Trigger Setup #${idx + 1}',
    );
  }

  /// Transmit the Yamaha DTX700 Trigger Setup Name (`0x20 00 00`, 12 ASCII bytes)
  /// verified byte-for-byte on live hardware (`hw:3,0,0`):
  ///   `F0 43 0n 7F 16 00 0C 20 00 00 <12 ASCII bytes> <cs> F7`
  Future<void> sendTriggerSetupName(String name) async {
    if (!isOutConnected || _isTransferring) return;
    final clean = name.replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
    final padded = clean.padRight(12, ' ').substring(0, 12);
    final payload = Uint8List(14);
    payload[0] = 0x00;
    payload[1] = 0x00;
    for (var i = 0; i < 12; i++) {
      payload[2 + i] = padded.codeUnitAt(i) & 0x7F;
    }
    try {
      await _sendRaw(
        DtxSysex.bulkDump(0x200C00, payload, device: _deviceId).toWire(),
      );
      _lastLiveParamStatus =
          'Sent Trigger Name "$clean" to ${_connectedOutPort!.name}';
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Trigger Name SysEx failed: $e';
      notifyListeners();
    }
  }

  /// Transmit a real-time Yamaha DTX700 Per-Pad Trigger Parameter Change
  /// (`0x21 <pad 0..11> <paramOffset> <value>`), verified on live `hw:3,0,0`:
  ///   `0x00=PadType, 0x02=Curve, 0x03=MinLevel, 0x04=MaxLevel, 0x05=MinVel,`
  ///   `0x06=MaxVel, 0x08=Gain, 0x09=RejectTime, 0x0A=WaitTime, 0x0B=SensHd,`
  ///   `0x0C=SensRim, 0x0D=Crosstalk`.
  Future<void> sendTriggerPadParam({
    required int padNumber,
    required int paramOffset,
    required int value,
    String? description,
  }) {
    return sendParameterChange(
      0x21,
      padNumber.clamp(0, 11),
      paramOffset & 0x7F,
      <int>[value.clamp(0, 127)],
      description: description,
    );
  }

  /// Transmit an entire 22-byte Yamaha DTX700 Trigger Pad Bulk Dump frame
  /// (`F0 43 0n 7F 16 00 16 21 <pad> 00 <22 bytes> <cs> F7`) — used for atomic
  /// `CopyPad`, `CopyTrg`, and full Trigger Setup sync!
  Future<void> sendTriggerPadBulk({
    required int padNumber,
    required List<int> payload22,
    String? description,
  }) async {
    if (!isOutConnected || _isTransferring) return;
    final buf = Uint8List(24);
    buf[0] = padNumber.clamp(0, 11);
    buf[1] = 0x00;
    for (var i = 0; i < 22 && i < payload22.length; i++) {
      buf[2 + i] = payload22[i] & 0x7F;
    }
    try {
      await _sendRaw(
        DtxSysex.bulkDump(0x211600, buf, device: _deviceId).toWire(),
      );
      if (description != null) {
        _lastLiveParamStatus = 'Sent $description to ${_connectedOutPort!.name}';
      }
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Trigger Pad Bulk failed: $e';
      notifyListeners();
    }
  }

  /// Pull active Trigger Setup Name (`0x20 00 00`) & all 12 Trigger Pad blocks
  /// (`0x21 00 00` .. `0x21 0B 00`) directly from the connected Yamaha DTX700!
  Future<({String? name, Map<int, Uint8List> pads})>
      requestTriggerSetupFromModule() async {
    if (!isOutConnected) {
      return (name: null, pads: const <int, Uint8List>{});
    }
    String? receivedName;
    final pads = <int, Uint8List>{};
    final rxStream = _transport.incomingBytes;
    final accum = <int>[];
    final sub = rxStream.listen((chunk) {
      for (final b in chunk) {
        if (b == 0xFE) continue; // ignore Active Sensing
        if (b == 0xF0) {
          accum.clear();
          accum.add(b);
        } else if (accum.isNotEmpty) {
          accum.add(b);
          if (b == 0xF7) {
            if (accum.length >= 24 &&
                accum[1] == 0x43 &&
                (accum[2] & 0xF0) == 0x00 &&
                accum[3] == 0x7F &&
                accum[4] == 0x16) {
              final hi = accum[7];
              if (hi == 0x20 && accum.length >= 24) {
                receivedName = String.fromCharCodes(accum.sublist(10, 22)).trim();
              } else if (hi == 0x21 && accum.length >= 34) {
                final padIdx = accum[8].clamp(0, 11);
                pads[padIdx] = Uint8List.fromList(accum.sublist(10, 32));
              }
            }
            accum.clear();
          }
        }
      }
    });

    try {
      await _sendRaw(
        Uint8List.fromList(<int>[
          0xF0, 0x43, 0x20 | (_deviceId & 0x0F), 0x7F, 0x16, 0x20, 0x00, 0x00, 0xF7,
        ]),
      );
      await Future<void>.delayed(const Duration(milliseconds: 90));
      for (var p = 0; p < 12; p++) {
        await _sendRaw(
          Uint8List.fromList(<int>[
            0xF0, 0x43, 0x20 | (_deviceId & 0x0F), 0x7F, 0x16, 0x21, p, 0x00, 0xF7,
          ]),
        );
        await Future<void>.delayed(const Duration(milliseconds: 55));
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    } finally {
      await sub.cancel();
    }
    return (name: receivedName, pads: pads);
  }

  /// Backward-compatible helper for 4-parameter pad sliders.
  Future<void> sendLivePadParameter(
    DrumPad pad,
    PadParamKind kind,
    PadParameters params,
  ) async {
    if (!isOutConnected || _isTransferring) return;
    final sysex = buildPadParamChangeSysex(
      pad,
      kind,
      params,
      device: _deviceId,
    );
    try {
      await _sendRaw(sysex);
      _lastLiveParamStatus =
          'Sent ${pad.label} ${_paramKindLabel(kind)} to ${_connectedOutPort!.name}';
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = 'Live MIDI send failed: $e';
      notifyListeners();
    }
  }

  String _paramKindLabel(PadParamKind kind) {
    switch (kind) {
      case PadParamKind.volume:
        return 'Volume';
      case PadParamKind.tuning:
        return 'Tuning';
      case PadParamKind.pan:
        return 'Pan';
      case PadParamKind.decay:
        return 'Decay';
    }
  }

  /// Pull the currently active kit from the DTX-700 Edit Buffer using the 153
  /// SysEx Bulk Dump Requests.
  Future<MidiTransferResult> receiveCurrentKit({
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT (and MIDI IN) port first.',
      );
    }

    _isTransferring = true;
    notifyListeners();

    try {
      final record = await _receiveSingleKitFromEditBuffer(
        onSubProgress: (p, done, total) {
          onProgress(p, 'Receiving kit packets ($done / $total)...');
        },
        isCancelled: isCancelled,
      );

      if (isCancelled()) {
        return const MidiTransferResult(
          success: false,
          message: 'Receive cancelled.',
        );
      }
      if (record == null) {
        return const MidiTransferResult(
          success: false,
          message:
              'No kit data received from Yamaha DTX700. Check MIDI IN/OUT '
              'routing (or qpwgraph) and MIDI Device ID.',
        );
      }

      final kitName = readKitName(record);
      return MidiTransferResult(
        success: true,
        message:
            'Received current kit "$kitName" from ${connectedPort?.name ?? 'MIDI'}.',
        singleKitRecord: record,
        kitsTransferred: 1,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Receive failed: $e',
      );
    } finally {
      _isTransferring = false;
      notifyListeners();
    }
  }

  /// Pull all 60 User Kits (U01–U60) from the connected Yamaha DTX-700 module
  /// via User Kit Patch Select + SysEx Bulk Dump Request.
  Future<MidiTransferResult> receiveUserKits({
    int kitCount = 60,
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT (and MIDI IN) port first.',
      );
    }

    _isTransferring = true;
    notifyListeners();

    try {
      final records = <Uint8List>[];
      for (var kitIndex = 0; kitIndex < kitCount; kitIndex++) {
        if (isCancelled()) {
          return MidiTransferResult(
            success: false,
            message:
                'Receive cancelled after ${records.length} of $kitCount kits.',
            kitsTransferred: records.length,
          );
        }

        final kitLabel = formatKitNumber(kitIndex);
        onProgress(
          kitIndex / kitCount,
          'Selecting $kitLabel (${kitIndex + 1} / $kitCount)...',
        );

        for (final msg in buildUserKitSelectMidi(kitIndex)) {
          await _sendRaw(msg);
        }
        if (patchSelectDelay > Duration.zero) {
          await Future<void>.delayed(patchSelectDelay);
        }

        final record = await _receiveSingleKitFromEditBuffer(
          onSubProgress: (subProgress, _, __) {
            final overall = (kitIndex + subProgress) / kitCount;
            onProgress(
              overall.clamp(0.0, 1.0),
              'Receiving $kitLabel (${kitIndex + 1} / $kitCount)...',
            );
          },
          isCancelled: isCancelled,
        );

        if (isCancelled()) {
          return MidiTransferResult(
            success: false,
            message:
                'Receive cancelled after ${records.length} of $kitCount kits.',
            kitsTransferred: records.length,
          );
        }
        if (record == null) {
          return MidiTransferResult(
            success: false,
            message:
                'Timed out waiting for $kitLabel from ${connectedPort?.name ?? 'MIDI'}. '
                'Check MIDI IN/OUT connection and Device ID.',
            kitsTransferred: records.length,
          );
        }

        records.add(record);
      }

      onProgress(
        1.0,
        'Received all $kitCount User Kits (U01–${formatKitNumber(kitCount - 1)})',
      );
      final container = Kit700Container(
        Uint8List.fromList(kDefaultKit700Header),
        records,
      );
      return MidiTransferResult(
        success: true,
        message:
            'Received $kitCount User Kits (U01–${formatKitNumber(kitCount - 1)}) '
            'from ${connectedPort?.name ?? 'MIDI'}.',
        container: container,
        kitsTransferred: kitCount,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Receive failed: $e',
      );
    } finally {
      _isTransferring = false;
      notifyListeners();
    }
  }

  Future<Uint8List?> _receiveSingleKitFromEditBuffer({
    required void Function(double progress, int sent, int total) onSubProgress,
    required bool Function() isCancelled,
  }) async {
    final collected = <DtxSysex>[];
    var sawTerminal = false;
    final terminalCompleter = Completer<void>();

    final splitter = SysexSplitter(
      onMessage: (msg) {
        if (msg.kind != SysexKind.dump) return;
        if (!verifyChecksum(msg)) return;
        collected.add(msg);
        if ((msg.address & 0xFF0000) == BulkRequestBuilder.terminalBase) {
          sawTerminal = true;
          if (!terminalCompleter.isCompleted) {
            terminalCompleter.complete();
          }
        }
      },
    );

    final sub = _transport.incomingBytes.listen(splitter.add);
    try {
      final addresses = BulkRequestBuilder.editBufferRequestAddresses();
      final total = addresses.length;

      for (var i = 0; i < total; i++) {
        if (isCancelled()) return null;
        final req = buildHardwareBulkRequest(addresses[i], device: _deviceId);
        await _sendRaw(req);
        if (i % 8 == 0 || i == total - 1) {
          onSubProgress((i + 1) / total * 0.9, i + 1, total);
        }
        if (requestPacing > Duration.zero) {
          await Future<void>.delayed(requestPacing);
        }
      }

      if (!sawTerminal && !isCancelled()) {
        try {
          await terminalCompleter.future.timeout(kitReplyTimeout);
        } on TimeoutException {
          // Proceed if valid messages were collected; otherwise fail below.
        }
      }

      if (collected.isEmpty) {
        return null;
      }

      onSubProgress(1.0, total, total);
      return encodeKitRecord(collected);
    } finally {
      unawaited(sub.cancel());
    }
  }

  /// Transmit a single kit record to the connected DTX-700.
  Future<MidiTransferResult> transmitKit(
    Uint8List record, {
    int? targetKitIndex,
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT port first.',
      );
    }

    final frames = extractKitSysexFrames(record, device: _deviceId);
    if (frames.isEmpty) {
      return const MidiTransferResult(
        success: false,
        message: 'Selected kit contains no valid SysEx data to transmit.',
      );
    }

    _isTransferring = true;
    notifyListeners();

    try {
      final kitName = readKitName(record);
      if (targetKitIndex != null) {
        onProgress(0.02, 'Selecting ${formatKitNumber(targetKitIndex)}...');
        for (final msg in buildUserKitSelectMidi(targetKitIndex)) {
          await _sendRaw(msg);
        }
        if (patchSelectDelay > Duration.zero) {
          await Future<void>.delayed(patchSelectDelay);
        }
      }

      final total = frames.length;
      for (var i = 0; i < total; i++) {
        if (isCancelled()) {
          return const MidiTransferResult(
            success: false,
            message: 'Transmit cancelled.',
          );
        }
        await _sendRaw(frames[i]);
        if (i % 6 == 0 || i == total - 1) {
          onProgress(
            (i + 1) / total,
            'Sending "$kitName" (${i + 1} / $total packets)...',
          );
        }
        if (transmitPacing > Duration.zero) {
          await Future<void>.delayed(transmitPacing);
        }
      }

      return MidiTransferResult(
        success: true,
        message: 'Transmitted kit "$kitName" to ${_connectedOutPort!.name}.',
        kitsTransferred: 1,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Transmit failed: $e',
      );
    } finally {
      _isTransferring = false;
      notifyListeners();
    }
  }

  /// Transmit an entire `.kit700` library (up to 60 User Kits U01–U60).
  Future<MidiTransferResult> transmitBank(
    Kit700Container container, {
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT port first.',
      );
    }
    if (container.records.isEmpty) {
      return const MidiTransferResult(
        success: false,
        message: 'No kits loaded to transmit.',
      );
    }

    _isTransferring = true;
    notifyListeners();

    try {
      final totalKits = container.records.length;
      for (var k = 0; k < totalKits; k++) {
        if (isCancelled()) {
          return MidiTransferResult(
            success: false,
            message: 'Transmit cancelled after $k of $totalKits kits.',
            kitsTransferred: k,
          );
        }

        final kitNumber = formatKitNumber(k);
        final kitName = readKitName(container.records[k], fallbackIndex: k);
        onProgress(
          k / totalKits,
          'Transmitting $kitNumber · $kitName (${k + 1} / $totalKits)...',
        );

        for (final msg in buildUserKitSelectMidi(k)) {
          await _sendRaw(msg);
        }
        if (patchSelectDelay > Duration.zero) {
          await Future<void>.delayed(patchSelectDelay);
        }

        final frames = extractKitSysexFrames(
          container.records[k],
          device: _deviceId,
        );
        for (var i = 0; i < frames.length; i++) {
          if (isCancelled()) {
            return MidiTransferResult(
              success: false,
              message: 'Transmit cancelled after $k of $totalKits kits.',
              kitsTransferred: k,
            );
          }
          await _sendRaw(frames[i]);
          if (i % 15 == 0 || i == frames.length - 1) {
            final overall = (k + (i + 1) / frames.length) / totalKits;
            onProgress(
              overall.clamp(0.0, 1.0),
              'Transmitting $kitNumber · $kitName (${k + 1} / $totalKits)...',
            );
          }
          if (transmitPacing > Duration.zero) {
            await Future<void>.delayed(transmitPacing);
          }
        }
      }

      onProgress(1.0, 'All $totalKits kits transmitted');
      return MidiTransferResult(
        success: true,
        message:
            'Transmitted $totalKits kits (U01–${formatKitNumber(totalKits - 1)}) '
            'to ${_connectedOutPort!.name}.',
        kitsTransferred: totalKits,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Transmit failed: $e',
      );
    } finally {
      _isTransferring = false;
      notifyListeners();
    }
  }

  /// Receive System / Utility memory block (`0x000000`..`0x000500`) as raw `.syx`.
  Future<MidiTransferResult> receiveSystemDump({
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    return _receiveAddressRangeDump(
      label: 'System / Utility',
      addresses: const <int>[
        0x000000,
        0x000100,
        0x000200,
        0x000300,
        0x000400,
        0x000500,
      ],
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  /// Receive all 20 Trigger Setups (`01`–`20`, `0x020000`..`0x021300`) as raw `.syx`.
  Future<MidiTransferResult> receiveTriggerSetups({
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    final addrs = <int>[
      for (var i = 0; i < 20; i++) 0x020000 + (i << 8),
    ];
    return _receiveAddressRangeDump(
      label: 'Trigger Setups (01–20)',
      addresses: addrs,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  Future<MidiTransferResult> _receiveAddressRangeDump({
    required String label,
    required List<int> addresses,
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT (and MIDI IN) port first.',
      );
    }
    _isTransferring = true;
    notifyListeners();

    final collected = <DtxSysex>[];
    final splitter = SysexSplitter(
      onMessage: (msg) {
        if (msg.kind == SysexKind.dump && verifyChecksum(msg)) {
          collected.add(msg);
        }
      },
    );
    final sub = _transport.incomingBytes.listen(splitter.add);
    try {
      for (var i = 0; i < addresses.length; i++) {
        if (isCancelled()) {
          return MidiTransferResult(
            success: false,
            message: 'Receive $label cancelled.',
          );
        }
        onProgress(
          (i + 1) / addresses.length * 0.85,
          'Requesting $label (${i + 1}/${addresses.length})...',
        );
        await _sendRaw(buildHardwareBulkRequest(addresses[i], device: _deviceId));
        if (requestPacing > Duration.zero) {
          await Future<void>.delayed(requestPacing);
        }
      }
      if (kitReplyTimeout > Duration.zero) {
        await Future<void>.delayed(
          Duration(
            milliseconds: (kitReplyTimeout.inMilliseconds ~/ 3).clamp(80, 500),
          ),
        );
      }
      onProgress(1.0, '$label receive finished (${collected.length} packets)');
      if (collected.isEmpty) {
        return MidiTransferResult(
          success: false,
          message:
              'Tidak ada paket $label yang diterima dari modul (cek MIDI IN/OUT & Device ID).',
        );
      }
      final raw = encodeKitRecord(collected);
      return MidiTransferResult(
        success: true,
        message:
            'Berhasil menerima $label (${collected.length} paket, ${raw.length} byte).',
        rawSysexBytes: raw,
        kitsTransferred: 1,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Receive $label failed: $e',
      );
    } finally {
      unawaited(sub.cancel());
      _isTransferring = false;
      notifyListeners();
    }
  }

  /// Transmit any raw `.syx` SysEx dump file (Single Kit, System, Trigger, etc.).
  Future<MidiTransferResult> transmitRawSysex(
    Uint8List rawSyx, {
    String label = 'SysEx',
    required void Function(double progress, String status) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (!isOutConnected) {
      return const MidiTransferResult(
        success: false,
        message: 'Connect a MIDI OUT port first.',
      );
    }
    final frames = extractKitSysexFrames(rawSyx, device: _deviceId);
    if (frames.isEmpty) {
      return const MidiTransferResult(
        success: false,
        message: 'File .syx tidak berisi paket SysEx F0..F7 yang valid.',
      );
    }
    _isTransferring = true;
    notifyListeners();
    try {
      for (var i = 0; i < frames.length; i++) {
        if (isCancelled()) {
          return MidiTransferResult(
            success: false,
            message: 'Transmit $label cancelled.',
          );
        }
        await _sendRaw(frames[i]);
        if (i % 6 == 0 || i == frames.length - 1) {
          onProgress(
            (i + 1) / frames.length,
            'Sending $label (${i + 1}/${frames.length})...',
          );
        }
        if (transmitPacing > Duration.zero) {
          await Future<void>.delayed(transmitPacing);
        }
      }
      return MidiTransferResult(
        success: true,
        message: 'Transmitted $label (${frames.length} paket SysEx).',
        kitsTransferred: 1,
      );
    } catch (e) {
      return MidiTransferResult(
        success: false,
        message: 'Transmit $label failed: $e',
      );
    } finally {
      _isTransferring = false;
      notifyListeners();
    }
  }
}
