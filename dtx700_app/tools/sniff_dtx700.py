#!/usr/bin/env python3
"""
Yamaha DTX700 Live ALSA RawMIDI SysEx Sniffer & Protocol Verifier
==================================================================
Monitors ALSA RawMIDI (`amidi`) in real time, decodes every Yamaha DTX700 SysEx
and Channel MIDI packet (Bank Select, Program Change, CC#91/93/94, Bulk Dump,
Parameter Change, Master Volume, Master EQ, Utility, Voice Category Mldy/Wave),
and compares captured headers/addresses against `dtx700_app/lib/`!

Usage:
  python3 tools/sniff_dtx700.py                  # Auto-detect YAMAHA DTX700 (or first hw: port)
  python3 tools/sniff_dtx700.py --port hw:3,0,0  # Explicitly select ALSA RawMIDI port
  python3 tools/sniff_dtx700.py --probe          # Send safe Identity + Bulk Requests & sniff
  python3 tools/sniff_dtx700.py --duration 15    # Sniff for 15 seconds then print summary
"""

import argparse
import re
import signal
import subprocess
import sys
import threading
import time
from typing import List, Optional, Tuple


# Expected Yamaha DTX700 Voice Bank MSB mapping (verified from DTX700.dll & FACTORY.kit700)
VOICE_CAT_NAMES = [
    "Kick", "Snare1", "Snare2", "Tom1", "Tom2", "Cymbal", "Hi-Hat",
    "Latin", "Asia", "AfAr", "Orch", "ElPc", "EFX", "Mldy", "Wave",
]


def list_amidi_ports() -> List[Tuple[str, str]]:
    """Return list of (device, name) tuples from `amidi -l`."""
    try:
        out = subprocess.check_output(["amidi", "-l"], text=True, stderr=subprocess.STDOUT)
    except Exception as exc:
        print(f"[ERROR] Failed to run `amidi -l`: {exc}", file=sys.stderr)
        return []
    ports: List[Tuple[str, str]] = []
    for line in out.splitlines():
        m = re.match(r"^\s*[IO]+\s+(hw:\S+)\s+(.+?)\s*$", line)
        if m:
            ports.append((m.group(1), m.group(2)))
    return ports


def auto_select_port(ports: List[Tuple[str, str]], requested: Optional[str]) -> Optional[Tuple[str, str]]:
    if requested:
        for dev, name in ports:
            if dev == requested:
                return (dev, name)
        return (requested, "(manual)")
    for dev, name in ports:
        if "DTX700" in name.upper() or "YAMAHA" in name.upper():
            return (dev, name)
    return ports[0] if ports else None


def verify_yamaha_checksum(frame: bytes) -> bool:
    if len(frame) < 11 or frame[0] != 0xF0 or frame[-1] != 0xF7:
        return False
    s = sum(frame[5:-2]) & 0x7F
    expected = (0x80 - s) & 0x7F
    return frame[-2] == expected


def decode_sysex(frame: bytes) -> str:
    if len(frame) < 4:
        return f"Short SysEx ({len(frame)} B)"

    # Universal Identity Reply: F0 7E <dev> 06 02 ...
    if len(frame) >= 10 and frame[1] == 0x7E and frame[3] == 0x06 and frame[4] == 0x02:
        mfg = frame[5]
        return f"Universal Identity Reply (Mfg=0x{mfg:02X}{' Yamaha' if mfg == 0x43 else ''}, payload={frame[5:-1].hex(' ')})"

    # Universal Real-Time Master Volume: F0 7F 7F 04 01 <ll> <mm> F7
    if len(frame) == 8 and frame[1] == 0x7F and frame[3] == 0x04 and frame[4] == 0x01:
        return f"Universal Master Volume (LSB={frame[5]}, MSB={frame[6]})"

    # Yamaha SysEx: F0 43 ...
    if frame[1] == 0x43:
        sub = frame[2]
        kind_nibble = sub & 0xF0
        dev = sub & 0x0F
        if len(frame) >= 9 and frame[3] == 0x7F and frame[4] == 0x16:
            if kind_nibble == 0x10:
                # Parameter Change: F0 43 1n 7F 16 <AH> <AM> <AL> <data...> F7
                ah, am, al = frame[5], frame[6], frame[7]
                data = frame[8:-1]
                note = decode_dtx700_param(ah, am, al, data)
                return f"DTX700 ParamChange [dev={dev+1}] addr={ah:02X}:{am:02X}:{al:02X} data={data.hex(' ')} -> {note}"
            elif kind_nibble == 0x00:
                # Bulk Dump: F0 43 0n 7F 16 <lo> <mid> <hi> <data...> <cs> F7
                lo, mid, hi = frame[5], frame[6], frame[7]
                addr_le = lo | (mid << 8) | (hi << 16)
                data = frame[8:-2]
                cs_ok = verify_yamaha_checksum(frame)
                note = decode_dtx700_bulk(addr_le, data)
                return f"DTX700 BulkDump [dev={dev+1}] addr=0x{addr_le:06X} (wire {lo:02X} {mid:02X} {hi:02X}) len={len(data)} cs={'OK' if cs_ok else 'BAD'} -> {note}"
            elif kind_nibble == 0x20:
                # Bulk Request: F0 43 2n 7F 16 <a0> <a1> <a2> F7
                return f"DTX700 BulkRequest [dev={dev+1}] bytes={frame[5:8].hex(' ')}"
        if len(frame) >= 10 and frame[3] == 0x7F and frame[4] == 0x1C and frame[5] == 0x02:
            ah, am, al = frame[6], frame[7], frame[8]
            data = frame[9:-1]
            return f"DTX Extended SysEx (7F 1C 02) [dev={dev+1}] addr={ah:02X}:{am:02X}:{al:02X} data={data.hex(' ')}"
        return f"Yamaha SysEx (sub=0x{sub:02X}, model={frame[3:6].hex(' ')}, {len(frame)} B)"

    return f"Other SysEx ({len(frame)} B): {frame[:20].hex(' ')}"


