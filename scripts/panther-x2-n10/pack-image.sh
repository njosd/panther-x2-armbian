#!/usr/bin/env bash
set -euo pipefail
KERNEL_OUT="${1:?usage: pack-image.sh KERNEL_OUT ROOTFS_DIR BASE_IMAGE_GZ BASE_UBOOT OUTPUT_DIR REPO_ROOT}"
ROOTFS_DIR="${2:?missing Debian ARM64 rootfs directory}"
BASE_IMAGE_GZ="${3:?missing frozen SU08G base image gzip}"
BASE_UBOOT="${4:?missing verified U-Boot proper}"
OUTPUT_DIR="${5:?missing output directory}"
REPO_ROOT="${6:?missing repository root}"
EXPECTED_BASE_GZIP_SHA="5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb"
EXPECTED_UBOOT_SHA="a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce"
EXPECTED_RAW_BYTES="7948206080"
fail() { echo "ERROR: $*" >&2; exit 1; }
for f in "$BASE_IMAGE_GZ" "$BASE_UBOOT" "$KERNEL_OUT/boot/Image" "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$KERNEL_OUT/kernel.config" "$ROOTFS_DIR/sbin/init" "$ROOTFS_DIR/bin/busybox" "$ROOTFS_DIR/usr/sbin/dhclient" "$ROOTFS_DIR/usr/sbin/ip"; do
    [ -s "$f" ] || fail "required input missing: $f"
done
[ "$(id -u)" -eq 0 ] || fail "packaging requires root in isolated CI container"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
BASE_SHA="$(sha256sum "$BASE_IMAGE_GZ" | awk '{print $1}')"
UBOOT_SHA="$(sha256sum "$BASE_UBOOT" | awk '{print $1}')"
[ "$BASE_SHA" = "$EXPECTED_BASE_GZIP_SHA" ] || fail "base image SHA mismatch"
[ "$UBOOT_SHA" = "$EXPECTED_UBOOT_SHA" ] || fail "U-Boot proper SHA mismatch"
KERNELRELEASE="$(sed -n 's/^kernel_release=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
[ -n "$KERNELRELEASE" ] || fail "kernel manifest has no release"
IMAGE="$OUTPUT_DIR/panther-x2-n10-linux-$KERNELRELEASE-SU08G-Etcher-PREPARE-ONLY.img"
IMAGE_GZ="$IMAGE.gz"
MNT="$OUTPUT_DIR/mnt"
INITRD="$OUTPUT_DIR/initramfs-work"
mkdir -p "$MNT/boot" "$MNT/data" "$INITRD"
LOOP=""
NODES=()
cleanup() {
    set +e
    mountpoint -q "$MNT/data" && umount "$MNT/data"
    mountpoint -q "$MNT/boot" && umount "$MNT/boot"
    [ -z "$LOOP" ] || losetup -d "$LOOP"
    for node in "${NODES[@]}"; do rm -f "$node"; done
}
ensure_nodes() {
    local name="${1##*/}" p base major minor
    for p in /sys/block/"$name"/"$name"p*; do
        [ -r "$p/dev" ] || continue
        base="${p##*/}"
        IFS=: read -r major minor < "$p/dev"
        if [ ! -b "/dev/$base" ]; then mknod "/dev/$base" b "$major" "$minor"; chmod 0600 "/dev/$base"; NODES+=("/dev/$base"); fi
    done
}
trap cleanup EXIT
gzip -dc "$BASE_IMAGE_GZ" | dd of="$IMAGE" bs=4M conv=sparse status=none
[ "$(stat -c '%s' "$IMAGE")" = "$EXPECTED_RAW_BYTES" ] || fail "unexpected base image size"
LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true
ensure_nodes "$LOOP"
BOOT="${LOOP}p1"; DATA="${LOOP}p2"
[ -b "$BOOT" ] && [ -b "$DATA" ] || fail "base image partitions missing"
[ "$(blkid -s LABEL -o value "$BOOT")" = "PANTHER_BOOT" ] || fail "PANTHER_BOOT label mismatch"
[ "$(blkid -s LABEL -o value "$DATA")" = "3E_DATA" ] || fail "3E_DATA label mismatch"
mount "$BOOT" "$MNT/boot"; mount "$DATA" "$MNT/data"
find "$MNT/data" -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf -- {} +
cp -a "$ROOTFS_DIR/." "$MNT/data/"
test -x "$MNT/data/sbin/init" || fail "Debian init missing from generated rootfs"
test -x "$MNT/data/usr/local/sbin/n10-network.sh" || fail "N10 network service script missing"
test -L "$MNT/data/etc/systemd/system/multi-user.target.wants/n10-network.service" || fail "N10 network service is not enabled"
install -D -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/data/etc/n10-build-manifest"
# This screening image intentionally contains no optional kernel modules.

