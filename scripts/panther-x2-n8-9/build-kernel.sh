#!/usr/bin/env bash
set -euo pipefail

SAMPLE="${1:?usage: build-kernel.sh A|B OUT_DIR ROOTFS_TAR_ZST REPO_ROOT}"
OUT_DIR="${2:?missing output directory}"
ROOTFS_TAR_ZST="${3:?missing common 3E_DATA rootfs tar.zst}"
REPO_ROOT="${4:?missing checked-out project repository}"

A_SHA="c3c74d9402655c1e32aeed2276b937aa27cb067d"
B_SHA="e1ae5c80f59ecd3f7cdd285c35110d21d42923d8"
CONFIG_SHA="bb8963e789d1be07ac41ed25a8f04de96768dc18"
TOOLCHAIN_SHA="47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1"

WORK_ROOT="${WORK_ROOT:-/work/n8-9-${SAMPLE,,}}"
mkdir -p "$WORK_ROOT" "$OUT_DIR" "$OUT_DIR/logs"
SRC="$WORK_ROOT/linux"
ROOTFS="$OUT_DIR/rootfs"
BUILD_LOG="$OUT_DIR/logs/kernel-build.log"

fail() { echo "ERROR: $*" >&2; exit 1; }
require_config() {
    grep -Fxq "$1" "$SRC/.config" || fail "required kernel config missing: $1"
}
check_builtin() {
    grep -Fxq "$1" "$SRC/modules.builtin" || fail "required built-in driver missing: $1"
}

case "$SAMPLE" in
    A)
        SOURCE_REPO="https://github.com/unifreq/linux-6.1.y.git"
        SOURCE_SHA="$A_SHA"
        SOURCE_NAME="unifreq/linux-6.1.y"
        CONFIG_PATH="kernel-config/release/general/config-6.1"
        LOCALVERSION="-n8-9-a"
        BUILD_DATE="2025-04-11 03:49:10 UTC"
        KERNEL_EXPECTED="6.1.134"
        EXPECT_MODVERSIONS="n"
        ;;
    B)
        SOURCE_REPO="https://github.com/unifreq/linux-6.1.y-rockchip.git"
        SOURCE_SHA="$B_SHA"
        SOURCE_NAME="unifreq/linux-6.1.y-rockchip"
        CONFIG_PATH="kernel-config/release/rk35xx/config-6.1"
        LOCALVERSION="-n8-9-b"
        BUILD_DATE="2025-04-11 16:24:46 UTC"
        KERNEL_EXPECTED="6.1.99"
        EXPECT_MODVERSIONS="y"
        ;;
    *)
        fail "SAMPLE must be A or B"
        ;;
esac

echo "=== N8-9 sample $SAMPLE ==="
echo "source=$SOURCE_NAME@$SOURCE_SHA"
echo "config=ophub/kernel@$CONFIG_SHA:$CONFIG_PATH"
echo "cross_compiler=$(aarch64-none-linux-gnu-gcc --version | head -n 1)"
echo "buildenv_os=$(grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2-)"
echo "toolchain_sha256=$TOOLCHAIN_SHA"

# Reuse an already checked-out exact source tree on a retry; do not destroy
# completed objects. A mismatched tree is rejected rather than silently reset.
if [ -d "$SRC/.git" ]; then
    ACTUAL_SHA="$(git -C "$SRC" rev-parse HEAD)"
    [ "$ACTUAL_SHA" = "$SOURCE_SHA" ] || fail "existing source tree has unexpected SHA: $ACTUAL_SHA"
else
    mkdir -p "$SRC"
    git init "$SRC"
    git -C "$SRC" remote add origin "$SOURCE_REPO"
    git -C "$SRC" fetch --depth=1 origin "$SOURCE_SHA"
    git -C "$SRC" checkout --detach FETCH_HEAD
fi
ACTUAL_SHA="$(git -C "$SRC" rev-parse HEAD)"
[ "$ACTUAL_SHA" = "$SOURCE_SHA" ] || fail "kernel source SHA mismatch: $ACTUAL_SHA"

# The source tree is isolated under WORK_ROOT. mrproper is run only when no
# completed build marker exists; retries can continue from retained objects.
if [ ! -f "$SRC/.n8-9-source-prepared" ]; then
    make -C "$SRC" ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- mrproper
    if [ "$SAMPLE" = "B" ]; then
        GENERAL_DTS_ROOT="$WORK_ROOT/general-dts"
        GENERAL_DTS="$GENERAL_DTS_ROOT/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
        mkdir -p "$(dirname "$GENERAL_DTS")"
        curl --fail --location --retry 5 \
          "https://raw.githubusercontent.com/unifreq/linux-6.1.y/$A_SHA/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts" \
          -o "$GENERAL_DTS"
        python3 "$REPO_ROOT/scripts/panther-x2-n8-9/prepare-bsp-dts.py" "$GENERAL_DTS_ROOT" "$SRC"
    else
        cat > "$SRC/N8-9-DTS-ADAPTATION.txt" <<EOF
