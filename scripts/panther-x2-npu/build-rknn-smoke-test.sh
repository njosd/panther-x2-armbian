#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="/usr/local/lib/panther-x2-rknn-runtime-2.5.0"
SOURCE="$ROOT/rknn-api-smoke-test.c"
OUTPUT="$ROOT/rknn-api-smoke-test"

[[ -s "$PREFIX/librknnrt.so" && -s "$PREFIX/include/rknn_api.h" ]] || {
  echo "RKNN Runtime v2.5.0 is not installed; run acquire-rknn-runtime.sh install first." >&2
  exit 1
}
[[ -s "$SOURCE" ]] || { echo "C smoke-test source is missing: $SOURCE" >&2; exit 1; }
command -v "${CC:-cc}" >/dev/null 2>&1 || { echo "A native C compiler is required (cc)." >&2; exit 1; }

"${CC:-cc}" \
  -std=c11 -D_POSIX_C_SOURCE=200809L -O2 -Wall -Wextra -Werror \
  -I"$PREFIX/include" "$SOURCE" \
  -L"$PREFIX" -Wl,-rpath,"$PREFIX" -lrknnrt \
  -o "$OUTPUT"

echo "Built: $OUTPUT"
