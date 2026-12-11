#!/usr/bin/env bash
# Export the final Armbian-configured root filesystem before image assembly.
# Called by Armbian's post_post_debootstrap_tweaks extension hook.


# Read-only lifecycle diagnostics. This function records identity and mount state;
# it never creates, removes, renames, or changes rootfs files.
function panther_rootfs_export_diag() {
  local stage="${1:?diagnostic stage required}"
  local source_root="${2:-}"
  local export_root="${3:-}"
  local path
  local -a paths=()
  [[ -n "$source_root" ]] && paths+=("$source_root" "$source_root/root" "$source_root/root/.not_logged_in_yet")
  [[ -n "$export_root" ]] && paths+=("$export_root" "$export_root/root" "$export_root/root/.not_logged_in_yet")
  echo "PANTHER_ROOTFS_DIAG_BEGIN stage=$stage timestamp=$(date --iso-8601=ns)"
  for path in "${paths[@]}"; do
    echo "PANTHER_ROOTFS_DIAG_PATH path=$path"
    if [[ -e "$path" || -L "$path" ]]; then
      stat -c 'PANTHER_ROOTFS_DIAG_STAT type=%F mode=%a uid=%u gid=%g inode=%i size=%s mtime=%y ctime=%z path=%n' "$path" || true
    else
      echo "PANTHER_ROOTFS_DIAG_MISSING path=$path"
    fi
    findmnt -T "$path" -o TARGET,SOURCE,FSTYPE,OPTIONS 2>&1 || true
  done
  if [[ -r /proc/self/mountinfo ]]; then
    echo "PANTHER_ROOTFS_DIAG_MOUNTINFO_BEGIN"
    grep -E 'work/rootfs|rootfs|armbian-build' /proc/self/mountinfo || true
    echo "PANTHER_ROOTFS_DIAG_MOUNTINFO_END"
  fi
  echo "PANTHER_ROOTFS_DIAG_END stage=$stage"
}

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

  # The first-login marker is created by Armbian's install_distribution_agnostic().
  # Check it on the source side before export so we can distinguish an upstream
  # lifecycle change/removal from an export-copy problem.
  local first_login_marker="$SDCARD/root/.not_logged_in_yet"
  local first_login_hook="$SDCARD/etc/profile.d/armbian-check-first-login.sh"
  if [[ -e "$first_login_hook" && ! -e "$first_login_marker" ]]; then
    echo "ERROR: Armbian first-login hook exists but its marker is absent before Panther export." >&2
    echo "Root directory contents at export time:" >&2
    ls -la "$SDCARD/root" >&2
    return 1
  fi
  if [[ -e "$first_login_marker" ]]; then
    echo "Panther export: upstream first-login marker present in source rootfs."
  else
    echo "Panther export: first-login hook is also absent; no marker expected."
  fi

  install -d -m 0755 "$export_dir"
  rsync -aHAX --numeric-ids --delete \
    --exclude='/dev/***' \
    --exclude='/proc/***' \
    --exclude='/sys/***' \
    --exclude='/run/***' \
    --exclude='/tmp/***' \
    "$SDCARD/" "$export_dir/"

  # Give the verified Panther X2 onboard Ethernet controller a stable eth0 name.
  # Match the udev ID_PATH captured on the running 6.1.193 reference system.
  local eth0_link_src="$repo_root/scripts/panther-x2-na/armbian/10-panther-x2-eth0.link"
  local eth0_link_dst="$export_dir/etc/systemd/network/10-panther-x2-eth0.link"
  [[ -s "$eth0_link_src" ]] || {
    echo "ERROR: Panther X2 eth0 systemd link rule is missing." >&2
    return 1
  }
  install -d -m 0755 "$export_dir/etc/systemd/network"
  install -m 0644 "$eth0_link_src" "$eth0_link_dst"
  grep -Fxq 'Path=platform-fe010000.ethernet' "$eth0_link_dst" || {
    echo "ERROR: Panther X2 eth0 rule does not match the verified onboard Ethernet path." >&2
    return 1
  }
  grep -Fxq 'Name=eth0' "$eth0_link_dst" || {
    echo "ERROR: Panther X2 eth0 rule does not assign eth0." >&2
    return 1
  }

  # Recreate empty runtime mountpoints after excluding their build-host contents.
  install -d -m 0755 "$export_dir/dev" "$export_dir/dev/pts" \
    "$export_dir/proc" "$export_dir/sys" "$export_dir/run"
  install -d -m 1777 "$export_dir/dev/shm" "$export_dir/run/lock" "$export_dir/tmp"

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
  if [[ -e "$first_login_marker" && ! -e "$export_dir/root/.not_logged_in_yet" ]]; then
    echo "ERROR: first-login marker exists in Armbian source rootfs but was not copied to export." >&2
    return 1
  fi
  echo "Panther export: first-login marker source/export status:"
  ls -ld "$first_login_marker" "$export_dir/root/.not_logged_in_yet" 2>&1 || true
  echo "Panther X2: exported fully configured Armbian rootfs to $export_dir"
  panther_rootfs_export_diag "export-hook-complete" "$SDCARD" "$export_dir"
}
