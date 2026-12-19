#!/usr/bin/env bash
set -Eeuo pipefail

: "${PROJECT_ROOT:?PROJECT_ROOT is required}"
: "${FRAMEWORK_ROOT:?FRAMEWORK_ROOT is required}"
: "${KERNEL_HEADERS_ROOT:?KERNEL_HEADERS_ROOT is required}"
: "${RKNPU_SOURCE_DIR:?RKNPU_SOURCE_DIR is required}"
: "${RKNPU_EVIDENCE_ROOT:?RKNPU_EVIDENCE_ROOT is required}"
: "${BASE_DTB:?BASE_DTB is required}"
: "${COMBINED_DTB:?COMBINED_DTB is required}"

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

export SRC="$FRAMEWORK_ROOT"
export USERPATCHES_PATH="$work_dir/userpatches"
mkdir -p "$SRC/cache/sources/panther-x2-rknpu-module"
mkdir -p "$USERPATCHES_PATH/panther-x2-npu/dts"

cp "$PROJECT_ROOT/scripts/panther-x2-nc/npu-package/control" "$USERPATCHES_PATH/panther-x2-npu/control"
cp "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
cp "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-iommu-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
cp "$PROJECT_ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-opp-overlay.dts" "$USERPATCHES_PATH/panther-x2-npu/dts/"
printf '%s\n' "$(git -C "$PROJECT_ROOT" rev-parse HEAD)" > "$USERPATCHES_PATH/panther-x2-npu/system-repo-commit.txt"

# Source the exact pinned identities used by the production extension.
# shellcheck disable=SC1091
source "$PROJECT_ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"

[[ "$(git -C "$RKNPU_SOURCE_DIR" rev-parse HEAD)" == "$PANTHER_NPU_SOURCE_COMMIT" ]]
npu_dts_dir="$USERPATCHES_PATH/panther-x2-npu/dts"
[[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-overlay.dts" | awk '{print $1}')" == "$PANTHER_NPU_BASE_OVERLAY_SHA256" ]]
[[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dts" | awk '{print $1}')" == "$PANTHER_NPU_IOMMU_OVERLAY_SHA256" ]]
[[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-opp-overlay.dts" | awk '{print $1}')" == "$PANTHER_NPU_OPP_OVERLAY_SHA256" ]]
make -C "$RKNPU_SOURCE_DIR" ARCH=arm64 KDIR="$KERNEL_HEADERS_ROOT" DTS_DIR="$npu_dts_dir" dtbo
fdtoverlay -i "$BASE_DTB" -o "$npu_dts_dir/rk3566-panther-x2-npu.dtb" \
  "$npu_dts_dir/rk3566-rknpu-overlay.dtbo" \
  "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dtbo" \
  "$npu_dts_dir/rk3566-rknpu-opp-overlay.dtbo"

module_source="$(find "$RKNPU_EVIDENCE_ROOT" -type f -name rknpu.ko -print -quit)"
[[ -s "$module_source" && -s "$BASE_DTB" && -s "$COMBINED_DTB" ]]
cp "$module_source" "$SRC/cache/sources/panther-x2-rknpu-module/rknpu.ko"

# Recreate the relevant Armbian package callback scope without running a
# kernel build or installing anything on a target device.
ARCH="arm64"
ARCHITECTURE="arm64"
BRANCH="legacy"
LINUXFAMILY="rockchip64"
KERNEL_COMPILER="aarch64-linux-gnu-"
MAINTAINER="Panther X2 CI"
MAINTAINERMAIL="npu-package-test@example.invalid"
artifact_version="26.11.0-trunk"
kernel_version_family="6.1.194-legacy-rockchip64"
kernel_work_dir="$KERNEL_HEADERS_ROOT"
BOOT_FDT_FILE="rockchip/rk3566-panther-x2.dtb"
PANTHER_KERNEL_COMMIT="617de09a01778f2dd32faab2a3dc2630bded7eeb"

npu_expected_release="$kernel_version_family"
npu_actual_vermagic="$(modinfo -F vermagic "$SRC/cache/sources/panther-x2-rknpu-module/rknpu.ko")"
npu_toolchain_version="$(aarch64-linux-gnu-gcc --version | head -n 1)"
npu_host_tools_version="make:$(make --version | head -n 1);cpp:$(cpp --version | head -n 1);dtc:$(dtc --version | head -n 1)"
npu_repo="$PANTHER_NPU_SOURCE_REPO"
npu_commit="$PANTHER_NPU_SOURCE_COMMIT"
npu_system_repo_commit="$(cat "$USERPATCHES_PATH/panther-x2-npu/system-repo-commit.txt")"
npu_base_overlay_sha256="$PANTHER_NPU_BASE_OVERLAY_SHA256"
npu_iommu_overlay_sha256="$PANTHER_NPU_IOMMU_OVERLAY_SHA256"
npu_opp_overlay_sha256="$PANTHER_NPU_OPP_OVERLAY_SHA256"
npu_overlay_order="$PANTHER_NPU_OVERLAY_ORDER"
npu_base_dtb_sha256="$(sha256sum "$BASE_DTB" | cut -d' ' -f1)"
npu_validation_dtb_sha256="$(sha256sum "$COMBINED_DTB" | cut -d' ' -f1)"

package_name="panther-x2-npu-legacy-rockchip64"
package_directory="$work_dir/package"
package_DEBIAN_dir="$package_directory/DEBIAN"
mkdir -p "$package_DEBIAN_dir"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh"
panther_x2_npu_package_callback

