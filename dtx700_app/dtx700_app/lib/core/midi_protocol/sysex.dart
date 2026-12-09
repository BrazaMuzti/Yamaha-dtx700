// dtx700_core — SysEx message framing for the Yamaha DTX-700.
//
// Recovered from jmidi.dll / DTX700.dll (John Melas DTX700 Tools v1.0).
// See PROTOCOL.md §1–§3 for the full spec. All wire bytes are 7-bit
// expanded; addresses travel little-endian (lo, mid, hi).

import 'dart:typed_data';

const int kSysexStart = 0xF0;
const int kSysexEnd = 0xF7;
const int kYamahaId = 0x43;
const int kDtxGroupId = 0x7F;
const int kDtxModelId = 0x16;

/// Kinds of DTX-700 SysEx messages (high nibble of byte 2).
enum SysexKind {
  /// `0n` — data dump, carries checksum.
  dump,

  /// `1n` — parameter change: F0 43 1n %M %A3 %D F7 (no checksum).
  paramChange,

  /// `2n` — bulk dump request: F0 43 2n %M %A3 F7 (no checksum).
  bulkRequest,

  /// Unrecognized / vendor other.
  unknown,
}

/// A parsed DTX-700 System Exclusive message.
class DtxSysex {
  DtxSysex._({
    required this.kind,
    required this.device,
    required this.address,
    required this.data,
    required this.checksum,
  });

  final SysexKind kind;
  final int device;

  /// 24-bit address (hi<<16 | mid<<8 | lo).
  final int address;

  /// Data bytes between address and checksum (or address and F7 when
  /// no checksum is present).
  final Uint8List data;

  /// Checksum byte if present, else null.
  final int? checksum;

  /// Parameter change: `F0 43 1n <lo> <mid> <hi> <data...> F7`.
  /// No checksum (DTX_Sysex::setParamChange, "F0 43 10 %M %A3 %D F7").
  static DtxSysex paramChange(int address, List<int> data, {int device = 0}) {
    return DtxSysex._(
      kind: SysexKind.paramChange,
      device: device & 0x0F,
      address: address & 0xFFFFFF,
      data: Uint8List.fromList(data.map((b) => b & 0x7F).toList()),
      checksum: null,
    );
  }

  /// Bulk dump message (0n), computing the checksum over address+data
  /// with start=5 (Sysex::CalculateChecksum, jmidi 0x10026660).
  /// Verified against all 9180 messages of FACTORY.kit700.
  static DtxSysex bulkDump(int address, List<int> data, {int device = 0}) {
    return DtxSysex._(
      kind: SysexKind.dump,
      device: device & 0x0F,
      address: address & 0xFFFFFF,
      data: Uint8List.fromList(data.map((b) => b & 0x7F).toList()),
      checksum: calculateChecksum(address, data),
    );
  }

  /// Bulk dump request: F0 43 2n %M %A3 F7 (no checksum, no data).
/// Returns null for an invalid address (DTX_Sysex::getBulkRequest
/// guards with 0xFFFFFFFF, cf. getPatchAddress).
static DtxSysex? bulkRequest(int address, {int device = 0}) {
  if (address == 0xFFFFFFFF) return null;
  return DtxSysex._(
    kind: SysexKind.bulkRequest,
    device: device & 0x0F,
    address: address & 0xFFFFFF,
    data: Uint8List(0),
    checksum: null,
  );
}

/// cs = (0x80 - (sum & 0x7f)) & 0x7f over the three little-endian

  /// address bytes plus every data byte.
  static int calculateChecksum(int address, List<int> data) {
    var sum = (address & 0xFF) +
        ((address >> 8) & 0xFF) +
        ((address >> 16) & 0xFF);
    for (final b in data) {
      sum += b & 0x7F;
    }
    return (0x80 - (sum & 0x7F)) & 0x7F;
  }

