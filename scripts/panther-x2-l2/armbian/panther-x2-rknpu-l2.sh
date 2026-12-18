#!/usr/bin/env bash
# Armbian-native L2 validation hook for the exact RKNPU PR #3 driver.
# This runs after Armbian's complete kernel Kbuild/install phase and before
# the linux-headers package is finalized. It deliberately builds modules only;
# DT overlays (L3) are outside this acceptance gate.

function pre_package_kernel_headers__panther_x2_rknpu_l2() {
  local expected_driver_commit="c8209d42f7d35ffda13980ac871acce70d01db3c"
  local expected_kernel_commit="617de09a01778f2dd32faab2a3dc2630bded7eeb"
  local expected_kernel_release="6.1.194-legacy-rockchip64"
  local driver_dir="${USERPATCHES_PATH}/panther-x2-rknpu-module"
  local evidence_dir="${SRC}/output/rknpu-pr3-l2"
  local actual_release=""

  set -Eeuo pipefail

  [[ "${BRANCH}" == "legacy" ]] || exit_with_error "L2 expects Armbian BRANCH=legacy"
  [[ "${LINUXFAMILY}" == "rockchip64" ]] || exit_with_error "L2 expects LINUXFAMILY=rockchip64"
  [[ "${PANTHER_KERNEL_COMMIT:-}" == "$expected_kernel_commit" ]] || exit_with_error "L2 kernel source commit does not match the pinned acceptance baseline"
  [[ "${kernel_git_revision:-}" == "$expected_kernel_commit" ]] || exit_with_error "Armbian resolved kernel source revision does not match the pinned acceptance baseline"
  [[ -s "${kernel_work_dir}/.config" ]] || exit_with_error "Armbian Kbuild .config is missing"
  [[ -s "${kernel_work_dir}/Module.symvers" ]] || exit_with_error "Completed Kbuild Module.symvers is missing"
  [[ -s "${kernel_work_dir}/include/config/kernel.release" ]] || exit_with_error "Kbuild kernel.release is missing"

  actual_release="$(cat "${kernel_work_dir}/include/config/kernel.release")"
  [[ "$actual_release" == "$expected_kernel_release" ]] || exit_with_error "Unexpected Kbuild kernel release: $actual_release"
  [[ -d "$driver_dir/.git" ]] || exit_with_error "Pinned PR #3 driver checkout is missing"
  [[ "$(git -C "$driver_dir" rev-parse HEAD)" == "$expected_driver_commit" ]] || exit_with_error "PR #3 driver checkout is not the exact pinned commit"
  git -C "$driver_dir" diff --quiet || exit_with_error "PR #3 driver working tree is modified"
  git -C "$driver_dir" diff --cached --quiet || exit_with_error "PR #3 driver index is modified"
  [[ -z "$(git -C "$driver_dir" status --porcelain)" ]] || exit_with_error "PR #3 driver checkout contains untracked or modified files"
  [[ "$(git -C "$driver_dir" remote get-url origin)" == "https://github.com/njosd/rknpu-module.git" ]] || exit_with_error "PR #3 driver remote URL mismatch"
  git -C "$driver_dir" diff --check || exit_with_error "PR #3 driver source has whitespace errors"

  mkdir -p "$evidence_dir"
  {
    echo "L2 validation: Armbian native pre_package_kernel_headers hook"
    echo "Kernel source repository: https://github.com/unifreq/linux-6.1.y.git"
    echo "Kernel source commit: $expected_kernel_commit"
    echo "Armbian resolved source revision: ${kernel_git_revision}"
    echo "Kernel release: $actual_release"
    echo "Armbian framework commit: 3f3849bf50bfadff94d0d488eb968bdaf970dc72"
    echo "Armbian ARCHITECTURE: ${ARCHITECTURE}"
    echo "Armbian KERNEL_COMPILER: ${KERNEL_COMPILER}"
    echo "Armbian BRANCH: ${BRANCH}"
    echo "Armbian LINUXFAMILY: ${LINUXFAMILY}"
    echo "Driver repository: https://github.com/njosd/rknpu-module"
    echo "Driver commit: $expected_driver_commit"
    echo "Kbuild work tree: ${kernel_work_dir}"
    echo "Build invocation: Armbian run_kernel_make_long_running M=<driver-dir> modules"
    echo
    echo "Kernel config SHA256:"
    sha256sum "${kernel_work_dir}/.config"
    echo "Module.symvers SHA256:"
    sha256sum "${kernel_work_dir}/Module.symvers"
  } | tee "$evidence_dir/L2-PROVENANCE.txt"

  # This is the same Armbian make wrapper used by its own in-tree kernel
  # build. It supplies ARCH, LOCALVERSION, CROSS_COMPILE/LLVM, PATH and the
  # framework's host environment; do not reconstruct these flags here.
  set -o pipefail
  # Armbian calls this hook while packaging headers, with the current working
  # directory potentially inside headers_target_dir/tools. Kbuild must run from
  # the actual compiled kernel source tree, not from the headers staging tree.
  (
    cd "$kernel_work_dir"
    run_kernel_make_long_running "M=$driver_dir" modules
  ) 2>&1 | tee "$evidence_dir/module-build.log"
  if grep -E "WARNING: modpost:|ERROR: modpost:" "$evidence_dir/module-build.log"; then
    exit_with_error "RKNPU external module emitted modpost warnings or errors"
  fi

  local module="$driver_dir/rknpu.ko"
  [[ -s "$module" ]] || exit_with_error "External Kbuild completed without producing rknpu.ko"
  command -v readelf >/dev/null 2>&1 || exit_with_error "readelf is unavailable for L2 ELF validation"
  local elf_class elf_machine module_vermagic
  elf_class="$(readelf -h "$module" | awk -F: '/Class:/{gsub(/[[:space:]]/,"",$2); print $2}')"
  elf_machine="$(readelf -h "$module" | awk -F: '/Machine:/{sub(/^[[:space:]]*/,"",$2); print $2}')"
  module_vermagic="$(readelf -p .modinfo "$module" | sed -n 's/.*vermagic=//p' | head -n 1)"
  [[ "$elf_class" == "ELF64" ]] || exit_with_error "Unexpected module ELF class: $elf_class"
  [[ "$elf_machine" == "AArch64" ]] || exit_with_error "Unexpected module ELF machine: $elf_machine"
  [[ "${module_vermagic%% *}" == "$expected_kernel_release" ]] || exit_with_error "Module vermagic does not match $expected_kernel_release"

  {
    echo "result=PASS"
    echo "driver_commit=$expected_driver_commit"
    echo "kernel_commit=$expected_kernel_commit"
    echo "kernel_release=$actual_release"
    echo "elf_class=$elf_class"
    echo "elf_machine=$elf_machine"
    echo "module_vermagic=$module_vermagic"
    echo "module_sha256=$(sha256sum "$module" | awk '{print $1}')"
    echo "kernel_config_sha256=$(sha256sum "${kernel_work_dir}/.config" | awk '{print $1}')"
    echo "module_symvers_sha256=$(sha256sum "${kernel_work_dir}/Module.symvers" | awk '{print $1}')"
    echo "build_method=Armbian native run_kernel_make_long_running"
    echo "dtbo_validation=NOT_PART_OF_L2"
  } | tee "$evidence_dir/L2-RESULT.txt"

  cp "$module" "$evidence_dir/rknpu.ko"
  cp "${kernel_work_dir}/.config" "$evidence_dir/kernel.config"
  cp "${kernel_work_dir}/Module.symvers" "$evidence_dir/Module.symvers"
  display_alert "RKNPU PR #3 L2 validation passed" "$actual_release / $elf_class / $elf_machine" "info"
}
