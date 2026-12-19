#!/usr/bin/env bash
# Exercise Armbian's real obtain_complete_artifact orchestration with isolated DEB fixtures.
# No kernel build, OCI network access, APT, RootFS, or hardware is involved.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
FRAMEWORK="$ROOT/.test-framework/lib/functions/artifacts/artifacts-obtain.sh"
REVERSION="$ROOT/.test-framework/lib/functions/artifacts/artifacts-reversion.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

extract_function() {
  local name="$1" file="$2" output="$3"
  awk -v wanted="$name" '
    BEGIN { active=0; depth=0 }
    !active && $0 ~ "^function " wanted "\\(\\) \\{" { active=1 }
    active {
      print
      line=$0
      for (i=1; i<=length(line); i++) {
        char=substr(line,i,1)
        if(char=="{") depth++
        else if(char=="}") depth--
      }
      if(depth==0) exit
    }
    END { if(!active || depth!=0) exit 1 }
  ' "$file" > "$output"
}
[[ -s "$FRAMEWORK" && -s "$REVERSION" ]] || exit 1
extract_function obtain_complete_artifact "$FRAMEWORK" "$TMP/obtain.sh"
extract_function artifact_is_available_in_revisioned_local_cache "$FRAMEWORK" "$TMP/rev-cache.sh"
extract_function is_artifact_available_in_local_cache "$FRAMEWORK" "$TMP/hash-cache.sh"
extract_function unpack_artifact_from_local_cache "$FRAMEWORK" "$TMP/unpack.sh"
source "$TMP/obtain.sh"
source "$TMP/rev-cache.sh"
source "$TMP/hash-cache.sh"
source "$TMP/unpack.sh"
source "$REVERSION"
artifact_is_available_in_local_cache() { is_artifact_available_in_local_cache; }

SRC="$TMP"
PACKAGES_HASHED_STORAGE="$TMP/packages-hashed"
DEB_STORAGE="$TMP/deb-storage"
REVISION=25.11.1
ARTIFACT_IGNORE_CACHE=no
CONFIG_DEFS_ONLY=no
deploy_to_remote=no
KEEP_HASHED_DEB_ARTIFACTS=no
SHOW_DEBUG=no
OCI_TARGET_BASE=""
mkdir -p "$PACKAGES_HASHED_STORAGE" "$DEB_STORAGE"

display_alert() { :; }
debug_var() { :; }
debug_dict() { :; }
github_actions_add_output() { :; }
do_with_logging() { "$@"; }
exit_with_error() { echo "EXPECTED-FAIL: $*" >&2; return 1; }
run_host_command_logged() { "$@"; }
artifact_get_default_oci_target() { artifact_oci_target_base="example.invalid/panther"; }
artifact_calculate_reversioning_hash() { artifact_reversioning_hash="abcd1234"; }
artifact_prepare_version() {
  artifact_name=kernel-rockchip64-current
  artifact_type=deb-tar
  artifact_version=6.1.195-test
  artifact_version_reason="isolated orchestration fixture"
  artifact_final_version_reversioned="$REVISION"
  artifact_deb_repo=global
  artifact_deb_arch=arm64
  artifact_map_packages=(
    [linux-image]=linux-image-current-rockchip64
    [linux-headers]=linux-headers-current-rockchip64
    [panther-x2-npu]=panther-x2-npu-current-rockchip64
  )
}
artifact_is_available_in_remote_cache() { artifact_exists_in_remote_cache=no; }
artifact_obtain_from_remote_cache() { echo "Remote cache must not be used in this local-only test" >&2; return 90; }
artifact_build_from_sources() { printf "Unexpected source build: local_reversioned=%s local_hashed=%s remote=%s final=%s version=%s\\n" "${artifact_exists_in_local_reversioned_cache:-unset}" "${artifact_exists_in_local_cache:-unset}" "${artifact_exists_in_remote_cache:-unset}" "${artifact_final_file:-unset}" "${artifact_version:-unset}" >&2; return 91; }
artifact_deploy_to_remote_cache() { return 92; }
prepare_temp_dir_in_workdir_and_schedule_cleanup() {
  local prefix="$1"
  local -n cleanup_ref="$2"
  local -n unpack_ref="$3"
  cleanup_ref="test-${prefix}"
  unpack_ref="$TMP/work-${prefix}"
  mkdir -p "$unpack_ref"
}
done_with_temp_dir() {
  local old_dir="$unpack_dir"
  cd "$SRC"
  rm -rf "$old_dir"
}

