#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")/../.." && pwd)"
EXTENSION="$ROOT/scripts/panther-x2-nb/armbian/panther-x2-npu.sh"
BUILDER="$ROOT/scripts/panther-x2-nb/armbian/build-npu-package.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
USERPATCHES_PATH="$TMP/userpatches"
IDENTITY_DIR="$USERPATCHES_PATH/panther-x2-npu"
IDENTITY_FILE="$IDENTITY_DIR/input-identity.sha256"
MANIFEST_FILE="$IDENTITY_DIR/input-identity-manifest.txt"
mkdir -p "$IDENTITY_DIR"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
expect_loader_failure() {
  local label="$1"
  if bash -Eeuo pipefail -c '
    source "$1"
    USERPATCHES_PATH="$2"
    exit_with_error() { printf "%s\n" "$*" >&2; return 1; }
    panther_x2_npu_load_persisted_identity
  ' _ "$BUILDER" "$USERPATCHES_PATH"; then
    fail "$label unexpectedly passed"
  fi
}

source "$EXTENSION"
exit_with_error() { printf '%s\n' "$*" >&2; return 1; }
printf '%s\n' 'manifest generation A' > "$TMP/candidate-a"
DIGEST_A="$(sha256sum < "$TMP/candidate-a" | awk '{print $1}')"
panther_x2_npu_persist_input_identity "$TMP/candidate-a" "$DIGEST_A" "$IDENTITY_DIR"
[[ "$(cat "$IDENTITY_FILE")" == "$DIGEST_A" ]] || fail "writer persisted the wrong digest"
[[ "$(sha256sum < "$MANIFEST_FILE" | awk '{print $1}')" == "$DIGEST_A" ]] || fail "writer persisted a mismatched manifest"
[[ -z "$(find "$IDENTITY_DIR" -maxdepth 1 -type f -name '.input-identity-*' -print -quit)" ]] || fail "writer left temporary files"

for lifecycle in package-callback-a package-callback-b; do
  bash -Eeuo pipefail -c '
    source "$1"
    USERPATCHES_PATH="$2"
    exit_with_error() { printf "%s\n" "$*" >&2; return 1; }
    unset PANTHER_NPU_INPUT_SHA256
    panther_x2_npu_load_persisted_identity
    [[ "$PANTHER_NPU_INPUT_SHA256" == "$3" ]]
  ' _ "$BUILDER" "$USERPATCHES_PATH" "$DIGEST_A"
done

BAD_DIGEST="$(printf %064d 0)"
if panther_x2_npu_persist_input_identity "$TMP/candidate-a" "$BAD_DIGEST" "$IDENTITY_DIR"; then
  fail "writer accepted a digest that does not match the candidate manifest"
fi
[[ "$(cat "$IDENTITY_FILE")" == "$DIGEST_A" ]] || fail "rejected candidate changed the persisted digest"
[[ "$(sha256sum < "$MANIFEST_FILE" | awk '{print $1}')" == "$DIGEST_A" ]] || fail "rejected candidate changed the persisted manifest"

printf '%s\n' 'manifest tampered' >> "$MANIFEST_FILE"
expect_loader_failure "tampered manifest"
printf '%s\n' "$DIGEST_A" > "$IDENTITY_FILE"
printf '%s\n' 'manifest generation B' > "$TMP/candidate-b"
DIGEST_B="$(sha256sum < "$TMP/candidate-b" | awk '{print $1}')"
cp "$TMP/candidate-b" "$MANIFEST_FILE"
expect_loader_failure "old digest plus new manifest"
printf '%s\n' "$DIGEST_B" > "$IDENTITY_FILE"

rm "$MANIFEST_FILE"
expect_loader_failure "missing manifest"
printf '%s\n' "$DIGEST_A" > "$IDENTITY_FILE"
printf '%s\n' 'manifest generation B' > "$MANIFEST_FILE"
expect_loader_failure "digest/manifest mismatch"
printf '%s\n' 'not-a-sha256' > "$IDENTITY_FILE"
expect_loader_failure "malformed digest"

cp "$TMP/candidate-b" "$MANIFEST_FILE"
printf '%s\n' "$DIGEST_B" > "$IDENTITY_FILE"
if bash -Eeuo pipefail -c '
  source "$1"
  USERPATCHES_PATH="$2"
  PANTHER_NPU_INPUT_SHA256="$3"
  exit_with_error() { printf "%s\n" "$*" >&2; return 1; }
  panther_x2_npu_load_persisted_identity
' _ "$BUILDER" "$USERPATCHES_PATH" "$DIGEST_A"; then
  fail "conflicting in-memory identity unexpectedly passed"
fi

bash -Eeuo pipefail -c '
  source "$1"
  USERPATCHES_PATH="$2"
  unset PANTHER_NPU_INPUT_SHA256
  exit_with_error() { printf "%s\n" "$*" >&2; return 1; }
  panther_x2_npu_load_persisted_identity
  [[ "$PANTHER_NPU_INPUT_SHA256" == "$3" ]]
' _ "$BUILDER" "$USERPATCHES_PATH" "$DIGEST_B"

echo 'Panther X2 NPU atomic identity persistence and integrity tests passed.'
