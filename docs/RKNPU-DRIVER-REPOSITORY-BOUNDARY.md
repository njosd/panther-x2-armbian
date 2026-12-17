# RKNPU driver repository boundary and migration status

Status: migration in progress; no legacy Panther driver files have been deleted.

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

Current disposition:

| Panther legacy asset | Driver repository status | Current validation |
|---|---|---|
| 0001 devfreq disable | Not migrated; decide from NB 6.1.194 evidence, and only as a scoped build choice if needed | Pending |
| 0002 hrtimer/remove API fix | Already absorbed in driver source; do not duplicate | NB 6.1.194 build pending |
| 0003 DMA-BUF namespace token | Migrated to driver source | NB 6.1.194 build pending |
| 0004 shared IRQ validation | Migrated to driver source | NB 6.1.194 build pending |
| GEM compatibility script | Core changes absorbed in driver source; keep old script until validation and reference cleanup | NB 6.1.194 build pending |

The A3b IOMMU/reset implementation already lives in the driver repository and is not copied again as part of this legacy patch migration.

## Packaging boundary

The eventual unified NC packaging flow should build the Armbian kernel/system once, export the exact headers and symbol versions from that same build, then build and package the matching `rknpu.ko` from `njosd/rknpu-module`. This document does not authorize implementing the final NC workflow yet; finish the current driver migration and validation first.

## Safety and validation limits

- Current work is repository/CI-only; no Panther X2 device changes or runtime tests have been performed.
- A successful external-module build proves compile/link compatibility only, not NPU runtime correctness.
- Do not delete the legacy Panther patch/script copies until the corresponding driver-source changes have passed the NB 6.1.194 build and all references have been checked.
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

Run `49975382273` failed during kernel-header host-tool preparation: host GCC received the ARM64-only `-mlittle-endian` option. The driver module compilation did not start, so this is not a driver compile failure.

The CI workflow was updated to pass the installed AArch64 cross compiler to `modules_prepare`. The command was then corrected in commit `04f4c7da21d4f6997e1ad1bbbf85bb940463b9b2`; a subsequent successful validation run is still pending. Do not change driver source to work around this CI toolchain issue.

### Repository closeout boundary

- Driver fixes and driver-local kernel API compatibility belong in `njosd/rknpu-module`.
- Panther DTS, clocks, power, IOMMU hardware descriptions, kernel-source patches, Armbian integration and system CI remain in `njosd/panther-x2-armbian`.
- Keep old Panther patch/script copies until their driver equivalents pass the exact NB 6.1.194 build and reference cleanup is complete.
- Keep both PRs Draft and unmerged. No device-side changes or runtime tests are authorized by this audit.
