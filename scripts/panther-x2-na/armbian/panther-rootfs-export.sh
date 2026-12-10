#!/usr/bin/env bash
# Export the final Armbian-configured root filesystem before image assembly.
# Called by Armbian's post_post_debootstrap_tweaks extension hook.

function post_post_debootstrap_tweaks__panther_export_rootfs() {
  local repo_root export_dir qemu_bin qemu_plain binary

  [[ -n "${SRC:-}" && -n "${SDCARD:-}" && -d "$SDCARD" ]] || {
    echo "ERROR: Panther rootfs export hook lacks Armbian SRC/SDCARD context." >&2
    return 1
  }

  repo_root="$(realpath "$SRC/../..")"
  export_dir="$repo_root/work/rootfs"
  [[ "$export_dir" == "$repo_root/work/rootfs" ]] || {
    echo "ERROR: unsafe Panther rootfs export destination: $export_dir" >&2
    return 1
  }

  [[ -s "$SDCARD/etc/armbian-release" ]] || {
    echo "ERROR: Armbian release metadata is missing before rootfs export." >&2
    return 1
  }

  install -d -m 0755 "$export_dir"
  rsync -aHAX --numeric-ids --delete \
    --exclude='/dev/***' \
    --exclude='/proc/***' \
    --exclude='/sys/***' \
    --exclude='/run/***' \
    --exclude='/tmp/***' \
    "$SDCARD/" "$export_dir/"

  # Recreate empty runtime mountpoints after excluding their build-host contents.
  install -d -m 0755 "$export_dir/dev" "$export_dir/dev/pts" \
    "$export_dir/proc" "$export_dir/sys" "$export_dir/run" "$export_dir/run/lock"
  install -d -m 1777 "$export_dir/dev/shm" "$export_dir/tmp"

  # Armbian temporarily deploys the host's qemu-user binary into the chroot.
  # Mirror the later undeploy operation in the exported copy only.
  qemu_bin="${QEMU_BINARY:-qemu-aarch64-static}"
  qemu_plain="${qemu_bin%-static}"
  for binary in "$qemu_bin" "$qemu_plain"; do
    if [[ -f "$export_dir/usr/bin/$binary.armbian.orig" ]]; then
      mv -f "$export_dir/usr/bin/$binary.armbian.orig" "$export_dir/usr/bin/$binary"
    else
      rm -f "$export_dir/usr/bin/$binary"
    fi
    rm -f "$export_dir/usr/bin/$binary.armbian.orig"
  done

  [[ -s "$export_dir/etc/armbian-release" ]] || {
    echo "ERROR: exported Armbian rootfs is incomplete." >&2
    return 1
  }
  echo "Panther X2: exported fully configured Armbian rootfs to $export_dir"
}
