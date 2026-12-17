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
