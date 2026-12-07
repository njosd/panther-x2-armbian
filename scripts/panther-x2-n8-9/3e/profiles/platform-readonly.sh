#!/bin/sh
# Manual, read-only platform snapshot for Panther X2 Project-A 3E.
# Run only after entering the offline ARM64 3E environment.
# No interface state changes, storage writes, MMC commands, register writes,
# debugfs mounts, suspend/resume, or test packet transmission are performed.
set -u

OUT="${1:-/evidence/platform/$(date -u +%Y%m%dT%H%M%SZ)}"
mkdir -p "$OUT" || exit 1

{
    echo "timestamp_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "model:"
    cat /proc/device-tree/model 2>&1
    echo
    echo "compatible:"
    tr '\000' '\n' < /proc/device-tree/compatible 2>&1
    echo
    echo "kernel:"
    uname -a
    echo
    echo "cmdline:"
    cat /proc/cmdline
} > "$OUT/platform-identity.txt"

cat /proc/partitions > "$OUT/partitions.txt" 2>&1
cat /proc/mounts > "$OUT/mounts.txt" 2>&1
dmesg > "$OUT/dmesg-full.txt" 2>&1
dmesg | grep -Ei 'optee|opteed|scmi|vop|drm|usb|phy|hs200|dwcmshc|mmc|gmac|stmmac' > "$OUT/dmesg-platform-filtered.txt" 2>&1 || true

if command -v dtc >/dev/null 2>&1; then
    dtc -I fs -O dts -o "$OUT/live-device-tree.dts" /proc/device-tree > "$OUT/dtc.stdout.txt" 2> "$OUT/dtc.stderr.txt" || true
fi

{
    echo "=== DRM class ==="
    ls -l /sys/class/drm 2>&1
    echo
    echo "=== USB platform devices and driver links ==="
    for d in /sys/bus/platform/devices/*usb* /sys/bus/platform/devices/*phy*; do
        [ -e "$d" ] || continue
        ls -ld "$d" "$d/driver" "$d/of_node" 2>&1
    done
    echo
    echo "=== MMC platform devices and driver links ==="
    for d in /sys/bus/platform/devices/*mmc*; do
        [ -e "$d" ] || continue
        ls -ld "$d" "$d/driver" "$d/of_node" 2>&1
    done
    echo
    echo "=== PHY class ==="
    ls -l /sys/class/phy 2>&1
} > "$OUT/platform-sysfs.txt"

# Query DRM connector inventory only; do not set a mode or change display state.
if command -v modetest >/dev/null 2>&1; then
    modetest -M rockchip -c > "$OUT/drm-connectors.txt" 2>&1 || true
fi

# USB enumeration is read-only.
if command -v lsusb >/dev/null 2>&1; then
    lsusb > "$OUT/usb-devices.txt" 2>&1 || true
    lsusb -t > "$OUT/usb-topology.txt" 2>&1 || true
fi

echo "Read-only platform snapshot complete: $OUT"
echo "No network interface was opened and no storage/MMC write command was issued."
