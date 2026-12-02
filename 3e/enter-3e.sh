#!/bin/sh
# Enter the offline ARM64 3E environment and run its startup baseline.
# ROOT is the already-mounted 3E_DATA partition.
set -eu
ROOT="${1:-/mnt/3e}"
MODE="${2:---baseline}"
LOADER="$ROOT/lib/ld-linux-aarch64.so.1"
CHROOT="$ROOT/usr/sbin/chroot"
[ -x "$CHROOT" ] || CHROOT="$ROOT/usr/bin/chroot"

[ -x "$LOADER" ] || { echo "Missing ARM64 dynamic loader: $LOADER" >&2; exit 1; }
[ -x "$CHROOT" ] || { echo "Missing chroot utility under $ROOT/usr/sbin or $ROOT/usr/bin" >&2; exit 1; }
[ -x "$ROOT/bin/bash" ] || { echo "Missing ARM64 bash in $ROOT" >&2; exit 1; }
[ -x "$ROOT/3e/boot-baseline.sh" ] || { echo "Missing BL-01 baseline script" >&2; exit 1; }

mounted=""
cleanup() {
  for target in "$ROOT/sys" "$ROOT/proc" "$ROOT/dev"; do
    case " $mounted " in *" $target "*) umount "$target" 2>/dev/null || true ;; esac
  done
}
trap cleanup EXIT HUP INT TERM

for pair in "/dev:$ROOT/dev" "/proc:$ROOT/proc" "/sys:$ROOT/sys"; do
  src=${pair%%:*}; dst=${pair#*:}
  mount --bind "$src" "$dst"
  mounted="$dst $mounted"
done

if [ "$MODE" = "--baseline" ]; then
  COMMAND="/3e/boot-baseline.sh; sync; exec /bin/bash -l"
else
  COMMAND="exec /bin/bash -l"
fi

"$LOADER" --library-path "$ROOT/lib/aarch64-linux-gnu:$ROOT/usr/lib/aarch64-linux-gnu" \
  "$CHROOT" "$ROOT" /bin/bash -lc "$COMMAND"
