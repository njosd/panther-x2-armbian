#!/usr/bin/env bash
set -euo pipefail
KERNEL_OUT="${1:?usage: pack-image.sh KERNEL_OUT ARMBIAN_ROOTFS_DIR UBOOT_PROPER OUTPUT_DIR REPO_ROOT}"
ROOTFS_DIR="${2:?missing Armbian ARM64 rootfs directory}"
UBOOT_PROPER="${3:?missing verified U-Boot proper}"
OUTPUT_DIR="${4:?missing output directory}"
REPO_ROOT="${5:?missing repository root}"

# Fixed SU08G geometry. The complete Armbian userspace is kept; only the
# partition references and the Panther-specific boot payload are adapted.
RAW_IMAGE_BYTES=7948206080
BOOT_START_LBA=32768
BOOT_END_LBA=1081343
ROOT_START_LBA=1081344
UBOOT_START_LBA=16384
UBOOT_SECTORS=2861
EXPECTED_UBOOT_SHA256=a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce
fail(){ echo "ERROR: $*" >&2; exit 1; }

for f in \
  "$UBOOT_PROPER" \
  "$KERNEL_OUT/boot/Image" \
  "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
  "$KERNEL_OUT/kernel.config" \
  "$KERNEL_OUT/KERNEL-MANIFEST.txt" \
  "$KERNEL_OUT/KERNEL-SHA256SUMS" \
  "$ROOTFS_DIR/usr/lib/systemd/systemd" \
  "$ROOTFS_DIR/lib/systemd/system/NetworkManager.service" \
  "$ROOTFS_DIR/etc/armbian-release" \
  "$ROOTFS_DIR/root/.not_logged_in_yet" \
  "$ROOTFS_DIR/usr/lib/armbian/armbian-firstlogin" \
  "$ROOTFS_DIR/lib/systemd/system/armbian-firstrun.service" \
  "$ROOTFS_DIR/etc/systemd/network/10-panther-x2-eth0.link" \
  "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" \
  "$ROOTFS_DIR/ROOTFS-PACKAGES.txt"; do
  if [ "$f" = "$ROOTFS_DIR/root/.not_logged_in_yet" ]; then
    # Armbian creates this first-login marker as an intentionally empty file.
    [ -e "$f" ] || fail "required input missing: $f"
  else
    [ -s "$f" ] || fail "required input missing or empty: $f"
  fi
done
[ -L "$ROOTFS_DIR/sbin/init" ] || [ -x "$ROOTFS_DIR/sbin/init" ] || fail "Armbian /sbin/init link or executable missing"
[ "$(id -u)" -eq 0 ] || fail "image assembly requires root"
(cd "$KERNEL_OUT" && sha256sum -c KERNEL-SHA256SUMS) || fail "kernel payload checksum mismatch"
[ "$(sha256sum "$UBOOT_PROPER" | awk '{print $1}')" = "$EXPECTED_UBOOT_SHA256" ] || fail "U-Boot proper SHA-256 mismatch"
[ "$(stat -c '%s' "$UBOOT_PROPER")" -eq $((UBOOT_SECTORS * 512)) ] || fail "unexpected U-Boot proper size"
grep -Fxq 'rootfs_distribution=Armbian' "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" || fail "rootfs manifest is not Armbian"
grep -Fxq 'networking_stack=NetworkManager' "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" || fail "rootfs is not using Armbian NetworkManager defaults"

