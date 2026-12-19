#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

exit_with_error() { echo "$*" >&2; return 1; }
run_host_command_logged() { "$@"; }
source "$ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh"

install_dtbs="$TMP/kernel-install/dtbs"
mkdir -p "$install_dtbs/rockchip"
printf 'base-dtb-before-npu\n' > "$install_dtbs/rockchip/rk3566-panther-x2.dtb"
printf 'validated-merged-dtb-with-iommu\n' > "$TMP/rk3566-panther-x2-npu.dtb"

declare -Ag tmp_kernel_install_dirs=(
  [INSTALL_DTBS_PATH]="$install_dtbs"
)
BOOT_FDT_FILE="rockchip/rk3566-panther-x2.dtb"

expected_sha256="$(sha256sum < "$TMP/rk3566-panther-x2-npu.dtb" | awk '{print $1}')"
installed_sha256="$(panther_x2_npu_install_default_dtb "$TMP/rk3566-panther-x2-npu.dtb")"
[[ "$installed_sha256" == "$expected_sha256" ]]
cmp -s "$TMP/rk3566-panther-x2-npu.dtb" "$install_dtbs/$BOOT_FDT_FILE"
! find "$install_dtbs" -type f -name '*.npu-tmp.*' | grep -q .

# Unsafe or missing boot DTB paths must fail closed.
(
  set +e
  BOOT_FDT_FILE="../escape.dtb"
  panther_x2_npu_install_default_dtb "$TMP/rk3566-panther-x2-npu.dtb" >/dev/null 2>&1
  status=$?
  [[ "$status" -ne 0 ]]
)
(
  set +e
  BOOT_FDT_FILE="rockchip/missing.dtb"
  panther_x2_npu_install_default_dtb "$TMP/rk3566-panther-x2-npu.dtb" >/dev/null 2>&1
  status=$?
  [[ "$status" -ne 0 ]]
)

echo "Panther X2 NC default DTB atomic replacement tests passed."