  /// Serialize to wire bytes.
  Uint8List toWire() {
    final n = switch (kind) {
      // F0 43 2n 7F 16 A A A F7 (setBulkRequest: "F0 43 20 %M %A3 F7").
      SysexKind.bulkRequest => 9,
      // F0 43 1n 7F 16 A A A <d...> F7 (setParamChange, no checksum).
      SysexKind.paramChange => 9 + data.length,
      // F0 43 0n 7F 16 A A A <d...> cs F7 (setBulkDump, checksum over
      // address+data, start=5).
      SysexKind.dump => 10 + data.length,
      SysexKind.unknown => throw StateError('cannot serialize unknown'),
    };
    final out = Uint8List(n);
    var i = 0;
    out[i++] = kSysexStart;
    out[i++] = kYamahaId;
    out[i++] = (kind.index << 4) | device; // 0n / 1n / 2n
    out[i++] = kDtxGroupId;
    out[i++] = kDtxModelId;
    out[i++] = address & 0xFF;
    out[i++] = (address >> 8) & 0xFF;
    out[i++] = (address >> 16) & 0xFF;
    for (final b in data) {
      out[i++] = b & 0x7F;
    }
    if (kind == SysexKind.dump) {
      out[i++] = checksum ?? calculateChecksum(address, data);
    }
    out[i++] = kSysexEnd;
    assert(i == n);
    return out;
  }

  @override
  String toString() =>
      'DtxSysex(${kind.name} dev=$device addr=${address.toRadixString(16)} '
      'len=${data.length})';
}

/// Streaming parser that splits a byte stream on F0..F7 framing and
/// decodes DTX-700 messages. Mirrors DTX_Sysex::analyse (0x10003fc0)
/// semantics: framing-only classification; checksum verification is the
/// caller's job via [verifyChecksum].
class SysexSplitter {
  final List<int> _buf = [];
  final void Function(DtxSysex msg)? onMessage;

  /// Non-DTX SysEx (wrong group/model) surfaced here as raw bytes.
  final void Function(Uint8List raw)? onForeignSysex;

  SysexSplitter({this.onMessage, this.onForeignSysex});

  /// Feed raw MIDI bytes. Real-time bytes outside F0..F7 are ignored.
  void add(List<int> bytes) {
    for (final b in bytes) {
      if (b == kSysexStart) {
        _buf
          ..clear()
          ..add(b);
      } else if (_buf.isNotEmpty) {
        _buf.add(b);
        if (b == kSysexEnd) {
          _emit();
          _buf.clear();
        } else if (_buf.length > 4096) {
          _buf.clear(); // runaway framing guard
        }
      }
    }
  }

  void _emit() {
    final m = _buf;
    if (m.length < 8) return;
    if (m[1] != kYamahaId) {
      onForeignSysex?.call(Uint8List.fromList(m));
      return;
    }

    // Support both Yamaha DTX-700 native Model ID (`7F 16`) and Yamaha DTX
    // extended layer/control SysEx (`7F 1C 02`).
    final bool isNativeDtx700 =
        m[3] == kDtxGroupId && m[4] == kDtxModelId;
    final bool isExtendedDtx =
        m.length >= 10 && m[3] == kDtxGroupId && m[4] == 0x1C && m[5] == 0x02;
    if (!isNativeDtx700 && !isExtendedDtx) {
      onForeignSysex?.call(Uint8List.fromList(m));
      return;
    }

    final hiNib = m[2] & 0xF0;
    final device = m[2] & 0x0F;
    final addrOff = isExtendedDtx ? 6 : 5;
    final dataOff = addrOff + 3;
    if (m.length <= dataOff) return;
    final address = isExtendedDtx
        ? ((m[addrOff] << 16) | (m[addrOff + 1] << 8) | m[addrOff + 2])
        : ((m[7] << 16) | (m[6] << 8) | m[5]);

    switch (hiNib) {
      case 0x00: // dump: F0 43 0n <model> A A A data.. cs F7
        if (m.length < dataOff + 3) return;
        onMessage?.call(DtxSysex._(
          kind: SysexKind.dump,
          device: device,
          address: address,
          data: Uint8List.fromList(m.sublist(dataOff, m.length - 2)),
          checksum: m[m.length - 2],
        ));
        break;
      case 0x10: // param change, no checksum
        onMessage?.call(DtxSysex._(
          kind: SysexKind.paramChange,
          device: device,
          address: address,
          data: Uint8List.fromList(m.sublist(dataOff, m.length - 1)),
          checksum: null,
        ));
        break;
      case 0x20: // bulk request, no checksum, no data
        onMessage?.call(DtxSysex._(
          kind: SysexKind.bulkRequest,
          device: device,
          address: address,
          data: Uint8List(0),
          checksum: null,
        ));
        break;
      default:
        onForeignSysex?.call(Uint8List.fromList(m));
    }
  }
}

/// Checksum verifier for a received dump message (§2, start=5).
bool verifyChecksum(DtxSysex msg) {
  if (msg.kind != SysexKind.dump || msg.checksum == null) return false;
  return msg.checksum == DtxSysex.calculateChecksum(msg.address, msg.data);
}

