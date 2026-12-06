#!/bin/bash
# Capture the single N87M/sequence-1 frame on a macOS Ethernet interface.
# This script never changes interface, address, route, or service state.
set -u

usage() {
    echo "Usage: $0 <interface> <new-output.pcap>" >&2
    exit 2
}

[ "$#" -eq 2 ] || usage
IFACE=$1
PCAP=$2

case "$IFACE" in
    ""|*/*|.|..) usage ;;
esac

if ! command -v tcpdump >/dev/null 2>&1; then
    echo "ERROR: tcpdump not found; do not install automatically" >&2
    exit 1
fi

if [ -e "$PCAP" ]; then
    echo "ERROR: output exists; refusing to overwrite: $PCAP" >&2
    exit 1
fi

PARENT=$(dirname "$PCAP")
if [ ! -d "$PARENT" ]; then
    echo "ERROR: output directory does not exist: $PARENT" >&2
    exit 1
fi

FILTER='ether proto 0x88b5 and ether[14:4] = 0x4e38374d and ether[18:4] = 0x00000000 and ether[22:4] = 0x00000001'

echo "capture_interface=$IFACE"
echo "capture_filter=$FILTER"
echo "output=$PCAP"
echo "snaplen=full"
echo "Start capture before running panther-n87-tx on Panther X2."
echo "Press Ctrl-C immediately after the one-shot attempt."
exec sudo tcpdump -i "$IFACE" -nn -s 0 -U -w "$PCAP" "$FILTER"
