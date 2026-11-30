# G5-A1 safety patch series — implementation status (2026-11-30)

## Branch

`project-a-g5-a1-safety`, based on main commit `ea977c2027e31746b8016ee369a48da80637c8d5`.

## Patch 1/4 — A1 NULL-safe Rockchip exit

File: `patches/6.18.63/0001-net-stmmac-rockchip-safe-gmac-exit.patch`

Drafted against the fixed target `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.

Changes:
- remove `dev_get_drvdata()` / `netdev_priv()` dependency from `rk_gmac_exit()`;
- use only the passed Rockchip `bsp_priv`;
- guard NULL private state;
- guard and clear non-devm integrated-PHY clock/reset handles after put;
- make final exit callback idempotent with an exit state bit.

Scope: fixes the early STMMAC core-probe failure window where the wrapper calls glue exit before netdev drvdata has been installed. No successful powerup order is changed.

## Not yet validated

- Patch has not been applied to a kernel worktree.
- No `git apply --check`, compiler, sparse, or kernel build has run.
- It is an intermediate series patch, not a standalone candidate for TF.
- A2/B/A3 are not yet implemented.
- No DTB has been changed or built.
- No artifact has been written to SU08G.
- No hardware probe or GMAC activation has occurred.

## Remaining series order

1. A1: NULL-safe exit callback (draft exists).
2. B: checked RK3568 GRF configuration transaction (interface selector + CON0 + CON1; snapshot, write, readback, rollback).
3. A2: explicit Rockchip clocks / PHY supply / glue runtime-PM ownership and reverse-order unwind, integrated with B transaction prepare/commit/rollback.
4. A3: STMMAC core PM probe-reference and enable-state accounting.

The implementation must preserve the Panther golden successful configuration and order: interface selector, CON0, CON1; CON0 precedes CON1. No blanket changes to other Rockchip SoCs.

## Gate

G5-A1 remains HOLD until all four patches are complete, mechanically applicable to the fixed source, build-checked, and the exact DTB/Image/initramfs artifacts are hashed and reviewed. Once those prerequisites pass, proceed directly to the already-authorized G5-A1 probe-only session. Do not add more broad source audits.


## 9. A1 draft correction after fixed-source control-flow review

The initial A1 draft added an `exit_done` flag. That was unnecessary for the currently audited STMMAC call graph and enlarged the patch without evidence of a repeated callback in this path. The patch was revised in commit `8dbc2068156a5c249608a4d6ca4c56272e471b3f`:
- remove the early `dev_get_drvdata()` / `netdev_priv()` dereference;
- use the already-populated `bsp_priv->integrated_phy` state instead of looking up the netdev's plat data;
- guard optional `clk_phy` and `phy_reset` handles and clear them after release;
- do not add a speculative exit idempotence flag.

Control-flow basis at the fixed source:
- `stmmac_dvr_probe()` calls glue `init()`; if init returns an error, it returns immediately and does not call `exit()`.
- Once glue init succeeds, `__stmmac_dvr_probe()` may fail before `dev_set_drvdata()`; its wrapper then invokes `exit()`. This is the exact NULL-drvdata window addressed by A1.
- If `init()` succeeds, Rockchip powerup has already enabled the glue clocks, PHY supply and glue runtime-PM reference. Calling `rk_gmac_powerdown()` from the failure exit is therefore paired with successful powerup for this path.
- `rk_gmac_setup()` sets `integrated_phy` before STMMAC probe and `rk_gmac_clk_init()` acquires `clk_phy` only when that state is true. The exit callback can safely use that stored state without netdev drvdata.

This remains a draft: no actual patch application, compilation or build has been run. The hunk must still pass `git apply --check` against the exact source commit before being accepted.

## 10. Scope clarification

The previous plan's broad statement that every clock, regulator and PM operation needs a new generic ownership framework is too coarse. For G5-A1, the implementation should track only resources actually acquired by the relevant Rockchip path and preserve the successful sequence. In particular, `rk_phy_powerdown()` must never run unless `rk_phy_powerup()` succeeded; clock disable must never run unless the clock enable completed; glue PM put must never run unless the corresponding PM get succeeded. A2 should implement those exact paired states, not a large generic refactor.

## 11. Patch 2/4 draft: checked RK3568 RGMII GRF sequence

File: patches/6.18.63/0002-net-stmmac-rockchip-check-rk3568-rgmii-grf.patch.

A draft has been added. It introduces an RK3568-specific checked RGMII callback while leaving the existing void callback contract in place for other SoCs. The checked path:
- snapshots GMACx_CON0 and GMACx_CON1 before changes;
- performs the established write order: interface selector in CON1, delay fields in CON0, then RGMII mode/delay-enable fields in CON1;
- checks each regmap write and reads back the owned low-half fields;
- on failure, attempts reverse-order masked restoration (CON1 then CON0), logging restoration errors while returning the original failure;
- only selects the new callback for RK3568 RGMII-family interfaces.

The CON1 rollback mask was narrowed to the actual fields owned here: bit 7, bits 6:4, bit 1 and bit 0. It deliberately avoids touching unrelated bits 3:2. The CON0 mask covers RX delay bits 14:8 and TX delay bits 6:0.

The draft explicitly clears the prior ret value immediately after extracting the interface selector, before the switch callbacks. Without this, legacy void callbacks could accidentally inherit the nonzero selector enum as an error. Patch hunk counts were mechanically recounted and corrected.

Important limitations: this is still an unvalidated patch draft. No git apply --check, compile, sparse, or runtime test has been run. Readback confirms the register's readable field state, not the electrical pad delay or successful TX. Rollback writes are attempted but are not yet followed by rollback readback verification; this remains a required review item before accepting B. The patch does not yet preserve a snapshot across a later PHY regulator/PM failure after the GRF transaction itself succeeds; A2 must coordinate later powerup unwind with B or the transaction boundary must be extended.

## 12. Applicability-check workflow

Added .github/workflows/g5-a1-patch-check.yml on this branch. It checks out the exact fixed upstream source commit and applies the ordered patches/6.18.63/000*.patch series with git apply --check, then git diff --check.

The commit was created, but this session could not confirm a completed workflow run or result from the available GitHub status interface. Therefore CI status is UNKNOWN / NOT VERIFIED, not PASS.

## 13. Next implementation boundary

Before A2 is drafted, B requires a narrow review of:
1. exact callback dispatch and ret lifetime (the draft now resets it before switch);
2. GRF field masks and selector value encoding against RK3568 TRM and existing golden config;
3. restoration readback and the later-failure interaction with PHY-supply / PM acquisition.

A2 then adds only paired ownership states for: clock enable, PHY regulator enable, glue runtime-PM reference, and integrated-PHY power state. Use pm_runtime_resume_and_get() (or a correctly balanced equivalent) rather than ignoring pm_runtime_get_sync() failure. Ensure suspend/resume and probe-failure paths use the same paired state, and never disable a regulator or put a PM reference that was not successfully acquired.

No kernel build, DTB build, TF write, reboot, eMMC operation, GMAC probe, MDIO activation, interface open, DMA start or packet TX has occurred.

## 14. Patch 3/4 draft: paired Rockchip power state

File: patches/6.18.63/0003-net-stmmac-rockchip-pair-powerup-powerdown-state.patch.

A targeted A2 draft has been added. It tracks:
- successful PHY regulator enable;
- successful glue runtime-PM reference acquisition;
- integrated-PHY powerup callback completion.

It uses pm_runtime_resume_and_get() and checks the result. On PM-resume failure it attempts to disable only the successfully enabled PHY supply, then disables the already-tracked clocks. Powerdown now releases only states actually acquired, in the existing order: integrated PHY, PM reference, PHY regulator, clocks. The existing clock helper's clk_enabled ownership tracking is retained. Suspend/resume now propagate powerdown/powerup errors. The A1 exit path logs a powerdown failure and preserves the A1 NULL guard.

The patch hunk counts and sequential line offsets were recalculated against the ordered A1 + B + A2 series. This is a textual consistency check only; no git apply --check or compile has run. The cleanup path logs but cannot guarantee regulator_disable succeeds; if it fails, the tracked state remains enabled for any later cleanup attempt. No hardware conclusion follows.

## 15. Current patch-series status

1. A1 NULL-safe exit: draft.
2. B checked RK3568 GRF sequence: draft; rollback readback verification and later-failure transaction boundary still require review.
3. A2 paired clocks/regulator/PM/integrated-PHY state: draft.
4. A3 STMMAC core PM reference cleanup: not yet drafted.

The branch workflow g5-a1-patch-check.yml exists, but the latest commit combined status query returned no checks. CI execution/result remains UNKNOWN / NOT VERIFIED. Do not treat patch applicability as established.

The next step is to review A2's call graph and suspend/resume semantics, then audit only the exact STMMAC core PM ownership path for A3. Once all four drafts are complete, the fixed-source applicability workflow must return PASS, followed by a kernel build check. No deployment or hardware action is authorized by these code drafts alone.

## 16. Patch 4/4 draft: STMMAC runtime-PM probe-error balance

File: patches/6.18.63/0004-net-stmmac-balance-runtime-pm-on-probe-error.patch.

Fixed-source review of __stmmac_dvr_probe() found that it calls pm_runtime_get_noresume(), pm_runtime_set_active(), and may enable runtime PM before MDIO/PCS/phylink/netdev registration. Errors after that point converge at error_mdio_register and return without balancing the get_noresume usage reference or disabling runtime PM when this function enabled it.

The A3 draft adds a local pm_runtime_enabled_here flag. It is set only when this probe path actually calls pm_runtime_enable(). At the shared post-runtime-PM error label, it disables runtime PM only when that flag is set, then balances the acquired usage reference with pm_runtime_put_noidle(). The successful path remains unchanged and still calls pm_runtime_put(). The remove-path pm_runtime_get_sync()/pm_runtime_put_noidle() pair is intentionally unchanged: get_sync increments the usage count even if the resume callback reports an error, so put_noidle is the matching count balance there.

This is a source-level draft only. It has not passed the ordered apply check or a build yet.

## 17. CI evidence and current blocker

Run #10 (commit c04f2bc) passed A1 and B application, then failed at A2 exit hunk. Run #11 (commit 96a90eb) also passed A1 and B but failed at the A2 exit hunk after a line-offset-only adjustment. This demonstrates the problem is not resolved by simply changing the hunk start line.

The workflow was updated in commit ffeb992 to print the exact target context and patch tail when an application check fails. Run #12 (commit 573337a, which adds A3) was triggered before that diagnostic workflow update and was still in progress at the time of this report. The next diagnostic run is expected to expose the actual post-A1/B target context; do not continue guessing hunk line numbers.

No patch series PASS, no compile PASS and no runtime PASS have been established.

### A2 follow-up: remove overlapping exit hunk

The diagnostic run #12 exposed the exact post-A1/B target context. The exit function already has the A1 NULL guard and the safe cleanup sequence. A2 does not need to edit that same function merely to log the new powerdown return value. The overlapping A2 exit hunk was therefore removed rather than continuing to chase line offsets. A1 remains responsible for the exit callback; A2 changes the powerdown return type and the suspend/resume call sites. The exit callback may ignore the returned cleanup status for now; a future log-only change can be considered separately after the core series applies cleanly.

This reduces patch overlap and keeps the resource-ownership change narrowly scoped. The updated A2 patch has triggered a fresh applicability run; result pending.

### A3 patch-format correction

A static hunk recount found that the first A3 draft had incorrect hunk line counts and cumulative offsets. These have been corrected in commit f945357. The corrected A3 hunk ranges are now old/new 4/5, 6/8, and 3/6 lines respectively. This correction is mechanical and does not change the intended PM cleanup logic. The latest ordered CI run is pending.

### A3 shared-label hunk correction (commit 3255d11)

The Actions diagnostic log showed that the previous A3 final hunk incorrectly included a `goto error_mdio_register;` line as context. In the fixed source, that goto belongs to the preceding `error_pcs_setup` block; the shared label itself is followed by `stmmac_napi_del(ndev)`. The hunk has now been rewritten to anchor directly on:
`error_mdio_register:`
followed by
`stmmac_napi_del(ndev);`

The new hunk inserts the PM cleanup immediately after the shared label, so all MDIO/PCS/phylink/devlink/netdev registration failures that reach this common tail balance the PM setup. A new ordered CI run #13 (commit 3255d11) is in progress. Earlier A1, B and A2 application checks passed in run #12; A3 alone failed. No overall series PASS yet.

## 18. Ordered applicability PASS and first compile-gate result

Run #13, commit 3255d11, completed successfully. The fixed source commit aee4e352a15d636cbc484f56819c6e59474dfd9f was checked out, and all four patches A1 → B → A2 → A3 passed sequential `git apply --check` + `git apply`, followed by `git diff --check`. This is the first verified full-series applicability PASS:
https://github.com/njosd/panther-x2-armbian/actions/runs/46338602756

A new AArch64 object-build gate was added in .github/workflows/g5-a1-stmmac-object-build.yml. It reapplies the exact same four-patch series, configures ARM64, explicitly enables the Rockchip/STMMAC dependencies, and compiles only the two changed translation units: dwmac-rk.o and stmmac_main.o. This is a compile gate, not a full kernel or DTB build.

The first run #14 (commit 3e1fe54) passed checkout and ordered patch application, but stopped at Kconfig verification because DWMAC_ROCKCHIP is nested under STMMAC_PLATFORM. The workflow had not enabled that parent option. This was a CI configuration defect, not a patch or compiler error. The workflow now explicitly enables and verifies CONFIG_STMMAC_PLATFORM. Run #15 (commit a2e59cb) is queued:
https://github.com/njosd/panther-x2-armbian/actions/runs/46339759403

No object compilation PASS has yet been established.

## 19. Focused code-review notes

- B's RK3568 checked callback owns the selector bits in CON1 as well as the CON0/CON1 delay/mode fields. The callback snapshots those fields before writes, and its rollback restores CON1 then CON0. It is selected only for RK3568 RGMII interfaces; other SoC callbacks retain the legacy contract.
- The checked callback is called instead of the generic selector write for RK3568 RGMII, avoiding a separate unchecked selector write before the checked transaction. It applies selector, CON0, then CON1 and checks readback.
- The rollback currently logs rollback write failures but does not read back/verify the restored state. Therefore rollback is best-effort, not proven successful. Keep this as a known limitation; do not claim transactional hardware atomicity.
- A2 tracks the Rockchip glue's own regulator, runtime-PM reference and integrated-PHY callback state. This is distinct from STMMAC core runtime-PM ownership handled by A3.
- A3 balances the usage reference taken immediately before MDIO registration on the common post-runtime-PM probe error tail. The newly introduced `pm_runtime_enabled_here` flag avoids disabling runtime PM if it was already enabled before this probe path.
- These changes make probe/cleanup more deterministic; none by itself proves the original TX failure root cause or fixes the physical TX path.

Current gate state: full ordered patch applicability PASS; affected-object compile PENDING; full kernel build NOT RUN; DTB build/inspection NOT RUN; TF runtime validation NOT RUN; physical TX verification NOT RUN.

## 20. Full-kernel build gate and frozen G4-P1 baseline

The fixed-source AArch64 object build (run #15, commit a2e59cb) completed successfully. It applied the ordered A1/B/A2/A3 series, validated ARM64 Kconfig and compiled both changed translation units, `dwmac-rk.o` and `stmmac_main.o`. Artifact `g5-a1-stmmac-object-build-evidence` contains the resulting .config, object format report and SHA256 values:
https://github.com/njosd/panther-x2-armbian/actions/runs/46339759403

The G4-P0 checkpoint artifact (run 46257195677) and G4-P1 runtime PREPARE-ONLY artifact (run 46274025751) were retrieved and inspected. Their frozen kernel.config files have identical SHA256:
`c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`.
The G4-P1 runtime artifact's manifest records kernel source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`, IO domains okay, eMMC/TF hosts okay, SDIO disabled, GMAC/MDIO/PHY disabled, and no physical media writes.

