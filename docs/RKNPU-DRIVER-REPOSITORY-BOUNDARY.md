# RKNPU driver repository boundary and migration status

Status: driver-source migration and repository closeout complete for NB 6.1.194 compile validation. Retired legacy patch/script files remain as provenance; no platform assets or historical reports were deleted.

## Repository ownership

- `njosd/panther-x2-armbian` remains authoritative for Panther X2 board DTS, platform clock/power/IOMMU descriptions, kernel-source patches, Armbian build integration, and system-level validation.
- `njosd/rknpu-module` is authoritative for the out-of-tree RKNPU driver source, driver-local fixes, kernel API compatibility required by the active baseline, module build validation, and eventual driver package.
- Do not move board DTS or platform/kernel patches into the driver repository merely because they mention RKNPU.
- Do not keep duplicate active copies of a driver-source fix in both repositories after its migration is validated.

## Current compatibility baseline

For the current migration phase, the only required kernel target is Panther NB Linux `6.1.194`.

Validation must use the exact headers, `.config`, and `Module.symvers` from the NB #44 Armbian build artifact. Do not add compatibility code for DietPi edge or other kernels in this phase. Reassess the source when the project moves to a later baseline, including 6.18.

## Driver migration inventory

The detailed file-level inventory and source provenance are maintained in the driver repository:

