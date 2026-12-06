# N7 controller audit and tracing-state preservation fix

- Date: 2026-12-01
- Branch: `project-g6-b-tx-diagnostics`
- Status: source correction committed; host CI validation pending
- Scope: repository-only controller and test workflow changes; no device interaction

## 1. Audit finding

The prior N4 runtime baseline was `tracing_on=1`, `current_tracer=nop`, no enabled events, no kprobe registrations, and an empty trace buffer. The original controller incorrectly required `tracing_on=0` in its global-idle gate, unconditionally enabled tracing at start, and unconditionally wrote `0` at stop/cleanup. That would not preserve the observed N4 baseline.

## 2. Correction committed

The controller now:
- accepts either `tracing_on=0` or `1` as the pre-existing baseline;
- requires `current_tracer=nop` and all trace events globally disabled before register/start;
- records the exact baseline in the RAM ledger at `/tmp/g6b-trace-state/tracing_baseline`;
- enables global tracing only when the recorded baseline was `0`;
- writes BEGIN/END markers while tracing is active;
- restores the exact recorded baseline at stop and verifies the readback;
- permits cleanup after a completed session only when the global tracing value matches the saved baseline;
- leaves ownership markers intact if restoration or verification is uncertain.

For the previously observed N4 baseline (`tracing_on=1`), the controller must leave `tracing_on` at `1` throughout; it must not force it to `0`.

## 3. CI assertions added

The host-only BusyBox ash workflow now checks syntax and asserts:
- a baseline is recorded and consulted by start/stop/cleanup;
- stop restores the recorded baseline;
- stop does not unconditionally write `0`;
- `current_tracer` is checked;
- existing read-only help/status/invalid-command smoke tests remain.

The workflow runs only on a disposable GitHub runner. It does not mount tracefs, register probes, enable events, change an interface, invoke the sender, or transmit packets.

## 4. Commits

- Controller baseline-preservation fix: `a59a3644135efae89a563c7ef5f25630aaf4e710`
- Cleanup-at-restored-baseline fix: `17131c4c41466531f46014502278afd659a5a5a1`
- CI baseline-preservation assertions: `912f7d33a9bf0926db3412f3851e80e39bf81b8f`

## 5. Validation boundary

CI has been updated but its run result must be checked before the controller is declared ready for N7. This is static/shell validation, not a stateful tracefs lifecycle test. N4 already verified the four probe definitions can be registered and removed on the target, but N7 still needs a fresh read-only preflight to verify the live baseline and exact event/filter/probe state before any state-changing action.

## 6. No device actions

No tracefs mount, event enable, probe registration, trace marker, sender invocation, packet send, interface change, storage write, or persistent filesystem access occurred in this correction.
