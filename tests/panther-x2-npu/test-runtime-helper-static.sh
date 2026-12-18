#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
HELPER="$ROOT/scripts/panther-x2-npu/acquire-rknn-runtime.sh"

[[ -s "$HELPER" ]] || { echo "Runtime helper is missing" >&2; exit 1; }
bash -n "$HELPER"
help_output="$(bash "$HELPER" --help)"
grep -Fq 'install' <<<"$help_output"
grep -Fq 'uninstall' <<<"$help_output"

# The helper must pin both exact upstream Git blob identities and require a
# typed license acceptance before the first curl invocation.
grep -Fq '2c723177a94fac65cbc036d722907ddbc91980cf' "$HELPER"
grep -Fq '1893dd0025a39b4c466f1bdfe99d5ab88e33a5ce' "$HELPER"
grep -Fq 'ca08e584e934781d9a2cdcc13339bf977e3e0fe3' "$HELPER"
grep -Fq '0cc4fce2ed7e688d9497859288ccc277469d58a5' "$HELPER"
grep -Fq 'I ACCEPT THE ROCKCHIP RKNN SDK LICENSE FOR MY OWN USE' "$HELPER"
grep -Fq 'rknn_api.h' "$HELPER"
accept_line="$(grep -Fn '[[ "$answer" == "$ACCEPT_TEXT" ]]' "$HELPER" | cut -d: -f1)"
download_line="$(grep -n 'curl --fail' "$HELPER" | head -n 1 | cut -d: -f1)"
[[ -n "$accept_line" && -n "$download_line" && "$accept_line" -lt "$download_line" ]]

# Runtime binaries must never be downloaded by CI or embedded in this repo.
! grep -R -nE 'curl .*librknn(rt|mrt)[.]so' "$ROOT/.github/workflows"
[[ -z "$(find "$ROOT" -type f \( -name 'librknnrt.so' -o -name 'librknnmrt.so' \) -print -quit)" ]]

echo "RKNN Runtime helper static contract passed"