deb_path="$work_dir/${package_name}_${artifact_version}_${ARCH}.deb"
dpkg-deb --build --root-owner-group "$package_directory" "$deb_path"

[[ "$(dpkg-deb -f "$deb_path" Package)" == "$package_name" ]]
[[ "$(dpkg-deb -f "$deb_path" Version)" == "$artifact_version" ]]
[[ "$(dpkg-deb -f "$deb_path" Architecture)" == "$ARCH" ]]
[[ "$(dpkg-deb -f "$deb_path" Depends)" == "linux-image-legacy-rockchip64 (= 26.11.0-trunk)" ]]

contents="$(dpkg-deb -c "$deb_path")"
grep -Fq "lib/modules/6.1.194-legacy-rockchip64/updates/rknpu.ko" <<<"$contents"
grep -Fq "usr/lib/panther-x2-npu/overlays/00-rk3566-rknpu-base.dtbo" <<<"$contents"
grep -Fq "usr/lib/panther-x2-npu/overlays/10-rk3566-rknpu-iommu.dtbo" <<<"$contents"
grep -Fq "usr/lib/panther-x2-npu/overlays/20-rk3566-rknpu-opp.dtbo" <<<"$contents"
grep -Fq "usr/lib/panther-x2-npu/overlays/OVERLAY-ORDER.txt" <<<"$contents"
grep -Fq "usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb" <<<"$contents"
grep -Fq "NPU-BUILD-PROVENANCE.txt" <<<"$contents"
grep -Fq "NPU-OVERLAY-NOTES.txt" <<<"$contents"
! grep -Eq '/boot/|librknnrt\.so|rknn_server' <<<"$contents"

dpkg-deb -e "$deb_path" "$work_dir/control"
bash -n "$work_dir/control/postinst"
bash -n "$work_dir/control/postrm"
grep -Fq 'depmod -a "6.1.194-legacy-rockchip64"' "$work_dir/control/postinst"
grep -Fq 'depmod -a "6.1.194-legacy-rockchip64"' "$work_dir/control/postrm"

dpkg-deb -x "$deb_path" "$work_dir/extracted"
overlay_dir="$work_dir/extracted/usr/lib/panther-x2-npu/overlays"
doc_dir="$work_dir/extracted/usr/share/doc/$package_name"
provenance_file="$doc_dir/NPU-BUILD-PROVENANCE.txt"
notes_file="$doc_dir/NPU-OVERLAY-NOTES.txt"

grep -Fqx '1. 00-rk3566-rknpu-base.dtbo' "$overlay_dir/OVERLAY-ORDER.txt"
grep -Fqx '2. 10-rk3566-rknpu-iommu.dtbo' "$overlay_dir/OVERLAY-ORDER.txt"
grep -Fqx '3. 20-rk3566-rknpu-opp.dtbo' "$overlay_dir/OVERLAY-ORDER.txt"
grep -Fq "RKNPU source commit: $npu_commit" "$provenance_file"
grep -Fq "System repository commit: $npu_system_repo_commit" "$provenance_file"
grep -Fq "Panther X2 Base Resource DTS SHA256: $npu_base_overlay_sha256" "$provenance_file"
grep -Fq "Panther X2 IOMMU DTS SHA256: $npu_iommu_overlay_sha256" "$provenance_file"
grep -Fq "Panther X2 OPP/Devfreq DTS SHA256: $npu_opp_overlay_sha256" "$provenance_file"
grep -Fq "Base DTB SHA256: $npu_base_dtb_sha256" "$provenance_file"
grep -Fq "Merged alternative DTB SHA256: $npu_validation_dtb_sha256" "$provenance_file"
[[ "$(sha256sum "$work_dir/extracted/usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb" | cut -d' ' -f1)" == "$npu_validation_dtb_sha256" ]]
grep -Fq 'Package installation does NOT apply overlays' "$notes_file"
grep -Fq 'Do not apply the three DTBOs on top of the merged DTB.' "$overlay_dir/OVERLAY-ORDER.txt"
grep -Fq 'Do not apply the three DTBOs on top of it.' "$notes_file"
grep -Fq '1000 MHz disabled' "$notes_file"
[[ "$(modinfo -F version "$work_dir/extracted/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu.ko")" == "0.9.8" ]]
[[ "$(sha256sum "$work_dir/extracted/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu.ko" | cut -d' ' -f1)" == "$(sha256sum "$module_source" | cut -d' ' -f1)" ]]
[[ "$(sha256sum "$overlay_dir/00-rk3566-rknpu-base.dtbo" | cut -d' ' -f1)" == "$(sha256sum "$npu_dts_dir/rk3566-rknpu-overlay.dtbo" | cut -d' ' -f1)" ]]
[[ "$(sha256sum "$overlay_dir/10-rk3566-rknpu-iommu.dtbo" | cut -d' ' -f1)" == "$(sha256sum "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dtbo" | cut -d' ' -f1)" ]]
[[ "$(sha256sum "$overlay_dir/20-rk3566-rknpu-opp.dtbo" | cut -d' ' -f1)" == "$(sha256sum "$npu_dts_dir/rk3566-rknpu-opp-overlay.dtbo" | cut -d' ' -f1)" ]]

echo "NPU package callback regression passed."
dpkg-deb -f "$deb_path" Package Version Architecture Depends
echo "Package SHA256: $(sha256sum "$deb_path" | cut -d' ' -f1)"
echo "Package content list:"
printf '%s\n' "$contents"
