#!/usr/bin/env bash
set -euo pipefail

SAMPLE="${1:?usage: pack-image.sh A|B KERNEL_OUT COMMON_DIR BASE_IMAGE_GZ BASE_UBOOT OUTPUT_DIR REPO_ROOT}"
KERNEL_OUT="${2:?missing kernel output directory}"
COMMON_DIR="${3:?missing common payload directory}"
BASE_IMAGE_GZ="${4:?missing frozen G6-A base image .img.gz}"
BASE_UBOOT="${5:?missing independent JP-TvBox u-boot.itb}"
OUTPUT_DIR="${6:?missing output directory}"
REPO_ROOT="${7:?missing checked-out project repository}"

EXPECTED_BASE_GZIP_SHA="5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb"
EXPECTED_UBOOT_SHA="a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce"
EXPECTED_TOOLCHAIN_SHA="47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1"
EXPECTED_RAW_BYTES="7948206080"
EMMC_SPL_REFERENCE_SHA="990afd3e1a96094a1b6ef0b32ea55cb9cb2d6de53bd7e368d6c77fea4eddd91e"

fail() { echo "ERROR: $*" >&2; exit 1; }
[ "$SAMPLE" = "A" ] || [ "$SAMPLE" = "B" ] || fail "SAMPLE must be A or B"
[ "$(id -u)" -eq 0 ] || fail "run as root (the workflow must call sudo)"
[ -s "$BASE_IMAGE_GZ" ] || fail "base image gzip missing"
[ -s "$BASE_UBOOT" ] || fail "independent U-Boot proper missing"
[ -s "$COMMON_DIR/uInitrd" ] || fail "N8-9 interactive uInitrd missing"
[ -s "$KERNEL_OUT/boot/Image" ] || fail "kernel Image missing"
[ -s "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" ] || fail "Panther DTB missing"
[ -d "$KERNEL_OUT/rootfs" ] || fail "common 3E_DATA rootfs missing"

mkdir -p "$OUTPUT_DIR"
BASE_GZIP_SHA="$(sha256sum "$BASE_IMAGE_GZ" | awk '{print $1}')"
UBOOT_SHA="$(sha256sum "$BASE_UBOOT" | awk '{print $1}')"
[ "$BASE_GZIP_SHA" = "$EXPECTED_BASE_GZIP_SHA" ] || fail "frozen base image gzip SHA mismatch: $BASE_GZIP_SHA"
[ "$UBOOT_SHA" = "$EXPECTED_UBOOT_SHA" ] || fail "JP-TvBox U-Boot SHA mismatch: $UBOOT_SHA"

KERNELRELEASE="$(sed -n 's/^kernelrelease=//p' "$KERNEL_OUT/kernelrelease.txt")"
[ -n "$KERNELRELEASE" ] || fail "kernelrelease.txt has no kernelrelease= value"
[ "$(grep -c '^kernelrelease=' "$KERNEL_OUT/kernelrelease.txt")" -eq 1 ] || fail "kernelrelease.txt must contain exactly one kernelrelease= value"
# Enforce sample/source/release identity before placing kernel bytes in the image.
MANIFEST="$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt"
[ -s "$MANIFEST" ] || fail "kernel build manifest missing"
MANIFEST_SAMPLE="$(grep '^sample=' "$MANIFEST" | cut -d= -f2-)"
MANIFEST_RELEASE="$(grep '^kernel_release=' "$MANIFEST" | cut -d= -f2-)"
MANIFEST_SOURCE="$(grep '^source_commit=' "$MANIFEST" | cut -d= -f2-)"
MANIFEST_IMAGE_SHA="$(grep '^image_sha256=' "$MANIFEST" | cut -d= -f2-)"
[ "$MANIFEST_SAMPLE" = "$SAMPLE" ] || fail "kernel manifest sample mismatch: $MANIFEST_SAMPLE"
[ "$MANIFEST_RELEASE" = "$KERNELRELEASE" ] || fail "kernel manifest release mismatch"
[ -n "$MANIFEST_IMAGE_SHA" ] || fail "kernel manifest lacks Image hash"
ACTUAL_IMAGE_SHA="$(sha256sum "$KERNEL_OUT/boot/Image" | awk '{print $1}')"
[ "$ACTUAL_IMAGE_SHA" = "$MANIFEST_IMAGE_SHA" ] || fail "kernel Image hash differs from build manifest"
case "$SAMPLE" in
  A)
    [ "$KERNELRELEASE" = "6.1.134-n8-9-a+" ] || fail "unexpected A kernel release: $KERNELRELEASE"
    [ "$MANIFEST_SOURCE" = "c3c74d9402655c1e32aeed2276b937aa27cb067d" ] || fail "A source commit mismatch"
    ;;
  B)
    [ "$KERNELRELEASE" = "6.1.99-n8-9-b" ] || fail "unexpected B kernel release: $KERNELRELEASE"
    [ "$MANIFEST_SOURCE" = "e1ae5c80f59ecd3f7cdd285c35110d21d42923d8" ] || fail "B source commit mismatch"
    [ "$ACTUAL_IMAGE_SHA" = "$MANIFEST_IMAGE_SHA" ] || fail "B Image is not the exact binary recorded by its B kernel build manifest"
    ;;
