#!/usr/bin/env python3
"""Send one 64-byte Ethernet frame and accept only a real PACKET_HOST RX."""

import hashlib
import os
import socket
import struct
import sys
import time

ETH_P_ALL = 0x0003
ETH_P_N8_3 = 0x88B5
PACKET_HOST = 0
PACKET_OUTGOING = 4
FRAME_BYTES = 64
WAIT_SECONDS = 3.0


def main() -> int:
    if os.geteuid() != 0:
        print("ERROR: run as root", file=sys.stderr)
        return 2

    ifname = sys.argv[1] if len(sys.argv) > 1 else "eth0"
    try:
        with open(f"/sys/class/net/{ifname}/address", "r", encoding="ascii") as f:
            mac = bytes.fromhex(f.read().strip().replace(":", ""))
    except OSError as exc:
        print(f"ERROR: cannot read {ifname} MAC: {exc}", file=sys.stderr)
        return 2

    if len(mac) != 6:
        print("ERROR: invalid Ethernet MAC address", file=sys.stderr)
        return 2

    # 14-byte Ethernet header + 50-byte payload = 64 bytes (FCS excluded).
    nonce = os.urandom(24)
    marker = b"PANTHER-X2-N8-3-PHY-PCS"
    payload = (marker + nonce).ljust(50, b"\xA5")[:50]
    frame = mac + mac + struct.pack("!H", ETH_P_N8_3) + payload
    if len(frame) != FRAME_BYTES:
        print("ERROR: internal frame length mismatch", file=sys.stderr)
        return 2

    rx = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(ETH_P_ALL))
    tx = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(ETH_P_ALL))
    try:
        rx.bind((ifname, socket.htons(ETH_P_ALL)))
        tx.bind((ifname, socket.htons(ETH_P_ALL)))
        rx.settimeout(0.2)

        # Exactly one transmit attempt. PACKET_OUTGOING is explicitly excluded.
        sent = tx.send(frame)
        print(f"TX_ACCEPTED_BYTES={sent}")
        print(f"FRAME_LENGTH={len(frame)}")
        print(f"FRAME_SHA256={hashlib.sha256(frame).hexdigest()}")
        if sent != FRAME_BYTES:
            print("ERROR: packet socket accepted an unexpected byte count", file=sys.stderr)
            return 1

        deadline = time.monotonic() + WAIT_SECONDS
        while time.monotonic() < deadline:
            try:
                received, address = rx.recvfrom(65535)
            except socket.timeout:
                continue

            packet_type = address[2] if len(address) > 2 else -1
            if packet_type == PACKET_OUTGOING:
                continue
            if packet_type != PACKET_HOST:
                continue
            if received == frame:
                print("RX_PACKET_TYPE=PACKET_HOST")
                print(f"RX_LENGTH={len(received)}")
                print("RX_EXACT_MATCH=PASS")
                print("N8_3_FRAME_RESULT=PASS")
                return 0

        print("N8_3_FRAME_RESULT=FAIL")
        print("Reason: no exact matching PACKET_HOST frame arrived within the bounded receive window")
        return 1
    finally:
        rx.close()
        tx.close()


if __name__ == "__main__":
    raise SystemExit(main())
