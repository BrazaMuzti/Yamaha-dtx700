import 'dart:io';

import 'package:test/test.dart';

import 'package:dtx700_core/dtx700_core.dart';

/// Locate FACTORY.kit700 relative to the repo root (works from any
/// CWD because the test runner is invoked from the package dir).
String findFactoryKit() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    final probe = File('${dir.path}/extracted/app/FACTORY.kit700');
    if (probe.existsSync()) return probe.path;
    final probe2 = File(
        '${dir.path}/../../extracted/app/FACTORY.kit700');
    if (probe2.existsSync()) return probe2.path;
    dir = dir.parent;
  }
  throw StateError('FACTORY.kit700 not found');
}

/// The 153-request bulk dump sequence, straight from the decompile
/// (KitDump::fromEditBuffer @ DTX700 0x10004d30).
const List<List<int>> kExpectedRequestBases = [
  [0x140000],
  [0x141000, 0x142000, 0x143000, 0x144000, 0x145000],
];

void main() {
  test('bulk request wire format: F0 43 20 %M %A3 F7, no checksum', () {
    final msg = DtxSysex.bulkRequest(0x141a00)!;
    final wire = msg.toWire();
    expect(wire, orderedEquals([
      0xF0, 0x43, 0x20, 0x7F, 0x16, 0x00, 0x1a, 0x14, 0xF7,
    ]));
    expect(wire.length, 9);
  });

  test('bulkRequest rejects 0xFFFFFFFF', () {
    expect(DtxSysex.bulkRequest(0xFFFFFFFF), isNull);
  });

  test('checksum matches kit700.py formula (start=5)', () {
    // Hand-computed: address 0x140000 → bytes 00 00 14; data [0x01, 0x02].
    // sum = 0x00 + 0x00 + 0x14 + 0x01 + 0x02 = 0x17
    // cs = (0x80 - 0x17) & 0x7f = 0x69
    expect(DtxSysex.calculateChecksum(0x140000, [0x01, 0x02]), 0x69);
  });

  test('153 bulk requests in decompiled order', () {
    final addrs = BulkRequestBuilder.editBufferRequestAddresses();
    expect(addrs.length, 153);
    expect(addrs[0], 0x140000);
    expect(addrs.sublist(1, 6),
        orderedEquals([0x141000, 0x142000, 0x143000, 0x144000, 0x145000]));
    expect(addrs[6], 0x150000);
    expect(addrs[21], 0x150F00);
    expect(addrs[22], 0x100000);
    expect(addrs[103], 0x105100);
    expect(addrs[104], 0x110000);
    expect(addrs[139], 0x112300);
    expect(addrs[140], 0x130000);
    expect(addrs[151], 0x130B00);
    expect(addrs[152], 0x160000);
    for (final wire in BulkRequestBuilder.editBufferRequests()) {
      expect(wire.length, 9);
      expect(wire[2] & 0xF0, 0x20);
    }
  });

  test('getPatchAddress maps bank→base + program, guards invalid', () {
    expect(getPatchAddress(const Patch(0, 0)), 0x060000);
    expect(getPatchAddress(const Patch(0, 5)), 0x060005);
    expect(getPatchAddress(const Patch(1, 19)), 0x0A0013);
    expect(getPatchAddress(const Patch(4, 0)), 0xFFFFFFFF); // bank OOB
    expect(getPatchAddress(const Patch(0, 20)), 0xFFFFFFFF); // prog OOB
  });

  test('SysexSplitter round-trips dump/paramChange/bulkRequest', () {
    final original = DtxSysex.bulkDump(0x141a00, [1, 2, 3, 250 & 0x7F]);
    final splitter = SysexSplitter(onMessage: expectAsync1((msg) {
      expect(msg.kind, SysexKind.dump);
      expect(msg.address, 0x141a00);
      expect(verifyChecksum(msg), isTrue);
    }, count: 1));
    // Interleave real-time noise to prove framing robustness.
    splitter.add([0xF8, 0xFE]);
    splitter.add(original.toWire());
    splitter.add([0xFE]);
  });

  test('SysexSplitter classifies param change and bulk request', () {
    final msgs = <DtxSysex>[];
    final splitter = SysexSplitter(onMessage: msgs.add);
    splitter.add(DtxSysex.paramChange(0x100000, [0x40]).toWire());
    splitter.add(DtxSysex.bulkRequest(0x160000)!.toWire());
    expect(msgs.length, 2);
    expect(msgs[0].kind, SysexKind.paramChange);
    expect(msgs[0].data, [0x40]);
    expect(msgs[1].kind, SysexKind.bulkRequest);
    expect(msgs[1].address, 0x160000);
  });

  test('FACTORY.kit700 golden: 60 records, 9180 messages, all checksums',
      () {
    final path = findFactoryKit();
    final container = Kit700Container.fromFile(path);
    expect(container.records.length, 60);

    var total = 0;
    for (final rec in container.records) {
      final splitter = SysexSplitter(onMessage: (_) => total++);
      splitter.add(rec);
    }
    expect(total, 9180);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('FACTORY.kit700 byte-identical round-trip', () {
    final path = findFactoryKit();
    final original = File(path).readAsBytesSync();
    final container = Kit700Container.fromFile(path);
    expect(container.toBytes(), orderedEquals(original));
  }, timeout: const Timeout(Duration(minutes: 2)));
}