esac
IMAGE="$OUTPUT_DIR/panther-x2-n8-9-$SAMPLE-$KERNELRELEASE.img"
IMAGE_GZ="$IMAGE.gz"
MNT_ROOT="$OUTPUT_DIR/mnt"
MNT_BOOT="$MNT_ROOT/boot"
MNT_DATA="$MNT_ROOT/data"
mkdir -p "$MNT_BOOT" "$MNT_DATA"

LOOP=""
LOOP_PART_NODES=()
ensure_loop_partition_nodes() {
    local loop_name="${1##*/}" sys_partition part_name major minor
    for sys_partition in /sys/block/"$loop_name"/"$loop_name"p*; do
        [ -r "$sys_partition/dev" ] || continue
        part_name="${sys_partition##*/}"
        IFS=: read -r major minor < "$sys_partition/dev"
        if [ ! -b "/dev/$part_name" ]; then
            mknod "/dev/$part_name" b "$major" "$minor"
            chmod 0600 "/dev/$part_name"
            LOOP_PART_NODES+=("/dev/$part_name")
        fi
    done
}
remove_loop_partition_nodes() {
    local node
    for node in "${LOOP_PART_NODES[@]}"; do rm -f "$node"; done
    LOOP_PART_NODES=()
}
cleanup() {
    set +e
    if mountpoint -q "$MNT_DATA"; then umount "$MNT_DATA"; fi
    if mountpoint -q "$MNT_BOOT"; then umount "$MNT_BOOT"; fi
    if [ -n "$LOOP" ]; then losetup -d "$LOOP"; fi
    remove_loop_partition_nodes
}
trap cleanup EXIT

echo "=== N8-9 $SAMPLE Etcher image packaging ==="
echo "base_gzip_sha256=$BASE_GZIP_SHA"
echo "uboot_proper_sha256=$UBOOT_SHA"
# Recreate the frozen base image as a sparse file: preserve its exact logical
# byte stream while avoiding allocation for the large zero-filled free regions.
gzip -dc "$BASE_IMAGE_GZ" | dd of="$IMAGE" bs=4M conv=sparse status=none
RAW_BYTES="$(stat -c '%s' "$IMAGE")"
[ "$RAW_BYTES" = "$EXPECTED_RAW_BYTES" ] || fail "unexpected base raw image size: $RAW_BYTES"

LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"
udevadm settle || true
ensure_loop_partition_nodes "$LOOP"
BOOT_PART="${LOOP}p1"
DATA_PART="${LOOP}p2"
[ -b "$BOOT_PART" ] || fail "PANTHER_BOOT partition device missing"
[ -b "$DATA_PART" ] || fail "3E_DATA partition device missing"
BOOT_LABEL="$(blkid -s LABEL -o value "$BOOT_PART")"
DATA_LABEL="$(blkid -s LABEL -o value "$DATA_PART")"
[ "$BOOT_LABEL" = "PANTHER_BOOT" ] || fail "unexpected boot partition label: $BOOT_LABEL"
[ "$DATA_LABEL" = "3E_DATA" ] || fail "unexpected data partition label: $DATA_LABEL"

mount "$BOOT_PART" "$MNT_BOOT"
mount "$DATA_PART" "$MNT_DATA"

# Replace only the generated TF image's filesystems. The eMMC SPL is not part of
# this image and no physical block device is opened by this script.
find "$MNT_DATA" -mindepth 1 -maxdepth 1 ! -name lost+found -exec rm -rf -- {} +
cp -a "$KERNEL_OUT/rootfs/." "$MNT_DATA/"

install -m 0644 "$KERNEL_OUT/boot/Image" "$MNT_BOOT/Image"
install -m 0644 "$COMMON_DIR/uInitrd" "$MNT_BOOT/uInitrd"
mkdir -p "$MNT_BOOT/dtb/rockchip"
install -m 0644 "$KERNEL_OUT/boot/dtb/rockchip/rk3566-panther-x2.dtb" \
    "$MNT_BOOT/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$REPO_ROOT/scripts/panther-x2-n8-9/boot.cmd" "$MNT_BOOT/boot.cmd"
