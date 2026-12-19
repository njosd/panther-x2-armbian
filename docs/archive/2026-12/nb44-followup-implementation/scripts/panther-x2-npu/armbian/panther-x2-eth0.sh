#!/usr/bin/env bash
# Assign a stable eth0 name only to the verified Panther X2 onboard Ethernet.
# Runs in Armbian's native final-rootfs tweak stage before image creation.

function post_post_debootstrap_tweaks__panther_x2_eth0() {
  [[ -n "${SDCARD:-}" && -d "$SDCARD/etc/systemd" ]] || {
    echo "ERROR: Panther X2 eth0 extension cannot locate the target rootfs." >&2
    return 1
  }

  local network_dir="$SDCARD/etc/systemd/network"
  local link_file="$network_dir/10-panther-x2-eth0.link"

  install -d -m 0755 "$network_dir"
  cat > "$link_file" <<'EOF'
# Stable name for the Panther X2 onboard Ethernet controller.
# Match the verified udev ID_PATH, not the kernel's transient interface name.
[Match]
Path=platform-fe010000.ethernet
Type=ether

[Link]
Name=eth0
EOF
  chmod 0644 "$link_file"

  grep -Fxq 'Path=platform-fe010000.ethernet' "$link_file" || {
    echo "ERROR: Panther X2 eth0 rule has an incorrect hardware path." >&2
    return 1
  }
  grep -Fxq 'Type=ether' "$link_file" || {
    echo "ERROR: Panther X2 eth0 rule does not restrict matching to Ethernet." >&2
    return 1
  }
  grep -Fxq 'Name=eth0' "$link_file" || {
    echo "ERROR: Panther X2 eth0 rule does not assign eth0." >&2
    return 1
  }

  display_alert "Panther X2 onboard Ethernet naming" "installed systemd .link rule: platform-fe010000.ethernet -> eth0" "info"
}
