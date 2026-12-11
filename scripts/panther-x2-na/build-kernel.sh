#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:?usage: build-kernel.sh OUT_DIR REPO_ROOT KERNEL_VERSION SOURCE_COMMIT DTS_CHOICE}"
REPO_ROOT="${2:?missing repository root}"
KERNEL_VERSION="${3:?missing kernel version}"
SOURCE_COMMIT="${4:?missing exact source commit}"
DTS_CHOICE="${5:-current_default}"

[[ "$KERNEL_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "ERROR: invalid kernel version: $KERNEL_VERSION" >&2; exit 1; }
[[ "$SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "ERROR: source commit must be a full 40-character SHA" >&2; exit 1; }
case "$DTS_CHOICE" in current_default|a_version) ;; *) echo "ERROR: DTS choice must be current_default or a_version" >&2; exit 1 ;; esac

OUT_DIR="$(realpath -m "$OUT_DIR")"
SOURCE_REPO="https://github.com/unifreq/linux-6.1.y.git"
DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
A_DTS_COMMIT="c3c74d9402655c1e32aeed2276b937aa27cb067d"
A_DTS_BLOB="5d0ce802558c20ee5d142197a4cb24313bd8277d"
WORK_ROOT="${WORK_ROOT:-$PWD/na-work}"
SRC="$WORK_ROOT/linux"
LOG="$OUT_DIR/logs"
fail(){ echo "ERROR: $*" >&2; exit 1; }

mkdir -p "$WORK_ROOT" "$OUT_DIR/boot/dtb/rockchip" "$OUT_DIR/modules-root" "$LOG"
if [ ! -d "$SRC/.git" ]; then
  git -C "$WORK_ROOT" clone --filter=blob:none "$SOURCE_REPO" linux
fi
git -C "$SRC" remote set-url origin "$SOURCE_REPO"
if ! git -C "$SRC" cat-file -e "$SOURCE_COMMIT^{commit}" 2>/dev/null; then
  git -C "$SRC" fetch --depth=1 origin "$SOURCE_COMMIT"
fi
git -C "$SRC" checkout --detach --force "$SOURCE_COMMIT"
[ "$(git -C "$SRC" rev-parse HEAD)" = "$SOURCE_COMMIT" ] || fail "source commit mismatch"
git -C "$SRC" clean -fdx

# The vendor tree unconditionally adds its Quectel Qualcomm PCIe-MHI
# cellular-modem driver whenever generic PCI is enabled. Panther X2 has no
# such onboard modem; keep generic PCI/PCIe support and omit only this driver.
PCI_MAKEFILE="$SRC/drivers/pci/Makefile"
MHI_ENTRY='obj-$(CONFIG_PCI)		+= pcie_mhi/'
MHI_ENTRY_COUNT="$(grep -Fxc "$MHI_ENTRY" "$PCI_MAKEFILE" || true)"
[ "$MHI_ENTRY_COUNT" -eq 1 ] || fail "expected exactly one upstream PCIe-MHI build entry, found $MHI_ENTRY_COUNT"
sed -i '/pcie_mhi\/$/d' "$PCI_MAKEFILE"
if grep -Fq 'pcie_mhi/' "$PCI_MAKEFILE"; then
  fail "Qualcomm PCIe-MHI driver exclusion did not apply"
fi

if ! git -C "$SRC" cat-file -e "$A_DTS_COMMIT^{commit}" 2>/dev/null; then
  git -C "$SRC" fetch --depth=1 origin "$A_DTS_COMMIT"
fi
DEFAULT_DTS_BLOB="$(git -C "$SRC" rev-parse "$SOURCE_COMMIT:$DTS_PATH")" || fail "Panther X2 DTS missing in requested source"
A_DTS_ACTUAL="$(git -C "$SRC" rev-parse "$A_DTS_COMMIT:$DTS_PATH")" || fail "A-version DTS missing"
[ "$A_DTS_ACTUAL" = "$A_DTS_BLOB" ] || fail "A-version DTS reference changed"

if [ "$DEFAULT_DTS_BLOB" = "$A_DTS_ACTUAL" ]; then
  SELECTED_DTS_SOURCE="current-version-default"
  SELECTED_DTS_BLOB="$DEFAULT_DTS_BLOB"
  echo "Target-version DTS matches A-version DTS; using target-version default."
elif [ "$DTS_CHOICE" = "a_version" ]; then
  git -C "$SRC" show "$A_DTS_COMMIT:$DTS_PATH" > "$SRC/$DTS_PATH"
  SELECTED_DTS_SOURCE="A-version"
  SELECTED_DTS_BLOB="$A_DTS_ACTUAL"
else
  SELECTED_DTS_SOURCE="current-version-default"
  SELECTED_DTS_BLOB="$DEFAULT_DTS_BLOB"
fi
[ -s "$SRC/$DTS_PATH" ] || fail "selected Panther X2 DTS is empty"

export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
export KBUILD_BUILD_USER=panther-x2 KBUILD_BUILD_HOST=github-actions KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$(date -u '+%Y-%m-%d %H:%M:%S UTC')" KCONFIG_NOTIMESTAMP=1

make -C "$SRC" -j"$(nproc)" defconfig 2>&1 | tee "$LOG/defconfig.log"

# The original Armbian image is GPT + ext4 and boots directly from TF/eMMC.
# These storage-path drivers must be built in: no initramfs/module loading can
# occur before the root filesystem is mounted.
for option in \
  MMC MMC_BLOCK \
  MMC_SDHCI MMC_SDHCI_PLTFM MMC_SDHCI_OF_DWCMSHC \
  MMC_DW MMC_DW_PLTFM MMC_DW_ROCKCHIP \
  I2C_RK3X MFD_RK808 REGULATOR_RK808 GPIO_ROCKCHIP PINCTRL_ROCKCHIP \
  ROCKCHIP_IODOMAIN ROCKCHIP_PM_DOMAINS CLK_RK3568 \
  EFI_PARTITION EXT4_FS; do
  "$SRC/scripts/config" --file "$SRC/.config" --enable "$option"
done
make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$LOG/olddefconfig.log"
grep -Fxq 'CONFIG_MODULES=y' "$SRC/.config" || fail "native arm64 defconfig unexpectedly disables modules"
for option in \
  CONFIG_MMC CONFIG_MMC_BLOCK \
  CONFIG_MMC_SDHCI CONFIG_MMC_SDHCI_PLTFM CONFIG_MMC_SDHCI_OF_DWCMSHC \
  CONFIG_MMC_DW CONFIG_MMC_DW_PLTFM CONFIG_MMC_DW_ROCKCHIP \
  CONFIG_I2C_RK3X CONFIG_MFD_RK808 CONFIG_REGULATOR_RK808 CONFIG_GPIO_ROCKCHIP CONFIG_PINCTRL_ROCKCHIP \
  CONFIG_ROCKCHIP_IODOMAIN CONFIG_ROCKCHIP_PM_DOMAINS CONFIG_CLK_RK3568 \
  CONFIG_EFI_PARTITION CONFIG_EXT4_FS; do
  grep -Fxq "${option}=y" "$SRC/.config" || fail "root boot dependency is not built in: $option"
done

make -C "$SRC" -j"$(nproc)" Image modules dtbs 2>&1 | tee "$LOG/kernel-build.log"
KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" kernelrelease)"
case "$KERNELRELEASE" in "$KERNEL_VERSION"|"$KERNEL_VERSION"+*|"$KERNEL_VERSION"-*) ;; *) fail "requested $KERNEL_VERSION but kernelrelease is $KERNELRELEASE" ;; esac
IMAGE="$SRC/arch/arm64/boot/Image"
DTB="$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb"
[ -s "$IMAGE" ] && [ -s "$DTB" ] && [ -s "$SRC/System.map" ] || fail "kernel outputs missing"