mkimage -A arm -O linux -T script -C none -n "Panther X2 N8-9 $SAMPLE" \
    -d "$MNT_BOOT/boot.cmd" "$MNT_BOOT/boot.scr" >/dev/null
strings "$MNT_BOOT/boot.scr" | grep -q 'rdinit=/init' || fail "boot.scr does not contain rdinit=/init"
strings "$MNT_BOOT/boot.scr" | grep -q 'load mmc 1:1' || fail "boot.scr does not load the SU08G TF boot partition"

# Preserve build inputs and output evidence on the TF boot partition.
mkdir -p "$MNT_BOOT/n8-9"
install -m 0644 "$KERNEL_OUT/kernel.config" "$MNT_BOOT/n8-9/kernel.config"
install -m 0644 "$KERNEL_OUT/config.template" "$MNT_BOOT/n8-9/config.template"
install -m 0644 "$KERNEL_OUT/metadata/System.map" "$MNT_BOOT/n8-9/System.map"
install -m 0644 "$KERNEL_OUT/metadata/N8-9-DTS-ADAPTATION.txt" "$MNT_BOOT/n8-9/N8-9-DTS-ADAPTATION.txt"
install -m 0644 "$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt" "$MNT_BOOT/n8-9/N8-9-KERNEL-MANIFEST.txt"
install -m 0644 "$KERNEL_OUT/SHA256SUMS" "$MNT_BOOT/n8-9/KERNEL-SHA256SUMS"

# Verify the minimal interactive network-test environment before finalizing.
for command_path in \
    /bin/bash /usr/sbin/ethtool /usr/bin/tcpdump /usr/bin/iperf3 \
    /usr/sbin/dhclient /usr/bin/ping /usr/bin/dig; do
    [ -x "$MNT_DATA$command_path" ] || fail "required 3E_DATA command missing: $command_path"
done
[ -x "$MNT_DATA/usr/sbin/chroot" ] || [ -x "$MNT_DATA/usr/bin/chroot" ] || fail "chroot binary missing"
[ -x "$MNT_DATA/usr/sbin/ip" ] || [ -x "$MNT_DATA/usr/bin/ip" ] || fail "iproute2 binary missing"
[ -s "$MNT_DATA/3e/TOOL-INVENTORY.tsv" ] || fail "3E_DATA package inventory missing"
[ -s "$MNT_DATA/3e/TOOL-PATHS.txt" ] || fail "3E_DATA command inventory missing"
[ -x "$MNT_DATA/3e/enter-3e.sh" ] || fail "3E interactive entry script missing"
# Required Ethernet and MMC drivers are built into the kernel; no modules are needed.

# Decompile the actual DTB and check only the wired Ethernet and TF path.
DTB="$MNT_BOOT/dtb/rockchip/rk3566-panther-x2.dtb"
GMAC="/ethernet@fe010000"
DTB_TEXT="$OUTPUT_DIR/rk3566-panther-x2-$SAMPLE.dts"
dtc -I dtb -O dts -o "$DTB_TEXT" "$DTB" 2>"$OUTPUT_DIR/dtc-$SAMPLE-warnings.log"
grep -Fq 'model = "Panther X2";' "$DTB_TEXT" || fail "DTB model is not Panther X2"

GMAC_BLOCK="$(sed -n '/ethernet@fe010000 {/,/^\s*};/p' "$DTB_TEXT")"
printf '%s\n' "$GMAC_BLOCK" | grep -Fq 'status = "okay";' || fail "GMAC1 is not enabled in final DTB"
printf '%s\n' "$GMAC_BLOCK" | grep -Fq 'phy-mode = "rgmii";' || fail "GMAC1 phy-mode is not RGMII"
printf '%s\n' "$GMAC_BLOCK" | grep -Fq 'tx_delay = <0x30>;' || fail "GMAC1 TX delay changed"
printf '%s\n' "$GMAC_BLOCK" | grep -Fq 'rx_delay = <0x10>;' || fail "GMAC1 RX delay changed"


# Verify the complete firmware-node relationship in the packaged DTB, not
# merely the presence of a phy-handle property. The referenced PHY must be
# under the GMAC's MDIO bus and expose the expected Clause 22 address.
MDIO="/ethernet@fe010000/mdio"
PHY="$MDIO/ethernet-phy@0"
test "$(fdtget -t s "$DTB" "$MDIO" compatible)" = "snps,dwmac-mdio" || \
    fail "GMAC1 MDIO bus compatible is missing or changed"
