#!/usr/bin/env bash
set -Eeuo pipefail

ARMBIAN_DIR="${1:?Armbian build directory is required}"
INCLUDE_NPU_SUPPORT="${2:?NPU support selection is required}"
ARMBIAN_COMMIT="${3:?Pinned Armbian framework commit is required}"
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
SYSTEM_DTS_DIR="$ROOT/config/armbian/dts/panther-x2"
SYSTEM_REPO_COMMIT="$(git -C "$ROOT" rev-parse HEAD)"

readonly BASE_DTS="rk3566-rknpu-overlay.dts"
readonly IOMMU_DTS="rk3566-rknpu-iommu-overlay.dts"
readonly OPP_DTS="rk3566-rknpu-opp-overlay.dts"
readonly BASE_DTS_SHA256="e8da211c6db335aff3294da96120ae17fb70e69755399e3df2cd7c40e8ef1418"
readonly IOMMU_DTS_SHA256="ba66453d0eb5c5ded6b2f452bf718a3b07cd80787312041d3796b45c722643ee"
readonly OPP_DTS_SHA256="253c5b9b33622e82a903b08ed25a5df45bae9b2f6d9fb12879d842c494f05f5d"

[[ "$SYSTEM_REPO_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "System repository commit is unavailable" >&2; exit 1; }
[[ -d "$ARMBIAN_DIR/.git" ]] || { echo "Armbian source checkout is missing" >&2; exit 1; }
[[ "$ARMBIAN_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "Pinned Armbian framework commit is invalid" >&2; exit 1; }
[[ "$(git -C "$ARMBIAN_DIR" rev-parse HEAD)" == "$ARMBIAN_COMMIT" ]] || { echo "Armbian checkout does not match the supplied pinned commit" >&2; exit 1; }

board_config="$ARMBIAN_DIR/config/boards/panther-x2.conf"
grep -Eq '^PANTHER_INCLUDE_NPU_SUPPORT="(__PANTHER_INCLUDE_NPU_SUPPORT__|yes|no)"
  echo "Panther X2 board config must contain a default PANTHER_INCLUDE_NPU_SUPPORT yes/no setting" >&2
  exit 1
}
grep -Fq 'if [[ "${PANTHER_INCLUDE_NPU_SUPPORT}" == "yes" ]]; then' "$board_config" || {
  echo "Panther X2 board config is missing the guarded NPU extension opt-in" >&2
  exit 1
}
grep -Fq 'enable_extension "panther-x2-npu"' "$board_config" || {
  echo "Panther X2 board config is missing the NPU extension declaration" >&2
  exit 1
}

case "$INCLUDE_NPU_SUPPORT" in
  true) npu_value="yes" ;;
  false) npu_value="no" ;;
  *) echo "Invalid INCLUDE_NPU_SUPPORT value: $INCLUDE_NPU_SUPPORT" >&2; exit 2 ;;
esac

