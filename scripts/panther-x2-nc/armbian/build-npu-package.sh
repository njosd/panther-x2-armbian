#!/usr/bin/env bash
# Build and package the RKNPU module and DT overlay against this exact Armbian kernel.

function panther_x2_npu_load_persisted_identity() {
  local identity_file="${USERPATCHES_PATH}/panther-x2-npu/input-identity.sha256"
  local manifest_file="${USERPATCHES_PATH}/panther-x2-npu/input-identity-manifest.txt"
  local persisted_digest manifest_digest

  [[ -s "$identity_file" ]] || {
    exit_with_error "Full NPU input SHA-256 identity file is missing during package callback"
    return 1
  }
  [[ -s "$manifest_file" ]] || {
    exit_with_error "NPU input identity manifest is missing during package callback"
    return 1
  }
  persisted_digest="$(cat "$identity_file")" || {
    exit_with_error "Unable to read persisted NPU input identity"
    return 1
  }
  [[ "$persisted_digest" =~ ^[0-9a-f]{64}$ ]] || {
    exit_with_error "Persisted NPU input SHA-256 identity is invalid during package callback"
    return 1
  }
  manifest_digest="$(sha256sum < "$manifest_file" | awk '{print $1}')" || {
    exit_with_error "Unable to hash persisted NPU input identity manifest"
    return 1
  }
  [[ "$manifest_digest" =~ ^[0-9a-f]{64}$ && "$manifest_digest" == "$persisted_digest" ]] || {
    exit_with_error "Persisted NPU input identity digest does not match its manifest"
    return 1
  }

  if [[ -n "${PANTHER_NPU_INPUT_SHA256:-}" ]]; then
    [[ "${PANTHER_NPU_INPUT_SHA256}" =~ ^[0-9a-f]{64}$ ]] || {
      exit_with_error "In-memory NPU input SHA-256 identity is invalid during package callback"
      return 1
    }
    [[ "${PANTHER_NPU_INPUT_SHA256}" == "$persisted_digest" ]] || {
      exit_with_error "In-memory NPU input identity does not match the persisted manifest"
      return 1
    }
  else
    PANTHER_NPU_INPUT_SHA256="$persisted_digest"
  fi
}
function panther_x2_npu_install_default_dtb() {
  local merged_dtb="$1"
  local install_dtbs_path="${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]:-}"
  local boot_fdt_file="${BOOT_FDT_FILE:-}"
  local default_dtb_path temporary_dtb_path merged_sha256 installed_sha256

  [[ -s "$merged_dtb" ]] || { exit_with_error "Merged Panther X2 NPU DTB is missing: $merged_dtb"; return 1; }
  [[ -n "$install_dtbs_path" && -d "$install_dtbs_path" ]] || { exit_with_error "Armbian INSTALL_DTBS_PATH is unavailable in pre_package_kernel_image"; return 1; }
  [[ -n "$boot_fdt_file" && "$boot_fdt_file" != /* && "$boot_fdt_file" != *".."* ]] || { exit_with_error "BOOT_FDT_FILE is empty or unsafe: $boot_fdt_file"; return 1; }

  default_dtb_path="${install_dtbs_path}/${boot_fdt_file}"
  [[ -s "$default_dtb_path" ]] || { exit_with_error "Armbian default DTB is missing before NPU integration: $default_dtb_path"; return 1; }
  mkdir -p "$(dirname "$default_dtb_path")" || { exit_with_error "Unable to prepare default DTB directory"; return 1; }
  temporary_dtb_path="$(dirname "$default_dtb_path")/.$(basename "$default_dtb_path").npu-tmp.$"
  merged_sha256="$(sha256sum < "$merged_dtb" | awk '{print $1}')" || { exit_with_error "Unable to hash merged Panther X2 DTB"; return 1; }

  run_host_command_logged install -m 0644 "$merged_dtb" "$temporary_dtb_path" || {
    rm -f "$temporary_dtb_path"
    exit_with_error "Unable to stage merged Panther X2 DTB for atomic replacement"
    return 1
  }
  run_host_command_logged mv -f "$temporary_dtb_path" "$default_dtb_path" || {
    rm -f "$temporary_dtb_path"
    exit_with_error "Unable to atomically replace Panther X2 default DTB"
    return 1
  }

  installed_sha256="$(sha256sum < "$default_dtb_path" | awk '{print $1}')" || { exit_with_error "Unable to hash installed Panther X2 default DTB"; return 1; }
  [[ "$installed_sha256" == "$merged_sha256" ]] || { exit_with_error "Installed default DTB does not match the validated merged DTB"; return 1; }
  printf '%s\n' "$installed_sha256"
}


function panther_x2_npu_ensure_source_tree() {
  local npu_source_dir="$1"
  local npu_repo="$2"
  local npu_commit="$3"
  local current_commit=""

  command -v git >/dev/null 2>&1 || { exit_with_error "git is required to obtain the pinned RKNPU source"; return 1; }
  if [[ ! -d "${npu_source_dir}/.git" ]]; then
    mkdir -p "$npu_source_dir"
    git -C "$npu_source_dir" init
    git -C "$npu_source_dir" remote add origin "$npu_repo"
  else
    git -C "$npu_source_dir" remote set-url origin "$npu_repo"
  fi
  current_commit="$(git -C "$npu_source_dir" rev-parse HEAD 2>/dev/null || true)"
  if [[ "$current_commit" != "$npu_commit" ]]; then
    git -C "$npu_source_dir" fetch --depth=1 origin "$npu_commit"
    git -C "$npu_source_dir" checkout --detach FETCH_HEAD
  fi
  [[ "$(git -C "$npu_source_dir" rev-parse HEAD)" == "$npu_commit" ]] || {
    exit_with_error "RKNPU source checkout does not match the pinned commit"
    return 1
  }
}

function panther_x2_npu_prepare_board_dtb() {
  local npu_source_dir="${SRC}/cache/sources/panther-x2-rknpu-module"
  local npu_repo="${PANTHER_NPU_SOURCE_REPO:?NPU source repository is not configured}"
  local npu_commit="${PANTHER_NPU_SOURCE_COMMIT:?NPU source commit is not configured}"
  local npu_dts_dir="${USERPATCHES_PATH}/panther-x2-npu/dts"
  local npu_base_overlay_sha256="${PANTHER_NPU_BASE_OVERLAY_SHA256:?Base Resource DTS SHA256 is not configured}"
  local npu_iommu_overlay_sha256="${PANTHER_NPU_IOMMU_OVERLAY_SHA256:?IOMMU DTS SHA256 is not configured}"
  local npu_opp_overlay_sha256="${PANTHER_NPU_OPP_OVERLAY_SHA256:?OPP DTS SHA256 is not configured}"
  local npu_overlay_order="${PANTHER_NPU_OVERLAY_ORDER:?NPU overlay order is not configured}"
  local npu_system_repo_commit_file="${USERPATCHES_PATH}/panther-x2-npu/system-repo-commit.txt"
  local npu_stage_manifest="${USERPATCHES_PATH}/panther-x2-npu/dtb-stage-manifest.txt"
  local npu_system_repo_commit npu_framework_commit npu_input_identity_sha256
  local npu_make_args=("ARCH=${ARCHITECTURE}" "KDIR=${kernel_work_dir}" "DTS_DIR=${npu_dts_dir}")
  local npu_make_env=()
  local npu_base_dtb npu_merged_dtb_source npu_base_dtb_sha256 npu_validation_dtb_sha256 npu_default_dtb_sha256
  local npu_vdd_path npu_power_path npu_iommu_phandle npu_attached_iommu_phandle
  local npu_opp_table_path npu_opp_phandle npu_attached_opp_phandle
  local npu_expected_opp_hz npu_actual_opp_hz npu_actual_opp_uv npu_expected_opp_uv
  local npu_base_dtbo_sha256 npu_iommu_dtbo_sha256 npu_opp_dtbo_sha256
  local manifest_tmp

  [[ -d "${SRC}/cache/sources" ]] || { exit_with_error "Armbian source cache directory is missing"; return 1; }
  [[ -n "${kernel_work_dir:-}" && -d "${kernel_work_dir}" ]] || { exit_with_error "Same-build kernel_work_dir is unavailable in pre_package_kernel_image"; return 1; }
  [[ -s "${kernel_work_dir}/.config" ]] || { exit_with_error "Same-build kernel .config is missing"; return 1; }
  [[ -n "${ARCHITECTURE:-}" && -n "${KERNEL_COMPILER:-}" ]] || { exit_with_error "Armbian kernel architecture/toolchain identity is incomplete"; return 1; }
  [[ -s "$npu_system_repo_commit_file" ]] || { exit_with_error "Pinned system repository commit identity is missing"; return 1; }
  IFS= read -r npu_system_repo_commit < "$npu_system_repo_commit_file"
  [[ "$npu_system_repo_commit" =~ ^[0-9a-f]{40}$ ]] || { exit_with_error "Pinned system repository commit identity is invalid"; return 1; }
  [[ -s "$npu_dts_dir/rk3566-rknpu-overlay.dts" && -s "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dts" && -s "$npu_dts_dir/rk3566-rknpu-opp-overlay.dts" ]] || { exit_with_error "System-owned Panther X2 DTS inputs are missing"; return 1; }
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-overlay.dts" | awk '{print $1}')" == "$npu_base_overlay_sha256" ]] || { exit_with_error "System-owned Base Resource DTS SHA256 mismatch"; return 1; }
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dts" | awk '{print $1}')" == "$npu_iommu_overlay_sha256" ]] || { exit_with_error "System-owned IOMMU DTS SHA256 mismatch"; return 1; }
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-opp-overlay.dts" | awk '{print $1}')" == "$npu_opp_overlay_sha256" ]] || { exit_with_error "System-owned OPP DTS SHA256 mismatch"; return 1; }

  command -v make >/dev/null 2>&1 || { exit_with_error "make is required to build the RKNPU overlays"; return 1; }
  command -v cpp >/dev/null 2>&1 || { exit_with_error "cpp is required to preprocess the NPU DT overlay"; return 1; }
  command -v dtc >/dev/null 2>&1 || { exit_with_error "dtc is required to compile the NPU DT overlay"; return 1; }
  command -v fdtoverlay >/dev/null 2>&1 || { exit_with_error "fdtoverlay is required to merge the NPU overlays"; return 1; }
  command -v fdtget >/dev/null 2>&1 || { exit_with_error "fdtget is required to verify the merged NPU device tree"; return 1; }

  panther_x2_npu_ensure_source_tree "$npu_source_dir" "$npu_repo" "$npu_commit" || return 1
  if [[ "${KERNEL_COMPILER}" == "clang" ]]; then
    npu_make_env+=("CC=clang" "LLVM=1")
    npu_make_args+=("CROSS_COMPILE=")
  else
    npu_make_args+=("CROSS_COMPILE=${KERNEL_COMPILER}")
  fi

  display_alert "Preparing Panther X2 NPU overlays before kernel image packaging" "$npu_dts_dir" "info"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" clean
  rm -f "$npu_dts_dir/rk3566-panther-x2-npu.dtb"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" dtbo
  [[ -s "$npu_dts_dir/rk3566-rknpu-overlay.dtbo" ]] || { exit_with_error "RKNPU Base Resource overlay build did not produce its DTBO"; return 1; }
  [[ -s "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dtbo" ]] || { exit_with_error "RKNPU IOMMU overlay build did not produce its DTBO"; return 1; }
  [[ -s "$npu_dts_dir/rk3566-rknpu-opp-overlay.dtbo" ]] || { exit_with_error "RKNPU OPP overlay build did not produce its DTBO"; return 1; }

  [[ -n "${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]:-}" && -d "${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]}" ]] || { exit_with_error "Armbian INSTALL_DTBS_PATH is unavailable"; return 1; }
  [[ -n "${BOOT_FDT_FILE:-}" ]] || { exit_with_error "BOOT_FDT_FILE is unavailable"; return 1; }
  npu_base_dtb="${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]}/${BOOT_FDT_FILE}"
  npu_merged_dtb_source="${npu_dts_dir}/rk3566-panther-x2-npu.dtb"
  [[ -s "$npu_base_dtb" ]] || { exit_with_error "Selected Panther X2 base DTB is unavailable for overlay validation: $npu_base_dtb"; return 1; }
  rm -f "$npu_merged_dtb_source"
  fdtoverlay -i "$npu_base_dtb" -o "$npu_merged_dtb_source" \
    "$npu_dts_dir/rk3566-rknpu-overlay.dtbo" \
    "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dtbo" \
    "$npu_dts_dir/rk3566-rknpu-opp-overlay.dtbo"
  [[ -s "$npu_merged_dtb_source" ]] || { exit_with_error "NPU three-layer overlay validation did not produce a merged DTB"; return 1; }

  [[ "$(fdtget -t s "$npu_merged_dtb_source" /npu@fde40000 status)" == "okay" ]] || { exit_with_error "Merged NPU node is not enabled"; return 1; }
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /iommu@fde4b000 status)" == "okay" ]] || { exit_with_error "Merged NPU IOMMU node is not enabled"; return 1; }
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /iommu@fde4b000 compatible)" == "rockchip,rk3568-iommu" ]] || { exit_with_error "Merged NPU IOMMU compatible does not select the RK3568 IOMMU v2 driver"; return 1; }
  npu_iommu_phandle="$(fdtget -t x "$npu_merged_dtb_source" /iommu@fde4b000 phandle)"
  npu_attached_iommu_phandle="$(fdtget -t x "$npu_merged_dtb_source" /npu@fde40000 iommus)"
  [[ "$npu_iommu_phandle" == "$npu_attached_iommu_phandle" ]] || { exit_with_error "Merged NPU IOMMU phandle does not match the NPU iommus property"; return 1; }
  npu_opp_table_path="$(fdtget -t s "$npu_merged_dtb_source" /__symbols__ npu_opp_table)"
  npu_opp_phandle="$(fdtget -t x "$npu_merged_dtb_source" "$npu_opp_table_path" phandle)"
  npu_attached_opp_phandle="$(fdtget -t x "$npu_merged_dtb_source" /npu@fde40000 operating-points-v2)"
  [[ "$npu_opp_phandle" == "$npu_attached_opp_phandle" ]] || { exit_with_error "Merged NPU operating-points-v2 does not reference the OPP table"; return 1; }

  for npu_expected_opp_hz in 200000000 297000000 400000000 600000000 700000000 800000000 900000000; do
    npu_actual_opp_hz="$(fdtget -t u "$npu_merged_dtb_source" "/npu-opp-table/opp-${npu_expected_opp_hz}" opp-hz | awk '{print $NF}')"
    [[ "$npu_actual_opp_hz" == "$npu_expected_opp_hz" ]] || { exit_with_error "Merged NPU OPP frequency mismatch: expected ${npu_expected_opp_hz}, got ${npu_actual_opp_hz}"; return 1; }
    case "$npu_expected_opp_hz" in
      200000000|297000000|400000000|600000000) npu_expected_opp_uv="850000 850000 1000000" ;;
      700000000) npu_expected_opp_uv="875000 875000 1000000" ;;
      800000000) npu_expected_opp_uv="925000 925000 1000000" ;;
      900000000) npu_expected_opp_uv="975000 975000 1000000" ;;
    esac
    npu_actual_opp_uv="$(fdtget -t u "$npu_merged_dtb_source" "/npu-opp-table/opp-${npu_expected_opp_hz}" opp-microvolt | xargs)"
    [[ "$npu_actual_opp_uv" == "$npu_expected_opp_uv" ]] || { exit_with_error "Merged NPU OPP voltage mismatch at ${npu_expected_opp_hz}: expected ${npu_expected_opp_uv}, got ${npu_actual_opp_uv}"; return 1; }
  done
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /npu-opp-table/opp-1000000000 status)" == "disabled" ]] || { exit_with_error "NPU 1000 MHz OPP must remain disabled"; return 1; }
  [[ "$(fdtget -t u "$npu_merged_dtb_source" /npu@fde40000 assigned-clock-rates | awk '{print $NF}')" == "600000000" ]] || { exit_with_error "NPU initial assigned clock rate is not 600 MHz"; return 1; }

  npu_vdd_path="$(fdtget -t s "$npu_base_dtb" /__symbols__ vdd_npu)"
  npu_power_path="$(fdtget -t s "$npu_base_dtb" /__symbols__ power)"
  fdtget "$npu_merged_dtb_source" "$npu_vdd_path" regulator-always-on >/dev/null || { exit_with_error "NPU supply regulator-always-on property is missing"; return 1; }
  fdtget "$npu_merged_dtb_source" "$npu_power_path/power-domain@6" pm_qos >/dev/null || { exit_with_error "NPU power-domain pm_qos property is missing"; return 1; }

  npu_base_dtb_sha256="$(sha256sum < "$npu_base_dtb" | awk '{print $1}')"
  npu_validation_dtb_sha256="$(sha256sum < "$npu_merged_dtb_source" | awk '{print $1}')"
  npu_default_dtb_sha256="$(panther_x2_npu_install_default_dtb "$npu_merged_dtb_source")" || return 1
  [[ "$npu_default_dtb_sha256" == "$npu_validation_dtb_sha256" ]] || { exit_with_error "Default DTB SHA256 differs from validated merged DTB"; return 1; }

  npu_framework_commit="$(panther_x2_npu_read_framework_commit)" || return 1
  panther_x2_npu_load_persisted_identity || return 1
  npu_input_identity_sha256="${PANTHER_NPU_INPUT_SHA256}"
  npu_base_dtbo_sha256="$(sha256sum < "$npu_dts_dir/rk3566-rknpu-overlay.dtbo" | awk '{print $1}')"
  npu_iommu_dtbo_sha256="$(sha256sum < "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dtbo" | awk '{print $1}')"
  npu_opp_dtbo_sha256="$(sha256sum < "$npu_dts_dir/rk3566-rknpu-opp-overlay.dtbo" | awk '{print $1}')"

  manifest_tmp="$(mktemp "${USERPATCHES_PATH}/panther-x2-npu/.dtb-stage-manifest.XXXXXX")" || { exit_with_error "Unable to create DTB stage manifest"; return 1; }
  {
    printf 'stage=pre_package_kernel_image\n'
    printf 'npu_source_commit=%s\n' "$npu_commit"
    printf 'system_repo_commit=%s\n' "$npu_system_repo_commit"
    printf 'framework_commit=%s\n' "$npu_framework_commit"
    printf 'input_identity_sha256=%s\n' "$npu_input_identity_sha256"
    printf 'overlay_order=%s\n' "$npu_overlay_order"
    printf 'boot_fdt_file=%s\n' "$BOOT_FDT_FILE"
    printf 'base_dtb_sha256=%s\n' "$npu_base_dtb_sha256"
    printf 'merged_dtb_sha256=%s\n' "$npu_validation_dtb_sha256"
    printf 'default_dtb_sha256=%s\n' "$npu_default_dtb_sha256"
    printf 'base_overlay_sha256=%s\n' "$npu_base_overlay_sha256"
    printf 'iommu_overlay_sha256=%s\n' "$npu_iommu_overlay_sha256"
    printf 'opp_overlay_sha256=%s\n' "$npu_opp_overlay_sha256"
    printf 'base_dtbo_sha256=%s\n' "$npu_base_dtbo_sha256"
    printf 'iommu_dtbo_sha256=%s\n' "$npu_iommu_dtbo_sha256"
    printf 'opp_dtbo_sha256=%s\n' "$npu_opp_dtbo_sha256"
  } > "$manifest_tmp" || { rm -f "$manifest_tmp"; exit_with_error "Unable to write DTB stage manifest"; return 1; }
  chmod 0644 "$manifest_tmp" && mv -f "$manifest_tmp" "$npu_stage_manifest" || { rm -f "$manifest_tmp"; exit_with_error "Unable to persist DTB stage manifest"; return 1; }

  display_alert "Panther X2 default DTB integrated" "${BOOT_FDT_FILE} SHA256 ${npu_default_dtb_sha256}; Base Resource -> IOMMU -> OPP" "info"
}

function panther_x2_npu_build_and_package() {
  local npu_source_dir="${SRC}/cache/sources/panther-x2-rknpu-module"
  local npu_repo="${PANTHER_NPU_SOURCE_REPO:?NPU source repository is not configured}"
  local npu_commit="${PANTHER_NPU_SOURCE_COMMIT:?NPU source commit is not configured}"
  local npu_dts_dir="${USERPATCHES_PATH}/panther-x2-npu/dts"
  local npu_base_overlay_sha256="${PANTHER_NPU_BASE_OVERLAY_SHA256:?Base Resource DTS SHA256 is not configured}"
  local npu_iommu_overlay_sha256="${PANTHER_NPU_IOMMU_OVERLAY_SHA256:?IOMMU DTS SHA256 is not configured}"
  local npu_opp_overlay_sha256="${PANTHER_NPU_OPP_OVERLAY_SHA256:?OPP DTS SHA256 is not configured}"
  local npu_overlay_order="${PANTHER_NPU_OVERLAY_ORDER:?NPU overlay order is not configured}"
  local npu_system_repo_commit_file="${USERPATCHES_PATH}/panther-x2-npu/system-repo-commit.txt"
  local npu_system_repo_commit
  local npu_control_template="${USERPATCHES_PATH}/panther-x2-npu/control"
  local npu_previous_pwd="$PWD"
  local npu_make_args=()
  local npu_make_env=()

  [[ -d "${SRC}/cache/sources" ]] || exit_with_error "Armbian source cache directory is missing"
  [[ -s "$npu_control_template" ]] || exit_with_error "Panther X2 NPU Debian control template is missing"
  [[ -s "$npu_system_repo_commit_file" ]] || exit_with_error "Pinned system repository commit identity is missing"
  IFS= read -r npu_system_repo_commit < "$npu_system_repo_commit_file"
  [[ "$npu_system_repo_commit" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Pinned system repository commit identity is invalid"
  [[ -s "$npu_dts_dir/rk3566-rknpu-overlay.dts" && -s "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dts" && -s "$npu_dts_dir/rk3566-rknpu-opp-overlay.dts" ]] || exit_with_error "System-owned Panther X2 DTS inputs are missing"
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-overlay.dts" | awk '{print $1}')" == "$npu_base_overlay_sha256" ]] || exit_with_error "System-owned Base Resource DTS SHA256 mismatch"
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-iommu-overlay.dts" | awk '{print $1}')" == "$npu_iommu_overlay_sha256" ]] || exit_with_error "System-owned IOMMU DTS SHA256 mismatch"
  [[ "$(sha256sum "$npu_dts_dir/rk3566-rknpu-opp-overlay.dts" | awk '{print $1}')" == "$npu_opp_overlay_sha256" ]] || exit_with_error "System-owned OPP DTS SHA256 mismatch"
  command -v git >/dev/null 2>&1 || exit_with_error "git is required to obtain the pinned RKNPU source"
  command -v make >/dev/null 2>&1 || exit_with_error "make is required to build the RKNPU module"
  command -v cpp >/dev/null 2>&1 || exit_with_error "cpp is required to preprocess the NPU DT overlay"
  command -v dtc >/dev/null 2>&1 || exit_with_error "dtc is required to compile the NPU DT overlay"
  command -v fdtoverlay >/dev/null 2>&1 || exit_with_error "fdtoverlay is required to validate the NPU overlay against the selected Panther X2 DTB"
  command -v modinfo >/dev/null 2>&1 || exit_with_error "modinfo is required to verify the built module vermagic"
  command -v fdtget >/dev/null 2>&1 || exit_with_error "fdtget is required to verify the merged NPU device tree"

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


  npu_make_args+=("ARCH=${ARCHITECTURE}" "KDIR=${kernel_work_dir}" "DTS_DIR=${npu_dts_dir}")
  if [[ "${KERNEL_COMPILER}" == "clang" ]]; then
    npu_make_env+=("CC=clang" "LLVM=1")
    npu_make_args+=("CROSS_COMPILE=")
  else
    npu_make_args+=("CROSS_COMPILE=${KERNEL_COMPILER}")
  fi

  display_alert "Cleaning previous Panther X2 RKNPU build outputs" "$npu_source_dir" "info"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" clean
  rm -f "$npu_dts_dir/rk3566-panther-x2-npu.dtb"

  display_alert "Building Panther X2 RKNPU module" "same kernel tree: ${kernel_work_dir}" "info"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}"
  env "${npu_make_env[@]}" make -C "$npu_source_dir" "${npu_make_args[@]}" dtbo

  [[ -s "${npu_source_dir}/rknpu.ko" ]] || exit_with_error "RKNPU module build did not produce rknpu.ko"
  [[ -s "${npu_dts_dir}/rk3566-rknpu-overlay.dtbo" ]] || exit_with_error "RKNPU Base Resource overlay build did not produce its DTBO"
  [[ -s "${npu_dts_dir}/rk3566-rknpu-iommu-overlay.dtbo" ]] || exit_with_error "RKNPU IOMMU overlay build did not produce its DTBO"
  [[ -s "${npu_dts_dir}/rk3566-rknpu-opp-overlay.dtbo" ]] || exit_with_error "RKNPU OPP overlay build did not produce its DTBO"

  # Validate the complete ordered overlay set against this exact base DTB.
  # The merged file is temporary validation output; the package carries the
  # three ordered DTBOs and never changes the base DTB or boot configuration.
  local npu_base_dtb="${tmp_kernel_install_dirs[INSTALL_DTBS_PATH]}/${BOOT_FDT_FILE}"
  local npu_merged_dtb_source="${npu_dts_dir}/rk3566-panther-x2-npu.dtb"
  local npu_vdd_path npu_power_path npu_iommu_phandle npu_attached_iommu_phandle
  local npu_opp_table_path npu_opp_phandle npu_attached_opp_phandle
  local npu_actual_opp_hz npu_actual_opp_uv npu_expected_opp_uv
  [[ -n "${BOOT_FDT_FILE:-}" && -s "$npu_base_dtb" ]] || exit_with_error "Selected Panther X2 base DTB is unavailable for overlay validation: $npu_base_dtb"
  rm -f "$npu_merged_dtb_source"
  fdtoverlay -i "$npu_base_dtb" -o "$npu_merged_dtb_source" \
    "${npu_dts_dir}/rk3566-rknpu-overlay.dtbo" \
    "${npu_dts_dir}/rk3566-rknpu-iommu-overlay.dtbo" \
    "${npu_dts_dir}/rk3566-rknpu-opp-overlay.dtbo"
  [[ -s "$npu_merged_dtb_source" ]] || exit_with_error "NPU three-layer overlay validation did not produce a merged DTB"

  [[ "$(fdtget -t s "$npu_merged_dtb_source" /npu@fde40000 status)" == "okay" ]] || exit_with_error "Merged NPU node is not enabled"
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /iommu@fde4b000 status)" == "okay" ]] || exit_with_error "Merged NPU IOMMU node is not enabled"
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /iommu@fde4b000 compatible)" == "rockchip,rk3568-iommu" ]] || exit_with_error "Merged NPU IOMMU compatible does not select the RK3568 IOMMU v2 driver"
  npu_iommu_phandle="$(fdtget -t x "$npu_merged_dtb_source" /iommu@fde4b000 phandle)"
  npu_attached_iommu_phandle="$(fdtget -t x "$npu_merged_dtb_source" /npu@fde40000 iommus)"
  [[ "$npu_iommu_phandle" == "$npu_attached_iommu_phandle" ]] || exit_with_error "Merged NPU IOMMU phandle does not match the NPU iommus property"
  npu_opp_table_path="$(fdtget -t s "$npu_merged_dtb_source" /__symbols__ npu_opp_table)"
  npu_opp_phandle="$(fdtget -t x "$npu_merged_dtb_source" "$npu_opp_table_path" phandle)"
  npu_attached_opp_phandle="$(fdtget -t x "$npu_merged_dtb_source" /npu@fde40000 operating-points-v2)"
  [[ "$npu_opp_phandle" == "$npu_attached_opp_phandle" ]] || exit_with_error "Merged NPU operating-points-v2 does not reference the OPP table"

  for npu_expected_opp_hz in 200000000 297000000 400000000 600000000 700000000 800000000 900000000; do
    npu_actual_opp_hz="$(fdtget -t u "$npu_merged_dtb_source" "/npu-opp-table/opp-${npu_expected_opp_hz}" opp-hz | awk '{print $NF}')"
    [[ "$npu_actual_opp_hz" == "$npu_expected_opp_hz" ]] || exit_with_error "Merged NPU OPP frequency mismatch: expected ${npu_expected_opp_hz}, got ${npu_actual_opp_hz}"
    case "$npu_expected_opp_hz" in
      200000000|297000000|400000000|600000000) npu_expected_opp_uv="850000 850000 1000000" ;;
      700000000) npu_expected_opp_uv="875000 875000 1000000" ;;
      800000000) npu_expected_opp_uv="925000 925000 1000000" ;;
      900000000) npu_expected_opp_uv="975000 975000 1000000" ;;
    esac
    npu_actual_opp_uv="$(fdtget -t u "$npu_merged_dtb_source" "/npu-opp-table/opp-${npu_expected_opp_hz}" opp-microvolt | xargs)"
    [[ "$npu_actual_opp_uv" == "$npu_expected_opp_uv" ]] || exit_with_error "Merged NPU OPP voltage mismatch at ${npu_expected_opp_hz}: expected ${npu_expected_opp_uv}, got ${npu_actual_opp_uv}"
  done
  [[ "$(fdtget -t s "$npu_merged_dtb_source" /npu-opp-table/opp-1000000000 status)" == "disabled" ]] || exit_with_error "NPU 1000 MHz OPP must remain disabled"
  [[ "$(fdtget -t u "$npu_merged_dtb_source" /npu@fde40000 assigned-clock-rates | awk '{print $NF}')" == "600000000" ]] || exit_with_error "NPU initial assigned clock rate is not 600 MHz"

  npu_vdd_path="$(fdtget -t s "$npu_base_dtb" /__symbols__ vdd_npu)"
  npu_power_path="$(fdtget -t s "$npu_base_dtb" /__symbols__ power)"
  fdtget "$npu_merged_dtb_source" "$npu_vdd_path" regulator-always-on >/dev/null || exit_with_error "NPU supply regulator-always-on property is missing"
  fdtget "$npu_merged_dtb_source" "$npu_power_path/power-domain@6" pm_qos >/dev/null || exit_with_error "NPU power-domain pm_qos property is missing"

  local npu_base_dtb_sha256 npu_validation_dtb_sha256
  npu_base_dtb_sha256="$(sha256sum "$npu_base_dtb" | cut -d' ' -f1)"
  npu_validation_dtb_sha256="$(sha256sum "$npu_merged_dtb_source" | cut -d' ' -f1)"
  display_alert "Panther X2 NPU overlay validation" "Base Resource -> IOMMU -> OPP applied to ${BOOT_FDT_FILE}" "info"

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
  npu_host_tools_version="git:$(git --version | head -n 1) [$(command -v git)];make:$(make --version | head -n 1) [$(command -v make)];cpp:$(cpp --version | head -n 1) [$(command -v cpp)];dtc:$(dtc --version 2>&1 | head -n 1) [$(command -v dtc)];fdtoverlay:$(fdtoverlay --version 2>&1 | head -n 1) [$(command -v fdtoverlay)];fdtget:$(fdtget --version 2>&1 | head -n 1) [$(command -v fdtget)];modinfo:$(modinfo --version 2>&1 | head -n 1) [$(command -v modinfo)];ld:$(ld --version | head -n 1) [$(command -v ld)];ar:$(ar --version | head -n 1) [$(command -v ar)]"
  if [[ "${KERNEL_COMPILER}" != "clang" ]]; then
    npu_host_tools_version+=";cross-gcc:$("${KERNEL_COMPILER}gcc" --version | head -n 1) [$(command -v "${KERNEL_COMPILER}gcc")]"
    npu_host_tools_version+=";cross-ld:$("${KERNEL_COMPILER}ld" --version | head -n 1) [$(command -v "${KERNEL_COMPILER}ld")]"
    npu_host_tools_version+=";cross-ar:$("${KERNEL_COMPILER}ar" --version | head -n 1) [$(command -v "${KERNEL_COMPILER}ar")]"
  else
    npu_host_tools_version+=";clang:$(clang --version | head -n 1) [$(command -v clang)]"
    for npu_llvm_tool in ld.lld llvm-ar llvm-nm llvm-objcopy llvm-strip; do
      if command -v "$npu_llvm_tool" >/dev/null 2>&1; then
        npu_host_tools_version+=";${npu_llvm_tool}:$("$npu_llvm_tool" --version 2>&1 | head -n 1) [$(command -v "$npu_llvm_tool")]"
      fi
    done
  fi
  display_alert "Panther X2 RKNPU toolchain" "$npu_toolchain_version" "info"

  create_kernel_deb "${PANTHER_NPU_PACKAGE_NAME}" "${SRC}/cache/sources" panther_x2_npu_package_callback "${PANTHER_NPU_PACKAGE_ID}"
  cd "$npu_previous_pwd" || exit_with_error "Unable to restore working directory after NPU package creation"
}

function panther_x2_npu_package_callback() {
  local npu_package_name="${package_name}"
  local npu_module_source="${SRC}/cache/sources/panther-x2-rknpu-module/rknpu.ko"
  local npu_base_overlay_source="${USERPATCHES_PATH}/panther-x2-npu/dts/rk3566-rknpu-overlay.dtbo"
  local npu_iommu_overlay_source="${USERPATCHES_PATH}/panther-x2-npu/dts/rk3566-rknpu-iommu-overlay.dtbo"
  local npu_opp_overlay_source="${USERPATCHES_PATH}/panther-x2-npu/dts/rk3566-rknpu-opp-overlay.dtbo"
  local npu_merged_dtb_source="${USERPATCHES_PATH}/panther-x2-npu/dts/rk3566-panther-x2-npu.dtb"
  local npu_module_dir="${package_directory}/lib/modules/${kernel_version_family}/updates"
  local npu_overlay_dir="${package_directory}/usr/lib/panther-x2-npu/overlays"
  local npu_dtb_dir="${package_directory}/usr/lib/panther-x2-npu/dtb"
  local npu_doc_dir="${package_directory}/usr/share/doc/${npu_package_name}"
  local npu_control_output="${package_DEBIAN_dir}/control"
  local npu_config_sha256 npu_symvers_sha256 npu_framework_commit npu_input_identity_sha256 npu_input_identity_manifest

  [[ -s "$npu_module_source" && -s "$npu_base_overlay_source" && -s "$npu_iommu_overlay_source" && -s "$npu_opp_overlay_source" && -s "$npu_merged_dtb_source" ]] || exit_with_error "NPU module, three-layer DTBO set, or merged DTB disappeared before Debian packaging"
  [[ -s "${kernel_work_dir}/.config" && -s "${kernel_work_dir}/Module.symvers" ]] || exit_with_error "Same-build kernel ABI inputs are missing during package callback"
  [[ "${PANTHER_KERNEL_COMMIT:-}" =~ ^[0-9a-f]{40}$ ]] || exit_with_error "Panther kernel source commit is unavailable for NPU provenance"
  panther_x2_npu_load_persisted_identity
  npu_input_identity_sha256="${PANTHER_NPU_INPUT_SHA256}"
  npu_input_identity_manifest="${USERPATCHES_PATH}/panther-x2-npu/input-identity-manifest.txt"
  npu_config_sha256="$(sha256sum "${kernel_work_dir}/.config" | cut -d' ' -f1)"
  npu_symvers_sha256="$(sha256sum "${kernel_work_dir}/Module.symvers" | cut -d' ' -f1)"
  npu_framework_commit="$(panther_x2_npu_read_framework_commit)" || return 1

  install -d -m 0755 "$npu_module_dir" "$npu_overlay_dir" "$npu_dtb_dir" "$npu_doc_dir"
  install -m 0644 "$npu_module_source" "${npu_module_dir}/rknpu.ko"
  install -m 0644 "$npu_base_overlay_source" "${npu_overlay_dir}/00-rk3566-rknpu-base.dtbo"
  install -m 0644 "$npu_iommu_overlay_source" "${npu_overlay_dir}/10-rk3566-rknpu-iommu.dtbo"
  install -m 0644 "$npu_opp_overlay_source" "${npu_overlay_dir}/20-rk3566-rknpu-opp.dtbo"
  install -m 0644 "$npu_merged_dtb_source" "${npu_dtb_dir}/rk3566-panther-x2-npu.dtb"

  cat > "${npu_overlay_dir}/OVERLAY-ORDER.txt" <<EOF
Default Panther X2 NPU overlay set:
1. 00-rk3566-rknpu-base.dtbo
2. 10-rk3566-rknpu-iommu.dtbo
3. 20-rk3566-rknpu-opp.dtbo

Complete merged DTB: ../dtb/rk3566-panther-x2-npu.dtb
The merged DTB already contains all three layers; use it as one FDT.
Do not apply the three DTBOs on top of the merged DTB.
IOMMU and OPP/Devfreq are part of the default set.
Apply only after reviewing the target boot configuration.
EOF

  cat > "${npu_doc_dir}/NPU-BUILD-PROVENANCE.txt" <<EOF
NPU complete input identity SHA256: ${npu_input_identity_sha256}
NPU package version digest suffix (128-bit): ${npu_input_identity_sha256:0:32}
Armbian framework commit: ${npu_framework_commit}
Kernel source commit: ${PANTHER_KERNEL_COMMIT}
Kernel source identity (KERNEL_GIT_SHA1): ${KERNEL_GIT_SHA1:-unknown}
Kernel patch identity (KERNELPATCHDIR): ${KERNELPATCHDIR:-unknown}
Kernel config identity (LINUXCONFIG): ${LINUXCONFIG:-unknown}
Kernel family: ${LINUXFAMILY}
Kernel release: ${npu_expected_release}
Kernel architecture: ${ARCHITECTURE}
Kernel compiler: ${KERNEL_COMPILER}
Kernel compiler version: ${npu_toolchain_version}
Host build tools (paths and versions): ${npu_host_tools_version}
Kernel .config SHA256: ${npu_config_sha256}
Kernel Module.symvers SHA256: ${npu_symvers_sha256}
RKNPU source repository: ${npu_repo}
RKNPU source commit: ${npu_commit}
System repository commit: ${npu_system_repo_commit}
Panther X2 Base Resource DTS SHA256: ${npu_base_overlay_sha256}
Panther X2 IOMMU DTS SHA256: ${npu_iommu_overlay_sha256}
Panther X2 OPP/Devfreq DTS SHA256: ${npu_opp_overlay_sha256}
RKNPU overlay order: ${npu_overlay_order}
Base DTB: ${BOOT_FDT_FILE}
Base DTB SHA256: ${npu_base_dtb_sha256}
Merged alternative DTB path: /usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb
Merged alternative DTB SHA256: ${npu_validation_dtb_sha256}
Base Resource DTBO SHA256: $(sha256sum "$npu_base_overlay_source" | cut -d' ' -f1)
IOMMU DTBO SHA256: $(sha256sum "$npu_iommu_overlay_source" | cut -d' ' -f1)
OPP/Devfreq DTBO SHA256: $(sha256sum "$npu_opp_overlay_source" | cut -d' ' -f1)
Module vermagic: ${npu_actual_vermagic}
EOF
  {
    printf '\nNPU cache identity inputs:\n'
    cat "$npu_input_identity_manifest"
  } >> "${npu_doc_dir}/NPU-BUILD-PROVENANCE.txt"

  cat > "${npu_doc_dir}/NPU-OVERLAY-NOTES.txt" <<EOF
This package contains the default three-layer Panther X2 NPU device-tree set:
1. Base Resource (NPU MMIO/IRQ, clocks, reset, power-domain, supply, QoS)
2. IOMMU (enabled RK3568 IOMMU v2 node and NPU iommus attachment)
3. OPP/Devfreq (standard OPP v2 table)

The three DTBOs are built and validated in Base Resource -> IOMMU -> OPP order.
A complete merged DTB, built from the exact kernel base DTB plus all three layers,
is included as /usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb.
The merged DTB already contains all three layers; use it as a single FDT.
Do not apply the three DTBOs on top of it. The DTBOs are retained for audit
and separate base-plus-overlay workflows.
Package installation does NOT apply overlays, replace the active DTB, or modify boot config.

OPP frequencies: 200/297/400/600/700/800/900 MHz enabled; 1000 MHz disabled.
Voltage values are RK356x BSP reference candidates, not Panther X2 validated
silicon-bin limits or production operating points:
200/297/400/600 MHz: 850 mV
700 MHz: 875 mV
800 MHz: 925 mV
900 MHz: 975 mV

Panther X2 NPU voltage margin, silicon binning/eFuse calibration, and runtime
stability have not been verified. Do not treat these candidates as validated
production settings.

BL31/SCMI PVTPLL set_rate values are a separate firmware mechanism and are
not represented by OPP properties or delivered by this package. The driver
uses standard OPP v2; PVTM/NVMEM binning helpers are not included.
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
