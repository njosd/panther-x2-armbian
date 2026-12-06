#!/usr/bin/env python3
"""Offline verifier for the single 1514-byte N87M Ethernet frame."""
import argparse
import hashlib
import struct
import sys
from pathlib import Path

ETHERTYPE = 0x88B5
FRAME_LEN = 1514
MARKER = b"N87M"
SEQUENCE = 1
PCAP_MAGICS = {
    b"\xd4\xc3\xb2\xa1": ("<", "microseconds"),
    b"\xa1\xb2\xc3\xd4": (">", "microseconds"),
    b"\x4d\x3c\xb2\xa1": ("<", "nanoseconds"),
    b"\xa1\xb2\x3c\x4d": (">", "nanoseconds"),
}


class VerifyError(Exception):
    pass


def build_frame(source_mac=b"\x02\x11\x22\x33\x44\x55"):
    if len(source_mac) != 6:
        raise ValueError("source MAC must be six bytes")
    frame = bytearray(FRAME_LEN)
    frame[0:6] = b"\xff" * 6
    frame[6:12] = source_mac
    frame[12:14] = ETHERTYPE.to_bytes(2, "big")
    frame[14:18] = MARKER
    frame[18:22] = b"\x00" * 4
    frame[22:26] = SEQUENCE.to_bytes(4, "big")
    for i in range(26, FRAME_LEN):
        frame[i] = (i * 37 + 0xA5) & 0xFF
    return bytes(frame)


def parse_pcap(data):
    if len(data) < 24:
        raise VerifyError("pcap_global_header=TRUNCATED")
    magic = data[:4]
    if magic not in PCAP_MAGICS:
        raise VerifyError("pcap_format=UNSUPPORTED_OR_NOT_CLASSIC_PCAP")
    endian, precision = PCAP_MAGICS[magic]
    major, minor, _zone, _sigfigs, snaplen, network = struct.unpack(
        endian + "HHIIII", data[4:24]
    )
    if (major, minor) != (2, 4):
        raise VerifyError(f"pcap_version=UNSUPPORTED_{major}.{minor}")
    if network != 1:
        raise VerifyError(f"link_type=UNSUPPORTED_{network}_EXPECTED_ETHERNET_1")
    if not snaplen:
        raise VerifyError("pcap_snaplen=INVALID_ZERO")

    packets = []
    offset = 24
    while offset < len(data):
        if len(data) - offset < 16:
            raise VerifyError("packet_record=TRUNCATED_HEADER")
        ts_sec, ts_frac, incl_len, orig_len = struct.unpack(
            endian + "IIII", data[offset:offset + 16]
        )
        offset += 16
        if incl_len > snaplen or incl_len > len(data) - offset:
            raise VerifyError("packet_record=TRUNCATED_DATA")
        if incl_len > orig_len:
            raise VerifyError("packet_record=INVALID_LENGTHS")
        frame = data[offset:offset + incl_len]
        offset += incl_len
        packets.append((ts_sec, ts_frac, frame, incl_len, orig_len))
    return precision, packets


def inspect_frame(frame, expected_source=None):
    if len(frame) < 14:
        raise VerifyError("ethernet_header=TRUNCATED")
    ethertype = int.from_bytes(frame[12:14], "big")
    if ethertype != ETHERTYPE:
        return None
    if len(frame) != FRAME_LEN:
        raise VerifyError(f"frame_length={len(frame)}_EXPECTED_{FRAME_LEN}")
    if frame[:6] != b"\xff" * 6:
        raise VerifyError("destination_mac=NOT_BROADCAST")
    if frame[14:18] != MARKER:
        raise VerifyError("marker=MISMATCH")
    if frame[18:22] != b"\x00" * 4:
        raise VerifyError("reserved_bytes=MISMATCH")
    sequence = int.from_bytes(frame[22:26], "big")
    if sequence != SEQUENCE:
        raise VerifyError(f"sequence={sequence}_EXPECTED_{SEQUENCE}")
    if expected_source and frame[6:12] != expected_source:
        raise VerifyError("source_mac=MISMATCH")

    expected = build_frame(frame[6:12])
    if frame != expected:
        for i, (got, want) in enumerate(zip(frame, expected)):
            if got != want:
                raise VerifyError(f"frame_byte_{i}=0x{got:02x}_EXPECTED_0x{want:02x}")
        raise VerifyError("frame_bytes=MISMATCH")

    return {
        "source_mac": frame[6:12].hex(),
        "destination_mac": frame[:6].hex(),
        "ethertype": f"{ethertype:04x}",
        "marker": MARKER.decode("ascii"),
        "sequence": sequence,
        "frame_len": len(frame),
        "frame_sha256": hashlib.sha256(frame).hexdigest(),
    }


def verify(data, expected_source=None):
    precision, packets = parse_pcap(data)
    matches = []
    for index, (ts_sec, ts_frac, frame, incl_len, orig_len) in enumerate(packets):
        if len(frame) >= 14 and int.from_bytes(frame[12:14], "big") == ETHERTYPE:
            if incl_len != orig_len:
                raise VerifyError(f"matching_packet_{index}=CAPTURE_TRUNCATED")
            details = inspect_frame(frame, expected_source)
            if details is None:
                continue
            details.update({
                "packet_index": index,
                "timestamp_seconds": ts_sec,
                "timestamp_fraction": ts_frac,
                "timestamp_precision": precision,
            })
            matches.append(details)
    if len(matches) != 1:
        raise VerifyError(f"matching_frames={len(matches)}_EXPECTED_1")
    return len(packets), matches[0]


def self_test():
    frame = build_frame()
    if len(frame) != FRAME_LEN:
        raise VerifyError("synthetic_frame_length=FAIL")
    global_header = b"\xd4\xc3\xb2\xa1" + struct.pack(
        "<HHIIII", 2, 4, 0, 0, 65535, 1
    )
    packet_header = struct.pack("<IIII", 1700000000, 123456, len(frame), len(frame))
    total, result = verify(global_header + packet_header + frame)
    if total != 1 or result["sequence"] != 1 or result["marker"] != "N87M":
        raise VerifyError("synthetic_pcap=FAIL")
    damaged = bytearray(frame)
    damaged[100] ^= 0x01
    try:
        inspect_frame(bytes(damaged))
    except VerifyError:
        pass
    else:
        raise VerifyError("filler_corruption_test=FAIL")
    print("synthetic_pcap_test=PASS")
    print("frame_corruption_test=PASS")
    print("self_test=PASS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pcap", type=Path)
    parser.add_argument("--source-mac", help="optional expected sender MAC")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        self_test()
        return 0
    if not args.pcap:
        parser.error("--pcap is required unless --self-test is used")

    expected_source = None
    if args.source_mac:
        try:
            expected_source = bytes.fromhex(args.source_mac.replace(":", ""))
        except ValueError:
            parser.error("--source-mac must be six colon-separated hex bytes")
        if len(expected_source) != 6:
            parser.error("--source-mac must be six colon-separated hex bytes")

    try:
        packet_count, result = verify(args.pcap.read_bytes(), expected_source)
    except (OSError, VerifyError) as exc:
        print(f"verification=FAIL\nreason={exc}", file=sys.stderr)
        return 1

    print(f"pcap_packets={packet_count}")
    for key, value in result.items():
        print(f"{key}={value}")
    print("matching_frames=1")
    print("pcap_verification=PASS")
    print("physical_tx_boundary=PEER_CAPTURE_CONFIRMED")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
