# G6-B N4 preflight decision correction — tracing_on=1 is not an automatic blocker

- Date: 2026-12-01
- Supersedes the decision interpretation in `2026-12-01-N4-preflight-blocked-tracing-active.md`.
- The supplied runtime observation itself remains unchanged: `tracing_on=1`, `set_event` empty, `kprobe_events` empty, and all four candidate symbols visible. tracefs was successfully unmounted afterward.

## Correction

The earlier decision treated `tracing_on=1` as proof of an active external tracing session and blocked N4. That was too conservative and contradicted Panther's own historical baseline.

Existing repository runtime evidence from 2026-11-19 records:
- `tracing_on=1`
- `current_tracer=nop`
- `kprobe_events` empty
- no enabled trace events
- trace buffer `entries-in-buffer/entries-written: 0/0`
- a separately authorized `napi_alloc_skb()` return-probe experiment successfully registered, ran, and removed its probe while preserving `tracing_on=1` and `current_tracer=nop`.

Thus `tracing_on=1` alone does not establish an active tracer/event capture session. It must be preserved, not changed. The prior historical experiment is evidence for the safe baseline, but it is from an earlier kernel/runtime and does not substitute for a current G6-B check.

## Revised N4 preflight gate

Before registering the four already-authorized no-send kprobes, verify on the current G6-B runtime:
1. `current_tracer` is `nop`.
2. `set_event` is empty.
3. `kprobe_events` is empty.
4. The `trace` snapshot contains no pre-existing records (read `trace`, never `trace_pipe`).
5. The four target symbols remain visible.
6. tracefs was mounted by this N4 run and can be cleanly unmounted afterward.

Do not write `tracing_on`, `current_tracer`, `set_event`, buffer controls, or any event enable file. Do not clear the trace buffer. If current_tracer is not nop, set_event/kprobe_events is non-empty, or the trace snapshot contains records, stop and preserve the existing state for review.

The existing N4 authorization remains limited to registration, readback, and removal of the four specified probes. No event enabling, function triggering, packet transmission, interface state changes, or loopback is authorized.

## Status

- The earlier label "BLOCKED because tracing_on=1" is withdrawn.
- N4 is **PREFLIGHT PENDING** the revised read-only checks above.
- No kprobe was registered in the earlier attempt; no tracing control was changed.
