# G6-B N4 operation sheet — no-send kprobe registration preflight

- Date: 2026-12-01
- Target: Panther X2 G6-B RAM-only initramfs, Linux 6.18.63+
- Current state: **COMPLETE — authorized runtime registration and cleanup executed on 2026-12-01**
- Prerequisite: N3 runtime audit COMPLETE
- Purpose: verify that the exact four already-designed kprobe events are accepted by the running kernel, appear in the tracefs registry, and can be removed cleanly, without enabling tracing or generating network traffic.

## 1. Strict scope

Allowed only after separate explicit user authorization for this exact N4 operation:
- temporarily mount tracefs at `/sys/kernel/tracing`;
- read current tracing state and verify the known-safe baseline: `current_tracer=nop`, `set_event` empty, `kprobe_events` empty, and trace snapshot contains no pre-existing records; preserve all pre-existing global tracing controls;
- register the four exact G6-B kprobe events below, one at a time;
- read back the registry to verify exact event names/definitions;
- unregister only the four events successfully created by this N4 run;
- verify their removal and unmount tracefs if this run mounted it.

Explicitly excluded:
- do not write any event `enable` file;
- do not write `tracing_on`, `set_event`, event filters, or trace buffer controls;
- do not trigger any target function;
- do not bring eth0 up/down, restart it, or alter addresses/routes;
- do not execute either TX sender or any diagnostic script that sends;
- do not send packets, run loopback, mount debugfs, read/write hardware registers, or touch persistent storage;
- do not register conditional probes (`stmmac_tx_clean.constprop.0`, `dma_map_page_attrs`) or extra IRQ/NAPI/FBE probes.

Registration itself installs temporary instrumentation in kernel text and is a runtime mutation. It must not be described as read-only.

## 2. Fixed first-pass probe definitions

These definitions are copied from the same-build static audit in `2026-12-01-N2-golden-and-community-crosscheck.md` §15. The G6-B Image is bound to the G5-A2 full build; its DWARF5 offsets and ARM64 argument ABI are therefore the intended source of offsets.

1. Entry to `stmmac_xmit`:
```
p:g6b/stmmac_xmit stmmac_xmit skb=$arg1:u64 dev=$arg2:u64 len=+104($arg1):u32 data_len=+108($arg1):u32 data=+192($arg1):u64
```

2. Return from `dwmac4_set_tx_owner`:
```
r:g6b/tx_owner dwmac4_set_tx_owner desc=$arg1:u64 des0=+0($arg1):x32 des1=+4($arg1):x32 des2=+8($arg1):x32 des3=+12($arg1):x32
```

3. Return from `dwmac4_set_tx_tail_ptr`:
```
r:g6b/tail_ptr dwmac4_set_tx_tail_ptr priv=$arg1:u64 ioaddr=$arg2:u64 tail_ptr=$arg3:x32 chan=$arg4:u32
```

4. Return from `dwmac4_wrback_get_tx_status`:
```
r:g6b/wb_status dwmac4_wrback_get_tx_status desc=$arg2:u64 des3=+12($arg2):x32 ret=$retval:s32
```

No payload bytes are read. The stmmac skb offsets (len 104, data_len 108, data 192) and dma_desc offsets (des0..des3 at 0/4/8/12) are from the exact G5-A2 DWARF5 vmlinux associated with the G6-B kernel Image. ARM64 argument positions were checked against the fixed source ABI and same-build disassembly.

## 3. Preflight stop conditions

Before the first registration, stop if any of these are true:
- tracefs is already mounted and was not mounted by this N4 run; do not take ownership or unmount it;
- `current_tracer` is not `nop`;\n- `set_event` is non-empty;\n- `kprobe_events` contains any pre-existing entry;\n- the trace snapshot contains pre-existing records that have not been preserved;
- any event enable file is nonzero, or the current trace session cannot be shown inactive;
- any `g6b` probe group/name already exists;
- one of the target symbols is missing from `/proc/kallsyms`;
- a required control file is missing or not writable;
- any BusyBox command needed for safe inspection/cleanup is unavailable;
- the runtime output differs from the recorded N3 environment in a way that affects cleanup.

No attempt should be made to normalize an unexpected state by disabling someone else's tracing, deleting existing probes, or changing filters.

## 4. Transaction and rollback

- Record exactly which probe definitions succeed during this run.
- After each successful registration, append that exact event name to the RAM-only ledger.
- If a registration fails, stop immediately; unregister only earlier events recorded in this run, in reverse order.
- On normal completion, unregister the four events in reverse order using exact names:
  - `-:g6b/wb_status`
  - `-:g6b/tail_ptr`
  - `-:g6b/tx_owner`
  - `-:g6b/stmmac_xmit`
- Read back `kprobe_events` after cleanup and verify none of the four names remain.
- If rollback/removal fails, stop and report CLEANUP INCOMPLETE. Do not unmount tracefs until probe cleanup is verified.
- Unmount tracefs only if this N4 operation mounted it; confirm final `/proc/mounts` returns to rootfs, proc, and sysfs only.

## 5. What N4 can and cannot prove

If all four definitions register and are removed:
- proves the runtime parser accepts these exact definitions;
- proves runtime symbol resolution and kprobe registration succeed for these four points;
- proves cleanup of these registrations succeeds.

It does not prove:
- any probe fired (no target function is intentionally triggered);
- argument values or descriptor contents are correct at runtime;
- DMA mapping, descriptor handoff, hardware transmission, or remote reception works;
- the TX failure has been localized.

If a definition fails, record the exact kernel error and stop. Do not alter the definition or try alternate symbols/offsets on-device in the same authorization window. Return to offline source/build review.

## 6. Authorization boundary and next node

This operation sheet does not grant authorization. The user must explicitly authorize N4 registration/verification and cleanup. N4 does not include event enabling, packet transmission, interface state changes, or hardware loopback. `tracing_on=1` is not by itself a stop condition: the Panther historical baseline (2026-11-19) documented `tracing_on=1`, `current_tracer=nop`, no enabled events, empty probe registry and an empty trace buffer; an earlier authorized return-probe experiment preserved `tracing_on=1` throughout. N4 must preserve this global state and must never write `tracing_on`.

After N4 succeeds, the next work is still not automatic packet transmission: review the N4 output, update the repository, then separately complete any remaining sender/peer-capture prerequisites and obtain a fresh single-frame authorization for N7.


## 7. Runtime completion record

See [N4 runtime completion report](./2026-12-01-N4-no-send-kprobe-registration-runtime-completion.md). All four definitions were observed in the runtime registry, then removed in reverse order. `tracing_on=1` and `current_tracer=nop` were preserved; `set_event` remained empty; trace buffer remained 0/0; tracefs was unmounted and final mounts returned to rootfs/proc/sysfs only. The `tx_owner` append emitted `File exists`, but the registry showed exactly one correctly defined `r10:g6b/tx_owner` entry; no retry was made, and normal cleanup removed it. No target function was triggered and no packet was sent.
