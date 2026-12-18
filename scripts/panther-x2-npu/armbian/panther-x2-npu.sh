#!/usr/bin/env bash
# Panther X2 NPU package integration for the pinned Armbian build framework.
# This extension is enabled only when the dedicated NPU workflow explicitly requests NPU support.

readonly PANTHER_NPU_SOURCE_REPO="https://github.com/njosd/rknpu-module.git"
readonly PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"
readonly PANTHER_NPU_BASE_OVERLAY_PATH="dts/rk3566-rknpu-overlay.dts"
readonly PANTHER_NPU_BASE_OVERLAY_BLOB="5c5183de4ae88cb1e85d28485c31ad977d4fe9e2"
readonly PANTHER_NPU_IOMMU_OVERLAY_PATH="dts/rk3566-rknpu-iommu-overlay.dts"
readonly PANTHER_NPU_IOMMU_OVERLAY_BLOB="19d553813b6c10b4020373ef26d5d19b180f4dcf"
readonly PANTHER_NPU_OPP_OVERLAY_PATH="dts/rk3566-rknpu-opp-overlay.dts"
readonly PANTHER_NPU_OPP_OVERLAY_BLOB="94d53ff6e229d92257d06f64233d1b58a4567b5f"
readonly PANTHER_NPU_OVERLAY_ORDER="base-resource,iommu,opp-devfreq"
readonly PANTHER_NPU_PACKAGE_ID="panther-x2-npu"

function panther_x2_npu_package_name() {
  printf 'panther-x2-npu-%s-%s' "${BRANCH}" "${LINUXFAMILY}"
}

function panther_x2_npu_input_file() {
  local relative_path="$1"
  local path="${USERPATCHES_PATH}/panther-x2-npu/${relative_path}"
  [[ -s "$path" ]] || exit_with_error "Missing Panther X2 NPU build input: $path"
  printf '%s\n' "$path"
}

