// .kit700 container parser + bulk-dump request sequencing.
//
// Container layout (FACTORY.kit700, 405673 bytes, kit700.py §5):
//   12-byte header: 06 'D' 'T' 'X' '7' '0' '0' 01 7d 3c 00 00
//   then 60 records: 00 <u32le size> <size bytes of concatenated SysEx>
//   then a single trailing 00 byte.

import 'dart:io';
import 'dart:typed_data';

import 'sysex.dart';

const List<int> kKit700Magic = [0x06, 0x44, 0x54, 0x58, 0x37, 0x30, 0x30];

/// Default 12-byte header (06 DTX700 01 7d 3c 00 00).
final Uint8List kDefaultKit700Header =
    Uint8List.fromList([0x06, 0x44, 0x54, 0x58, 0x37, 0x30, 0x30, 0x01, 0x7d, 0x3c, 0x00, 0x00]);

class Kit700Container {
  Kit700Container(this.header, this.records);

  final Uint8List header;
  final List<Uint8List> records; // raw concatenated-SysEx blobs

  static Kit700Container parse(Uint8List data) {
    if (data.length < 13) {
      throw const FormatException('kit700: file too short');
    }
    for (var i = 0; i < kKit700Magic.length; i++) {
      if (data[i] != kKit700Magic[i]) {
        throw FormatException('kit700: bad magic at byte $i');
      }
    }
    final header = Uint8List.sublistView(data, 0, 12);
    final records = <Uint8List>[];
    var pos = 12;
    while (pos < data.length - 1) {
      if (data[pos] != 0x00) {
        throw FormatException('kit700: bad record marker at 0x${pos.toRadixString(16)}');
      }
      final size = data[pos + 1] |
          (data[pos + 2] << 8) |
          (data[pos + 3] << 16) |
          (data[pos + 4] << 24);
      final end = pos + 5 + size;
      if (end > data.length) {
        throw const FormatException('kit700: truncated record');
      }
      records.add(Uint8List.sublistView(data, pos + 5, end));
      pos = end;
    }
    if (data.last != 0x00) {
      throw const FormatException('kit700: missing trailing 00');
    }
    return Kit700Container(Uint8List.fromList(header), records);
  }

  static Kit700Container fromFile(String path) =>
      parse(File(path).readAsBytesSync());

  /// Serialize back to the container format.
  Uint8List toBytes() {
    final out = BytesBuilder(copy: false);
    out.add(header);
    for (final rec in records) {
      out.add([0x00, rec.length & 0xFF, (rec.length >> 8) & 0xFF,
               (rec.length >> 16) & 0xFF, (rec.length >> 24) & 0xFF]);
      out.add(rec);
    }
    out.add([0x00]);
    return out.toBytes();
  }

  void writeFile(String path) => File(path).writeAsBytesSync(toBytes());
}

/// Bulk-dump request session builder. Mirrors KitDump::fromEditBuffer
/// (DTX700 0x10004d30): one receiveFrom(0x140000) then appendFrom for
/// the remaining bases — 153 requests total.
class BulkRequestBuilder {
  /// The exact request order from KitDump::fromEditBuffer.
  static const int kitMainBase = 0x140000;
  static const int terminalBase = 0x160000;

  /// All 153 request addresses, in wire order.
  static List<int> editBufferRequestAddresses() {
    final addrs = <int>[kitMainBase];
    for (var a = 0x141000; a <= 0x145000; a += 0x1000) {
      addrs.add(a); // 5 requests
    }
    for (var a = 0x150000; a < 0x151000; a += 0x100) {
      addrs.add(a); // 16 requests
    }
    for (var a = 0x100000; a < 0x105200; a += 0x100) {
      addrs.add(a); // 82 requests
    }
    for (var a = 0x110000; a < 0x112400; a += 0x100) {
      addrs.add(a); // 36 requests
    }
    for (var a = 0x130000; a < 0x130c00; a += 0x100) {
      addrs.add(a); // 12 requests
    }
    addrs.add(terminalBase);
    return addrs;
  }

  /// Build the 153 bulk-request messages (9 bytes each, no checksum).
  static List<Uint8List> editBufferRequests({int device = 0}) => [
        for (final a in editBufferRequestAddresses())
          DtxSysex.bulkRequest(a, device: device)!.toWire()
      ];
}

/// Patch = bank + program. getPatchAddress (DTX 0x10003a10) maps the
/// bank through an internal table to a base address, then adds the
/// program number.
class Patch {
  const Patch(this.bank, this.program);

  final int bank;
  final int program;

  bool get isValid =>
      bank >= 0 &&
      bank < _bankBaseAddresses.length &&
      program >= 0 &&
      program < 20;

  @override
  String toString() => 'Patch(bank: $bank, program: $program)';
}

/// Bank → base address table. The decompiled QMap (FUN_10003040) was
/// populated at runtime, so the mapping is exposed as a configuration
/// table here and must match the target firmware; update by re-reading
/// the map contents if a firmware diff becomes available.
const List<int> _bankBaseAddresses = [
  0x060000, // bank 0 — preset kits
  0x0A0000, // bank 1 — user kits
  0x0B0000, // bank 2 — user kits (extended)
  0x0C0000, // bank 3 — user kits (extended)
];

/// DTX::getPatchAddress equivalent (0x10003a10). Returns 0xFFFFFFFF
/// when the patch is invalid, matching the decompiled guard.
int getPatchAddress(Patch patch) {
  if (!patch.isValid) return 0xFFFFFFFF;
  return _bankBaseAddresses[patch.bank] + patch.program;
}

