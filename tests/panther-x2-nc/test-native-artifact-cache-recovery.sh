#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
RESTORE="$ROOT/scripts/panther-x2-nc/restore-native-artifact-cache.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

artifact="$tmp/artifact"
expected="$tmp/expected-identity.txt"
destination="$tmp/destination"
mkdir -p "$artifact/armbian-build/output/packages-hashed/kernel"
mkdir -p "$artifact/nc-recovery/identity"
printf 'kernel artifact fixture\n' > "$artifact/armbian-build/output/packages-hashed/kernel/linux-image-fixture.deb"
cat > "$expected" <<'IDENTITY'
kernel_version=6.1.195
kernel_source_commit=13199b9faf2472900137cfd7384a8ad4c26c1293
armbian_commit=3f3849bf50bfadff94d0d488eb968bdaf970dc72
dts_choice=kernel_default
uboot_variant=jp_tvbox
npu_source_commit=30c0facabe8a7bd44dfa821bdc9b034c53b8483a
input_bundle_sha256=fixture
IDENTITY
cp "$expected" "$artifact/nc-recovery/identity/BUILD-IDENTITY.txt"
(
  cd "$artifact/armbian-build"
  sha256sum output/packages-hashed/kernel/linux-image-fixture.deb
) > "$artifact/nc-recovery/identity/ARMBIAN-PACKAGES-HASHED-SHA256SUMS"

# Matching identity and checksum restore successfully.
bash "$RESTORE" "$artifact" "$expected" "$destination"
cmp "$artifact/armbian-build/output/packages-hashed/kernel/linux-image-fixture.deb" \
  "$destination/kernel/linux-image-fixture.deb"

# A mismatched identity must fail without copying anything.
printf 'kernel_version=6.1.196\n' > "$tmp/mismatch.txt"
if bash "$RESTORE" "$artifact" "$tmp/mismatch.txt" "$tmp/mismatch-destination"; then
  echo "ERROR: mismatched identity was accepted." >&2
  exit 1
fi
[[ ! -e "$tmp/mismatch-destination/kernel/linux-image-fixture.deb" ]]

# Corrupted package bytes must fail checksum verification.
printf 'tampered\n' > "$artifact/armbian-build/output/packages-hashed/kernel/linux-image-fixture.deb"
if bash "$RESTORE" "$artifact" "$expected" "$tmp/corrupt-destination"; then
  echo "ERROR: corrupted package cache was accepted." >&2
  exit 1
fi
[[ ! -e "$tmp/corrupt-destination/kernel/linux-image-fixture.deb" ]]

# An unlisted file must invalidate the whole cache, not be silently restored.
printf 'kernel artifact fixture\n' > "$artifact/armbian-build/output/packages-hashed/kernel/linux-image-fixture.deb"
printf 'unlisted package\n' > "$artifact/armbian-build/output/packages-hashed/kernel/linux-dtb-unlisted.deb"
if bash "$RESTORE" "$artifact" "$expected" "$tmp/incomplete-manifest-destination"; then
  echo "ERROR: cache with an unlisted file was accepted." >&2
  exit 1
fi
[[ ! -e "$tmp/incomplete-manifest-destination" ]]
rm "$artifact/armbian-build/output/packages-hashed/kernel/linux-dtb-unlisted.deb"

# Symlinks are not valid package-cache content.
ln -s linux-image-fixture.deb "$artifact/armbian-build/output/packages-hashed/kernel/linked.deb"
if bash "$RESTORE" "$artifact" "$expected" "$tmp/symlink-destination"; then
  echo "ERROR: cache containing a symlink was accepted." >&2
  exit 1
fi
[[ ! -e "$tmp/symlink-destination" ]]
rm "$artifact/armbian-build/output/packages-hashed/kernel/linked.deb"

# A modified checksum manifest (including path traversal) must be rejected.
printf '%064d  output/packages-hashed/../../outside\n' 0 > "$artifact/nc-recovery/identity/ARMBIAN-PACKAGES-HASHED-SHA256SUMS"
if bash "$RESTORE" "$artifact" "$expected" "$tmp/unsafe-destination"; then
  echo "ERROR: unsafe checksum path was accepted." >&2
  exit 1
fi
[[ ! -e "$tmp/unsafe-destination" ]]

echo "NC native Artifact recovery regression tests passed."
