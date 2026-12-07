#!/bin/sh
set -eu
echo "=== N8-9 build environment ==="
cat /etc/os-release
echo "=== compiler ==="
aarch64-none-linux-gnu-gcc --version
echo "=== cross linker ==="
aarch64-none-linux-gnu-ld --version
echo "=== host tools ==="
for tool in make bc bison flex dtc pahole rsync python3; do
    printf '%s: ' "$tool"
    "$tool" --version 2>&1 | head -n 1 || true
done
echo "=== installed package versions ==="
dpkg-query -W -f='${binary:Package}\t${Version}\n' | sort
