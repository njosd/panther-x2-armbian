#!/usr/bin/env bash
set -euo pipefail

ARMBIAN_IMAGE="${1:?usage: adapt-armbian-image.sh ARMBIAN_IMAGE KERNEL_OUT UBOOT_PROPER OUTPUT_DIR ARMBIAN_COMMIT}"
KERNEL_OUT="${2:?missing kernel payload directory}"
UBOOT_PROPER="${3:?missing verified U-Boot proper}"
OUTPUT_DIR="${4:?missing output directory}"
ARMBIAN_COMMIT="${5:?missing pinned Armbian commit}"

UBOOT_START_LBA=16384
UBOOT_SECTORS=2861
EXPECTED_UBOOT_SHA256=a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce
ROOT_START_LBA=32768
fail(){ echo "ERROR: $*" >&2; exit 1; }

for f in \
  "$ARMBIAN_IMAGE" "$UBOOT_PROPER" \
  "$KERNEL_OUT/boot/Image" \
  "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
  "$KERNEL_OUT/kernel.config" \
  "$KERNEL_OUT/KERNEL-MANIFEST.txt" \
  "$KERNEL_OUT/KERNEL-SHA256SUMS"; do
  [ -s "$f" ] || fail "required input missing: $f"
done
[ -d "$KERNEL_OUT/modules-root/lib/modules" ] || fail "kernel modules tree missing"
[ "$(id -u)" -eq 0 ] || fail "image adaptation requires root"
(cd "$KERNEL_OUT" && sha256sum -c KERNEL-SHA256SUMS) || fail "kernel payload checksum mismatch"
for option in \
  CONFIG_MMC=y CONFIG_MMC_BLOCK=y \
  CONFIG_MMC_SDHCI=y CONFIG_MMC_SDHCI_PLTFM=y CONFIG_MMC_SDHCI_OF_DWCMSHC=y \
  CONFIG_MMC_DW=y CONFIG_MMC_DW_PLTFM=y CONFIG_MMC_DW_ROCKCHIP=y \
  CONFIG_I2C_RK3X=y CONFIG_MFD_RK808=y CONFIG_REGULATOR_RK808=y CONFIG_GPIO_ROCKCHIP=y CONFIG_PINCTRL_ROCKCHIP=y \
  CONFIG_ROCKCHIP_IODOMAIN=y CONFIG_ROCKCHIP_PM_DOMAINS=y CONFIG_CLK_RK3568=y \
  CONFIG_EFI_PARTITION=y CONFIG_EXT4_FS=y; do
  grep -Fxq "$option" "$KERNEL_OUT/kernel.config" || fail "kernel lacks built-in root boot dependency: $option"
done
[ "$(sha256sum "$UBOOT_PROPER" | awk '{print $1}')" = "$EXPECTED_UBOOT_SHA256" ] || fail "U-Boot proper SHA-256 mismatch"
[ "$(stat -c '%s' "$UBOOT_PROPER")" -eq $((UBOOT_SECTORS * 512)) ] || fail "unexpected U-Boot proper size"

KERNEL_RELEASE="$(sed -n 's/^kernel_release=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
REQUESTED_VERSION="$(sed -n 's/^requested_kernel_version=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
[ -n "$KERNEL_RELEASE" ] && [ -n "$REQUESTED_VERSION" ] || fail "kernel identity missing"

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
IMAGE="$OUTPUT_DIR/panther-x2-linux-$KERNEL_RELEASE-NA-Armbian.img"
cp --reflink=auto --sparse=always "$ARMBIAN_IMAGE" "$IMAGE"
test -s "$IMAGE"

# The pinned Armbian image has one GPT root partition beginning at LBA 32768.
# Keep its partition table, ext4 filesystem, UUID, fstab and first-boot setup.
sgdisk -v "$IMAGE" >/dev/null || fail "Armbian image GPT is invalid"
PART_START="$(sgdisk -i 1 "$IMAGE" | sed -n 's/^First sector: *\([0-9]*\).*/\1/p')"
[ "$PART_START" = "$ROOT_START_LBA" ] || fail "unexpected Armbian root partition start: $PART_START"
PART_COUNT="$(sgdisk -p "$IMAGE" | awk '/^[[:space:]]*[0-9]+[[:space:]]/ {n++} END {print n+0}')"
[ "$PART_COUNT" -eq 1 ] || fail "expected the original single-partition Armbian image"

