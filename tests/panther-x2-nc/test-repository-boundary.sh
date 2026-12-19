#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

nc_workflow=".github/workflows/build-panther-x2-npu-armbian-native.yml"
test_workflows=(
  ".github/workflows/preflight-panther-x2-npu-armbian.yml"
  ".github/workflows/test-panther-x2-nc-npu-rootfs.yml"
  ".github/workflows/test-panther-x2-npu-native-staging.yml"
)

for workflow in "$nc_workflow" "${test_workflows[@]}"; do
  [[ -s "$workflow" ]] || { echo "Missing NC workflow: $workflow" >&2; exit 1; }
  if grep -nE 'scripts/panther-x2-nb/|tests/panther-x2-nb/|scripts/panther-x2-npu/' "$workflow"; then
    echo "NC workflow still references a legacy NB/NPU implementation path: $workflow" >&2
    exit 1
  fi
done

for shared_path in \
  scripts/common/install-build-dependencies.sh \
  scripts/common/armbian/panther-x2-eth0.sh; do
  [[ -s "$shared_path" ]] || { echo "Missing shared NB/NC helper: $shared_path" >&2; exit 1; }
done
for removed_duplicate in \
  scripts/panther-x2-nb/install-build-dependencies.sh \
  scripts/panther-x2-nc/install-build-dependencies.sh \
  scripts/panther-x2-nb/armbian/panther-x2-eth0.sh \
  scripts/panther-x2-nc/armbian/panther-x2-eth0.sh; do
  [[ ! -e "$removed_duplicate" ]] || { echo "Duplicated helper remains in a flow-specific namespace: $removed_duplicate" >&2; exit 1; }
done

for path in \
  scripts/panther-x2-nc/prepare-armbian-build.sh \
  scripts/panther-x2-nc/prepare-npu-extension.sh \
  scripts/panther-x2-nc/resolve-kernel-source.sh \
  scripts/common/install-build-dependencies.sh \
  scripts/common/armbian/panther-x2-eth0.sh \
  scripts/panther-x2-nc/armbian/panther-x2-npu.sh \
  scripts/panther-x2-nc/armbian/build-npu-package.sh \
  scripts/panther-x2-nc/npu-package/control \
  tests/panther-x2-nc/test-npu-extension-preparation.sh \
  tests/panther-x2-nc/test-npu-rootfs-framework-integration.sh \
  tests/panther-x2-nc/test-npu-rootfs-install-hook.sh \
  tests/panther-x2-nc/test-npu-default-dtb-install.sh \
  config/armbian/dts/panther-x2/rk3566-rknpu-overlay.dts \
  config/armbian/dts/panther-x2/rk3566-rknpu-iommu-overlay.dts \
  config/armbian/dts/panther-x2/rk3566-rknpu-opp-overlay.dts; do
  [[ -s "$path" ]] || { echo "Missing NC-owned input: $path" >&2; exit 1; }
done

if find scripts/panther-x2-nc tests/panther-x2-nc -type f -name '*.sh' ! -name 'test-repository-boundary.sh' -print0 | \
  xargs -0 -r grep -nE 'scripts/panther-x2-nb/|tests/panther-x2-nb/|scripts/panther-x2-npu/'; then
  echo "NC implementation or tests still depend on legacy NB/NPU namespaces" >&2
  exit 1
fi

grep -Fq 'config/armbian/dts/panther-x2' scripts/panther-x2-nc/prepare-npu-extension.sh
grep -Fq 'DTS_DIR=${npu_dts_dir}' scripts/panther-x2-nc/armbian/build-npu-package.sh
grep -Fq 'scripts/common/install-build-dependencies.sh' scripts/panther-x2-nc/prepare-armbian-build.sh
grep -Fq 'scripts/common/armbian/panther-x2-eth0.sh' scripts/panther-x2-nc/prepare-armbian-build.sh
grep -Fq 'scripts/common/install-build-dependencies.sh' scripts/panther-x2-nb/prepare-armbian-build.sh
grep -Fq 'scripts/common/armbian/panther-x2-eth0.sh' scripts/panther-x2-nb/prepare-armbian-build.sh
if grep -Eq 'PANTHER_NPU_(BASE|IOMMU|OPP)_OVERLAY_(PATH|BLOB)' scripts/panther-x2-nc/armbian/panther-x2-npu.sh scripts/panther-x2-nc/armbian/build-npu-package.sh; then
  echo "NC NPU extension still carries deprecated overlay path/blob variables" >&2
  exit 1
fi

echo "NC repository boundary checks passed."