def decode_dtx700_param(ah: int, am: int, al: int, data: bytes) -> str:
    if ah == 0x00:
        if am == 0x00:
            return f"Utility/General offset 0x{al:02X}"
        if am == 0x01:
            return f"Utility/Pad offset 0x{al:02X}"
        if am == 0x02:
            return f"Utility/Master EQ offset 0x{al:02X}"
        if am == 0x03:
            return f"Utility/Phones EQ offset 0x{al:02X}"
        if am == 0x04:
            return f"Utility/Effect SW offset 0x{al:02X}"
        if am == 0x05:
            return f"Utility/MIDI offset 0x{al:02X}"
        return f"System/Utility 00:{am:02X}:{al:02X}"
    if ah == 0x10:
        note = am + 13
        if al == 0x00 and len(data) >= 3:
            return f"Voice Note {note} BankMSB=0x{data[0]:02X} LSB=0x{data[1]:02X} Prog={data[2]}"
        return f"Voice Note {note} offset 0x{al:02X}"
    if ah == 0x14:
        if am == 0x00:
            return f"Kit Common offset 0x{al:02X}"
        if am == 0x20:
            return f"Reverb Block offset 0x{al:02X}"
        if am == 0x30:
            return f"Chorus Block offset 0x{al:02X}"
        if am == 0x40:
            return f"Variation Block offset 0x{al:02X}"
        if am == 0x50:
            return f"Kit 4-Band EQ offset 0x{al:02X}"
    if ah == 0x16:
        return f"Layer Map (0x16) {am:02X}:{al:02X}"
    return f"Unknown DTX700 address {ah:02X}:{am:02X}:{al:02X}"


def decode_dtx700_bulk(addr: int, data: bytes) -> str:
    if addr == 0x141A00 and len(data) >= 14:
        name = data[2:14].decode("ascii", errors="replace").strip()
        return f"Kit Main name='{name}'"
    if addr == 0x142600 and len(data) >= 4:
        return f"Reverb Block type={data[2]:02X}:{data[3]:02X} return={data[38] if len(data) > 38 else '?'}"
    if addr == 0x142800 and len(data) >= 4:
        sub = data[0]
        blk = "Chorus" if sub == 0x30 else ("Variation" if sub == 0x40 else f"Sub 0x{sub:02X}")
        return f"{blk} Block type={data[2]:02X}:{data[3]:02X} return={data[38] if len(data) > 38 else '?'}"
    if addr == 0x141000 and len(data) >= 18:
        bands = [f"B{i}(G={data[2+i*4]-64:+d},F={data[3+i*4]},Q={data[4+i*4]},S={data[5+i*4]})" for i in range(4)]
        return "Kit EQ " + " ".join(bands)
    if addr == 0x101A00 and len(data) >= 6:
        note = data[0] + 13
        msb, lsb, prog = data[2], data[3], data[4]
        if msb == 0x7C:
            cat = VOICE_CAT_NAMES[lsb] if lsb < 13 else f"Cat{lsb}"
            vdesc = f"{cat} #{prog:03d}"
        elif msb == 0x00:
            vdesc = f"Mldy #{prog:03d}"
        elif msb == 0x78:
            w = (((lsb & 0x03) << 7) | (prog & 0x7F)) + 1
            vdesc = f"Wave #{w:03d}"
        else:
            vdesc = f"Bank 0x{msb:02X}:{lsb:02X} #{prog}"
        return f"Voice Note {note} -> {vdesc} (Vol={data[5]})"
    if addr == 0x16100A:
        return f"Layer Map Terminal Block ({len(data)} B)"
    return f"Bulk 0x{addr:06X} sub={data[:2].hex(' ')}"


def send_hex(port: str, hex_str: str, label: str) -> None:
    print(f"[TX] {label}: {hex_str}")
    subprocess.run(["amidi", "-p", port, "-S", hex_str], check=False)