make -C "$SRC" -j"$(nproc)" modules_install INSTALL_MOD_PATH="$OUT_DIR/modules-root" 2>&1 | tee "$LOG/modules-install.log"
depmod -b "$OUT_DIR/modules-root" "$KERNELRELEASE"
install -m 0644 "$IMAGE" "$OUT_DIR/boot/Image"
install -m 0644 "$DTB" "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$SRC/.config" "$OUT_DIR/kernel.config"
install -m 0644 "$SRC/System.map" "$OUT_DIR/System.map"

SOURCE_TAG="$(git -C "$SRC" tag --points-at "$SOURCE_COMMIT" | head -n 1 || true)"
[ -n "$SOURCE_TAG" ] || SOURCE_TAG=none
COMPILER_VERSION="$(aarch64-linux-gnu-gcc -dumpfullversion -dumpversion)"
BINUTILS_VERSION="$(aarch64-linux-gnu-ld --version | head -n 1)"
{
  echo "requested_kernel_version=$KERNEL_VERSION"
  echo "kernel_release=$KERNELRELEASE"
  echo "source_repository=$SOURCE_REPO"
  echo "source_commit=$SOURCE_COMMIT"
  echo "source_tag=$SOURCE_TAG"
  echo "compiler_version=$COMPILER_VERSION"
  echo "binutils_version=$BINUTILS_VERSION"
  echo "build_timestamp_utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo "kernel_config_source=upstream_arm64_defconfig_plus_builtin_root_storage_and_ext4"
  echo "kernel_config_sha256=$(sha256sum "$OUT_DIR/kernel.config" | awk '{print $1}')"
  echo "root_boot_support=MMC/DW-MMC,Rockchip-clock/pinctrl/GPIO/IO-domain/RK809-regulator,power-domain,GPT,ext4 built-in"
  echo "modules_enabled=y"
  echo "modules_built=yes"
  echo "modules_installed=yes"
  echo "hardware_driver_pruning=Qualcomm-PCIe-MHI-cellular-modem-driver-only"
  echo "pcie_mhi_driver=excluded-no-matching-onboard-modem"
  echo "generic_pci_and_pcie_support=preserved"
  echo "dts_selection=$SELECTED_DTS_SOURCE"
  echo "dts_default_git_blob_sha1=$DEFAULT_DTS_BLOB"
  echo "dts_source_git_blob_sha1=$SELECTED_DTS_BLOB"
  echo "dts_a_version_git_blob_sha1=$A_DTS_ACTUAL"
  echo "image_sha256=$(sha256sum "$OUT_DIR/boot/Image" | awk '{print $1}')"
  echo "dtb_sha256=$(sha256sum "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb" | awk '{print $1}')"
} > "$OUT_DIR/KERNEL-MANIFEST.txt"

(cd "$OUT_DIR" && find boot kernel.config System.map KERNEL-MANIFEST.txt modules-root -type f -print0 | sort -z | xargs -0 sha256sum > KERNEL-SHA256SUMS)
echo "Panther X2 kernel payload ready: $KERNELRELEASE"