KERNELRELEASE="$(sed -n 's/^kernel_release=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
REQUESTED_VERSION="$(sed -n 's/^requested_kernel_version=//p' "$KERNEL_OUT/KERNEL-MANIFEST.txt")"
[ -n "$KERNELRELEASE" ] && [ -n "$REQUESTED_VERSION" ] || fail "kernel manifest identity missing"
case "$KERNELRELEASE" in "$REQUESTED_VERSION"|"$REQUESTED_VERSION"+*|"$REQUESTED_VERSION"-*) ;; *) fail "kernel release does not match requested version" ;; esac
IMAGE="$OUTPUT_DIR/panther-x2-linux-$KERNELRELEASE-NA-Armbian-Etcher.img"
IMAGE_GZ="$IMAGE.gz"
MNT="$OUTPUT_DIR/mnt"
mkdir -p "$OUTPUT_DIR" "$MNT/boot" "$MNT/root"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
IMAGE="$OUTPUT_DIR/$(basename "$IMAGE")"
IMAGE_GZ="$IMAGE.gz"
MNT="$OUTPUT_DIR/mnt"
LOOP=""
NODES=()
cleanup(){
  set +e
  mountpoint -q "$MNT/root" && umount "$MNT/root"
  mountpoint -q "$MNT/boot" && umount "$MNT/boot"
  [ -z "$LOOP" ] || losetup -d "$LOOP"
  for n in "${NODES[@]}"; do rm -f "$n"; done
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

truncate -s "$RAW_IMAGE_BYTES" "$IMAGE"
sgdisk --zap-all "$IMAGE"
sgdisk --clear \
  --new=1:$BOOT_START_LBA:$BOOT_END_LBA --typecode=1:8300 --change-name=1:PANTHER_BOOT \
  --new=2:$ROOT_START_LBA:0 --typecode=2:8300 --change-name=2:PANTHER_ROOT \
  "$IMAGE"
# Existing eMMC SPL is the boot prerequisite. The TF image carries U-Boot
# proper at LBA 16384 and does not duplicate or write the eMMC SPL.
dd if="$UBOOT_PROPER" of="$IMAGE" bs=512 seek="$UBOOT_START_LBA" conv=notrunc,fsync status=none
LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"
udevadm settle || true
ensure_nodes "$LOOP"
BOOT="${LOOP}p1"
ROOT="${LOOP}p2"
[ -b "$BOOT" ] && [ -b "$ROOT" ] || fail "new GPT partition devices were not created"
mkfs.ext4 -F -L PANTHER_BOOT "$BOOT" >/dev/null
mkfs.ext3 -F -L PANTHER_ROOT "$ROOT" >/dev/null
mount "$BOOT" "$MNT/boot"
mount "$ROOT" "$MNT/root"

cp -a "$ROOTFS_DIR/." "$MNT/root/"
install -m 0644 "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" "$OUTPUT_DIR/ROOTFS-MANIFEST.txt"
install -m 0644 "$ROOTFS_DIR/ROOTFS-PACKAGES.txt" "$OUTPUT_DIR/ROOTFS-PACKAGES.txt"
install -D -m 0644 "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" "$MNT/root/etc/panther-x2-rootfs-manifest"
install -D -m 0644 "$ROOTFS_DIR/ROOTFS-PACKAGES.txt" "$MNT/root/etc/panther-x2-rootfs-packages.txt"
rm -f "$MNT/root/ROOTFS-MANIFEST.txt" "$MNT/root/ROOTFS-PACKAGES.txt"

# Copy any Armbian /boot assets, then replace only the kernel/DTB/boot script.
mkdir -p "$MNT/root/boot"
find "$MNT/root/boot" -maxdepth 1 -type f \
  \( -name Image -o -name 'vmlinuz*' -o -name 'uInitrd*' \) -delete
cp -a "$MNT/root/boot/." "$MNT/boot/"
find "$MNT/boot" -maxdepth 1 -type f \
  \( -name Image -o -name 'vmlinuz*' -o -name 'uInitrd*' \) -delete
rm -rf "$MNT/boot/dtb"

mkdir -p "$MNT/root/etc" "$MNT/root/lib/modules"
rm -rf "$MNT/root/lib/modules/"*
cp -a "$KERNEL_OUT/modules-root/lib/modules/." "$MNT/root/lib/modules/"
install -D -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/root/etc/panther-x2-build-manifest"
depmod -b "$MNT/root" "$KERNELRELEASE"

printf 'panther-x2\n' > "$MNT/root/etc/hostname"
python3 - "$MNT/root/etc/hosts" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
lines = p.read_text().splitlines() if p.exists() else []
out, found = [], False
for line in lines:
    stripped = line.strip()
    if stripped and not stripped.startswith("#"):
        fields = stripped.split()
        if fields and fields[0] == "127.0.1.1":
            out.append("127.0.1.1 panther-x2")
            found = True
            continue
    out.append(line)
if not found:
    out.append("127.0.1.1 panther-x2")
p.write_text("\n".join(out) + "\n")
PY

# The rootfs cache carries a dummy /usr fstab entry for initramfs generation.
# Panther X2 uses one root partition, so remove only that exact placeholder.
# Rewrite / and /boot to this image's GPT partition labels; preserve all else.
python3 - "$MNT/root/etc/fstab" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
if not p.exists():
    raise SystemExit("Armbian /etc/fstab is missing")
lines = p.read_text().splitlines()
out = []
seen = {"/": 0, "/boot": 0}
for line in lines:
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
        out.append(line)
        continue
    fields = stripped.split()
    if len(fields) >= 3 and fields[1] == "/usr":
        if fields[0] == "/dev/mmcblk0p2" and fields[2] == "ext4":
            continue
        raise SystemExit("unexpected /usr mount entry; refusing to discard a non-placeholder mount")
    if len(fields) >= 2 and fields[1] in seen:
        mountpoint = fields[1]
        seen[mountpoint] += 1
        if seen[mountpoint] > 1:
            raise SystemExit(f"multiple fstab entries for {mountpoint}")
        while len(fields) < 6:
            fields.append("0")
        if mountpoint == "/":
            fields[0], fields[2], fields[5] = "PARTLABEL=PANTHER_ROOT", "ext3", "1"
        else:
            fields[0], fields[2], fields[5] = "PARTLABEL=PANTHER_BOOT", "ext4", "2"
        out.append("\t".join(fields))
    else:
        out.append(line)
if not seen["/"]:
    out.append("PARTLABEL=PANTHER_ROOT\t/\text3\tdefaults,noatime,errors=remount-ro\t0\t1")
if not seen["/boot"]:
    out.append("PARTLABEL=PANTHER_BOOT\t/boot\text4\tdefaults\t0\t2")
p.write_text("\n".join(out) + "\n")
PY

install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT/boot/Image"
install -D -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-na/boot.cmd" "$MNT/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 NA $KERNELRELEASE" -d "$MNT/boot/boot.cmd" "$MNT/boot/boot.scr" >/dev/null
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT/boot/NA-kernel.config"
install -m 0644 "$KERNEL_OUT/KERNEL-MANIFEST.txt" "$MNT/boot/NA-KERNEL-MANIFEST.txt"
mkdir -p "$MNT/boot/BUILD-MANIFEST"
install -m 0644 "$KERNEL_OUT/KERNEL-SHA256SUMS" "$MNT/boot/BUILD-MANIFEST/KERNEL-SHA256SUMS"
install -m 0644 "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" "$MNT/boot/BUILD-MANIFEST/ROOTFS-MANIFEST.txt"
install -m 0644 "$ROOTFS_DIR/ROOTFS-PACKAGES.txt" "$MNT/boot/BUILD-MANIFEST/ROOTFS-PACKAGES.txt"

DTB_MODEL="$(fdtget -t s "$MNT/boot/dtb/rockchip/rk3566-panther-x2.dtb" / model 2>/dev/null || true)"
[ "$DTB_MODEL" = "Panther X2" ] || fail "packaged DTB model is not Panther X2"
strings "$MNT/boot/boot.scr" | grep -Fq 'root=PARTLABEL=PANTHER_ROOT' || fail "boot.scr root partition label mismatch"
strings "$MNT/boot/boot.scr" | grep -Fq 'rootfstype=ext3' || fail "boot.scr root filesystem type mismatch"
strings "$MNT/boot/boot.scr" | grep -Fq 'load mmc 1:1' || fail "boot.scr does not load from the expected TF device"
awk '$1 == "PARTLABEL=PANTHER_ROOT" && $2 == "/" && $3 == "ext3" { root=1 } $1 == "PARTLABEL=PANTHER_BOOT" && $2 == "/boot" && $3 == "ext4" { boot=1 } END { exit !(root && boot) }' "$MNT/root/etc/fstab" || fail "Armbian fstab partition entries are not correct"
grep -Fq 'renderer: NetworkManager' "$MNT/root/etc/netplan/00-default-use-network-manager.yaml" || fail "Armbian NetworkManager default was not preserved"
grep -Fxq 'Path=platform-fe010000.ethernet' "$MNT/root/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 link path mismatch"
grep -Fxq 'Type=ether' "$MNT/root/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 link type mismatch"
grep -Fxq 'Name=eth0' "$MNT/root/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 link name mismatch"
test -e "$MNT/root/root/.not_logged_in_yet" || fail "Armbian first-login marker missing from final rootfs"
systemctl --root="$MNT/root" is-enabled armbian-firstrun.service >/dev/null || fail "Armbian first-run service is not enabled in final rootfs"
test -e "$MNT/root/etc/systemd/system/serial-getty@.service.d/override.conf" || fail "Armbian serial autologin override missing from final rootfs"

# Record provenance inside the image and alongside the Etcher artifact.
cat "$KERNEL_OUT/KERNEL-MANIFEST.txt" > "$MNT/boot/BUILD-MANIFEST/IMAGE-MANIFEST.txt"
cat "$ROOTFS_DIR/ROOTFS-MANIFEST.txt" >> "$MNT/boot/BUILD-MANIFEST/IMAGE-MANIFEST.txt"
{
  echo "image_profile=NA-Armbian-default-function"
  echo "userspace=Armbian-Noble-ARM64-standard-CLI"
  echo "rootfs_source=armbian-build-rootfs-cache"
  echo "rootfs_build_repository=https://github.com/armbian/build"
  echo "rootfs_build_commit=$(sed -n 's/^rootfs_source_commit=//p' "$ROOTFS_DIR/ROOTFS-MANIFEST.txt")"
  echo "rootfs_profile=BUILD_MINIMAL-no,BUILD_DESKTOP-no"
  echo "rootfs_networking=Armbian-default-NetworkManager-Netplan-DHCP"
  echo "rootfs_network_interface_name=eth0"
  echo "rootfs_network_interface_name_rule=systemd-link-Path-platform-fe010000.ethernet"
  echo "rootfs_network_interface_configuration=Armbian-default-NetworkManager-Netplan-DHCP-unchanged"
  echo "rootfs_first_login=upstream-Armbian"
  echo "rootfs_console_login=upstream-Armbian-root-autologin-first-login"
  echo "manual_package_installations=none"
  echo "manual_package_removals=none"
  echo "hardware_software_pruning=none-no-unsupported-package-confirmed"
  echo "test_rootfs_inherited=no"
  echo "test_image_inherited=no"
  echo "partition_table_source=created-by-pack-image.sh"
  echo "raw_image_bytes=$RAW_IMAGE_BYTES"
  echo "partition_1=PANTHER_BOOT:$BOOT_START_LBA-$BOOT_END_LBA:ext4"
  echo "partition_2=PANTHER_ROOT:$ROOT_START_LBA:ext3"
  echo "kernel_modules=complete-modules_install-tree"
  echo "kernel_config=upstream-arm64-defconfig"
  echo "u_boot_proper_sha256=$EXPECTED_UBOOT_SHA256"
  echo "u_boot_proper_location=TF-LBA-$UBOOT_START_LBA"
  echo "spl_location=existing-eMMC-SPL-prerequisite-not-included-in-TF-image"
  echo "boot_chain=existing-eMMC-SPL-to-TF-LBA16384-U-Boot-proper-to-TF-PANTHER_BOOT"
  echo "image_is_self_contained_bootloader=no"
  echo "hardware_boot=NOT_RUN"
} >> "$MNT/boot/BUILD-MANIFEST/IMAGE-MANIFEST.txt"
cp "$MNT/boot/BUILD-MANIFEST/IMAGE-MANIFEST.txt" "$OUTPUT_DIR/IMAGE-MANIFEST.txt"
sync
umount "$MNT/root"
umount "$MNT/boot"
losetup -d "$LOOP"
LOOP=""

sgdisk -v "$IMAGE"
dd if="$IMAGE" bs=512 skip="$UBOOT_START_LBA" count="$UBOOT_SECTORS" status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$UBOOT_PROPER" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "U-Boot proper readback differs from input"
python3 - "$IMAGE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains data in reserved SPL area LBA64-16383")
print("TF SPL area LBA64-16383 remains empty as required by the existing eMMC-SPL boot chain: PASS")
PY

