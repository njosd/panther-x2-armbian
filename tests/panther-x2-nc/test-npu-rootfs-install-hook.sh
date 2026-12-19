#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
EXTENSION="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# NPU disabled: the hook is a no-op and never calls the package installer.
(
  source "$EXTENSION"
  declare -Ag image_artifacts_debs_reversioned=()
  PANTHER_INCLUDE_NPU_SUPPORT="no"
  install_artifact_deb_chroot() { echo "unexpected install" > "$TMP/opt-out-called"; }
  post_install_kernel_debs__panther_x2_npu
)
test ! -e "$TMP/opt-out-called"

# NPU enabled without the registered Kernel Artifact DEB must fail closed.
(
  source "$EXTENSION"
  declare -Ag image_artifacts_debs_reversioned=()
  PANTHER_INCLUDE_NPU_SUPPORT="yes"
  exit_with_error() { printf '%s\n' "$*" >&2; return 1; }
  install_artifact_deb_chroot() { echo "unexpected install" > "$TMP/missing-called"; }
  if post_install_kernel_debs__panther_x2_npu; then
    echo "missing NPU DEB unexpectedly passed" >&2
    exit 1
  fi
)
test ! -e "$TMP/missing-called"

test ! -e "$TMP/missing-called"

# With an Artifact map entry but no restored DEB on disk, fail before installer.
(
  source "$EXTENSION"
  declare -Ag image_artifacts_debs_reversioned=(["panther-x2-npu"]="missing-npu.deb")
  PANTHER_INCLUDE_NPU_SUPPORT="yes"
  DEB_STORAGE="$TMP/debs-missing"
  mkdir -p "$DEB_STORAGE"
  exit_with_error() { printf '%s\\n' "$*" >&2; return 1; }
  install_artifact_deb_chroot() { echo "unexpected install" > "$TMP/missing-file-called"; }
  if post_install_kernel_debs__panther_x2_npu; then
    echo "missing restored NPU DEB unexpectedly passed" >&2
    exit 1
  fi
)
test ! -e "$TMP/missing-file-called"

# With the exact Artifact ID and a real staged DEB, call Armbian's native install helper.
(
  source "$EXTENSION"
  declare -Ag image_artifacts_debs_reversioned=(["panther-x2-npu"]="panther-x2-npu-legacy-rockchip64.deb")
  PANTHER_INCLUDE_NPU_SUPPORT="yes"
  DEB_STORAGE="$TMP/debs-present"
  mkdir -p "$DEB_STORAGE"
  printf 'npu-deb' > "$DEB_STORAGE/panther-x2-npu-legacy-rockchip64.deb"
  install_artifact_deb_chroot() { printf '%s\n' "$1" > "$TMP/installed-id"; }
  post_install_kernel_debs__panther_x2_npu
)
grep -Fxq 'panther-x2-npu' "$TMP/installed-id"

# Native installer failures must propagate; the hook must not hide them.
(
  source "$EXTENSION"
  declare -Ag image_artifacts_debs_reversioned=(["panther-x2-npu"]="panther-x2-npu-legacy-rockchip64.deb")
  PANTHER_INCLUDE_NPU_SUPPORT="yes"
  DEB_STORAGE="$TMP/debs-failure"
  mkdir -p "$DEB_STORAGE"
  printf 'npu-deb' > "$DEB_STORAGE/panther-x2-npu-legacy-rockchip64.deb"
  install_artifact_deb_chroot() { return 37; }
  if post_install_kernel_debs__panther_x2_npu; then
    echo "native installer failure was swallowed" >&2
    exit 1
  else
    status=$?
    [[ "$status" -eq 37 ]]
  fi
)

echo "Panther X2 NPU RootFS installation hook tests passed."
