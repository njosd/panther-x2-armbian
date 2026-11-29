# Panther X2 Project A — G4-P0 CI reuse and checkpoint correction

Date: 2026-11-29

## Scope

This change addresses CI build-result preservation only. It does not alter the G4-P0 kernel configuration, DTB delta, hardware state, or stage admission. It grants no physical boot authorization.

## Previously observed failure

- Workflow run: `46253404295`, job `141316951208`.
- G3 frozen artifact download and provenance checks passed.
- Pinned Linux source checkout, compatibility patch, config merge, and G4-P0 Kconfig gates passed.
- Linux 6.18.63 Image compilation passed.
- The job failed later in the DTB diff text audit.
- The run produced failed-diagnostics artifact `15307863157`, SHA256 `a930d4d5ca9c95e6459d1a8b71e3f8c87eb84c34a3f43d1f04ecca3e9dddda3c`.
- That diagnostics artifact did not contain Image, vmlinux, or the kernel object tree. The previous workflow saved its object cache only after all audits under `if: success()`; therefore this failed run did not preserve a reusable build checkpoint.
- The frozen G3 artifact contains its own Image/config/DTB but not the G4-P0 vmlinux/object tree. It cannot substitute for the missing G4-P0 build output.

## Workflow correction

Commit: `788a92df36b2260c737cd4a5b240c0e42ea942ae`

File: `.github/workflows/build-panther-x2-g4-p0-iodomain.yml`

Changes:

1. Removed the workflow YAML hash from the cache key. The key now depends on:
   - pinned kernel source commit;
   - frozen G3 config SHA256;
   - G4-P0 Kconfig fragment hash.
   
   Editing only audit commands or workflow orchestration no longer invalidates the object cache. Changing source/config inputs still changes the key.

2. Moved `actions/cache/save@v4` to immediately after the successful Image build and output copy, before object/symbol/DTB audits. A later audit failure therefore does not discard the expensive compile result.

3. Added an early `panther-x2-g4-p0-kernel-checkpoint` artifact containing Image, System.map, vmlinux, final kernel.config, Image file identification, and kernel build log. It is uploaded before the later audit step.

4. The final build artifact remains gated on all audits passing. The checkpoint is explicitly an intermediate build result, not a passing G4-P0 candidate.

## Reuse semantics and limits

- For a future run with the same source, G3 config, and G4-P0 fragment, the object cache can be restored even if only workflow/audit text changed.
- A later audit failure will leave both the cache and the early checkpoint artifact available.
- The checkpoint artifact intentionally does not contain the full object tree. The Actions cache preserves the object tree; the checkpoint preserves key final build outputs and provenance for inspection/re-audit.
- The earlier failed run `46253404295` cannot be retroactively repaired: its build checkpoint and cache were not saved. Do not claim its Image/vmlinux/object tree can be reused from artifact `15307863157`.
- This workflow correction does not yet add a dedicated audit-only dispatch mode that downloads a checkpoint from a specified prior run and skips source setup/build steps. Until such a mode is implemented and validated, a new workflow run may still execute the build job; the cache should make an unchanged configuration incremental, but this is not equivalent to a guaranteed build-free audit retry.
- The current cache restore has a G3-prefix fallback. Whether that fallback contains a compatible object tree must be verified by the build itself; the frozen G3 artifact alone is not an object cache.

## Verification status

- Workflow source edit committed: **yes** (`788a92d`).
- Workflow syntax/Actions execution after this edit: **not yet verified**.
- Cache restored from the new stable key: **not yet verified**.
- Early checkpoint artifact produced: **not yet verified**.
- G4-P0 build/audit result: **pending CI**.
- Physical TF/eMMC writes: **none**.
- Panther hardware access: **none**.
- G4-P0 physical boot authorization: **not granted**.

## Next controlled step

Run the corrected G4-P0 workflow once and inspect, in order:
1. whether the cache restore hits;
2. whether Image build completes;
3. whether the cache-save step completes before audit;
4. whether the checkpoint artifact is uploaded;
5. the exact result of the remaining object/symbol/DTB audits.

If the only failure is in an audit script, correct that audit and reuse the saved cache/checkpoint; do not repeat G2/G3 runtime sessions and do not rebuild unrelated stages. A true audit-only job that downloads a specified checkpoint and skips compilation remains a separate workflow improvement.

No physical G4-P0 boot is implied by a successful CI run.
