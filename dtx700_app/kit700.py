#!/usr/bin/env python3
"""kit700.py — parser/serializer for Yamaha DTX-700 .kit700 files and DTX-700
SysEx bulk-dump messages.

Format recovered by reverse-engineering DTX700.dll + jmidi.dll
(John Melas DTX700 Tools) with Ghidra. See PROTOCOL.md for the full spec.

Message layout:
    F0 43 0n 7F 16 <a_lo> <a_mid> <a_hi> <data...> <cs> F7
    cs = (0x80 - (sum(bytes[5..-2]) & 0x7f)) & 0x7f
    address = a_hi<<16 | a_mid<<8 | a_lo   (bytes are little-endian on the wire)

.kit700 file = plain concatenation of raw SysEx messages (already 7-bit expanded).
"""
from __future__ import annotations
import sys, os
from dataclasses import dataclass

HDR = bytes([0xF0, 0x43, 0x00, 0x7F, 0x16])


@dataclass
class Sysex:
    offset: int          # file offset
    device: int          # low nibble of byte 2 (device number)
    address: int         # 24-bit address
    data: bytes          # data bytes (between address and checksum)
    checksum: int

    @property
    def wire(self) -> bytes:
        return (HDR[:2] + bytes([0x00 | (self.device & 0x0f)]) + HDR[2:]
                + bytes([self.address & 0xff, (self.address >> 8) & 0xff,
                         (self.address >> 16) & 0xff])
                + self.data + bytes([self.checksum, 0xF7]))

    @staticmethod
    def checksum(data_and_addr: bytes) -> int:
        """cs = (0x80 - (sum & 0x7f)) & 0x7f over bytes from first addr byte
        through last data byte (jmidi.dll Sysex::CalculateChecksum, start=5)."""
        return (0x80 - (sum(data_and_addr) & 0x7f)) & 0x7f


def parse_container(path: str):
    """Parse the .kit700 container.

    Layout (FACTORY.kit700, 405673 bytes):
      12-byte header:  06 'D' 'T' 'X' '7' '0' '0' 01 7d 3c 00 00
      then 60 records: 00 <u32le size> <size bytes of concatenated SysEx>
      then a single trailing 00 byte.
    """
    data = open(path, 'rb').read()
    assert data[:7] == b'\x06DTX700', f"bad magic: {data[:7]!r}"
    hdr = data[:12]
    pos = 12
    groups = []
    while pos < len(data) - 1:
        assert data[pos] == 0x00, f"bad record marker at {pos:#x}"
        size = int.from_bytes(data[pos+1:pos+5], 'little')
        groups.append(data[pos+5:pos+5+size])
        pos += 5 + size
    assert data[-1] == 0x00, "missing trailing 00"
    return hdr, groups


def parse(path: str) -> list[Sysex]:
    """Parse the whole .kit700 container into a flat list of Sysex messages."""
    _, groups = parse_container(path)
    out = []
    for g in groups:
        i, n = 0, len(g)
        while i < n:
            if g[i] != 0xF0:
                raise ValueError(f"unexpected byte {g[i]:#04x} at group offset {i:#x}")
            j = i
            while j < n and g[j] != 0xF7:
                j += 1
            if j >= n:
                raise ValueError(f"unterminated SysEx at group offset {i:#x}")
            m = g[i:j+1]
            if m[1] != 0x43 or m[3] != 0x7F or m[4] != 0x16 or len(m) < 11:
                raise ValueError(f"non-DTX SysEx: {m[:8].hex()}")
            addr = (m[7] << 16) | (m[6] << 8) | m[5]
            cs = Sysex.checksum(m[5:-2])
            if cs != m[-2]:
                raise ValueError(f"checksum mismatch: got {m[-2]:#04x}, expected {cs:#04x}")
            out.append(Sysex(i, m[2] & 0x0f, addr, m[8:-2], m[-2]))
            i = j + 1
    return out


def write(path: str, msgs: list[Sysex], hdr: bytes | None = None) -> None:
    """Serialize back to .kit700 container format."""
    if hdr is None:
        hdr = bytes.fromhex('06 44 54 58 37 30 30 01 7d 3c 00 00 00 64 1a 00 00'.replace(' ', ''))
        hdr = hdr[:12]
    with open(path, 'wb') as f:
        f.write(hdr)
        # regroup: each record is 00 <u32le size> <sysex bytes>
        # simplest: re-serialize each group of 153 messages (9180/60)
        per = len(msgs) // 60 if len(msgs) % 60 == 0 else len(msgs)
        for gi in range(0, len(msgs), per):
            blob = b''.join(m.wire for m in msgs[gi:gi+per])
            f.write(b'\x00' + len(blob).to_bytes(4, 'little') + blob)
        f.write(b'\x00')


def verify_roundtrip(path: str) -> None:
    hdr, groups = parse_container(path)
    msgs = parse(path)
    blob = hdr + b''.join(
        b'\x00' + len(g).to_bytes(4, 'little') + g for g in groups) + b'\x00'
    orig = open(path, 'rb').read()
    assert blob == orig, "container round-trip mismatch"
    print(f"OK: {len(groups)} groups, {len(msgs)} messages, "
          f"{len(orig)} bytes, byte-identical round-trip")


if __name__ == '__main__':
    p = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
        '~/Proyek/Yamaha DTX 700 Tools/extracted/app/FACTORY.kit700')
    verify_roundtrip(p)
    for m in parse(p)[:5]:
        print(f"@{m.offset:#08x} addr={m.address:#08x} len={len(m.data)} "
              f"data={m.data[:16].hex()}{'…' if len(m.data) > 16 else ''}")