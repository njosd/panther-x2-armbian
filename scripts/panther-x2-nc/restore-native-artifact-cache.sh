#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 ARTIFACT_ROOT EXPECTED_IDENTITY DESTINATION_PACKAGES_DIR" >&2
  exit 2
fi

artifact_root="$(realpath -m -- "$1")"
expected_identity="$(realpath -m -- "$2")"
destination="$(realpath -m -- "$3")"
identity="$artifact_root/nc-recovery/identity/BUILD-IDENTITY.txt"
sums="$artifact_root/nc-recovery/identity/ARMBIAN-PACKAGES-HASHED-SHA256SUMS"
packages="$artifact_root/armbian-build/output/packages-hashed"

[[ -s "$expected_identity" ]] || { echo "Expected build identity is missing or empty." >&2; exit 1; }
[[ -s "$identity" ]] || { echo "Recovery build identity is missing or empty." >&2; exit 1; }
cmp -s -- "$expected_identity" "$identity" || {
  echo "Recovery artifact identity does not exactly match this build." >&2
  diff -u -- "$expected_identity" "$identity" >&2 || true
  exit 1
}
[[ -d "$packages" && -n "$(find "$packages" -type f -print -quit)" ]] || {
  echo "Recovery artifact has no Armbian packages-hashed files." >&2
  exit 1
}
[[ -s "$sums" ]] || { echo "Recovery SHA256 manifest is missing or empty." >&2; exit 1; }

# Reject links and special files: the native package cache is a regular-file tree.
if find "$packages" -type l -print -quit | grep -q .; then
  echo "Recovery package cache contains a symbolic link." >&2
  exit 1
fi
if find "$packages" ! -type d ! -type f -print -quit | grep -q .; then
  echo "Recovery package cache contains a non-regular file." >&2
  exit 1
fi

# Recompute the complete manifest, then compare it byte-for-byte. This proves
# both content integrity and manifest completeness (no omitted/extra files).
actual_sums="$(mktemp)"
trap 'rm -f "$actual_sums"' EXIT
(
  cd "$artifact_root/armbian-build"
  find output/packages-hashed -type f -print0 | sort -z | xargs -0 -r sha256sum
) > "$actual_sums"
cmp -s -- "$actual_sums" "$sums" || {
  echo "Recovery package cache does not exactly match its complete SHA256 manifest." >&2
  diff -u -- "$sums" "$actual_sums" >&2 || true
  exit 1
}

mkdir -p "$destination"
cp -a "$packages/." "$destination/"
echo "Restored verified Armbian native packages-hashed cache."
