#!/usr/bin/env bash
# Build and package the RKNPU module and DT overlay against this exact Armbian kernel.

function panther_x2_npu_build_and_package() {
  local npu_source_dir="${SRC}/cache/sources/panther-x2-rknpu-module"
  local npu_repo="${PANTHER_NPU_SOURCE_REPO:?NPU source repository is not configured}"
  local npu_commit="${PANTHER_NPU_SOURCE_COMMIT:?NPU source commit is not configured}"
  local npu_overlay_path="${PANTHER_NPU_OVERLAY_PATH:?NPU overlay path is not configured}"
  local npu_overlay_blob="${PANTHER_NPU_OVERLAY_BLOB:?NPU overlay blob identity is not configured}"
  local npu_control_template="${USERPATCHES_PATH}/panther-x2-npu/control"
  local npu_previous_pwd="$PWD"
  local npu_make_args=()
  local npu_make_env=()

  [[ -d "${SRC}/cache/sources" ]] || exit_with_error "Armbian source cache directory is missing"
  [[ -s "$npu_control_template" ]] || exit_with_error "Panther X2 NPU Debian control template is missing"
  command -v git >/dev/null 2>&1 || exit_with_error "git is required to obtain the pinned RKNPU source"
  command -v make >/dev/null 2>&1 || exit_with_error "make is required to build the RKNPU module"
  command -v cpp >/dev/null 2>&1 || exit_with_error "cpp is required to preprocess the NPU DT overlay"
  command -v dtc >/dev/null 2>&1 || exit_with_error "dtc is required to compile the NPU DT overlay"
  command -v fdtoverlay >/dev/null 2>&1 || exit_with_error "fdtoverlay is required to validate the NPU overlay against the selected Panther X2 DTB"
  command -v modinfo >/dev/null 2>&1 || exit_with_error "modinfo is required to verify the built module vermagic"

  if [[ ! -d "${npu_source_dir}/.git" ]]; then
    mkdir -p "$npu_source_dir"
    git -C "$npu_source_dir" init
    git -C "$npu_source_dir" remote add origin "$npu_repo"
  else
    git -C "$npu_source_dir" remote set-url origin "$npu_repo"
  fi
  git -C "$npu_source_dir" fetch --depth=1 origin "$npu_commit"
  git -C "$npu_source_dir" checkout --detach FETCH_HEAD
  [[ "$(git -C "$npu_source_dir" rev-parse HEAD)" == "$npu_commit" ]] || exit_with_error "RKNPU source checkout does not match the pinned commit"
  [[ "$(git -C "$npu_source_dir" rev-parse "${npu_commit}:${npu_overlay_path}")" == "$npu_overlay_blob" ]] || exit_with_error "RKNPU overlay DTS blob identity mismatch"

  npu_make_args+=("ARCH=${ARCHITECTURE}" "KDIR=${kernel_work_dir}")
  if [[ "${KERNEL_COMPILER}" == "clang" ]]; then
    npu_make_env+=("CC=clang" "LLVM=1")
    npu_make_args+=("CROSS_COMPILE=")
  else
    npu_make_args+=("CROSS_COMPILE=${KERNEL_COMPILER}")
  fi

  display_alert "Cleaning previous Panther X2 RKNPU build outputs" "$npu_source_dir" "info"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" clean

  display_alert "Building Panther X2 RKNPU module" "same kernel tree: ${kernel_work_dir}" "info"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" dtbo

  [[ -s "${npu_source_dir}/rknpu.ko" ]] || exit_with_error "RKNPU module build did not produce rknpu.ko"
  [[ -s "${npu_source_dir}/dts/rk3566-rknpu.dtbo" ]] || exit_with_error "RKNPU overlay build did not produce rk3566-rknpu.dtbo"

  # Validate overlay fixups against the exact DTB selected for this build.
  # The merged file is temporary validation output only; the package still
  # ships the standalone overlay and never changes the base DTB or boot config.
  local npu_base_dtb="${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]}/${BOOT_FDT_FILE}"
  local npu_overlay_validation_output="${npu_source_dir}/.panther-x2-overlay-validation.dtb"
  [[ -n "${BOOT_FDT_FILE:-}" && -s "$npu_base_dtb" ]] || exit_with_error "Selected Panther X2 base DTB is unavailable for overlay validation: $npu_base_dtb"
  rm -f "$npu_overlay_validation_output"
  fdtoverlay -i "$npu_base_dtb" -o "$npu_overlay_validation_output" "${npu_source_dir}/dts/rk3566-rknpu.dtbo"
  [[ -s "$npu_overlay_validation_output" ]] || exit_with_error "NPU overlay validation did not produce a merged DTB"
  rm -f "$npu_overlay_validation_output"
  display_alert "Panther X2 NPU overlay validation" "overlay applies to ${BOOT_FDT_FILE}" "info"

  local npu_expected_release npu_actual_vermagic npu_toolchain_version npu_host_tools_version
  npu_expected_release="$(make -s -C "${kernel_work_dir}" ARCH="${ARCHITECTURE}" LOCALVERSION="-${BRANCH}-${LINUXFAMILY}" kernelrelease)"
  [[ -n "$npu_expected_release" && "$npu_expected_release" == "${kernel_version_family}" ]] || {
    exit_with_error "Armbian package/kernel release mismatch: package expects ${kernel_version_family}; kernel tree reports ${npu_expected_release}"
  }
  npu_actual_vermagic="$(modinfo -F vermagic "${npu_source_dir}/rknpu.ko")"
  [[ "${npu_actual_vermagic%% *}" == "$npu_expected_release" ]] || {
    exit_with_error "RKNPU module vermagic mismatch: expected ${npu_expected_release}; got ${npu_actual_vermagic}"
  }

  if [[ "${KERNEL_COMPILER}" == "clang" ]]; then
    npu_toolchain_version="$(clang --version | head -n 1)"
  else
    npu_toolchain_version="$("${KERNEL_COMPILER}gcc" --version | head -n 1)"
  fi
  npu_host_tools_version="make:$(make --version | head -n 1);cpp:$(cpp --version | head -n 1);dtc:$(dtc --version | head -n 1)"
  display_alert "Panther X2 RKNPU toolchain" "$npu_toolchain_version" "info"

  create_kernel_deb "${PANTHER_NPU_PACKAGE_NAME}" "${SRC}/cache/sources" panther_x2_npu_package_callback "${PANTHER_NPU_PACKAGE_ID}"
  cd "$npu_previous_pwd" || exit_with_error "Unable to restore working directory after NPU package creation"
}

