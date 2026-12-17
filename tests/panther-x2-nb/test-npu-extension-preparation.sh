#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PREPARE="$ROOT/scripts/panther-x2-nb/prepare-npu-extension.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for script in \
  "$ROOT/scripts/panther-x2-nb/armbian/panther-x2-npu.sh" \
  "$ROOT/scripts/panther-x2-nb/armbian/build-npu-package.sh" \
  "$PREPARE"; do
  bash -n "$script"
done

make_fixture() {
  local target="$1"
  mkdir -p "$target/.git" "$target/config/boards"
  cat > "$target/config/boards/panther-x2.conf" <<'EOF'
PANTHER_INCLUDE_NPU_SUPPORT="__PANTHER_INCLUDE_NPU_SUPPORT__"
enable_extension "panther-x2-npu"
EOF
}

enabled="$TMP/enabled"
make_fixture "$enabled"
bash "$PREPARE" "$enabled" true
grep -Fxq 'PANTHER_INCLUDE_NPU_SUPPORT="yes"' "$enabled/config/boards/panther-x2.conf"
test -s "$enabled/userpatches/extensions/panther-x2-npu.sh"
test -s "$enabled/userpatches/panther-x2-npu/build-npu-package.sh"
test -s "$enabled/userpatches/panther-x2-npu/control"

disabled="$TMP/disabled"
make_fixture "$disabled"
bash "$PREPARE" "$disabled" false
grep -Fxq 'PANTHER_INCLUDE_NPU_SUPPORT="no"' "$disabled/config/boards/panther-x2.conf"
test ! -e "$disabled/userpatches/extensions/panther-x2-npu.sh"
test ! -e "$disabled/userpatches/panther-x2-npu"

echo "Panther X2 NPU extension preparation tests passed."
