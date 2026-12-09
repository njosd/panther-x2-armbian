#!/bin/sh
# N10 runtime provenance, wired-interface discovery and one-shot DHCP.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
log() { printf '%s\n' "$*"; logger -t n10-network -- "$*" 2>/dev/null || true; }

log "runtime_kernel_release=$(uname -r)"
if [ -r /proc/device-tree/model ]; then model="$(tr -d '\000' < /proc/device-tree/model)"; else model=unknown; fi
log "runtime_device_model=$model"
log "runtime_dtb_file=dtb/rockchip/rk3566-panther-x2.dtb"
if [ -r /sys/firmware/fdt ]; then
    log "runtime_fdt_sha256=$(sha256sum /sys/firmware/fdt | awk '{print $1}')"
else
    log "runtime_fdt_sha256=unavailable"
fi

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

found=0
for sysnet in /sys/class/net/*; do
    [ -e "$sysnet" ] || continue
    iface=${sysnet##*/}
    [ "$iface" = "lo" ] && continue
    [ -e "$sysnet/device" ] || continue
    type="$(cat "$sysnet/type" 2>/dev/null || true)"
    [ "$type" = "1" ] || continue

    found=1
    mac="$(cat "$sysnet/address" 2>/dev/null || echo unknown)"
    log "interface_detected=$iface mac=$mac"
    if ! ip link set dev "$iface" up; then
        log "interface_up=FAILED interface=$iface"
        continue
    fi

    state="$(cat "$sysnet/operstate" 2>/dev/null || echo unknown)"
    log "interface_state=$state interface=$iface"
    if timeout 45s dhclient -1 -v \
        -pf "/run/dhclient-$iface.pid" \
        -lf "/var/lib/dhcp/dhclient-$iface.leases" "$iface"; then
        log "dhcp_result=SUCCESS interface=$iface"
    else
        log "dhcp_result=FAILED interface=$iface"
    fi
    addresses="$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | awk '{print $4}' | paste -sd, -)"
    [ -n "$addresses" ] || addresses=none
    log "ipv4_addresses=$addresses interface=$iface"
done
[ "$found" -eq 1 ] || log "ethernet_device=NOT_DETECTED"
exit 0