# Existing eMMC SPL is the boot prerequisite. Place only U-Boot proper in
# the reserved pre-partition area of the TF image.
RESERVED="$(dd if="$IMAGE" bs=512 skip="$UBOOT_START_LBA" count="$UBOOT_SECTORS" status=none | sha256sum | awk '{print $1}')"
ZERO_SHA="$(head -c $((UBOOT_SECTORS * 512)) /dev/zero | sha256sum | awk '{print $1}')"
[ "$RESERVED" = "$ZERO_SHA" ] || fail "U-Boot proper target area is not empty"
dd if="$UBOOT_PROPER" of="$IMAGE" bs=512 seek="$UBOOT_START_LBA" conv=notrunc,fsync status=none

MNT="$(mktemp -d)"
LOOP=""
NODES=()
cleanup(){
  set +e
  mountpoint -q "$MNT/root" && umount "$MNT/root"
  [ -z "$LOOP" ] || losetup -d "$LOOP"
  for n in "${NODES[@]}"; do rm -f "$n"; done
  rmdir "$MNT" 2>/dev/null
}
ensure_nodes(){
  local name="${1##*/}" p base major minor
  for p in /sys/block/"$name"/"$name"p*; do
    [ -r "$p/dev" ] || continue
    base="${p##*/}"
    IFS=: read -r major minor < "$p/dev"
    if [ ! -b "/dev/$base" ]; then
      mknod "/dev/$base" b "$major" "$minor"
      chmod 0600 "/dev/$base"
      NODES+=("/dev/$base")
    fi
  done
}
trap cleanup EXIT

mkdir -p "$MNT/root"
LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"
udevadm settle || true
ensure_nodes "$LOOP"
ROOT_PART="${LOOP}p1"
[ -b "$ROOT_PART" ] || fail "Armbian root partition device missing"
[ "$(blkid -s TYPE -o value "$ROOT_PART")" = "ext4" ] || fail "Armbian root partition is not ext4"
ROOT_PARTUUID="$(blkid -s PARTUUID -o value "$ROOT_PART")"
[ -n "$ROOT_PARTUUID" ] || fail "Armbian root partition PARTUUID missing"
mount "$ROOT_PART" "$MNT/root"
ROOT="$MNT/root"
[ -d "$ROOT/boot" ] || fail "Armbian /boot directory missing"
mkdir -p "$ROOT/lib/modules"

install -m 0644 "$KERNEL_OUT/boot/Image" "$ROOT/boot/Image"
install -D -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
  "$ROOT/boot/dtb/rockchip/rk3566-panther-x2.dtb"

# Install only the modules belonging to this requested kernel release.
rm -rf "$ROOT/lib/modules/$KERNEL_RELEASE"
cp -a "$KERNEL_OUT/modules-root/lib/modules/$KERNEL_RELEASE" "$ROOT/lib/modules/"
depmod -b "$ROOT" "$KERNEL_RELEASE"

# Preserve Armbian's native boot flow, environment and overlay handling.
# The board configuration supplies BOOT_FDT_FILE and SERIALCON; the original
# Armbian boot.scr consumes armbianEnv.txt and loads Image/uInitrd/DTB.
for required in \
  "$ROOT/boot/boot.scr" \
  "$ROOT/boot/boot.cmd" \
  "$ROOT/boot/armbianEnv.txt"; do
  [ -s "$required" ] || fail "required original Armbian boot component missing: $required"
done
grep -Eq 'fdtfile=.*rk3566-panther-x2[.]dtb' "$ROOT/boot/armbianEnv.txt" || \
  fail "Armbian armbianEnv.txt does not select the Panther X2 DTB"
# Without an initramfs, the kernel can resolve PARTUUID directly but cannot
# resolve filesystem UUID= (that normally needs initramfs userspace).
ROOTDEV_LINES="$(grep -Ec '^rootdev=' "$ROOT/boot/armbianEnv.txt" || true)"
case "$ROOTDEV_LINES" in
  0) printf '\nrootdev=PARTUUID=%s\n' "$ROOT_PARTUUID" >> "$ROOT/boot/armbianEnv.txt" ;;
  1) sed -i "s|^rootdev=.*$|rootdev=PARTUUID=$ROOT_PARTUUID|" "$ROOT/boot/armbianEnv.txt" ;;
  *) fail "Armbian armbianEnv.txt contains multiple rootdev entries" ;;
esac
grep -Fxq "rootdev=PARTUUID=$ROOT_PARTUUID" "$ROOT/boot/armbianEnv.txt" || \
  fail "could not set kernel-resolvable root PARTUUID"
grep -Fq 'armbianEnv.txt' "$ROOT/boot/boot.cmd" || \
  fail "original Armbian boot.cmd does not import armbianEnv.txt"
