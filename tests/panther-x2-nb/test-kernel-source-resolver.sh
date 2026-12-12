#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
RESOLVER="$ROOT/scripts/panther-x2-nb/resolve-kernel-source.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

expect_success() {
  local mode="$1" number="$2" expected_version="$3" expected_commit="$4"
  local out="$TMP/result.env"
  bash "$RESOLVER" "$mode" "$number" "$TMP/source" "$out"
  # shellcheck disable=SC1090
  source "$out"
  [[ "$kernel_version" == "$expected_version" ]]
  [[ "$kernel_source_commit" == "$expected_commit" ]]
  [[ "$kernel_source_repository" == "https://github.com/unifreq/linux-6.1.y.git" ]]
}

expect_failure() {
  local mode="$1" number="$2" expected_text="$3"
  local out="$TMP/failure.env"
  if bash "$RESOLVER" "$mode" "$number" "$TMP/source" "$out" >"$TMP/stdout" 2>"$TMP/stderr"; then
    echo "Expected failure but resolver succeeded: mode=$mode number=$number" >&2
    exit 1
  fi
  grep -Fq "$expected_text" "$TMP/stderr"
}

# Fixed historical refs remain reproducible.
expect_success manual 193 6.1.193 0be2604739501bcf7f73769528fc0fcd4f499e71
expect_success manual 194 6.1.194 617de09a01778f2dd32faab2a3dc2630bded7eeb

# Known project exclusions are rejected even though the generic repository has
# commits with the same numeric release values.
expect_failure manual 99 "项目明确排除"
expect_failure manual 174 "项目明确排除"

# Input format errors must be reported before any source resolution.
expect_failure manual "6.1.194" "请输入有效的版本数字"
expect_failure manual "abc" "请输入有效的版本数字"

# Latest must always follow the current main HEAD and still identify a 6.1.y release.
bash "$RESOLVER" latest "" "$TMP/source" "$TMP/latest.env"
# shellcheck disable=SC1090
source "$TMP/latest.env"
[[ "$kernel_version" =~ ^6\.1\.[0-9]+$ ]]
[[ "$kernel_source_commit" =~ ^[0-9a-f]{40}$ ]]

echo "Panther X2 NB kernel source resolver tests passed."
