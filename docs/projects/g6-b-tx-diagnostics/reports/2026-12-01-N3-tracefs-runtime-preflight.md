# G6-B N3 tracefs runtime preflight

Date: 2026-12-01  
Target: Panther X2, RAM-only G6-B initramfs, Linux 6.18.63+  
Scope: read-only inspection; temporary tracefs mount and clean unmount only.

## Runtime identity

The booted initramfs contains:
- `/bin/g6b-trace.sh` (26,071 bytes)
- `/bin/g6b-tx-once` (704,040 bytes)
- `/bin/panther-abcd-tx` (771,480 bytes)
- BusyBox applet links for `mount`, `umount`, and `rmdir`

The runtime shell lacks `grep` and the `command` applet. This affected two attempted filtered inspections only; it does not imply missing kernel tracing support or missing applets whose links were directly observed.

## Kernel filesystem support and initial state

Read-only `/proc/filesystems` inspection listed both `tracefs` and `debugfs`.

Before mounting, `/proc/mounts` contained only:
- rootfs on /
- proc on /proc
- sysfs on /sys

`/sys/kernel/tracing` existed but was empty. `/sys/kernel/debug/tracing` did not exist.

## Temporary tracefs mount result

The following operation succeeded:
```sh
mkdir -p /sys/kernel/tracing
mount -t tracefs tracefs /sys/kernel/tracing
```

`/proc/mounts` then explicitly showed:
```
tracefs /sys/kernel/tracing tracefs rw,relatime 0 0
```

The mounted tracing root exposed standard controls including `available_events`, `current_tracer`, `tracing_on`, `set_event`, `kprobe_events`, and `dynamic_events`.

## Required event groups observed

Directory listings confirmed these event directories exist:
- `net/net_dev_queue`
- `net/net_dev_start_xmit`
- `net/net_dev_xmit`
- `dma/dma_map_phys`
- `dma/dma_unmap_phys`
- `skb/consume_skb`
- `skb/kfree_skb`

The `kprobe_events` control file also exists.

This verifies that the expected tracepoint event groups and kprobe control interface are exposed by this running kernel. It does not yet verify each event's field format, event-specific enable state, or the argument/return ABI of candidate kprobe targets. Those require a separate read-only metadata inspection.

## Cleanup

The command:
```sh
umount /sys/kernel/tracing
```
completed successfully. Final `/proc/mounts` contained only rootfs, proc, and sysfs. No tracefs or debugfs mount remained.

## Safety boundary and conclusion

**N3 runtime tracefs preflight: PASS for mountability, event-directory presence, and clean unmount.**

No event was enabled. No kprobe was registered. No debugfs was mounted. No interface state was changed. No packet was sent. Neither `/bin/g6b-trace.sh` nor either TX sender was executed. No persistent filesystem was mounted and no block device was written.

Next bounded step: obtain read-only event format metadata and verify candidate probe symbol signatures before proposing any probe registration. Probe registration and packet transmission remain separately gated operations.