status=NATIVE_GENERAL_PANTHER_DTS
source=unifreq/linux-6.1.y@$A_SHA
board_dts=arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts
scope=GMAC1_RTL8211F_SDHCI_TF_UART2
EOF
    fi

    CONFIG_TEMPLATE="$WORK_ROOT/config-template"
    curl --fail --location --retry 5 \
      "https://raw.githubusercontent.com/ophub/kernel/$CONFIG_SHA/$CONFIG_PATH" \
      -o "$CONFIG_TEMPLATE"
    cp "$CONFIG_TEMPLATE" "$SRC/.config"
    "$SRC/scripts/config" --file "$SRC/.config" --set-str LOCALVERSION "$LOCALVERSION"
    "$SRC/scripts/config" --file "$SRC/.config" --disable LOCALVERSION_AUTO
    touch "$SRC/.n8-9-source-prepared"
else
    CONFIG_TEMPLATE="$WORK_ROOT/config-template"
    [ -s "$CONFIG_TEMPLATE" ] || fail "prepared source marker exists but config template is missing"
fi

export ARCH=arm64
export CROSS_COMPILE=aarch64-none-linux-gnu-
export KBUILD_BUILD_USER=panther-n8-9
export KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$BUILD_DATE"
export SOURCE_DATE_EPOCH="$(date -u -d "$BUILD_DATE" +%s)"
export KCONFIG_NOTIMESTAMP=1

make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$OUT_DIR/logs/olddefconfig.log"

# Only assert capabilities needed for TF boot and wired Ethernet diagnostics.
for option in \
    CONFIG_ARM64=y CONFIG_ARCH_ROCKCHIP=y \
    CONFIG_NET=y CONFIG_NETDEVICES=y CONFIG_ETHERNET=y CONFIG_PACKET=y CONFIG_INET=y \
    CONFIG_STMMAC_ETH=y CONFIG_STMMAC_PLATFORM=y CONFIG_DWMAC_ROCKCHIP=y \
    CONFIG_PHYLINK=y CONFIG_PHYLIB=y CONFIG_REALTEK_PHY=y \
    CONFIG_MDIO_DEVICE=y CONFIG_MDIO_BUS=y CONFIG_OF_MDIO=y \
    CONFIG_BLK_DEV_INITRD=y CONFIG_RD_GZIP=y CONFIG_BINFMT_SCRIPT=y \
    CONFIG_DEVTMPFS=y CONFIG_DEVTMPFS_MOUNT=y CONFIG_PROC_FS=y CONFIG_SYSFS=y CONFIG_TMPFS=y \
    CONFIG_EXT4_FS=y CONFIG_MMC=y CONFIG_MMC_BLOCK=y CONFIG_MMC_DW=y CONFIG_MMC_DW_ROCKCHIP=y \
    CONFIG_MODULES=y; do
    require_config "$option"
done
grep -Fxq "CONFIG_LOCALVERSION=\"$LOCALVERSION\"" "$SRC/.config" || fail "LOCALVERSION not set"
grep -Fxq "# CONFIG_LOCALVERSION_AUTO is not set" "$SRC/.config" || fail "LOCALVERSION_AUTO not disabled"

if [ "$EXPECT_MODVERSIONS" = "y" ]; then
    require_config "CONFIG_MODVERSIONS=y"
else
    grep -Fq "# CONFIG_MODVERSIONS is not set" "$SRC/.config" || fail "A config MODVERSIONS unexpectedly enabled"
fi

KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE=aarch64-none-linux-gnu- kernelrelease)"
case "$KERNELRELEASE" in
    "$KERNEL_EXPECTED"*) ;;
    *) fail "unexpected kernelrelease: $KERNELRELEASE" ;;
esac

echo "kernelrelease=$KERNELRELEASE" | tee "$OUT_DIR/kernelrelease.txt"
cp "$SRC/.config" "$OUT_DIR/kernel.config"
cp "$CONFIG_TEMPLATE" "$OUT_DIR/config.template"