A reviewed G5-A1 Kconfig fragment was added at `scripts/panther-x2-g5-a1/g5-a1-stmmac-network.fragment`. It enables only the wired networking path needed for the target: NET, NETDEVICES, ETHERNET, STMMAC_ETH, STMMAC_PLATFORM, DWMAC_ROCKCHIP, MDIO_BUS, PHYLIB and REALTEK_PHY plus explicit dependencies. It leaves Bluetooth and Wi-Fi stacks disabled. This config enables the driver in the kernel image, but the exact G4-P1 DTB is reused unchanged and its `/ethernet@fe010000` node remains disabled. Therefore this build does not probe or activate GMAC at runtime.

New workflow: `.github/workflows/g5-a1-full-kernel-build.yml`. It downloads the exact frozen G4-P1 runtime artifact, verifies config/DTB hashes and manifest, checks out the pinned 6.18.63 source, applies all four patches, merges the G5-A1 fragment, builds the complete ARM64 `Image` and audits built-in symbols. It reuses the already audited G4-P1 mixed-boot DTB rather than rebuilding it from the unmodified DTS, because G4-P1's exact DTB includes deliberate nine-supply IO-domain restoration and mixed eMMC/TF enablement not present in the source DTS. This is a deliberate frozen-DTB reuse, not a claim that the DTB was rebuilt.

Run #16 is now in progress:
https://github.com/njosd/panther-x2-armbian/actions/runs/46341074242
At the time of this report, runner setup and checkout passed and dependency installation was running. No full Image build result is available yet.

Current validation ladder:
- Ordered four-patch applicability: PASS.
- Changed STMMAC translation-unit compile: PASS.
- Full kernel Image with G5-A1 config: PENDING.
- Reused G4-P1 DTB hash/status audit within G5-A1 build: PENDING.
- New DTB rebuild: intentionally NOT RUN; exact known-good G4-P1 DTB is reused.
- TF runtime with GMAC node disabled: already established by G4-P1, not repeated here.
- G5-A1 GMAC staged runtime / PHY-MDIO / DMA / TX: NOT STARTED.
- Physical TX delivery: NOT VERIFIED.

No eMMC or TF writes, no hardware access, and no GMAC runtime activation occurred during these GitHub build steps.

### Run #16 Kconfig failure: inherited vendor parent was disabled

Run #16 (commit 5f537cb) successfully downloaded and verified the exact G4-P1 artifact, verified its config SHA256 and DTB statuses, checked out the fixed kernel source and applied all four patches. It then failed at Kconfig validation: `CONFIG_STMMAC_ETH` was dropped by `olddefconfig`.

This was traced to the inherited G4-P1 configuration explicitly setting `# CONFIG_NET_VENDOR_STMICRO is not set`. In the fixed source, `drivers/net/ethernet/stmicro/Kconfig` wraps the STMMAC Kconfig in `if NET_VENDOR_STMICRO`; setting `CONFIG_STMMAC_ETH=y` alone cannot expose the option. The G5-A1 fragment now explicitly enables `CONFIG_NET_VENDOR_STMICRO=y`, and the workflow verifies it. This is a Kconfig dependency correction, not a driver code compile failure.

The same review corrected the built-in symbol audit to use the actual callback name introduced by patch B: `rk3568_set_to_rgmii_checked` (not the earlier guessed name `rk3568_set_rgmii_speed`).

Runs #17 and #18 were triggered by the fragment and workflow corrections:
- #17: fragment includes STMicro vendor parent; uses the earlier workflow revision.
- #18: includes both the vendor-parent assertion and corrected exact symbol audit.
Their results are pending at report update time.

The exact G4-P1 artifact/config/DTB verification and four-patch application already passed in run #16. The remaining gate is to merge the Kconfig fragment successfully, compile the full Image, and validate built-in symbols. No physical device or media was accessed.

### Run #17 live progress update

Run #17 (commit 551a5e2) has now passed:
- frozen G4-P1 artifact download and checksum verification;
- exact kernel source checkout;
- ordered A1/B/A2/A3 patch application;
- G5-A1 Kconfig merge and all required/forbidden symbol assertions.

It is currently executing the complete ARM64 `Image` build. The subsequent reused-DTB audit and built-in-symbol audit have not run yet. The workflow revision for this run predates the exact symbol-name correction, so even if the Image build succeeds, the later symbol audit may fail on the stale expected callback name. Run #18 is queued with the corrected assertion (`rk3568_set_to_rgmii_checked`) and will be the authoritative end-to-end result.


## 21. Run #18 full-kernel build PASS — G5-A1 artifact available

Run #18 (workflow run `46341552912`, job `141598495952`, commit `9e5a8a42bc8c4f5febdfe0ba69f27fb7480d04b4`) completed with **success**:
https://github.com/njosd/panther-x2-armbian/actions/runs/46341552912

All job steps passed, including:
- frozen G4-P1 runtime artifact download and source/config provenance verification;
- exact Linux 6.18.63 source checkout at `aee4e352a15d636cbc484f56819c6e59474dfd9f`;
- ordered A1 → B → A2 → A3 application and diff check;
- G5-A1 wired-network Kconfig merge and required/forbidden symbol assertions;
- complete ARM64 kernel `Image` build;
- exact reused G4-P1 DTB audit;
- build manifest, checksums and artifact upload.

Build log confirms `work/output/Image` is an ARM64 little-endian kernel Image with 4K pages. The corrected built-in symbol audit passed. The DTB audit passed with:
- `/ethernet@fe010000`: disabled;
- `/syscon@fdc20000/io-domains`: okay;
- eMMC host: okay;
- TF host: okay;
- SDIO host: disabled;
- STMMAC/Rockchip driver code: built into the Image, but GMAC runtime probe is not enabled by the DTB.

Reused DTB SHA256:
`f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`.

Evidence artifact:
- Name: `panther-x2-g5-a1-full-kernel-build-evidence`
- Artifact ID: `15343756806`
- ZIP SHA256: `c87a563b4fb5c329ea6c18aa84cd2644aa757b80efe306c8bf4e6a91b9c7b7a5`
- Size: 218,834,964 bytes
- Retention expiry: 2026-12-30
- Download: https://github.com/njosd/panther-x2-armbian/actions/runs/46341552912/artifacts/15343756806

This is a full-kernel build and frozen-DTB audit PASS, **not** a hardware/runtime PASS. The workflow explicitly records no hardware access, no TF writes and no eMMC writes. GMAC remains disabled at the DTB level; no PHY/MDIO probe, DMA start, interface activation or packet TX was attempted.

Updated validation ladder:
- Ordered four-patch applicability: PASS.
- Changed translation-unit compile: PASS.
- Full ARM64 kernel Image build: PASS.
- Built-in symbol audit: PASS.
- Exact reused G4-P1 DTB status/hash audit: PASS.
- TF boot of the G5-A1 Image with GMAC disabled: NOT YET TESTED.
- GMAC/PHY/MDIO staged runtime: NOT STARTED.
- DMA and physical TX delivery: NOT VERIFIED.

Next controlled boundary: prepare the TF-only boot package from this exact Image plus the exact audited G4-P1 DTB and the already-reviewed matching boot/initramfs components. First boot must keep GMAC disabled and verify that the previously validated IO-domain/eMMC/TF baseline remains intact. Only after that baseline passes should a separate, explicitly approved stage enable the GMAC node; do not combine node activation with PHY, DMA or packet tests in one step.


## 22. G5-A1 Etcher-ready SU08G TF image packaging

The full-kernel build artifact is not itself a disk image and must not be written to TF with Etcher. A separate packaging workflow has been added:
`.github/workflows/package-panther-x2-g5-a1-tf-image.yml`.

It assembles a complete raw GPT disk image for the previously established SU08G geometry, using:
- the G5-A1 Linux 6.18.63 `Image` from successful full build run 46341552912;
- the exact G4-P1 DTB, checked byte-for-byte against the G5 build artifact;
- the frozen G4-P1 passive RAM initramfs (`uInitrd`) and U-Boot boot script;
- the frozen JP-TvBox U-Boot proper FIT at raw LBA 16384 (8 MiB), with its established SHA256 checked;
- the established GPT PANTHER_BOOT ext4 partition layout: 512-byte sectors, 15,523,840 sectors total, partition start LBA 32768 and end LBA 15523806.

The package is intended for balenaEtcher as a compressed raw disk image `.img.gz`; the workflow also verifies the uncompressed image, GPT, ext4 filesystem, embedded U-Boot readback, payload byte comparisons and decompressed-image SHA256. The package is explicitly PREPARE-ONLY. No physical TF/eMMC write or hardware boot is performed. It does not enable GMAC: the DTB keeps GMAC1 disabled, and the initramfs remains RAM-only.

Workflow run #1 (commit 95d037e) started:
https://github.com/njosd/panther-x2-armbian/actions/runs/46346064273
At report update time it is still installing packaging dependencies; input verification, image assembly and final artifact upload are pending. A subsequent small workflow correction was committed to validate the ARM64 Image using its known ARM64 magic at offset 56, rather than matching a host-dependent `file` description; the follow-on run should use the corrected workflow revision.

No Etcher image has yet been produced or verified. Do not flash until the packaging workflow succeeds, the final artifact and SHA256 are inspected, and the user explicitly authorizes writing SU08G.


## 23. Etcher image packaging run #2 failure and narrow correction

