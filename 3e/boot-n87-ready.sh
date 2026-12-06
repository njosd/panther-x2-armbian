#!/usr/bin/env bash
# N87 READY/WAIT: inspect current state only. No persistent writes or state changes.
set -u

echo "Panther X2 N87 READY/WAIT"
echo "Policy=READ_ONLY"
echo "Automatic_TX=NO"
echo "Automatic_one_shot_probe=NO"
echo "Interface_admin_state_change=NO"
echo "IP_DHCP_ARP=NO"
echo "EEE_PHY_MDIO_MMIO_WRITES=NO"
echo "Evidence_output=console_only"
echo
echo "=== Kernel and boot identity ==="
uname -a
cat /proc/cmdline
if [[ -r /proc/device-tree/model ]]; then
  printf 'model='
  tr -d '\000' </proc/device-tree/model
  echo
fi

echo
echo "=== Network interfaces (read-only) ==="
ip -details link show 2>&1 || true
for field in operstate carrier address; do
  path="/sys/class/net/eth0/$field"
  if [[ -r "$path" ]]; then
    printf 'eth0.%s=' "$field"
    cat "$path"
  else
    echo "eth0.$field=unavailable"
  fi
done

echo
echo "=== PHY association (read-only) ==="
if [[ -r /sys/class/net/eth0/phydev/phy_id ]]; then
  printf 'phy_id='
  cat /sys/class/net/eth0/phydev/phy_id
  if [[ -r /sys/class/net/eth0/phydev/uevent ]]; then
    cat /sys/class/net/eth0/phydev/uevent
  fi
else
  echo "phydev=not-present (may be expected while eth0 remains DOWN)"
fi

echo
echo "=== Link and EEE status (read-only queries) ==="
ethtool eth0 2>&1 || true
ethtool --show-eee eth0 2>&1 || true

echo
echo "=== Recent kernel messages ==="
dmesg | tail -n 120

echo
echo "N87_STATE=READY_WAIT"
echo "N87_NEXT_ACTION=WAIT_FOR_EXPLICIT_OPERATOR_COMMAND"
echo "No TX frame was sent. No one-shot probe was executed."
echo "No interface/IP/EEE/PHY/MMIO state was changed."
