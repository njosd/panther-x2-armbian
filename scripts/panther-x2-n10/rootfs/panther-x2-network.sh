#!/bin/sh
# Panther X2 runtime provenance, wired-interface discovery, DHCP and final status.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
log() { printf '%s\n' "$*"; logger -t panther-x2-network -- "$*" 2>/dev/null || true; }
manifest_value() {
    [ -r /etc/panther-x2-build-manifest ] || return 0
    awk -F= -v key="$1" '$1 == key { sub(/^[^=]*=/, ""); print; exit }' /etc/panther-x2-build-manifest
}

KERNEL_RELEASE="$(uname -r)"
MODEL=unknown
[ ! -r /proc/device-tree/model ] || MODEL="$(tr -d '\000' < /proc/device-tree/model)"
DTB_FILE=dtb/rockchip/rk3566-panther-x2.dtb
DTB_RUNTIME_SHA=unavailable
[ ! -r /sys/firmware/fdt ] || DTB_RUNTIME_SHA="$(sha256sum /sys/firmware/fdt | awk '{print $1}')"

# Preserve the detailed key/value records for journal-based diagnostics.
log "runtime_kernel_release=$KERNEL_RELEASE"
log "runtime_device_model=$MODEL"
log "runtime_dtb_file=$DTB_FILE"
log "runtime_fdt_sha256=$DTB_RUNTIME_SHA"

MANIFEST=/etc/panther-x2-build-manifest
if [ -r "$MANIFEST" ]; then
    while IFS='=' read -r key value; do
        case "$key" in
            requested_kernel_version|kernel_release|source_repository|source_commit|source_branch|source_tag|build_timestamp_utc|config_repository|config_commit|config_path|config_git_blob_sha1|config_template_sha256|final_config_sha256|compiler_version|kernel_profile|modules_enabled|modules_built|modules_installed|modules_packaged|dts_selection|dts_source_git_blob_sha1|dts_default_git_blob_sha1|dtb_sha256)
                log "build_${key}=$value"
                ;;
        esac
    done < "$MANIFEST"
else
    log "build_manifest=UNAVAILABLE path=$MANIFEST"
fi

IFACE=none
MAC=none
LINK_STATE=unknown
LINK_SPEED=unknown
LINK_DUPLEX=unknown
DHCP_RESULT=NOT_RUN
IPV4=none
found=0

# Read PHY/link attributes after DHCP has had time to trigger negotiation.
# sysfs speed commonly returns -1 while the link is down or unresolved;
# never present that sentinel as a real Mbps value.
read_link_status() {
    sysnet="$1"
    state="$(cat "$sysnet/operstate" 2>/dev/null || echo unknown)"
    carrier="$(cat "$sysnet/carrier" 2>/dev/null || true)"
    speed="$(cat "$sysnet/speed" 2>/dev/null || true)"
    duplex="$(cat "$sysnet/duplex" 2>/dev/null || true)"

    case "$carrier" in
        1) state=up ;;
        0)
            state=down
            speed=unknown
            duplex=unknown
            ;;
        *)
            # Without a carrier signal, do not report negotiated parameters
            # unless the interface itself reports operstate=up.
            if [ "$state" != "up" ]; then
                speed=unknown
                duplex=unknown
            fi
            ;;
    esac
    case "$speed" in
        ''|*[!0-9]*|0) speed=unknown ;;
    esac
    case "$duplex" in
        full|half) : ;;
        *) duplex=unknown ;;
    esac

    LINK_STATE="$state"
    LINK_SPEED="$speed"
    LINK_DUPLEX="$duplex"
}
for sysnet in /sys/class/net/*; do
    [ -e "$sysnet" ] || continue
    iface=${sysnet##*/}
    [ "$iface" = "lo" ] && continue
    [ -e "$sysnet/device" ] || continue
    type="$(cat "$sysnet/type" 2>/dev/null || true)"
    [ "$type" = "1" ] || continue

    found=1
    IFACE="$iface"
    MAC="$(cat "$sysnet/address" 2>/dev/null || echo unknown)"
    log "interface_detected=$iface mac=$MAC"
    if ! ip link set dev "$iface" up; then
        DHCP_RESULT=INTERFACE_UP_FAILED
        log "interface_up=FAILED interface=$iface"
        continue
    fi

    # Initial observation is diagnostic only. PHY negotiation may still be in progress.
    read_link_status "$sysnet"
    log "interface_state_initial=$LINK_STATE speed_mbps=$LINK_SPEED duplex=$LINK_DUPLEX interface=$iface"
    if timeout 45s dhclient -1 -v \
        -pf "/run/dhclient-$iface.pid" \
        -lf "/var/lib/dhcp/dhclient-$iface.leases" "$iface"; then
        DHCP_RESULT=SUCCESS
        log "dhcp_result=SUCCESS interface=$iface"
    else
        DHCP_RESULT=FAILED
        log "dhcp_result=FAILED interface=$iface"
    fi
    # Refresh after DHCP completes so the summary reflects negotiated link state.
    read_link_status "$sysnet"
    log "interface_link_status=$LINK_STATE speed_mbps=$LINK_SPEED duplex=$LINK_DUPLEX carrier=$(cat "$sysnet/carrier" 2>/dev/null || echo unknown) interface=$iface"
    IPV4="$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | awk '{print $4}' | paste -sd, -)"
    [ -n "$IPV4" ] || IPV4=none
    log "ipv4_addresses=$IPV4 interface=$iface"
done
[ "$found" -eq 1 ] || log "ethernet_device=NOT_DETECTED"

# A compact, human-readable summary is printed after DHCP and before ttyS2 login.
log ""
log "========== PANTHER X2 KERNEL SCREENING BOOT STATUS =========="
log "System          : Debian GNU/Linux 12 (Bookworm)"
log "Board           : $MODEL"
log "Kernel          : $KERNEL_RELEASE (requested $(manifest_value requested_kernel_version))"
log "Kernel source   : $(manifest_value source_repository) @ $(manifest_value source_commit)"
log "Source branch   : $(manifest_value source_branch) (tag: $(manifest_value source_tag))"
log "Build time UTC  : $(manifest_value build_timestamp_utc)"
log "Kernel config   : $(manifest_value config_repository) @ $(manifest_value config_commit)"
log "Config path     : $(manifest_value config_path)"
log "Config SHA256   : $(manifest_value final_config_sha256)"
log "Config template : $(manifest_value config_template_sha256)"
log "Compiler        : $(manifest_value compiler_version)"
log "Kernel profile  : $(manifest_value kernel_profile)"
log "DTS selection   : $(manifest_value dts_selection)"
log "DTS source blob : $(manifest_value dts_source_git_blob_sha1)"
log "DTB file        : $DTB_FILE"
log "DTB build SHA256: $(manifest_value dtb_sha256)"
log "DTB runtime SHA : $DTB_RUNTIME_SHA"
log "Ethernet        : $IFACE"
log "MAC             : $MAC"
log "Link            : $LINK_STATE / ${LINK_SPEED}Mbps / $LINK_DUPLEX"
log "DHCP            : $DHCP_RESULT"
log "IPv4            : $IPV4"
log "Root filesystem : SU08G TF / 3E_DATA (ext4)"
log "eMMC access     : not mounted by Panther X2 initramfs"
log "==============================================="
exit 0
