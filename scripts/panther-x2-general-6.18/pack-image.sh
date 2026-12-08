#!/usr/bin/env bash
set -euo pipefail

KERNEL_OUT="${1:?usage: pack-image.sh KERNEL_OUT COMMON_DIR BASE_IMAGE_GZ BASE_UBOOT OUTPUT_DIR REPO_ROOT}"
COMMON_DIR="${2:?missing verified common payload directory}"
BASE_IMAGE_GZ="${3:?missing frozen SU08G base image}"
BASE_UBOOT="${4:?missing verified U-Boot proper}"
OUTPUT_DIR="${5:?missing output directory}"
REPO_ROOT="${6:?missing repository root}"

EXPECTED_BASE_GZIP_SHA="5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb"
EXPECTED_UBOOT_SHA="a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce"
EXPECTED_RAW_BYTES="7948206080"
fail() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "packaging requires root inside the isolated CI container"
for f in "$BASE_IMAGE_GZ" "$BASE_UBOOT" "$COMMON_DIR/initramfs.cpio.gz" "$COMMON_DIR/busybox-applets.txt" "$KERNEL_OUT/boot/Image" "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$KERNEL_OUT/rootfs/3e/enter-3e.sh"; do
  [ -s "$f" ] || fail "required input missing: $f"
done
[ -s "$KERNEL_OUT/KERNEL-MANIFEST.txt" ] || fail "kernel manifest missing"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"

BASE_SHA="$(sha256sum "$BASE_IMAGE_GZ" | awk '{print $1}')"
UBOOT_SHA="$(sha256sum "$BASE_UBOOT" | awk '{print $1}')"
[ "$BASE_SHA" = "$EXPECTED_BASE_GZIP_SHA" ] || fail "base image SHA mismatch"
[ "$UBOOT_SHA" = "$EXPECTED_UBOOT_SHA" ] || fail "U-Boot proper SHA mismatch"

KERNELRELEASE="$(sed -n 's/^kernel_release=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
[ "$KERNELRELEASE" = "6.18.67-panther-general+" ] || fail "unexpected kernel release: $KERNELRELEASE"
IMAGE="$OUTPUT_DIR/panther-x2-general-linux-6.18.67-SU08G-Etcher-PREPARE-ONLY.img"
IMAGE_GZ="$IMAGE.gz"
MNT="$OUTPUT_DIR/mnt"
INITRD="$OUTPUT_DIR/initramfs"
mkdir -p "$MNT/boot" "$MNT/data" "$INITRD"

LOOP=""
NODES=()
cleanup() {
  set +e
  mountpoint -q "$MNT/data" && umount "$MNT/data"
  mountpoint -q "$MNT/boot" && umount "$MNT/boot"
  [ -n "$LOOP" ] && losetup -d "$LOOP"
  for n in "${NODES[@]}"; do rm -f "$n"; done
}
ensure_nodes() {
  local name="${1##*/}" p base major minor
  for p in /sys/block/"$name"/"$name"p*; do
    [ -r "$p/dev" ] || continue
    base="${p##*/}"; IFS=: read -r major minor < "$p/dev"
    if [ ! -b "/dev/$base" ]; then mknod "/dev/$base" b "$major" "$minor"; chmod 0600 "/dev/$base"; NODES+=("/dev/$base"); fi
  done
}
trap cleanup EXIT

gzip -dc "$BASE_IMAGE_GZ" | dd of="$IMAGE" bs=4M conv=sparse status=none
[ "$(stat -c '%s' "$IMAGE")" = "$EXPECTED_RAW_BYTES" ] || fail "base raw image size mismatch"
LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true; ensure_nodes "$LOOP"
BOOT="${LOOP}p1"; DATA="${LOOP}p2"
[ -b "$BOOT" ] && [ -b "$DATA" ] || fail "base image partition nodes missing"
[ "$(blkid -s LABEL -o value "$BOOT")" = "PANTHER_BOOT" ] || fail "PANTHER_BOOT label mismatch"
[ "$(blkid -s LABEL -o value "$DATA")" = "3E_DATA" ] || fail "3E_DATA label mismatch"
mount "$BOOT" "$MNT/boot"; mount "$DATA" "$MNT/data"

# Rebuild a clean, separately branded initramfs around the audited static BusyBox.
gzip -dc "$COMMON_DIR/initramfs.cpio.gz" | (cd "$INITRD" && cpio -idm --quiet)
install -m 0755 "$REPO_ROOT/scripts/panther-x2-general-6.18/init" "$INITRD/init"
test -x "$INITRD/bin/busybox" || fail "static BusyBox missing from initramfs"
(cd "$INITRD" && find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0 2>/dev/null | gzip -n -9 > "$OUTPUT_DIR/initramfs.cpio.gz")
mkimage -A arm64 -O linux -T ramdisk -C gzip -n "Panther X2 general 6.18.67 interactive" \
  -d "$OUTPUT_DIR/initramfs.cpio.gz" "$OUTPUT_DIR/uInitrd" >/dev/null

