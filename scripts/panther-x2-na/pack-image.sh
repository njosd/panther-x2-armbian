#!/usr/bin/env bash
set -euo pipefail

KERNEL_OUT="${1:?usage: pack-image.sh KERNEL_OUT ARMBIAN_IMAGE UBOOT_PROPER OUTPUT_DIR REPO_ROOT ARMBIAN_COMMIT}"
ARMBIAN_IMAGE="${2:?missing native Armbian image}"
UBOOT_PROPER="${3:?missing verified U-Boot proper}"
OUTPUT_DIR="${4:?missing output directory}"
REPO_ROOT="${5:?missing repository root}"
ARMBIAN_COMMIT="${6:?missing pinned Armbian commit}"

UBOOT_START_LBA=16384
UBOOT_SECTORS=2861
EXPECTED_UBOOT_SHA256=a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce
fail() { echo "ERROR: $*" >&2; exit 1; }

for f in \
  "${ARMBIAN_IMAGE}" "${UBOOT_PROPER}" \
  "${KERNEL_OUT}/boot/Image" \
  "${KERNEL_OUT}/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
  "${KERNEL_OUT}/KERNEL-MANIFEST.txt" \
  "${KERNEL_OUT}/KERNEL-SHA256SUMS" \
  "${KERNEL_OUT}/modules-root/lib/modules"; do
  [ -e "${f}" ] || fail "required input missing: ${f}"
done
[ -s "${ARMBIAN_IMAGE}" ] || fail "native Armbian image is empty"
[ -s "${KERNEL_OUT}/boot/Image" ] || fail "kernel Image is empty"
[ -s "${KERNEL_OUT}/boot/dtb/rockchip/rk3566-panther-x2.dtb" ] || fail "Panther X2 DTB is empty"
[ "$(id -u)" -eq 0 ] || fail "image adaptation requires root"
(cd "${KERNEL_OUT}" && sha256sum -c KERNEL-SHA256SUMS) || fail "kernel payload checksum mismatch"
[ "$(sha256sum "${UBOOT_PROPER}" | awk '{print $1}')" = "${EXPECTED_UBOOT_SHA256}" ] || fail "U-Boot proper SHA-256 mismatch"
[ "$(stat -c '%s' "${UBOOT_PROPER}")" -eq "$((UBOOT_SECTORS * 512))" ] || fail "unexpected U-Boot proper size"

IMAGE="$(realpath "${ARMBIAN_IMAGE}")"
OUTPUT_DIR="$(realpath -m "${OUTPUT_DIR}")"
mkdir -p "${OUTPUT_DIR}"
MNT="${OUTPUT_DIR}/mnt"
rm -rf "${MNT}"
mkdir -p "${MNT}"
LOOP=""
NODES=()

cleanup() {
  set +e
  mountpoint -q "${MNT}" && umount "${MNT}"
  [ -z "${LOOP}" ] || losetup -d "${LOOP}"
  for n in "${NODES[@]}"; do rm -f "${n}"; done
}
ensure_nodes() {
  local name="${1##*/}" p base major minor
  for p in /sys/block/"${name}"/"${name}"p*; do
    [ -r "$p/dev" ] || continue
    base="${p##*/}"
    IFS=: read -r major minor < "$p/dev"
    if [ ! -b "/dev/${base}" ]; then
      mknod "/dev/${base}" b "${major}" "${minor}"
      chmod 0600 "/dev/${base}"
      NODES+=("/dev/${base}")
    fi
  done
}
trap cleanup EXIT

(cd "${KERNEL_OUT}" && sha256sum -c KERNEL-SHA256SUMS >/dev/null)
PART_START="$(sgdisk -i 1 "${IMAGE}" | sed -n 's/^First sector: \([0-9][0-9]*\).*/\1/p')"
[ -n "${PART_START}" ] || fail "Armbian image does not have the expected first GPT partition"
[ "${PART_START}" -gt "$((UBOOT_START_LBA + UBOOT_SECTORS - 1))" ] || fail "Armbian root partition overlaps the reserved U-Boot proper area"
PART_COUNT="$(sgdisk -p "${IMAGE}" | awk '/^[[:space:]]*[0-9]+[[:space:]]/ {n++} END {print n+0}')"
[ "${PART_COUNT}" -eq 1 ] || fail "expected Armbian's native single-root-partition image, found ${PART_COUNT}"

KERNELRELEASE="$(sed -n 's/^kernel_release=//p' "${KERNEL_OUT}/KERNEL-MANIFEST.txt")"
REQUESTED_VERSION="$(sed -n 's/^requested_kernel_version=//p' "${KERNEL_OUT}/KERNEL-MANIFEST.txt")"
[ -n "${KERNELRELEASE}" ] && [ -n "${REQUESTED_VERSION}" ] || fail "kernel manifest identity missing"
case "${KERNELRELEASE}" in "${REQUESTED_VERSION}"|"${REQUESTED_VERSION}"+*|"${REQUESTED_VERSION}"-*) ;; *) fail "kernel release does not match requested version" ;; esac
MODULE_VERSION_DIR="${KERNEL_OUT}/modules-root/lib/modules/${KERNELRELEASE}"
[ -s "${MODULE_VERSION_DIR}/modules.dep" ] || fail "matching kernel modules.dep is missing"

# Existing eMMC SPL loads U-Boot proper from TF LBA 16384. Armbian's GPT
# root partition starts later, leaving this reserved region unused.
dd if="${UBOOT_PROPER}" of="${IMAGE}" bs=512 seek="${UBOOT_START_LBA}" conv=notrunc,fsync status=none

