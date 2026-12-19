#!/usr/bin/env bash
set -Eeuo pipefail

: "${PROJECT_ROOT:?PROJECT_ROOT is required}"
: "${FRAMEWORK_ROOT:?FRAMEWORK_ROOT is required}"
: "${KERNEL_HEADERS_ROOT:?KERNEL_HEADERS_ROOT is required}"
: "${BASE_DTB:?BASE_DTB is required}"

test -d "$FRAMEWORK_ROOT/.git"
test -s "$KERNEL_HEADERS_ROOT/.config"
test -s "$KERNEL_HEADERS_ROOT/Module.symvers"
test -s "$BASE_DTB"

work_base="${GITHUB_WORKSPACE:-${TMPDIR:-/tmp}}"
mkdir -p "$work_base"
work_dir="$(mktemp -d "$work_base/.npu-full-hook.XXXXXX")"
cleanup() {
  if [[ -d "$work_dir" ]]; then
    sudo rm -rf "$work_dir" 2>/dev/null || rm -rf "$work_dir"
  fi
}
trap cleanup EXIT

export SRC="$FRAMEWORK_ROOT"
export USERPATCHES_PATH="$work_dir/userpatches"
mkdir -p "$SRC/cache/sources" "$USERPATCHES_PATH/extensions" "$USERPATCHES_PATH/panther-x2-npu/dts"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh" "$USERPATCHES_PATH/extensions/panther-x2-npu.sh"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh" "$USERPATCHES_PATH/panther-x2-npu/build-npu-package.sh"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nc/npu-package/control" "$USERPATCHES_PATH/panther-x2-npu/control"
install -m 0644 "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
install -m 0644 "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-iommu-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
install -m 0644 "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-opp-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
git -C "$PROJECT_ROOT" rev-parse HEAD > "$USERPATCHES_PATH/panther-x2-npu/system-repo-commit.txt"
git -C "$FRAMEWORK_ROOT" rev-parse HEAD > "$USERPATCHES_PATH/panther-x2-npu/armbian-framework-commit.txt"

export ARCH=arm64
export ARCHITECTURE=arm64
export BRANCH=legacy
export LINUXFAMILY=rockchip64
export KERNEL_COMPILER=aarch64-linux-gnu-
export MAINTAINER="Panther X2 CI"
export MAINTAINERMAIL="npu-full-hook-test@example.invalid"
export PANTHER_INCLUDE_NPU_SUPPORT=yes
export KERNEL_HAS_WORKING_HEADERS=yes
export KERNEL_COMPILER=aarch64-linux-gnu-
export kernel_version_family=6.1.194-legacy-rockchip64
export kernel_work_dir="$KERNEL_HEADERS_ROOT"
export artifact_version=26.11.0-trunk
export BOOT_FDT_FILE=rockchip/rk3566-panther-x2.dtb
export PANTHER_KERNEL_COMMIT=617de09a01778f2dd32faab2a3dc2630bded7eeb

declare -Ag tmp_kernel_install_dirs=()
tmp_kernel_install_dirs[INSTALL_DTBS_PATH]="${BASE_DTB%/rockchip/rk3566-panther-x2.dtb}"

function display_alert() { :; }
function exit_with_error() { echo "ERROR: $*" >&2; exit 1; }

# Emulate only Armbian's outer deb creation boundary. The production NPU
# builder, all three extension hooks, actual Kbuild, DTBO build, fdtoverlay,
# fdtget validation, and the real package callback remain unmocked.
function create_kernel_deb() {
  local requested_package_name="$1"
  local output_dir="$2"
  local callback_name="$3"
  local artifact_id="$4"
  local package_directory="$work_dir/package"
  local package_DEBIAN_dir="$package_directory/DEBIAN"
  local package_name="$requested_package_name"
  mkdir -p "$package_DEBIAN_dir"
  "$callback_name"
  NPU_TEST_PACKAGE="$work_dir/${package_name}_${artifact_version}_${ARCH}.deb"
  dpkg-deb --build --root-owner-group "$package_directory" "$NPU_TEST_PACKAGE"
  test -s "$NPU_TEST_PACKAGE"
}

source "$USERPATCHES_PATH/extensions/panther-x2-npu.sh"

declare -Ag artifact_version_parts=()
declare -ag artifact_version_part_order=()
declare -Ag artifact_map_packages=()

artifact_kernel_version_parts__panther_x2_npu
test -n "${artifact_version_parts[N]:-}"
artifact_kernel_extra_packages__panther_x2_npu
test "${artifact_map_packages[panther-x2-npu]}" = "panther-x2-npu-legacy-rockchip64"

pre_package_kernel_headers__panther_x2_npu