readelf -h "$ROOTFS_DIR/bin/busybox" | grep -Fq AArch64 || fail "BusyBox is not ARM64"
if readelf -l "$ROOTFS_DIR/bin/busybox" | grep -q INTERP; then fail "BusyBox must be static"; fi
mkdir -p "$INITRD/bin" "$INITRD/dev" "$INITRD/proc" "$INITRD/sys" "$INITRD/newroot"
install -m 0755 "$ROOTFS_DIR/bin/busybox" "$INITRD/bin/busybox"
ln -s busybox "$INITRD/bin/sh"
install -m 0755 "$REPO_ROOT/scripts/panther-x2-n10/initramfs/init" "$INITRD/init"
mknod "$INITRD/dev/console" c 5 1
mknod "$INITRD/dev/null" c 1 3
(
    cd "$INITRD"
    find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0 2>/dev/null | gzip -n -9 > "$OUTPUT_DIR/initramfs.cpio.gz"
)
gzip -dc "$OUTPUT_DIR/initramfs.cpio.gz" | cpio -t > "$OUTPUT_DIR/initramfs-file-list.txt"
archive_has() {
    local wanted="$1"
    awk -v wanted="$wanted" '{ path=$0; sub(/^\.\//, "", path); if (path == wanted) found=1 } END { exit !found }' "$OUTPUT_DIR/initramfs-file-list.txt"
}
archive_has init || fail "initramfs /init missing"
archive_has bin/busybox || fail "initramfs BusyBox missing"
mkimage -A arm64 -O linux -T ramdisk -C gzip -n "Panther X2 N10 Debian root switch" -d "$OUTPUT_DIR/initramfs.cpio.gz" "$OUTPUT_DIR/uInitrd" >/dev/null
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$OUTPUT_DIR/uInitrd" "$MNT/boot/uInitrd"
mkdir -p "$MNT/boot/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-n10/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 N10 $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
strings "$MNT/boot/boot.scr" | grep -Fq 'rdinit=/init' || fail "boot.scr missing rdinit"
strings "$MNT/boot/boot.scr" | grep -Fq 'load mmc 1:1' || fail "boot.scr not loading TF boot partition"
mkdir -p "$MNT/boot/N10"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/N10/kernel.config"
install -m 0644 "$KERNEL_OUT/config-template" "$MNT/boot/N10/config-template"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/N10/KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/KERNEL-SHA256SUMS" "$MNT/boot/N10/KERNEL-SHA256SUMS"
install -m 0644 "$OUTPUT_DIR/initramfs.cpio.gz" "$MNT/boot/N10/initramfs.cpio.gz"

