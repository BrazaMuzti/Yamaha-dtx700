# DTX-700 SysEx / Bulk-Dump Protocol — Recovered Specification

Source: reverse-engineering of `DTX700.dll` + `jmidi.dll` (John Melas DTX700 Tools v1.0),
via Ghidra headless decompilation.

## 1. Message framing (Sysex class, jmidi.dll)

Every message: `F0 43 0c 7F 16 <addr_lo> <addr_mid> <addr_hi> <data...> <cs> F7`

| idx | value  | meaning                                                            |
|-----|--------|--------------------------------------------------------------------|
| 0   | `F0`   | SysEx start (`Sysex::isSysex` @ jmidi 0x100262c0)                  |
| 1   | `0x43` | Yamaha manufacturer ID                                             |
| 2   | `0x0c` | device number `0n` (channel `n` in low nibble)                     |
| 3   | `0x7F` | group (device) — checked by `DTX_Sysex::getModelId`                |
| 4   | `0x16` | model ID — `getModelId` returns `"7F 16"` → `getModel` → `"DTX"`   |
| 5-7 |        | 24-bit address, **little-endian on the wire** (lo, mid, hi)        |
| 8.. |        | parameter data (already expanded to 7-bit bytes — see §3)          |
| -2  |        | checksum (§2)                                                      |
| -1  | `F7`   | EOX                                                                |

`Sysex` object layout (offsets used by jmidi.dll):
- `+0x00` vtable
- `+0x0c` `type` (vtable slot; -1 = invalid, `Sysex::isValid`)
- `+0x10` `address` (`Sysex::getAddress`, jmidi 0x1000c6f0)
- `+0x14` data pointer
- `+0x18` data size

`BulkDump` = `QList<Sysex*>` at +0x04 plus `MidiDevice*` at +0x14
(`BulkDump::device` @ jmidi 0x100948a0).

## 2. Checksum (Sysex::CalculateChecksum @ jmidi 0x10026660)

    cs = (0x80 - (sum(bytes[start .. size-2]) & 0x7f)) & 0x7f

- `start` is passed by each subclass; for DTX bulk dumps `start = 5`
  (first address byte). **Empirically verified: 9180/9180 messages in FACTORY.kit700.**
- Written at `size-2` by `SetChecksum`/`UpdateChecksum` (jmidi 0x100266f0 / 0x100271d0).

## 3. Data encoding (Sysex::ReadData / WriteData @ jmidi 0x10026740 / 0x10026790)

Two encodings, selected by `MidiParam::isNibbles` (flag at param+0x04):
- 7-bit mode (nibbles=false): byte i is `(value >> (i*7)) & 0x7f`,
  shift starts at `n*7` and decrements (MSB-first packing).
- nibble mode (nibbles=true): byte i is `(value >> (i*4)) & 0x0f`,
  shift starts at `n*4` and decrements.
`MidiParam::calculateMaximum` = `(1<<n*7)-1` or `(1<<n*4)-1` accordingly.
The `.kit700` file stores the already-expanded bytes (one byte per data byte).

## 4. Address space (from KitDump::fromEditBuffer @ DTX700 0x10004d30)

24-bit device addresses; on the wire stored lo..hi, i.e. `0x141a00` → bytes `00 1a 14`.

| base      | contents                                                              |
|-----------|-----------------------------------------------------------------------|
| `0x140000`| kit header/main block (60 msgs of len 16 @ 0x140400)                  |
| `0x141000`| … `0x145000` (step +0x1000 each): pad/voice common blocks             |
| `0x150000`..`0x150E00` (step 0x100): per-note voice parameter blocks (960 msgs) |
| `0x100000`..`0x105200` (step 0x100): extra blocks                              |
| `0x110000`..`0x112400` (step 0x100): extra blocks                              |
| `0x130000`..`0x130C00` (step 0x100): extra blocks                              |
| `0x160000`| terminal block (must succeed, else dump discarded)                    |

## 5. .kit700 file format (container)

**NOT a raw SysEx concatenation** — it is a length-prefixed container:

    [12-byte header]   06 44 54 58 37 30 30 01 7d 3c 00 00   (06 "DTX700" 01 …)
    [record] x 60:     00 <u32le size> <size bytes = concatenated raw SysEx>
    [trailer]          00

Each record holds one kit (FACTORY.kit700: 153 messages, 6756 bytes per record).
Within a record, messages are plain `F0 … F7`, already 7-bit expanded.
`BulkDump::fromBuffer` (jmidi 0x1000dcb0) scans for `F7` terminators and hands
each slice to a `Sysex` object; invalid slices (`Sysex::type()==-1`) are rejected.
`BulkDump::fromFile`/`toFile` (0x1000c240/0x1000c2e0) wrap this with QFile I/O.

FACTORY.kit700 (405,673 bytes) parses into **60 records / 9180 messages**, all
checksum-valid, and round-trips byte-identically (see `kit700.py`).

## 6. Bulk dump-request (DTX_Sysex::setBulkRequest @ DTX700 0x10003f20) — **VERIFIED**

    F0 43 2n 7F 16 <addr_lo> <addr_mid> <addr_hi> F7   (9 bytes, NO CHECKSUM)

