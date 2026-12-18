#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -lt 5 || $# -gt 6 ]]; then
  echo "Usage: $0 <armbian-build-dir> <kernel-version> <kernel-source-commit> <armbian-commit> <output-dir> [headers-tree-output-dir]" >&2
  exit 2
fi

ARMBIAN_DIR="$1"
EXPECTED_KERNEL_VERSION="$2"
KERNEL_SOURCE_COMMIT="$3"
ARMBIAN_COMMIT="$4"
OUTPUT_DIR="$5"
HEADERS_TREE_OUTPUT_DIR="${6:-}"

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

[[ "$PACKAGE_NAME" == linux-headers-* ]] || {
  echo "Unexpected Debian package name: $PACKAGE_NAME" >&2
  exit 1
}
[[ "$PACKAGE_ARCH" == arm64 ]] || {
  echo "Expected arm64 kernel headers, got: $PACKAGE_ARCH" >&2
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
  include/generated/compile.h \
  include/generated/utsrelease.h \
  include/config/kernel.release \
  scripts/Makefile.modpost \
  scripts/mod/Makefile; do
  [[ -s "$HEADERS_DIR/$required" ]] || {
    echo "Required build input missing from Armbian headers package: $required" >&2
    exit 1
  }
done

# Derive the target Kbuild context from the exact Armbian headers artifact.
# This helper intentionally supports the verified NB #44 GCC/AArch64 artifact
# and fails closed for an unknown compiler family instead of guessing flags.
KERNEL_RELEASE_FROM_FILE="$(cat "$HEADERS_DIR/include/config/kernel.release")"
UTS_RELEASE="$(sed -n 's/^#define UTS_RELEASE "\(.*\)"/\1/p' "$HEADERS_DIR/include/generated/utsrelease.h")"
UTS_MACHINE="$(sed -n 's/^#define UTS_MACHINE "\(.*\)"/\1/p' "$HEADERS_DIR/include/generated/compile.h")"
LINUX_COMPILER="$(sed -n 's/^#define LINUX_COMPILER "\(.*\)"/\1/p' "$HEADERS_DIR/include/generated/compile.h")"
CONFIG_CC_VERSION_TEXT="$(sed -n 's/^CONFIG_CC_VERSION_TEXT="\(.*\)"/\1/p' "$HEADERS_DIR/.config")"
CONFIG_GCC_VERSION="$(sed -n 's/^CONFIG_GCC_VERSION=//p' "$HEADERS_DIR/.config")"
CONFIG_CLANG_VERSION="$(sed -n 's/^CONFIG_CLANG_VERSION=//p' "$HEADERS_DIR/.config")"
CONFIG_ARM64="$(sed -n 's/^CONFIG_ARM64=//p' "$HEADERS_DIR/.config")"

[[ "$KERNEL_RELEASE_FROM_FILE" == "$KERNEL_RELEASE" && "$UTS_RELEASE" == "$KERNEL_RELEASE" ]] || {
  echo "Kernel release metadata is inconsistent inside the headers package." >&2
  exit 1
}
[[ "$UTS_MACHINE" == "aarch64" && "$CONFIG_ARM64" == "y" ]] || {
  echo "Expected an AArch64/ARM64 kernel headers package." >&2
  exit 1
}
[[ -n "$LINUX_COMPILER" && -n "$CONFIG_CC_VERSION_TEXT" ]] || {
  echo "Kernel compiler identity is missing from the headers package." >&2
  exit 1
}
COMPILER_EXECUTABLE="${LINUX_COMPILER%% *}"
CONFIG_COMPILER_EXECUTABLE="${CONFIG_CC_VERSION_TEXT%% *}"
[[ "$COMPILER_EXECUTABLE" == "$CONFIG_COMPILER_EXECUTABLE" ]] || {
  echo "Compiler identity differs between compile.h and .config." >&2
  exit 1
}
[[ "$COMPILER_EXECUTABLE" == *-gcc ]] || {
  echo "Unsupported or unknown kernel compiler executable: $COMPILER_EXECUTABLE" >&2
  exit 1
}
[[ "$CONFIG_GCC_VERSION" =~ ^[0-9]+$ && "$CONFIG_CLANG_VERSION" == "0" ]] || {
  echo "Expected GCC-built kernel headers with a valid CONFIG_GCC_VERSION." >&2
  exit 1
}
GCC_MAJOR=$((CONFIG_GCC_VERSION / 10000))
GCC_MINOR=$(((CONFIG_GCC_VERSION / 100) % 100))
GCC_PATCH=$((CONFIG_GCC_VERSION % 100))
KERNEL_COMPILER_VERSION="${GCC_MAJOR}.${GCC_MINOR}.${GCC_PATCH}"
CROSS_COMPILE="${COMPILER_EXECUTABLE%gcc}"
LOCALVERSION="${KERNEL_RELEASE#"$EXPECTED_KERNEL_VERSION"}"
[[ "$LOCALVERSION" == -* ]] || {
  echo "Could not derive Armbian LOCALVERSION from the headers kernel release." >&2
  exit 1
}
ARCH="arm64"
# NB #44's Armbian job log records LOCALVERSION_AUTO=n. Keep this explicit and
# verify the resulting kernelrelease against the packaged UTS release in L2.
LOCALVERSION_AUTO="n"

mkdir -p "$OUTPUT_DIR"
install -m 0644 "$HEADER_DEB" "$OUTPUT_DIR/$(basename "$HEADER_DEB")"
install -m 0644 "$HEADERS_DIR/.config" "$OUTPUT_DIR/kernel.config"
install -m 0644 "$HEADERS_DIR/Module.symvers" "$OUTPUT_DIR/Module.symvers"

if [[ -n "$HEADERS_TREE_OUTPUT_DIR" ]]; then
  mkdir -p "$HEADERS_TREE_OUTPUT_DIR"
  cp -a "$HEADERS_DIR/." "$HEADERS_TREE_OUTPUT_DIR/"
fi

{
  printf 'KBUILD_ARCH=%q\n' "$ARCH"
  printf 'KBUILD_CROSS_COMPILE=%q\n' "$CROSS_COMPILE"
  printf 'KBUILD_LOCALVERSION=%q\n' "$LOCALVERSION"
  printf 'KBUILD_LOCALVERSION_AUTO=%q\n' "$LOCALVERSION_AUTO"
  printf 'KBUILD_COMPILER_EXECUTABLE=%q\n' "$COMPILER_EXECUTABLE"
  printf 'KBUILD_COMPILER_VERSION=%q\n' "$KERNEL_COMPILER_VERSION"
  printf 'KBUILD_UTS_MACHINE=%q\n' "$UTS_MACHINE"
  printf 'KBUILD_LINUX_COMPILER=%q\n' "$LINUX_COMPILER"
  printf 'KBUILD_CONFIG_CC_VERSION_TEXT=%q\n' "$CONFIG_CC_VERSION_TEXT"
} > "$OUTPUT_DIR/KBUILD-CONTEXT.env"

{
  echo "Project: Panther X2 NC"
  echo "Input source: same-run Armbian NB linux-headers Debian package"
  echo "Debian package: $PACKAGE_NAME"
  echo "Debian package version: $PACKAGE_VERSION"
  echo "Debian package architecture: $PACKAGE_ARCH"
  echo "Kernel version verified from headers directory: $KERNEL_RELEASE"
  echo "Kernel release: $KERNEL_RELEASE"
  echo "Kbuild ARCH: $ARCH"
  echo "Kbuild CROSS_COMPILE: $CROSS_COMPILE"
  echo "Kbuild LOCALVERSION: $LOCALVERSION"
  echo "Kbuild LOCALVERSION_AUTO: $LOCALVERSION_AUTO"
  echo "Kernel compiler executable: $COMPILER_EXECUTABLE"
  echo "Kernel compiler version: $KERNEL_COMPILER_VERSION"
  echo "Kernel compiler identity: $LINUX_COMPILER"
  echo "Kernel config compiler identity: $CONFIG_CC_VERSION_TEXT"
  echo "Kernel UTS machine: $UTS_MACHINE"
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