- [RKNPU patch migration ledger](https://github.com/njosd/rknpu-module/blob/work/migrate-panther-rknpu-patches-20261217/docs/development/panther-rknpu-patch-migration.md)
- [Driver migration draft PR](https://github.com/njosd/rknpu-module/pull/2)

Current disposition (2026-12-17; exact NB build passed):

| Panther legacy asset | Driver repository status | Current validation |
|---|---|---|
| 0001 devfreq disable | NOT MIGRATED — not required for NB compile; `rknpu_devfreq.o` compiled without it. Runtime behavior unverified; retain as provenance only. | Not applied |
| 0002 hrtimer/remove API fix | RETIRED DUPLICATE; absorbed in driver source; file retained for provenance only | NB 6.1.194 build passed |
| 0003 DMA-BUF namespace token | RETIRED DUPLICATE; migrated to driver source; file retained for provenance only | NB 6.1.194 build passed |
| 0004 shared IRQ validation | RETIRED DUPLICATE; migrated to driver source; file retained for provenance only | NB 6.1.194 build passed; runtime IRQ behavior unverified |
| GEM compatibility script | RETIRED DUPLICATE; core changes absorbed in driver source; script retained for provenance only | NB 6.1.194 build passed |

The A3b IOMMU/reset implementation already lives in the driver repository and is not copied again as part of this legacy patch migration. It is included in the successful NB 6.1.194 module build; this is compile/link evidence only, not runtime validation.

## Packaging boundary

The eventual unified NC packaging flow should build the Armbian kernel/system once, export the exact headers and symbol versions from that same build, then build and package the matching `rknpu.ko` from `njosd/rknpu-module`. This document does not authorize implementing the final NC workflow yet; finish the current driver migration and validation first.

## Safety and validation limits

- Current work is repository/CI-only; no Panther X2 device changes or runtime tests have been performed.
- A successful external-module build proves compile/link compatibility only, not NPU runtime correctness.
- Legacy Panther patch/script copies have passed the NB 6.1.194 build/reference gates and are marked retired provenance-only; they are retained, not applied. Historical reports and platform/kernel support remain preserved.
- Preserve Panther platform DTS and kernel-side support.
- Draft PRs remain unmerged until explicitly approved.

## Lifecycle workstream ownership audit (2026-12-17)

The table below distinguishes source already owned by the driver repository from platform descriptions and design-only requirements. It is an ownership/migration record, not a claim of complete runtime validation.

| Workstream | Authoritative owner / source evidence | Panther repository disposition | Status |
|---|---|---|---|
| A1 shared IRQ validation | Driver: `src/rknpu_job.c:rknpu_irq_handler()`, commit `c8293d1e3cea`. | Keep the original patch/report as provenance; do not maintain a second active implementation. | Source migrated; historical strict build passed in run `49513911309`; runtime unverified. |
| A2a parameter and IOMMU reference ownership | Driver: `src/rknpu_job.c`, `src/include/rknpu_job.h`; commits `b01aa16836f6`, `31dbee2d308a`. | Keep the A2 audit/design report. Do not move driver code into Panther. | IOMMU ref ownership exists. Synchronous job args are still borrowed in current source; argument privatization is not established. |
| A2b timeout/job cleanup | Driver: `rknpu_job_timeout_clean()`, historical commit `3392a074be48`. | Keep the A2 lifecycle audit as issue/provenance; do not duplicate the driver fix. | Historical multi-core detach/cleanup fix exists; later single-terminal-owner and IRQ-quiescence requirements are not proven complete. |
| A3a recovery/freeze primitives | Driver-owned when implemented. Current source shows `soft_reseting`, reset/domain mutexes and `iommu_faulted`, but not the designed dispatch-inflight counter, explicit recovery-state machine or saved IRQ registry. | Keep A2/A3 recovery design documents as platform project records; no kernel DTS change is implied by this state machine. | Design exists; implementation not demonstrated. |
| A3b reset/IOMMU fail-closed | Driver: commits `971237492a3a`, `dc8b002ff7eb`, `7d0b2f63b120` and related ref-ownership commits. | Keep Panther-specific DTS/resource definitions here. Do not copy driver implementation. | Existing driver implementation; detailed A3b review deferred until migration closeout. |

### NB 6.1.194 migration validation

**Passed:** [Run 49985799206](https://github.com/njosd/panther-x2-armbian/actions/runs/49985799206), job `154077455047`.

- Reused the exact NB #44 headers artifact; did not rebuild the kernel or Armbian image.
- Matched kernel release `6.1.194-legacy-rockchip64` and source commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`.
- Native top-level Kbuild `prepare` and external module build both completed.
- All RKNPU objects, including `rknpu_devfreq.o`, compiled; `rknpu.ko` linked successfully.
- `modinfo`, AArch64 ELF check and vermagic check passed. Module SHA-256: `fe1c8df252b78139b290872e744374a9f1d4bb79ea7185ae55b92bdad2a6a617`.
- [Build evidence artifact](https://github.com/njosd/panther-x2-armbian/actions/runs/49985799206/artifacts/17084044343).

This closes the NB 6.1.194 compile/link gate for the migration branch. It does not prove module load, NPU probe, devfreq runtime, inference, timeout recovery, or soft-reset behavior. Earlier host-tool failures remain historical CI records only.

### Repository closeout boundary

- Driver fixes and driver-local kernel API compatibility belong in `njosd/rknpu-module`.
- Panther DTS, clocks, power, IOMMU hardware descriptions, kernel-source patches, Armbian integration and system CI remain in `njosd/panther-x2-armbian`.
- The exact NB 6.1.194 build gate and reference classification are complete. Panther 0002/0003/0004 patch files and the GEM compatibility script are marked retired duplicates and retained for provenance only; 0001 is not migrated and is not required for compile compatibility. The old full-kernel rebuild workflow is manual-only and retired. Preserve historical reports and all platform/kernel support.
- Keep both PRs Draft and unmerged. No device-side changes or runtime tests are authorized by this audit.


### RK3566 single-core scope decision (2026-12-17)

The Panther X2 target is RK3566 with one NPU core and one NPU IRQ (num_irqs=1, core_mask=0x1), as recorded in the Panther NPU project README and target configuration. This is the acceptance scope for Panther-specific fixes. The generic driver may retain support for other SoCs; multi-core branches are not to be removed globally merely because Panther does not use them.

| Item | Decision for Panther RK3566 | Reason / boundary |
|---|---|---|
| A1 shared-IRQ validity check | Keep | A real IRQ entry-path correctness fix; applies to the single shared IRQ too. |
| A2a IOMMU domain reference ownership | Keep existing one-time ownership/release protection | Resource lifetime is relevant to the single-core path. Do not add unrelated generic reference machinery. |
| Synchronous submit-argument privatization | Conditional; not a standalone migration task | The normal synchronous ioctl waits before returning, so a copy is not justified solely by the current borrowed-pointer observation. A durable snapshot is required only if a job can outlive the ioctl (for example, a reset-failure quarantine path); otherwise avoid copying the whole argument structure. |
| A2b multi-core peer-slot / peer-queue cleanup | Exclude from Panther-specific repair | num_irqs=1 and core_mask=0x1; peer-core traversal is not a Panther runtime path. Keep generic code only where needed for other supported SoCs. |
| A2b single-core timeout/abort ownership | Keep as a required correctness task | The core0 job slot, todo list, task accounting, IRQ completion race and domain reference still need one safe terminal cleanup path. Do not equate removal of multi-core loops with completion of A2. |
| A3a full recovery state machine, saved IRQ registry, generic dispatch-inflight framework | Defer / remove from current minimum patch scope unless a concrete single-core race requires a piece | Do not implement the entire design by default. The minimum required gate must close the observed abort/slot-clear to reset/freeze window and prevent a queued job from starting during recovery. |
| A3 reset result and fail-closed behavior | Keep the minimum necessary part | A reset that was bypassed, skipped due to lock contention, or failed must not be reported as successful; failed reset/IOMMU restore must not reopen scheduling or free resources still potentially used by DMA. |
| A3b existing reset/IOMMU code | Keep as current driver baseline; review only when required by migration evidence | Do not duplicate or broaden it during this migration. |
| A4 broad sync/NONBLOCK unification | Defer | No broad refactor. Fix only a demonstrated path needed by the selected single-core lifecycle. |

The controlling minimal sequence is: close the valid single-core IRQ entry; prevent new dispatch while abort/recovery owns the device; detach the affected core0 job and account for its queue/slot/task state exactly once; wait for an already-running IRQ handler where required; perform and check reset/IOMMU restoration; release job/domain/task resources only when hardware access is known to be stopped. If recovery cannot be proven safe, remain fail-closed and retain any resources that may still be DMA-referenced.

This decision retires design scope, not generic driver support or historical evidence. Do not delete old reports, commits, or patch files as part of this decision. Any legacy active patch/script retirement remains gated on the exact NB 6.1.194 module build and reference search.


## Explicit deferred / out-of-scope register — do not repeat the audit (2026-12-17)

These items are deliberately retained as historical/design evidence, but are **not active work** in the current migration. Reopen only if new, concrete NB 6.1.194 build evidence or a demonstrated Panther single-core runtime-path defect makes the item necessary.

| Item | Status | Boundary |
|---|---|---|
| A2b multi-core peer-slot / peer-queue cleanup | **OUT OF SCOPE — DO NOT REOPEN** | Panther is RK3566 single-core; retain generic multi-SoC support without adding Panther-specific peer-core work. |
| A3a full recovery state machine / saved IRQ registry / generic dispatch-inflight framework | **DEFERRED — DO NOT IMPLEMENT / RE-AUDIT** | No framework expansion. Only the smallest proven single-core dispatch gate remains in scope. |
| A4 broad sync/NONBLOCK unification | **DEFERRED — DO NOT REOPEN** | No broad refactor. |
| Synchronous argument deep-copy | **CONDITIONAL — NOT AN ACTIVE TASK** | Reconsider only if a job demonstrably outlives ioctl return while retaining caller-owned arguments. |
| Detailed A3b correctness review | **DEFERRED UNTIL MIGRATION CLOSEOUT** | Existing driver implementation is the baseline; do not repeat its review during legacy asset migration. |
| 0001 devfreq-disable patch | **NOT MIGRATED — EVIDENCE GATE** | Apply only if exact NB 6.1.194 module compilation demonstrates a devfreq API/symbol blocker. |
| Old 0002/0003/0004 patch files and GEM compatibility script | **RETIREMENT PENDING — DO NOT DELETE YET** | Driver-side equivalents are present. Retain until exact NB build passes and reference searches prove safe retirement. |

### Latest CI checkpoint

Run 49976880412 remains in progress at the latest check. Preparation of kernel host build tools is still running; the RKNPU module compile and evidence upload are pending. No driver-source failure has been reported. Do not launch a duplicate build or change driver code based on this incomplete host-preparation step.

These labels prevent repeated audit; they do not indicate runtime validation and do not authorize deletion, merge, packaging, or device changes.


## Mainline integration status — 2026-12-18

The source migration and NB 6.1.194 compile/link gate are complete on the feature branch, but the changes are **not yet integrated into `njosd/rknpu-module:main`**. Treat the PR merge as a separate required closeout gate.

- PR #1 (A3b IOMMU/reset fail-closed): Draft/Open, targets `main`, head `1a5f5f096d0a4d5a5c5cdfed774c7f130126789f`.
- PR #2 (Panther legacy driver fixes): Draft/Open, currently targets PR #1's branch `work/a3b-iommu-fail-closed-20261217`, head `3419553ca18188461dee9f4253729324d978d6e8`. It is dependent on PR #1 and must not be treated as independently merge-ready against `main`.
- Required order: review/merge PR #1; retarget PR #2 to `main`; inspect the recalculated diff and resolve any duplication/conflict; review/merge PR #2; verify the resulting `main` tree and run only the necessary post-merge validation.
- The successful NB 6.1.194 build (Panther run `49985799206`) validated the combined feature branch. It is not a post-merge validation and does not prove runtime behavior.
- Panther package source pin `8be8d4ad3885b0480a5aae4619392fff89230698` remains a feature-branch input until the final mainline tree is verified. Do not silently replace it with a guessed merge SHA.

Legacy disposition remains unchanged: 0002/0003/0004 and GEM are migrated and retained in Panther as provenance-only; 0001 is not migrated and is not required for the NB compile gate, while devfreq runtime remains unverified. Panther platform DTS/kernel-side support stays in the Panther repository. No files are deleted and no device/runtime work is authorized by this status update.
