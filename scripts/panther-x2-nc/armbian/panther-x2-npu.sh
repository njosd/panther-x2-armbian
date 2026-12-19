#!/usr/bin/env bash
# Panther X2 NPU package integration for the pinned Armbian build framework.
# This extension is enabled only when the NC workflow explicitly requests NPU support.

readonly PANTHER_NPU_SOURCE_REPO="https://github.com/njosd/rknpu-module.git"
readonly PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"
readonly PANTHER_NPU_BASE_OVERLAY_SHA256="e8da211c6db335aff3294da96120ae17fb70e69755399e3df2cd7c40e8ef1418"
readonly PANTHER_NPU_IOMMU_OVERLAY_SHA256="ba66453d0eb5c5ded6b2f452bf718a3b07cd80787312041d3796b45c722643ee"
readonly PANTHER_NPU_OPP_OVERLAY_SHA256="253c5b9b33622e82a903b08ed25a5df45bae9b2f6d9fb12879d842c494f05f5d"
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

# The framework checkout's commit is pinned by the outer workflow and staged
# as an immutable input. Armbian may copy source trees into containers without
# preserving .git, so never derive this identity from $SRC at extension runtime.
function panther_x2_npu_read_framework_commit() {
  local identity_file="${USERPATCHES_PATH}/panther-x2-npu/armbian-framework-commit.txt"
  local commit
  [[ -s "$identity_file" ]] || {
    exit_with_error "Pinned Armbian framework identity file is missing: $identity_file"
    return 1
  }
  IFS= read -r commit < "$identity_file" || {
    exit_with_error "Unable to read pinned Armbian framework identity"
    return 1
  }
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || {
    exit_with_error "Pinned Armbian framework identity is invalid"
    return 1
  }
  printf '%s\n' "$commit"
}

# Hash file content only. sha256sum's default filename field is location-dependent
# and must not leak absolute Runner paths into the cross-Runner Artifact identity.
function panther_x2_npu_file_sha256() {
  local path="$1"
  [[ -s "$path" ]] || exit_with_error "Cannot hash missing Panther X2 NPU input: $path"
  sha256sum < "$path" | awk '{print $1}'
}

# Persist the manifest and its digest through same-directory atomic renames.
# A process interruption between the two renames leaves a detectable mismatch;
# package callbacks always verify the pair before using the identity.
function panther_x2_npu_persist_input_identity() {
  local source_manifest="$1"
  local input_digest="$2"
  local identity_dir="$3"
  local manifest_tmp digest_tmp actual_digest
  [[ -s "$source_manifest" ]] || { exit_with_error "Cannot persist an empty Panther X2 NPU identity manifest"; return 1; }
  [[ "$input_digest" =~ ^[0-9a-f]{64}$ ]] || { exit_with_error "Cannot persist an invalid Panther X2 NPU identity digest"; return 1; }
  actual_digest="$(sha256sum < "$source_manifest" | awk '{print $1}')" || {
    exit_with_error "Unable to hash Panther X2 NPU identity manifest before persistence"
    return 1
  }
  [[ "$actual_digest" == "$input_digest" ]] || {
    exit_with_error "Panther X2 NPU identity digest does not match the candidate manifest"
    return 1
  }
  mkdir -p "$identity_dir" || { exit_with_error "Unable to create Panther X2 NPU identity directory"; return 1; }
  manifest_tmp="$(mktemp "${identity_dir}/.input-identity-manifest.XXXXXX")" || {
    exit_with_error "Unable to create temporary Panther X2 NPU manifest"
    return 1
  }
  digest_tmp="$(mktemp "${identity_dir}/.input-identity.sha256.XXXXXX")" || {
    rm -f "$manifest_tmp"
    exit_with_error "Unable to create temporary Panther X2 NPU digest"
    return 1
  }
  if ! cat "$source_manifest" > "$manifest_tmp" || ! printf '%s\n' "$input_digest" > "$digest_tmp"; then
    rm -f "$manifest_tmp" "$digest_tmp"
    exit_with_error "Unable to stage Panther X2 NPU identity pair"
    return 1
  fi
  chmod 0644 "$manifest_tmp" "$digest_tmp" || {
    rm -f "$manifest_tmp" "$digest_tmp"
    exit_with_error "Unable to set Panther X2 NPU identity file permissions"
    return 1
  }
  if ! mv -f "$manifest_tmp" "${identity_dir}/input-identity-manifest.txt"; then
    rm -f "$manifest_tmp" "$digest_tmp"
    exit_with_error "Unable to atomically replace Panther X2 NPU identity manifest"
    return 1
  fi
  if ! mv -f "$digest_tmp" "${identity_dir}/input-identity.sha256"; then
    rm -f "$digest_tmp"
    exit_with_error "Unable to atomically replace Panther X2 NPU identity digest"
    return 1
  fi
}

