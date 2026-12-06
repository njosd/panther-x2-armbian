#!/bin/sh
# Enter the offline ARM64 tool environment from a read-only 3E_DATA mount.
set -eu
ROOT="${1:-/mnt/n87}"
LOADER=""
for candidate in \
  "$ROOT/lib/ld-linux-aarch64.so.1" \
  "$ROOT/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1" \
  "$ROOT/usr/lib/ld-linux-aarch64.so.1" \
  "$ROOT/usr/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1"; do
  if test -x "$candidate"; then LOADER="$candidate"; break; fi
done
CHROOT="$ROOT/usr/sbin/chroot"
if ! test -x "$CHROOT"; then CHROOT="$ROOT/usr/bin/chroot"; fi

test -n "$LOADER" || { echo "Missing ARM64 dynamic loader under $ROOT" >&2; exit 1; }
test -x "$CHROOT" || { echo "Missing chroot utility under $ROOT" >&2; exit 1; }
test -x "$ROOT/bin/bash" || { echo "Missing ARM64 bash under $ROOT" >&2; exit 1; }
test -x "$ROOT/3e/boot-n87-ready.sh" || { echo "Missing N87 READY check script" >&2; exit 1; }

# BusyBox is retained only for the earliest RAM-stage mounts and rescue shell.
# Do not use mount --bind. The full Debian util-linux mount runs after chroot.
mount -t devtmpfs devtmpfs "$ROOT/dev"
mount -t proc proc "$ROOT/proc"
mount -t sysfs sysfs "$ROOT/sys"

test -d "$ROOT/run" || { echo "Missing Debian /run mountpoint" >&2; exit 1; }
test -d "$ROOT/tmp" || { echo "Missing Debian /tmp mountpoint" >&2; exit 1; }
test -x "$ROOT/usr/bin/mount" || { echo "Missing Debian util-linux mount" >&2; exit 1; }

echo "N87 3E_DATA mount policy: read-only; Debian util-linux owns /run and /tmp; HOME and shell history remain in RAM."
echo "Using ARM64 dynamic loader: ${LOADER#"$ROOT"}"
"$LOADER" --library-path "$ROOT/lib/aarch64-linux-gnu:$ROOT/usr/lib/aarch64-linux-gnu" \
  "$CHROOT" "$ROOT" /bin/bash -c "export HOME=/tmp HISTFILE=/dev/null; /usr/bin/mount -t tmpfs -o mode=0755 tmpfs /run || exit 41; /usr/bin/mount -t tmpfs -o mode=1777 tmpfs /tmp || exit 42; /3e/boot-n87-ready.sh; exec /bin/bash --noprofile --norc -i"
