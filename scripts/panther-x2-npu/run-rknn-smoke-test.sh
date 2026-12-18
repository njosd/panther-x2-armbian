#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODEL="${1:?Usage: run-rknn-smoke-test.sh MODEL.rknn}"
PREFIX="/usr/local/lib/panther-x2-rknn-runtime-2.5.0"
[[ -s "$MODEL" ]] || { echo "Model file is missing or empty: $MODEL" >&2; exit 1; }
[[ -s "$PREFIX/RUNTIME-MANIFEST.txt" ]] || { echo "RKNN Runtime v2.5.0 is not installed." >&2; exit 1; }

# Verify both installed libraries and the header against the acquisition
# manifest before compiling or executing anything.
bash "$ROOT/acquire-rknn-runtime.sh" status

bash "$ROOT/build-rknn-smoke-test.sh"
BIN="$ROOT/rknn-api-smoke-test"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
RESULT_ROOT="${HOME}/panther-x2-rknn-results"
RESULT_DIR="$RESULT_ROOT/$STAMP"
mkdir -p "$RESULT_DIR"

{
  echo "Test UTC: $STAMP"
  echo "Model path: $(realpath "$MODEL")"
  echo "Model size: $(stat -c %s "$MODEL")"
  echo "Model SHA256: $(sha256sum "$MODEL" | awk '{print $1}')"
  echo "Kernel: $(uname -r)"
  echo "Architecture: $(uname -m)"
  echo
  echo "=== Runtime manifest ==="
  cat "$PREFIX/RUNTIME-MANIFEST.txt"
  echo
  echo "=== Module ==="
  if command -v modinfo >/dev/null 2>&1; then modinfo rknpu 2>&1 || true; fi
  if command -v lsmod >/dev/null 2>&1; then lsmod | grep -i rknpu || true; fi
  echo
  echo "=== NPU device nodes ==="
  find /dev -maxdepth 1 -name '*rknpu*' -ls 2>&1 || true
  echo
  echo "=== dmesg before ==="
  dmesg --time-format iso 2>&1 || true
} > "$RESULT_DIR/system-before.txt"

set +e
"$BIN" "$MODEL" 2>&1 | tee "$RESULT_DIR/smoke-test.log"
test_rc="${PIPESTATUS[0]}"
set -e

{
  echo "Smoke test exit code: $test_rc"
  echo
  echo "=== dmesg after ==="
  dmesg --time-format iso 2>&1 || true
} > "$RESULT_DIR/system-after.txt"

echo "Result directory: $RESULT_DIR"
echo "Model SHA256: $(sha256sum "$MODEL" | awk '{print $1}')"
echo "Smoke test exit code: $test_rc"
exit "$test_rc"