# The pinned RK356x base DTS leaves the MDIO child status property absent.
# Per DeviceTree status semantics, absence means enabled; reject only an explicit
# non-okay value. The parent GMAC itself is checked as status = "okay" above.
MDIO_STATUS="$(fdtget -t s "$DTB" "$MDIO" status 2>/dev/null || true)"
[ -z "$MDIO_STATUS" ] || [ "$MDIO_STATUS" = "okay" ] || \
    fail "GMAC1 MDIO bus is disabled: $MDIO_STATUS"
test "$(fdtget -t s "$DTB" "$PHY" compatible)" = "ethernet-phy-ieee802.3-c22" || \
    fail "MDIO PHY node compatible is missing or changed"
test "$(fdtget -t s "$DTB" "$PHY" status)" = "okay" || \
    fail "MDIO PHY node is not enabled"
PHY_REG="$(fdtget -t x "$DTB" "$PHY" reg)" || fail "MDIO PHY reg property missing"
test "$PHY_REG" = "0" || fail "MDIO PHY address changed: $PHY_REG"
GMAC_PHY_HANDLE="$(fdtget -t x "$DTB" "$GMAC" phy-handle)" || \
    fail "GMAC1 phy-handle property missing"
PHY_PHANDLE="$(fdtget -t x "$DTB" "$PHY" phandle)" || \
    fail "MDIO PHY phandle property missing"
test "$GMAC_PHY_HANDLE" = "$PHY_PHANDLE" || \
    fail "GMAC1 phy-handle does not reference the MDIO ethernet-phy@0 node"
echo "DTB PHY binding: PASS (GMAC1 -> MDIO -> ethernet-phy@0, address 0)"

# Panther board DTS maps alias mmc0 to the SDHCI TF controller (mmc@fe310000).
# Read the final DTB directly: textual decompilation/indentation must not decide
# whether a required controller property exists.
TF_NODE="/mmc@fe310000"
TF_ALIAS="$(fdtget -t s "$DTB" /aliases mmc0)" || fail "TF alias mmc0 is missing"
test "$TF_ALIAS" = "$TF_NODE" || fail "TF alias mmc0 no longer points to SDHCI: $TF_ALIAS"
TF_STATUS="$(fdtget -t s "$DTB" "$TF_NODE" status)" || fail "TF SDHCI status property is missing"
test "$TF_STATUS" = "okay" || fail "TF SDHCI controller is not enabled: $TF_STATUS"
TF_BUS_WIDTH="$(fdtget -t u "$DTB" "$TF_NODE" bus-width)" || fail "TF SDHCI bus-width property is missing"
test "$TF_BUS_WIDTH" = "8" || fail "TF SDHCI bus width changed: $TF_BUS_WIDTH"
fdtget -p "$DTB" "$TF_NODE" | grep -Fxq 'non-removable' || fail "TF controller non-removable property missing"

# Add the image-level manifest before computing the immutable raw-image hash.
{
    echo "project=Panther-X2-N8-9"
    echo "sample=$SAMPLE"
    echo "kernel_release=$KERNELRELEASE"
    echo "source_commit=$(grep '^source_commit=' "$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt" | cut -d= -f2-)"
    echo "source_repo=$(grep '^source_repo=' "$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt" | cut -d= -f2-)"
    echo "config_commit=$(grep '^config_commit=' "$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt" | cut -d= -f2-)"
    echo "toolchain_sha256=$EXPECTED_TOOLCHAIN_SHA"
    echo "rootfs=Debian Bookworm snapshot 20261201T000000Z"
    echo "boot_chain=eMMC user-area LBA64 SPL -> TF LBA16384 JP-TvBox U-Boot proper -> TF Image/uInitrd/DTB"
    echo "emmc_spl_reference_sha256=$EMMC_SPL_REFERENCE_SHA"
    echo "emmc_spl_reference_source=historical eMMC user-area LBA64 backup audit; not re-read during N8-9 packaging"
    echo "tf_u_boot_proper_sha256=$UBOOT_SHA"
    echo "tf_spl_region=LBA64-16383 empty; external eMMC SPL prerequisite"
    echo "test_media=SU08G TF only"
    echo "sn64g=untouched"
    echo "emmc_write=none"
    echo "automatic_eth0_up=no"
    echo "automatic_eee_change=no"
    echo "automatic_dhcp=no"
    echo "automatic_test_traffic=no"
    echo "modules_payload=none_required_drivers_built_in"
    echo "uinitrd_sha256=$(sha256sum "$MNT_BOOT/uInitrd" | awk '{print $1}')"
    echo "bootcmd_sha256=$(sha256sum "$MNT_BOOT/boot.cmd" | awk '{print $1}')"
    echo "bootscr_sha256=$(sha256sum "$MNT_BOOT/boot.scr" | awk '{print $1}')"
    echo "image_kernel_sha256=$(sha256sum "$MNT_BOOT/Image" | awk '{print $1}')"
    echo "image_dtb_sha256=$(sha256sum "$DTB" | awk '{print $1}')"
    echo "tool_inventory_sha256=$(sha256sum "$MNT_DATA/3e/TOOL-INVENTORY.tsv" | awk '{print $1}')"
    echo "hardware_boot=not_run"
} > "$MNT_BOOT/N8-9-IMAGE-MANIFEST.txt"
cat "$KERNEL_OUT/N8-9-KERNEL-MANIFEST.txt" >> "$MNT_BOOT/N8-9-IMAGE-MANIFEST.txt"
cp "$MNT_BOOT/N8-9-IMAGE-MANIFEST.txt" "$OUTPUT_DIR/N8-9-IMAGE-MANIFEST.txt"

