#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
EXTENSION="$ROOT/scripts/panther-x2-npu/armbian/panther-x2-npu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
exit_with_error() {
  echo "ERROR: $*" >&2
  exit 1
}
display_alert() {
  :
}

bash -n "$EXTENSION"
mkdir -p "$TMP/source/output/npu-manifest" "$TMP/rootfs" "$TMP/bin" "$TMP/userpatches/panther-x2-npu"
printf '%s\n' '#!/bin/sh' 'echo runtime-helper-fixture' > "$TMP/userpatches/panther-x2-npu/acquire-rknn-runtime.sh"
printf '%s\n' '/* C smoke test fixture */' > "$TMP/userpatches/panther-x2-npu/rknn-api-smoke-test.c"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$TMP/userpatches/panther-x2-npu/build-rknn-smoke-test.sh"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$TMP/userpatches/panther-x2-npu/run-rknn-smoke-test.sh"
chmod 0755 "$TMP/userpatches/panther-x2-npu/build-rknn-smoke-test.sh" "$TMP/userpatches/panther-x2-npu/run-rknn-smoke-test.sh"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$TMP/userpatches/panther-x2-npu/prepare-mobilenetv2-int8.sh"
printf '%s\n' '# model converter fixture' > "$TMP/userpatches/panther-x2-npu/convert-mobilenetv2-int8.py"
chmod 0755 "$TMP/userpatches/panther-x2-npu/prepare-mobilenetv2-int8.sh"
printf 'same-build NPU package fixture\n' > "$TMP/storage/npu.deb"
printf 'same-build kernel package fixture\n' > "$TMP/storage/kernel.deb"

cat > "$TMP/bin/dpkg-deb" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$1" == "-f" && $# -eq 3 ]]
file="$2"
field="$3"
case "$file" in
  */panther-x2-npu-same-build.deb)
    case "$field" in
      Package) echo panther-x2-npu-legacy-rockchip64 ;;
      Version) echo 26.12.0-test195 ;;
      Architecture) echo arm64 ;;
      *) exit 2 ;;
    esac
    ;;
  */kernel.deb)
    case "$field" in
      Package) echo linux-image-legacy-rockchip64 ;;
      Version) echo 26.12.0-test195 ;;
      Architecture) echo arm64 ;;
      *) exit 2 ;;
    esac
    ;;
  *) exit 3 ;;
esac
EOF
chmod 0755 "$TMP/bin/dpkg-deb"
PATH="$TMP/bin:$PATH"
export PATH

# Source the real extension and provide the Armbian globals used by its hook.
# shellcheck disable=SC1090
source "$EXTENSION"
declare -gA artifact_map_debs=(
  [panther-x2-npu]="npu.deb"
  [linux-image]="kernel.deb"
)
declare -gA artifact_map_debs_reversioned=(
  [panther-x2-npu]="npu.deb"
  [linux-image]="kernel.deb"
)
declare -gA artifact_map_packages=(
  [panther-x2-npu]="panther-x2-npu-legacy-rockchip64"
  [linux-image]="linux-image-legacy-rockchip64"
)
PANTHER_INCLUDE_NPU_SUPPORT=yes
# PANTHER_NPU_PACKAGE_ID is readonly and is defined by the sourced extension.
SRC="$TMP/source"
USERPATCHES_PATH="$TMP/userpatches"
SDCARD="$TMP/rootfs"
BRANCH=legacy
LINUXFAMILY=rockchip64

post_post_debootstrap_tweaks__panther_x2_npu

stage="$SDCARD/root/panther-x2-npu"
[[ -s "$stage/panther-x2-npu-legacy-rockchip64_26.12.0-test195_arm64.deb" ]] || fail "staged package missing"
[[ -x "$stage/acquire-rknn-runtime.sh" ]] || fail "Runtime acquisition helper missing or not executable"
grep -Fq 'runtime-helper-fixture' "$stage/acquire-rknn-runtime.sh" || fail "Runtime helper content changed"
[[ -s "$stage/rknn-api-smoke-test.c" && -x "$stage/build-rknn-smoke-test.sh" && -x "$stage/run-rknn-smoke-test.sh" ]] || fail "C API smoke-test assets missing"
[[ -x "$stage/prepare-mobilenetv2-int8.sh" && -s "$stage/convert-mobilenetv2-int8.py" ]] || fail "MobileNetV2 model preparation assets missing"
cmp "$TMP/source/output/npu-manifest/panther-x2-npu-same-build.deb" "$stage/panther-x2-npu-legacy-rockchip64_26.12.0-test195_arm64.deb" || fail "staged package bytes changed"
(
  cd "$stage"
  sha256sum -c SHA256SUMS
)
grep -Fiq 'NOT' "$stage/README.txt" && grep -Fiq 'installed automatically' "$stage/README.txt" || fail "staging instructions do not preserve manual-install boundary"

# The opt-out path must be a no-op and must not require Armbian package globals.
PANTHER_INCLUDE_NPU_SUPPORT=no
SDCARD="$TMP/disabled-rootfs"
mkdir -p "$SDCARD"
post_post_debootstrap_tweaks__panther_x2_npu
[[ ! -e "$SDCARD/root/panther-x2-npu" ]] || fail "disabled path unexpectedly staged NPU files"

echo "NPU rootfs package staging fixture passed"
