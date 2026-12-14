#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
EXPORTER="$ROOT/scripts/panther-x2-nb/export-kernel-build-inputs.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

BUILD_DIR="$TMP/armbian-build"
DEBS="$BUILD_DIR/output/debs"
PACKAGE_ROOT="$TMP/package"
OUTPUT="$TMP/exported-inputs"
RELEASE="6.1.194-legacy-rockchip64"

mkdir -p \
  "$DEBS" \
  "$PACKAGE_ROOT/DEBIAN" \
  "$PACKAGE_ROOT/usr/src/linux-headers-$RELEASE/include/config" \
  "$PACKAGE_ROOT/usr/src/linux-headers-$RELEASE/include/generated" \
  "$PACKAGE_ROOT/usr/src/linux-headers-$RELEASE/scripts/mod"

cat > "$PACKAGE_ROOT/DEBIAN/control" <<'CONTROL'
Package: linux-headers-test
Version: 1.0
Architecture: arm64
Maintainer: Panther X2 CI
Description: Synthetic Armbian kernel headers package for exporter regression tests
CONTROL

HEADER_TREE="$PACKAGE_ROOT/usr/src/linux-headers-$RELEASE"
printf 'CONFIG_MODULES=y\n' > "$HEADER_TREE/.config"
printf '0x12345678 test_symbol vmlinux EXPORT_SYMBOL\n' > "$HEADER_TREE/Module.symvers"
printf 'CONFIG_MODULES=y\n' > "$HEADER_TREE/include/config/auto.conf"
printf '#define CONFIG_MODULES 1\n' > "$HEADER_TREE/include/generated/autoconf.h"
printf '# synthetic modpost makefile\n' > "$HEADER_TREE/scripts/Makefile.modpost"
printf '# synthetic mod makefile\n' > "$HEADER_TREE/scripts/mod/Makefile"

dpkg-deb --build "$PACKAGE_ROOT" "$DEBS/linux-headers-test_1.0_arm64.deb" >/dev/null

KERNEL_COMMIT="0123456789abcdef0123456789abcdef01234567"
ARMBIAN_COMMIT="abcdef0123456789abcdef0123456789abcdef01"
bash "$EXPORTER" "$BUILD_DIR" "6.1.194" "$KERNEL_COMMIT" "$ARMBIAN_COMMIT" "$OUTPUT"

test -s "$OUTPUT/linux-headers-test_1.0_arm64.deb"
test -s "$OUTPUT/kernel.config"
test -s "$OUTPUT/Module.symvers"
test -s "$OUTPUT/KERNEL-BUILD-INPUTS-MANIFEST.txt"
grep -Fq "Kernel release: $RELEASE" "$OUTPUT/KERNEL-BUILD-INPUTS-MANIFEST.txt"
grep -Fq "Kernel source commit: $KERNEL_COMMIT" "$OUTPUT/KERNEL-BUILD-INPUTS-MANIFEST.txt"
grep -Fq "Armbian framework commit: $ARMBIAN_COMMIT" "$OUTPUT/KERNEL-BUILD-INPUTS-MANIFEST.txt"

echo "Kernel build-input exporter regression test passed."
