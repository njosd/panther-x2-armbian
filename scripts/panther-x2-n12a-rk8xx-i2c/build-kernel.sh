#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:?usage: build-kernel.sh OUT_DIR REPO_ROOT KERNEL_VERSION SOURCE_COMMIT DTS_CHOICE}"
REPO_ROOT="${2:?missing checked-out project repository}"
KERNEL_VERSION="${3:?missing kernel version, e.g. 6.18.67}"
SOURCE_COMMIT="${4:?missing exact 40-character kernel source commit}"
DTS_CHOICE="${5:-auto}"

[[ "$KERNEL_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "ERROR: invalid kernel version: $KERNEL_VERSION" >&2; exit 1; }
[[ "$SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "ERROR: source commit must be a full 40-character SHA" >&2; exit 1; }
case "$DTS_CHOICE" in auto|a_version) ;; *) echo "ERROR: DTS_CHOICE must be auto or a_version" >&2; exit 1 ;; esac
[ -d "$REPO_ROOT/.git" ] || { echo "ERROR: project repository checkout missing: $REPO_ROOT" >&2; exit 1; }

PROFILE="N12A-RK8XX-I2C-ONLY"
PATCH_ID="N12A-P1-RK8XX-I2C-ONLY"
PATCH_FRAGMENT="$REPO_ROOT/scripts/panther-x2-n12a-rk8xx-i2c/rk8xx-i2c.config"
SOURCE_REPO="https://github.com/unifreq/linux-6.18.y.git"
CONFIG_REPO="ophub/kernel"
CONFIG_COMMIT="bb8963e789d1be07ac41ed25a8f04de96768dc18"
CONFIG_PATH="kernel-config/release/general/config-6.1"
CONFIG_BLOB_EXPECTED="bfa1f06a8bfc2f680df59366b348ccdb43fcf356"
CONFIG_SHA256_EXPECTED="159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27"
A_DTS_REPO="unifreq/linux-6.1.y"
A_DTS_COMMIT="c3c74d9402655c1e32aeed2276b937aa27cb067d"
A_DTS_BLOB_EXPECTED="5d0ce802558c20ee5d142197a4cb24313bd8277d"
DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
DTB_TARGET="rockchip/rk3566-panther-x2.dtb"
WORK_ROOT="${WORK_ROOT:-$PWD/kernel-screening-work}"
SRC="$WORK_ROOT/linux-6.18.y"
CONFIG_TEMPLATE="$WORK_ROOT/kernel-config-template"
A_DTS_FILE="$WORK_ROOT/panther-x2-a-version.dts"
DEFAULT_DTS_FILE="$WORK_ROOT/panther-x2-current-default.dts"
BUILD_LOG="$OUT_DIR/logs"
CROSS_COMPILE="aarch64-linux-gnu-"
fail() { echo "ERROR: $*" >&2; exit 1; }

[ -f "$REPO_ROOT/scripts/panther-x2-n10/pack-image.sh" ] || fail "shared N10 packer missing"
rm -rf "$OUT_DIR"
mkdir -p "$WORK_ROOT" "$OUT_DIR/boot/dtb/rockchip" "$BUILD_LOG"
[ -s "$PATCH_FRAGMENT" ] || fail "PMIC patch fragment missing"
grep -Fxq "CONFIG_MFD_RK8XX_I2C=y" "$PATCH_FRAGMENT" || fail "unexpected PMIC patch fragment"

echo "profile=$PROFILE"
echo "kernel_version=$KERNEL_VERSION"
echo "source=$SOURCE_REPO@$SOURCE_COMMIT"
echo "config=$CONFIG_REPO@$CONFIG_COMMIT:$CONFIG_PATH"
echo "requested_dts_choice=$DTS_CHOICE"

if [ ! -d "$SRC/.git" ]; then
    mkdir -p "$SRC"
    git -C "$SRC" init
    git -C "$SRC" remote add origin "$SOURCE_REPO"
fi
git -C "$SRC" remote set-url origin "$SOURCE_REPO"
if ! git -C "$SRC" cat-file -e "$SOURCE_COMMIT^{commit}" 2>/dev/null; then
    git -C "$SRC" fetch --depth=1 origin "$SOURCE_COMMIT"
fi
git -C "$SRC" checkout --detach --force "$SOURCE_COMMIT"
git -C "$SRC" clean -fdx
[ "$(git -C "$SRC" rev-parse HEAD)" = "$SOURCE_COMMIT" ] || fail "kernel source commit mismatch"

mkdir -p "$(dirname "$DEFAULT_DTS_FILE")"
git -C "$SRC" show "$SOURCE_COMMIT:$DTS_PATH" > "$DEFAULT_DTS_FILE" || fail "Panther X2 DTS missing in target source"
[ -s "$DEFAULT_DTS_FILE" ] || fail "target-version default DTS is empty"
DEFAULT_DTS_BLOB="$(git -C "$SRC" hash-object "$DEFAULT_DTS_FILE")"

curl --fail --location --retry 5 \
    "https://raw.githubusercontent.com/$A_DTS_REPO/$A_DTS_COMMIT/$DTS_PATH" \
    -o "$A_DTS_FILE"
A_DTS_BLOB="$(git -C "$SRC" hash-object "$A_DTS_FILE")"
[ "$A_DTS_BLOB" = "$A_DTS_BLOB_EXPECTED" ] || fail "A-version DTS Git blob SHA mismatch: $A_DTS_BLOB"

if [ "$DEFAULT_DTS_BLOB" = "$A_DTS_BLOB" ]; then
    DTS_COMPARISON_RESULT="IDENTICAL"
    echo "DTS comparison: IDENTICAL"
    echo "::notice::Panther X2 DTS matches A-version DTS; auto keeps target-version default."
else
    DTS_COMPARISON_RESULT="DIFFERENT"
    echo "DTS comparison: DIFFERENT"
    echo "::warning::Panther X2 DTS differs from A-version DTS."
fi

# Always restore the exact target-commit DTS before applying the requested selection.
install -m 0644 "$DEFAULT_DTS_FILE" "$SRC/$DTS_PATH"
case "$DTS_CHOICE" in
    auto)
        SELECTED_DTS_SOURCE="current-version-default"
        SELECTED_DTS_BLOB="$DEFAULT_DTS_BLOB"
        ;;
    a_version)
        install -m 0644 "$A_DTS_FILE" "$SRC/$DTS_PATH"
        SELECTED_DTS_SOURCE="A-version"
        SELECTED_DTS_BLOB="$A_DTS_BLOB"
        ;;
