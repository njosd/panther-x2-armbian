#!/usr/bin/env bash
# Exercise pinned Armbian Framework installer functions without building
# packages or creating a RootFS. Only the exact functions under test are sourced.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
APT_INSTALL="$ROOT/.test-framework/lib/functions/rootfs/apt-install.sh"
EXTENSION_MANAGER="$ROOT/.test-framework/lib/functions/general/extensions.sh"
KERNEL_DEBS="$ROOT/.test-framework/lib/functions/compilation/kernel-debs.sh"
EXTENSION="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[[ -s "$APT_INSTALL" ]] || { echo "Pinned Armbian Framework apt-install.sh is missing" >&2; exit 1; }
[[ -s "$KERNEL_DEBS" ]] || { echo "Pinned Armbian Framework kernel-debs.sh is missing" >&2; exit 1; }

extract_function() {
  local function_name="$1" source_file="$2" output_file="$3"
  awk -v wanted="$function_name" '
    BEGIN { active=0; depth=0 }
    !active && $0 ~ "^function " wanted "\\(\\) \\{" { active=1 }
    active {
      print
      line=$0
      for (i=1; i<=length(line); i++) {
        char=substr(line, i, 1)
        if (char == "{") depth++
        else if (char == "}") depth--
      }
      if (depth == 0) exit
    }
    END { if (!active || depth != 0) exit 1 }
  ' "$source_file" > "$output_file"
}

extract_function install_deb_chroot "$APT_INSTALL" "$TMP/install-deb.sh"
extract_function install_artifact_deb_chroot "$APT_INSTALL" "$TMP/install-artifact-deb.sh"
extract_function call_extension_method "$EXTENSION_MANAGER" "$TMP/call-extension-method.sh"
source "$TMP/install-deb.sh"
source "$TMP/install-artifact-deb.sh"
source "$TMP/call-extension-method.sh"
source "$EXTENSION"

extract_function kernel_package_callback_linux_image "$KERNEL_DEBS" "$TMP/kernel-image-callback.sh"
extract_function kernel_package_callback_linux_headers "$KERNEL_DEBS" "$TMP/kernel-headers-callback.sh"
extract_function prepare_kernel_packaging_debs "$KERNEL_DEBS" "$TMP/prepare-kernel-packaging-debs.sh"

image_hook_line="$(grep -n 'call_extension_method "pre_package_kernel_image"' "$TMP/kernel-image-callback.sh" | cut -d: -f1)"
dtb_copy_line="$(grep -n 'INSTALL_DTBS_PATH.*package_directory' "$TMP/kernel-image-callback.sh" | cut -d: -f1)"
[[ -n "$image_hook_line" && -n "$dtb_copy_line" && "$image_hook_line" -lt "$dtb_copy_line" ]] || {
  echo "pre_package_kernel_image must run before linux-image copies DTBs" >&2
  exit 1
}

image_package_line="$(grep -n 'create_kernel_deb "linux-image-' "$TMP/prepare-kernel-packaging-debs.sh" | head -n1 | cut -d: -f1)"
dtb_package_line="$(grep -n 'create_kernel_deb "linux-dtb-' "$TMP/prepare-kernel-packaging-debs.sh" | head -n1 | cut -d: -f1)"
headers_package_line="$(grep -n 'create_kernel_deb "linux-headers-' "$TMP/prepare-kernel-packaging-debs.sh" | head -n1 | cut -d: -f1)"
[[ -n "$image_package_line" && -n "$dtb_package_line" && -n "$headers_package_line" ]] || {
  echo "Pinned Framework Kernel package order is incomplete" >&2
  exit 1
}
[[ "$image_package_line" -lt "$dtb_package_line" && "$dtb_package_line" -lt "$headers_package_line" ]] || {
  echo "Expected linux-image -> linux-dtb -> linux-headers package order" >&2
  exit 1
}

grep -Fq 'call_extension_method "pre_package_kernel_headers"' "$TMP/kernel-headers-callback.sh" || {
  echo "pre_package_kernel_headers hook is missing from pinned Framework" >&2
  exit 1
}
grep -Fq 'function pre_package_kernel_image__panther_x2_npu()' "$EXTENSION" || {
  echo "NC Stage A pre_package_kernel_image hook is not registered" >&2
  exit 1
}
grep -Fq 'function pre_package_kernel_headers__panther_x2_npu()' "$EXTENSION" || {
  echo "NC Stage B pre_package_kernel_headers hook is not registered" >&2
  exit 1
}

