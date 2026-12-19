#!/usr/bin/env bash
# Exercise pinned Armbian Framework installer functions without building
# packages or creating a RootFS. Only the exact functions under test are sourced.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
APT_INSTALL="$ROOT/.test-framework/lib/functions/rootfs/apt-install.sh"
EXTENSION="$ROOT/scripts/panther-x2-nb/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[[ -s "$APT_INSTALL" ]] || { echo "Pinned Armbian Framework apt-install.sh is missing" >&2; exit 1; }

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
source "$TMP/install-deb.sh"
source "$TMP/install-artifact-deb.sh"
source "$EXTENSION"

display_alert() { :; }
debug_dict() { :; }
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
