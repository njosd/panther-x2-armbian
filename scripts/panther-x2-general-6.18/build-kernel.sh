#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:?usage: build-kernel.sh OUT_DIR ROOTFS_TAR_ZST REPO_ROOT}"
ROOTFS_TAR_ZST="${2:?missing verified 3E_DATA rootfs archive}"
REPO_ROOT="${3:?missing checked-out project repository}"

SOURCE_REPO="https://github.com/unifreq/linux-6.18.y.git"
SOURCE_SHA="2d5847180c2c39d8b4a1b1b73a75a266e24b5ca2"
CONFIG_REPO="ophub/kernel"
CONFIG_SHA="2af535ce9b9bccd4da311e220a68c1f6ac0458b5"
CONFIG_PATH="kernel-config/release/stable/config-6.18"
CONFIG_BLOB_SHA="4cd6cd3da416e751c42e129c4981cc94996b7d42"
TOOLCHAIN_SHA="ea12d99f87848009270277afe5d03fac873cb869784a39387183835f743014d9"
KERNEL_EXPECTED="6.18.67"
LOCALVERSION="-panther-general"
BUILD_DATE="2026-12-08 07:57:06 UTC"

WORK_ROOT="${WORK_ROOT:-/work/general-6.18}"
SRC="$WORK_ROOT/linux"
CONFIG_TEMPLATE="$WORK_ROOT/config-6.18"
ROOTFS="$OUT_DIR/rootfs"
mkdir -p "$WORK_ROOT" "$OUT_DIR/logs" "$OUT_DIR/metadata"

fail() { echo "ERROR: $*" >&2; exit 1; }
require_config() { grep -Fxq "$1" "$SRC/.config" || fail "required config missing: $1"; }

echo "source=$SOURCE_REPO@$SOURCE_SHA"
echo "config=$CONFIG_REPO@$CONFIG_SHA:$CONFIG_PATH"
echo "compiler=$(aarch64-none-linux-gnu-gcc --version | head -n 1)"

if [ -d "$SRC/.git" ]; then
    ACTUAL_SHA="$(git -C "$SRC" rev-parse HEAD)"
    [ "$ACTUAL_SHA" = "$SOURCE_SHA" ] || fail "cached source SHA mismatch: $ACTUAL_SHA"
else
    git init "$SRC"
    git -C "$SRC" remote add origin "$SOURCE_REPO"
    git -C "$SRC" fetch --depth=1 origin "$SOURCE_SHA"
    git -C "$SRC" checkout --detach FETCH_HEAD
fi
[ "$(git -C "$SRC" rev-parse HEAD)" = "$SOURCE_SHA" ] || fail "source commit mismatch"

if [ ! -s "$CONFIG_TEMPLATE" ]; then
    curl --fail --location --retry 5 \
      "https://raw.githubusercontent.com/$CONFIG_REPO/$CONFIG_SHA/$CONFIG_PATH" \
      -o "$CONFIG_TEMPLATE"
fi
CONFIG_ACTUAL_BLOB="$( { printf 'blob %s\0' "$(wc -c < "$CONFIG_TEMPLATE" | tr -d ' ')"; cat "$CONFIG_TEMPLATE"; } | sha1sum | awk '{print $1}')"
[ "$CONFIG_ACTUAL_BLOB" = "$CONFIG_BLOB_SHA" ] || fail "config Git blob SHA mismatch: $CONFIG_ACTUAL_BLOB"

export ARCH=arm64
export CROSS_COMPILE=aarch64-none-linux-gnu-
export KBUILD_BUILD_USER=panther-general
export KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$BUILD_DATE"
export SOURCE_DATE_EPOCH="$(date -u -d "$BUILD_DATE" +%s)"
export KCONFIG_NOTIMESTAMP=1

if [ ! -s "$SRC/.config" ]; then
    cp "$CONFIG_TEMPLATE" "$SRC/.config"
    "$SRC/scripts/config" --file "$SRC/.config" --set-str LOCALVERSION "$LOCALVERSION"
    "$SRC/scripts/config" --file "$SRC/.config" --disable LOCALVERSION_AUTO
fi

make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$OUT_DIR/logs/olddefconfig.log"

