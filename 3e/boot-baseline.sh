#!/usr/bin/env bash
# 3E-BL-01: automatic startup baseline; no test frames or L3 configuration.
set -u

OUTDIR=/evidence/baseline
mkdir -p "$OUTDIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)-$"
LOG="$OUTDIR/3E-BL-01-$STAMP.txt"
run_baseline() {
FAIL=0
echo "Panther X2 3E-BL-01 automatic startup baseline"
echo "UTC=$STAMP"
echo "Kernel=$(uname -r)"
echo "Policy: eth0 UP for PHY negotiation; no IP/DHCP/ARP/test-frame traffic."
echo "Evidence=$LOG"

echo
echo "=== Pre-open interface state ==="
ip -details link show dev eth0 2>&1 || true

echo
echo "=== Enable eth0 and wait for carrier ==="
if ip link set dev eth0 up; then
  echo "eth0 administrative UP: PASS"
else
  echo "eth0 administrative UP: FAIL"
  FAIL=1
fi

CARRIER=0
for ((i=0; i<45; i++)); do
  if [[ -r /sys/class/net/eth0/carrier ]] && [[ "$(cat /sys/class/net/eth0/carrier 2>/dev/null)" = "1" ]]; then
    CARRIER=1
    break
  fi
  sleep 1
done
echo "carrier=$CARRIER (wait_limit_seconds=45)"
if [[ "$CARRIER" -ne 1 ]]; then
  echo "Carrier check: FAIL"
  FAIL=1
else
  echo "Carrier check: PASS"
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
if grep -Fq 'EEE status: disabled' <<< "$EEE_OUT"; then
  echo "EEE was disabled; requesting EEE enabled for the fixed BL-01 baseline."
  ethtool --set-eee eth0 eee on
  EEE_OUT="$(ethtool --show-eee eth0 2>&1)"
  printf '%s\n' "$EEE_OUT"
fi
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
  echo "3E_BL01_RESULT=PASS"
else
  echo "3E_BL01_RESULT=INCOMPLETE"
fi
echo "3E_BL01_TEST_FRAMES=NONE"
echo "3E_BL01_IP_CONFIGURATION=NONE"
echo "3E_BL01_DHCP_ARP=NONE"
echo "3E_BL01_EEE_TARGET=enabled-active"
echo "3E_BL01_LOG=$LOG"
return "$FAIL"
}

run_baseline 2>&1 | tee -a "$LOG"
statuses=( "${PIPESTATUS[@]}" )
rc="${statuses[0]}"
tee_rc="${statuses[1]}"
[[ "$tee_rc" -eq 0 ]] || rc=1
exit "$rc"
