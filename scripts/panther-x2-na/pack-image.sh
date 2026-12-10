#!/usr/bin/env bash
set -euo pipefail
KERNEL_OUT="${1:?usage: pack-image-na.sh KERNEL_OUT ROOTFS_DIR BASE_IMAGE_GZ BASE_UBOOT OUTPUT_DIR}"
ROOTFS_DIR="${2:?missing Debian rootfs}"
BASE_IMAGE_GZ="${3:?missing base image}"
BASE_UBOOT="${4:?missing U-Boot}"
OUTPUT_DIR="${5:?missing output dir}"
EXPECTED_BASE_GZIP_SHA="5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb"
EXPECTED_UBOOT_SHA="a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce"
EXPECTED_RAW_BYTES="7948206080"
fail(){ echo "ERROR: $*" >&2; exit 1; }
for f in "$BASE_IMAGE_GZ" "$BASE_UBOOT" "$KERNEL_OUT/boot/Image" "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$ROOTFS_DIR/usr/lib/systemd/systemd"; do [ -s "$f" ] || fail "required input missing: $f"; done
(cd "$KERNEL_OUT" && sha256sum -c KERNEL-SHA256SUMS) || fail "kernel payload checksum mismatch"
[ "$(id -u)" -eq 0 ] || fail "image assembly requires root"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
[ "$(sha256sum "$BASE_IMAGE_GZ" | awk '{print $1}')" = "$EXPECTED_BASE_GZIP_SHA" ] || fail "base image checksum mismatch"
[ "$(sha256sum "$BASE_UBOOT" | awk '{print $1}')" = "$EXPECTED_UBOOT_SHA" ] || fail "U-Boot checksum mismatch"
KERNELRELEASE="$(sed -n 's/^kernel_release=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
IMAGE="$OUTPUT_DIR/panther-x2-linux-$KERNELRELEASE-NA-SU08G-Etcher.img"
IMAGE_GZ="$IMAGE.gz"
MNT="$OUTPUT_DIR/mnt"
mkdir -p "$MNT/boot" "$MNT/root"
LOOP=""
NODES=()
cleanup(){ set +e; mountpoint -q "$MNT/root" && umount "$MNT/root"; mountpoint -q "$MNT/boot" && umount "$MNT/boot"; [ -z "$LOOP" ] || losetup -d "$LOOP"; for n in "${NODES[@]}"; do rm -f "$n"; done; }
ensure_nodes(){ local p base major minor; for p in /sys/block/"${1##*/}"/"${1##*/}"p*; do [ -r "$p/dev" ] || continue; base="${p##*/}"; IFS=: read -r major minor < "$p/dev"; if [ ! -b "/dev/$base" ]; then mknod "/dev/$base" b "$major" "$minor"; chmod 0600 "/dev/$base"; NODES+=("/dev/$base"); fi; done; }
trap cleanup EXIT
gzip -dc "$BASE_IMAGE_GZ" | dd of="$IMAGE" bs=4M conv=sparse status=none
[ "$(stat -c '%s' "$IMAGE")" = "$EXPECTED_RAW_BYTES" ] || fail "base image size mismatch"
LOOP="$(losetup --find --show --partscan "$IMAGE")"; partprobe "$LOOP"; udevadm settle || true; ensure_nodes "$LOOP"
BOOT="${LOOP}p1"; ROOT="${LOOP}p2"
[ -b "$BOOT" ] && [ -b "$ROOT" ] || fail "base image partitions missing"
[ "$(blkid -s LABEL -o value "$BOOT")" = "PANTHER_BOOT" ] || fail "boot partition label mismatch"
[ "$(blkid -s LABEL -o value "$ROOT")" = "3E_DATA" ] || fail "root partition label mismatch"
mount "$BOOT" "$MNT/boot"; mount "$ROOT" "$MNT/root"
find "$MNT/root" -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf -- {} +
cp -a "$ROOTFS_DIR/." "$MNT/root/"
mkdir -p "$MNT/root/lib/modules"
cp -a "$KERNEL_OUT/modules-root/lib/modules/." "$MNT/root/lib/modules/"
depmod -b "$MNT/root" "$KERNELRELEASE"
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-na/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 NA $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/NA-kernel.config"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/NA-KERNEL-MANIFEST.txt"
cp "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$OUTPUT_DIR/IMAGE-MANIFEST.txt"
{
 echo "image_profile=NA-default-function"
 echo "userspace=Debian-Bookworm-ARM64"
 echo "root_partition=LABEL=3E_DATA"
 echo "root_filesystem=ext4"
 echo "kernel_modules=full modules_install tree"
 echo "network_configuration=standard ifupdown DHCP on eth0"
 echo "initramfs=not-used"
 echo "test_services=none"
 echo "diagnostic_patches=none"
 echo "kernel_config=upstream arm64 defconfig"
 echo "bootloader=existing frozen JP-TvBox U-Boot proper"
} >> "$OUTPUT_DIR/IMAGE-MANIFEST.txt"
sync
umount "$MNT/root"; umount "$MNT/boot"; losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper changed"
LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"; partprobe "$LOOP"; udevadm settle || true; ensure_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"; e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"; LOOP=""
for n in "${NODES[@]}"; do rm -f "$n"; done; NODES=()
RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"; gzip -t "$IMAGE_GZ"
GZ_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
 echo "kernel_release=$KERNELRELEASE"
 echo "raw_image_bytes=$EXPECTED_RAW_BYTES"
 echo "raw_image_sha256=$RAW_SHA"
 echo "etcher_image=$(basename "$IMAGE_GZ")"
 echo "etcher_image_sha256=$GZ_SHA"
 echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"; rm -rf "$MNT"
echo "NA Etcher image ready: $IMAGE_GZ"