function panther_x2_npu_package_callback() {
  local npu_package_name="${package_name}"
  local npu_module_source="${SRC}/cache/sources/panther-x2-rknpu-module/rknpu.ko"
  local npu_overlay_source="${SRC}/cache/sources/panther-x2-rknpu-module/dts/rk3566-rknpu.dtbo"
  local npu_module_dir="${package_directory}/lib/modules/${kernel_version_family}/updates"
  local npu_overlay_dir="${package_directory}/usr/lib/panther-x2-npu"
  local npu_doc_dir="${package_directory}/usr/share/doc/${npu_package_name}"
  local npu_control_output="${package_DEBIAN_dir}/control"
  local npu_config_sha256 npu_symvers_sha256 npu_framework_commit

  [[ -s "$npu_module_source" && -s "$npu_overlay_source" ]] || exit_with_error "NPU package inputs disappeared before Debian packaging"
  [[ -s "${kernel_work_dir}/.config" && -s "${kernel_work_dir}/Module.symvers" ]] || exit_with_error "Same-build kernel ABI inputs are missing during package callback"
  [[ "${PANTHER_KERNEL_COMMIT:-}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Panther kernel source commit is unavailable for NPU provenance"

  npu_config_sha256="$(sha256sum "${kernel_work_dir}/.config" | cut -d' ' -f1)"
  npu_symvers_sha256="$(sha256sum "${kernel_work_dir}/Module.symvers" | cut -d' ' -f1)"
  npu_framework_commit="$(git -C "$SRC" rev-parse HEAD)"

  install -d -m 0755 "$npu_module_dir" "$npu_overlay_dir" "$npu_doc_dir"
  install -m 0644 "$npu_module_source" "${npu_module_dir}/rknpu.ko"
  install -m 0644 "$npu_overlay_source" "${npu_overlay_dir}/rk3566-rknpu.dtbo"

  cat > "${npu_doc_dir}/NPU-BUILD-PROVENANCE.txt" <<EOF
Armbian framework commit: ${npu_framework_commit}
Kernel source commit: ${PANTHER_KERNEL_COMMIT}
Kernel release: ${npu_expected_release}
Kernel architecture: ${ARCHITECTURE}
Kernel compiler: ${KERNEL_COMPILER}
Kernel compiler version: ${npu_toolchain_version}
Host build tools: ${npu_host_tools_version}
Kernel .config SHA256: ${npu_config_sha256}
Kernel Module.symvers SHA256: ${npu_symvers_sha256}
RKNPU source repository: ${npu_repo}
RKNPU source commit: ${npu_commit}
RKNPU overlay DTS path: ${npu_overlay_path}
RKNPU overlay DTS blob SHA1: ${npu_overlay_blob}
Module vermagic: ${npu_actual_vermagic}
EOF

  cat > "${npu_doc_dir}/NPU-OVERLAY-NOTES.txt" <<EOF
The DT overlay is installed as a standalone file only.
It is NOT applied to the base DTB and is NOT enabled by package installation.
Manual application requires a separate review and explicit user action.

The overlay's OPP voltages are conservative RK356x BSP reference candidates,
not Panther X2 silicon-bin measurements or validated operating points:
200/297/400/600 MHz: 850 mV
700 MHz: 875 mV
800 MHz: 925 mV
900 MHz: 975 mV
1000 MHz: disabled

Panther X2 NPU voltage margin, silicon binning/eFuse calibration, and runtime
stability have not been verified. Do not treat these candidates as validated
production settings.

BL31/SCMI PVTPLL set_rate values are a separate firmware mechanism and are
not represented by opp-microvolt/opp-level properties or delivered by this
package. The current driver path uses standard OPP v2; PVTM/NVMEM binning
helpers are not included in this package.
EOF

  sed \
    -e "s|@PACKAGE_NAME@|${npu_package_name}|g" \
    -e "s|@VERSION@|${artifact_version}|g" \
    -e "s|@ARCH@|${ARCH}|g" \
    -e "s|@MAINTAINER@|${MAINTAINER}|g" \
    -e "s|@MAINTAINER_MAIL@|${MAINTAINERMAIL}|g" \
    -e "s|@KERNEL_VERSION_FAMILY@|${kernel_version_family}|g" \
    -e "s|@IMAGE_PACKAGE@|linux-image-${BRANCH}-${LINUXFAMILY}|g" \
    "$USERPATCHES_PATH/panther-x2-npu/control" > "$npu_control_output"

  cat > "${package_DEBIAN_dir}/postinst" <<EOF
#!/bin/sh
set -e
if command -v depmod >/dev/null 2>&1; then
  depmod -a "${kernel_version_family}"
fi
exit 0
EOF
  chmod 0755 "${package_DEBIAN_dir}/postinst"

  cat > "${package_DEBIAN_dir}/postrm" <<EOF
#!/bin/sh
set -e
if command -v depmod >/dev/null 2>&1; then
  depmod -a "${kernel_version_family}"
fi
exit 0
EOF
  chmod 0755 "${package_DEBIAN_dir}/postrm"
}
