# G6-B N4 no-send kprobe registration — runtime completion

- Date: 2026-12-01
- Target: Panther X2 G6-B RAM-only initramfs, Linux 6.18.63+
- Branch: `project-g6-b-tx-diagnostics`
- Result: **PASS — registration and cleanup verified**
- Scope: the separately authorized N4 transaction only; no event enabling, target-function triggering, packet transmission, interface state change, debugfs mount, or persistent storage access.

## 1. Preflight evidence

The user mounted tracefs at `/sys/kernel/tracing` for this N4 run and supplied the following output:

| Check | Observed | Result |
|---|---|---|
| `tracing_on` | `1` | Preserved; not written |
| `current_tracer` | `nop` | Expected baseline |
| `set_event` | empty | Expected baseline |
| `kprobe_events` | empty | Expected baseline |
| `trace` snapshot | `entries-in-buffer/entries-written: 0/0` | No pre-existing records |
| Final mounts after preflight unmount | rootfs, proc, sysfs only | Clean |

This confirms the corrected N4 gate: `tracing_on=1` alone is not a blocker. No global tracing control was normalized or modified.

## 2. Probe registration evidence

The four exact definitions from the operation sheet were entered one at a time and appeared in the runtime `kprobe_events` registry:

1. `p:g6b/stmmac_xmit stmmac_xmit skb=$arg1:u64 dev=$arg2:u64 len=+104($arg1):u32 data_len=+108($arg1):u32 data=+192($arg1):u64`
2. `r10:g6b/tx_owner dwmac4_set_tx_owner desc=$arg1:u64 des0=+0($arg1):x32 des1=+4($arg1):x32 des2=+8($arg1):x32 des3=+12($arg1):x32`
3. `r10:g6b/tail_ptr dwmac4_set_tx_tail_ptr priv=$arg1:u64 ioaddr=$arg2:u64 tail_ptr=$arg3:x32 chan=$arg4:u32`
4. `r10:g6b/wb_status dwmac4_wrback_get_tx_status desc=$arg2:u64 des3=+12($arg2):x32 ret=$retval:s32`

The kernel displays the three return probes with the `r10` maxactive prefix. This is the registered representation observed on the target.

### Registration diagnostic

When adding `tx_owner`, the shell printed `echo: write error: File exists`, but the subsequent registry read showed exactly one correctly defined `r10:g6b/tx_owner` entry. No retry was performed. The entry remained present through subsequent checks and was removed during the normal reverse-order cleanup. Record the diagnostic as an observed write-side message; the registry and successful removal are the authoritative evidence of its final registration state.

## 3. Preserved state and cleanup

After all four registrations:
- `tracing_on=1` remained unchanged.
- `current_tracer=nop` remained unchanged.
- `set_event` remained empty.
- No target function was intentionally triggered; no event was enabled.

The four probes were removed in reverse order:
- `-:g6b/wb_status`
- `-:g6b/tail_ptr`
- `-:g6b/tx_owner`
- `-:g6b/stmmac_xmit`

Post-cleanup readback:
- `kprobe_events` empty.
- `set_event` empty.
- trace buffer still `entries-in-buffer/entries-written: 0/0`.
- `tracing_on=1`, `current_tracer=nop`.
- tracefs successfully unmounted.
- final `/proc/mounts` contained only rootfs, proc, and sysfs.

## 4. What is proven

**Verified**
- The running kernel accepted all four exact probe definitions.
- Runtime symbol resolution and kprobe/kretprobe registration succeeded for the four selected locations.
- The four registrations could be removed cleanly.
- The N4 transaction preserved global tracing state and returned tracefs mount state to baseline.

**Not verified**
- No probe was fired; argument values and descriptor field reads were not runtime-tested.
- No TX frame was sent; no DMA handoff, completion, MAC transmission, PHY transmission, or remote reception was tested.
- N4 does not localize the TX loss boundary and does not validate physical hardware operation.

## 5. Next work and authorization

N4 is COMPLETE. The next planned work is N5 sender/frame-correlation preparation, reusing the already audited G0.5 `panther-abcd-tx` implementation rather than redesigning it, followed by N6 iMac capture-fixture preparation. Any future event enabling, trace collection, interface changes, or single-frame transmission requires its own explicit scoped authorization. The N4 authorization window is closed.