- byte 2 = `0x20 | device` (vs `0x0n` for normal messages, `0x1n` for
  `setParamChange` `F0 43 1n 7F 16 %A3 %D F7`, `0x0n` for `setBulkDump`
  `F0 43 0n 7F 16 %A3 %D *5 F7` — the only one carrying a checksum).
- Format string in decompile: `"F0 43 20 %M %A3 F7"` (`%M` expands to the
  two-byte `7F 16` sub-status + DTX-700 model ID, `%A3` = 3 address bytes
  lo..hi — hence 9 bytes on the wire). `param_1 == 0xffffffff` → rejected.

### Request sequence (KitDump::fromEditBuffer @ 0x10004d30) — exact order

| #      | request addr base          | step   | count | block                        |
|--------|----------------------------|--------|-------|------------------------------|
| 1      | `0x140000`                 | —      | 1     | kit main (`receiveFrom`)     |
| 2–6    | `0x141000`..`0x145000`     | 0x1000 | 5     | pad/voice common             |
| 7–22   | `0x150000`..`0x150F00`     | 0x100  | 16    | per-note voice params        |
| 23–104 | `0x100000`..`0x105100`     | 0x100  | 82    | 0x100000 block               |
| 105–140| `0x110000`..`0x112300`     | 0x100  | 36    | 0x110000 block               |
| 141–152| `0x130000`..`0x130B00`     | 0x100  | 12    | 0x130000 block               |
| 153    | `0x160000`                 | —      | 1     | terminal (must succeed)      |

**Total = 153 requests**, matching 153 messages per kit record in
FACTORY.kit700 (9180 messages / 60 kits). All loops are do-while, i.e.
inclusive of the upper bound minus step: `uVar3 < 0x151000` etc.

### Response semantics

The device replies with the messages falling in each requested address
range — **one request may yield multiple response messages** (e.g.
`0x141000` returns `0x141a00`, `0x142600`, `0x142800`×2). The request
address therefore must NOT be assumed equal to the response address;
responses are reassembled by scanning for `F7` (`BulkDump::fromBuffer`),
checksum-validated (§2, start=5), and the `0x160000` terminal response
must be present or the whole dump is discarded.

| addr      | count | wire len | data len | role (inferred)                       |
|-----------|-------|----------|----------|----------------------------------------|
| 0x101a00  | 4920  | 38       | 31       | 0x100000 block, sub 0x1a00             |
| 0x111a00  | 2160  | 38       | 31       | 0x110000 block, sub 0x1a00             |
| 0x130e00  | 720   | 26       | 19       | 0x130000 block                         |
| 0x140400  | 60    | 16       |  9       | kit header (per kit #)                 |
| 0x141a00  | 60    | 38       | 31       | kit main (0x140000 base)               |
| 0x142600  | 60    | 50       | 43       | pad settings (0x141000 block)          |
| 0x142800  | 120   | 52       | 45       | pad settings, 2 msgs/kit               |
| 0x150e00  | 960   | 26       | 19       | per-note voice params                  |
| 0x16100a  | 60    | 1308     | 1301     | terminal block (0x160000)              |

The first message of each kit (addr 0x141a00) carries the kit name as
ASCII in the first 12 bytes of its data — matching
`DTX_Dump::nameSize() == 0xc` and `KitDump::paramName` →
`MidiParam(0x140000, 0xc, false)`.

## 7. Message flow (DTX700.dll)

- `DTX::initKit` (0x10002420): `PatchDump ctor` → `init` → `KitDump::toEditBuffer`
  (= `BulkDump::transmit` → `MidiDevice::bulkTransmit`).
- `KitDump::fromEditBuffer` (0x10004d30): `receiveFrom(0x140000)` then
  `appendFrom(...)` for the bases in §4 — a sequential bulk-request session.
- `KitDump::fromPatch/toPatch` (0x10004e10/0x10004e80): send a Patch
  (`MidiDevice::send`, mode 9), sleep 150 ms (`Sleep(0x96)`), then bulk-transfer.
- `DTX_Sysex::getBulkBaseAndOffset` (0x100043b0):
  `base = addr & 0xffff00`, `offset = addr & 0xff`.
- `DTX::getIndexedAddress` (0x100018d0): `addr = base + 2 + index*2`.
- `DTX::getPatchAddress` (0x10003a10): map bank/program through an internal
  QMap to a base address, then add program number.

## 8. MidiParam layout (jmidi.dll)

| offset | field                                   |
|--------|-----------------------------------------|
| +0x00  | size (bytes; min 1)                     |
| +0x04  | nibbles flag (0 = 7-bit, 1 = nibble)    |
| +0x08  | QString name                            |
| +0x0c  | address offset (relative)               |
| +0x10  | address base                            |
| +0x14  | controller number (-1 = none)           |
| +0x18  | MIDI channel                            |
| +0x1c  | extra flag                              |

`address()` = `base + offset`; `isSysex()` = `address() != -1`;
`isPatch()` = both address and controller are -1.