if [[ "$npu_value" == "yes" ]]; then
  extension_src="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
  builder_src="$ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh"
  control_src="$ROOT/scripts/panther-x2-nc/npu-package/control"
  extension_dst="$ARMBIAN_DIR/userpatches/extensions/panther-x2-npu.sh"
  npu_input_dir="$ARMBIAN_DIR/userpatches/panther-x2-npu"
  npu_dts_dir="$npu_input_dir/dts"

  for file in "$extension_src" "$builder_src" "$control_src" \
    "$SYSTEM_DTS_DIR/$BASE_DTS" "$SYSTEM_DTS_DIR/$IOMMU_DTS" "$SYSTEM_DTS_DIR/$OPP_DTS"; do
    [[ -s "$file" ]] || { echo "Required NPU build input is missing: $file" >&2; exit 1; }
  done
  bash -n "$extension_src"
  bash -n "$builder_src"
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$BASE_DTS" | awk '{print $1}')" == "$BASE_DTS_SHA256" ]] || { echo "Panther X2 Base Resource DTS SHA256 mismatch" >&2; exit 1; }
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$IOMMU_DTS" | awk '{print $1}')" == "$IOMMU_DTS_SHA256" ]] || { echo "Panther X2 IOMMU DTS SHA256 mismatch" >&2; exit 1; }
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$OPP_DTS" | awk '{print $1}')" == "$OPP_DTS_SHA256" ]] || { echo "Panther X2 OPP DTS SHA256 mismatch" >&2; exit 1; }

  mkdir -p "$(dirname "$extension_dst")" "$npu_input_dir" "$npu_dts_dir"
  install -m 0644 "$extension_src" "$extension_dst"
  install -m 0644 "$builder_src" "$npu_input_dir/build-npu-package.sh"
  install -m 0644 "$control_src" "$npu_input_dir/control"
  install -m 0644 "$SYSTEM_DTS_DIR/$BASE_DTS" "$npu_dts_dir/$BASE_DTS"
  install -m 0644 "$SYSTEM_DTS_DIR/$IOMMU_DTS" "$npu_dts_dir/$IOMMU_DTS"
  install -m 0644 "$SYSTEM_DTS_DIR/$OPP_DTS" "$npu_dts_dir/$OPP_DTS"
  printf '%s\n' "$ARMBIAN_COMMIT" > "$npu_input_dir/armbian-framework-commit.txt"
  printf '%s\n' "$SYSTEM_REPO_COMMIT" > "$npu_input_dir/system-repo-commit.txt"
  {
    printf 'system_repo_commit=%s\n' "$SYSTEM_REPO_COMMIT"
    (cd "$npu_dts_dir" && sha256sum "$BASE_DTS" "$IOMMU_DTS" "$OPP_DTS")
  } > "$npu_input_dir/board-dts-manifest.txt"
  chmod 0644 "$npu_input_dir/armbian-framework-commit.txt" "$npu_input_dir/system-repo-commit.txt" "$npu_input_dir/board-dts-manifest.txt"

  grep -Fq 'PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"' "$extension_dst"
  grep -Fq "PANTHER_NPU_BASE_OVERLAY_SHA256=\"$BASE_DTS_SHA256\"" "$extension_dst"
  grep -Fq "PANTHER_NPU_IOMMU_OVERLAY_SHA256=\"$IOMMU_DTS_SHA256\"" "$extension_dst"
  grep -Fq "PANTHER_NPU_OPP_OVERLAY_SHA256=\"$OPP_DTS_SHA256\"" "$extension_dst"
  grep -Fq 'PANTHER_NPU_OVERLAY_ORDER="base-resource,iommu,opp-devfreq"' "$extension_dst"
fi

sed -i "s/^PANTHER_INCLUDE_NPU_SUPPORT=.*/PANTHER_INCLUDE_NPU_SUPPORT=\"$npu_value\"/" "$board_config"
grep -Fxq "PANTHER_INCLUDE_NPU_SUPPORT=\"$npu_value\"" "$board_config" || {
  echo "Failed to embed NPU selection into Panther X2 board config" >&2
  exit 1
}

if [[ "$npu_value" == "yes" ]]; then
  [[ -s "$extension_dst" && -s "$npu_input_dir/build-npu-package.sh" && -s "$npu_input_dir/control" ]]
  [[ "$(cat "$npu_input_dir/armbian-framework-commit.txt")" == "$ARMBIAN_COMMIT" ]]
  echo "Prepared opt-in Panther X2 NPU extension and pinned framework identity."
else
  echo "NPU support disabled; Panther X2 base build path remains unchanged."
fi
 "$board_config" || {
  echo "Panther X2 board config must contain a default PANTHER_INCLUDE_NPU_SUPPORT yes/no setting" >&2
  exit 1
}
grep -Fq 'if [[ "${PANTHER_INCLUDE_NPU_SUPPORT}" == "yes" ]]; then' "$board_config" || {
  echo "Panther X2 board config is missing the guarded NPU extension opt-in" >&2
  exit 1
}
grep -Fq 'enable_extension "panther-x2-npu"' "$board_config" || {
  echo "Panther X2 board config is missing the NPU extension declaration" >&2
  exit 1
}

case "$INCLUDE_NPU_SUPPORT" in
  true) npu_value="yes" ;;
  false) npu_value="no" ;;
  *) echo "Invalid INCLUDE_NPU_SUPPORT value: $INCLUDE_NPU_SUPPORT" >&2; exit 2 ;;
esac

