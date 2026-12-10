#!/usr/bin/env bash
set -euo pipefail
OUT_DIR="${1:?usage: build-kernel-na.sh OUT_DIR REPO_ROOT KERNEL_VERSION SOURCE_COMMIT}"
REPO_ROOT="${2:?missing repository root}"
KERNEL_VERSION="${3:?missing kernel version}"
SOURCE_COMMIT="${4:?missing exact source commit}"
[[ "$KERNEL_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ ]]

# modules_install runs under make -C "$SRC"; use one absolute destination for
# both Kbuild and the subsequent depmod invocation.
OUT_DIR="$(realpath -m "$OUT_DIR")"

SOURCE_REPO="https://github.com/unifreq/linux-6.1.y.git"
DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
A_DTS_COMMIT="c3c74d9402655c1e32aeed2276b937aa27cb067d"
A_DTS_BLOB="5d0ce802558c20ee5d142197a4cb24313bd8277d"
DTB_TARGET="rockchip/rk3566-panther-x2.dtb"
WORK_ROOT="${WORK_ROOT:-$PWD/na-work}"
SRC="$WORK_ROOT/linux"
LOG="$OUT_DIR/logs"
fail(){ echo "ERROR: $*" >&2; exit 1; }

mkdir -p "$WORK_ROOT" "$OUT_DIR/boot/dtb/rockchip" "$OUT_DIR/modules-root" "$LOG"
if [ ! -d "$SRC/.git" ]; then
  git -C "$WORK_ROOT" clone --filter=blob:none "$SOURCE_REPO" linux
fi
git -C "$SRC" remote set-url origin "$SOURCE_REPO"
git -C "$SRC" fetch --depth=1 origin "$SOURCE_COMMIT"
git -C "$SRC" checkout --detach --force "$SOURCE_COMMIT"
[ "$(git -C "$SRC" rev-parse HEAD)" = "$SOURCE_COMMIT" ] || fail "source commit mismatch"
git -C "$SRC" fetch --depth=1 origin "$A_DTS_COMMIT"
DEFAULT_DTS_BLOB="$(git -C "$SRC" rev-parse "$SOURCE_COMMIT:$DTS_PATH")" || fail "Panther X2 DTS missing"
A_DTS_ACTUAL="$(git -C "$SRC" rev-parse "$A_DTS_COMMIT:$DTS_PATH")" || fail "A-version DTS missing"
[ "$A_DTS_ACTUAL" = "$A_DTS_BLOB" ] || fail "A-version DTS reference changed"
[ "$DEFAULT_DTS_BLOB" = "$A_DTS_BLOB" ] || fail "6.1.193 default Panther DTS differs from A-version DTS; stop for review"

export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
export KBUILD_BUILD_USER=panther-x2 KBUILD_BUILD_HOST=github-actions KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="$(date -u '+%Y-%m-%d %H:%M:%S UTC')" KCONFIG_NOTIMESTAMP=1
make -C "$SRC" -j"$(nproc)" defconfig 2>&1 | tee "$LOG/defconfig.log"

# Panther X2 has no PCIe MHI/Quectel modem hardware. The vendor tree wires
# this out-of-scope driver unconditionally under PCI, and its NSS callback
# dependency is unavailable in this generic ARM64 build. Exclude only this
# driver directory; do not alter .config or any Panther Ethernet driver.
PCI_MAKEFILE="$SRC/drivers/pci/Makefile"
python3 - "$PCI_MAKEFILE" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
pattern = re.compile(r"^obj-\$\(CONFIG_PCI\)\s+\+= pcie_mhi/\s*$", re.M)
s2, count = pattern.subn("# NA exclusion: Panther X2 has no PCIe MHI/Quectel modem hardware", s)
if count != 1:
    raise SystemExit(f"expected exactly one PCIe MHI build entry, found {count}")
p.write_text(s2)
PY
grep -Fq "NA exclusion: Panther X2 has no PCIe MHI/Quectel modem hardware" "$PCI_MAKEFILE" || fail "PCIe MHI exclusion was not applied"
git -C "$SRC" diff --check
git -C "$SRC" diff -- "$PCI_MAKEFILE" > "$OUT_DIR/NA-EXCLUSIONS.patch"
[ -s "$OUT_DIR/NA-EXCLUSIONS.patch" ] || fail "PCIe MHI exclusion patch missing"
# The frozen SU08G root partition is ext4. Enable only the filesystem
# required to mount this product root; retain every other native defconfig choice.
"$SRC/scripts/config" --enable EXT4_FS
make -C "$SRC" -j"$(nproc)" olddefconfig 2>&1 | tee "$LOG/platform-rootfs-config.log"
grep -Fxq 'CONFIG_MODULES=y' "$SRC/.config" || fail "native arm64 defconfig unexpectedly disables modules"
grep -Fxq 'CONFIG_EXT4_FS=y' "$SRC/.config" || fail "ext4 root filesystem support is not built in"
make -C "$SRC" -j"$(nproc)" Image modules dtbs 2>&1 | tee "$LOG/kernel-build.log"
if find "$SRC" -type f -name pcie_mhi.ko -print -quit | grep -q .; then fail "excluded PCIe MHI module was unexpectedly built"; fi
KERNELRELEASE="$(make -s -C "$SRC" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" kernelrelease)"
case "$KERNELRELEASE" in "$KERNEL_VERSION"*) ;; *) fail "requested $KERNEL_VERSION but kernelrelease is $KERNELRELEASE" ;; esac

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
{
 echo "project=Panther-X2-NA-default-function"
 echo "requested_kernel_version=$KERNEL_VERSION"
 echo "kernel_release=$KERNELRELEASE"
 echo "source_repository=$SOURCE_REPO"
 echo "source_commit=$SOURCE_COMMIT"
 echo "source_tag=$SOURCE_TAG"
 echo "build_timestamp_utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
 echo "kernel_config_source=upstream_arm64_defconfig_plus_required_ext4_rootfs"
 echo "kernel_config_sha256=$(sha256sum "$OUT_DIR/kernel.config" | awk '{print $1}')"
 echo "modules_enabled=y"
 echo "modules_built=yes"
 echo "modules_installed=yes"
 echo "modules_packaged=yes"
 echo "dts_selection=current-version-default"
 echo "dts_source_git_blob_sha1=$DEFAULT_DTS_BLOB"
 echo "dts_a_version_git_blob_sha1=$A_DTS_ACTUAL"
 echo "image_sha256=$(sha256sum "$OUT_DIR/boot/Image" | awk '{print $1}')"
 echo "dtb_sha256=$(sha256sum "$OUT_DIR/boot/dtb/rockchip/rk3566-panther-x2.dtb" | awk '{print $1}')"
} > "$OUT_DIR/KERNEL-MANIFEST.txt"
(cd "$OUT_DIR" && find boot kernel.config System.map KERNEL-MANIFEST.txt NA-EXCLUSIONS.patch modules-root -type f -print0 | sort -z | xargs -0 sha256sum > KERNEL-SHA256SUMS)
echo "NA kernel payload ready: $KERNELRELEASE"