grep -Fq 'fdt apply' "$ROOT/boot/boot.cmd" || \
  fail "original Armbian boot.cmd does not preserve DT overlay handling"
# BOARDFAMILY=rk35xx must produce the pinned rk35xx family boot script.
grep -Fxq 'setenv serialcon "ttyS2"' "$ROOT/boot/boot.cmd" || \
  fail "Armbian image does not contain the expected rk35xx boot script"
grep -Fxq 'setenv rootdev ""' "$ROOT/boot/boot.cmd" || \
  fail "unexpected Armbian rk35xx root-device boot logic"

# The replacement kernel has built-in MMC/GPT/ext4 root support. Do not load
# an initramfs generated for Armbian's unrelated kernel release. Adapt only
# the initramfs load and booti argument; keep all other Armbian boot logic.
INITRD_LOAD='load ${devtype} ${devnum}:${distro_bootpart} ${ramdisk_addr_r} ${prefix}uInitrd'
BOOTI_WITH_INITRD='booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}'
[ "$(grep -Fxc "$INITRD_LOAD" "$ROOT/boot/boot.cmd")" -eq 1 ] || \
  fail "unexpected Armbian initramfs load command"
[ "$(grep -Fxc "$BOOTI_WITH_INITRD" "$ROOT/boot/boot.cmd")" -eq 1 ] || \
  fail "unexpected Armbian booti command"
sed -i 's|^load ${devtype} ${devnum}:${distro_bootpart} ${ramdisk_addr_r} ${prefix}uInitrd$|# Panther X2: root storage drivers are built in; no initramfs needed|' "$ROOT/boot/boot.cmd"
sed -i 's|^booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}$|booti ${kernel_addr_r} - ${fdt_addr_r}|' "$ROOT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Armbian Panther X2" \
  -d "$ROOT/boot/boot.cmd" "$ROOT/boot/boot.scr" >/dev/null

# Remove modules for the unrelated kernel shipped by the generic image.
# Keep only the exact release built above.
while IFS= read -r old_modules; do
  [ "$old_modules" = "$ROOT/lib/modules/$KERNEL_RELEASE" ] || rm -rf "$old_modules"
done < <(find "$ROOT/lib/modules" -mindepth 1 -maxdepth 1 -type d -print)

DTB_MODEL="$(fdtget -t s "$ROOT/boot/dtb/rockchip/rk3566-panther-x2.dtb" / model 2>/dev/null || true)"
[ "$DTB_MODEL" = "Panther X2" ] || fail "selected DTB model is not Panther X2"
sync
umount "$ROOT"
losetup -d "$LOOP"
LOOP=""
for n in "${NODES[@]}"; do rm -f "$n"; done
NODES=()
rmdir "$MNT"
trap - EXIT

sgdisk -v "$IMAGE" >/dev/null || fail "adapted Armbian image GPT is invalid"
IMAGE_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
UBOOT_SHA="$(sha256sum "$UBOOT_PROPER" | awk '{print $1}')"
{
  echo "image_profile=Panther-X2-Armbian-upstream-userspace"
  echo "armbian_build_repository=https://github.com/armbian/build"
  echo "armbian_build_commit=$ARMBIAN_COMMIT"
  echo "armbian_board=panther-x2"
  echo "armbian_release=noble"
  echo "armbian_rootfs=original-Armbian-ext4-image"
  echo "armbian_userspace_customization=none"
  echo "kernel_source_repository=$(sed -n 's/^source_repository=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
  echo "kernel_source_commit=$(sed -n 's/^source_commit=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
  echo "kernel_release=$KERNEL_RELEASE"
  echo "kernel_config=upstream-arm64-defconfig-plus-builtin-TF-root-storage-RK809-and-ext4"
  echo "armbian_boot_flow=original-Armbian-with-no-initramfs-adaptation"
  echo "armbian_initramfs=not-loaded-built-in-root-storage-support"
  echo "armbian_env=original-armbianEnv.txt-preserved"
  echo "dtb_sha256=$(sha256sum "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" | awk '{print $1}')"
  echo "u_boot_proper_sha256=$UBOOT_SHA"
  echo "u_boot_proper_lba=$UBOOT_START_LBA"
  echo "spl_source=existing-eMMC-SPL"
  echo "root_partition_start_lba=$ROOT_START_LBA"
  echo "root_partition_partuuid=$ROOT_PARTUUID"
  echo "root_filesystem=ext4"
  echo "image_sha256=$IMAGE_SHA"
} > "$OUTPUT_DIR/IMAGE-MANIFEST.txt"

echo "Panther X2 Armbian image adapted: $IMAGE"