Packaging run #2 (`46346105838`) passed all frozen artifact checks and assembled the boot payload successfully. It then created the GPT/ext4 image, but stopped at the first DTB file installation because the script had not created `work/tf-mnt/dtb/rockchip` inside the newly formatted filesystem. This is a packaging-script directory-creation defect; it is not a kernel, DTB, boot-script or source-artifact failure. No image artifact was uploaded.

The workflow was corrected in commit `b0e955a7fb07739166edc3f11fc4b23d994374dd` to create the target directory with `sudo mkdir -p` before installing the DTB.

Run #3 (`46346496291`) is now executing with that correction:
https://github.com/njosd/panther-x2-armbian/actions/runs/46346496291

The G4-P1 packager was reviewed as a known-good reference: it uses the same SU08G geometry, GPT partition start/end, ext4 layout, and raw-LBA-16384 U-Boot proper placement. The G5-A1 packager follows that established layout. The current failure was limited to the missing DTB directory. The image remains PREPARE-ONLY; no physical TF/eMMC writes or hardware boot have occurred.


## 24. G5-A1 first TF hardware boot — kernel startup PASS (2026-11-30)

The user flashed the Etcher-ready G5-A1 SU08G image, inserted the card and performed the first hardware boot. The supplied UART capture reaches the passive RAM initramfs BusyBox shell.

### Verified from the UART capture

- SPL DDR initialization completed: LPDDR4, dual chip-select, 4096 MiB; DDR frequency reached 1560 MHz and read/write/CA training results were printed for CS0 and CS1. This proves the boot ROM/SPL DDR initialization completed, but the numeric training margins have not been independently assessed against board design limits.
- U-Boot loaded the TF boot script, G5-A1 Linux Image, RAM initramfs and the frozen G4-P1 DTB. The script banner is still labelled G4-P1 because the boot script/initramfs/DTB are intentionally reused; that banner is not the kernel identity.
- The running kernel identifies as Linux 6.18.63+, build timestamp `Mon Nov 30 03:01:08 UTC 2026`, and reports `Machine model: Panther X2`. This is the G5-A1 Image built in successful full-kernel workflow run #18.
- Four Cortex-A55 CPUs came online; Linux reports approximately 4 GiB RAM.
- `/init` ran from RAM initramfs and reached the BusyBox shell.
- eMMC enumerated as `DF4032 29.1 GiB`; TF enumerated as `SU08G 7.40 GiB`.
- The initramfs mount table contains only rootfs, proc and sysfs. No persistent filesystem was mounted and no user-initiated block-device write is shown in this capture.
- The reused DTB's IO-domain node is present and `okay`, with all nine supply properties. This is consistent with the frozen G4-P1 DTB baseline; the G4-P1 supply mapping/runtime work is not being repeated.
- The GMAC1/MDIO/RTL8211F nodes remain disabled by the frozen DTB. No GMAC/PHY/MDIO probe, interface activation, DMA start or packet TX was attempted.

### Important interpretation

This is the first hardware boot of the G5-A1 kernel Image with the known G4-P1 mixed-boot DTB and passive initramfs. It is a **kernel boot/runtime baseline PASS**, not a G5-A1 GMAC patch runtime test and not a TX fix verification. The initramfs prompt label and boot-script banner remain G4-P1 by design; kernel build identity is the authoritative distinction.

U-Boot prints `Model: Radxa ROCK3 Model C` while Linux reports `Panther X2`; record this as a bootloader identity string discrepancy only. The Linux model comes from the loaded DTB. U-Boot's generic scan messages (`Failed to load DTB, ret=-19`) precede the explicit boot script's successful DTB load and did not prevent boot.

Other non-blocking observations to retain without expanding scope in this stage:
- BL31 reports no OP-TEE and `opteed_fast` initialization failure, then continues to normal-world boot.
- DRM reports no available VOP; no display is required for this UART-only test.
- USB2 PHY reports runtime-PM usage-count underflow twice.
- eMMC HS200 clock-reduction warnings appear, but eMMC subsequently enumerates successfully.
- SCMI reports a malformed reply but initializes its protocol.
- PSCI CPU hotplug tests pass; suspend tests are skipped because cpuidle is unavailable.

### Validation ladder update

- Ordered A1/B/A2/A3 patch applicability: PASS.
- Changed translation-unit compilation: PASS.
- Full ARM64 Image build and built-in symbol audit: PASS.
- Frozen G4-P1 DTB provenance/status audit: PASS.
- First TF boot of G5-A1 Image with GMAC disabled: **PASS**.
- G5-A1-specific IO-domain behavior beyond the inherited G4-P1 baseline: not separately revalidated; no need to repeat the full G4-P1 mapping test.
- GMAC/MDIO/PHY staged runtime: NOT STARTED.
- DMA and physical TX delivery: NOT VERIFIED.

### Next boundary

Keep this session in the passive RAM shell. Perform only a short read-only runtime identity/boundary audit to confirm the active kernel release, loaded DTB GMAC node status, absence of a GMAC platform device/driver binding, and the existing MMC identities. Do not write PMIC/GRF registers, operate regulators, mount persistent filesystems, access block-device contents, reboot, or activate GMAC. After capturing that small audit, update the evidence record and prepare a separate single-variable GMAC-node activation plan for explicit review/authorization.


## 25. G5-A1 passive runtime boundary audit — PASS (2026-11-30)

A second, read-only check was completed from the existing RAM initramfs shell. The first shell snippet used `[` tests that are unavailable in this minimal BusyBox environment; those conditional checks did not run and are not counted as evidence. The follow-up used direct `ls` and `cat` reads and produced the following results.

### Verified

- Kernel: `Linux 6.18.63+ #1 SMP Mon Nov 30 03:01:08 UTC 2026 aarch64`.
- Device-tree model: `Panther X2`.
- The live DTB path `/proc/device-tree/ethernet@fe010000/status` and its sysfs backing path both read `disabled`.
- The GMAC node's properties exist in the DTB, but the node is disabled. No matching `/sys/bus/platform/devices/*fe010000*` platform device exists.
- `/sys/class/net` contains only `lo`; no Ethernet netdev is registered.
- MMC block sizes (512-byte sectors):
  - `mmcblk0`: 61,071,360 sectors = 31,268,536,320 bytes, consistent with the previously identified 29.1 GiB DF4032 eMMC.
  - `mmcblk1`: 15,523,840 sectors = 7,948,718,080 bytes, consistent with the 7.40 GiB SU08G TF.
- Mount table contains only RAM rootfs, proc and sysfs. Neither eMMC nor TF is mounted.

### Conclusion and scope

The G5-A1 Image is running in the intended passive configuration. The frozen G4-P1 DTB keeps GMAC disabled, so Linux creates no GMAC platform device, binds no driver and registers no Ethernet interface. The MMC identities/capacities match the known eMMC and SU08G TF baselines. No persistent filesystem is mounted.

This closes the post-boot read-only boundary check. It does **not** test the G5-A1 GMAC driver patches, PHY/MDIO, clocks/regulators, DMA, link, or packet TX. No PMIC/GRF writes, mounts, block-device writes, or reboot were performed during this audit.

### Next review gate — proposal only

The next proposed hardware stage is a separate TF-only boot variant that changes only the GMAC DT node from `disabled` to `okay`, while keeping all existing PHY/MDIO/clock/regulator/reset configuration unchanged and preserving the same RAM initramfs and storage boundary. Before any such boot, review the exact DTB diff and confirm that enabling the parent GMAC node will not implicitly activate an unintended PHY/MDIO or other dependent node. The first enabled-node boot should be a probe-only observation gate: capture probe result and resource acquisition/cleanup logs, with no interface `ip link set up`, no DMA traffic, no packet generation, and no storage writes. This stage is not authorized or executed by this report update.


## 26. G5-A1 MDIO/PHY child-node isolation audit — PASS (2026-11-30)

A read-only inspection of the live flattened device tree from the existing RAM initramfs shell confirmed:

- `/proc/device-tree/ethernet@fe010000/status` = `disabled`.
- `/proc/device-tree/ethernet@fe010000/mdio/status` = `disabled`.
- `/proc/device-tree/ethernet@fe010000/mdio/ethernet-phy@0/status` = `disabled`.
- The PHY node's `compatible` property reads `ethernet-phy-ieee802.3-c22`.
- The GMAC node has `phy-handle` and `phy-supply` properties.
- The MDIO bus contains the `ethernet-phy@0` child node.

The user's terminal paste contained a mistyped `mio` path for one compatible-property command, but the resulting output identifies the expected C22 compatible string; no conclusion about the PHY address is drawn from the raw binary `reg` property in this capture.

### Interpretation

All three relevant nodes (GMAC parent, MDIO bus, PHY child) are explicitly disabled in the live DTB. This is stronger isolation than relying on parent-node disablement alone. Together with the preceding audit (no GMAC platform device, no driver binding, only loopback netdev), it confirms that no Linux GMAC/MDIO/PHY probe occurred in the current passive boot.

This does not establish what happens after enabling only the GMAC parent. The GMAC driver's probe may still acquire clocks, resets, regulators, pinctrl states, GRF configuration, and/or attempt PHY connection. The PHY's own disabled status and MDIO bus disabled status should prevent their normal OF population, but the exact stmmac/Rockchip glue probe path and error/defer behavior must be source-audited before designing a hardware stage.

### Validation boundary

No DTB was changed, no node was enabled, no probe was triggered, no PMIC/GRF writes were made, no persistent filesystem was mounted, and no block-device writes or reboot occurred.

### Next static review

Before any hardware test, inspect the exact G5-A1 source revision and patch series for:
1. Rockchip DWMAC probe ordering and resource acquisition (clocks, resets, regulators, pinctrl, GRF, integrated-PHY handling).
2. STMMAC core probe and PHY attachment behavior when `phy-handle` points to a disabled PHY and the MDIO child bus is disabled.
3. Whether enabling the GMAC parent can invoke register writes or power sequencing before PHY attachment fails or defers.
4. Which exact probe log signatures would distinguish a clean, bounded probe from partial activation or cleanup.

Only after this source-level review should a separate TF-only, probe-only DTB variant be proposed. No activation is authorized by this report entry.


## 27. G5-A1 probe call-chain and runtime-PM ordering audit — HOLD (2026-11-30)

Fixed source audited directly at `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`, including:
- `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_platform.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_mdio.c`
- `include/linux/pm_runtime.h`
- `drivers/base/power/runtime.c`

### 27.1 What G5-A1 probe actually does

The fixed call order is:

1. `rk_gmac_probe()` obtains platform IRQ/MMIO resources and parses the DT. `rk_gmac_setup()` allocates glue state, obtains the `phy` regulator handle, looks up the GRF regmap, parses RGMII settings and detects whether the referenced PHY is integrated. It does not enable the PHY regulator at this stage.
2. `rk_gmac_clk_init()` obtains optional bulk clock handles. With this board's `clock_in_out = "input"`, the RMII 50 MHz clock-output rate branch is not taken. The bulk clocks are not enabled until the glue init callback.
3. `devm_stmmac_pltfr_probe()` enters `stmmac_dvr_probe()`; its platform `init` callback invokes `rk_gmac_powerup()` before `__stmmac_dvr_probe()`.
4. Rockchip powerup enables the bulk clocks, performs the RK3568 interface/GRF configuration, enables the `phy-supply` regulator consumer reference, then acquires its runtime-PM usage reference.
5. STMMAC core probe allocates the netdev, asserts/deasserts the MAC reset when supplied, deasserts the AHB reset, waits 10 microseconds, and calls `stmmac_hw_init()`. That path reads the MAC hardware capability register and configures software capability state.
6. It then registers the MDIO bus (or accepts the disabled-bus result), sets up PCS/phylink/devlink, and registers the netdev.

Therefore G5-A1 includes MAC/AHB reset operations and MAC register reads. It does **not** call `stmmac_init_dma_engine()`: DMA engine initialization is reached later through `stmmac_hw_setup()` in the netdev open path.

### 27.2 Disabled MDIO/PHY behavior

The source confirms the intended DT design is structurally valid:

- `stmmac_probe_config_dt()` saves the `phy-handle` with `of_parse_phandle()`; this is a reference lookup and does not itself attach or probe the PHY.
- `stmmac_of_get_mdio()` locates the MDIO child by compatible string without filtering on the child's `status`. Keeping the disabled MDIO node present is important: `stmmac_mdio_setup()` then creates the MDIO-bus data rather than treating the DT as a legacy bus-scan configuration.
- `stmmac_mdio_register()` calls `of_mdiobus_register()`. For a disabled MDIO node, the returned `-ENODEV` is explicitly converted to success and logged as `MDIO bus is disabled`; no registered MDIO bus is assigned to `priv->mii`.
- `stmmac_init_phy()` is called from `stmmac_open()`, not during netdev registration. Consequently, with the interface kept DOWN, PHY attachment and link negotiation are not entered.

