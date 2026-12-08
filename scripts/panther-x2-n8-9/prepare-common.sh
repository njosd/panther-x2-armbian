#!/usr/bin/env bash
set -euo pipefail

INITRAMFS_ARTIFACT_DIR="${1:?usage: prepare-common.sh INITRAMFS_ARTIFACT_DIR ROOTFS_TAR OUT_DIR REPO_ROOT}"
ROOTFS_TAR="${2:?missing ARM64 3E_DATA rootfs tar}"
OUT_DIR="${3:?missing output directory}"
REPO_ROOT="${4:?missing project repository root}"

EXPECTED_BUSYBOX_SHA="539a33a01536709eb038c69e97705c7089f5cf68b16da6c7bbe94e6ce39b1851"
EXPECTED_ROOTFS_SNAPSHOT="20261201T000000Z"

fail() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || fail "run as root for cpio ownership preservation"
[ -s "$INITRAMFS_ARTIFACT_DIR/initramfs.cpio.gz" ] || fail "G6-A initramfs.cpio.gz missing"
[ -s "$INITRAMFS_ARTIFACT_DIR/busybox-applets.txt" ] || fail "BusyBox applet manifest missing"
[ -s "$ROOTFS_TAR" ] || fail "ARM64 3E_DATA rootfs tar missing"

mkdir -p "$OUT_DIR"
# All path arguments must remain valid after subshells change directory.
INITRAMFS_ARTIFACT_DIR="$(realpath "$INITRAMFS_ARTIFACT_DIR")"
ROOTFS_TAR="$(realpath "$ROOTFS_TAR")"
OUT_DIR="$(realpath "$OUT_DIR")"
REPO_ROOT="$(realpath "$REPO_ROOT")"

WORK="$OUT_DIR/initramfs-work"
rm -rf "$WORK"
mkdir -p "$WORK"
(
    cd "$WORK"
    gzip -dc "$INITRAMFS_ARTIFACT_DIR/initramfs.cpio.gz" | cpio -idmu --quiet
)

BUSYBOX="$WORK/bin/busybox"
[ -s "$BUSYBOX" ] || fail "static BusyBox binary missing from initramfs"
BUSYBOX_SHA="$(sha256sum "$BUSYBOX" | awk '{print $1}')"
[ "$BUSYBOX_SHA" = "$EXPECTED_BUSYBOX_SHA" ] || fail "BusyBox binary SHA mismatch: $BUSYBOX_SHA"
readelf -h "$BUSYBOX" | grep -Fq 'AArch64' || fail "BusyBox is not AArch64"
if readelf -l "$BUSYBOX" | grep -q 'INTERP'; then
    fail "BusyBox is dynamically linked; expected static binary"
fi

# Replace the old G6-A BL-01 /init. The new init enters 3E_DATA interactively
# and deliberately does not start the interface, change EEE, run DHCP or send traffic.
install -m 0755 "$REPO_ROOT/scripts/panther-x2-n8-9/initramfs/init" "$WORK/init"
ENTRY_HELPER="$REPO_ROOT/scripts/panther-x2-n8-9/3e/enter-3e.sh"
grep -Fq 'mount -o bind' "$ENTRY_HELPER" || fail "3E entry helper must use BusyBox-compatible mount -o bind"
if grep -Fq 'mount --bind' "$ENTRY_HELPER"; then
    fail "3E entry helper uses GNU-only mount --bind syntax incompatible with minimal BusyBox"
fi
if grep -Eq '^[[:space:]]*(ip[[:space:]]+link[[:space:]]+set|dhclient|ping|arping|ethtool.*--set-eee)' "$WORK/init"; then
    fail "N8-9 init unexpectedly contains automatic network actions"
fi
grep -Fq 'enter-3e.sh /mnt/3e --interactive' "$WORK/init" || fail "N8-9 init does not enter 3E interactive mode"
if grep -Fq 'enter-3e.sh /mnt/3e --baseline' "$WORK/init"; then
    fail "N8-9 init must not auto-run baseline mode"
fi

