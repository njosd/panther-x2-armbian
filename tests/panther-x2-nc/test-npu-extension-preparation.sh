#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PREPARE="$ROOT/scripts/panther-x2-nc/prepare-npu-extension.sh"
NPU_BUILDER="$ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh"
NPU_CONTROL="$ROOT/scripts/panther-x2-nc/npu-package/control"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for script in \
  "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh" \
  "$NPU_BUILDER" \
  "$PREPARE"; do
  bash -n "$script"
done

grep -Fq 'fdtoverlay -i "$npu_base_dtb"' "$NPU_BUILDER"
grep -Fq 'rk3566-rknpu-overlay.dtbo' "$NPU_BUILDER"
grep -Fq 'rk3566-rknpu-iommu-overlay.dtbo' "$NPU_BUILDER"
grep -Fq 'rk3566-rknpu-opp-overlay.dtbo' "$NPU_BUILDER"
grep -Fq 'Base Resource -> IOMMU -> OPP' "$NPU_BUILDER"
grep -Fq 'NPU-OVERLAY-NOTES.txt' "$NPU_BUILDER"
grep -Fq 'NPU complete input identity SHA256:' "$NPU_BUILDER"
grep -Fq 'Host build tools (paths and versions):' "$NPU_BUILDER"
grep -Fq 'Kernel source identity (KERNEL_GIT_SHA1):' "$NPU_BUILDER"
grep -Fq 'Kernel patch identity (KERNELPATCHDIR):' "$NPU_BUILDER"
grep -Fq 'Base DTB SHA256 before overlay integration:' "$NPU_BUILDER"
grep -Fq 'panther_x2_npu_read_framework_commit' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'npu_framework_commit="$(panther_x2_npu_read_framework_commit)"' "$NPU_BUILDER"
! grep -Fq 'git -C "$SRC" rev-parse HEAD' "$NPU_BUILDER"
grep -Fq 'post_install_kernel_debs__panther_x2_npu' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'kernel_patch_files_sha256=' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'kernel_config_file_sha256=' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'kernel_config_modification_identity=' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'KERNEL_CONFIGURE=yes' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'CREATE_PATCHES=yes' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'kernel_config_source_filename' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'kernel_config_modifying_hashes_reduced' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'input-identity.sha256' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'input-identity-manifest.txt' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'NPU cache identity inputs:' "$NPU_BUILDER"
grep -Fq 'panther_x2_npu_file_sha256' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'DTS choice label:' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq '0001-panther-x2-dts-a-version.patch' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'OPP voltages are reference candidates' "$NPU_CONTROL"

# The cache-key file digest must be invariant to checkout/Runner path.
(
  source "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
  mkdir -p "$TMP/path-a" "$TMP/path-b"
  printf '%s\n' 'identical NPU build input' > "$TMP/path-a/input"
  cp "$TMP/path-a/input" "$TMP/path-b/input"
  digest_a="$(panther_x2_npu_file_sha256 "$TMP/path-a/input")"
  digest_b="$(panther_x2_npu_file_sha256 "$TMP/path-b/input")"
  [[ "$digest_a" =~ ^[0-9a-f]{64}$ ]]
  [[ "$digest_a" == "$digest_b" ]]
)
grep -Fq 'PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'PANTHER_NPU_BASE_OVERLAY_SHA256="e8da211c6db335aff3294da96120ae17fb70e69755399e3df2cd7c40e8ef1418"' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'PANTHER_NPU_IOMMU_OVERLAY_SHA256="ba66453d0eb5c5ded6b2f452bf718a3b07cd80787312041d3796b45c722643ee"' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'PANTHER_NPU_OPP_OVERLAY_SHA256="253c5b9b33622e82a903b08ed25a5df45bae9b2f6d9fb12879d842c494f05f5d"' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
grep -Fq 'does not select the RK3568 IOMMU v2 driver' "$NPU_BUILDER"
grep -Fq 'does not reference the OPP table' "$NPU_BUILDER"
! grep -Eq 'PANTHER_NPU_OVERLAY_PATH|PANTHER_NPU_OVERLAY_BLOB|rk3566-rknpu\.dtbo' "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh" "$NPU_BUILDER"

make_fixture() {
  local target="$1"
  mkdir -p "$target/config/boards"
  cat > "$target/config/boards/panther-x2.conf" <<'EOF'
PANTHER_INCLUDE_NPU_SUPPORT="no"
if [[ "${PANTHER_INCLUDE_NPU_SUPPORT}" == "yes" ]]; then
  enable_extension "panther-x2-npu"
fi
EOF
  git -C "$target" init -q
  git -C "$target" config user.name "Panther X2 tests"
  git -C "$target" config user.email "panther-tests@example.invalid"
  git -C "$target" add config/boards/panther-x2.conf
  git -C "$target" commit -qm "fixture"
  FIXTURE_COMMIT="$(git -C "$target" rev-parse HEAD)"
}

