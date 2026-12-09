#!/usr/bin/env bash
set -euo pipefail
OUT_DIR="${1:?usage: build-kernel.sh OUT_DIR REPO_ROOT DTS_CHOICE}"
REPO_ROOT="${2:?missing checked-out project repository}"
DTS_CHOICE="${3:-current_default}"
SOURCE_REPO="https://github.com/unifreq/linux-6.1.y.git"
SOURCE_COMMIT="23d903e9acb6e411a65609b9d93493a6e72e3286"
SOURCE_BRANCH="main"
CONFIG_REPO="ophub/kernel"
CONFIG_COMMIT="bb8963e789d1be07ac41ed25a8f04de96768dc18"
CONFIG_PATH="kernel-config/release/general/config-6.1"
CONFIG_BLOB_SHA1="bfa1f06a8bfc2f680df59366b348ccdb43fcf356"
CONFIG_SHA256="159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27"
A_DTS_COMMIT="c3c74d9402655c1e32aeed2276b937aa27cb067d"
A_DTS_BLOB_EXPECTED="5d0ce802558c20ee5d142197a4cb24313bd8277d"
DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
DTB_TARGET="rockchip/rk3566-panther-x2.dtb"
WORK_ROOT="${WORK_ROOT:-$PWD/n10-build}"
SRC="$WORK_ROOT/linux"
CONFIG_TEMPLATE="$WORK_ROOT/config-6.1"
BUILD_LOG="$OUT_DIR/logs"
fail() { echo "ERROR: $*" >&2; exit 1; }

mkdir -p "$WORK_ROOT" "$OUT_DIR/boot/dtb/rockchip" "$BUILD_LOG"
# Remove any module tree restored from an older full-module N10 cache.
rm -rf "$OUT_DIR/modules-root"
echo "source=$SOURCE_REPO@$SOURCE_COMMIT"
echo "config=$CONFIG_REPO@$CONFIG_COMMIT:$CONFIG_PATH"
if [ ! -d "$SRC/.git" ]; then
    mkdir -p "$SRC"
    git -C "$SRC" init
    git -C "$SRC" remote add origin "$SOURCE_REPO"
fi
if ! git -C "$SRC" cat-file -e "$SOURCE_COMMIT^{commit}" 2>/dev/null; then
    git -C "$SRC" fetch --depth=1 origin "$SOURCE_COMMIT"
fi
git -C "$SRC" checkout --detach --force "$SOURCE_COMMIT"
[ "$(git -C "$SRC" rev-parse HEAD)" = "$SOURCE_COMMIT" ] || fail "kernel source commit mismatch"
if ! git -C "$SRC" cat-file -e "$A_DTS_COMMIT^{commit}" 2>/dev/null; then
    git -C "$SRC" fetch --depth=1 origin "$A_DTS_COMMIT"
fi
git -C "$SRC" checkout "$SOURCE_COMMIT" -- "$DTS_PATH"
DEFAULT_DTS_BLOB="$(git -C "$SRC" rev-parse "$SOURCE_COMMIT:$DTS_PATH")" || fail "Panther X2 DTS missing in target source"
A_DTS_BLOB="$(git -C "$SRC" rev-parse "$A_DTS_COMMIT:$DTS_PATH")" || fail "A-version Panther X2 DTS missing"
[ "$A_DTS_BLOB" = "$A_DTS_BLOB_EXPECTED" ] || fail "A-version DTS reference blob changed: $A_DTS_BLOB"
if [ "$DEFAULT_DTS_BLOB" = "$A_DTS_BLOB" ]; then
    SELECTED_DTS_SOURCE="current-version-default"
    SELECTED_DTS_BLOB="$DEFAULT_DTS_BLOB"
    echo "DTS blobs identical; automatically selecting current-version default DTS."
else
    case "$DTS_CHOICE" in
        a_version)
            git -C "$SRC" show "$A_DTS_COMMIT:$DTS_PATH" > "$SRC/$DTS_PATH"
            SELECTED_DTS_SOURCE="A-version"
            SELECTED_DTS_BLOB="$A_DTS_BLOB"
            ;;
        current_default)
            SELECTED_DTS_SOURCE="current-version-default"
            SELECTED_DTS_BLOB="$DEFAULT_DTS_BLOB"
            ;;
        *) fail "DTS differs from A-version; choose a_version or current_default" ;;
    esac
