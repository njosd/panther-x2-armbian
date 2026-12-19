#!/usr/bin/env bash
# Exercise the pinned Armbian artifact_kernel_prepare_version() with the real
# Panther NPU version/package hooks. All build/toolchain operations are stubbed.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
FRAMEWORK="$ROOT/.test-framework/lib/functions/artifacts/artifact-kernel.sh"
KERNEL_CONFIG_FRAMEWORK="$ROOT/.test-framework/lib/functions/compilation/kernel-config.sh"
EXTENSION="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[[ -s "$FRAMEWORK" && -s "$KERNEL_CONFIG_FRAMEWORK" && -s "$EXTENSION" ]] || {
  echo "Pinned Framework source or Panther NPU extension is missing" >&2
  exit 1
}

run_case() {
  local case_name="$1" control_marker="$2" userpatches="$TMP/$1"
  mkdir -p "$userpatches/extensions" "$userpatches/panther-x2-npu/dts" \
    "$userpatches/kernel/panther-x2-test" "$userpatches/config/kernel" \
    "$TMP/tools-$case_name" "$ROOT/.test-framework/patch/kernel/panther-x2-test"
  cp "$EXTENSION" "$userpatches/extensions/panther-x2-npu.sh"
  printf 'builder input fixture\n' > "$userpatches/panther-x2-npu/build-npu-package.sh"
  printf 'Package: panther-x2-npu-current-rockchip64\nFixture: %s\n' "$control_marker" > "$userpatches/panther-x2-npu/control"
  git -C "$ROOT/.test-framework" rev-parse HEAD > "$userpatches/panther-x2-npu/armbian-framework-commit.txt"
  git -C "$ROOT" rev-parse HEAD > "$userpatches/panther-x2-npu/system-repo-commit.txt"
  cp "$ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-overlay.dts" "$userpatches/panther-x2-npu/dts/"
  cp "$ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-iommu-overlay.dts" "$userpatches/panther-x2-npu/dts/"
  cp "$ROOT/config/armbian/dts/panther-x2/rk3566-rknpu-opp-overlay.dts" "$userpatches/panther-x2-npu/dts/"
  printf 'CONFIG_TEST=y\n' > "${userpatches}/config/kernel/panther-x2-test.config"

  # The version hook only needs tool identity/version output, not actual tools.
  for tool in make cpp dtc fdtoverlay fdtget modinfo ld ar clang; do
    cat > "$TMP/tools-$case_name/$tool" <<'TOOL'
#!/usr/bin/env bash
echo "fixture-tool 1.0"
TOOL
    chmod +x "$TMP/tools-$case_name/$tool"
  done

  CASE_USERPATCHES="$userpatches" CASE_TOOLS="$TMP/tools-$case_name" bash -c '
    set -Eeuo pipefail
    ROOT="$1"
    FRAMEWORK="$2"
    KERNEL_CONFIG_FRAMEWORK="$3"
    EXTENSION="$4"
    export PATH="$CASE_TOOLS:$PATH"
    source "$FRAMEWORK"
    source "$KERNEL_CONFIG_FRAMEWORK"
    source "$EXTENSION"

    SRC="$ROOT/.test-framework"
    USERPATCHES_PATH="$CASE_USERPATCHES"
    PANTHER_INCLUDE_NPU_SUPPORT=yes
    PANTHER_KERNEL_COMMIT=0123456789abcdef0123456789abcdef01234567
    PANTHER_DTS_CHOICE=kernel_default
    ARCH=arm64
    ARCHITECTURE=arm64
    BRANCH=current
    LINUXFAMILY=rockchip64
    LINUXCONFIG=panther-x2-test
    KERNELPATCHDIR=panther-x2-test
    KERNEL_MAJOR_MINOR=6.1
    KERNELSOURCE=https://example.invalid/kernel.git
    KERNELBRANCH=commit:0123456789abcdef0123456789abcdef01234567
    KERNEL_COMPILER=clang
    KERNEL_GIT_CACHE_TTL=3600
    KERNEL_INSTALL_TYPE=kernel
    KERNEL_IMAGE_TYPE=Image
    KERNEL_EXTRA_TARGETS=""
    KERNEL_HAS_WORKING_HEADERS=yes
    KERNEL_DTB_ONLY=no
    KERNEL_BUILD_DTBS=yes
    KERNEL_SKIP_MAKEFILE_VERSION=no
    KERNEL_CONFIGURE=no
    CREATE_PATCHES=no
    EXTRAWIFI=no
    NAME_KERNEL=""
    SRC_LOADADDR=""
    KERNEL_DO_STUBBLE=no
    declare -ga EXTRA_STUBBLE_DEVICETREES=()
    BOOT_FDT_FILE=rockchip/rk3566-panther-x2.dtb
    MAINTAINER="Panther X2 test"
    MAINTAINERMAIL="test@example.invalid"
    export SRC USERPATCHES_PATH

    mkdir -p "$SRC/patch/kernel/$KERNELPATCHDIR" "$USERPATCHES_PATH/kernel/$KERNELPATCHDIR"
    : > "$SRC/patch/kernel/$KERNELPATCHDIR/placeholder"

    debug_var() { :; }
    display_alert() { :; }
    exit_with_error() { echo "$*" >&2; return 1; }
    obtain_kernel_git_info_and_makefile() {
      GIT_INFO_KERNEL[SHA1]=0123456789abcdef0123456789abcdef01234567
      GIT_INFO_KERNEL[MAKEFILE_VERSION]=6.1.195-test
      GIT_INFO_KERNEL[MAKEFILE_FULL_VERSION]=6.1.195
      GIT_INFO_KERNEL[MAKEFILE_CODENAME]=test
      declare -g -r KERNEL_GIT_SHA1=0123456789abcdef0123456789abcdef01234567
    }
    calculate_hash_for_all_files_in_dirs() {
      hash_files="$(find "$@" -type f -print0 2>/dev/null | sort -z | xargs -0 -r sha256sum | sha256sum | awk "{print \$1}")"
    }
    calculate_hash_for_files() { hash_files="$(sha256sum "$1" | awk "{print \$1}")"; }
    call_extensions_kernel_config() { :; }
    kernel_config_canonicalize_modifications() { :; }
    kernel_config_drop_modifications_matching_file() { :; }
    calculate_hash_for_variables() {
      hash_variables="$(printf "%s\\n" "$@" | sha256sum | awk "{print \$1}")"
    }
    dump_extension_method_sources_functions() { printf "fixture-extension-hook-source"; }
    calculate_hash_for_bash_deb_artifact() { hash_files="$(printf "fixture-framework-bash" | sha256sum | awk "{print \$1}")"; }
    declare -gA artifact_map_packages=()
    call_extension_method() {
      case "$1" in
        artifact_kernel_version_parts) artifact_kernel_version_parts__panther_x2_npu ;;
        artifact_kernel_extra_packages) artifact_kernel_extra_packages__panther_x2_npu ;;
        *) echo "Unexpected Framework hook: $1" >&2; return 1 ;;
      esac
    }

    artifact_kernel_prepare_version
    [[ -n "${artifact_version:-}" ]]
    [[ -n "${artifact_map_packages[panther-x2-npu]:-}" ]]
    [[ "${artifact_version_parts[N]:-}" =~ ^[0-9a-f]{32}$ ]]
    [[ "$artifact_version" == *"-N${artifact_version_parts[N]}"* ]]
    [[ -s "$USERPATCHES_PATH/panther-x2-npu/input-identity-manifest.txt" ]]
    [[ -s "$USERPATCHES_PATH/panther-x2-npu/input-identity.sha256" ]]
    printf "%s|%s|%s\\n" "$artifact_version" "${artifact_version_parts[N]}" "${artifact_map_packages[panther-x2-npu]}"
  ' _ "$ROOT" "$FRAMEWORK" "$KERNEL_CONFIG_FRAMEWORK" "$EXTENSION"
}

first="$(run_case first control-generation-A)"
second="$(run_case second control-generation-B)"
[[ "$first" != "$second" ]] || {
  echo "Changing the NPU control input did not change the Kernel Artifact version" >&2
  exit 1
}
IFS='|' read -r first_version first_npu_digest first_package <<< "$first"
IFS='|' read -r second_version second_npu_digest second_package <<< "$second"
[[ "$first_package" == "panther-x2-npu-current-rockchip64" ]]
[[ "$second_package" == "$first_package" ]]
[[ "$first_npu_digest" != "$second_npu_digest" ]]
[[ "$first_version" != "$second_version" ]]
echo "Pinned artifact_kernel_prepare_version + Panther NPU identity/package registration tests passed."
echo "NPU input changes alter the native Kernel Artifact version and package mapping is registered."
