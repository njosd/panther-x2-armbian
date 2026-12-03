#!/usr/bin/env bash
# N8-3 single-frame RTL8211F PCS loopback. Explicitly invoked; never autostarted.
set -Eeuo pipefail

MODULE_NAME=panther_n8_3_phy_pcs
MODULE_FILE="$(cd -- "$(dirname -- "$0")" && pwd)/panther_n8_3_phy_pcs.ko"
FRAME_TOOL="$(cd -- "$(dirname -- "$0")" && pwd)/phy-pcs-loopback-frame.py"
PARAM="/sys/module/$MODULE_NAME/parameters/enable"
LOGDIR=/evidence/n8-3
mkdir -p "$LOGDIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
LOG="$LOGDIR/N8-3-PHY-PCS-$STAMP.txt"
exec > >(tee -a "$LOG") 2>&1

state_enabled() {
    [[ -r "$PARAM" ]] || return 1
    case "$(cat "$PARAM" 2>/dev/null | tr -d '[:space:]')" in
        Y|y|1|true|TRUE) return 0 ;;
        *) return 1 ;;
    esac
}

cleanup() {
    local rc=$?
    trap - EXIT
    echo
    echo "=== N8-3 cleanup ==="
    if [[ -e "$PARAM" ]] && state_enabled; then
        echo "Requesting phylib loopback disable..."
        if ! echo 0 > "$PARAM"; then
            echo "CRITICAL: disable request failed; do not unload the helper."
        fi
    fi
    if [[ -d "/sys/module/$MODULE_NAME" ]]; then
        if state_enabled; then
            echo "CRITICAL: helper remains enabled/pinned; leave it loaded for recovery."
        else
            rmmod "$MODULE_NAME" || echo "WARNING: helper unload failed."
        fi
    fi
    echo "N8_3_EXIT_STATUS=$rc"
    echo "N8_3_LOG=$LOG"
    exit "$rc"
}
trap cleanup EXIT

echo "Panther X2 Project A — N8-3 RTL8211F PHY PCS internal loopback"
echo "UTC=$STAMP"
echo "Policy: one 64-byte Ethernet frame; no IP/DHCP/ARP; outgoing packet taps do not count as RX."
echo "Kernel=$(uname -r)"
echo "Evidence=$LOG"

[[ "$(uname -r)" == "6.18.63+" ]] || { echo "STOP: unexpected kernel release"; exit 2; }
[[ $EUID -eq 0 ]] || { echo "STOP: run as root"; exit 2; }
[[ -s "$MODULE_FILE" && -s "$FRAME_TOOL" ]] || { echo "STOP: N8-3 overlay files are incomplete"; exit 2; }
command -v insmod >/dev/null
command -v rmmod >/dev/null
command -v ethtool >/dev/null
command -v ip >/dev/null
command -v python3 >/dev/null

echo
echo "=== Read-only preflight ==="
cat /sys/class/net/eth0/phydev/phy_id
readlink -f /sys/class/net/eth0/phydev/driver
cat /sys/class/net/eth0/carrier
ip -details link show dev eth0
ethtool eth0
ethtool --show-eee eth0 || true

[[ "$(cat /sys/class/net/eth0/phydev/phy_id)" == "0x001cc916" ]] || { echo "STOP: unexpected PHY ID"; exit 2; }
[[ "$(basename "$(readlink -f /sys/class/net/eth0/phydev/driver)")" == "RTL8211F Gigabit Ethernet" ]] || { echo "STOP: unexpected PHY driver"; exit 2; }
[[ "$(cat /sys/class/net/eth0/carrier)" == "1" ]] || { echo "STOP: carrier is not up"; exit 2; }
ethtool eth0 | grep -Fq 'Speed: 1000Mb/s' || { echo "STOP: link is not 1000Mbps"; exit 2; }
ethtool eth0 | grep -Fq 'Duplex: Full' || { echo "STOP: link is not Full Duplex"; exit 2; }
ethtool eth0 | grep -Fq 'Link detected: yes' || { echo "STOP: link is not detected"; exit 2; }
if ip -o -4 addr show dev eth0 | grep -q .; then
    echo "STOP: eth0 has an IPv4 address; this test requires the isolated no-L3 3E baseline."
    exit 2
fi
if ip route show dev eth0 | grep -q .; then
    echo "STOP: eth0 has a route; this test requires the isolated no-L3 3E baseline."
    exit 2
fi
[[ ! -e "/sys/module/$MODULE_NAME" ]] || { echo "STOP: helper module is already loaded"; exit 2; }

echo
echo "=== Load inert helper (PHY loopback remains OFF) ==="
insmod "$MODULE_FILE"
[[ -r "$PARAM" ]] || { echo "STOP: helper enable parameter is missing"; exit 2; }
if state_enabled; then
    echo "STOP: helper unexpectedly loaded with loopback enabled."
    exit 2
fi

echo
echo "=== Explicitly enable phylib PHY PCS loopback ==="
echo 1 > "$PARAM"
state_enabled || { echo "STOP: helper did not report enabled state"; exit 2; }

echo
echo "=== Send exactly one frame and require real RX ==="
python3 "$FRAME_TOOL" eth0

echo
echo "=== Explicitly disable loopback and verify restoration ==="
echo 0 > "$PARAM"
if state_enabled; then
    echo "STOP: helper still reports enabled after disable."
    exit 1
fi

RESTORED=0
for _ in $(seq 1 30); do
    if [[ "$(cat /sys/class/net/eth0/carrier 2>/dev/null || echo 0)" == "1" ]] &&
       ethtool eth0 2>/dev/null | grep -Fq 'Speed: 1000Mb/s' &&
       ethtool eth0 2>/dev/null | grep -Fq 'Duplex: Full' &&
       ethtool eth0 2>/dev/null | grep -Fq 'Link detected: yes'; then
        RESTORED=1
        break
    fi
    sleep 1
done
[[ "$RESTORED" -eq 1 ]] || { echo "STOP: original 1000Mbps/Full link did not return within 30 seconds"; exit 1; }

echo
echo "=== Final read-only state ==="
cat /sys/class/net/eth0/carrier
cat /sys/class/net/eth0/operstate
ethtool eth0
ethtool --show-eee eth0 || true
echo "N8_3_PHY_PCS_LOOPBACK_RESULT=PASS"
echo "N8_3_TEST_FRAMES_SENT=1"
echo "N8_3_TEST_FRAME_BYTES=64"
echo "N8_3_PACKET_OUTGOING_COUNTED_AS_RX=no"
echo "N8_3_IP_DHCP_ARP=none"