esac
ACTUAL_SELECTED_DTS_BLOB="$(git -C "$SRC" hash-object "$SRC/$DTS_PATH")"
[ "$ACTUAL_SELECTED_DTS_BLOB" = "$SELECTED_DTS_BLOB" ] || fail "selected DTS blob verification failed"

curl --fail --location --retry 5 \
    "https://raw.githubusercontent.com/$CONFIG_REPO/$CONFIG_COMMIT/$CONFIG_PATH" \
    -o "$CONFIG_TEMPLATE"
ACTUAL_CONFIG_BLOB="$(git -C "$SRC" hash-object "$CONFIG_TEMPLATE")"
ACTUAL_CONFIG_SHA="$(sha256sum "$CONFIG_TEMPLATE" | awk '{print $1}')"
[ "$ACTUAL_CONFIG_BLOB" = "$CONFIG_BLOB_EXPECTED" ] || fail "fixed config Git blob SHA mismatch"
[ "$ACTUAL_CONFIG_SHA" = "$CONFIG_SHA256_EXPECTED" ] || fail "fixed config SHA256 mismatch"

# Deliberately retain N10's configuration flow: fixed template, unconditional replacement,
# then target-kernel olddefconfig. No modules build/install/package step is added.
cp "$CONFIG_TEMPLATE" "$SRC/.config"
# N12A-P1: add only the 6.18 RK8xx I2C transport entry; leave SPI and all other
# N12A template choices untouched. Kconfig resolves dependencies via olddefconfig.
cat "$PATCH_FRAGMENT" >> "$SRC/.config"
export ARCH=arm64
export CROSS_COMPILE
export KBUILD_BUILD_USER=panther-x2
export KBUILD_BUILD_HOST=github-actions
export KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
export KCONFIG_NOTIMESTAMP=1

make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$BUILD_LOG/olddefconfig.log"
grep -Fxq "CONFIG_MFD_RK8XX_I2C=y" "$SRC/.config" || fail "RK8xx I2C option did not survive olddefconfig"
grep -Fxq "# CONFIG_MFD_RK8XX_SPI is not set" "$SRC/.config" || fail "SPI unexpectedly enabled or not explicitly disabled"
KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" kernelrelease)"
case "$KERNELRELEASE" in "$KERNEL_VERSION"*) ;; *) fail "requested $KERNEL_VERSION but Kbuild reports $KERNELRELEASE" ;; esac

# Re-check the DTS immediately before compilation to prevent accidental source drift.
[ "$(git -C "$SRC" hash-object "$SRC/$DTS_PATH")" = "$SELECTED_DTS_BLOB" ] || fail "DTS changed before kernel build"
make -C "$SRC" -j"$(nproc)" Image "$DTB_TARGET" 2>&1 | tee "$BUILD_LOG/kernel-build.log"

IMAGE="$SRC/arch/arm64/boot/Image"
DTB="$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb"
[ -s "$IMAGE" ] || fail "kernel Image missing"
[ -s "$DTB" ] || fail "compiled Panther X2 DTB missing"
[ -s "$SRC/System.map" ] || fail "System.map missing"