if [[ "$npu_value" == "yes" ]]; then
  extension_src="$ROOT/scripts/panther-x2-nc/armbian/panther-x2-npu.sh"
  builder_src="$ROOT/scripts/panther-x2-nc/armbian/build-npu-package.sh"
  control_src="$ROOT/scripts/panther-x2-nc/npu-package/control"
  extension_dst="$ARMBIAN_DIR/userpatches/extensions/panther-x2-npu.sh"
  npu_input_dir="$ARMBIAN_DIR/userpatches/panther-x2-npu"
  npu_dts_dir="$npu_input_dir/dts"

  for file in "$extension_src" "$builder_src" "$control_src" \
    "$SYSTEM_DTS_DIR/$BASE_DTS" "$SYSTEM_DTS_DIR/$IOMMU_DTS" "$SYSTEM_DTS_DIR/$OPP_DTS"; do
    [[ -s "$file" ]] || { echo "Required NPU build input is missing: $file" >&2; exit 1; }
  done
  bash -n "$extension_src"
  bash -n "$builder_src"
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$BASE_DTS" | awk '{print $1}')" == "$BASE_DTS_SHA256" ]] || { echo "Panther X2 Base Resource DTS SHA256 mismatch" >&2; exit 1; }
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$IOMMU_DTS" | awk '{print $1}')" == "$IOMMU_DTS_SHA256" ]] || { echo "Panther X2 IOMMU DTS SHA256 mismatch" >&2; exit 1; }
  [[ "$(sha256sum "$SYSTEM_DTS_DIR/$OPP_DTS" | awk '{print $1}')" == "$OPP_DTS_SHA256" ]] || { echo "Panther X2 OPP DTS SHA256 mismatch" >&2; exit 1; }

  mkdir -p "$(dirname "$extension_dst")" "$npu_input_dir" "$npu_dts_dir"
  install -m 0644 "$extension_src" "$extension_dst"
  install -m 0644 "$builder_src" "$npu_input_dir/build-npu-package.sh"
  install -m 0644 "$control_src" "$npu_input_dir/control"
  install -m 0644 "$SYSTEM_DTS_DIR/$BASE_DTS" "$npu_dts_dir/$BASE_DTS"
  install -m 0644 "$SYSTEM_DTS_DIR/$IOMMU_DTS" "$npu_dts_dir/$IOMMU_DTS"
  install -m 0644 "$SYSTEM_DTS_DIR/$OPP_DTS" "$npu_dts_dir/$OPP_DTS"
  printf '%s\n' "$ARMBIAN_COMMIT" > "$npu_input_dir/armbian-framework-commit.txt"
  printf '%s\n' "$SYSTEM_REPO_COMMIT" > "$npu_input_dir/system-repo-commit.txt"
  {
    printf 'system_repo_commit=%s\n' "$SYSTEM_REPO_COMMIT"
    (cd "$npu_dts_dir" && sha256sum "$BASE_DTS" "$IOMMU_DTS" "$OPP_DTS")
  } > "$npu_input_dir/board-dts-manifest.txt"
  chmod 0644 "$npu_input_dir/armbian-framework-commit.txt" "$npu_input_dir/system-repo-commit.txt" "$npu_input_dir/board-dts-manifest.txt"

  grep -Fq 'PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"' "$extension_dst"
  grep -Fq "PANTHER_NPU_BASE_OVERLAY_SHA256=\"$BASE_DTS_SHA256\"" "$extension_dst"
  grep -Fq "PANTHER_NPU_IOMMU_OVERLAY_SHA256=\"$IOMMU_DTS_SHA256\"" "$extension_dst"
  grep -Fq "PANTHER_NPU_OPP_OVERLAY_SHA256=\"$OPP_DTS_SHA256\"" "$extension_dst"
  grep -Fq 'PANTHER_NPU_OVERLAY_ORDER="base-resource,iommu,opp-devfreq"' "$extension_dst"
fi

sed -i "s/^PANTHER_INCLUDE_NPU_SUPPORT=.*/PANTHER_INCLUDE_NPU_SUPPORT=\"$npu_value\"/" "$board_config"
grep -Fxq "PANTHER_INCLUDE_NPU_SUPPORT=\"$npu_value\"" "$board_config" || {
  echo "Failed to embed NPU selection into Panther X2 board config" >&2
  exit 1
}

if [[ "$npu_value" == "yes" ]]; then
  [[ -s "$extension_dst" && -s "$npu_input_dir/build-npu-package.sh" && -s "$npu_input_dir/control" ]]
  [[ "$(cat "$npu_input_dir/armbian-framework-commit.txt")" == "$ARMBIAN_COMMIT" ]]
  echo "Prepared opt-in Panther X2 NPU extension and pinned framework identity."
else
  echo "NPU support disabled; Panther X2 base build path remains unchanged."
fi
