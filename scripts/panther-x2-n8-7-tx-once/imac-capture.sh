#!/bin/bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <imac-interface> <output.pcap>" >&2
  echo "Example: $0 en0 ./n87-imac-en0.pcap" >&2
  exit 2
fi

iface="$1"
out="$2"

if [[ -e "$out" ]]; then
  echo "Refusing to overwrite existing capture: $out" >&2
  exit 2
fi
if ! command -v tcpdump >/dev/null 2>&1; then
  echo "tcpdump is required on the iMac" >&2
  exit 2
fi
if ! ifconfig "$iface" >/dev/null 2>&1; then
  echo "Interface not found: $iface" >&2
  exit 2
fi

echo "N8-7 G7 capture"
echo "interface=$iface"
echo "filter=ether proto 0x88b5"
echo "output=$out"
echo "Start this capture BEFORE running --send-once on Panther."
echo "Stop with Ctrl-C; then run the companion verify script."

sudo tcpdump -i "$iface" -nn -e -s 0 -U -w "$out" 'ether proto 0x88b5'
