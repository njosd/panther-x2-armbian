# N7 — trace-window isolation and kprobe activation correction

- Date: 2026-12-01
- Branch: `project-g6-b-tx-diagnostics`
- Status: controller source corrected; host CI/build results pending; no device action

## New findings from full controller-flow review

The first baseline-preservation fix was insufficient for a clean single-frame capture:
1. On the known N4 baseline `tracing_on=1`, enabling the seven tracepoint events one by one would begin recording before the `G6B_BEGIN` marker. Unrelated network activity could contaminate the capture window.
2. The controller registered four kprobes in N4 but did not enable their event `enable` files during N7 start. Without this, descriptor/driver probe data would not be recorded.

## Corrections committed

The controller now implements this intended sequence:
1. Verify the owned tracefs mount, four registered probes, `current_tracer=nop`, all trace events disabled, and expected filters.
2. Read and record the original `tracing_on` value in the RAM ledger.
3. Temporarily set `tracing_on=0` and verify quiescence before enabling any tracepoint or kprobe event.
4. Save pre-capture per-CPU stats.
5. Enable the seven planned tracepoints and all four registered G6-B kprobe events, recording ownership for each.
6. Clear the trace buffer while global tracing is still off.
7. Set `tracing_on=1`, verify it, then write `G6B_BEGIN`.
8. On stop, write `G6B_END`, quiesce global tracing to 0, disable all owned tracepoints and kprobes, restore the exact original `tracing_on` value, and verify the readback.
9. Cleanup follows the same quiesce → disable owned events/probes → restore baseline ordering before removing only owned resources.

This intentionally means the observed N4 baseline value 1 is temporarily changed to 0 during setup and stop, then restored to 1. The precondition requires `current_tracer=nop` and all trace events initially disabled; if either condition is not met, the controller refuses to take ownership.

## Relevant commits

- `d046b3dc19d1ddfe43f16f1a17e079bb34825328` — isolate capture window and enable all four diagnostic kprobes
- `038a8e2189e612364772f1c9f02450f4e6f677ce` — quiesce before cleanup and baseline restoration
- `98444ccd66c787d6be282ac34525a54d8d304a42` — correct newline escapes in trace control/marker writes
- `85ef684b803a3649663572777745618976b22ec7` — cleanup ordering correction
- `b865dc1e861b4577dad1eb0c4cb24b4d3538d944` — CI assertions for quiescent setup, all four kprobe enables, and stop ordering

## Validation still required

- GitHub Actions host-only BusyBox ash validation must pass.
- G6-B PREPARE-ONLY initramfs workflow must build the corrected controller into a new artifact and pass QEMU/CPIO/hash checks.
- CI run status has not yet been independently confirmed by the available workflow-run lookup.
- A fresh read-only target preflight is required before runtime state changes.

## Explicit non-actions

No Panther access, tracefs mount, event enable, kprobe registration, sender invocation, packet transmission, interface change, SU08G write, or persistent storage access occurred during these source corrections.
