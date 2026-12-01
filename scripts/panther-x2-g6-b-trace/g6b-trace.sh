#!/bin/sh
# G6-B RAM-only trace controller. No arguments means help only.
# Never sends packets, changes interfaces, or mounts persistent storage.
PATH=/bin:/sbin
export PATH
TRACEFS=/sys/kernel/tracing
STATE=/tmp/g6b-trace-state
TRACE_OUT=/tmp/g6b-trace.txt
EVENTS='net/net_dev_queue net/net_dev_start_xmit net/net_dev_xmit dma/dma_map_phys dma/dma_unmap_phys skb/consume_skb skb/kfree_skb'

usage() {
    cat <<'EOF'
G6-B phased RAM-only trace controller

Read-only:
  g6b-trace.sh help
  g6b-trace.sh status
  g6b-trace.sh inspect       # N3: event formats and per-CPU stats

Explicitly gated state-changing phases:
  g6b-trace.sh mount         # N3: temporary tracefs mount
  g6b-trace.sh register      # N4: filters + four G6-B probes; remains disabled
  g6b-trace.sh start         # N7: clear trace, enable events, BEGIN marker
  g6b-trace.sh stop          # N7: END marker, stop tracing, disable our events
  g6b-trace.sh capture       # N7: save trace and stats under /tmp
  g6b-trace.sh cleanup       # remove only resources recorded in this script's RAM ledger

This script never invokes panther-abcd-tx or g6b-tx-once.
Each phase requires its own authorization. No automatic action occurs at boot.
EOF
}
say() { printf '%s\n' "$*"; }
fail() { printf 'ERROR: %s\n' "$*" >&2; return 1; }
mp() { MP=$STATE/$1; }
is_set() { mp "$1"; test -s "$MP"; }
set_mark() { mp "$1"; printf '1\n' > "$MP"; }
clear_mark() { mp "$1"; : > "$MP"; }

mount_state() {
    MOUNTED=0
    MOUNT_TYPE=
    test -r /proc/mounts || { fail "/proc/mounts unavailable"; return 1; }
    while read -r mdev mdir mtype mopts mrest; do
        if test "$mdir" = "$TRACEFS"; then MOUNTED=1; MOUNT_TYPE=$mtype; fi
    done < /proc/mounts
}
read_tracing() {
    test -r "$TRACEFS/tracing_on" || { fail "tracing_on unavailable"; return 1; }
    TRACING=$(cat "$TRACEFS/tracing_on") || return 1
}
event_enable() { ENABLE_FILE=$TRACEFS/events/$1/enable; }
event_filter() { FILTER_FILE=$TRACEFS/events/$1/filter; }

global_idle() {
    read_tracing || return 1
    case "$TRACING" in 0|1) ;; *) fail "unexpected tracing_on=$TRACING"; return 1 ;; esac
    test -r "$TRACEFS/current_tracer" || { fail "current_tracer unavailable"; return 1; }
    CURRENT_TRACER=$(cat "$TRACEFS/current_tracer") || return 1
    test "$CURRENT_TRACER" = nop || { fail "current_tracer=$CURRENT_TRACER; refusing to overlap another tracer"; return 1; }
    for f in "$TRACEFS"/events/*/*/enable; do
        test -f "$f" || continue
        v=$(cat "$f") || { fail "cannot read $f"; return 1; }
        test "$v" = 0 || { fail "event already enabled: $f=$v"; return 1; }
    done
}
target_events_clean() {
    for e in $EVENTS; do
        event_enable "$e"; event_filter "$e"
        test -r "$ENABLE_FILE" && test -w "$ENABLE_FILE" || { fail "event enable unavailable: $e"; return 1; }
        test -r "$FILTER_FILE" && test -w "$FILTER_FILE" || { fail "event filter unavailable: $e"; return 1; }
        ev=$(cat "$ENABLE_FILE") || return 1
        fv=$(cat "$FILTER_FILE") || return 1
        test "$ev" = 0 || { fail "$e already enabled"; return 1; }
        test "$fv" = none || { fail "$e has pre-existing filter '$fv'"; return 1; }
    done
}
status_marker() { if is_set "$1"; then printf '%s=YES\n' "$1"; else printf '%s=NO\n' "$1"; fi; }