function artifact_kernel_version_parts__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0

  local extension_file build_script control_file framework_commit_file compiler_identity host_tools_identity
  extension_file="${USERPATCHES_PATH}/extensions/panther-x2-npu.sh"
  build_script="$(panther_x2_npu_input_file build-npu-package.sh)"
  control_file="$(panther_x2_npu_input_file control)"
  framework_commit_file="$(panther_x2_npu_input_file armbian-framework-commit)"

  [[ -s "$extension_file" ]] || exit_with_error "Panther X2 NPU extension copy is missing"
  [[ "${PANTHER_NPU_SOURCE_COMMIT}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Invalid pinned RKNPU source commit"
  [[ "${PANTHER_NPU_BASE_OVERLAY_BLOB}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Invalid pinned RKNPU Base Resource overlay blob identity"
  [[ "${PANTHER_NPU_IOMMU_OVERLAY_BLOB}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Invalid pinned RKNPU IOMMU overlay blob identity"
  [[ "${PANTHER_NPU_OPP_OVERLAY_BLOB}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Invalid pinned RKNPU OPP overlay blob identity"

  command -v make >/dev/null 2>&1 || exit_with_error "make is unavailable for NPU build identity"
  command -v cpp >/dev/null 2>&1 || exit_with_error "cpp is unavailable for NPU build identity"
  command -v dtc >/dev/null 2>&1 || exit_with_error "dtc is unavailable for NPU build identity"
  command -v fdtoverlay >/dev/null 2>&1 || exit_with_error "fdtoverlay is unavailable for NPU build identity"
  command -v fdtget >/dev/null 2>&1 || exit_with_error "fdtget is unavailable for NPU build identity"
  host_tools_identity="make:$(make --version | head -n 1);cpp:$(cpp --version | head -n 1);dtc:$(dtc --version | head -n 1);fdtoverlay:$(command -v fdtoverlay);fdtget:$(command -v fdtget)"

  if [[ "${KERNEL_COMPILER:-}" == "clang" ]]; then
    command -v clang >/dev/null 2>&1 || exit_with_error "Selected Armbian Clang toolchain is unavailable"
    compiler_identity="clang:$(clang --version | head -n 1)"
  else
    [[ -n "${KERNEL_COMPILER:-}" ]] || exit_with_error "KERNEL_COMPILER is unavailable for NPU artifact identity"
    command -v "${KERNEL_COMPILER}gcc" >/dev/null 2>&1 || exit_with_error "Selected Armbian GCC toolchain is unavailable: ${KERNEL_COMPILER}gcc"
    compiler_identity="gcc:${KERNEL_COMPILER}:$("${KERNEL_COMPILER}gcc" --version | head -n 1)"
  fi

  local input_digest
  input_digest="$(
    {
      printf '%s\n' "source_commit=${PANTHER_NPU_SOURCE_COMMIT}"
      printf '%s\n' "base_overlay_path=${PANTHER_NPU_BASE_OVERLAY_PATH}"
      printf '%s\n' "base_overlay_blob=${PANTHER_NPU_BASE_OVERLAY_BLOB}"
      printf '%s\n' "iommu_overlay_path=${PANTHER_NPU_IOMMU_OVERLAY_PATH}"
      printf '%s\n' "iommu_overlay_blob=${PANTHER_NPU_IOMMU_OVERLAY_BLOB}"
      printf '%s\n' "opp_overlay_path=${PANTHER_NPU_OPP_OVERLAY_PATH}"
      printf '%s\n' "opp_overlay_blob=${PANTHER_NPU_OPP_OVERLAY_BLOB}"
      printf '%s\n' "overlay_order=${PANTHER_NPU_OVERLAY_ORDER}"
      printf '%s\n' "arch=${ARCH}"
      printf '%s\n' "kernel_arch=${ARCHITECTURE}"
      printf '%s\n' "base_dtb=${BOOT_FDT_FILE}"
      printf '%s\n' "maintainer=${MAINTAINER}"
      printf '%s\n' "maintainer_mail=${MAINTAINERMAIL}"
      printf '%s\n' "compiler=${compiler_identity}"
      printf '%s\n' "host_tools=${host_tools_identity}"
      sha256sum "$extension_file" "$build_script" "$control_file" "$framework_commit_file" | cut -d' ' -f1
    } | sha256sum | cut -c1-16
  )"

  [[ "$input_digest" =~ ^[0-9a-f]{16}$ ]] || exit_with_error "Failed to calculate Panther X2 NPU artifact input digest"
  artifact_version_parts["N"]="$input_digest"
  artifact_version_part_order+=("0085-N")
  display_alert "Panther X2 NPU artifact identity" "N${input_digest}" "info"
}

function artifact_kernel_extra_packages__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0
  declare -g PANTHER_NPU_PACKAGE_NAME="$(panther_x2_npu_package_name)"
  artifact_map_packages+=(["${PANTHER_NPU_PACKAGE_ID}"]="${PANTHER_NPU_PACKAGE_NAME}")
}

function panther_x2_npu_verify_kernel_config() {
  local config="${kernel_work_dir}/.config"
  local auto_conf="${kernel_work_dir}/include/config/auto.conf"
  local autoconf_h="${kernel_work_dir}/include/generated/autoconf.h"
  local item symbol value macro
  local required=(
    "IOMMU_SUPPORT=y"
    "OF_IOMMU=y"
    "IOMMU_DMA=y"
    "ROCKCHIP_IOMMU=y"
    "PM_GENERIC_DOMAINS_OF=y"
    "PM_OPP=y"
    "PM_DEVFREQ=y"
    "DMA_SHARED_BUFFER=y"
    "DRM_GEM_SHMEM_HELPER=m"
  )

  [[ -s "$config" ]] || exit_with_error "Final kernel .config is missing"
  [[ -s "$auto_conf" ]] || exit_with_error "Final Kbuild include/config/auto.conf is missing"
  [[ -s "$autoconf_h" ]] || exit_with_error "Final Kbuild include/generated/autoconf.h is missing"
  [[ -s "${kernel_work_dir}/Module.symvers" ]] || exit_with_error "Final kernel Module.symvers is missing"

  for item in "${required[@]}"; do
    symbol="${item%%=*}"
    value="${item#*=}"
    grep -Fxq "CONFIG_${symbol}=${value}" "$config" || exit_with_error "Final .config does not satisfy CONFIG_${symbol}=${value}"
    grep -Fxq "CONFIG_${symbol}=${value}" "$auto_conf" || exit_with_error "Kbuild auto.conf does not satisfy CONFIG_${symbol}=${value}"
    if [[ "$value" == "m" ]]; then
      macro="#define CONFIG_${symbol}_MODULE 1"
    else
      macro="#define CONFIG_${symbol} 1"
    fi
    grep -Fxq "$macro" "$autoconf_h" || exit_with_error "Generated autoconf.h does not satisfy CONFIG_${symbol}=${value}"
  done

  declare -g PANTHER_NPU_CONFIG_SHA256="$(sha256sum "$config" | cut -d' ' -f1)"
  declare -g PANTHER_NPU_AUTO_CONF_SHA256="$(sha256sum "$auto_conf" | cut -d' ' -f1)"
  declare -g PANTHER_NPU_AUTOCONF_H_SHA256="$(sha256sum "$autoconf_h" | cut -d' ' -f1)"
  declare -g PANTHER_NPU_SYMVERS_SHA256="$(sha256sum "${kernel_work_dir}/Module.symvers" | cut -d' ' -f1)"
}

function pre_package_kernel_headers__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0
  [[ "${KERNEL_HAS_WORKING_HEADERS:-no}" == "yes" ]] || exit_with_error "NPU module packaging requires Armbian working kernel headers"
  [[ -n "${kernel_work_dir:-}" && -d "${kernel_work_dir}" ]] || exit_with_error "Same-build kernel_work_dir is unavailable"
  panther_x2_npu_verify_kernel_config
  [[ -n "${ARCHITECTURE:-}" && -n "${KERNEL_COMPILER:-}" ]] || exit_with_error "Armbian kernel architecture/toolchain identity is incomplete"

  local build_script
  build_script="$(panther_x2_npu_input_file build-npu-package.sh)"
  # shellcheck disable=SC1090
  source "$build_script"
  panther_x2_npu_build_and_package
}


# Stage the exact same-build NPU package into the target rootfs. The package is
# deliberately not installed and no NPU overlay is enabled: first boot remains
# on the known-safe base DTB. The user can inspect/install the local package
# after boot, then explicitly opt in to the reviewed NPU DT configuration.
function post_post_debootstrap_tweaks__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0

  [[ -n "${SDCARD:-}" && -d "${SDCARD}" ]] || exit_with_error "Panther X2 NPU staging hook cannot locate the target rootfs"
  [[ -n "${DEB_STORAGE:-}" && -d "${DEB_STORAGE}" ]] || exit_with_error "Armbian reversioned Debian package storage is unavailable during NPU rootfs staging"
  [[ -v artifact_map_debs_reversioned["${PANTHER_NPU_PACKAGE_ID}"] ]] || exit_with_error "Armbian has no reversioned artifact path for the Panther X2 NPU package"
  [[ -v artifact_map_packages["${PANTHER_NPU_PACKAGE_ID}"] ]] || exit_with_error "Armbian has no package name for the Panther X2 NPU artifact"

  local relative_deb_path="${artifact_map_debs_reversioned[${PANTHER_NPU_PACKAGE_ID}]}"
  local expected_package="${artifact_map_packages[${PANTHER_NPU_PACKAGE_ID}]}"
  local source_deb="${DEB_STORAGE}/${relative_deb_path}"
  local stage_dir="${SDCARD}/root/panther-x2-npu"
  local runtime_helper="${USERPATCHES_PATH}/panther-x2-npu/acquire-rknn-runtime.sh"
  local smoke_source="${USERPATCHES_PATH}/panther-x2-npu/rknn-api-smoke-test.c"
  local smoke_build="${USERPATCHES_PATH}/panther-x2-npu/build-rknn-smoke-test.sh"
  local smoke_run="${USERPATCHES_PATH}/panther-x2-npu/run-rknn-smoke-test.sh"
  local model_prepare="${USERPATCHES_PATH}/panther-x2-npu/prepare-mobilenetv2-int8.sh"
  local model_convert="${USERPATCHES_PATH}/panther-x2-npu/convert-mobilenetv2-int8.py"
  local package_name package_version package_arch image_version

  [[ -s "${source_deb}" ]] || exit_with_error "Same-build NPU Debian package is missing from Armbian reversioned storage: ${source_deb}"
  [[ -s "${runtime_helper}" ]] || exit_with_error "Pinned RKNN Runtime acquisition helper is missing: ${runtime_helper}"
  [[ -s "${smoke_source}" && -s "${smoke_build}" && -s "${smoke_run}" ]] || exit_with_error "RKNN C API smoke-test assets are incomplete"
  [[ -s "${model_prepare}" && -s "${model_convert}" ]] || exit_with_error "Pinned MobileNetV2 model preparation assets are incomplete"
  command -v dpkg-deb >/dev/null 2>&1 || exit_with_error "dpkg-deb is required to validate the staged NPU package"

  package_name="$(dpkg-deb -f "${source_deb}" Package)"
  package_version="$(dpkg-deb -f "${source_deb}" Version)"
  package_arch="$(dpkg-deb -f "${source_deb}" Architecture)"
  [[ "${package_name}" == "${expected_package}" ]] || exit_with_error "NPU package name mismatch: expected ${expected_package}, got ${package_name}"
  [[ "${package_arch}" == "arm64" ]] || exit_with_error "NPU package architecture must be arm64, got ${package_arch}"

  [[ -v artifact_map_packages[linux-image] ]] || exit_with_error "Armbian linux-image artifact package mapping is unavailable"
  [[ -v artifact_map_debs_reversioned[linux-image] ]] || exit_with_error "Armbian reversioned linux-image artifact path is unavailable"
  image_version="$(dpkg-deb -f "${DEB_STORAGE}/${artifact_map_debs_reversioned[linux-image]}" Version)"
  [[ "${package_version}" == "${image_version}" ]] || exit_with_error "NPU package version ${package_version} does not match same-build kernel image package ${image_version}"

  install -d -m 0700 "${stage_dir}"
  install -m 0644 "${source_deb}" "${stage_dir}/${package_name}_${package_version}_${package_arch}.deb"
  install -m 0755 "${runtime_helper}" "${stage_dir}/acquire-rknn-runtime.sh"
  install -m 0644 "${smoke_source}" "${stage_dir}/rknn-api-smoke-test.c"
  install -m 0755 "${smoke_build}" "${stage_dir}/build-rknn-smoke-test.sh"
  install -m 0755 "${smoke_run}" "${stage_dir}/run-rknn-smoke-test.sh"
  install -m 0755 "${model_prepare}" "${stage_dir}/prepare-mobilenetv2-int8.sh"
  install -m 0644 "${model_convert}" "${stage_dir}/convert-mobilenetv2-int8.py"
  (
    cd "${stage_dir}"
    sha256sum "${package_name}_${package_version}_${package_arch}.deb" > SHA256SUMS
  )
  cat > "${stage_dir}/README.txt" <<EOF
Panther X2 NPU package staged from the same Armbian 6.1.195 kernel artifact build.

Package: ${package_name}
Version: ${package_version}
Architecture: ${package_arch}

This package is staged for inspection and manual installation. It is NOT
installed automatically. The base image keeps the default Panther X2 DTB and
does not enable NPU overlays. Review the package provenance and NPU overlay
notes before installing the package or changing the boot configuration.

Verify:
  cd /root/panther-x2-npu
  sha256sum -c SHA256SUMS

Install only after review:
  sudo apt install ./${package_name}_${package_version}_${package_arch}.deb

The proprietary RKNN Runtime is NOT included. After reading and accepting the
upstream license, acquire it on this device with:
  sudo bash /root/panther-x2-npu/acquire-rknn-runtime.sh install
Check or remove this helper-managed Runtime with the same script's status or
uninstall command. No network access occurs until the license is accepted.

Build and run the C API smoke test (requires a compatible RKNN model file):
  bash ./build-rknn-smoke-test.sh
  bash ./run-rknn-smoke-test.sh /path/to/model.rknn

The smoke test uses deterministic synthetic UINT8 input; it verifies model
initialization, input submission, NPU execution and output retrieval, not
classification accuracy or production workload performance.

Model preparation is performed on a separate Linux x86_64 machine with
RKNN Toolkit2 2.5.0 already installed and licensed. Copy both
prepare-mobilenetv2-int8.sh and convert-mobilenetv2-int8.py to that host in
the same directory, then run:
  bash ./prepare-mobilenetv2-int8.sh
Copy the generated .rknn model to this Panther X2, then run the smoke test.
The included calibration images are synthetic and smoke-test-only; they are
not suitable for accuracy benchmarking or production model qualification.
EOF
  chmod 0644 "${stage_dir}/README.txt"

  display_alert "Panther X2 NPU package staged in image" "${package_name} ${package_version} (not installed)" "info"
}
