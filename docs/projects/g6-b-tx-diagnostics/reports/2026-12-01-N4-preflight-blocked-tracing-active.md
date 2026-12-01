# G6-B N4 preflight — blocked by pre-existing active tracing

- Date: 2026-12-01
- Target: Panther X2 G6-B RAM-only initramfs, Linux 6.18.63+
- Status: **BLOCKED before probe registration**
- Authorization: user authorized N4 no-send kprobe registration, readback, and cleanup, subject to the safety conditions in the N4 operation sheet.

## Runtime output supplied by user

During the authorized preflight:
- `/sys/kernel/tracing/tracing_on` read as `1`.
- `/sys/kernel/tracing/set_event` was empty.
- `/sys/kernel/tracing/kprobe_events` was empty.
- All four target symbols remained visible in `/proc/kallsyms`:
  - `stmmac_xmit`
  - `dwmac4_set_tx_owner`
  - `dwmac4_wrback_get_tx_status`
  - `dwmac4_set_tx_tail_ptr`
- tracefs was mounted at `/sys/kernel/tracing` for this preflight.

## Decision

No kprobe was registered. The global tracing switch being `1` means an active tracing state exists, while the empty `set_event` file does not identify its owner or rule out another tracer/consumer. The N4 operation sheet requires tracing to be inactive before modifying probe registrations. We did not write `tracing_on`, disable any tracer, or attempt to normalize this unexpected state.

The user then successfully unmounted tracefs. Final `/proc/mounts` contained only rootfs, proc, and sysfs. The runtime tracing state was deliberately not reread after unmount; the observed value `1` remains the recorded state.

## Safety boundary

- No kprobe registered or removed.
- No trace event enabled or changed.
- No tracing control changed.
- No interface state changed.
- No packet sent; no sender or loopback invoked.
- No persistent filesystem or block device accessed.
- tracefs mount created by this preflight was successfully removed.

## Next action

N4 remains **HOLD / PREFLIGHT BLOCKED**. Before another registration attempt, investigate offline why `tracing_on` was already `1` in the current G6-B initramfs. Do not reset or disable tracing on the device without a separately reviewed and explicitly authorized procedure. Once the source is understood and a clean, isolated tracing state can be guaranteed, repeat only the bounded N4 preflight and then proceed according to the existing operation sheet.