do_status() {
    say "=== G6-B trace status (read-only) ==="
    mount_state || return 1
    if test "$MOUNTED" -eq 1; then printf 'tracefs_mount=YES type=%s\n' "$MOUNT_TYPE"; else say "tracefs_mount=NO"; fi
    if test "$MOUNTED" -eq 1 && test -r "$TRACEFS/tracing_on"; then read_tracing && printf 'tracing_on=%s\n' "$TRACING"; else say "tracing_on=UNAVAILABLE"; fi
    for m in mount_owned mountpoint_owned tracing_owned trace_session_started \
        probe_stmmac_xmit probe_tx_owner probe_tail_ptr probe_wb_status \
        filter_net_dev_queue filter_net_dev_start_xmit filter_net_dev_xmit filter_dma_map_phys filter_dma_unmap_phys \
        enabled_net_dev_queue enabled_net_dev_start_xmit enabled_net_dev_xmit enabled_dma_map_phys enabled_dma_unmap_phys enabled_consume_skb enabled_kfree_skb enabled_probe_stmmac_xmit enabled_probe_tx_owner enabled_probe_tail_ptr enabled_probe_wb_status capture_done
    do status_marker "$m"; done
}

do_mount() {
    mkdir -p "$STATE" || { fail "cannot create RAM ledger"; return 1; }
    mount_state || return 1
    if test "$MOUNTED" -eq 1; then
        if is_set mount_owned && test "$MOUNT_TYPE" = tracefs; then say "tracefs already mounted and script-owned"; return 0; fi
        fail "$TRACEFS already mounted (type=$MOUNT_TYPE); refusing to adopt/unmount"; return 1
    fi
    if is_set mount_owned; then fail "ledger claims mount ownership but mount is absent"; return 1; fi
    if test -d "$TRACEFS"; then
        if ! is_set mountpoint_owned; then clear_mark mountpoint_owned || return 1; fi
    else
        set_mark mountpoint_owned || { fail "cannot record mountpoint ownership"; return 1; }
        mkdir "$TRACEFS" || { clear_mark mountpoint_owned; fail "cannot create $TRACEFS"; return 1; }
    fi
    set_mark mount_owned || { fail "cannot record intended tracefs mount ownership"; return 1; }
    if ! mount -t tracefs tracefs "$TRACEFS"; then
        mount_state || return 1
        if test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs; then
            fail "mount returned failure but tracefs is present; ownership marker retained for recovery"
            return 1
        fi
        clear_mark mount_owned
        if is_set mountpoint_owned && rmdir "$TRACEFS"; then clear_mark mountpoint_owned; fi
        fail "tracefs mount failed"
        return 1
    fi
    mount_state || return 1
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs || { fail "mount not confirmed by /proc/mounts; ownership marker retained"; return 1; }
    say "tracefs mounted; ownership recorded in RAM ledger"
}

inspect_format() {
    ff=$TRACEFS/events/$1/format
    printf '\n--- %s ---\n' "$1"
    test -r "$ff" || { printf 'NOT AVAILABLE: %s\n' "$ff"; return 1; }
    cat "$ff"
}
do_inspect() {
    mount_state || return 1
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs && is_set mount_owned || { fail "inspect requires this script's tracefs mount"; return 1; }
    say "=== N3 read-only tracefs inspection ==="
    test -r "$TRACEFS/available_events" || { fail "available_events unavailable"; return 1; }
    irc=0
    for e in $EVENTS; do inspect_format "$e" || irc=1; done
    say ""; say "--- buffer_size_kb ---"
    if test -r "$TRACEFS/buffer_size_kb"; then cat "$TRACEFS/buffer_size_kb"; else say "NOT AVAILABLE"; fi
    say ""; say "--- per-CPU stats ---"
    found=0
    for f in "$TRACEFS"/per_cpu/cpu*/stats; do
        if test -r "$f"; then found=1; printf '\n[%s]\n' "$f"; cat "$f"; fi
    done
    test "$found" -eq 1 || { say "per-CPU stats unavailable"; irc=1; }
    return "$irc"
}

