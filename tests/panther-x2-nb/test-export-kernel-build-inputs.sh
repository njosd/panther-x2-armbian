#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
HELPER="$ROOT/scripts/panther-x2-nb/export-kernel-build-inputs.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ARMBIAN_DIR="$TMP/armbian"
PACKAGE_ROOT="$TMP/package"
OUTPUT_DIR="$TMP/exported"
HEADERS_DIR="$PACKAGE_ROOT/usr/src/linux-headers-6.1.194-legacy-rockchip64"

mkdir -p "$ARMBIAN_DIR/output/debs" \
  "$PACKAGE_ROOT/DEBIAN" \
  "$HEADERS_DIR/include/config" \
  "$HEADERS_DIR/include/generated" \
  "$HEADERS_DIR/scripts/mod" \
  "$HEADERS_DIR/scripts"

cat > "$PACKAGE_ROOT/DEBIAN/control" <<'CONTROL'
Package: linux-headers-legacy-rockchip64
Version: 1.0
Architecture: arm64
Maintainer: Panther X2 tests
Description: Fixture for Armbian kernel build input export
CONTROL

cat > "$HEADERS_DIR/.config" <<'CONFIG'
CONFIG_ARM64=y
CONFIG_GCC_VERSION=140200
CONFIG_CLANG_VERSION=0
CONFIG_CC_VERSION_TEXT="aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0"
CONFIG_LOCALVERSION=""
CONFIG_LOCALVERSION_AUTO=y
CONFIG_MODULES=y
CONFIG_MODVERSIONS=y
CONFIG_MODVERSIONS=y
CONFIG_LOCALVERSION_AUTO=y
CONFIG_ARM64=y
CONFIG_GCC_VERSION=140200
CONFIG_CLANG_VERSION=0
CONFIG_CC_VERSION_TEXT="aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0"
CONFIG

printf 'CONFIG_ARM64=y\n' > "$HEADERS_DIR/include/config/auto.conf"
printf '/* generated */\n' > "$HEADERS_DIR/include/generated/autoconf.h"
cat > "$HEADERS_DIR/include/generated/compile.h" <<'COMPILE'
#define UTS_MACHINE "aarch64"
#define LINUX_COMPILER "aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0, GNU ld"
COMPILE
printf '#define UTS_RELEASE "6.1.194-legacy-rockchip64"\n' > "$HEADERS_DIR/include/generated/utsrelease.h"
printf '6.1.194-legacy-rockchip64\n' > "$HEADERS_DIR/include/config/kernel.release"
printf '0x0\tfixture_symbol\tvmlinux\tEXPORT_SYMBOL\n' > "$HEADERS_DIR/Module.symvers"
printf '# fixture\n' > "$HEADERS_DIR/scripts/Makefile.modpost"
printf '# fixture\n' > "$HEADERS_DIR/scripts/mod/Makefile"

dpkg-deb --build "$PACKAGE_ROOT" \
  "$ARMBIAN_DIR/output/debs/linux-headers-legacy-rockchip64_1.0_arm64.deb" >/dev/null

bash "$HELPER" \
  "$ARMBIAN_DIR" \
  "6.1.194" \
  "617de09a01778f2dd32faab2a3dc2630bded7eeb" \
  "3f3849bf50bfadff94d0d488eb968bdaf970dc72" \
  "$OUTPUT_DIR" \
  "$OUTPUT_DIR/headers-tree" >/dev/null

# shellcheck disable=SC1090
source "$OUTPUT_DIR/KBUILD-CONTEXT.env"
[[ "$KBUILD_ARCH" == "arm64" ]]
[[ "$KBUILD_CROSS_COMPILE" == "aarch64-linux-gnu-" ]]
[[ "$KBUILD_LOCALVERSION" == "-legacy-rockchip64" ]]
[[ "$KBUILD_LOCALVERSION_AUTO" == "n" ]]
[[ "$KBUILD_COMPILER_EXECUTABLE" == "aarch64-linux-gnu-gcc" ]]
[[ "$KBUILD_COMPILER_VERSION" == "14.2.0" ]]
[[ -s "$OUTPUT_DIR/headers-tree/Module.symvers" ]]
grep -Fq 'Kbuild CROSS_COMPILE: aarch64-linux-gnu-' "$OUTPUT_DIR/KERNEL-BUILD-INPUTS-MANIFEST.txt"
grep -Fq 'Kbuild LOCALVERSION: -legacy-rockchip64' "$OUTPUT_DIR/KERNEL-BUILD-INPUTS-MANIFEST.txt"

echo "PASS: existing kernel input exporter derives and exports the exact Kbuild context."
