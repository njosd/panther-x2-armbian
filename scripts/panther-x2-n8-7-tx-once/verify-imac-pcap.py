#!/usr/bin/env python3
"""Verify the exact N8-7 marker in a classic tcpdump Ethernet pcap."""
import hashlib
import struct
import sys
from pathlib import Path

def fail(message):
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(2)

if len(sys.argv) != 2:
    fail("usage: verify-imac-pcap.py <capture.pcap>")

path = Path(sys.argv[1])
data = path.read_bytes()
if len(data) < 24:
    fail("capture is shorter than a pcap global header")

magic = data[:4]
formats = {
    b"\xd4\xc3\xb2\xa1": ("<", "usec"),
    b"\xa1\xb2\xc3\xd4": (">", "usec"),
    b"\x4d\x3c\xb2\xa1": ("<", "nsec"),
    b"\xa1\xb2\x3c\x4d": (">", "nsec"),
}
if magic not in formats:
    fail("not a classic pcap file (pcapng is not accepted)")
endian, resolution = formats[magic]
_, major, minor, _, _, snaplen, network = struct.unpack(
    endian + "IHHIIII", data[:24]
)
if (major, minor) != (2, 4):
    fail(f"unsupported pcap version {major}.{minor}")
if network != 1:
    fail(f"linktype {network} is not Ethernet")
if snaplen < 1514:
    fail(f"snaplen {snaplen} is too small for a 1514-byte frame")

offset = 24
packets = 0
matches = []
while offset < len(data):
    if offset + 16 > len(data):
        fail("truncated packet record header")
    _, _, incl_len, orig_len = struct.unpack(
        endian + "IIII", data[offset:offset + 16]
    )
    offset += 16
    if incl_len > snaplen or offset + incl_len > len(data):
        fail("invalid or truncated packet data")
    frame = data[offset:offset + incl_len]
    offset += incl_len
    packets += 1
    if len(frame) >= 22 and frame[12:14] == b"\x88\xb5":
        if frame[14:18] == b"N87M" and frame[18:22] == b"\x00\x00\x00\x01":
            matches.append((len(frame), orig_len))

print(f"capture={path}")
print(f"pcap_sha256={hashlib.sha256(data).hexdigest()}")
print(f"packets_total={packets}")
print(f"ethertype_88b5_n87m_seq1_matches={len(matches)}")
for index, (captured, original) in enumerate(matches, 1):
    print(f"match_{index}: captured_len={captured} original_len={original}")
if len(matches) == 1 and matches[0] == (1514, 1514):
    print("N8-7 G7 exact-frame verification: PASS")
else:
    print("N8-7 G7 exact-frame verification: NOT PROVEN")
    raise SystemExit(1)