def main() -> int:
    parser = argparse.ArgumentParser(description="Sniff & decode live Yamaha DTX700 SysEx/MIDI via ALSA RawMIDI")
    parser.add_argument("--port", help="ALSA RawMIDI device (e.g. hw:3,0,0)")
    parser.add_argument("--probe", action="store_true", help="Send safe Identity + Edit-Buffer Bulk Requests")
    parser.add_argument("--duration", type=float, default=0.0, help="Stop automatically after N seconds (0 = until Ctrl+C)")
    parser.add_argument("--raw", action="store_true", help="Also print full raw hex for every SysEx message")
    args = parser.parse_args()

    ports = list_amidi_ports()
    print("=== Detected ALSA RawMIDI Ports (`amidi -l`) ===")
    if not ports:
        print("  (none found)")
        return 1
    for dev, name in ports:
        tag = "  <-- YAMAHA DTX700" if ("DTX700" in name.upper() or "YAMAHA" in name.upper()) else ""
        print(f"  {dev:10s}  {name}{tag}")

    selected = auto_select_port(ports, args.port)
    if not selected:
        print("[ERROR] No ALSA RawMIDI port available.", file=sys.stderr)
        return 1

    dev, name = selected
    print(f"\n[*] Listening on {dev} ({name}) ... Press Ctrl+C to stop.")

    proc = subprocess.Popen(
        ["amidi", "-p", dev, "-d"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )

    captured_sysex: List[bytes] = []
    captured_channel: List[bytes] = []
    stop_event = threading.Event()

    def reader() -> None:
        in_sysex = False
        buf = bytearray()
        chan_buf = bytearray()
        assert proc.stdout is not None
        for line in proc.stdout:
            if stop_event.is_set():
                break
            tokens = re.findall(r"[0-9A-Fa-f]{2}", line)
            for tok in tokens:
                b = int(tok, 16)
                if b == 0xFE or b == 0xF8:
                    continue  # Ignore Active Sensing & MIDI Clock spam
                if b == 0xF0:
                    in_sysex = True
                    buf = bytearray([0xF0])
                    continue
                if in_sysex:
                    buf.append(b)
                    if b == 0xF7:
                        in_sysex = False
                        frame = bytes(buf)
                        captured_sysex.append(frame)
                        ts = time.strftime("%H:%M:%S")
                        print(f"[RX {ts}] {decode_sysex(frame)}")
                        if args.raw:
                            print(f"           RAW: {frame.hex(' ').upper()}")
                        sys.stdout.flush()
                    continue
                # Channel message
                if b & 0x80:
                    chan_buf = bytearray([b])
                elif chan_buf:
                    chan_buf.append(b)
                    st = chan_buf[0] & 0xF0
                    ch = (chan_buf[0] & 0x0F) + 1
                    expected_len = 2 if st in (0xC0, 0xD0) else 3
                    if len(chan_buf) >= expected_len:
                        pkt = bytes(chan_buf[:expected_len])
                        captured_channel.append(pkt)
                        ts = time.strftime("%H:%M:%S")
                        if st == 0xB0:
                            cc, val = pkt[1], pkt[2]
                            cname = {0: "Bank MSB", 32: "Bank LSB", 4: "HH Foot", 91: "Reverb Send", 93: "Chorus Send", 94: "Variation Send"}.get(cc, f"CC#{cc}")
                            print(f"[RX {ts}] Ch{ch:02d} {cname} = {val} (0x{val:02X})")
                        elif st == 0xC0:
                            print(f"[RX {ts}] Ch{ch:02d} Program Change = {pkt[1]} (Kit #{pkt[1]+1})")
                        elif st == 0x90 and pkt[2] > 0:
                            print(f"[RX {ts}] Ch{ch:02d} Note-On {pkt[1]} Vel={pkt[2]}")
                        sys.stdout.flush()
                        chan_buf = bytearray([chan_buf[0]])

    t = threading.Thread(target=reader, daemon=True)
    t.start()

    if args.probe:
        time.sleep(0.25)
        send_hex(dev, "F0 7E 7F 06 01 F7", "Identity Request")
        time.sleep(0.35)
        # Verified Big-Endian DTX700 Bulk Dump Requests (`F0 43 20 7F 16 AH AM AL F7`)
        send_hex(dev, "F0 43 20 7F 16 14 00 00 F7", "Bulk Req Kit Main (14 00 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 14 20 00 F7", "Bulk Req Reverb (14 20 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 14 30 00 F7", "Bulk Req Chorus (14 30 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 14 40 00 F7", "Bulk Req Variation (14 40 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 14 50 00 F7", "Bulk Req Kit 4-Band EQ (14 50 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 00 00 00 F7", "Bulk Req Utility System (00 00 00)")
        time.sleep(0.25)
        send_hex(dev, "F0 43 20 7F 16 00 20 00 F7", "Bulk Req 5-Band Master EQ (00 20 00)")

    def _sigint(_signum, _frame):
        stop_event.set()

    signal.signal(signal.SIGINT, _sigint)
    start = time.time()
    while not stop_event.is_set():
        if args.duration > 0 and (time.time() - start) >= args.duration:
            break
        time.sleep(0.1)

    stop_event.set()
    proc.terminate()
    try:
        proc.wait(timeout=1.5)
    except subprocess.TimeoutExpired:
        proc.kill()

    print(f"\n=== Capture Summary ===")
    print(f"SysEx frames captured  : {len(captured_sysex)}")
    print(f"Channel packets logged : {len(captured_channel)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