# Required early-boot and Ethernet path: TF is sdmmc0 (DW-MMC), not SDHCI.
for option in \
    CONFIG_ARM64=y CONFIG_ARCH_ROCKCHIP=y \
    CONFIG_BLK_DEV_INITRD=y CONFIG_RD_GZIP=y \
    CONFIG_DEVTMPFS=y CONFIG_PROC_FS=y CONFIG_SYSFS=y CONFIG_TMPFS=y \
    CONFIG_EXT4_FS=y CONFIG_MMC=y CONFIG_MMC_BLOCK=y \
    CONFIG_MMC_DW=y CONFIG_MMC_DW_PLTFM=y CONFIG_MMC_DW_ROCKCHIP=y \
    CONFIG_NET=y CONFIG_NETDEVICES=y CONFIG_ETHERNET=y CONFIG_PACKET=y CONFIG_INET=y \
    CONFIG_STMMAC_ETH=y CONFIG_STMMAC_PLATFORM=y CONFIG_DWMAC_ROCKCHIP=y \
    CONFIG_PHYLINK=y CONFIG_PHYLIB=y CONFIG_MDIO_BUS=y CONFIG_OF_MDIO=y CONFIG_REALTEK_PHY=y \
    CONFIG_SERIAL_8250=y CONFIG_SERIAL_8250_CONSOLE=y; do
    require_config "$option"
done
grep -Fxq "CONFIG_LOCALVERSION=\"$LOCALVERSION\"" "$SRC/.config" || fail "LOCALVERSION mismatch"
grep -Fxq "# CONFIG_LOCALVERSION_AUTO is not set" "$SRC/.config" || fail "LOCALVERSION_AUTO remains enabled"

KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- kernelrelease)"
case "$KERNELRELEASE" in "$KERNEL_EXPECTED$LOCALVERSION"*) ;; *) fail "unexpected kernelrelease: $KERNELRELEASE" ;; esac

cp "$SRC/.config" "$OUT_DIR/kernel.config"
cp "$CONFIG_TEMPLATE" "$OUT_DIR/config.template"
make -C "$SRC" -j"$(nproc)" Image rockchip/rk3566-panther-x2.dtb 2>&1 | tee "$OUT_DIR/logs/kernel-build.log"

IMAGE="$SRC/arch/arm64/boot/Image"
DTB="$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb"
test -s "$IMAGE" || fail "Image missing"
test -s "$DTB" || fail "Panther X2 DTB missing"
test -s "$SRC/System.map" || fail "System.map missing"
grep -Fq "#define UTS_RELEASE \"$KERNELRELEASE\"" "$SRC/include/generated/utsrelease.h" || fail "UTS_RELEASE mismatch"

[ -s "$ROOTFS_TAR_ZST" ] || fail "rootfs archive missing"
rm -rf "$ROOTFS"
mkdir -p "$ROOTFS"
zstd -q -d -c "$ROOTFS_TAR_ZST" | tar --numeric-owner -xpf - -C "$ROOTFS"

mkdir -p "$OUT_DIR/boot/dtb/rockchip"
install -m 0644 "$IMAGE" "$OUT_DIR/boot/Image"
install -m 0644 "$DTB" "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$SRC/System.map" "$OUT_DIR/metadata/System.map"

{
  echo "project=Panther-X2-General-Linux"
  echo "source_repo=$SOURCE_REPO"
  echo "source_commit=$SOURCE_SHA"
  echo "kernel_release=$KERNELRELEASE"
  echo "config_repo=$CONFIG_REPO"
  echo "config_commit=$CONFIG_SHA"
  echo "config_path=$CONFIG_PATH"
  echo "config_git_blob_sha1=$CONFIG_BLOB_SHA"
  echo "config_sha256=$(sha256sum "$CONFIG_TEMPLATE" | awk '{print $1}')"
  echo "final_config_sha256=$(sha256sum "$OUT_DIR/kernel.config" | awk '{print $1}')"
  echo "toolchain=Arm GNU Toolchain 15.3.Rel1"
  echo "toolchain_sha256=$TOOLCHAIN_SHA"
  echo "compiler_version=$(aarch64-none-linux-gnu-gcc --version | head -n 1)"
  echo "image_sha256=$(sha256sum "$IMAGE" | awk '{print $1}')"
  echo "dtb_sha256=$(sha256sum "$DTB" | awk '{print $1}')"
  echo "rootfs_tar_zst_sha256=$(sha256sum "$ROOTFS_TAR_ZST" | awk '{print $1}')"
  echo "tf_controller=sdmmc0_dw_mmc"
  echo "emmc_controller=sdhci"
  echo "hardware_boot=NOT_RUN"
  echo "physical_media_write=NONE"
  echo "emmc_write=NONE"
} > "$OUT_DIR/KERNEL-MANIFEST.txt"

(cd "$OUT_DIR" && sha256sum boot/Image boot/dtb/rockchip/rk3566-panther-x2.dtb kernel.config config.template metadata/System.map KERNEL-MANIFEST.txt > SHA256SUMS)
echo "Kernel payload built: $KERNELRELEASE"