LOOP="$(losetup --find --show --partscan --read-only "$IMAGE")"
partprobe "$LOOP"
udevadm settle || true
ensure_nodes "$LOOP"
[ "$(blkid -s LABEL -o value "${LOOP}p1")" = "PANTHER_BOOT" ] || fail "boot filesystem label mismatch"
[ "$(blkid -s LABEL -o value "${LOOP}p2")" = "PANTHER_ROOT" ] || fail "root filesystem label mismatch"
[ "$(blkid -s TYPE -o value "${LOOP}p2")" = "ext3" ] || fail "root filesystem type is not ext3"
e2fsck -fn "${LOOP}p1"
e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"
LOOP=""
for n in "${NODES[@]}"; do rm -f "$n"; done
NODES=()

RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZ_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
{
  echo "requested_kernel_version=$REQUESTED_VERSION"
  echo "kernel_release=$KERNELRELEASE"
  echo "raw_image_bytes=$RAW_IMAGE_BYTES"
  echo "raw_image_sha256=$RAW_SHA"
  echo "etcher_image=$(basename "$IMAGE_GZ")"
  echo "etcher_image_sha256=$GZ_SHA"
  echo "hardware_boot=NOT_RUN"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
rm -f "$IMAGE"
rm -rf "$MNT"
echo "NA Armbian Etcher image ready: $IMAGE_GZ"
