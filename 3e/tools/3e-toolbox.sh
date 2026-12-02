#!/usr/bin/env bash
# Panther X2 Project-A 3E toolbox. Commands are read-only unless explicitly noted.
set -euo pipefail
ROOT=/3e
usage() {
  cat <<'EOF'
3e-toolbox.sh <command> [args]
  inventory                 list installed commands and package inventory
  snapshot [RUN_ID]          collect bounded read-only system evidence
  hash <file>                SHA-256 a file
  pack <archive.tar.gz> <paths...>  create a gzip tar archive
  unpack <archive> [dir]     extract tar/tar.gz/tar.xz/tar.zst or zip
  pcap <file> <RUN_ID> <SEQ> [SOURCE_MAC]  verify one ABCD frame
  space                      show filesystem capacity
No command changes network configuration, driver state, PHY registers or MMIO.
EOF
}
cmd=${1:-help}; shift || true
case "$cmd" in
 inventory)
   for x in ip ethtool tcpdump trace-cmd strace iperf3 dtc fdtget fdtput      readelf objdump nm file less xxd tar gzip gunzip xz unxz zstd unzip zip      sha256sum stat du df find grep sed awk ps top free python3; do
     command -v "$x" || true
   done
   [ ! -f "$ROOT/TOOL-INVENTORY.tsv" ] || cat "$ROOT/TOOL-INVENTORY.tsv"
   ;;
 snapshot)
   id=${1:-MANUAL}
   out="$ROOT/evidence/snapshot-$id-$(date -u +%Y%m%dT%H%M%SZ).txt"
   mkdir -p "$ROOT/evidence"
   {
     echo "run_id=$id"; date -u; uname -a
     echo "=== ip -details link ==="; ip -details link
     echo "=== ip address ==="; ip address
     echo "=== ip route ==="; ip route
     echo "=== ethtool ==="; ethtool eth0 2>&1 || true
     echo "=== ethtool -S ==="; ethtool -S eth0 2>&1 || true
     echo "=== ethtool --show-eee ==="; ethtool --show-eee eth0 2>&1 || true
     echo "=== proc net dev ==="; cat /proc/net/dev
     echo "=== interrupts ==="; cat /proc/interrupts
     echo "=== dmesg tail ==="; dmesg | tail -n 400
     echo "=== memory ==="; free -h
     echo "=== filesystems ==="; df -hT
   } > "$out"
   sha256sum "$out"
   echo "evidence=$out"
   ;;
 hash) [ "$#" -eq 1 ] || { usage; exit 2; }; sha256sum "$1" ;;
 pack)
   [ "$#" -ge 2 ] || { usage; exit 2; }
   archive=$1; shift
   tar -czf "$archive" -- "$@"
   sha256sum "$archive"
   ;;
 unpack)
   [ "$#" -ge 1 ] || { usage; exit 2; }
   archive=$1; dest=${2:-.}; mkdir -p "$dest"
   case "$archive" in
     *.zip) unzip -n "$archive" -d "$dest" ;;
     *.tar.gz|*.tgz) tar -xzf "$archive" -C "$dest" ;;
     *.tar.xz) tar -xJf "$archive" -C "$dest" ;;
     *.tar.zst) tar --zstd -xf "$archive" -C "$dest" ;;
     *.tar.bz2) tar -xjf "$archive" -C "$dest" ;;
     *.tar) tar -xf "$archive" -C "$dest" ;;
     *) echo "unsupported archive type: $archive" >&2; exit 2 ;;
   esac
   ;;
 pcap)
   [ "$#" -ge 3 ] || { usage; exit 2; }
   pcap=$1; run=$2; seq=$3; shift 3
   args=(--pcap "$pcap" --run-id "$run" --sequence "$seq")
   [ "$#" -eq 0 ] || args+=(--source-mac "$1")
   python3 "$ROOT/tools/verify-pcap.py" "${args[@]}"
   ;;
 space) df -hT; du -sh "$ROOT" "$ROOT/evidence" "$ROOT/archive" 2>/dev/null || true ;;
 *) usage ;;
esac
