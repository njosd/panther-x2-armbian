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

for pair in "/dev:$ROOT/dev" "/proc:$ROOT/proc" "/sys:$ROOT/sys" "/run:$ROOT/run" "/tmp:$ROOT/tmp"; do
  src=${pair%%:*}; dst=${pair#*:}
  mount --bind "$src" "$dst"
done

echo "N87 3E_DATA mount policy: read-only; HOME and shell history remain in RAM /tmp"
echo "Using ARM64 dynamic loader: ${LOADER#"$ROOT"}"
"$LOADER" --library-path "$ROOT/lib/aarch64-linux-gnu:$ROOT/usr/lib/aarch64-linux-gnu" \
  "$CHROOT" "$ROOT" /bin/bash -c "export HOME=/tmp HISTFILE=/dev/null; /3e/boot-n87-ready.sh; exec /bin/bash --noprofile --norc -i"