enabled="$TMP/enabled"
make_fixture "$enabled"
bash "$PREPARE" "$enabled" true "$FIXTURE_COMMIT"
enabled_commit="$FIXTURE_COMMIT"
grep -Fxq 'PANTHER_INCLUDE_NPU_SUPPORT="yes"' "$enabled/config/boards/panther-x2.conf"
grep -Fq 'enable_extension "panther-x2-npu"' "$enabled/config/boards/panther-x2.conf"
test -s "$enabled/userpatches/extensions/panther-x2-npu.sh"
test -s "$enabled/userpatches/panther-x2-npu/build-npu-package.sh"
test -s "$enabled/userpatches/panther-x2-npu/control"
test -s "$enabled/userpatches/panther-x2-npu/system-repo-commit.txt"
test -s "$enabled/userpatches/panther-x2-npu/board-dts-manifest.txt"
test -s "$enabled/userpatches/panther-x2-npu/dts/rk3566-rknpu-overlay.dts"
test -s "$enabled/userpatches/panther-x2-npu/dts/rk3566-rknpu-iommu-overlay.dts"
test -s "$enabled/userpatches/panther-x2-npu/dts/rk3566-rknpu-opp-overlay.dts"
[[ "$(cat "$enabled/userpatches/panther-x2-npu/armbian-framework-commit.txt")" == "$enabled_commit" ]]
[[ "$(cat "$enabled/userpatches/panther-x2-npu/system-repo-commit.txt")" == "$(git -C "$ROOT" rev-parse HEAD)" ]]
grep -Fq 'system_repo_commit=' "$enabled/userpatches/panther-x2-npu/board-dts-manifest.txt"
grep -Fq 'e8da211c6db335aff3294da96120ae17fb70e69755399e3df2cd7c40e8ef1418' "$enabled/userpatches/panther-x2-npu/board-dts-manifest.txt"

disabled="$TMP/disabled"
make_fixture "$disabled"
bash "$PREPARE" "$disabled" false "$FIXTURE_COMMIT"
grep -Fxq 'PANTHER_INCLUDE_NPU_SUPPORT="no"' "$disabled/config/boards/panther-x2.conf"
! grep -Fq 'enable_extension "panther-x2-npu"' "$disabled/config/boards/panther-x2.conf"
test ! -e "$disabled/userpatches/extensions/panther-x2-npu.sh"
test ! -e "$disabled/userpatches/panther-x2-npu"

# Read the staged framework identity even when the Armbian source has no .git.
(
  source "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
  USERPATCHES_PATH="$enabled/userpatches"
  SRC="$TMP/src-without-git"
  mkdir -p "$SRC"
  [[ ! -e "$SRC/.git" ]]
  [[ "$(panther_x2_npu_read_framework_commit)" == "$enabled_commit" ]]
  printf '%s\n' 'not-a-commit' > "$enabled/userpatches/panther-x2-npu/armbian-framework-commit.txt"
  if panther_x2_npu_read_framework_commit >/dev/null 2>&1; then
    echo "Invalid pinned framework identity unexpectedly accepted" >&2
    exit 1
  fi
)

# Exercise the extension's opt-in artifact package registration independently
# from Armbian's build: the framework derives artifact_map_debs from this map.
(
  # shellcheck disable=SC1091
  source "$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
  BRANCH="legacy"
  LINUXFAMILY="rockchip64"
  declare -Ag artifact_map_packages=()
  declare -Ag artifact_version_parts=()
  declare -ag artifact_version_part_order=()

  PANTHER_INCLUDE_NPU_SUPPORT="no"
  artifact_kernel_version_parts__panther_x2_npu
  artifact_kernel_extra_packages__panther_x2_npu
  [[ "${#artifact_map_packages[@]}" -eq 0 ]]
  [[ "${#artifact_version_parts[@]}" -eq 0 ]]

  PANTHER_INCLUDE_NPU_SUPPORT="yes"
  artifact_kernel_extra_packages__panther_x2_npu
  [[ "${artifact_map_packages["panther-x2-npu"]}" == "panther-x2-npu-legacy-rockchip64" ]]
)

bash "$ROOT/tests/panther-x2-nc/test-npu-rootfs-install-hook.sh"

# The IOMMU page-table allocators in the pinned 6.1.195 kernel use GFP_DMA32;
# make the corresponding low-4-GiB zone an explicit, fail-closed build input.
grep -Fq -- '--enable ZONE_DMA32' "$ROOT/scripts/panther-x2-nc/prepare-armbian-build.sh"
grep -Fq "CONFIG_ZONE_DMA32=y" "$ROOT/scripts/panther-x2-nc/prepare-armbian-build.sh"
grep -Fq 'Kernel generated seed .config SHA256:' "$ROOT/scripts/panther-x2-nc/prepare-armbian-build.sh"
grep -Fq 'kernel-config.seed' "$ROOT/scripts/panther-x2-nc/prepare-armbian-build.sh"

echo "Panther X2 NPU extension preparation tests passed."