test -s "$NPU_TEST_PACKAGE"
test "$(dpkg-deb -f "$NPU_TEST_PACKAGE" Package)" = "panther-x2-npu-legacy-rockchip64"
test "$(dpkg-deb -f "$NPU_TEST_PACKAGE" Architecture)" = "arm64"
test "$(dpkg-deb -f "$NPU_TEST_PACKAGE" Depends)" = "linux-image-legacy-rockchip64 (= 26.11.0-trunk)"
dpkg-deb -x "$NPU_TEST_PACKAGE" "$work_dir/extracted"
test -s "$work_dir/extracted/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu.ko"
test -s "$work_dir/extracted/usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb"
test -s "$work_dir/extracted/usr/lib/panther-x2-npu/overlays/00-rk3566-rknpu-base.dtbo"
test -s "$work_dir/extracted/usr/lib/panther-x2-npu/overlays/10-rk3566-rknpu-iommu.dtbo"
test -s "$work_dir/extracted/usr/lib/panther-x2-npu/overlays/20-rk3566-rknpu-opp.dtbo"

# Exercise the generated package through real dpkg install/remove in a disposable
# chroot root. Only /bin/sh and depmod are copied into the root; no target device
# or host package database is touched. The installed module is indexed by the
# real depmod binary during postinst and removed from the index during postrm.
dpkg_root="$work_dir/dpkg-root"
kernel_release="6.1.194-legacy-rockchip64"
mkdir -p "$dpkg_root"/{var/lib/dpkg,bin,sbin,dev,etc/depmod.d,lib/modules/"$kernel_release"}
touch "$dpkg_root/var/lib/dpkg/status" "$dpkg_root/dev/null"
chmod 0666 "$dpkg_root/dev/null"

copy_binary_runtime() {
  local source_binary="$1"
  local target_path="$2"
  local resolved library
  resolved="$(readlink -f "$source_binary")"
  install -D -m 0755 "$resolved" "$dpkg_root/$target_path"
  while IFS= read -r library; do
    [[ -n "$library" && -e "$library" ]] || continue
    local library_mode
    library_mode="$(stat -c '%a' "$library")"
    install -D -m "$library_mode" "$library" "$dpkg_root$library"
  done < <(ldd "$resolved" | awk '{ for (i = 1; i <= NF; i++) if (substr($i, 1, 1) == "/") print $i }' | sort -u)
}

copy_binary_runtime "$(command -v sh)" bin/sh
copy_binary_runtime "$(command -v depmod)" sbin/depmod

# Satisfy the exact kernel-image dependency with a harmless metadata package.
# It creates only the module-index directory; no kernel files are installed.
dummy_kernel="$work_dir/dummy-kernel"
mkdir -p "$dummy_kernel/DEBIAN" "$dummy_kernel/lib/modules/$kernel_release"
cat > "$dummy_kernel/DEBIAN/control" <<EOF
Package: linux-image-legacy-rockchip64
Version: 26.11.0-trunk
Architecture: arm64
Section: kernel
Priority: optional
Maintainer: Panther X2 CI <npu-test@example.invalid>
Description: Disposable dependency fixture for Panther X2 NPU package lifecycle test
EOF
: > "$dummy_kernel/lib/modules/$kernel_release/modules.order"
: > "$dummy_kernel/lib/modules/$kernel_release/modules.builtin"
: > "$dummy_kernel/lib/modules/$kernel_release/modules.builtin.modinfo"
dpkg-deb --build --root-owner-group "$dummy_kernel" "$work_dir/dummy-kernel.deb" >/dev/null

sudo dpkg --root="$dpkg_root" --force-architecture --install "$work_dir/dummy-kernel.deb"
sudo dpkg --root="$dpkg_root" --force-architecture --install "$NPU_TEST_PACKAGE"

installed_module="$dpkg_root/lib/modules/$kernel_release/updates/rknpu.ko"
installed_modules_dep="$dpkg_root/lib/modules/$kernel_release/modules.dep"
test -s "$installed_module"
test -s "$installed_modules_dep"
grep -Fq "updates/rknpu.ko:" "$installed_modules_dep"
echo "Disposable dpkg install + real depmod indexing passed."

npu_package_name="$(dpkg-deb -f "$NPU_TEST_PACKAGE" Package)"
sudo dpkg --root="$dpkg_root" --force-architecture --remove "$npu_package_name:arm64"
test ! -e "$installed_module"
test -f "$installed_modules_dep"
! grep -Fq "updates/rknpu.ko" "$installed_modules_dep"
echo "Disposable dpkg remove + real depmod cleanup passed."

echo "Panther X2 NPU full extension-hook build passed."
echo "Panther X2 NPU disposable dpkg install/remove lifecycle passed."
echo "Artifact version input digest: ${artifact_version_parts[N]}"
echo "Package SHA256: $(sha256sum "$NPU_TEST_PACKAGE" | cut -d' ' -f1)"
dpkg-deb -f "$NPU_TEST_PACKAGE" Package Version Architecture Depends
