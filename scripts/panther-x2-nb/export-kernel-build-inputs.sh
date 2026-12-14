#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 5 ]]; then
  echo "Usage: $0 <armbian-build-dir> <kernel-version> <kernel-source-commit> <armbian-commit> <output-dir>" >&2
  exit 2
fi

ARMBIAN_DIR="$1"
EXPECTED_KERNEL_VERSION="$2"
KERNEL_SOURCE_COMMIT="$3"
ARMBIAN_COMMIT="$4"
OUTPUT_DIR="$5"

[[ -d "$ARMBIAN_DIR/output/debs" ]] || {
  echo "Armbian output/debs directory is missing: $ARMBIAN_DIR/output/debs" >&2
  exit 1
}
[[ "$EXPECTED_KERNEL_VERSION" =~ ^6\.1\.[0-9]+$ ]] || {
  echo "Unexpected Panther kernel version: $EXPECTED_KERNEL_VERSION" >&2
  exit 1
}
[[ "$KERNEL_SOURCE_COMMIT" =~ ^[0-9a-f]{40}$ ]] || {
  echo "Kernel source commit must be a full 40-character SHA." >&2
  exit 1
}
[[ "$ARMBIAN_COMMIT" =~ ^[0-9a-f]{40}$ ]] || {
  echo "Armbian framework commit must be a full 40-character SHA." >&2
  exit 1
}
command -v dpkg-deb >/dev/null || {
  echo "dpkg-deb is required to inspect the Armbian linux-headers package." >&2
  exit 1
}

mapfile -d '' header_packages < <(find "$ARMBIAN_DIR/output/debs" -maxdepth 1 -type f -name 'linux-headers*.deb' -print0)
if [[ ${#header_packages[@]} -ne 1 ]]; then
  printf 'Expected exactly one linux-headers .deb, found %s:\n' "${#header_packages[@]}" >&2
  printf '  %s\n' "${header_packages[@]}" >&2
  exit 1
fi

HEADER_DEB="${header_packages[0]}"
PACKAGE_NAME="$(dpkg-deb -f "$HEADER_DEB" Package)"
PACKAGE_VERSION="$(dpkg-deb -f "$HEADER_DEB" Version)"
PACKAGE_ARCH="$(dpkg-deb -f "$HEADER_DEB" Architecture)"
PACKAGE_KERNEL_VERSION="$(dpkg-deb -f "$HEADER_DEB" Armbian-Kernel-Version 2>/dev/null || true)"

[[ "$PACKAGE_NAME" == linux-headers-* ]] || {
  echo "Unexpected Debian package name: $PACKAGE_NAME" >&2
  exit 1
}
[[ "$PACKAGE_ARCH" == arm64 ]] || {
  echo "Expected arm64 kernel headers, got: $PACKAGE_ARCH" >&2
  exit 1
}
[[ "$PACKAGE_KERNEL_VERSION" == "$EXPECTED_KERNEL_VERSION" ]] || {
  echo "Headers package kernel version mismatch: expected $EXPECTED_KERNEL_VERSION, got $PACKAGE_KERNEL_VERSION" >&2
  exit 1
}

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
dpkg-deb -x "$HEADER_DEB" "$STAGING"

mapfile -d '' header_trees < <(find "$STAGING/usr/src" -mindepth 1 -maxdepth 1 -type d -name 'linux-headers-*' -print0 2>/dev/null || true)
if [[ ${#header_trees[@]} -ne 1 ]]; then
  printf 'Expected exactly one extracted linux-headers tree, found %s.\n' "${#header_trees[@]}" >&2
  exit 1
fi

HEADERS_DIR="${header_trees[0]}"
KERNEL_RELEASE="${HEADERS_DIR##*/linux-headers-}"
[[ "$KERNEL_RELEASE" == "$EXPECTED_KERNEL_VERSION"-* ]] || {
  echo "Kernel release does not match requested kernel version: $KERNEL_RELEASE" >&2
  exit 1
}

for required in \
  .config \
  Module.symvers \
  include/config/auto.conf \
  include/generated/autoconf.h \
  scripts/Makefile.modpost \
  scripts/mod/Makefile; do
  [[ -s "$HEADERS_DIR/$required" ]] || {
    echo "Required build input missing from Armbian headers package: $required" >&2
    exit 1
  }
done

mkdir -p "$OUTPUT_DIR"
install -m 0644 "$HEADER_DEB" "$OUTPUT_DIR/$(basename "$HEADER_DEB")"
install -m 0644 "$HEADERS_DIR/.config" "$OUTPUT_DIR/kernel.config"
install -m 0644 "$HEADERS_DIR/Module.symvers" "$OUTPUT_DIR/Module.symvers"

{
  echo "Project: Panther X2 NC"
  echo "Input source: same-run Armbian NB linux-headers Debian package"
  echo "Debian package: $PACKAGE_NAME"
  echo "Debian package version: $PACKAGE_VERSION"
  echo "Debian package architecture: $PACKAGE_ARCH"
  echo "Armbian kernel version field: $PACKAGE_KERNEL_VERSION"
  echo "Kernel release: $KERNEL_RELEASE"
  echo "Kernel source commit: $KERNEL_SOURCE_COMMIT"
  echo "Armbian framework commit: $ARMBIAN_COMMIT"
  echo "Headers package SHA256: $(sha256sum "$OUTPUT_DIR/$(basename "$HEADER_DEB")" | awk '{print $1}')"
  echo "Kernel config SHA256: $(sha256sum "$OUTPUT_DIR/kernel.config" | awk '{print $1}')"
  echo "Module.symvers SHA256: $(sha256sum "$OUTPUT_DIR/Module.symvers" | awk '{print $1}')"
  echo "Required inputs: .config, Module.symvers, include/config/auto.conf, include/generated/autoconf.h, scripts/Makefile.modpost, scripts/mod/Makefile"
  echo "Status: EXPORTED_FROM_SAME_NB_BUILD; external module compilation and vermagic checks are still required"
} > "$OUTPUT_DIR/KERNEL-BUILD-INPUTS-MANIFEST.txt"

echo "Exported exact NB kernel build inputs:"
cat "$OUTPUT_DIR/KERNEL-BUILD-INPUTS-MANIFEST.txt"