This confirms that the proposed state (GMAC parent enabled, MDIO disabled, PHY child disabled, phy-handle retained) can reach netdev registration without enabling MDIO/PHY. It does not mean the MAC glue or MAC core is passive.

### 27.3 Newly identified blocker: A2 runtime-PM API is incompatible with current call order

Patch `0003-net-stmmac-rockchip-pair-powerup-powerdown-state.patch` currently replaces the original glue-side `pm_runtime_get_sync()` with `pm_runtime_resume_and_get()`.

The fixed source establishes the following ordering and initial state:

- `rk_gmac_init()` is invoked by `stmmac_dvr_probe()` **before** `__stmmac_dvr_probe()`.
- The core's `pm_runtime_get_noresume()`, `pm_runtime_set_active()` and `pm_runtime_enable()` occur later inside `__stmmac_dvr_probe()`, after early netdev allocation and hardware reset setup.
- `pm_runtime_init()` initializes a new device with `runtime_status = RPM_SUSPENDED`, `last_status = RPM_INVALID`, and `disable_depth = 1`.
- In fixed `rpm_resume()`, when `disable_depth > 0`, a request succeeds only when both runtime status and last status are already ACTIVE; otherwise it returns `-EACCES`.
- `pm_runtime_resume_and_get()` uses `pm_runtime_get_active()`, which drops the just-added usage reference with `pm_runtime_put_noidle()` on a negative result.

Unless another earlier path has explicitly changed this platform device's runtime-PM state (none is present in the audited Rockchip/STMMAC probe path), the new A2 call therefore returns `-EACCES` during the initial glue init. `rk_gmac_powerup()` then unwinds the regulator/clocks and aborts before STMMAC core probe and netdev registration. This is a source-level ordering blocker, not a reason to test the current patch on hardware.

The old `pm_runtime_get_sync()` also receives the disabled-runtime-PM error, but its documented semantics leave the usage counter incremented even on error; the old glue path ignored the return, allowing the later STMMAC core `pm_runtime_set_active()/enable` sequence to establish the device state. Replacing it with the checked helper changes that behavior and is not equivalent.

**Required correction before any G5-A1 candidate:** redesign the glue PM reference acquisition for the pre-core-PM phase. The implementation must explicitly handle the initially disabled runtime-PM state (for example, a no-resume usage reference in that state, with a separately reviewed enabled-state path), preserve exact reference ownership, and then be re-audited against the later STMMAC core PM setup and remove/error paths. Do not simply ignore `-EACCES` or switch back to unchecked `pm_runtime_get_sync()`.

### 27.4 GRF state after a later powerup failure

Patch B rolls back the RK3568 GRF fields when its own write/readback transaction fails. Once that callback succeeds, however, a later failure in PHY regulator or runtime-PM acquisition does not currently ask B to restore the pre-probe snapshot. With the PM ordering issue above, the current patch series can therefore leave the GRF selector/delay fields programmed even though the glue powerup and overall probe fail.

This is not proof of electrical damage, but it violates the earlier requirement to define the GRF transaction boundary across later powerup failures. The next patch review must decide and implement an explicit policy: either retain a documented committed GRF state after failed probe, or extend the prepare/commit/rollback ownership so a later failure can restore and verify the pre-probe fields. Any failed rollback must become an explicit unknown/fault state; do not claim successful recovery from write attempts alone.

### 27.5 Updated gate and scope

- G5-A1 source design for disabled MDIO/PHY with netdev registration: **STATIC PASS, conditional on successful glue init**.
- MAC/AHB reset and MAC capability-register access during probe: **CONFIRMED SIDE EFFECTS; include in the observation/STOP boundary**.
- No DMA engine initialization, PHY attach, link negotiation or packet transmission during probe-only registration: **STATIC PASS**, provided the interface remains DOWN.
- Current A1/B/A2/A3 patch series: previous build evidence remains valid for the exact built artifacts, but the runtime-PM ordering issue means it is **not yet an acceptable G5-A1 probe candidate**.
- G5-A1 execution: **HOLD**. No new DTB, image, artifact, TF write, reboot or hardware activation is authorized by this source audit.

No hardware was accessed and no repository patch source was changed in this audit; only this report was updated.


## 28. A2 corrected runtime-PM reference design and GRF rollback policy — DESIGN REVIEW (2026-11-30)

Follow-up source audit covered the fixed 6.18.63 implementations of:
- `pm_runtime_get_noresume()`, `pm_runtime_put_noidle()`, `pm_runtime_resume_and_get()`, `pm_runtime_put_sync()`, and `pm_runtime_enabled()`.
- `stmmac_dvr_probe()`, `__stmmac_dvr_probe()`, `stmmac_dvr_remove()`, and the STMMAC runtime/system-sleep callbacks.

### 28.1 Corrected A2 PM acquisition/release model

The initial Rockchip glue `init` callback runs before STMMAC core calls `pm_runtime_set_active()` and `pm_runtime_enable()`. The correct acquisition policy must therefore be state-dependent:

- If `pm_runtime_enabled(dev)` is true, use `pm_runtime_resume_and_get(dev)`; set `pm_ref_held` only on success.
- If runtime PM is not enabled yet, use `pm_runtime_get_noresume(dev)` and set `pm_ref_held`. This only takes the glue-owned usage reference; it does not pretend the device is ACTIVE or run a resume callback. STMMAC core subsequently establishes its own PM state and reference.
- Keep the `pm_ref_held` guard so repeated powerup does not double-acquire.

Release must match the current PM state:

- If `pm_ref_held` and runtime PM is enabled, use `pm_runtime_put_sync(dev)` and record any callback error. The usage reference is consumed by the GET_PUT path even if the subsequent idle/suspend operation reports an error.
- If `pm_ref_held` and runtime PM is disabled, use `pm_runtime_put_noidle(dev)`; do not call a synchronous idle/suspend helper against a disabled device. Clear the ownership flag after the reference decrement.

This covers three distinct call sites:
1. Initial glue init, before core PM setup: get-noresume.
2. Normal system suspend/resume while PM is enabled: put-sync / resume-and-get as appropriate.
3. Probe-error unwind and normal remove: STMMAC disables runtime PM before calling the platform exit callback, so glue release must use put-noidle.

The ordering was checked against the exact source:
- On `__stmmac_dvr_probe()` failure after PM setup, patch A3's error path disables runtime PM (when enabled there) and drops only the core-owned get-noresume reference. `stmmac_dvr_probe()` then calls the Rockchip exit callback, which must drop the separate glue-owned reference with put-noidle.
- On normal remove, `stmmac_dvr_remove()` obtains its temporary PM reference, unregisters the netdev, disables runtime PM, drops its temporary reference, and only then invokes the platform exit callback. The glue-owned reference is therefore also released with put-noidle.
- On a failure inside the Rockchip init callback itself, STMMAC returns immediately and does **not** invoke the platform exit callback. The Rockchip init/powerup path must fully unwind every resource it acquired itself.

This design is not yet implemented or compiled. It is the proposed correction to patch 0003; do not test the current A2 patch on hardware.

### 28.2 GRF rollback ownership across the full probe lifetime

The current checked RK3568 callback keeps its old CON0/CON1 snapshots only on the stack. Its local rollback covers failures inside that callback, but not later failures in PHY regulator or PM acquisition. Also, because STMMAC does not call platform `exit` when the platform `init` callback itself returns an error, rollback cannot rely solely on `rk_gmac_exit()`.

Recommended design:

- Extend `rk_priv_data` with a saved-snapshot-valid flag and the original owned CON0/CON1 fields.
- In the checked callback, always take a local pre-write snapshot for immediate transaction rollback. On the first successful configuration only, preserve the original fields in `rk_priv_data`; do not overwrite that original snapshot during later resume/reconfiguration.
- If the first `rk_gmac_powerup()` succeeds at GRF configuration but a later PHY-supply or PM acquisition step fails, restore the preserved original GRF fields before returning from the init callback. Verify the restoration by readback. If restoration fails, log a distinct rollback failure and retain an explicit fault/unknown-state indication rather than claiming recovery.
- If initial powerup succeeds and a later STMMAC core probe stage fails, `rk_gmac_exit()` is called; power down acquired resources, then restore and verify the saved original GRF fields.
- On normal driver removal, use the same exit cleanup and restore the pre-probe GRF state. During ordinary suspend/resume, do not restore the original snapshot; retain the driver's configured state and reapply/verify it as needed.
- On any failed local or cross-stage restore, preserve the first operational error while separately reporting rollback failure.

This gives the GRF configuration a clear transaction boundary spanning Rockchip init and STMMAC core probe, without restoring it during routine suspend.

### 28.3 Additional verified ordering detail

The STMMAC runtime PM callbacks in this source only manage the STMMAC bus clocks and optional platform `clks_config`; they are distinct from the Rockchip system-sleep `plat->suspend/resume` callbacks. The glue's PM reference must therefore be treated as a usage-count ownership reference, not as a substitute for the Rockchip regulator/clock power sequence.

### 28.4 Gate

- A2 current implementation: **REJECTED for hardware testing** due to pre-core runtime-PM ordering.
- Proposed get-noresume / state-aware release model: **DESIGN REVIEW READY; not yet implemented or compile-validated**.
- GRF cross-stage snapshot/restore: **DESIGN REVIEW READY; not yet implemented or compile-validated**.
- No source patch, build artifact, DTB, TF image, device configuration or hardware state was changed in this design review.


## 29. A2 runtime-PM ordering correction — implementation submitted, CI pending (2026-11-30)

The prior A2 draft using `pm_runtime_resume_and_get()` unconditionally was rejected for the initial glue-init call: the fixed STMMAC call order invokes Rockchip glue init before the core enables runtime PM.

Patch `0003-net-stmmac-rockchip-pair-powerup-powerdown-state.patch` was replaced in commit `65a78ca8850fe332d7f7b3a73f85e5a87c59f406` with the state-aware reference model:

- When runtime PM is disabled (the initial glue-init phase), take the glue-owned usage reference with `pm_runtime_get_noresume()`; this does not attempt a resume or claim the device is ACTIVE.
- When runtime PM is already enabled (later powerup/resume), use `pm_runtime_resume_and_get()`; on failure, unwind the already-enabled PHY supply and clocks.
- Track the reference with `pm_ref_held`; release with `pm_runtime_put_sync()` while runtime PM is enabled, or `pm_runtime_put_noidle()` after the core has disabled runtime PM.
- Track successful PHY-supply enable and integrated-PHY powerup; powerdown acts only on the corresponding acquired state. A failed regulator disable leaves the supply flag set.
- Preserve the original void powerdown callback contract and existing suspend/resume policy; do not propagate new errors from those callbacks.

This supersedes the older A2 descriptions above that prescribe unconditional `resume_and_get()`, an `int` powerdown callback, or suspend/resume error propagation. Those passages are historical design iterations, not the current implementation.

### Validation at submission

The following GitHub Actions runs were triggered by commit `65a78ca8850fe332d7f7b3a73f85e5a87c59f406` and were still in progress when this entry was written:

