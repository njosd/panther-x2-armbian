#!/bin/sh
# Enter the offline ARM64 3E interactive environment.
# ROOT is the already-mounted 3E_DATA partition.
set -eu
ROOT="${1:-/mnt/3e}"
MODE="${2:---interactive}"
LOADER=""
for candidate in \
  "$ROOT/lib/ld-linux-aarch64.so.1" \
  "$ROOT/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1" \
  "$ROOT/usr/lib/ld-linux-aarch64.so.1" \
  "$ROOT/usr/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1"; do
  if test -x "$candidate"; then
    LOADER="$candidate"
    break
  fi
done
CHROOT="$ROOT/usr/sbin/chroot"
if ! test -x "$CHROOT"; then CHROOT="$ROOT/usr/bin/chroot"; fi

test -n "$LOADER" || { echo "Missing ARM64 dynamic loader under $ROOT (checked lib/ and usr/lib/ standard paths)" >&2; exit 1; }
test -x "$CHROOT" || { echo "Missing chroot utility under $ROOT/usr/sbin or $ROOT/usr/bin" >&2; exit 1; }
test -x "$ROOT/bin/bash" || { echo "Missing ARM64 bash in $ROOT" >&2; exit 1; }
if test "$MODE" = "--baseline"; then
  test -x "$ROOT/3e/boot-baseline.sh" || { echo "Missing optional baseline script" >&2; exit 1; }
fi

echo "Using ARM64 dynamic loader: ${LOADER#"$ROOT"}"

# BusyBox mount uses the portable -o bind form; GNU mount's --bind long
# option is not guaranteed to exist in the minimal initramfs applet.
# Bind mounts intentionally remain for the rest of this RAM-only boot session.
for pair in "/dev:$ROOT/dev" "/proc:$ROOT/proc" "/sys:$ROOT/sys"; do
  src=${pair%%:*}; dst=${pair#*:}
  mount -o bind "$src" "$dst"
done

if test "$MODE" = "--baseline"; then
  COMMAND="/3e/boot-baseline.sh; sync; exec /bin/bash -l"
else
  COMMAND="exec /bin/bash -l"
fi

"$LOADER" --library-path "$ROOT/lib/aarch64-linux-gnu:$ROOT/usr/lib/aarch64-linux-gnu" \
  "$CHROOT" "$ROOT" /bin/bash -lc "$COMMAND"