# Replace only the two filesystems inside this generated image file.
find "$MNT/data" -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf -- {} +
cp -a "$KERNEL_OUT/rootfs/." "$MNT/data/"
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$OUTPUT_DIR/uInitrd" "$MNT/boot/uInitrd"
mkdir -p "$MNT/boot/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-general-6.18/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 general Linux 6.18.67" \
  -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null

# Verify test tools actually exist in the final TF filesystem.
for p in /bin/bash /usr/sbin/chroot /usr/sbin/ip /usr/sbin/ethtool /usr/sbin/dhclient /usr/bin/ping /usr/bin/dig /usr/bin/tcpdump /usr/bin/iperf3; do
  [ -x "$MNT/data$p" ] || fail "required executable missing: $p"
done
[ -x "$MNT/data/3e/enter-3e.sh" ] || fail "3E shell entry script missing"
[ -s "$MNT/data/3e/TOOL-INVENTORY.tsv" ] || fail "tool inventory missing"

DTB="$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
DTB_TXT="$OUTPUT_DIR/rk3566-panther-x2.dts"
dtc -I dtb -O dts -o "$DTB_TXT" "$DTB" 2>"$OUTPUT_DIR/dtc-warnings.log"
grep -Fq 'model = "Panther X2";' "$DTB_TXT" || fail "Panther X2 model missing"
GMAC="/ethernet@fe010000"
[ "$(fdtget -t s "$DTB" "$GMAC" status)" = "okay" ] || fail "GMAC1 disabled"
[ "$(fdtget -t s "$DTB" "$GMAC" phy-mode)" = "rgmii" ] || fail "GMAC1 is not RGMII"
MDIO="$GMAC/mdio"; PHY="$MDIO/ethernet-phy@0"
[ "$(fdtget -t x "$DTB" "$PHY" reg)" = "0" ] || fail "expected PHY address 0 missing"
[ "$(fdtget -t s "$DTB" "$GMAC" phy-handle)" = "$(fdtget -t x "$DTB" "$PHY" phandle)" ] || fail "GMAC PHY handle mismatch"

# Resolve aliases from the actual compiled DTB. mmc1 is TF (sdmmc0); mmc0 is eMMC (sdhci).
TF_NODE="$(fdtget -t s "$DTB" /aliases mmc1)" || fail "mmc1 TF alias missing"
EMMC_NODE="$(fdtget -t s "$DTB" /aliases mmc0)" || fail "mmc0 eMMC alias missing"
[ "$TF_NODE" != "$EMMC_NODE" ] || fail "TF and eMMC aliases unexpectedly resolve to same node"
[ "$(fdtget -t s "$DTB" "$TF_NODE" status)" = "okay" ] || fail "TF controller disabled"
[ "$(fdtget -t u "$DTB" "$TF_NODE" bus-width)" = "4" ] || fail "TF controller bus width is not 4"
fdtget -p "$DTB" "$TF_NODE" | grep -Fxq broken-cd || fail "TF broken-cd property missing"
echo "DTB checks: Panther X2, GMAC1/RGMII/PHY0 and mmc1 TF controller PASS"

mkdir -p "$MNT/boot/general-6.18"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/general-6.18/kernel.config"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/general-6.18/KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/SHA256SUMS" "$MNT/boot/general-6.18/KERNEL-SHA256SUMS"

{
  echo "project=Panther-X2-General-Linux"
  echo "kernel_release=$KERNELRELEASE"
  echo "boot_chain=existing eMMC SPL prerequisite -> TF LBA16384 U-Boot proper -> TF PANTHER_BOOT"
  echo "tf_controller_alias=mmc1"
  echo "emmc_controller_alias=mmc0"
  echo "tf_card_match=MMC product name SU08G"
  echo "tf_data_partition_label=3E_DATA"
  echo "tf_u_boot_proper_sha256=$UBOOT_SHA"
  echo "base_image_gzip_sha256=$BASE_SHA"
  echo "image_kernel_sha256=$(sha256sum "$MNT/boot/Image" | awk '{print $1}')"
  echo "image_dtb_sha256=$(sha256sum "$DTB" | awk '{print $1}')"
  echo "uinitrd_sha256=$(sha256sum "$MNT/boot/uInitrd" | awk '{print $1}')"
  echo "bootcmd_sha256=$(sha256sum "$MNT/boot/boot.cmd" | awk '{print $1}')"
  echo "bootscr_sha256=$(sha256sum "$MNT/boot/boot.scr" | awk '{print $1}')"
  echo "automatic_eth0_up=no"
  echo "automatic_eee_change=no"
  echo "automatic_dhcp=no"
  echo "automatic_test_traffic=no"
  echo "emmc_mount=no"
  echo "physical_media_write=NONE"
  echo "hardware_boot=NOT_RUN"
} > "$MNT/boot/GENERAL-6.18-IMAGE-MANIFEST.txt"
cp "$MNT/boot/GENERAL-6.18-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/GENERAL-6.18-IMAGE-MANIFEST.txt"

sync
umount "$MNT/data"; umount "$MNT/boot"; losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
gzip -n -9 -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
sha256sum "$IMAGE_GZ" "$IMAGE" > "$OUTPUT_DIR/IMAGE-SHA256SUMS"
echo "Etcher image prepared: $IMAGE_GZ"