make_deb() {
  local package="$1" version="$2" payload="$3" output="$4" original_hash="${5:-}"
  local build="$TMP/build-$package"
  mkdir -p "$build/control" "$build/data/usr/share/panther-orchestration"
  cat > "$build/control/control" <<EOF
Package: $package
Version: $version
Architecture: arm64
Description: isolated Armbian orchestration fixture
EOF
  if [[ -n "$original_hash" ]]; then
    printf "Armbian-Original-Hash: %s\\n" "$original_hash" >> "$build/control/control"
  fi
  printf '%s\n' "$payload" > "$build/data/usr/share/panther-orchestration/payload.txt"
  (cd "$build/control" && tar cf "$build/control.tar" .)
  (cd "$build/data" && tar cf "$build/data.tar" .)
  printf '2.0\n' > "$build/debian-binary"
  mkdir -p "$(dirname "$output")"
  (cd "$build" && ar rcs "$output" debian-binary control.tar data.tar)
}

prepare_hashed_tar() {
  local version="$1"
  local base="$PACKAGES_HASHED_STORAGE"
  mkdir -p "$base/global"
  make_deb linux-image-current-rockchip64 "$version" image-payload "$base/global/linux-image-current-rockchip64_${version}_arm64.deb"
  make_deb linux-headers-current-rockchip64 "$version" headers-payload "$base/global/linux-headers-current-rockchip64_${version}_arm64.deb"
  make_deb panther-x2-npu-current-rockchip64 "$version" npu-payload "$base/global/panther-x2-npu-current-rockchip64_${version}_arm64.deb"
  tar -C "$base" -cf "$base/kernel-rockchip64-current_${version}_arm64.tar" \
    "global/linux-image-current-rockchip64_${version}_arm64.deb" \
    "global/linux-headers-current-rockchip64_${version}_arm64.deb" \
    "global/panther-x2-npu-current-rockchip64_${version}_arm64.deb"
  rm "$base/global/"*"_${version}_arm64.deb"
}

verify_reversioned_set() {
  local version="$1"
  for package in linux-image-current-rockchip64 linux-headers-current-rockchip64 panther-x2-npu-current-rockchip64; do
    local output="$DEB_STORAGE/${package}_${REVISION}_arm64__${version}.deb"
    [[ -s "$output" ]]
    local control
    control="$(ar p "$output" control.tar | tar -xOf - ./control)"
    grep -Fxq "Package: $package" <<<"$control"
    grep -Fxq "Version: $REVISION" <<<"$control"
    grep -Fxq "Armbian-Original-Hash: $version" <<<"$control"
    grep -Fxq './usr/share/panther-orchestration/payload.txt' < <(ar p "$output" data.tar | tar -tf -)
  done
}

# Case 1: a complete reversioned local cache is a hit. The full native orchestrator
# must not build, unpack hashed packages, or run reversioning over the existing set.
rm -rf "$DEB_STORAGE" "$PACKAGES_HASHED_STORAGE"
mkdir -p "$DEB_STORAGE/global"
version="6.1.195-test-Rabcd"
for package in linux-image-current-rockchip64 linux-headers-current-rockchip64 panther-x2-npu-current-rockchip64; do
  make_deb "$package" "$REVISION" "preversioned-$package" "$DEB_STORAGE/${package}_${REVISION}_arm64__${version}.deb" "$version"
done
obtain_complete_artifact
[[ "$artifact_exists_in_local_reversioned_cache" == yes ]]
[[ "$artifact_exists_in_local_cache" == undetermined ]]
[[ ! -e "$artifact_final_file" ]]
[[ ! -e "$PACKAGES_HASHED_STORAGE/global" ]]

# A missing NPU member invalidates the whole reversioned cache. With a complete
# hashed deb-tar present, the same native orchestrator must restore and re-version
# all three packages, then remove the hashed inputs as the Framework normally does.
rm "$DEB_STORAGE/panther-x2-npu-current-rockchip64_${REVISION}_arm64__${version}.deb"
prepare_hashed_tar "$version"
obtain_complete_artifact
[[ "$artifact_exists_in_local_reversioned_cache" == no ]]
[[ "$artifact_exists_in_local_cache" == yes ]]
echo "ORCHESTRATION: reversioned outputs generated; checking package metadata and payloads"
verify_reversioned_set "$version"
echo "ORCHESTRATION: package metadata and payloads verified"
# The two pre-existing reversioned members are trusted and skipped, so their
# restored hashed counterparts remain; only the missing NPU member is re-versioned
# and its hashed source is removed by the native helper.
[[ -s "$PACKAGES_HASHED_STORAGE/global/linux-image-current-rockchip64_${version}_arm64.deb" ]]
[[ -s "$PACKAGES_HASHED_STORAGE/global/linux-headers-current-rockchip64_${version}_arm64.deb" ]]
[[ ! -e "$PACKAGES_HASHED_STORAGE/global/panther-x2-npu-current-rockchip64_${version}_arm64.deb" ]]
echo "ORCHESTRATION: reversioned cache hits preserved; only NPU hashed source consumed"
[[ ! -e "$artifact_final_file" ]]
echo "ORCHESTRATION: hashed tar removed"

echo "Pinned Armbian obtain_complete_artifact orchestration tests passed."
