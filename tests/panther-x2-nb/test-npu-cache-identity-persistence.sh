#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILDER="$ROOT/scripts/panther-x2-nb/armbian/build-npu-package.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
USERPATCHES_PATH="$TMP/userpatches"
IDENTITY_DIR="$USERPATCHES_PATH/panther-x2-npu"
EXPECTED_IDENTITY="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
mkdir -p "$IDENTITY_DIR"
printf '%s\n' "$EXPECTED_IDENTITY" > "$IDENTITY_DIR/input-identity.sha256"
printf '%s\n' 'manifest from the artifact-version lifecycle' > "$IDENTITY_DIR/input-identity-manifest.txt"

# Each invocation is a separate Bash process, modelling Armbian's later
# package callback after the original artifact-version hook has returned.
for lifecycle in package-callback-a package-callback-b; do
  bash -Eeuo pipefail -c '
    source "$1"
    USERPATCHES_PATH="$2"
    exit_with_error() { printf "%s\\n" "$*" >&2; return 1; }
    unset PANTHER_NPU_INPUT_SHA256
    panther_x2_npu_load_persisted_identity
    [[ "$PANTHER_NPU_INPUT_SHA256" == "$3" ]]
    [[ -s "$USERPATCHES_PATH/panther-x2-npu/input-identity-manifest.txt" ]]
  ' _ "$BUILDER" "$USERPATCHES_PATH" "$EXPECTED_IDENTITY"
done

# Invalid persisted digest and missing manifest must fail closed.
printf '%s\n' 'not-a-sha256' > "$IDENTITY_DIR/input-identity.sha256"
if bash -Eeuo pipefail -c '
  source "$1"
  USERPATCHES_PATH="$2"
  exit_with_error() { return 1; }
  unset PANTHER_NPU_INPUT_SHA256
  panther_x2_npu_load_persisted_identity
' _ "$BUILDER" "$USERPATCHES_PATH"; then
  echo 'Invalid persisted NPU identity unexpectedly passed' >&2
  exit 1
fi

printf '%s\n' "$EXPECTED_IDENTITY" > "$IDENTITY_DIR/input-identity.sha256"
rm "$IDENTITY_DIR/input-identity-manifest.txt"
if bash -Eeuo pipefail -c '
  source "$1"
  USERPATCHES_PATH="$2"
  exit_with_error() { return 1; }
  unset PANTHER_NPU_INPUT_SHA256
  panther_x2_npu_load_persisted_identity
' _ "$BUILDER" "$USERPATCHES_PATH"; then
  echo 'Missing NPU identity manifest unexpectedly passed' >&2
  exit 1
fi

echo 'Panther X2 NPU cross-lifecycle identity persistence tests passed.'