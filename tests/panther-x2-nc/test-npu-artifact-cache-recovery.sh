#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
FRAMEWORK="$ROOT/.test-framework/lib/functions/artifacts/artifacts-obtain.sh"
EXTENSION="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -s "$FRAMEWORK" ]] || exit 1
extract_function() {
  local name="$1" file="$2" output="$3"
  awk -v wanted="$name" '
    BEGIN { active=0; depth=0 }
    !active && $0 ~ "^function " wanted "\\(\\) \\{" { active=1 }
    active { print; line=$0
      for (i=1; i<=length(line); i++) {
        char=substr(line,i,1); if(char=="{") depth++; else if(char=="}") depth--
      }
      if(depth==0) exit
    }
    END { if(!active || depth!=0) exit 1 }
  ' "$file" > "$output"
}
for fn in artifact_is_available_in_revisioned_local_cache is_artifact_available_in_local_cache unpack_artifact_from_local_cache obtain_artifact_from_remote_cache; do
  extract_function "$fn" "$FRAMEWORK" "$TMP/$fn.sh"
  source "$TMP/$fn.sh"
done
source "$EXTENSION"
PANTHER_INCLUDE_NPU_SUPPORT=yes
display_alert() { :; }
exit_with_error() { printf 'EXPECTED-FAIL: %s\n' "$*" >&2; return 1; }
run_host_command_logged() { "$@"; }
artifact_type=deb-tar
artifact_name=linux
artifact_version=6.1.195-test
artifact_final_version_reversioned=1
artifact_final_file_basename=linux_6.1.195-test_arm64.tar
artifact_base_dir="$TMP/packages-hashed"
artifact_final_file="$artifact_base_dir/$artifact_final_file_basename"
DEB_STORAGE="$artifact_base_dir"
mkdir -p "$artifact_base_dir"
declare -Ag artifact_map_packages=(
 [linux-image]="linux-image-current-rockchip64"
 [linux-headers]="linux-headers-current-rockchip64"
 [panther-x2-npu]="panther-x2-npu-current-rockchip64"
)
declare -Ag artifact_map_debs=(
 [linux-image]="global/linux-image-current-rockchip64_6.1.195-test_arm64.deb"
 [linux-headers]="global/linux-headers-current-rockchip64_6.1.195-test_arm64.deb"
 [panther-x2-npu]="global/panther-x2-npu-current-rockchip64_6.1.195-test_arm64.deb"
)
declare -Ag artifact_map_debs_reversioned=(
 [linux-image]="${artifact_map_debs[linux-image]}"
 [linux-headers]="${artifact_map_debs[linux-headers]}"
 [panther-x2-npu]="${artifact_map_debs[panther-x2-npu]}"
)
declare -Ag image_artifacts_debs_reversioned=(
 [linux-image]="${artifact_map_debs_reversioned[linux-image]}"
 [linux-headers]="${artifact_map_debs_reversioned[linux-headers]}"
 [panther-x2-npu]="${artifact_map_debs_reversioned[panther-x2-npu]}"
)
for rel in "${artifact_map_debs[@]}"; do mkdir -p "$artifact_base_dir/$(dirname "$rel")"; done
for rel in "${artifact_map_debs_reversioned[@]}"; do printf deb > "$DEB_STORAGE/$rel"; done
artifact_is_available_in_revisioned_local_cache
[[ "$artifact_exists_in_local_reversioned_cache" == yes ]]
rm "$DEB_STORAGE/${artifact_map_debs_reversioned[panther-x2-npu]}"
artifact_is_available_in_revisioned_local_cache
[[ "$artifact_exists_in_local_reversioned_cache" == no ]]
printf npu-deb > "$DEB_STORAGE/${artifact_map_debs_reversioned[panther-x2-npu]}"

