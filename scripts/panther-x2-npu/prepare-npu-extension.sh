#!/usr/bin/env bash
set -Eeuo pipefail

ARMBIAN_DIR="${1:?Armbian build directory is required}"
INCLUDE_NPU_SUPPORT="${2:?NPU support selection is required}"
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"

[[ -d "$ARMBIAN_DIR/.git" ]] || { echo "Armbian source checkout is missing" >&2; exit 1; }
board_config="$ARMBIAN_DIR/config/boards/panther-x2.conf"
framework_commit="$(git -C "$ARMBIAN_DIR" rev-parse HEAD)"
[[ "$framework_commit" =~ ^[0-9a-f]{40}$ ]] || {
  echo "Unable to resolve the checked-out Armbian framework commit" >&2
  exit 1
}
grep -q '__PANTHER_INCLUDE_NPU_SUPPORT__' "$board_config" || {
  echo "Panther X2 board config NPU selection placeholder is missing" >&2
  exit 1
}

case "$INCLUDE_NPU_SUPPORT" in
  true)
    npu_value="yes"
    extension_src="$ROOT/scripts/panther-x2-npu/armbian/panther-x2-npu.sh"
    builder_src="$ROOT/scripts/panther-x2-npu/armbian/build-npu-package.sh"
    control_src="$ROOT/scripts/panther-x2-npu/npu-package/control"
    runtime_helper_src="$ROOT/scripts/panther-x2-npu/acquire-rknn-runtime.sh"
    smoke_source_src="$ROOT/scripts/panther-x2-npu/rknn-api-smoke-test.c"
    smoke_build_src="$ROOT/scripts/panther-x2-npu/build-rknn-smoke-test.sh"
    smoke_run_src="$ROOT/scripts/panther-x2-npu/run-rknn-smoke-test.sh"
    model_prepare_src="$ROOT/scripts/panther-x2-npu/prepare-mobilenetv2-int8.sh"
    model_convert_src="$ROOT/scripts/panther-x2-npu/convert-mobilenetv2-int8.py"
    extension_dst="$ARMBIAN_DIR/userpatches/extensions/panther-x2-npu.sh"
    npu_input_dir="$ARMBIAN_DIR/userpatches/panther-x2-npu"
    framework_commit_file="$npu_input_dir/armbian-framework-commit"

    for file in "$extension_src" "$builder_src" "$control_src" "$runtime_helper_src" "$smoke_source_src" "$smoke_build_src" "$smoke_run_src" "$model_prepare_src" "$model_convert_src"; do
      [[ -s "$file" ]] || { echo "Required NPU build input is missing: $file" >&2; exit 1; }
    done
    bash -n "$extension_src"
    bash -n "$builder_src"
    mkdir -p "$(dirname "$extension_dst")" "$npu_input_dir"
    install -m 0644 "$extension_src" "$extension_dst"
    install -m 0644 "$builder_src" "$npu_input_dir/build-npu-package.sh"
    install -m 0644 "$control_src" "$npu_input_dir/control"
    install -m 0755 "$runtime_helper_src" "$npu_input_dir/acquire-rknn-runtime.sh"
    bash -n "$runtime_helper_src"
    bash -n "$smoke_build_src"
    bash -n "$smoke_run_src"
    bash -n "$model_prepare_src"
    python3 -m py_compile "$model_convert_src"
    install -m 0755 "$model_prepare_src" "$npu_input_dir/prepare-mobilenetv2-int8.sh"
    install -m 0644 "$model_convert_src" "$npu_input_dir/convert-mobilenetv2-int8.py"
    install -m 0644 "$smoke_source_src" "$npu_input_dir/rknn-api-smoke-test.c"
    install -m 0755 "$smoke_build_src" "$npu_input_dir/build-rknn-smoke-test.sh"
    install -m 0755 "$smoke_run_src" "$npu_input_dir/run-rknn-smoke-test.sh"
    printf '%s\n' "$framework_commit" > "$framework_commit_file"
    chmod 0644 "$framework_commit_file"

    grep -Fq 'enable_extension "panther-x2-npu"' "$board_config" || {
      echo "Panther X2 board config does not enable the NPU extension" >&2
      exit 1
    }
    grep -Fq 'PANTHER_NPU_SOURCE_COMMIT="30c0facabe8a7bd44dfa821bdc9b034c53b8483a"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_BASE_OVERLAY_PATH="dts/rk3566-rknpu-overlay.dts"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_IOMMU_OVERLAY_PATH="dts/rk3566-rknpu-iommu-overlay.dts"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_OPP_OVERLAY_PATH="dts/rk3566-rknpu-opp-overlay.dts"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_BASE_OVERLAY_BLOB="5c5183de4ae88cb1e85d28485c31ad977d4fe9e2"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_IOMMU_OVERLAY_BLOB="19d553813b6c10b4020373ef26d5d19b180f4dcf"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_OPP_OVERLAY_BLOB="94d53ff6e229d92257d06f64233d1b58a4567b5f"' "$extension_dst"
    grep -Fq 'PANTHER_NPU_OVERLAY_ORDER="base-resource,iommu,opp-devfreq"' "$extension_dst"
    ;;
  false)
    npu_value="no"
    ;;
  *)
    echo "Invalid INCLUDE_NPU_SUPPORT value: $INCLUDE_NPU_SUPPORT" >&2
    exit 2
    ;;
esac

sed -i "s/__PANTHER_INCLUDE_NPU_SUPPORT__/$npu_value/g" "$board_config"
grep -Fxq "PANTHER_INCLUDE_NPU_SUPPORT=\"$npu_value\"" "$board_config" || {
  echo "Failed to embed NPU selection into Panther X2 board config" >&2
  exit 1
}

if [[ "$npu_value" == "yes" ]]; then
  [[ -s "$extension_dst" && -s "$npu_input_dir/build-npu-package.sh" && -s "$npu_input_dir/control" && -s "$npu_input_dir/acquire-rknn-runtime.sh" && -x "$npu_input_dir/acquire-rknn-runtime.sh" && -s "$npu_input_dir/rknn-api-smoke-test.c" && -x "$npu_input_dir/build-rknn-smoke-test.sh" && -x "$npu_input_dir/run-rknn-smoke-test.sh" && -x "$npu_input_dir/prepare-mobilenetv2-int8.sh" && -s "$npu_input_dir/convert-mobilenetv2-int8.py" && -s "$npu_input_dir/armbian-framework-commit" ]]
  grep -Fxq "$framework_commit" "$npu_input_dir/armbian-framework-commit"
  echo "Prepared opt-in Panther X2 NPU extension and package inputs."
else
  echo "NPU support disabled; Panther X2 base build path remains unchanged."
fi
