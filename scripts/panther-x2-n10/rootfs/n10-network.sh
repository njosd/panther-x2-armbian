#!/bin/sh
# N10 runtime provenance, wired-interface discovery, DHCP and final status.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
log() { printf '%s\n' "$*"; logger -t n10-network -- "$*" 2>/dev/null || true; }
manifest_value() {
    [ -r /etc/n10-build-manifest ] || return 0
    awk -F= -v key="$1" '$1 == key { sub(/^[^=]*=/, ""); print; exit }' /etc/n10-build-manifest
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

MANIFEST=/etc/n10-build-manifest
if [ -r "$MANIFEST" ]; then
    while IFS='=' read -r key value; do
        case "$key" in
            kernel_release|source_repository|source_commit|source_branch|source_tag|build_timestamp_utc|config_repository|config_commit|config_path|config_git_blob_sha1|config_template_sha256|final_config_sha256|compiler_version|kernel_profile|modules_enabled|modules_built|modules_installed|modules_packaged|dts_selection|dts_source_git_blob_sha1|dts_default_git_blob_sha1|dtb_sha256)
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

    LINK_STATE="$(cat "$sysnet/operstate" 2>/dev/null || echo unknown)"
    [ ! -r "$sysnet/speed" ] || LINK_SPEED="$(cat "$sysnet/speed" 2>/dev/null || echo unknown)"
    [ ! -r "$sysnet/duplex" ] || LINK_DUPLEX="$(cat "$sysnet/duplex" 2>/dev/null || echo unknown)"
    log "interface_state=$LINK_STATE interface=$iface"
    if timeout 45s dhclient -1 -v \
        -pf "/run/dhclient-$iface.pid" \
        -lf "/var/lib/dhcp/dhclient-$iface.leases" "$iface"; then
        DHCP_RESULT=SUCCESS
        log "dhcp_result=SUCCESS interface=$iface"
    else
        DHCP_RESULT=FAILED
        log "dhcp_result=FAILED interface=$iface"
    fi
    IPV4="$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | awk '{print $4}' | paste -sd, -)"
    [ -n "$IPV4" ] || IPV4=none
    log "ipv4_addresses=$IPV4 interface=$iface"
done
[ "$found" -eq 1 ] || log "ethernet_device=NOT_DETECTED"

# A compact, human-readable summary is printed after DHCP and before ttyS2 login.
log ""
log "========== PANTHER X2 N10 BOOT STATUS =========="
log "System          : Debian GNU/Linux 12 (Bookworm)"
log "Board           : $MODEL"
log "Kernel          : $KERNEL_RELEASE"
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
log "eMMC access     : not mounted by N10 initramfs"
log "==============================================="
exit 0
