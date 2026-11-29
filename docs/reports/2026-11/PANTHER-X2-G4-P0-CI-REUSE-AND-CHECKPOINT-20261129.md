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


## 2026-11-29 successful G4-P0 CI run — build-only PASS

User-provided Actions run 46255955206 / job 141328285867 completed successfully on main at commit 202ae4b7d383ad5c93feaa5a4087229ee3b246dc.

### Verified job sequence

- Frozen G3 artifact download and provenance checks: PASS.
- Pinned Linux 6.18.63 source and compatibility patch: PASS.
- G3 object-cache restore action: completed, but cache MISS (log: Cache not found); this run performed a fresh Image build.
- G4-P0 config merge and Kconfig isolation gates: PASS.
- Image build: PASS.
- IO-domain/SYSCON/REGMAP-MMIO and RK809 dependency objects plus required symbols: PASS.
- Exact DTB delta audit: PASS; io-domains status okay, all nine supply properties absent, GMAC1 disabled.
- Manifest and SHA256SUMS verification: PASS.
- Save G4-P0 incremental kernel object cache: completed successfully.
- Final build-only artifact upload: completed successfully; failed-diagnostics upload skipped.

### Artifact and hashes

- Final artifact: panther-x2-g4-p0-iodomain-binding-only-build.
- Artifact ID: 15308592315; size 211,542,151 bytes; artifact digest SHA256 5e9c62de3d2b79a5338fdca392995d13e0ed4aa3357c1cac46d8ec065587ffef.
- Image SHA256: c903a7a3a4125e956b2ed18ad29d63892dda2e48fd1a00db1eb2dbbb8a10a6c8.
- DTB SHA256: c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8.
- Final kernel.config SHA256: c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2.
- G3 inherited config SHA256: bfcadc0626f0a96b369e1475accf0efcedc9adaae8464ea85291c4afa12d9794.

### Important workflow-version distinction

This successful run executed the workflow revision at 202ae4b7. That revision still used a cache key containing the workflow-file hash and did not yet have the early kernel-checkpoint artifact step. The current main workflow (blob SHA 7ec0197d0730c2b7ff13d9f57134733ba7d2dc08) has since removed the workflow hash from the cache key and adds an early panther-x2-g4-p0-kernel-checkpoint upload before the audit. Those later improvements were not exercised by run 46255955206.

The cache save in this run succeeded under its then-current key. A future unchanged run should attempt to restore that key; cache hit remains to be verified. The newer current-main key is different because the workflow hash was removed, so it may require one additional cache population run before reuse under the stable key is established.

### Updated status and safety boundary

- G4-P0 build-only: PASS.
- Build cache saved under the run's original cache key: PASS; cache restore on a subsequent run: not yet verified.
- Early checkpoint artifact path on current main: present in workflow, not yet exercised.
- G4-P full nine-supply mapping: remains NO-GO.
- G4-P0 physical boot/probe: not authorized and not performed.
- No Panther hardware access, PMIC/GRF runtime access, TF/eMMC writes, or physical media changes occurred.

The next step is a static/read-only admission review of G4-P0 runtime side effects and explicit stop conditions. Do not start a physical session without separate user authorization. Do not enable the nine supply mappings or GMAC/MDIO/PHY.
