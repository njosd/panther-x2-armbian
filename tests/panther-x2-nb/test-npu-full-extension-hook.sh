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

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

export SRC="$FRAMEWORK_ROOT"
export USERPATCHES_PATH="$work_dir/userpatches"
mkdir -p "$SRC/cache/sources" "$USERPATCHES_PATH/extensions" "$USERPATCHES_PATH/panther-x2-npu"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nb/armbian/panther-x2-npu.sh" "$USERPATCHES_PATH/extensions/panther-x2-npu.sh"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nb/armbian/build-npu-package.sh" "$USERPATCHES_PATH/panther-x2-npu/build-npu-package.sh"
install -m 0644 "$PROJECT_ROOT/scripts/panther-x2-nb/npu-package/control" "$USERPATCHES_PATH/panther-x2-npu/control"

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

echo "Panther X2 NPU full extension-hook build passed."
echo "Artifact version input digest: ${artifact_version_parts[N]}"
echo "Package SHA256: $(sha256sum "$NPU_TEST_PACKAGE" | cut -d' ' -f1)"
dpkg-deb -f "$NPU_TEST_PACKAGE" Package Version Architecture Depends