# Repack the existing static BusyBox filesystem with the new /init.
(
    cd "$WORK"
    find . -print0 | cpio --null -o -H newc --owner=0:0 --quiet | gzip -9n > "$OUT_DIR/initramfs.cpio.gz"
)
mkimage -A arm64 -O linux -T ramdisk -C gzip \
    -n "Panther X2 N8-9 interactive" \
    -d "$OUT_DIR/initramfs.cpio.gz" "$OUT_DIR/uInitrd" >/dev/null

# Verify the ARM64 3E_DATA rootfs tar contains the required interactive shell,
# diagnostics and manually invoked network clients.
TAR_LIST="$OUT_DIR/rootfs-tar-list.txt"
tar -tf "$ROOTFS_TAR" > "$TAR_LIST"
for entry in \
    "3e/enter-3e.sh" "3e/TOOL-INVENTORY.tsv" "3e/TOOL-PATHS.txt"; do
    grep -Eq "^\./?${entry}$" "$TAR_LIST" || fail "rootfs tar missing $entry"
done
INVENTORY_PATH="$(grep -E '^\./?3e/TOOL-INVENTORY.tsv$' "$TAR_LIST" | head -n 1)"
tar -xOf "$ROOTFS_TAR" "$INVENTORY_PATH" > "$OUT_DIR/TOOL-INVENTORY.tsv"
for package in isc-dhcp-client iputils-ping bind9-dnsutils iproute2 ethtool tcpdump iperf3; do
    grep -Eq "^$package(:arm64)?[[:space:]]" "$OUT_DIR/TOOL-INVENTORY.tsv" || fail "3E_DATA package missing: $package"
done

zstd -q -T0 -6 "$ROOTFS_TAR" -o "$OUT_DIR/3e-rootfs.tar.zst"
ROOTFS_SHA="$(sha256sum "$OUT_DIR/3e-rootfs.tar.zst" | awk '{print $1}')"
UINITRD_SHA="$(sha256sum "$OUT_DIR/uInitrd" | awk '{print $1}')"
CPIO_SHA="$(sha256sum "$OUT_DIR/initramfs.cpio.gz" | awk '{print $1}')"

{
    echo "project=Panther-X2-Project-A-N8-9"
    echo "rootfs_snapshot=debian-bookworm-$EXPECTED_ROOTFS_SNAPSHOT"
    echo "rootfs_tar_zst_sha256=$ROOTFS_SHA"
    echo "busybox_version=1.37.0"
    echo "busybox_sha256=$BUSYBOX_SHA"
    echo "busybox_linkage=static"
    echo "busybox_applets_manifest_sha256=$(sha256sum "$INITRAMFS_ARTIFACT_DIR/busybox-applets.txt" | awk '{print $1}')"
    echo "initramfs_sha256=$CPIO_SHA"
    echo "uinitrd_sha256=$UINITRD_SHA"
    echo "startup_mode=interactive"
    echo "automatic_eth0_up=no"
    echo "automatic_eee_change=no"
    echo "automatic_dhcp=no"
    echo "automatic_arp_ping_or_test_frames=no"
    echo "eMMC_mount=no"
    echo "TF_identification=MMC product name SU08G"
    echo "data_partition=SU08G p2 label 3E_DATA"
    echo "network_tools=dhclient,ping,dig,ip,ethtool,tcpdump,iperf3"
} > "$OUT_DIR/COMMON-MANIFEST.txt"

cp "$INITRAMFS_ARTIFACT_DIR/busybox-applets.txt" "$OUT_DIR/busybox-applets.txt"
(
    cd "$OUT_DIR"
    sha256sum uInitrd initramfs.cpio.gz 3e-rootfs.tar.zst \
      COMMON-MANIFEST.txt TOOL-INVENTORY.tsv busybox-applets.txt > COMMON-SHA256SUMS
)
rm -rf "$WORK"

echo "N8-9 common payload prepared"
echo "rootfs_tar_zst_sha256=$ROOTFS_SHA"
echo "uinitrd_sha256=$UINITRD_SHA"
echo "busybox_sha256=$BUSYBOX_SHA"