fi
[ -s "$SRC/$DTS_PATH" ] || fail "selected Panther X2 DTS is empty"
curl --fail --location --retry 5 "https://raw.githubusercontent.com/$CONFIG_REPO/$CONFIG_COMMIT/$CONFIG_PATH" -o "$CONFIG_TEMPLATE"
ACTUAL_CONFIG_BLOB="$(git -C "$SRC" hash-object "$CONFIG_TEMPLATE")"
ACTUAL_CONFIG_SHA="$(sha256sum "$CONFIG_TEMPLATE" | awk '{print $1}')"
[ "$ACTUAL_CONFIG_BLOB" = "$CONFIG_BLOB_SHA1" ] || fail "fixed config Git blob SHA mismatch"
[ "$ACTUAL_CONFIG_SHA" = "$CONFIG_SHA256" ] || fail "fixed config SHA256 mismatch"

# One unmodified template for every kernel version; no manual Kconfig overrides.
cp "$CONFIG_TEMPLATE" "$SRC/.config"
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
export KBUILD_BUILD_USER=panther-n10 KBUILD_BUILD_HOST=github-actions KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$(date -u '+%Y-%m-%d %H:%M:%S UTC')" KCONFIG_NOTIMESTAMP=1
make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$BUILD_LOG/olddefconfig.log"
KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" kernelrelease)"
[ -n "$KERNELRELEASE" ] || fail "Kbuild returned an empty kernel release"
make -C "$SRC" -j"$(nproc)" Image "$DTB_TARGET" 2>&1 | tee "$BUILD_LOG/kernel-build.log"
IMAGE="$SRC/arch/arm64/boot/Image"
DTB="$SRC/arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dtb"
[ -s "$IMAGE" ] || fail "kernel Image missing"
[ -s "$DTB" ] || fail "compiled Panther X2 DTB missing"
[ -s "$SRC/System.map" ] || fail "System.map missing"

# Ethernet-screening profile: keep the fixed config untouched, but build only
# the bootable kernel Image and Panther X2 DTB. All required Ethernet drivers
# are built-in (=y); optional loadable modules are intentionally not produced.
MODULES_SETTING=n
if grep -Fxq 'CONFIG_MODULES=y' "$SRC/.config"; then
    MODULES_SETTING=y
fi
MODULES_BUILT=no
MODULES_INSTALLED=no
MODULES_PACKAGED=no
install -m 0644 "$IMAGE" "$OUT_DIR/boot/Image"
install -m 0644 "$DTB" "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb"
install -m 0644 "$SRC/.config" "$OUT_DIR/kernel.config"
install -m 0644 "$CONFIG_TEMPLATE" "$OUT_DIR/config-template"
install -m 0644 "$SRC/System.map" "$OUT_DIR/System.map"
SOURCE_TAG="$(git -C "$SRC" tag --points-at "$SOURCE_COMMIT" | head -n 1 || true)"
[ -n "$SOURCE_TAG" ] || SOURCE_TAG=none
BUILD_TIME="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
{
 echo "project=Panther-X2-N10"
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
 echo "compiler_version=$(aarch64-linux-gnu-gcc --version | head -n 1)"
 echo "modules_enabled=$MODULES_SETTING"
 echo "kernel_profile=ethernet-screening-no-modules"
 echo "modules_built=$MODULES_BUILT"
 echo "modules_installed=$MODULES_INSTALLED"
 echo "modules_packaged=$MODULES_PACKAGED"
 echo "dts_path=$DTS_PATH"
 echo "dts_selection=$SELECTED_DTS_SOURCE"
 echo "dts_source_git_blob_sha1=$SELECTED_DTS_BLOB"
 echo "dts_default_git_blob_sha1=$DEFAULT_DTS_BLOB"
 echo "dts_a_version_git_blob_sha1=$A_DTS_BLOB"
 echo "image_sha256=$(sha256sum "$OUT_DIR/boot/Image" | awk '{print $1}')"
 echo "dtb_sha256=$(sha256sum "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb" | awk '{print $1}')"
 echo "system_map_sha256=$(sha256sum "$OUT_DIR/System.map" | awk '{print $1}')"
 echo "hardware_boot=NOT_RUN"
} > "$OUT_DIR/KERNEL-MANIFEST.txt"
(cd "$OUT_DIR" && sha256sum boot/Image boot/dtb/rockchip/rk3566-panther-x2.dtb kernel.config config-template System.map KERNEL-MANIFEST.txt > KERNEL-SHA256SUMS)
echo "N10 kernel payload complete: $KERNELRELEASE"