function artifact_kernel_version_parts__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0

  local extension_file build_script control_file compiler_identity framework_commit host_tools_identity
  local kernel_source_commit kernel_patch_identity kernel_config_identity
  local kernel_patch_files_sha256 kernel_config_file kernel_config_file_sha256 kernel_config_modification_identity
  local kernel_dts_choice extension_sha256 build_script_sha256 control_sha256 input_identity_manifest
  local system_repo_commit base_dts_file iommu_dts_file opp_dts_file
  local base_dts_sha256 iommu_dts_sha256 opp_dts_sha256
  extension_file="${USERPATCHES_PATH}/extensions/panther-x2-npu.sh"
  build_script="$(panther_x2_npu_input_file build-npu-package.sh)"
  control_file="$(panther_x2_npu_input_file control)"

  [[ -s "$extension_file" ]] || exit_with_error "Panther X2 NPU extension copy is missing"
  [[ "${PANTHER_NPU_SOURCE_COMMIT}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Invalid pinned RKNPU source commit"
  [[ "${PANTHER_NPU_BASE_OVERLAY_SHA256}" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Invalid Panther X2 Base Resource DTS SHA256"
  [[ "${PANTHER_NPU_IOMMU_OVERLAY_SHA256}" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Invalid Panther X2 IOMMU DTS SHA256"
  [[ "${PANTHER_NPU_OPP_OVERLAY_SHA256}" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Invalid Panther X2 OPP DTS SHA256"
  framework_commit="$(panther_x2_npu_read_framework_commit)" || return 1
  local system_repo_commit_file="${USERPATCHES_PATH}/panther-x2-npu/system-repo-commit.txt"
  [[ -s "$system_repo_commit_file" ]] || exit_with_error "Pinned system repository commit identity is missing"
  IFS= read -r system_repo_commit < "$system_repo_commit_file"
  [[ "$system_repo_commit" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Pinned system repository commit identity is invalid"
  base_dts_file="$(panther_x2_npu_input_file dts/rk3566-rknpu-overlay.dts)"
  iommu_dts_file="$(panther_x2_npu_input_file dts/rk3566-rknpu-iommu-overlay.dts)"
  opp_dts_file="$(panther_x2_npu_input_file dts/rk3566-rknpu-opp-overlay.dts)"
  base_dts_sha256="$(panther_x2_npu_file_sha256 "$base_dts_file")"
  iommu_dts_sha256="$(panther_x2_npu_file_sha256 "$iommu_dts_file")"
  opp_dts_sha256="$(panther_x2_npu_file_sha256 "$opp_dts_file")"
  [[ "$base_dts_sha256" == "$PANTHER_NPU_BASE_OVERLAY_SHA256" ]] || exit_with_error "Staged Panther X2 Base Resource DTS SHA256 mismatch"
  [[ "$iommu_dts_sha256" == "$PANTHER_NPU_IOMMU_OVERLAY_SHA256" ]] || exit_with_error "Staged Panther X2 IOMMU DTS SHA256 mismatch"
  [[ "$opp_dts_sha256" == "$PANTHER_NPU_OPP_OVERLAY_SHA256" ]] || exit_with_error "Staged Panther X2 OPP DTS SHA256 mismatch"

  command -v make >/dev/null 2>&1 || exit_with_error "make is unavailable for NPU build identity"
  command -v cpp >/dev/null 2>&1 || exit_with_error "cpp is unavailable for NPU build identity"
  command -v dtc >/dev/null 2>&1 || exit_with_error "dtc is unavailable for NPU build identity"
  command -v fdtoverlay >/dev/null 2>&1 || exit_with_error "fdtoverlay is unavailable for NPU build identity"
  command -v fdtget >/dev/null 2>&1 || exit_with_error "fdtget is unavailable for NPU build identity"
  command -v git >/dev/null 2>&1 || exit_with_error "git is unavailable for NPU build identity"
  command -v modinfo >/dev/null 2>&1 || exit_with_error "modinfo is unavailable for NPU build identity"
  command -v ld >/dev/null 2>&1 || exit_with_error "ld is unavailable for NPU build identity"
  command -v ar >/dev/null 2>&1 || exit_with_error "ar is unavailable for NPU build identity"
  host_tools_identity="git:$(git --version | head -n 1)@$(command -v git);make:$(make --version | head -n 1)@$(command -v make);cpp:$(cpp --version | head -n 1)@$(command -v cpp);dtc:$(dtc --version 2>&1 | head -n 1)@$(command -v dtc);fdtoverlay:$(fdtoverlay --version 2>&1 | head -n 1)@$(command -v fdtoverlay);fdtget:$(fdtget --version 2>&1 | head -n 1)@$(command -v fdtget);modinfo:$(modinfo --version 2>&1 | head -n 1)@$(command -v modinfo);ld:$(ld --version | head -n 1)@$(command -v ld);ar:$(ar --version | head -n 1)@$(command -v ar)"
  kernel_source_commit="${KERNEL_GIT_SHA1:-${PANTHER_KERNEL_COMMIT:-unknown}}"
  kernel_patch_identity="${KERNELPATCHDIR:-unknown}"
  kernel_config_identity="${LINUXCONFIG:-unknown}"
  [[ "$kernel_source_commit" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Kernel source commit is unavailable for NPU artifact identity"
  [[ "$kernel_patch_identity" != "unknown" && "$kernel_config_identity" != "unknown" ]] || exit_with_error "Kernel patch/config identity is incomplete for NPU artifact identity"

  [[ "${KERNEL_CONFIGURE:-no}" != "yes" ]] || exit_with_error "NPU Artifact caching is disabled when KERNEL_CONFIGURE=yes because the effective kernel config is interactive"
  [[ "${CREATE_PATCHES:-no}" != "yes" ]] || exit_with_error "NPU Artifact caching is disabled while CREATE_PATCHES=yes because the kernel patch set is being generated"

  kernel_config_file="${kernel_config_source_filename:-}"
  [[ -s "$kernel_config_file" ]] || exit_with_error "Armbian's selected Kernel config source is unavailable for NPU artifact identity"
  kernel_config_file_sha256="$(sha256sum "$kernel_config_file" | awk '{print $1}')"
  kernel_patch_files_sha256="$(
    for patch_dir in ${KERNELPATCHDIR}; do
      printf '%s\n' "kernel_patch_dir=${patch_dir}"
      for patch_root in "$SRC/patch/kernel/${patch_dir}" "$USERPATCHES_PATH/kernel/${patch_dir}"; do
        if [[ -d "$patch_root" ]]; then
          (cd "$patch_root" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum)
        else
          printf '%s\n' "missing_patch_root=${patch_root##*/}"
        fi
      done
    done | sha256sum | awk '{print $1}'
  )"
  kernel_config_modification_identity="$(
    printf '%s\n' "${kernel_config_modifying_hashes_reduced[@]:-}" | sha256sum | awk '{print $1}'
  )"
  [[ "$kernel_patch_files_sha256" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Failed to hash the complete Kernel patch file set"
  [[ "$kernel_config_file_sha256" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Failed to hash the selected Kernel config file"
  [[ "$kernel_config_modification_identity" =~ ^[0-9a-f]{64}$ ]] || exit_with_error "Failed to hash Kernel config modification inputs"

  if [[ "${KERNEL_COMPILER:-}" == "clang" ]]; then
    command -v clang >/dev/null 2>&1 || exit_with_error "Selected Armbian Clang toolchain is unavailable"
    compiler_identity="clang:$(clang --version | head -n 1)@$(command -v clang)"
    if command -v ld.lld >/dev/null 2>&1; then compiler_identity+=";ld.lld:$(ld.lld --version 2>&1 | head -n 1)"; fi
    if command -v llvm-ar >/dev/null 2>&1; then compiler_identity+=";llvm-ar:$(llvm-ar --version 2>&1 | head -n 1)"; fi
  else
    [[ -n "${KERNEL_COMPILER:-}" ]] || exit_with_error "KERNEL_COMPILER is unavailable for NPU artifact identity"
    command -v "${KERNEL_COMPILER}gcc" >/dev/null 2>&1 || exit_with_error "Selected Armbian GCC toolchain is unavailable: ${KERNEL_COMPILER}gcc"
    command -v "${KERNEL_COMPILER}ld" >/dev/null 2>&1 || exit_with_error "Selected Armbian cross-linker is unavailable: ${KERNEL_COMPILER}ld"
    command -v "${KERNEL_COMPILER}ar" >/dev/null 2>&1 || exit_with_error "Selected Armbian archiver is unavailable: ${KERNEL_COMPILER}ar"
    compiler_identity="gcc:${KERNEL_COMPILER}:$("${KERNEL_COMPILER}gcc" --version | head -n 1)@$(command -v "${KERNEL_COMPILER}gcc");ld:$("${KERNEL_COMPILER}ld" --version | head -n 1)@$(command -v "${KERNEL_COMPILER}ld");ar:$("${KERNEL_COMPILER}ar" --version | head -n 1)@$(command -v "${KERNEL_COMPILER}ar")"
  fi

  extension_sha256="$(panther_x2_npu_file_sha256 "$extension_file")"
  build_script_sha256="$(panther_x2_npu_file_sha256 "$build_script")"
  control_sha256="$(panther_x2_npu_file_sha256 "$control_file")"
  kernel_dts_choice="${PANTHER_DTS_CHOICE:-}"
  if [[ -z "$kernel_dts_choice" ]]; then
    kernel_dts_choice="kernel_default"
    for patch_dir in ${KERNELPATCHDIR}; do
      if [[ -s "$USERPATCHES_PATH/kernel/${patch_dir}/0001-panther-x2-dts-a-version.patch" ]]; then
        kernel_dts_choice="a_version"
        break
      fi
    done
  fi
  [[ "$kernel_dts_choice" == "kernel_default" || "$kernel_dts_choice" == "a_version" ]] || exit_with_error "Unknown Panther X2 DTS choice in NPU Artifact identity: $kernel_dts_choice"
  local input_identity_dir input_identity_manifest_tmp input_digest
  input_identity_dir="${USERPATCHES_PATH}/panther-x2-npu"
  input_identity_manifest="${input_identity_dir}/input-identity-manifest.txt"
  mkdir -p "$input_identity_dir"
  input_identity_manifest_tmp="$(mktemp "${input_identity_dir}/.input-identity-manifest.XXXXXX")" ||
    { exit_with_error "Unable to create temporary Panther X2 NPU identity manifest"; return 1; }
  cat > "$input_identity_manifest_tmp" <<EOF
Armbian framework commit: ${framework_commit}
NPU extension content SHA256: ${extension_sha256}
NPU package builder content SHA256: ${build_script_sha256}
NPU Debian control content SHA256: ${control_sha256}
RKNPU source repository: ${PANTHER_NPU_SOURCE_REPO}
RKNPU source commit: ${PANTHER_NPU_SOURCE_COMMIT}
System repository commit: ${system_repo_commit}
Panther X2 Base Resource DTS SHA256: ${base_dts_sha256}
Panther X2 IOMMU DTS SHA256: ${iommu_dts_sha256}
Panther X2 OPP/Devfreq DTS SHA256: ${opp_dts_sha256}
RKNPU overlay order: ${PANTHER_NPU_OVERLAY_ORDER}
Architecture: ${ARCH}
Kernel architecture: ${ARCHITECTURE}
Kernel source commit: ${kernel_source_commit}
Kernel patch directories: ${kernel_patch_identity}
Kernel patch files SHA256: ${kernel_patch_files_sha256}
Kernel config identity: ${kernel_config_identity}
Kernel config file SHA256: ${kernel_config_file_sha256}
Kernel config effective modification inputs SHA256: ${kernel_config_modification_identity}
Kernel family: ${LINUXFAMILY}
DTS choice label: ${kernel_dts_choice}
Base DTB source selection: ${BOOT_FDT_FILE}
Base DTB output SHA256: recorded after same-build DTB generation in NPU-BUILD-PROVENANCE.txt
Merged DTB output SHA256: recorded after same-build overlay validation in NPU-BUILD-PROVENANCE.txt
Maintainer: ${MAINTAINER}
Maintainer email: ${MAINTAINERMAIL}
Kernel compiler identity: ${compiler_identity}
Host build tools identity: ${host_tools_identity}
EOF

  input_digest="$(sha256sum < "$input_identity_manifest_tmp" | awk '{print $1}')"
  [[ "$input_digest" =~ ^[0-9a-f]{64}$ ]] || {
    rm -f "$input_identity_manifest_tmp"
    exit_with_error "Failed to calculate Panther X2 NPU artifact SHA-256 input digest"
    return 1
  }
  panther_x2_npu_persist_input_identity "$input_identity_manifest_tmp" "$input_digest" "$input_identity_dir" || {
    rm -f "$input_identity_manifest_tmp"
    return 1
  }
  rm -f "$input_identity_manifest_tmp"
  declare -g PANTHER_NPU_INPUT_SHA256="$input_digest"
  artifact_version_parts["N"]="${input_digest:0:32}"
  artifact_version_part_order+=("0085-N")
  display_alert "Panther X2 NPU artifact identity" "N${input_digest:0:32} (SHA256 ${input_digest})" "info"
}

function artifact_kernel_extra_packages__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0
  declare -g PANTHER_NPU_PACKAGE_NAME="$(panther_x2_npu_package_name)"
  artifact_map_packages+=(["${PANTHER_NPU_PACKAGE_ID}"]="${PANTHER_NPU_PACKAGE_NAME}")
  artifact_debs_reversion_functions+=(panther_x2_npu_reversion_dependencies)
}

# Armbian rewrites every package's Version for RootFS deployment, but its
# standard reversioner leaves Depends untouched. Keep the NPU package's strict
# dependency aligned with the re-versioned kernel image package.
function panther_x2_npu_reversion_dependencies() {
  local package_id="$1"
  [[ "$package_id" == "panther-x2-npu" ]] || return 0
  [[ -s "${control_file_new:-}" ]] || {
    exit_with_error "NPU DEB reversion control file is unavailable"
    return 1
  }
  local kernel_package="${artifact_map_packages[linux-image]:-}"
  [[ -n "$kernel_package" && -n "${artifact_final_version_reversioned:-}" ]] || {
    exit_with_error "Re-versioned Kernel package identity is unavailable for NPU Depends"
    return 1
  }
  sed -i -E "s|^Depends:.*$|Depends: ${kernel_package} (= ${artifact_final_version_reversioned})|" "$control_file_new"
  grep -Fxq "Depends: ${kernel_package} (= ${artifact_final_version_reversioned})" "$control_file_new" || {
    exit_with_error "Unable to align NPU package dependency with the re-versioned Kernel package"
    return 1
  }
}

function post_install_kernel_debs__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0

  local npu_deb_rel_path="${image_artifacts_debs_reversioned[panther-x2-npu]:-}"
  if [[ -z "$npu_deb_rel_path" ]]; then
    exit_with_error "NPU support is enabled but the panther-x2-npu Kernel Artifact DEB is missing from the Artifact map"
    return 1
  fi
  if [[ -z "${DEB_STORAGE:-}" || ! -f "${DEB_STORAGE}/${npu_deb_rel_path}" ]]; then
    exit_with_error "NPU support is enabled but the cached/restored panther-x2-npu DEB is missing: ${DEB_STORAGE:-<unset>}/${npu_deb_rel_path}"
    return 1
  fi
  install_artifact_deb_chroot "panther-x2-npu" ""
}

function pre_package_kernel_image__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0

  local builder
  builder="$(panther_x2_npu_input_file build-npu-package.sh)" || return 1
  [[ -s "$builder" ]] || exit_with_error "Panther X2 NPU DTB stage builder is missing"
  source "$builder"
  panther_x2_npu_prepare_board_dtb
}

function pre_package_kernel_headers__panther_x2_npu() {
  [[ "${PANTHER_INCLUDE_NPU_SUPPORT:-no}" == "yes" ]] || return 0
  [[ "${KERNEL_HAS_WORKING_HEADERS:-no}" == "yes" ]] || exit_with_error "NPU module packaging requires Armbian working kernel headers"
  [[ -n "${kernel_work_dir:-}" && -d "${kernel_work_dir}" ]] || exit_with_error "Same-build kernel_work_dir is unavailable"
  [[ -s "${kernel_work_dir}/.config" ]] || exit_with_error "Same-build kernel .config is missing"
  [[ -s "${kernel_work_dir}/Module.symvers" ]] || exit_with_error "Same-build Module.symvers is missing"
  [[ -n "${ARCHITECTURE:-}" && -n "${KERNEL_COMPILER:-}" ]] || exit_with_error "Armbian kernel architecture/toolchain identity is incomplete"

  local build_script
  build_script="$(panther_x2_npu_input_file build-npu-package.sh)"
  # shellcheck disable=SC1090
  source "$build_script"
  panther_x2_npu_build_and_package
}