# Full local hashed cache restores every package, including NPU.
for rel in "${artifact_map_debs[@]}"; do rm -f "$artifact_base_dir/$rel"; done
printf image > "$artifact_base_dir/${artifact_map_debs[linux-image]}"
printf headers > "$artifact_base_dir/${artifact_map_debs[linux-headers]}"
printf npu > "$artifact_base_dir/${artifact_map_debs[panther-x2-npu]}"
tar -C "$artifact_base_dir" -cf "$artifact_final_file" "${artifact_map_debs[@]}"
is_artifact_available_in_local_cache
[[ "$artifact_exists_in_local_cache" == yes ]]
for rel in "${artifact_map_debs[@]}"; do rm "$artifact_base_dir/$rel"; done
is_artifact_available_in_local_cache
[[ "$artifact_exists_in_local_cache" == yes ]]
unpack_artifact_from_local_cache
for rel in "${artifact_map_debs[@]}"; do [[ -s "$artifact_base_dir/$rel" ]]; done
declare -Ag image_artifacts_debs_installed=()
install_artifact_deb_chroot() {
 local rel="${image_artifacts_debs_reversioned[$1]}"
 [[ -s "$DEB_STORAGE/$rel" ]] || return 41
 printf '%s\n' "$1" >> "$TMP/installed.log"
}
post_install_kernel_debs__panther_x2_npu
grep -Fxq panther-x2-npu "$TMP/installed.log"

# Incomplete local tar must be rejected by the project's pre-install guard.
for rel in "${artifact_map_debs[@]}"; do rm -f "$artifact_base_dir/$rel"; done
printf image > "$artifact_base_dir/${artifact_map_debs[linux-image]}"
printf headers > "$artifact_base_dir/${artifact_map_debs[linux-headers]}"
tar -C "$artifact_base_dir" -cf "$artifact_final_file" "${artifact_map_debs[linux-image]}" "${artifact_map_debs[linux-headers]}"
rm "$artifact_base_dir/${artifact_map_debs[linux-image]}" "$artifact_base_dir/${artifact_map_debs[linux-headers]}"
unpack_artifact_from_local_cache
if post_install_kernel_debs__panther_x2_npu; then echo "partial local cache unexpectedly installed NPU" >&2; exit 1; fi

# Remote cache download: complete tar succeeds; incomplete tar fails closed.
artifact_full_oci_target="example.invalid/kernel:6.1.195-test"
artifact_full_oci_pull_target="$artifact_full_oci_target"
oci_pull_file() {
 local target="$1" pull_target="$2" destination="$3" basename="$4"
 [[ "$target" == "$artifact_full_oci_target" ]]
 mkdir -p "$destination"
 tar -C "$TMP/remote-payload" -cf "$destination/$basename" .
}
is_artifact_available_in_local_cache() {
 artifact_exists_in_local_cache=no
 [[ -f "$artifact_final_file" ]] && artifact_exists_in_local_cache=yes
}
mkdir -p "$TMP/remote-payload/global"
printf image > "$TMP/remote-payload/${artifact_map_debs[linux-image]}"
printf headers > "$TMP/remote-payload/${artifact_map_debs[linux-headers]}"
printf npu > "$TMP/remote-payload/${artifact_map_debs[panther-x2-npu]}"
obtain_artifact_from_remote_cache
unpack_artifact_from_local_cache
for rel in "${artifact_map_debs[@]}"; do [[ -s "$artifact_base_dir/$rel" ]]; done
: > "$TMP/installed.log"
post_install_kernel_debs__panther_x2_npu
grep -Fxq panther-x2-npu "$TMP/installed.log"

rm -rf "$TMP/remote-payload"; mkdir -p "$TMP/remote-payload/global"
printf image > "$TMP/remote-payload/${artifact_map_debs[linux-image]}"
printf headers > "$TMP/remote-payload/${artifact_map_debs[linux-headers]}"
rm -f "$artifact_final_file"
obtain_artifact_from_remote_cache
for rel in "${artifact_map_debs[@]}"; do rm -f "$artifact_base_dir/$rel"; done
unpack_artifact_from_local_cache
: > "$TMP/installed.log"
if post_install_kernel_debs__panther_x2_npu; then echo "partial remote cache unexpectedly installed NPU" >&2; exit 1; fi
[[ ! -s "$TMP/installed.log" ]]
echo "Panther X2 complete Kernel Artifact cache recovery tests passed."