DTB="$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
MODEL="$(fdtget -t s "$DTB" / model 2>/dev/null || true)"
[ "$MODEL" = "Panther X2" ] || fail "compiled DTB model is not Panther X2"
DTB_SHA="$(sha256sum "$DTB" | awk '{print $1}')"
KERNEL_SHA="$(sha256sum "$MNT/boot/Image" | awk '{print $1}')"
UINITRD_SHA="$(sha256sum "$MNT/boot/uInitrd" | awk '{print $1}')"
INITRAMFS_SHA="$(sha256sum "$OUTPUT_DIR/initramfs.cpio.gz" | awk '{print $1}')" 
{
 echo "project=Panther-X2-N10"
 echo "kernel_release=$KERNELRELEASE"
 echo "base_image_gzip_sha256=$BASE_SHA"
 echo "u_boot_proper_sha256=$UBOOT_SHA"
 echo "image_kernel_sha256=$KERNEL_SHA"
 echo "image_dtb_sha256=$DTB_SHA"
 echo "uinitrd_sha256=$UINITRD_SHA"
 echo "initramfs_cpio_sha256=$INITRAMFS_SHA"
 echo "dtb_filename=dtb/rockchip/rk3566-panther-x2.dtb"
 echo "userspace=Debian-Bookworm-ARM64"
 echo "debian_snapshot=20261201T000000Z"
 echo "boot_chain=existing-eMMC-SPL-prerequisite-to-TF-LBA16384-U-Boot-proper-to-TF-PANTHER_BOOT"
 echo "image_is_self_contained_bootloader=no"
 echo "config_template_sha256=$(grep '^config_template_sha256=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "kernel_profile=$(grep '^kernel_profile=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_enabled=$(grep '^modules_enabled=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_built=$(grep '^modules_built=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_installed=$(grep '^modules_installed=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_packaged=$(grep '^modules_packaged=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "final_config_sha256=$(sha256sum "$KERNEL_OUT/kernel.config" | awk '{print $1}')"
 echo "dts_selection=$(grep '^dts_selection=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "dts_source_git_blob_sha1=$(grep '^dts_source_git_blob_sha1=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "automatic_network_setup=systemd_n10-network.service"
 echo "dhcp_failure_blocks_boot=no"
 echo "test_scope=kernel_boot_tf_detection_ethernet_enumeration_dhcp"
 echo "emmc_mount=no"
 echo "physical_media_write=NONE"
 echo "hardware_boot=NOT_RUN"
} > "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt"
cp "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/N10-IMAGE-MANIFEST.txt"
sync
umount "$MNT/data"; umount "$MNT/boot"
losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper changed"
python3 - "$IMAGE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains SPL in LBA64-16383")
print("TF SPL region LBA64-16383 remains empty: PASS")
PY
LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true
ensure_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"; e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"; LOOP=""
for node in "${NODES[@]}"; do rm -f "$node"; done
NODES=()
RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZIP_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
 echo "kernel_release=$KERNELRELEASE"
 echo "raw_image_bytes=$EXPECTED_RAW_BYTES"
 echo "raw_image_sha256=$RAW_SHA"
 echo "etcher_image=$(basename "$IMAGE_GZ")"
 echo "etcher_image_sha256=$GZIP_SHA"
 echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"
rm -rf "$MNT" "$INITRD"
echo "Etcher image ready: $IMAGE_GZ"
 "$OUTPUT_DIR/initramfs-file-list.txt" || fail "initramfs /init missing"
grep -Fxq './bin/busybox' "$OUTPUT_DIR/initramfs-file-list.txt" || fail "initramfs BusyBox missing"
mkimage -A arm64 -O linux -T ramdisk -C gzip -n "Panther X2 N10 Debian root switch" -d "$OUTPUT_DIR/initramfs.cpio.gz" "$OUTPUT_DIR/uInitrd" >/dev/null
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$OUTPUT_DIR/uInitrd" "$MNT/boot/uInitrd"
mkdir -p "$MNT/boot/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-n10/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 N10 $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
strings "$MNT/boot/boot.scr" | grep -Fq 'rdinit=/init' || fail "boot.scr missing rdinit"
strings "$MNT/boot/boot.scr" | grep -Fq 'load mmc 1:1' || fail "boot.scr not loading TF boot partition"
mkdir -p "$MNT/boot/N10"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/N10/kernel.config"
install -m 0644 "$KERNEL_OUT/config-template" "$MNT/boot/N10/config-template"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/N10/KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/KERNEL-SHA256SUMS" "$MNT/boot/N10/KERNEL-SHA256SUMS"
install -m 0644 "$OUTPUT_DIR/initramfs.cpio.gz" "$MNT/boot/N10/initramfs.cpio.gz"

DTB="$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
MODEL="$(fdtget -t s "$DTB" / model 2>/dev/null || true)"
[ "$MODEL" = "Panther X2" ] || fail "compiled DTB model is not Panther X2"
DTB_SHA="$(sha256sum "$DTB" | awk '{print $1}')"
KERNEL_SHA="$(sha256sum "$MNT/boot/Image" | awk '{print $1}')"
UINITRD_SHA="$(sha256sum "$MNT/boot/uInitrd" | awk '{print $1}')"
INITRAMFS_SHA="$(sha256sum "$OUTPUT_DIR/initramfs.cpio.gz" | awk '{print $1}')" 
{
 echo "project=Panther-X2-N10"
 echo "kernel_release=$KERNELRELEASE"
 echo "base_image_gzip_sha256=$BASE_SHA"
 echo "u_boot_proper_sha256=$UBOOT_SHA"
 echo "image_kernel_sha256=$KERNEL_SHA"
 echo "image_dtb_sha256=$DTB_SHA"
 echo "uinitrd_sha256=$UINITRD_SHA"
 echo "initramfs_cpio_sha256=$INITRAMFS_SHA"
 echo "dtb_filename=dtb/rockchip/rk3566-panther-x2.dtb"
 echo "userspace=Debian-Bookworm-ARM64"
 echo "debian_snapshot=20261201T000000Z"
 echo "boot_chain=existing-eMMC-SPL-prerequisite-to-TF-LBA16384-U-Boot-proper-to-TF-PANTHER_BOOT"
 echo "image_is_self_contained_bootloader=no"
 echo "config_template_sha256=$(grep '^config_template_sha256=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "kernel_profile=$(grep '^kernel_profile=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_enabled=$(grep '^modules_enabled=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_built=$(grep '^modules_built=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_installed=$(grep '^modules_installed=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_packaged=$(grep '^modules_packaged=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "final_config_sha256=$(sha256sum "$KERNEL_OUT/kernel.config" | awk '{print $1}')"
 echo "dts_selection=$(grep '^dts_selection=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "dts_source_git_blob_sha1=$(grep '^dts_source_git_blob_sha1=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "automatic_network_setup=systemd_n10-network.service"
 echo "dhcp_failure_blocks_boot=no"
 echo "test_scope=kernel_boot_tf_detection_ethernet_enumeration_dhcp"
 echo "emmc_mount=no"
 echo "physical_media_write=NONE"
 echo "hardware_boot=NOT_RUN"
} > "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt"
cp "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/N10-IMAGE-MANIFEST.txt"
sync
umount "$MNT/data"; umount "$MNT/boot"
losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper changed"
python3 - "$IMAGE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains SPL in LBA64-16383")
print("TF SPL region LBA64-16383 remains empty: PASS")
PY
LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true
ensure_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"; e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"; LOOP=""
for node in "${NODES[@]}"; do rm -f "$node"; done
NODES=()
RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZIP_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
 echo "kernel_release=$KERNELRELEASE"
 echo "raw_image_bytes=$EXPECTED_RAW_BYTES"
 echo "raw_image_sha256=$RAW_SHA"
 echo "etcher_image=$(basename "$IMAGE_GZ")"
 echo "etcher_image_sha256=$GZIP_SHA"
 echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"
rm -rf "$MNT" "$INITRD"
echo "Etcher image ready: $IMAGE_GZ"
 "$OUTPUT_DIR/initramfs-file-list.txt" || fail "initramfs BusyBox missing"
mkimage -A arm64 -O linux -T ramdisk -C gzip -n "Panther X2 N10 Debian root switch" -d "$OUTPUT_DIR/initramfs.cpio.gz" "$OUTPUT_DIR/uInitrd" >/dev/null
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$OUTPUT_DIR/uInitrd" "$MNT/boot/uInitrd"
mkdir -p "$MNT/boot/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-n10/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 N10 $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
strings "$MNT/boot/boot.scr" | grep -Fq 'rdinit=/init' || fail "boot.scr missing rdinit"
strings "$MNT/boot/boot.scr" | grep -Fq 'load mmc 1:1' || fail "boot.scr not loading TF boot partition"
mkdir -p "$MNT/boot/N10"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/N10/kernel.config"
install -m 0644 "$KERNEL_OUT/config-template" "$MNT/boot/N10/config-template"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/N10/KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/KERNEL-SHA256SUMS" "$MNT/boot/N10/KERNEL-SHA256SUMS"
install -m 0644 "$OUTPUT_DIR/initramfs.cpio.gz" "$MNT/boot/N10/initramfs.cpio.gz"

DTB="$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
MODEL="$(fdtget -t s "$DTB" / model 2>/dev/null || true)"
[ "$MODEL" = "Panther X2" ] || fail "compiled DTB model is not Panther X2"
DTB_SHA="$(sha256sum "$DTB" | awk '{print $1}')"
KERNEL_SHA="$(sha256sum "$MNT/boot/Image" | awk '{print $1}')"
UINITRD_SHA="$(sha256sum "$MNT/boot/uInitrd" | awk '{print $1}')"
INITRAMFS_SHA="$(sha256sum "$OUTPUT_DIR/initramfs.cpio.gz" | awk '{print $1}')" 
{
 echo "project=Panther-X2-N10"
 echo "kernel_release=$KERNELRELEASE"
 echo "base_image_gzip_sha256=$BASE_SHA"
 echo "u_boot_proper_sha256=$UBOOT_SHA"
 echo "image_kernel_sha256=$KERNEL_SHA"
 echo "image_dtb_sha256=$DTB_SHA"
 echo "uinitrd_sha256=$UINITRD_SHA"
 echo "initramfs_cpio_sha256=$INITRAMFS_SHA"
 echo "dtb_filename=dtb/rockchip/rk3566-panther-x2.dtb"
 echo "userspace=Debian-Bookworm-ARM64"
 echo "debian_snapshot=20261201T000000Z"
 echo "boot_chain=existing-eMMC-SPL-prerequisite-to-TF-LBA16384-U-Boot-proper-to-TF-PANTHER_BOOT"
 echo "image_is_self_contained_bootloader=no"
 echo "config_template_sha256=$(grep '^config_template_sha256=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "kernel_profile=$(grep '^kernel_profile=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_enabled=$(grep '^modules_enabled=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_built=$(grep '^modules_built=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_installed=$(grep '^modules_installed=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_packaged=$(grep '^modules_packaged=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "final_config_sha256=$(sha256sum "$KERNEL_OUT/kernel.config" | awk '{print $1}')"
 echo "dts_selection=$(grep '^dts_selection=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "dts_source_git_blob_sha1=$(grep '^dts_source_git_blob_sha1=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "automatic_network_setup=systemd_n10-network.service"
 echo "dhcp_failure_blocks_boot=no"
 echo "test_scope=kernel_boot_tf_detection_ethernet_enumeration_dhcp"
 echo "emmc_mount=no"
 echo "physical_media_write=NONE"
 echo "hardware_boot=NOT_RUN"
} > "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt"
cp "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/N10-IMAGE-MANIFEST.txt"
sync
umount "$MNT/data"; umount "$MNT/boot"
losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper changed"
python3 - "$IMAGE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains SPL in LBA64-16383")
print("TF SPL region LBA64-16383 remains empty: PASS")
PY
LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true
ensure_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"; e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"; LOOP=""
for node in "${NODES[@]}"; do rm -f "$node"; done
NODES=()
RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZIP_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
 echo "kernel_release=$KERNELRELEASE"
 echo "raw_image_bytes=$EXPECTED_RAW_BYTES"
 echo "raw_image_sha256=$RAW_SHA"
 echo "etcher_image=$(basename "$IMAGE_GZ")"
 echo "etcher_image_sha256=$GZIP_SHA"
 echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"
rm -rf "$MNT" "$INITRD"
echo "Etcher image ready: $IMAGE_GZ"
 "$OUTPUT_DIR/initramfs-file-list.txt" || fail "initramfs /init missing"
grep -Fxq './bin/busybox' "$OUTPUT_DIR/initramfs-file-list.txt" || fail "initramfs BusyBox missing"
mkimage -A arm64 -O linux -T ramdisk -C gzip -n "Panther X2 N10 Debian root switch" -d "$OUTPUT_DIR/initramfs.cpio.gz" "$OUTPUT_DIR/uInitrd" >/dev/null
install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -m 0644 "$OUTPUT_DIR/uInitrd" "$MNT/boot/uInitrd"
mkdir -p "$MNT/boot/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-n10/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 N10 $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
strings "$MNT/boot/boot.scr" | grep -Fq 'rdinit=/init' || fail "boot.scr missing rdinit"
strings "$MNT/boot/boot.scr" | grep -Fq 'load mmc 1:1' || fail "boot.scr not loading TF boot partition"
mkdir -p "$MNT/boot/N10"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/N10/kernel.config"
install -m 0644 "$KERNEL_OUT/config-template" "$MNT/boot/N10/config-template"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/N10/KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/KERNEL-SHA256SUMS" "$MNT/boot/N10/KERNEL-SHA256SUMS"
install -m 0644 "$OUTPUT_DIR/initramfs.cpio.gz" "$MNT/boot/N10/initramfs.cpio.gz"

DTB="$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
MODEL="$(fdtget -t s "$DTB" / model 2>/dev/null || true)"
[ "$MODEL" = "Panther X2" ] || fail "compiled DTB model is not Panther X2"
DTB_SHA="$(sha256sum "$DTB" | awk '{print $1}')"
KERNEL_SHA="$(sha256sum "$MNT/boot/Image" | awk '{print $1}')"
UINITRD_SHA="$(sha256sum "$MNT/boot/uInitrd" | awk '{print $1}')"
INITRAMFS_SHA="$(sha256sum "$OUTPUT_DIR/initramfs.cpio.gz" | awk '{print $1}')" 
{
 echo "project=Panther-X2-N10"
 echo "kernel_release=$KERNELRELEASE"
 echo "base_image_gzip_sha256=$BASE_SHA"
 echo "u_boot_proper_sha256=$UBOOT_SHA"
 echo "image_kernel_sha256=$KERNEL_SHA"
 echo "image_dtb_sha256=$DTB_SHA"
 echo "uinitrd_sha256=$UINITRD_SHA"
 echo "initramfs_cpio_sha256=$INITRAMFS_SHA"
 echo "dtb_filename=dtb/rockchip/rk3566-panther-x2.dtb"
 echo "userspace=Debian-Bookworm-ARM64"
 echo "debian_snapshot=20261201T000000Z"
 echo "boot_chain=existing-eMMC-SPL-prerequisite-to-TF-LBA16384-U-Boot-proper-to-TF-PANTHER_BOOT"
 echo "image_is_self_contained_bootloader=no"
 echo "config_template_sha256=$(grep '^config_template_sha256=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "kernel_profile=$(grep '^kernel_profile=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_enabled=$(grep '^modules_enabled=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_built=$(grep '^modules_built=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_installed=$(grep '^modules_installed=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "modules_packaged=$(grep '^modules_packaged=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "final_config_sha256=$(sha256sum "$KERNEL_OUT/kernel.config" | awk '{print $1}')"
 echo "dts_selection=$(grep '^dts_selection=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "dts_source_git_blob_sha1=$(grep '^dts_source_git_blob_sha1=' "$KERNEL_OUT/KERNEL-MANIFEST.txt" | cut -d= -f2-)"
 echo "automatic_network_setup=systemd_n10-network.service"
 echo "dhcp_failure_blocks_boot=no"
 echo "test_scope=kernel_boot_tf_detection_ethernet_enumeration_dhcp"
 echo "emmc_mount=no"
 echo "physical_media_write=NONE"
 echo "hardware_boot=NOT_RUN"
} > "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt"
cp "$MNT/boot/N10/N10-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/N10-IMAGE-MANIFEST.txt"
sync
umount "$MNT/data"; umount "$MNT/boot"
losetup -d "$LOOP"; LOOP=""
sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper changed"
python3 - "$IMAGE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains SPL in LBA64-16383")
print("TF SPL region LBA64-16383 remains empty: PASS")
PY
LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"
partprobe "$LOOP"; udevadm settle || true
ensure_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"; e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"; LOOP=""
for node in "${NODES[@]}"; do rm -f "$node"; done
NODES=()
RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZIP_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
 echo "kernel_release=$KERNELRELEASE"
 echo "raw_image_bytes=$EXPECTED_RAW_BYTES"
 echo "raw_image_sha256=$RAW_SHA"
 echo "etcher_image=$(basename "$IMAGE_GZ")"
 echo "etcher_image_sha256=$GZIP_SHA"
 echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"
rm -rf "$MNT" "$INITRD"
echo "Etcher image ready: $IMAGE_GZ"