no_resources() {
    for m in tracing_owned trace_session_started probe_stmmac_xmit probe_tx_owner probe_tail_ptr probe_wb_status \
        filter_net_dev_queue filter_net_dev_start_xmit filter_net_dev_xmit filter_dma_map_phys filter_dma_unmap_phys \
        enabled_net_dev_queue enabled_net_dev_start_xmit enabled_net_dev_xmit enabled_dma_map_phys enabled_dma_unmap_phys enabled_consume_skb enabled_kfree_skb \
        enabled_probe_stmmac_xmit enabled_probe_tx_owner enabled_probe_tail_ptr enabled_probe_wb_status
    do is_set "$m" && { fail "ledger already contains $m"; return 1; }; done
    return 0
}
set_filter() {
    e=$1; m=$2; expr=$3
    event_filter "$e"
    set_mark "$m" || { fail "cannot record filter ownership: $e"; return 1; }
    if ! printf '%s\n' "$expr" > "$FILTER_FILE"; then
        if ! printf '0\n' > "$FILTER_FILE"; then fail "filter write/rollback failed: $e; ledger retained"; return 1; fi
        clear_mark "$m"
        fail "filter write failed: $e"
        return 1
    fi
}
delete_probe() {
    m=$1; n=$2
    is_set "$m" || return 0
    if test -d "$TRACEFS/events/g6b/$n"; then
        printf '%s\n' "-:g6b/$n" >> "$TRACEFS/kprobe_events" || { fail "probe removal failed: g6b/$n"; return 1; }
        if test -d "$TRACEFS/events/g6b/$n"; then fail "probe directory remains after delete: g6b/$n"; return 1; fi
    fi
    clear_mark "$m" || { fail "probe removed but ledger clear failed: $m"; return 1; }
}
clear_filter() {
    e=$1; m=$2; expected=$3
    is_set "$m" || return 0
    event_filter "$e"
    actual=$(cat "$FILTER_FILE") || return 1
    test "$actual" = "$expected" || { fail "filter changed outside this script ($e=$actual); refusing to overwrite"; return 1; }
    printf '0\n' > "$FILTER_FILE" || { fail "filter clear failed: $e"; return 1; }
    actual=$(cat "$FILTER_FILE") || return 1
    test "$actual" = none || { fail "filter did not return to none ($e=$actual); ledger retained"; return 1; }
    clear_mark "$m"
}
rollback_register() {
    rr=0
    delete_probe probe_wb_status wb_status || rr=1
    delete_probe probe_tail_ptr tail_ptr || rr=1
    delete_probe probe_tx_owner tx_owner || rr=1
    delete_probe probe_stmmac_xmit stmmac_xmit || rr=1
    clear_filter dma/dma_unmap_phys filter_dma_unmap_phys 'device == "fe010000.ethernet"' || rr=1
    clear_filter dma/dma_map_phys filter_dma_map_phys 'device == "fe010000.ethernet"' || rr=1
    clear_filter net/net_dev_xmit filter_net_dev_xmit 'name == "eth0"' || rr=1
    clear_filter net/net_dev_start_xmit filter_net_dev_start_xmit 'name == "eth0"' || rr=1
    clear_filter net/net_dev_queue filter_net_dev_queue 'name == "eth0"' || rr=1
    if test "$rr" -eq 0; then say "registration_rollback=COMPLETE"; else say "registration_rollback=CLEANUP_INCOMPLETE; preserve ledger"; fi
    return "$rr"
}
add_probe() {
    m=$1; definition=$2; n=$3
    set_mark "$m" || { fail "cannot record probe ownership: $n"; return 1; }
    if ! printf '%s\n' "$definition" >> "$TRACEFS/kprobe_events"; then
        if test -d "$TRACEFS/events/g6b/$n"; then
            fail "probe write reported failure but event exists; ownership retained for rollback: $n"
        else
            clear_mark "$m"
            fail "probe registration failed: $n"
        fi
        return 1
    fi
}
do_register() {
    mount_state || return 1
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs && is_set mount_owned || { fail "register requires this script's tracefs mount"; return 1; }
    no_resources || return 1
    global_idle || return 1
    target_events_clean || return 1
    test ! -d "$TRACEFS/events/g6b" || { fail "probe group g6b already exists; refusing to adopt"; return 1; }
    test -w "$TRACEFS/kprobe_events" || { fail "kprobe_events not writable"; return 1; }

    set_filter net/net_dev_queue filter_net_dev_queue 'name == "eth0"' || { rollback_register; return 1; }
    set_filter net/net_dev_start_xmit filter_net_dev_start_xmit 'name == "eth0"' || { rollback_register; return 1; }
    set_filter net/net_dev_xmit filter_net_dev_xmit 'name == "eth0"' || { rollback_register; return 1; }
    set_filter dma/dma_map_phys filter_dma_map_phys 'device == "fe010000.ethernet"' || { rollback_register; return 1; }
    set_filter dma/dma_unmap_phys filter_dma_unmap_phys 'device == "fe010000.ethernet"' || { rollback_register; return 1; }

    add_probe probe_stmmac_xmit 'p:g6b/stmmac_xmit stmmac_xmit skb=$arg1:u64 dev=$arg2:u64 len=+104($arg1):u32 data_len=+108($arg1):u32 data=+192($arg1):u64' stmmac_xmit || { rollback_register; return 1; }
    add_probe probe_tx_owner 'r:g6b/tx_owner dwmac4_set_tx_owner desc=$arg1:u64 des0=+0($arg1):x32 des1=+4($arg1):x32 des2=+8($arg1):x32 des3=+12($arg1):x32' tx_owner || { rollback_register; return 1; }
    add_probe probe_tail_ptr 'r:g6b/tail_ptr dwmac4_set_tx_tail_ptr priv=$arg1:u64 ioaddr=$arg2:u64 tail_ptr=$arg3:x32 chan=$arg4:u32' tail_ptr || { rollback_register; return 1; }
    add_probe probe_wb_status 'r:g6b/wb_status dwmac4_wrback_get_tx_status desc=$arg2:u64 des3=+12($arg2):x32 ret=$retval:s32' wb_status || { rollback_register; return 1; }

    say "registration=PASS; seven static events prepared and four probes registered"
    say "All events remain disabled; tracing_on is preserved at its pre-existing value; no sender was invoked."
}
enable_event() {
    e=$1; m=$2
    event_enable "$e"
    set_mark "$m" || { fail "cannot record event ownership: $e"; return 1; }
    if ! printf '1\n' > "$ENABLE_FILE"; then
        if ! printf '0\n' > "$ENABLE_FILE"; then fail "event enable/rollback failed: $e; ledger retained"; return 1; fi
        clear_mark "$m"
        fail "event enable failed: $e"
        return 1
    fi
    enabled_check=$(cat "$ENABLE_FILE") || return 1
    test "$enabled_check" = 1 || { fail "event did not remain enabled: $e"; return 1; }
}
disable_event() {
    e=$1; m=$2
    is_set "$m" || return 0
    event_enable "$e"
    printf '0\n' > "$ENABLE_FILE" || { fail "event disable failed: $e"; return 1; }
    disabled_check=$(cat "$ENABLE_FILE") || return 1
    test "$disabled_check" = 0 || { fail "event remains enabled: $e"; return 1; }
    clear_mark "$m"
}
enable_probe() {
    n=$1; m=$2
    ENABLE_FILE=$TRACEFS/events/g6b/$n/enable
    test -r "$ENABLE_FILE" && test -w "$ENABLE_FILE" || { fail "probe enable unavailable: g6b/$n"; return 1; }
    set_mark "$m" || { fail "cannot record probe enable ownership: $n"; return 1; }
    if ! printf '1\\n' > "$ENABLE_FILE"; then
        if ! printf '0\\n' > "$ENABLE_FILE"; then fail "probe enable/rollback failed: $n; ledger retained"; return 1; fi
        clear_mark "$m"
        fail "probe enable failed: $n"
        return 1
    fi
    enabled_check=$(cat "$ENABLE_FILE") || return 1
    test "$enabled_check" = 1 || { fail "probe did not remain enabled: $n"; return 1; }
}
disable_probe() {
    n=$1; m=$2
    is_set "$m" || return 0
    ENABLE_FILE=$TRACEFS/events/g6b/$n/enable
    printf '0\\n' > "$ENABLE_FILE" || { fail "probe disable failed: $n"; return 1; }
    disabled_check=$(cat "$ENABLE_FILE") || return 1
    test "$disabled_check" = 0 || { fail "probe remains enabled: $n"; return 1; }
    clear_mark "$m"
}
disable_our_probes() {
    pr=0
    disable_probe wb_status enabled_probe_wb_status || pr=1
    disable_probe tail_ptr enabled_probe_tail_ptr || pr=1
    disable_probe tx_owner enabled_probe_tx_owner || pr=1
    disable_probe stmmac_xmit enabled_probe_stmmac_xmit || pr=1
    return "$pr"
}
disable_our_events() {
    dr=0
    disable_event skb/kfree_skb enabled_kfree_skb || dr=1
    disable_event skb/consume_skb enabled_consume_skb || dr=1
    disable_event dma/dma_unmap_phys enabled_dma_unmap_phys || dr=1
    disable_event dma/dma_map_phys enabled_dma_map_phys || dr=1
    disable_event net/net_dev_xmit enabled_net_dev_xmit || dr=1
    disable_event net/net_dev_start_xmit enabled_net_dev_start_xmit || dr=1
    disable_event net/net_dev_queue enabled_net_dev_queue || dr=1
    disable_our_probes || dr=1
    return "$dr"
}
save_stats() {
    phase=$1; sfound=0
    for f in "$TRACEFS"/per_cpu/cpu*/stats; do
        test -r "$f" || continue
        sfound=1
        cdir=${f%/stats}
        cpu=${cdir##*/}
        cat "$f" > "$STATE/${phase}_${cpu}.stats" || { fail "cannot save stats for $cpu"; return 1; }
    done
    test "$sfound" -eq 1 || { fail "no per-CPU stats found"; return 1; }
}
filters_expected() {
    for spec in \
        'net/net_dev_queue|name == "eth0"' \
        'net/net_dev_start_xmit|name == "eth0"' \
        'net/net_dev_xmit|name == "eth0"' \
        'dma/dma_map_phys|device == "fe010000.ethernet"' \
        'dma/dma_unmap_phys|device == "fe010000.ethernet"'
    do
        old_ifs=$IFS
        IFS='|'
        set -- $spec
        IFS=$old_ifs
        event_filter "$1"
        actual=$(cat "$FILTER_FILE") || return 1
        test "$actual" = "$2" || { fail "filter changed after registration: $1 ($actual)"; return 1; }
    done
}

do_start() {
    mount_state || return 1
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs && is_set mount_owned || { fail "start requires this script's tracefs mount"; return 1; }
    for m in probe_stmmac_xmit probe_tx_owner probe_tail_ptr probe_wb_status; do is_set "$m" || { fail "missing probe $m"; return 1; }; done
    is_set tracing_owned && { fail "tracing session already recorded"; return 1; }
    is_set trace_session_started && { fail "previous trace session has not been captured/cleaned"; return 1; }
    global_idle || return 1
    clear_mark capture_done || return 1
    filters_expected || return 1
    for e in $EVENTS; do
        event_enable "$e"
        test -r "$ENABLE_FILE" || { fail "registered event disappeared: $e"; return 1; }
        registered_enable=$(cat "$ENABLE_FILE") || return 1
        test "$registered_enable" = 0 || { fail "registered event not disabled: $e"; return 1; }
    done
    for n in stmmac_xmit tx_owner tail_ptr wb_status; do
        test -d "$TRACEFS/events/g6b/$n" || { fail "registered probe disappeared: g6b/$n"; return 1; }
        pv=$(cat "$TRACEFS/events/g6b/$n/enable") || return 1
        test "$pv" = 0 || { fail "probe already enabled: g6b/$n"; return 1; }
    done
    read_tracing || return 1
    BASELINE_TRACING=$TRACING
    case "$BASELINE_TRACING" in 0|1) ;; *) fail "unexpected baseline tracing_on=$BASELINE_TRACING"; return 1 ;; esac
    printf '%s\\n' "$BASELINE_TRACING" > "$STATE/tracing_baseline" || { fail "cannot record tracing baseline"; return 1; }
    set_mark tracing_owned || { fail "cannot record tracing ownership"; return 1; }
    set_mark trace_session_started || { clear_mark tracing_owned; fail "cannot record trace-session ownership"; return 1; }

    # Quiesce global tracing before enabling any event, including on the N4 baseline=1.
    if ! printf '0\\n' > "$TRACEFS/tracing_on"; then
        fail "cannot quiesce tracing before event setup; ownership ledger retained"
        return 1
    fi
    read_tracing || { fail "cannot verify tracing quiescence; ledger retained"; return 1; }
    test "$TRACING" = 0 || { fail "tracing_on did not become 0 before event setup; ledger retained"; return 1; }

    for cpu in cpu0 cpu1 cpu2 cpu3; do
        : > "$STATE/before_$cpu.stats"
        : > "$STATE/after_$cpu.stats"
    done
    save_stats before || { fail "cannot save pre-capture stats; ledger retained"; return 1; }
    enable_event net/net_dev_queue enabled_net_dev_queue || { disable_our_events; return 1; }
    enable_event net/net_dev_start_xmit enabled_net_dev_start_xmit || { disable_our_events; return 1; }
    enable_event net/net_dev_xmit enabled_net_dev_xmit || { disable_our_events; return 1; }
    enable_event dma/dma_map_phys enabled_dma_map_phys || { disable_our_events; return 1; }
    enable_event dma/dma_unmap_phys enabled_dma_unmap_phys || { disable_our_events; return 1; }
    enable_event skb/consume_skb enabled_consume_skb || { disable_our_events; return 1; }
    enable_event skb/kfree_skb enabled_kfree_skb || { disable_our_events; return 1; }
    enable_probe stmmac_xmit enabled_probe_stmmac_xmit || { disable_our_events; return 1; }
    enable_probe tx_owner enabled_probe_tx_owner || { disable_our_events; return 1; }
    enable_probe tail_ptr enabled_probe_tail_ptr || { disable_our_events; return 1; }
    enable_probe wb_status enabled_probe_wb_status || { disable_our_events; return 1; }

    printf '\\n' > "$TRACEFS/trace" || { disable_our_events; fail "trace buffer reset failed; ledger retained"; return 1; }
    if ! printf '1\\n' > "$TRACEFS/tracing_on"; then
        disable_our_events
        fail "cannot enable tracing capture window; ownership ledger retained"
        return 1
    fi
    read_tracing || { fail "cannot verify capture tracing state; ledger retained"; return 1; }
    test "$TRACING" = 1 || { fail "tracing_on is not 1 during capture; ledger retained"; return 1; }
    if ! printf 'G6B_BEGIN\\n' > "$TRACEFS/trace_marker"; then
        printf '0\\n' > "$TRACEFS/tracing_on" || { fail "BEGIN marker failed and tracing quiesce failed; ledger retained"; return 1; }
        disable_our_events || { fail "BEGIN marker failed and event disable incomplete; ledger retained"; return 1; }
        printf '%s\\n' "$BASELINE_TRACING" > "$TRACEFS/tracing_on" || { fail "BEGIN marker failed and baseline restore failed; ledger retained"; return 1; }
        clear_mark tracing_owned
        clear_mark trace_session_started
        fail "BEGIN marker failed; baseline restored; no sender invoked"
        return 1
    fi
    say "capture_window=ON; all seven tracepoints and four kprobes enabled; original tracing_on=$BASELINE_TRACING will be restored"
    say "N7 sender remains a separate manually authorized action."
}
do_stop() {
    is_set tracing_owned || { fail "no script-owned tracing session recorded"; return 1; }
    read_tracing || return 1
    marker_rc=0
    BASELINE_TRACING=$(cat "$STATE/tracing_baseline") || { fail "tracing baseline ledger missing"; return 1; }
    case "$BASELINE_TRACING" in 0|1) ;; *) fail "invalid tracing baseline '$BASELINE_TRACING'"; return 1 ;; esac
    if test "$TRACING" = 1; then
        printf 'G6B_END\\n' > "$TRACEFS/trace_marker" || { say "WARNING: END marker write failed"; marker_rc=1; }
        printf '0\\n' > "$TRACEFS/tracing_on" || { fail "cannot quiesce tracing before disabling events; ledger retained"; return 1; }
    elif test "$TRACING" != 0; then
        fail "unexpected tracing_on=$TRACING; ledger retained"
        return 1
    fi
    read_tracing || { fail "cannot verify tracing quiescence; ledger retained"; return 1; }
    test "$TRACING" = 0 || { fail "tracing_on is not 0 before event disable; ledger retained"; return 1; }
    disable_our_events || { fail "event/probe disable incomplete; ledger retained"; return 1; }
    printf '%s\\n' "$BASELINE_TRACING" > "$TRACEFS/tracing_on" || { fail "cannot restore original tracing_on=$BASELINE_TRACING; ledger retained"; return 1; }
    read_tracing || { fail "cannot verify tracing baseline restoration; ledger retained"; return 1; }
    test "$TRACING" = "$BASELINE_TRACING" || { fail "tracing_on=$TRACING; expected original $BASELINE_TRACING; ledger retained"; return 1; }
    clear_mark tracing_owned || return 1
    if test "$marker_rc" -ne 0; then
        say "STOP PARTIAL: baseline restored and events disabled, but END marker is missing; capture is still available"
        return 1
    fi
    printf 'tracing_on_restored=%s; all script-owned tracepoints and kprobes disabled\\n' "$BASELINE_TRACING"
    return 0
}
stat_value() {
    STAT_VALUE=
    while IFS=: read -r key value; do
        if test "$key" = "$2"; then set -- $value; STAT_VALUE=${1:-}; return 0; fi
    done < "$1"
    return 1
}
compare_stats() {
    incomplete=0; found_after=0
    for af in "$STATE"/after_cpu*.stats; do
        test -s "$af" || continue
        found_after=1
        ab=${af##*/}
        cpu=${ab#after_}
        cpu=${cpu%.stats}
        bf=$STATE/before_${cpu}.stats
        if ! test -r "$bf"; then printf 'TRACE INCOMPLETE: before stats missing for %s\n' "$cpu"; incomplete=1; continue; fi
        for key in overrun 'commit overrun' 'dropped events'; do
            if ! stat_value "$bf" "$key"; then printf 'TRACE INCOMPLETE: before %s missing %s\n' "$cpu" "$key"; incomplete=1; continue; fi
            bv=$STAT_VALUE
            if ! stat_value "$af" "$key"; then printf 'TRACE INCOMPLETE: after %s missing %s\n' "$cpu" "$key"; incomplete=1; continue; fi
            av=$STAT_VALUE
            case "$bv:$av" in
                *[!0-9:]*|:*|*:) printf 'TRACE INCOMPLETE: non-numeric %s %s (%s -> %s)\n' "$cpu" "$key" "$bv" "$av"; incomplete=1 ;;
                *) if test "$av" -gt "$bv"; then printf 'TRACE INCOMPLETE: %s %s increased (%s -> %s)\n' "$cpu" "$key" "$bv" "$av"; incomplete=1; fi ;;
            esac
        done
    done
    for bf in "$STATE"/before_cpu*.stats; do
        test -s "$bf" || continue
        bb=${bf##*/}
        cpu=${bb#before_}
        cpu=${cpu%.stats}
        test -s "$STATE/after_${cpu}.stats" || { printf 'TRACE INCOMPLETE: after stats missing for %s\n' "$cpu"; incomplete=1; }
    done
    if test "$found_after" -eq 0; then say "TRACE INCOMPLETE: no after-stats"; incomplete=1; fi
    return "$incomplete"
}
do_capture() {
    is_set tracing_owned && { fail "stop tracing before capture"; return 1; }
    is_set trace_session_started || { fail "no completed trace session is recorded"; return 1; }
    mount_state || return 1
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs && is_set mount_owned || { fail "capture requires this script's tracefs mount"; return 1; }
    read_tracing || return 1
    test "$TRACING" = 0 || { fail "tracing_on=$TRACING; refusing active trace read"; return 1; }
    is_set capture_done && { fail "capture already completed; export files before cleanup"; return 1; }
    for m in enabled_net_dev_queue enabled_net_dev_start_xmit enabled_net_dev_xmit enabled_dma_map_phys enabled_dma_unmap_phys enabled_consume_skb enabled_kfree_skb; do
        is_set "$m" && { fail "event ledger still enabled ($m); run stop first"; return 1; }
    done
    cat "$TRACEFS/trace" > "$TRACE_OUT" || { fail "cannot save trace"; return 1; }
    save_stats after || { say "TRACE INCOMPLETE: after-stats save failed"; return 1; }
    if compare_stats; then say "trace_integrity=PASS"; else say "trace_integrity=INCOMPLETE; missing events are not valid data-flow evidence"; fi
    set_mark capture_done || { fail "capture saved but ledger update failed"; return 1; }
    printf 'trace_file=%s\nstats_directory=%s\n' "$TRACE_OUT" "$STATE"
    say "Export files over UART; calculate hashes on the iMac."
}
do_cleanup() {
    mount_state || return 1
    if ! is_set mount_owned; then
        if test "$MOUNTED" -eq 1; then fail "tracefs is externally owned; cleanup will not touch it"; return 1; fi
        if is_set mountpoint_owned; then
            if test -d "$TRACEFS"; then rmdir "$TRACEFS" || { fail "cannot remove script-created mountpoint"; return 1; }; fi
            clear_mark mountpoint_owned
            say "removed/confirmed absent script-created mountpoint"
            return 0
        fi
        no_resources && { say "cleanup=NO_OP"; return 0; }
        fail "resource ledger exists but owned tracefs mount is absent; preserve ledger"
        return 1
    fi
    test "$MOUNTED" -eq 1 && test "$MOUNT_TYPE" = tracefs || { fail "owned tracefs mount absent/replaced; preserve ledger"; return 1; }
    if is_set tracing_owned; then
        read_tracing || return 1
        BASELINE_TRACING=$(cat "$STATE/tracing_baseline") || { fail "tracing baseline ledger missing"; return 1; }
        case "$BASELINE_TRACING" in 0|1) ;; *) fail "invalid tracing baseline '$BASELINE_TRACING'"; return 1 ;; esac
        if test "$TRACING" = 1; then
            printf 'G6B_CLEANUP_STOP\\n' > "$TRACEFS/trace_marker" || say "WARNING: cleanup marker failed"
            printf '0\\n' > "$TRACEFS/tracing_on" || { fail "cannot quiesce tracing for cleanup"; return 1; }
        elif test "$TRACING" != 0; then fail "unexpected tracing_on=$TRACING"; return 1
        fi
        read_tracing || { fail "cannot verify cleanup quiescence; ownership ledger retained"; return 1; }
        test "$TRACING" = 0 || { fail "tracing_on is not 0 during cleanup; ledger retained"; return 1; }
        disable_our_events || { fail "cannot disable script-owned events/probes during cleanup"; return 1; }
        printf '%s\\n' "$BASELINE_TRACING" > "$TRACEFS/tracing_on" || { fail "cannot restore original tracing_on=$BASELINE_TRACING"; return 1; }
        read_tracing || { fail "cannot verify cleanup baseline restoration; ownership ledger retained"; return 1; }
        test "$TRACING" = "$BASELINE_TRACING" || { fail "tracing_on=$TRACING; expected original $BASELINE_TRACING"; return 1; }
        clear_mark tracing_owned || return 1
    else
        read_tracing || return 1
        if is_set trace_session_started; then
            BASELINE_TRACING=$(cat "$STATE/tracing_baseline") || { fail "completed session baseline missing; refusing cleanup"; return 1; }
            case "$BASELINE_TRACING" in 0|1) ;; *) fail "invalid tracing baseline '$BASELINE_TRACING'"; return 1 ;; esac
            test "$TRACING" = "$BASELINE_TRACING" || { fail "tracing_on=$TRACING; expected restored baseline $BASELINE_TRACING"; return 1; }
        else
            test "$TRACING" = 0 || { fail "global tracing is active but not owned by this script; refusing cleanup"; return 1; }
        fi
    fi
    disable_our_events || { fail "owned event disable incomplete; refusing unmount"; return 1; }
    if is_set trace_session_started && ! is_set capture_done; then
        fail "trace session has not been captured; run capture before cleanup/unmount"
        return 1
    fi
    delete_probe probe_wb_status wb_status || return 1
    delete_probe probe_tail_ptr tail_ptr || return 1
    delete_probe probe_tx_owner tx_owner || return 1
    delete_probe probe_stmmac_xmit stmmac_xmit || return 1
    clear_filter dma/dma_unmap_phys filter_dma_unmap_phys 'device == "fe010000.ethernet"' || return 1
    clear_filter dma/dma_map_phys filter_dma_map_phys 'device == "fe010000.ethernet"' || return 1
    clear_filter net/net_dev_xmit filter_net_dev_xmit 'name == "eth0"' || return 1
    clear_filter net/net_dev_start_xmit filter_net_dev_start_xmit 'name == "eth0"' || return 1
    clear_filter net/net_dev_queue filter_net_dev_queue 'name == "eth0"' || return 1
    for n in stmmac_xmit tx_owner tail_ptr wb_status; do
        test ! -d "$TRACEFS/events/g6b/$n" || { fail "probe g6b/$n remains; refusing unmount"; return 1; }
    done
    global_idle || { fail "global tracing/event state is not idle; refusing unmount"; return 1; }
    umount "$TRACEFS" || { fail "tracefs umount failed; ownership marker retained"; return 1; }
    mount_state || return 1
    test "$MOUNTED" -eq 0 || { fail "tracefs still mounted after umount"; return 1; }
    clear_mark mount_owned || return 1
    clear_mark trace_session_started || return 1
    if is_set mountpoint_owned; then rmdir "$TRACEFS" || { fail "created mountpoint not empty"; return 1; }; clear_mark mountpoint_owned || return 1; fi
    say "cleanup=COMPLETE; only script-owned resources removed"
    say "Captured /tmp evidence retained for UART export"
}

case "${1:-help}" in
    help|-h|--help) usage; exit 0 ;;
    status) do_status; exit $? ;;
    mount) do_mount; exit $? ;;
    inspect) do_inspect; exit $? ;;
    register) do_register; exit $? ;;
    start) do_start; exit $? ;;
    stop) do_stop; exit $? ;;
    capture) do_capture; exit $? ;;
    cleanup) do_cleanup; exit $? ;;
    *) usage >&2; fail "unknown command: $1"; exit 2 ;;
esac