display_alert() { :; }
debug_dict() { :; }
write_hook_point_metadata() { :; }
get_extension_hook_stracktrace() { printf 'integration-test\\n'; }
exit_with_error() { echo "$*" >&2; return 1; }
run_host_command_logged() {
  [[ "$1" == cp ]] || { echo "unexpected host command: $*" >&2; return 90; }
  shift
  cp "$@"
}
chroot_sdcard_apt_get() {
  printf '%s\n' "$*" >> "$APT_CALLS"
  return "$APT_RESULT"
}

# Exercise Armbian's actual hook dispatcher with a caller-local variable.
initialize_extension_manager_counter=1
test_dynamic_scope() { test_dynamic_scope__assert; }
test_dynamic_scope__assert() {
  [[ "$kernel_config_source_filename" == "$expected_kernel_config" ]]
  printf 'dynamic-scope-ok\n' > "$TMP/dynamic-scope-ok"
}
run_dynamic_scope_test() {
  local kernel_config_source_filename="$TMP/selected-kernel.config"
  local expected_kernel_config="$TMP/selected-kernel.config"
  call_extension_method test_dynamic_scope
}
run_dynamic_scope_test
grep -Fxq 'dynamic-scope-ok' "$TMP/dynamic-scope-ok"

# Exercise the project's real Kernel Artifact package-registration hook.
declare -Ag artifact_map_packages=()
BRANCH=current
LINUXFAMILY=rockchip64
PANTHER_INCLUDE_NPU_SUPPORT=yes
artifact_kernel_extra_packages__panther_x2_npu
[[ "${artifact_map_packages[panther-x2-npu]:-}" == "panther-x2-npu-current-rockchip64" ]]

# Successful path: real Framework functions resolve the Artifact ID, copy the
# package into target-rootfs staging, call apt, then mark the Artifact installed.
(
  set -Eeuo pipefail
  export APT_CALLS="$TMP/apt-success.log" APT_RESULT=0
  : > "$APT_CALLS"
  export SDCARD="$TMP/rootfs-success"
  mkdir -p "$SDCARD/root"
  export DEB_STORAGE="$TMP/debs"
  mkdir -p "$DEB_STORAGE"
  printf 'test-deb-payload\n' > "$DEB_STORAGE/panther-x2-npu-test.deb"
  declare -Ag image_artifacts_debs_reversioned=(
    ["panther-x2-npu"]="panther-x2-npu-test.deb"
  )
  declare -Ag image_artifacts_debs_installed=()
  BOARD=panther-x2 RELEASE=bookworm BUILD_DESKTOP=no LINUXFAMILY=rockchip64
  PANTHER_INCLUDE_NPU_SUPPORT=yes
  post_install_kernel_debs__panther_x2_npu
  [[ "${image_artifacts_debs_installed[panther-x2-npu]:-}" == yes ]]
  [[ -s "$SDCARD/root/panther-x2-npu-test.deb" ]]
  grep -Fq 'install /root/panther-x2-npu-test.deb' "$APT_CALLS"
)

# Failure path runs in a fresh errexit-enabled process. Do not invoke the
# function inside an if/OR-list: Bash would suppress errexit in its body.
set +e
bash -Eeuo pipefail -c '
  source "$1"
  source "$2"
  source "$5"
  display_alert() { :; }
  debug_dict() { :; }
  exit_with_error() { echo "$*" >&2; return 1; }
  run_host_command_logged() { shift; cp "$@"; }
  chroot_sdcard_apt_get() { return 37; }
  export SDCARD="$3" DEB_STORAGE="$4"
  mkdir -p "$SDCARD/root"
  BOARD=panther-x2 RELEASE=bookworm BUILD_DESKTOP=no LINUXFAMILY=rockchip64
  declare -Ag image_artifacts_debs_reversioned=(["panther-x2-npu"]="panther-x2-npu-test.deb")
  declare -Ag image_artifacts_debs_installed=()
  PANTHER_INCLUDE_NPU_SUPPORT=yes
  post_install_kernel_debs__panther_x2_npu
  echo "Framework installer unexpectedly continued after APT failure" >&2
  exit 99
' _ "$TMP/install-deb.sh" "$TMP/install-artifact-deb.sh" "$TMP/rootfs-failure" "$TMP/debs" "$EXTENSION"
failure_status=$?
set -e
[[ "$failure_status" -eq 37 ]] || {
  echo "Expected native Framework install failure status 37, got $failure_status" >&2
  exit 1
}

echo "Pinned Armbian Framework native NPU installer integration tests passed."