sync
umount "$MNT_DATA"
umount "$MNT_BOOT"
losetup -d "$LOOP"
remove_loop_partition_nodes
LOOP=""

sgdisk -v "$IMAGE"
# The two ext4 filesystems were cleanly unmounted above; reattach only the
# generated image file for read-only filesystem verification.
LOOP="$(losetup --find --show --partscan "$IMAGE")"
partprobe "$LOOP"
udevadm settle || true
ensure_loop_partition_nodes "$LOOP"
e2fsck -fn "${LOOP}p1"
e2fsck -fn "${LOOP}p2"
losetup -d "$LOOP"
remove_loop_partition_nodes
LOOP=""

# The U-Boot proper at TF LBA 16384 must remain byte-identical to the frozen source.
dd if="$IMAGE" bs=512 skip=16384 count=2861 status=none of="$OUTPUT_DIR/u-boot-proper-from-image.itb"
cmp "$BASE_UBOOT" "$OUTPUT_DIR/u-boot-proper-from-image.itb" || fail "TF U-Boot proper changed"
python3 - "$IMAGE" <<'PY'
import sys
path = sys.argv[1]
with open(path, "rb") as f:
    f.seek(64 * 512)
    region = f.read((16384 - 64) * 512)
if any(region):
    raise SystemExit("TF image unexpectedly contains SPL/idbloader in LBA64-16383")
print("TF SPL region LBA64-16383: empty (existing eMMC SPL remains prerequisite)")
PY

RAW_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
gzip -1 -n -c "$IMAGE" > "$IMAGE_GZ"
gzip -t "$IMAGE_GZ"
GZIP_SHA="$(sha256sum "$IMAGE_GZ" | awk '{print $1}')"
COMPRESSED_BYTES="$(stat -c '%s' "$IMAGE_GZ")"
RAW_BYTES="$(stat -c '%s' "$IMAGE")"

{
    echo "sample=$SAMPLE"
    echo "kernel_release=$KERNELRELEASE"
    echo "raw_image=$(basename "$IMAGE")"
    echo "raw_bytes=$RAW_BYTES"
    echo "raw_sha256=$RAW_SHA"
    echo "gzip_image=$(basename "$IMAGE_GZ")"
    echo "gzip_bytes=$COMPRESSED_BYTES"
    echo "gzip_sha256=$GZIP_SHA"
    echo "base_image_gzip_sha256=$BASE_GZIP_SHA"
    echo "u_boot_proper_sha256=$UBOOT_SHA"
    echo "emmc_spl_reference_sha256=$EMMC_SPL_REFERENCE_SHA"
    echo "emmc_spl_current_device_check=not_performed"
    echo "image_is_self_contained_bootloader=no"
    echo "etcher_input=$(basename "$IMAGE_GZ")"
} > "$OUTPUT_DIR/IMAGE-SHA256-MANIFEST.txt"
(cd "$OUTPUT_DIR" && sha256sum "$(basename "$IMAGE_GZ")" > IMAGE-SHA256SUMS)
cp "$BASE_UBOOT" "$OUTPUT_DIR/JP-TvBox-u-boot.itb"
rm -f "$IMAGE"
rm -rf "$MNT_ROOT"

echo "N8-9 $SAMPLE Etcher image ready: $IMAGE_GZ"
echo "raw_sha256=$RAW_SHA"
echo "gzip_sha256=$GZIP_SHA"
