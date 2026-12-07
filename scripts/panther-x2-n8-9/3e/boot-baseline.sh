#!/usr/bin/env bash
# 3E-BL-02: read-only startup baseline; no interface state changes or test frames.
set -u

OUTDIR=/evidence/baseline
mkdir -p "$OUTDIR"
STAMP="$(date -u +%Y%m%dT%H%M%S%N)"
LOG="$OUTDIR/3E-BL-01-$STAMP.txt"
run_baseline() {
FAIL=0
echo "Panther X2 3E-BL-02 read-only startup baseline"
echo "UTC=$STAMP"
echo "Kernel=$(uname -r)"
echo "Policy: read-only; do not raise eth0, alter EEE, configure IP, or transmit frames."
echo "Evidence=$LOG"

echo
echo "=== Pre-open interface state ==="
ip -details link show dev eth0 2>&1 || true

echo
echo "=== Interface state (read-only) ==="
ip -details link show dev eth0 2>&1 || true
if [[ -r /sys/class/net/eth0/carrier ]]; then
  echo "carrier=$(cat /sys/class/net/eth0/carrier)"
else
  echo "carrier=unavailable"
fi

echo
echo "=== PHY association ==="
if [[ -L /sys/class/net/eth0/phydev ]]; then
  ls -l /sys/class/net/eth0/phydev
  PHY_ID="$(cat /sys/class/net/eth0/phydev/phy_id 2>/dev/null)"
  PHY_DRIVER="$(basename "$(readlink /sys/class/net/eth0/phydev/driver 2>/dev/null)")"
  echo "phy_id=$PHY_ID"
  echo "phy_driver=$PHY_DRIVER"
  if [[ "$PHY_ID" = "0x001cc916" ]] && [[ "$PHY_DRIVER" = "RTL8211F Gigabit Ethernet" ]]; then
    PHY_LINK=PASS
  else
    PHY_LINK=FAIL
    FAIL=1
  fi
else
  echo "eth0 phydev sysfs link is absent"
  PHY_LINK=FAIL
  FAIL=1
fi
echo "RTL8211F PHY association and identity: $PHY_LINK"

echo
echo "=== Negotiated link ==="
LINK_OUT="$(ethtool eth0 2>&1)"
printf '%s\n' "$LINK_OUT"
LINK_OK=1
grep -Fq 'Speed: 1000Mb/s' <<< "$LINK_OUT" || LINK_OK=0
grep -Fq 'Duplex: Full' <<< "$LINK_OUT" || LINK_OK=0
grep -Fq 'Link detected: yes' <<< "$LINK_OUT" || LINK_OK=0
if [[ "$LINK_OK" -eq 1 ]]; then
  echo "1000Mbps/Full link: PASS"
else
  echo "1000Mbps/Full link: FAIL"
  FAIL=1
fi

echo
echo "=== EEE baseline ==="
EEE_OUT="$(ethtool --show-eee eth0 2>&1)"
printf '%s\n' "$EEE_OUT"
echo "EEE state recorded only; no ethtool --set-eee command is permitted."

if grep -Fq 'EEE status: enabled - active' <<< "$EEE_OUT"; then
  echo "EEE enabled/active: PASS"
else
  echo "EEE enabled/active: FAIL"
  FAIL=1
fi

echo
echo "=== Final interface and kernel snapshot ==="
ip -details link show dev eth0 2>&1 || true
cat /sys/class/net/eth0/carrier 2>&1 || true
cat /sys/class/net/eth0/operstate 2>&1 || true
dmesg | tail -n 120

echo
if [[ "$FAIL" -eq 0 ]]; then
  echo "3E_BL02_RESULT=PASS"
else
  echo "3E_BL02_RESULT=INCOMPLETE"
fi
echo "3E_BL02_TEST_FRAMES=NONE"
echo "3E_BL02_IP_CONFIGURATION=NONE"
echo "3E_BL02_DHCP_ARP=NONE"
echo "3E_BL02_EEE_POLICY=read-only"
echo "3E_BL02_LOG=$LOG"
return "$FAIL"
}

run_baseline 2>&1 | tee -a "$LOG"
statuses=( "${PIPESTATUS[@]}" )
rc="${statuses[0]}"
tee_rc="${statuses[1]}"
[[ "$tee_rc" -eq 0 ]] || rc=1
exit "$rc"