# Build only the kernel payload and Panther DTB required by this comparison.
make -C "$SRC" -j"$(nproc)" Image modules 2>&1 | tee "$BUILD_LOG"
make -C "$SRC" -j"$(nproc)" arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb \
    2>&1 | tee "$OUT_DIR/logs/dtb-build.log"

test -s "$SRC/arch/arm64/boot/Image" || fail "kernel Image missing"
test -s "$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb" || fail "Panther DTB missing"
test -s "$SRC/System.map" || fail "System.map missing"
test -s "$SRC/Module.symvers" || fail "Module.symvers missing"
test -s "$SRC/modules.builtin" || fail "modules.builtin missing"
check_builtin "drivers/net/ethernet/stmicro/stmmac/stmmac.ko"
check_builtin "drivers/net/ethernet/stmicro/stmmac/dwmac-rk.ko"
check_builtin "drivers/net/phy/realtek.ko"

# Each sample receives a clean copy of the same common ARM64 tool rootfs.
rm -rf "$ROOTFS"
mkdir -p "$ROOTFS"
zstd -q -d -c "$ROOTFS_TAR_ZST" | tar --numeric-owner -xpf - -C "$ROOTFS"
make -C "$SRC" -j"$(nproc)" modules_install INSTALL_MOD_PATH="$ROOTFS"
rm -f "$ROOTFS/lib/modules/$KERNELRELEASE/build" "$ROOTFS/lib/modules/$KERNELRELEASE/source"
depmod -b "$ROOTFS" "$KERNELRELEASE"

mkdir -p "$OUT_DIR/boot/dtb/rockchip" "$OUT_DIR/metadata"
install -m 0644 "$SRC/arch/arm64/boot/Image" "$OUT_DIR/boot/Image"
install -m 0644 "$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb" \
    "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$SRC/System.map" "$OUT_DIR/metadata/System.map"
install -m 0644 "$SRC/Module.symvers" "$OUT_DIR/metadata/Module.symvers"
install -m 0644 "$SRC/modules.builtin" "$OUT_DIR/metadata/modules.builtin"
install -m 0644 "$SRC/modules.builtin.modinfo" "$OUT_DIR/metadata/modules.builtin.modinfo"
install -m 0644 "$SRC/N8-9-DTS-ADAPTATION.txt" "$OUT_DIR/metadata/N8-9-DTS-ADAPTATION.txt"

{
    echo "sample=$SAMPLE"
    echo "source_repo=$SOURCE_NAME"
    echo "source_commit=$SOURCE_SHA"
    echo "source_date_utc=$BUILD_DATE"
    echo "kernel_release=$KERNELRELEASE"
    echo "config_repo=ophub/kernel"
    echo "config_commit=$CONFIG_SHA"
    echo "config_path=$CONFIG_PATH"
    echo "config_template_sha256=$(sha256sum "$CONFIG_TEMPLATE" | awk '{print $1}')"
    echo "final_config_sha256=$(sha256sum "$OUT_DIR/kernel.config" | awk '{print $1}')"
    echo "toolchain=Arm GNU Toolchain 14.2.Rel1 GCC 14.2.1"
    echo "toolchain_sha256=$TOOLCHAIN_SHA"
    echo "compiler_version=$(aarch64-none-linux-gnu-gcc --version | head -n 1)"
    echo "cross_ld_version=$(aarch64-none-linux-gnu-ld --version | head -n 1)"
    echo "build_timestamp=$BUILD_DATE"
    echo "build_user=$KBUILD_BUILD_USER"
    echo "build_host=$KBUILD_BUILD_HOST"
    echo "localversion=$LOCALVERSION"
    echo "modules_modversions=$EXPECT_MODVERSIONS"
    echo "rootfs_snapshot=debian-bookworm-20261201T000000Z"
    echo "rootfs_tar_zst_sha256=$(sha256sum "$ROOTFS_TAR_ZST" | awk '{print $1}')"
    echo "dts_compile=PASS"
    echo "hardware_boot=NOT_RUN"
    echo "physical_media_write=NONE"
    echo "emmc_write=NONE"
} > "$OUT_DIR/N8-9-KERNEL-MANIFEST.txt"

(
    cd "$OUT_DIR"
    sha256sum boot/Image boot/dtb/rockchip/rk3566-panther-x2.dtb kernel.config \
      config.template metadata/System.map metadata/Module.symvers metadata/modules.builtin \
      metadata/modules.builtin.modinfo metadata/N8-9-DTS-ADAPTATION.txt \
      kernelrelease.txt N8-9-KERNEL-MANIFEST.txt > SHA256SUMS
)

echo "N8-9 sample $SAMPLE kernel build complete: $KERNELRELEASE"
