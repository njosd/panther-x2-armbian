# RKNPU A3a Recovery/Freeze Primitives Implementation Report

Date: 2026-12-15

## Scope and source baseline

- RKNPU source: `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- Kernel validation target: `6.1.194-legacy-rockchip64`
- Device topology: RK3566, `num_irqs=1`, `core_mask=0x1`
- Work branch: `work/rknpu-a3a-recovery-primitives-20261215`
- Patch: `patches/rknpu/0005-add-recovery-freeze-primitives.patch`

## Implemented in patch 0005

1. Add explicit recovery states: READY, FREEZING, RESETTING, RESTORING_IOMMU, RECOVERY_REQUIRED.
2. Add `dispatch_inflight` and a waitqueue. `rknpu_job_next()` checks READY under the same `irq_lock` used to dequeue and publish the active slot; it increments the in-flight counter before dropping the lock and decrements it after `rknpu_job_commit()`.
3. Add per-core IRQ number and registration tracking after successful `devm_request_irq()`.
4. Add `rknpu_recovery_begin()`: serialize on reset_lock, atomically publish FREEZING, wait for dispatch-inflight to drain, synchronize every registered NPU IRQ, then publish RESETTING.
5. Add `rknpu_recovery_finish()`: publish READY on proven success or RECOVERY_REQUIRED on failure, update legacy `soft_reseting`, wake synchronous waiters, and release reset_lock.
6. The IRQ handler returns IRQ_NONE for zero NPU status (A1 behavior); when recovery is not READY, it clears a nonzero NPU status and returns without acquiring or dereferencing a job pointer.

## Deliberately not connected yet

Patch 0005 does **not** call recovery_begin/finish from the legacy timeout abort or from `rknpu_soft_reset()`. This is intentional: the old abort still puts the IOMMU reference before reset, ignores reset failure, and frees the job unconditionally. Wiring the new freeze API into that path before A2 terminal ownership, queue/slot detach, IOMMU ref ownership, and quarantine exist would create a false impression that the timeout lifecycle is safe.

Also not implemented yet:
- submit/schedule READY recheck after IOMMU domain acquisition (A2 must add schedule-inflight so recovery waits for in-progress IOMMU gets);
- unique completion-vs-abort terminal ownership;
- per-core task accounting and unified detach;
- persistent synchronous args snapshot / quarantine-safe lifetime;
- checked hardware reset and IOMMU attach restore;
- recovery failure quarantine and remove/unbind policy.

Therefore patch 0005 is infrastructure only, not a standalone timeout/reset fix.

## Validation

- Run `49529088527`, head commit `77505c03032643d341b3847516fd5668f15628f1`.
- Five-patch application step completed successfully, including patch 0005 after patches 0001–0004.
- Latest observed job state: ARM64 dependencies and exact kernel checkout completed; vendor MHI NSS patch stage completed; exact NB kernel build is in progress; RKNPU module compile and strict modpost are pending.
- Earlier failed runs were patch-authoring failures only; they did not reach kernel build. The latest run is the first to pass the complete five-patch apply/static-check step.
- No artifact or build-pass claim is made until the run completes.

## Safety boundary

No module was loaded or replaced on Panther X2. No system configuration, driver, service, storage, or network state was changed. No inference or reset test was run.

## Next implementation step

Continue with A2 against the same patch stack: add terminal ownership and one-time IOMMU ref ownership, make schedule recheck READY after domain get, unify queue/slot/task_num detach, synchronize IRQ before resource release, and quarantine resources if hardware quiescence cannot be proven. Only after A2 is connected should A3b wire begin/reset/finish into the actual timeout recovery path.


## Additional concurrency boundary

The current dispatch counter covers dequeue-to-`rknpu_job_commit()` initiated through `rknpu_job_next()`. A PC segment resubmitted directly from `rknpu_job_done()` runs inside the IRQ handler; the recovery begin path's subsequent `synchronize_irq()` waits for that handler to finish. A2 must preserve this ordering and must not treat dispatch-inflight alone as complete quiescence. A2 must also add schedule-inflight around IOMMU get and queue insertion; patch 0005 does not yet cover that path.

Successful `rknpu_recovery_finish()` publishes READY and wakes synchronous waiters but does not itself kick preserved queued jobs. The A2/A3b caller must explicitly resume eligible queues only after successful cleanup and before/after READY publication according to the finalized ordering.