MODULES_SETTING=n
if grep -Fxq 'CONFIG_MODULES=y' "$SRC/.config"; then MODULES_SETTING=y; fi
COMPILER_PATH="$(command -v "${CROSS_COMPILE}gcc")"
COMPILER_VERSION="$("${CROSS_COMPILE}gcc" -dumpfullversion)"
COMPILER_IDENT="$("${CROSS_COMPILE}gcc" --version | sed -n '1p')"
COMPILER_PACKAGE_VERSION="$(dpkg-query -W -f='${Version}' gcc-aarch64-linux-gnu 2>/dev/null || echo unavailable)"
install -m 0644 "$IMAGE" "$OUT_DIR/boot/Image"
install -m 0644 "$DTB" "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$SRC/.config" "$OUT_DIR/kernel.config"
install -m 0644 "$CONFIG_TEMPLATE" "$OUT_DIR/kernel-config-template"
# N10 pack-image.sh compatibility filename; content is byte-identical to kernel-config-template.
install -m 0644 "$CONFIG_TEMPLATE" "$OUT_DIR/config-template"
install -m 0644 "$PATCH_FRAGMENT" "$OUT_DIR/pmic-config-fragment"
install -m 0644 "$SRC/System.map" "$OUT_DIR/System.map"

SOURCE_TAG="$(git -C "$SRC" tag --points-at "$SOURCE_COMMIT" | sed -n '1p' || true)"
[ -n "$SOURCE_TAG" ] || SOURCE_TAG=none
SOURCE_BRANCH=detached-commit
if git -C "$SRC" show-ref --verify --quiet refs/remotes/origin/main && git -C "$SRC" merge-base --is-ancestor "$SOURCE_COMMIT" refs/remotes/origin/main; then SOURCE_BRANCH=main; fi
BUILD_TIME="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
{
 echo "project=Panther-X2-Kernel-Screening"
 echo "build_profile=$PROFILE"
 echo "config_patch_id=$PATCH_ID"
 echo "config_patch_path=scripts/panther-x2-n12a-rk8xx-i2c/rk8xx-i2c.config"
 echo "config_patch_sha256=$(sha256sum "$PATCH_FRAGMENT" | awk '{print $1}')"
 echo "config_patch_scope=CONFIG_MFD_RK8XX_I2C=y only"
 echo "config_patch_spi=disabled"
 echo "requested_kernel_version=$KERNEL_VERSION"
 echo "kernel_release=$KERNELRELEASE"
 echo "source_repository=$SOURCE_REPO"
 echo "source_commit=$SOURCE_COMMIT"
 echo "source_branch=$SOURCE_BRANCH"
 echo "source_tag=$SOURCE_TAG"
 echo "build_timestamp_utc=$BUILD_TIME"
 echo "config_repository=$CONFIG_REPO"
 echo "config_commit=$CONFIG_COMMIT"
 echo "config_path=$CONFIG_PATH"
 echo "config_git_blob_sha1=$ACTUAL_CONFIG_BLOB"
 echo "config_template_sha256=$ACTUAL_CONFIG_SHA"
 echo "final_config_sha256=$(sha256sum "$OUT_DIR/kernel.config" | awk '{print $1}')"
 echo "toolchain_prefix=$CROSS_COMPILE"
 echo "compiler_path=$COMPILER_PATH"
 echo "compiler_numeric_version=$COMPILER_VERSION"
 echo "compiler_identification=$COMPILER_IDENT"
 echo "compiler_package_version=$COMPILER_PACKAGE_VERSION"
 echo "modules_enabled=$MODULES_SETTING"
 echo "kernel_profile=ethernet-screening-no-modules"
 echo "modules_built=no"
 echo "modules_installed=no"
 echo "modules_packaged=no"
 echo "dts_path=$DTS_PATH"
 echo "dts_selection_requested=$DTS_CHOICE"
 echo "dts_comparison_result=$DTS_COMPARISON_RESULT"
 echo "dts_default_git_blob_sha1=$DEFAULT_DTS_BLOB"
 echo "dts_a_version_git_blob_sha1=$A_DTS_BLOB"
 echo "dts_selected_source=$SELECTED_DTS_SOURCE"
 echo "dts_selected_git_blob_sha1=$SELECTED_DTS_BLOB"
 # N10 compatibility keys retained for the existing image packer and diagnostics.
 echo "dts_selection=$SELECTED_DTS_SOURCE"
 echo "dts_source_git_blob_sha1=$SELECTED_DTS_BLOB"
 echo "image_sha256=$(sha256sum "$OUT_DIR/boot/Image" | awk '{print $1}')"
 echo "dtb_sha256=$(sha256sum "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb" | awk '{print $1}')"
 echo "system_map_sha256=$(sha256sum "$OUT_DIR/System.map" | awk '{print $1}')"
 echo "hardware_boot=NOT_RUN"
} > "$OUT_DIR/KERNEL-MANIFEST.txt"

cmp "$OUT_DIR/kernel-config-template" "$OUT_DIR/config-template"
(cd "$OUT_DIR" && sha256sum boot/Image boot/dtb/rockchip/rk3566-panther-x2.dtb kernel.config kernel-config-template config-template pmic-config-fragment System.map KERNEL-MANIFEST.txt > KERNEL-SHA256SUMS)
echo "Kernel screening payload complete: $KERNELRELEASE"
grep -E '^(build_profile|requested_kernel_version|kernel_release|source_commit|compiler_numeric_version|compiler_package_version|dts_comparison_result|dts_selected_source|dts_selected_git_blob_sha1)=' "$OUT_DIR/KERNEL-MANIFEST.txt"