- Ordered fixed-source patch applicability: [run #17](https://github.com/njosd/panther-x2-armbian/actions/runs/46358438691).
- AArch64 changed-object compile: [run #3](https://github.com/njosd/panther-x2-armbian/actions/runs/46358438719).
- Fixed-source full ARM64 kernel build: [run #5](https://github.com/njosd/panther-x2-armbian/actions/runs/46358438696).

Therefore the new A2 patch is **submitted but not yet validated**. Do not infer apply, compile, full-build, image-package or hardware success from the commit alone. Re-check all three runs before advancing.

No device was accessed; no software was installed; no system configuration, kernel, driver, DTB, TF or eMMC on the Panther X2 was changed. No GMAC probe, MDIO activation, interface open, DMA start or packet transmission occurred.


### A2 patch-format correction after run #17

Run #17 reached the ordered patch check and confirmed A1 and B apply, but A2 was rejected as a corrupt patch at its final hunk. Inspection showed incorrect unified-diff hunk counts, not a source-context mismatch. The hunk counts in A2 were recalculated mechanically from the actual diff lines and corrected in commit `9c59c433e531649e756e9fca8d0eaab308b70fc6`.

This is a format-only correction; no C logic was changed. A fresh ordered applicability run is required. The earlier run #17 remains **FAIL** and must not be reported as a pass. The object-build and full-kernel workflows triggered by the preceding A2 commit are not validation for this corrected patch; check their exact commit inputs before drawing any conclusion.


### A2 runtime-PM API alignment correction (2026-11-30)

A follow-up review found that the A2 implementation briefly drifted from the explicitly agreed call sequence. Commit `1bf2f813329d1d2a38ddae661583c23efff57c76` corrects the patch to the reviewed design:

- Acquire with `pm_runtime_get_sync(dev)`.
- Accept the expected `-EACCES` result during the initial glue-init phase and retain the acquired usage reference.
- For other negative results, balance the incremented usage count with `pm_runtime_put_noidle(dev)`, then unwind the PHY supply and clock.
- Release a held reference with `pm_runtime_put_sync()`.
- No use of `pm_runtime_resume_and_get()` or `pm_runtime_get_noresume()` remains in A2.

This is a source-level correction only. The previous ordered-apply success was for the earlier A2 blob and does **not** validate this corrected blob. A new ordered patch check, changed-object compile and full fixed-source build are required against commit `1bf2f813329d1d2a38ddae661583c23efff57c76`. No hardware action is authorized by this correction.


### Corrected A2 validation update — 2026-11-30

For corrected A2 commit `1bf2f813329d1d2a38ddae661583c23efff57c76`:

- Ordered patch applicability run #19: **PASS** — [GitHub Actions](https://github.com/njosd/panther-x2-armbian/actions/runs/46358998467).
- AArch64 changed-object compile run #5: **PASS** — [GitHub Actions](https://github.com/njosd/panther-x2-armbian/actions/runs/46358998446).
- Full ARM64 kernel build run #7: **PENDING** at the time of this update — [GitHub Actions](https://github.com/njosd/panther-x2-armbian/actions/runs/46358998489).

The earlier full-kernel run #6 targets commit `9c59c433`, which predates the final A2 runtime-PM API correction; its result must not be used to validate the current A2. The final full-kernel run is queued separately and must complete against `1bf2f813`.

No TF image is authorized or prepared by this validation update. No Panther hardware was accessed.


### Final full-kernel build result — run #7 PASS (2026-11-30)

The final fixed-source full ARM64 kernel build for corrected A2 commit `1bf2f813329d1d2a38ddae661583c23efff57c76` completed successfully.

- Workflow run #7: [46358998489](https://github.com/njosd/panther-x2-armbian/actions/runs/46358998489), conclusion **success**.
- Job `build` (ID `141654490006`): **success**; all 11 substantive steps completed successfully.
- Exact Linux source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.
- Ordered patch series A1 → B → A2 → A3: applied successfully.
- Complete ARM64 kernel `Image`: built successfully; file identification reports an ARM64 boot executable, little-endian, 4K pages.
- Frozen G4-P1 kernel config input SHA256: `c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`.
- Merged G5-A1 kernel config SHA256: `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`.
- Reused G4-P1 Panther X2 DTB SHA256: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`; the DTB audit passed.
- DTB state audit: GMAC1 disabled; IO domains okay; eMMC and TF hosts okay; SDIO disabled. The wired STMMAC/Rockchip driver is built-in, but the disabled GMAC1 DTB node prevents its runtime probe in this artifact.
- Build manifest and `SHA256SUMS` generated successfully.
- Evidence artifact `panther-x2-g5-a1-full-kernel-build-evidence`: uploaded successfully, artifact ID `15351046596`, size 218,834,384 bytes; uploaded ZIP SHA256 `7dd23c3fcf200971f3f396ebf04fde56ccd5d3dbee75018886f447223c917322`.
  [Download from GitHub Actions](https://github.com/njosd/panther-x2-armbian/actions/runs/46358998489)

This closes the CI full-build gate for the exact corrected A2 commit. It does **not** validate boot on Panther X2, enable or probe GMAC, activate MDIO/PHY, open the network interface, start DMA, or prove physical TX. The uploaded artifact is build evidence, not a flash-ready TF image. No TF/eMMC writes or hardware access occurred.

### Updated validation ladder

- Ordered patch applicability: **PASS** (run #19).
- AArch64 changed-object compile: **PASS** (run #5).
- Full ARM64 kernel Image build against corrected A2: **PASS** (run #7).
- Frozen G4-P1 DTB audit and GMAC-disabled boundary: **PASS** (run #7).
- Build manifest, checksums and evidence upload: **PASS** (run #7).
- Panther X2 TF boot using this newly built Image: **NOT TESTED**.
- GMAC staged probe / MDIO / PHY / interface / DMA / TX: **NOT STARTED**.
- Physical TX delivery: **NOT VERIFIED**.

Next step is artifact-content inspection and preparation of a clearly labelled SU08G-only PREPARE-ONLY image package, with no physical media write. Any device-side test remains a separate, explicitly authorized step.


### G5-A1 evidence artifact offline inspection and SU08G package gate — 2026-11-30

Downloaded artifact ID `15351046596` from full-kernel run #7 and independently inspected the ZIP:

- ZIP archive integrity: PASS.
- Outer artifact SHA256: `7dd23c3fcf200971f3f396ebf04fde56ccd5d3dbee75018886f447223c917322`, matching the GitHub artifact digest.
- All 14 entries listed in `output/SHA256SUMS`: PASS.
- `output/Image`: 33,081,856 bytes; identified as ARM64 boot executable, little-endian, 4K pages.
- Frozen DTB SHA256: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`, matching the audited G4-P1 DTB.
- The G5-A1 artifact intentionally contains the new Image, kernel config, System.map/vmlinux, DTB, source/build manifests and logs; it does not contain the bootloader or initramfs. The packaging workflow obtains those support files from the frozen G4-P1 PREPARE-ONLY artifact.

The existing workflow `.github/workflows/package-panther-x2-g5-a1-tf-image.yml` was inspected. It already references the correct G5-A1 full-kernel run ID `46358998489` and the correct frozen G4-P1 support run ID `46274025751`. An earlier conversational statement that it referenced an old G5 run ID was incorrect; no stale run ID was found.

The workflow was strengthened in commit `59266f1236c49d99303fd539aa2c0d62b1135daf` to compare every current branch patch SHA256 with the G5-A1 source lock and verify the kernel.config hash against its Kconfig manifest before packaging. This commit triggered package workflow run #5:
https://github.com/njosd/panther-x2-armbian/actions/runs/46363753446

At report time, run #5 was queued/pending; no package artifact had yet been produced. Packaging remains PREPARE-ONLY: it assembles a disk image in the GitHub runner, performs filesystem/image verification, and uploads an artifact. It does not write any physical TF or eMMC. The package's presence does not authorize flashing or booting.

The planned image geometry is the already documented SU08G target: 7,948,206,080 bytes, 512-byte sectors, GPT PANTHER_BOOT ext4 partition from LBA 32768 to 15523806, with JP-TvBox U-Boot proper at raw LBA 16384. The image reuses the G4-P1 uInitrd and boot scripts, and the exact frozen DTB; only the kernel Image is replaced by the G5-A1 build. GMAC1 remains disabled by DTB.

No hardware was accessed; no TF/eMMC write, reboot, GMAC probe, MDIO activation, interface open, DMA start or packet transmission occurred.


### G5-A1 SU08G PREPARE-ONLY image package — Run #5 PASS (2026-11-30)

The package workflow completed successfully on commit `59266f1236c49d99303fd539aa2c0d62b1135daf`.

- Workflow run #5: [46363753446](https://github.com/njosd/panther-x2-armbian/actions/runs/46363753446), conclusion **success**.
- The workflow verified the exact G5-A1 source lock, all four patch hashes, merged kernel config hash, frozen G4-P1 boot-support checksums, unchanged G4-P1 DTB, and the GMAC1-disabled boundary.
- The workflow assembled the SU08G image with the G5-A1 Linux 6.18.63 Image and frozen G4-P1 uInitrd, boot scripts, DTB and JP-TvBox U-Boot proper.
- Workflow image checks completed: GPT validation, ext4 filesystem check, U-Boot raw-LBA readback SHA256, read-only partition remount and file comparisons, raw-image SHA256, gzip integrity test, and decompressed-image SHA256 equality.
- Uploaded artifact: `panther-x2-g5-a1-SU08G-Etcher-image-PREPARE-ONLY`, artifact ID `15350539726`, artifact ZIP size 14,709,657 bytes, GitHub digest `sha256:2bc116118d8ac2633e04b0073e12cb3b8ed5fc02bfd53dacdc312577a27c3049`. [Artifact](https://github.com/njosd/panther-x2-armbian/actions/runs/46363753446/artifacts/15350539726)
- Retention expiry reported by GitHub: 2026-12-30.

**Important distinction:** these checks passed inside the GitHub workflow. The downloaded artifact ZIP has not yet had an independent offline content audit in the local analysis environment. Do not treat workflow-side validation as a substitute for that separate delivery audit.

The image manifest explicitly records `physical_media_writes=none`, `hardware_access=none`, `hardware_boot=not_performed`, and `flash_authorization=not_granted` at package-build time. The user's later explicit authorization permits the SU08G-only write and boot after the independent artifact audit passes; it does not authorize touching the 64GB SN64G card or writing eMMC.

The image's documented boot chain begins with the existing eMMC SPL, then loads JP-TvBox U-Boot proper from raw LBA 16384 on the TF image. No eMMC bootloader modification is part of this package. GMAC1/MDIO/RTL8211F remain disabled; no PHY probe, network interface activation, DMA or packet TX is enabled.

**Next gate:** independently inspect the downloaded artifact ZIP and its internal manifest/checksums, then verify the decompressed image geometry and GPT/filesystem contents. Only after those checks pass should the authorized SU08G write be performed. No physical media has been written and no hardware boot has occurred.


## 17. Cross-patch safety review against fixed source — 2026-11-30

A read-only review compared the current A1/B/A2/A3 patch files with the exact fixed source commit
`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.
This review does not constitute patch application, compilation or hardware validation.

### 17.1 Blocking gap: GRF rollback does not cover the complete powerup transaction

The current B patch snapshots and restores CON0/CON1 only when its own GRF write/readback sequence fails. It does not retain the snapshot as pending state for failures in later A2 stages.

In the fixed `rk_gmac_powerup()` sequence, the later stages include:
1. `rk_phy_powerup()` / `regulator_enable(phy-supply)`;
2. glue runtime-PM reference acquisition;
3. integrated-PHY callback where applicable.

If the GRF callback succeeds and a later regulator or PM acquisition fails, current A2 unwinds regulator/clocks but does not restore the successful GRF changes. This conflicts with the already-recorded complete-transaction requirement in the 2026-11-29 Patch A/B cross-audit.

Required correction:
- B must retain a per-transition snapshot and mark GRF configuration pending after prepare/readback.
- A2 must commit only after every applicable powerup stage succeeds.
- Any later powerup failure must restore all fields attempted by this transition and read them back.
- A failed rollback must set a persistent fault state and prohibit automatic probe retry.
- Do not restore the committed initial-probe GRF values during ordinary remove or suspend; rollback only the current uncommitted transition.

### 17.2 B rollback is not yet verified

The current B patch attempts reverse-order masked restoration of CON1 then CON0, but does not read either register back after restoration. It therefore cannot distinguish successful recovery from a failed or partial rollback.

Add rollback readback verification for every owned field. Preserve both the original operation error and any rollback/readback error in diagnostics. A rollback failure must be a hard fault, not a successful recovery.

### 17.3 A3 omits the previously required pm_runtime_set_active() error path

The fixed source returns an integer from `pm_runtime_set_active(device)`. The current A3 patch leaves its return value unchecked and proceeds to `pm_runtime_enable()` and MDIO/PCS/phylink/netdev setup.

This conflicts with the explicit requirement in the 2026-11-29 cross-audit §24.2. A3 must:
- check `pm_runtime_set_active()`;
- on failure, balance only the core probe reference acquired by `pm_runtime_get_noresume()`;
- not call `pm_runtime_disable()` if this probe has not enabled runtime PM;
- not release the separate Rockchip glue PM reference.

### 17.4 A2 suspend/resume behavior does not match its status description

The current A2 patch changes powerup/powerdown ownership flags, but does not change `rk_gmac_suspend()` or `rk_gmac_resume()`. In the fixed source, suspend ignores the return from `rk_gmac_powerdown()`, and resume ignores the return from `rk_gmac_powerup()`, then both return success.

The status text claiming that suspend/resume now propagate errors is therefore premature. Either implement and verify the specified error propagation/state handling, or explicitly defer system-suspend behavior and do not claim it is fixed. The probe-only gate itself does not invoke suspend.

### 17.5 Transition serialization is not implemented

The existing cross-audit specifies serialization of powerup, powerdown, suspend, resume and exit state transitions. The current A2 patch adds boolean ownership flags but no transition mutex. This must be reviewed before claiming the patch is a generally safe lifecycle state machine. It is not necessary to expand the current hardware test into suspend/resume; the probe-only candidate must nevertheless avoid concurrent or duplicate cleanup paths.

### 17.6 Runtime-PM API semantics confirmed

The fixed 6.18.63 `pm_runtime_get_sync()` API increments the usage counter even when it returns an error. The A2 draft's explicit `pm_runtime_put_noidle()` for negative errors other than the expected disabled-runtime-PM `-EACCES` is consistent with that API contract; the `-EACCES` case represents the glue reference acquired before STMMAC enables runtime PM and must remain accounted for.

The fixed `pm_runtime_put_sync()` decrements the usage counter even if it returns an error. Cleanup code must therefore distinguish a dropped usage reference from successful runtime suspend; it must not blindly repeat a put because the return value was negative.

### 17.7 Hardware gate remains HOLD

In addition to the patch gaps above:
- exact G5-A1 DTB with GMAC parent enabled and MDIO/PHY children disabled has not been built or mechanically diffed against frozen G4-P1 DTB;
- the four patches have not been proven applicable to the fixed source and have not passed compiler/build validation;
- the shared RK809 SWITCH_REG1 / `vcc_3v3` provider is used by eMMC VMMC and GMAC PHY supply. Existing regulator-core semantics support separate consumer references, but actual eMMC consumer lifetime/reference state has not been captured. The probe gate must retain the pre/post eMMC and `vcc_3v3` read-only observations and STOP conditions already specified; do not use PMIC/register writes or regulator control operations to obtain a count.

**Decision: G5-A1 hardware probe remains HOLD.** This does not revoke the user's previously recorded scope authorization; it means the technical prerequisites for exercising that scope are not yet satisfied. No device command, build, artifact, TF write, reboot, GMAC probe, MDIO activation, interface open, DMA or TX was performed in this review.

### Next implementation order

1. Extend B's GRF snapshot into a prepare/commit/rollback transaction spanning the complete A2 powerup.
2. Add rollback readback and fault-state handling.
3. Correct A3's `pm_runtime_set_active()` failure path.
4. Correct or explicitly defer A2 suspend/resume error handling and add transition serialization before claiming general lifecycle safety.
5. Only then run the fixed-source patch applicability check and build; separately construct and mechanically diff the exact G5-A1 DTB.
6. Re-evaluate the shared-supply/eMMC observation gate before any hardware probe.


## 18. Scope correction — positive-impact-first execution policy (2026-11-30)

This section clarifies the execution priority and supersedes any interpretation of §17 that all listed lifecycle concerns must be fixed before the project can advance.

### 18.1 Primary purpose of the current patch series

The immediate objective of A1/B/A2/A3 is deliberately narrow: make the 6.18 Rockchip GMAC path capable of a controlled **probe/register-only** stage while keeping MDIO and PHY disabled, the network interface DOWN, and avoiding PHY attach, DMA start and packet traffic.

The intended positive effects are:
1. Allow the GMAC platform driver to probe and register a netdev without requiring MDIO/PHY activation.
2. Apply the required RK3566/RK3568 GRF route and clock/power sequencing so the MAC glue can reach a valid initialized state.
3. Correct the runtime-PM acquisition order for the pre-runtime-PM and post-runtime-PM phases, avoiding use of an incompatible resume/get sequence before the core enables runtime PM.
4. Keep the device at a passive boundary: netdev registered but DOWN; no PHY link negotiation, no DMA queues started by interface-up, and no TX/RX traffic.

These are the positive outcomes to prove. A source-level call-order review is supporting evidence, not proof of hardware behavior. The staged hardware observations must establish each outcome separately.

### 18.2 Immediate fix criteria

Only make a code change now when all three are true:
- a concrete 6.18 behavior or source-level defect is identified;
- the proposed change has a clear positive effect on the probe/register-only objective;
- the change can be isolated and validated without bundling unrelated lifecycle cleanup.

Keep the patch set minimal. Change one variable at a time, preserve the known-good G5-A1 baseline and rollback artifact, and avoid copying broad legacy driver code or expanding into unrelated subsystem audits.

### 18.3 Concerns from §17 retained as deferred records, not current project gates

The following remain recorded for later review, but are **not blanket prerequisites** for the immediate probe/register-only milestone:
- whole-powerup GRF rollback coverage for failures occurring after the GRF callback;
- rollback readback verification and explicit unknown-state/fault handling;
- complete glue/core runtime-PM reference accounting across every rare failure and remove path;
- `pm_runtime_set_active()` failure-path cleanup review;
- system suspend/resume error propagation;
- serialization of all lifecycle transitions;
- exhaustive remove, retry, and concurrent-transition behavior.

These items should be promoted into the active patch only if the current narrow objective depends on them, a concrete failure is reproduced, or the next stage would otherwise be unsafe. Do not redesign the entire driver lifecycle preemptively.

### 18.4 Staged progression and stop boundary

Proceed in this order:
1. Re-check the positive-effect path and identify the smallest necessary patch delta.
2. Apply only that delta to the isolated Project A branch.
3. Run patch applicability, focused diff review and build validation.
4. Build a candidate DTB that enables only the GMAC parent while MDIO and PHY child nodes remain disabled; mechanically compare it with the frozen G4-P1 DTB.
5. Review the shared-supply observation/stop boundary already documented.
6. Advance to the already scoped hardware probe/register-only stage when its direct prerequisites pass.
7. Keep interface DOWN. Do not enter PHY attach/link, interface UP, DMA, RX or TX in this milestone.

The existing §17 findings remain valid observations about additional robustness work. The prior blanket **HOLD** is narrowed: it means no hardware action until the minimal positive-impact candidate is built and its direct prerequisites pass; it does not mean every deferred lifecycle concern must be completed first.

No source code, device configuration, TF/eMMC contents or running hardware state was changed by this scope correction.


## 30. Positive-impact-first probe boundary correction (2026-11-30)

This entry records the current narrow execution decision and corrects the earlier conversational fixed-link proposal.

### 30.1 DTB design: do not add fixed-link

The G5-A1 candidate must be derived from the exact frozen G4-P1 DTB and change only:

- `/ethernet@fe010000/status`: `disabled` → `okay`.

Preserve unchanged:

- existing `phy-handle` reference;
- `/ethernet@fe010000/mdio/status = "disabled"`;
- `/ethernet@fe010000/mdio/ethernet-phy@0/status = "disabled"`;
- `phy-supply`, clocks, resets, pinctrl, GRF phandles, RGMII mode/delays and every unrelated node/property.

Do **not** add a `fixed-link` child or remove `phy-handle`. The fixed-source audit in §27 establishes that the disabled MDIO child is still found by the STMMAC OF parser; `of_mdiobus_register()` returns `-ENODEV` for the disabled bus and STMMAC deliberately treats that as “MDIO bus is disabled”. Keeping the `phy-handle` avoids the legacy no-MDIO-description scan path. PHY attachment is reached from `stmmac_open()`, not netdev registration; with the interface kept DOWN, no PHY attach/link negotiation is entered. Adding fixed-link would change phylink mode unnecessarily and is not part of the intended isolation design.

### 30.2 What the probe-only stage actually exercises

Enabling the GMAC parent is not a passive DT parse. The fixed call chain performs:
- Rockchip bulk clock enable;
- RK3568 interface selector and CON0/CON1 GRF configuration;
- `phy-supply` regulator consumer enable;
- glue runtime-PM usage-reference acquisition;
- MAC/AHB reset operations;
- MAC capability-register reads and netdev registration.

It does not initialize the DMA engine unless the netdev open path is entered. Therefore the interface must remain DOWN; no `ip link set up`, no MDIO/PHY access, no DMA start and no packet traffic.

### 30.3 Positive-impact-first patch disposition

The corrected A2 state-aware `pm_runtime_get_sync()` implementation is the current patch version. Its expected `-EACCES` during the initial pre-core runtime-PM-disabled glue-init phase is intentionally retained as the glue-owned usage reference; other negative results balance the incremented reference before unwinding. This is distinct from the earlier rejected unconditional `pm_runtime_resume_and_get()` draft.

For this probe/register-only milestone, retain the narrowly relevant A1/B/A2/A3 changes and do not expand into broad lifecycle redesign. Record, but defer unless the immediate objective or observed result makes them necessary:
- B rollback readback and rollback coverage for failures after the GRF callback;
- A3 `pm_runtime_set_active()` failure handling;
- rare remove/retry/concurrent transition behavior;
- full suspend/resume error propagation and transition serialization.

B's local rollback remains best-effort and is not proof of restored hardware state. Any actual GRF/regmap error, failed probe, unexpected regulator/eMMC state change, warning/oops/panic or unexplained persistent state must stop the session; do not attempt an in-session retry.

### 30.4 Existing evidence and next build-only action

Reused evidence:
- Corrected A2 patch set: ordered applicability PASS (run `46358998467`), changed-object compile PASS (run `46358998446`), full ARM64 Image build PASS (run `46358998489`).
- The resulting G5-A1 Image booted from SU08G with the frozen G4-P1 DTB while GMAC remained disabled; passive boundary audit confirmed eMMC/TF identities and no GMAC platform device.
- G4-P1 already established eMMC DF4032 at HS200 and `vcc_3v3` enabled. Its consumer count was not captured. Regulator-core aggregate reference semantics support separate eMMC and GMAC consumer references, but the actual before/after count remains unobserved.

Next action: create a separate **PREPARE-ONLY** candidate DTB by changing only the GMAC parent status as specified in §30.1, then mechanically verify the flattened-tree diff against the exact frozen G4-P1 DTB. Do not rebuild or alter the kernel, initramfs, boot script, bootloader or storage nodes. Package only after the DTB diff and hashes pass. The already-scoped G5-A1 probe-only authorization remains limited to a single observation session; no interface open, MDIO/PHY activation, DMA, TX/RX or persistent-storage writes are included.

No device was accessed and no physical media was written while preparing this review entry.


## 31. G5-A1 DTB-only candidate workflow prepared (2026-11-30)

### 31.1 Frozen source artifact independently inspected

Downloaded and inspected the existing G5-A1 full ARM64 kernel build artifact:
- Actions run: `46358998489`
- Artifact ID: `15351046596`
- Artifact name: `panther-x2-g5-a1-full-kernel-build-evidence`
- Artifact ZIP size: 218,834,384 bytes.
- Kernel source: `aee4e352a15d636cbc484f56819c6e59474dfd9f`.
- Patch series: A1/B/A2/A3; manifest says patch applicability PASS.
- Kernel Image SHA256: `97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`.
- Kernel config SHA256: `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`.
- Reused G4-P1 DTB SHA256: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`.
- Frozen G4-P1 base DTB: `/ethernet@fe010000` disabled; MDIO and PHY children disabled; RGMII/input/phy-handle/phy-supply retained.
- Artifact manifest says no hardware access and no physical TF/eMMC writes.

The G4-P1 DTB-only artifact from run `46271031596` / artifact `15314067627` was also downloaded. Its internal SHA256SUMS all verify; its candidate DTB hash is the same `f61ec741...` recorded by the G5-A1 build manifest. This confirms the exact frozen base DTB identity across the two artifacts.

### 31.2 New isolated DTB-only workflow

Added `.github/workflows/build-panther-x2-g5-a1-dtb-only.yml`:
- Workflow source commit: `66e3fcb57c83a4e6ec276eafcc5fb1b6d8f0c1fe`.
- Branch: `project-a-g5-a1-safety`.
- Input: exact G5-A1 kernel build run ID, default `46358998489`.
- Reuses the already-built patched G5-A1 Image/config; does not rebuild the kernel.
- Verifies the input artifact's complete SHA256SUMS, source commit, A1/B/A2/A3 applicability manifest and frozen DTB hash.
- Copies the exact G4-P1 DTB and changes only `/ethernet@fe010000/status` from `disabled` to `okay`.
- Preserves `phy-handle`, `phy-supply`, RGMII/input properties, clocks, resets, pinctrl, GRF references, MDIO disabled, RTL8211F child disabled; adds no fixed-link.
- Includes a binary-FDT semantic parser requiring the sole property delta to be exactly the GMAC1 parent status change.
- Emits candidate hashes, manifest, decompiled DTS and diff as a DTB-only artifact.
- No hardware access or physical media writes.

A source-pin typo in the initial workflow draft was caught during review and corrected before any run: the exact 40-character kernel commit is `aee4e352a15d636cbc484f56819c6e59474dfd9f`.

### 31.3 Current status / next action

- **PASS:** existing G5-A1 full kernel build artifact independently inspected.
- **PASS:** embedded Image/config/DTB hashes and manifests agree with the frozen G4-P1 base.
- **PASS:** new DTB-only workflow committed and source-pin corrected.
- **NOT YET RUN:** the new workflow has not been dispatched; no candidate DTB output/hash or semantic diff result exists yet.
- **NOT AUTHORIZED BY THIS WORKFLOW:** no physical TF write, boot, GMAC probe, MDIO/PHY attach, interface UP, DMA or TX.

Next action: manually dispatch the new `build-panther-x2-g5-a1-dtb-only.yml` workflow on `project-a-g5-a1-safety` with run ID `46358998489`. Review its semantic diff and artifact hashes before considering any PREPARE-ONLY boot package. The previously scoped G5-A1 single-session probe authorization does not bypass this artifact review or the shared-supply/eMMC before/after observation gate.


## 32. DTB-only workflow run #46378390955 failure diagnosis and correction (2026-11-30)

Run: `46378390955`; job: `141711310057`.

### Verified job results

- Frozen G5-A1 input artifact download: PASS.
- All source artifact SHA256SUMS: PASS.
- Frozen source commit, patch series and DTB hash checks: PASS.
- Candidate copy and one-property `fdtput`: PASS.
- Binary FDT semantic comparison: PASS; the sole property delta is exactly `/ethernet@fe010000/status`, `disabled` → `okay`.
- Decompilation and textual DTS diff gate: PASS; exactly one removed and one added status line.
- Manifest generation: FAIL.
- Artifact upload: SKIPPED; run produced no downloadable artifact.

Exact failure:
`line 110: EXPECTED_BASE_DTB: unbound variable`.

Root cause: `EXPECTED_BASE_DTB` was defined in the preceding GitHub Actions step, but each `run:` step starts a separate shell. The candidate step uses `set -u`, so the unset variable caused failure only when emitting the manifest. This is a workflow variable-scope defect, not a DTB semantic or kernel build failure.

### Correction committed

Workflow file:
`.github/workflows/build-panther-x2-g5-a1-dtb-only.yml`

Correction commit:
`bd02104dd1823c46f6bbf6ab37a9dcd7ab38e6f4`

The exact frozen base DTB SHA256 is now defined again inside the candidate-generation step, before it is used in the manifest. No DTB logic, semantic comparator, kernel artifact, source commit pin, or hardware behavior was changed.

### Current status

- DTB transformation and semantic checks: PASS in run #46378390955.
- Manifest and SHA256SUMS generation after correction: NOT YET RUN.
- Candidate artifact: NOT YET UPLOADED / NOT AVAILABLE.
- No physical media write, boot, probe, MDIO/PHY activation, interface UP, DMA or TX.

Next action: manually start a **new** workflow run from branch `project-a-g5-a1-safety`, input run ID `46358998489`. Do not rerun the failed job from run #46378390955 because GitHub reruns use the original workflow revision and would repeat the old variable-scope defect. Review the new run's successful manifest, SHA256SUMS and uploaded artifact before preparing any TF boot package.


## 33. G5-A1 DTB-only candidate workflow PASS and independent artifact audit (2026-11-30)

### 33.1 Workflow result

- Actions run: `46379061043`
- Job: `141713499740`
- Job conclusion: SUCCESS.
- Artifact ID: `15358250798`
- Artifact name: `panther-x2-g5-a1-gmac-parent-enabled-dtb-only`
- Artifact size: 12,476,127 bytes.
- Artifact ZIP SHA256: `85c66ee1ce331e805ad97bdcc8811a8c154a1cb1e8c24c295cb8cbae9932fde1`.

All steps passed: frozen source artifact download, source SHA256SUMS, pinned source/patch/DTB checks, candidate DTB mutation, binary FDT semantic comparison, decompiled DTS diff, manifest generation, candidate SHA256SUMS, artifact upload.

### 33.2 Independent artifact download and checks

Downloaded the candidate artifact, the original G4-P1 DTB-only artifact (`15314067627`) and the G5-A1 full kernel artifact (`15351046596`) into the review environment. Verified SHA256SUMS in both the candidate and G4-P1 artifacts.

Candidate package contains 10 files: Image, kernel.config, candidate DTB, three manifests, SHA256SUMS, base/candidate DTS and diff. It does not contain a boot script, initramfs or a flashable disk image.

Candidate artifact ZIP digest independently matches the Actions upload log:
`85c66ee1ce331e805ad97bdcc8811a8c154a1cb1e8c24c295cb8cbae9932fde1`.

Candidate file hashes:
- Image: `97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`.
- kernel.config: `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`.
- Base G4-P1 DTB: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`.
- Candidate DTB: `31a47eae8a5a09df6959884224f0fddfbc2906a08f9b0d402aabbdddd6de20a0`.

Independent byte-for-byte comparison confirms candidate Image and kernel.config exactly match the G5-A1 full-kernel source artifact. An independent binary-FDT parser compared every node and property against the exact G4-P1 DTB and found exactly one delta:
`/ethernet@fe010000/status: disabled -> okay`.

Independent structural assertions also PASS:
- GMAC1 `phy-handle` and `phy-supply` remain present.
- `phy-mode=rgmii`, `clock_in_out=input` unchanged.
- MDIO bus remains disabled.
- `ethernet-phy@0` (RTL8211F) remains disabled.
- No fixed-link node added.
- Node set and every node's property-name set are unchanged.

### 33.3 Exact stage boundary

**G5-A1 kernel + DTB candidate artifact: PASS and independently audited.**

This is not yet a PREPARE-ONLY boot package. It has no boot script/initramfs and is not a flashable image. No physical media was written; no Panther device was accessed; no boot, GMAC probe, MDIO/PHY attach, interface UP, DMA or TX was performed.

### 33.4 Next safe action

Prepare a separate **PREPARE-ONLY** package by reusing the exact G5-A1 Image and audited candidate DTB, while preserving the already validated G4-P1 boot script/initramfs/bootargs and partition packaging where applicable. Before packaging, inspect and identify the exact known-good G4-P1 runtime package artifact and its hashes; do not reconstruct or casually alter boot metadata. Include a package manifest and complete SHA256SUMS, then independently inspect the package contents. This remains a preparation-only operation: no write to SU08G, SN64G or eMMC and no device reboot. After the package is reviewed, separately re-check the single-session probe stop conditions and shared `vcc_3v3`/eMMC observation plan before physical execution.


## 34. G5-A1 SU08G image workflow updated to consume the audited GMAC-parent DTB candidate (2026-11-30)

### 34.1 Pinned source artifacts

The packaging workflow now pins all three exact inputs:

- G5-A1 kernel run `46358998489`, artifact ID `15351046596`, artifact ZIP SHA256 `7dd23c3fcf200971f3f396ebf04fde56ccd5d3dbee75018886f447223c917322`.
- G5-A1 GMAC-parent DTB candidate run `46379061043`, artifact ID `15358250798`, artifact ZIP SHA256 `85c66ee1ce331e805ad97bdcc8811a8c154a1cb1e8c24c295cb8cbae9932fde1`, candidate DTB SHA256 `31a47eae8a5a09df6959884224f0fddfbc2906a08f9b0d402aabbdddd6de20a0`.
- Frozen G4-P1 runtime support run `46274025751`, artifact ID `15314962736`, artifact ZIP SHA256 `c694aa6d38f2c0a469c1c304c174b8b79a6b327f16e9c3679805284dda6d46ff`.

### 34.2 Workflow changes committed

File: `.github/workflows/package-panther-x2-g5-a1-tf-image.yml`

- Downloads the independently audited G5-A1 DTB-only candidate separately from the kernel build and G4-P1 runtime support artifacts.
- Verifies the candidate artifact's internal SHA256SUMS, source run/artifact names, pinned kernel source commit, and candidate manifest assertions.
- Verifies candidate Image and kernel.config are byte-identical to the G5-A1 kernel artifact.
- Verifies the frozen G4-P1 base DTB hash, then independently parses both binary FDTs and requires exactly one semantic change: `/ethernet@fe010000/status: disabled -> okay`.
- Requires MDIO and RTL8211F PHY to remain disabled; verifies RGMII and input clock mode; retains the G4-P1 boot script, initramfs, boot command and U-Boot proper.
- Uses the candidate DTB in the assembled TF image; updates TEST-INFO and final manifest to state the G5-A1 probe-only boundary and records all source artifact IDs and archive digests.
- Corrects the Python FDT parser NUL terminator literals so the binary semantic comparison searches for actual NUL bytes.

Workflow edits were committed sequentially on `project-a-g5-a1-safety`:
- `85869d5c49e11a2b974124d776329e6031cca9af` — initial candidate DTB input and semantic gate.
- `85aaef6bb80b465ed6f4875ff939b60bec5331a1` — correct FDT NUL-byte parsing.
- `3ad8f865f4e71cf3fbe5b35de795799f449827fa` — pin source artifact IDs and archive digests in final manifest.

### 34.3 Current exact status

- Workflow source updated: **COMMITTED**.
- G5-A1 kernel artifact and candidate DTB source identities: **PINNED**.
- Candidate semantic comparison and image packaging logic: **ADDED; pending GitHub Actions execution**.
- New G5-A1 PREPARE-ONLY image artifact: **NOT YET VERIFIED / NOT YET AVAILABLE**.
- Independent audit of the newly assembled full image: **NOT YET RUN**.
- Physical media write, Panther boot and runtime probe: **NOT PERFORMED**.

The workflow is configured to run on a push to this branch when this workflow file changes. The resulting Actions run must be located and inspected; do not infer success from the commits alone. Once it completes, independently inspect its logs and artifact before any write to SU08G. SN64G and eMMC remain strictly excluded.


## 35. G5-A1 SU08G full image package and independent audit PASS (2026-11-30)

### 35.1 Candidate-aware TF image packaging

Packaging workflow: `.github/workflows/package-panther-x2-g5-a1-tf-image.yml`

- Actions run: `46383369668`
- Job: `141727873121`
- Conclusion: SUCCESS.
- Artifact ID: `15360485247`
- Artifact name: `panther-x2-g5-a1-SU08G-Etcher-image-PREPARE-ONLY`
- Artifact size: 14,706,354 bytes.
- Artifact ZIP SHA256: `cf910db4b10dc2f888d86719cd5c96f6fff2dd824027795e78210059d392b8e1`

The workflow consumed the exact pinned G5-A1 kernel, independently audited G5-A1 GMAC-parent-enabled DTB candidate, and frozen G4-P1 boot support artifacts. It replaced only the DTB in the G4-P1 boot payload; Image, uInitrd, boot.scr, boot.cmd and JP-TvBox U-Boot proper were taken from their pinned source artifacts. The package workflow passed source artifact validation, candidate DTB semantic comparison, GPT/ext4 image assembly, U-Boot LBA write/readback, read-only filesystem content comparison, compressed/raw hash agreement and final SHA256SUMS checks.

### 35.2 Independent full-image audit

Independent audit workflow: `.github/workflows/audit-panther-x2-g5-a1-tf-image.yml`

- Actions run: `46385560543`
- Job: `141735353897`
- Conclusion: SUCCESS.
- Audit artifact ID: `15359079753`
- Audit artifact name: `panther-x2-g5-a1-SU08G-independent-audit`
- Audit artifact ZIP SHA256: `bcdb8a68a456cd9e218939c27c9969acd7d9ddd77da269045c45f2cdb80f57aa`

The independent job downloaded the packaged image and all three pinned source artifacts again. GitHub's artifact downloader reported archive SHA256 digests matching the pinned values for the package, G5-A1 kernel, G5-A1 DTB candidate and G4-P1 runtime support artifacts.

Independent checks all PASS:

- Package artifact SHA256SUMS.
- gzip integrity and compressed image SHA256: `56e4c4e1549525ae63987500c7cf2ca87d52bc42bf024e3f5e560ee7cf54126c`.
- Decompressed raw image exact size: `7,948,206,080 bytes`.
- Raw image SHA256: `7e637d129e1c84bdd0f704f64eaa286d3fae2f12f14c0abf52c6d344eb7d384f`.
- GPT primary/backup verification: `sgdisk -v` reported no GPT problems.
- Partition 1: `PANTHER_BOOT`, ext4, start LBA `32768`, end LBA `15523806`.
- ext4 `e2fsck -fn`: all five passes completed; filesystem content and all six packaged file hashes matched the independent file list.
- Packaged Image, candidate DTB, uInitrd, boot.scr and boot.cmd byte-compare against their respective pinned source artifacts.
- U-Boot proper at raw LBA `16384`: byte-for-byte comparison and SHA256 match against frozen G4-P1 JP-TvBox U-Boot proper.
- Candidate DTB: GMAC1 parent `okay`; MDIO and RTL8211F PHY `disabled`; RGMII and input clock mode preserved.
- Independent binary FDT comparison of every node/property against the G4-P1 base DTB found exactly one semantic delta: `/ethernet@fe010000/status: disabled -> okay`.

Non-blocking geometry note: `sgdisk -v` also emitted its standard caution that the partition end is not on a 2048-sector boundary (it did not report a GPT integrity problem). The exact previously specified SU08G geometry is retained; no partition geometry change is introduced in this stage. Revisit only if encrypted-disk alignment becomes a requirement.

### 35.3 Exact stage boundary

**G5-A1 PREPARE-ONLY full image: PACKAGED and INDEPENDENTLY AUDITED — PASS.**

This is a disk-image validation result, not a hardware result. No physical media write, Panther boot, runtime probe, MDIO/PHY attach, interface UP, DMA or TX occurred in these workflows.

Next action: verify the current Mac disk identity and capacity, identify the SU08G device number, present that exact device number for the user's final confirmation, and only then write the already audited image. SN64G and eMMC remain strictly excluded. After writing, proceed through the existing G5-A1 probe-only runtime gate; do not enable MDIO/PHY, interface UP, DMA or TX in G5-A1.


## 36. 2026-11-30 G5-A1 single-session runtime validation — PASS

User-provided UART/runtime observations from the candidate-aware SU08G image establish the following:

- Linux 6.18.63 booted successfully into the RAM-only passive observation shell on Panther X2; all four CPUs and 4 GiB RAM were detected.
- Linux MMC enumeration confirms `mmcblk0` is the DF4032 eMMC (29.1 GiB) and `mmcblk1` is the SU08G TF (7.40 GiB). Neither persistent filesystem was mounted by `/init`; no block-device write was requested or observed.
- The G4-P1 IO-domain DT node exists with `status=okay` and all nine supply phandles. PMUGRF syscon `fdc20000.syscon` and child `fdc20000.syscon:io-domains` exist; the child is bound to `rockchip-iodomain`.
- Runtime DT reads confirm `/ethernet@fe010000/status = okay` and `/ethernet@fe010000/mdio/status = disabled`.
- GMAC platform device `fe010000.ethernet` is bound to `rk_gmac-dwmac`. Its OF compatible values are `rockchip,rk3568-gmac` and `snps,dwmac-4.20a`.
- Kernel probe logs report RGMII/input-clock configuration, MAC User ID `0x30`, Synopsys ID `0x51`, DWMAC4/5 and DMA hardware capability registers, and end with `MDIO bus is disabled`.
- `/sys/class/net/eth0` exists and points to `fe010000.ethernet/net/eth0`; interface state is `down`, flags `0x1002`. No interface-UP action was taken.
- Reading `/sys/class/net/eth0/carrier` returned `Invalid argument`. With MDIO/PHY disabled this is not evidence of a physical link failure and is not used as a pass/fail criterion.
- The initial read-only shell command batch contained unavailable BusyBox applets (`tr`, `grep`, `printf`, `[]); those command errors are environment/tooling limitations, not kernel or driver failures. Subsequent direct `cat` reads supplied the decisive DT and interface-state evidence.

### G5-A1 gate result

**G5-A1 probe-only runtime gate: PASS.** The intended endpoint was achieved: GMAC1 parent enabled, platform driver bound, MAC hardware identified, and netdev registered while MDIO/PHY remained disabled and `eth0` remained DOWN.

Explicit non-claims:
- No MDIO bus operation, PHY identification/attachment, link negotiation or carrier verification.
- No interface open/UP, DMA engine start, packet TX/RX, DHCP, ping, iperf or physical Ethernet delivery test.
- Reading DMA capability registers during probe does not demonstrate that DMA engines were started.
- No persistent filesystem mount or block-device write by the RAM init path was observed. The eMMC and TF were enumerated only.

The stale G4-P1 text in the reused boot/initramfs banner is inherited support-artifact labeling; it does not override the runtime DT evidence. The actual runtime GMAC status is `okay`, and MDIO status is `disabled`.

### Next controlled stage

Close G5-A1 and archive its runtime evidence. G5-A2 may now be prepared as a separate, narrowly scoped candidate: enable MDIO + RTL8211F PHY only, keep the MAC interface DOWN, and do not enable packet traffic. Before any G5-A2 hardware session, review the exact DTB delta, artifact provenance/hashes, and stop conditions. Do not repeat G4-P1 or historical Project B TX tests.


## 37. 2026-11-30 G5-A1-F feasibility audit — standard MAC loopback is not admissible yet

Read-only source audit was performed against the fixed Linux source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`, not against a moving branch.

### Positive findings

- `dwmac4_core.c` implements `dwmac4_set_mac_loopback()` by setting/clearing `GMAC_CONFIG_LM` (bit 12) in the MAC Configuration register. DWMAC4/5 operation tables expose this callback.
- `Documentation/networking/device_drivers/ethernet/stmicro/stmmac.rst` lists MAC Loopback and Ethtool selftests as supported driver features.
- `stmmac_selftests.c` has a dedicated MAC Loopback test. It creates a test packet, submits it with `dev_direct_xmit()`, and waits for the packet to return through the receive path. This would test more than probe or register readability: it exercises MAC loopback plus the active TX/RX descriptor/DMA/NAPI data path.

### Blocking conditions in the stock 6.18.63 test path

- The selftest runner accepts only `ETH_TEST_FL_OFFLINE` and explicitly rejects execution unless `netif_carrier_ok(dev)` is true.
- It enables MAC loopback, then runs the entire `stmmac_selftests[]` array; it does not offer a single-test selector. The suite includes MMC, EEE, address/hash/VLAN filters, flow control, RSS, parser and other feature tests. Running `ethtool -t` wholesale is therefore not an acceptable minimal G5-A1-F test.
- The packet test uses `dev_direct_xmit()`; a functioning opened interface, active queues and DMA path are required. In this source, `stmmac_open()` allocates descriptors, resumes runtime PM, calls `stmmac_init_phy()`, then performs hardware setup; `stmmac_hw_setup()` initializes and starts DMA and enables MAC RX/TX. This is not a read-only operation.
- The Panther candidate currently has MDIO disabled. `stmmac_mdio_register()` handles an unavailable MDIO child as `-ENODEV`, frees the bus and leaves no registered MII bus. For this RGMII PHY-dependent path, `stmmac_init_phy()` is expected to require an attached PHY when the interface is opened. The current probe-only shell has not attempted open and must remain untouched.
- `CONFIG_STMMAC_SELFTESTS` is a separate Kconfig option with default `n`; the G5-A1 networking fragment does not explicitly enable it. The exact final G5-A1 `.config` value has not yet been independently checked, so availability in the built Image is UNKNOWN / NOT VERIFIED.

### Decision

**Do not run `ethtool -t` in the current G5-A1 environment. Do not bring `eth0` UP or start DMA merely to try it.** The stock selftest is not a PHY-independent, single-purpose, low-impact probe.

G5-A1 remains correctly closed as a probe-only PASS. A MAC data-path test remains desirable, but the safe route is to first establish MDIO/PHY and a valid physical link in the separately controlled G5-A2 sequence. After that, design a narrowly scoped test that invokes only the MAC Loopback packet path, avoiding the broad stock selftest suite. The test must be reviewed for interface/DMA/clock/PHY side effects and a reliable restoration path before any execution. This test will necessarily be an active test (interface open, DMA active, internal test frames), not a read-only G5-A1 observation.

### Remaining read-only checks

- Inspect the final G5-A1 `.config` for `CONFIG_STMMAC_SELFTESTS` if needed; no hardware action is required.
- The current runtime evidence does not include a complete MAC register dump or clock-tree summary. Such evidence may be collected only through already-available read-only interfaces; do not mount debugfs or install tools without explicit authorization.

No source patch, config change, DTB change, TF write, interface-UP action, DMA start, MDIO access or packet transmission was performed during this audit.


## 38. 2026-11-30 G5-A1 final config and MAC clock/register read-scope audit

### Final build configuration — verified

Inspected \`kernel.config\` from GitHub Actions artifact \`15351046596\` (full kernel build run \`46358998489\`). Its SHA-256 is \`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045\`, matching the recorded G5-A1 config manifest.

- \`CONFIG_STMMAC_ETH=y\`
- \`CONFIG_STMMAC_SELFTESTS\` is absent from the final config (equivalent to not set / n).
- \`CONFIG_DEBUG_FS=y\`, but this only means debugfs support is compiled in; it does not prove debugfs is mounted or that a particular debug interface is exposed.
- Therefore the G5-A1 Image does not include the optional STMMAC selftest implementation. No rebuild is justified for this check.

### MAC clock topology and probe-time behavior — source/config verified

The candidate DT's \`ethernet@fe010000\` node declares these clock names:

\`stmmaceth\`, \`mac_clk_rx\`, \`mac_clk_tx\`, \`clk_mac_refout\`, \`aclk_mac\`, \`pclk_mac\`, \`clk_mac_speed\`, \`ptp_ref\`.

The fixed source commit shows:
- Generic STMMAC obtains and prepares \`stmmaceth\` (CSR) and \`pclk\` during platform configuration.
- Rockchip \`rk_gmac_clk_init()\` obtains the Rockchip clock set; \`rk_gmac_init()\` is called during driver probe through \`stmmac_dvr_probe()\`.
- \`rk_gmac_powerup()\` enables the Rockchip clock bulk and PHY clock (where supplied), configures IO clock selection, then applies RGMII GRF mode/delay settings.
- The runtime log already records clock input from PHY, RGMII initialization, TX delay 0x30 and RX delay 0x10. This proves the probe-time setup path ran; it does **not** provide measured clock rates or prove every clock's live gate/rate state.
- Interface DOWN does not mean all clocks are off: the platform probe callback has already powered up the Rockchip GMAC clock path. DMA engine and packet queues remain unstarted until interface open.

### Register read-access scope — verified limits / unknown runtime availability

- MAC MMIO resource is \`0xfe010000\` size \`0x10000\`. During probe, the driver reads the hardware ID and capability registers; observed User ID \`0x30\`, Synopsys ID \`0x51\`, and DMA capability reporting are existing runtime evidence.
- The candidate device tree has \`rockchip,grf\` syscon and IO-domain dependencies; earlier G4 audit established the GMAC route selector at GRF offset \`0x0300\`, distinct from GMAC CON0/CON1 delay/mode configuration registers.
- No dedicated read-only userspace sysfs interface for arbitrary STMMAC MAC MMIO registers is established by the current evidence. The generic netdev registration and \`/sys/class/net/eth0\` do not expose a full MAC/DMA register dump.
- \`CONFIG_DEBUG_FS=y\` alone is insufficient to conclude \`clk_summary\` or regmap debugfs files are present. Their mount/presence must be checked in the running initramfs before reading. Do not mount debugfs to obtain them.
- Do not use \`/dev/mem\`, devmem utilities, raw MMIO writes, debugfs register writes, or interface-UP/ethtool actions for this baseline audit.

### Gate decision

The .config check is complete and closed. For the live clock/register interface check, perform only a bounded presence/readability inventory of already-mounted \`/sys/kernel/debug/clk\`, \`/sys/kernel/debug/regmap\`, and existing sysfs device paths using the currently available shell applets (\`ls\`, \`cat\`, \`readlink\`). If debugfs is absent or no read-only node exists, record NOT AVAILABLE and proceed; do not mount it or install tools.

This audit does not block G5-A2. It provides the baseline and the exact unknowns to preserve while preparing the original G5-A2 PHY/MDIO stage. No hardware state, interface state, DMA, PHY, registers, or persistent media were modified.


## 39. 2026-11-30 G5-A1 live read-only clock/register interface inventory

User supplied the bounded runtime inventory from the G5-A1 RAM-only environment:

- \`readlink\` is not installed in this minimal shell; this is a userspace-tool limitation, not evidence of a missing device link.
- \`/sys/bus/platform/devices/fe010000.ethernet\` exists and lists \`driver\`, \`of_node\`, \`modalias\`, \`subsystem\`, \`power\`, and supplier relationships (including pinctrl, I2C RK809, regulator, and GPIO suppliers).
- \`/sys/kernel/debug/clk\` is absent; \`clk_summary\` cannot be read.
- \`/sys/kernel/debug/regmap\` is absent.
- \`eth0/operstate\` is \`down\`; \`eth0/flags\` is \`0x1002\` (IFF_UP clear).
- The debugfs root listing exposed no usable clock/regmap entries.

Disposition:
- Clock live rates/gate states and regmap debug readback are **NOT AVAILABLE in the current runtime**, not failures of the GMAC probe.
- Do not mount debugfs, install tools, use \`/dev/mem\`, write registers, or enable the interface to pursue this optional visibility.
- The platform-device inventory and prior runtime evidence continue to support G5-A1 probe-only PASS. Interface remains DOWN and DMA/TX/RX are not tested.
- Close this optional read-only inventory. Proceed with original G5-A2 preparation; preserve original G0–G10 ordering and G6/G7/ABCD responsibilities.