LOOP="$(losetup --find --show --partscan "${IMAGE}")"
partprobe "${LOOP}"
udevadm settle || true
ensure_nodes "${LOOP}"
ROOT_PART="${LOOP}p1"
[ -b "${ROOT_PART}" ] || fail "Armbian root partition device was not created"
ROOT_FS="$(blkid -s TYPE -o value "${ROOT_PART}")"
[ "${ROOT_FS}" = "ext4" ] || fail "Armbian native root filesystem is ${ROOT_FS}, expected ext4"
ROOT_UUID="$(blkid -s UUID -o value "${ROOT_PART}")"
[ -n "${ROOT_UUID}" ] || fail "Armbian root filesystem UUID is missing"

mount "${ROOT_PART}" "${MNT}"
[ -d "${MNT}/boot" ] || fail "Armbian /boot directory is missing"
[ -s "${MNT}/etc/fstab" ] || fail "Armbian /etc/fstab is missing"
grep -Eq "^UUID=${ROOT_UUID}[[:space:]]+/[[:space:]]+ext4([[:space:]]|$)" "${MNT}/etc/fstab" \
  || fail "Armbian /etc/fstab does not retain its native root UUID entry"

# Leave Armbian's userspace, accounts, services, networking, fstab, hostname,
# package set, partition table and first-boot behavior unchanged.
install -m 0644 "${KERNEL_OUT}/boot/Image" "${MNT}/boot/Image"
install -D -m 0644 "${KERNEL_OUT}/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
  "${MNT}/boot/dtb/rockchip/rk3566-panther-x2.dtb"

rm -rf "${MNT}/lib/modules"
install -d -m 0755 "${MNT}/lib/modules"
cp -a "${KERNEL_OUT}/modules-root/lib/modules/." "${MNT}/lib/modules/"
depmod -b "${MNT}" "${KERNELRELEASE}"

sed "s/@ROOT_UUID@/${ROOT_UUID}/g" "${REPO_ROOT}/scripts/panther-x2-na/boot.cmd" > "${MNT}/boot/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 Armbian boot" \
  -d "${MNT}/boot/boot.cmd" "${MNT}/boot/boot.scr" >/dev/null
[ -s "${MNT}/boot/boot.scr" ] || fail "Panther X2 boot script was not generated"

sync
umount "${MNT}"
losetup -d "${LOOP}"
LOOP=""
for n in "${NODES[@]}"; do rm -f "${n}"; done
NODES=()

sgdisk -v "${IMAGE}"
READBACK="${OUTPUT_DIR}/u-boot-proper-readback.itb"
dd if="${IMAGE}" bs=512 skip="${UBOOT_START_LBA}" count="${UBOOT_SECTORS}" status=none of="${READBACK}"
cmp "${UBOOT_PROPER}" "${READBACK}" || fail "U-Boot proper readback differs from input"
rm -f "${READBACK}"

rm -f "${IMAGE}.sha" "${IMAGE}.txt"
IMAGE_GZ="${OUTPUT_DIR}/panther-x2-linux-${KERNELRELEASE}-NA-Armbian.img.gz"
gzip -1 -n -c "${IMAGE}" > "${IMAGE_GZ}"
gzip -t "${IMAGE_GZ}"
RAW_SHA="$(sha256sum "${IMAGE}" | awk '{print $1}')"
GZ_SHA="$(sha256sum "${IMAGE_GZ}" | awk '{print $1}')"

cp "${KERNEL_OUT}/KERNEL-MANIFEST.txt" "${OUTPUT_DIR}/KERNEL-MANIFEST.txt"
cp "${KERNEL_OUT}/KERNEL-SHA256SUMS" "${OUTPUT_DIR}/KERNEL-SHA256SUMS"
{
  echo "image_profile=Armbian-native-userspace-with-Panther-X2-boot-adaptation"
  echo "armbian_build_repository=https://github.com/armbian/build"
  echo "armbian_build_commit=${ARMBIAN_COMMIT}"
  echo "armbian_image_source=$(basename "${IMAGE}")"
  echo "kernel_release=${KERNELRELEASE}"
  echo "kernel_source_commit=$(sed -n 's/^source_commit=//p' "${KERNEL_OUT}/KERNEL-MANIFEST.txt")"
  echo "root_filesystem=Armbian-native-ext4"
  echo "rootfs_partition_table=Armbian-generated-and-preserved"
  echo "rootfs_userspace=Armbian-generated-and-preserved"
  echo "rootfs_fstab=Armbian-generated-and-preserved"
  echo "rootfs_hostname=Armbian-generated-and-preserved"
  echo "rootfs_services_and_networking=Armbian-generated-and-preserved"
  echo "kernel_and_modules=Panther-X2-kernel-payload"
  echo "boot_files=Panther-X2-Image-DTB-and-U-Boot-script"
  echo "u_boot_proper_sha256=${EXPECTED_UBOOT_SHA256}"
  echo "u_boot_proper_lba=${UBOOT_START_LBA}"
  echo "raw_image_sha256=${RAW_SHA}"
  echo "etcher_image=$(basename "${IMAGE_GZ}")"
  echo "etcher_image_sha256=${GZ_SHA}"
} > "${OUTPUT_DIR}/IMAGE-MANIFEST.txt"
(cd "${OUTPUT_DIR}" && sha256sum "$(basename "${IMAGE_GZ}")" > IMAGE-SHA256SUMS)
echo "Panther X2 boot components applied to native Armbian image: ${IMAGE_GZ}"
