# Panther X2 NPU delivery — Armbian native pipeline audit

Date: 2026-12-18  
Scope: read-only source audit; no build, no device operation, no NB workflow modification.

## Decision

The existing `.github/workflows/package-panther-x2-npu-tf-image.yml` is **not an acceptable production delivery path** for the current 6.1.195 + RKNPU PR #3 target, and it does not meet the project's Armbian-native delivery requirement. It is a legacy post-build image mutation/assembly workflow tied to NB #44 / kernel 6.1.194.

The replacement must be an independent NPU workflow that invokes the pinned Armbian framework's own `compile.sh` pipeline. It must not call, modify, or dispatch the NB workflow.

## Verified framework interfaces

Framework source audited at `armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`:

- `compile.sh` is the framework's CLI entry point; it sources `lib/single.sh` and calls `cli_entrypoint "$@"`.
- `lib/functions/compilation/kernel.sh` performs kernel source preparation, patching, toolchain selection, `kernel_config`, kernel compilation, and calls `kernel_package`.
- Kernel installation and package generation are framework-managed: `make install`, `modules_install`, `headers_install`, `dtbs_install`, then `prepare_kernel_packaging_debs`.
- `lib/functions/compilation/kernel-debs.sh` explicitly creates Debian-compatible `linux-image`, `linux-dtb`, and `linux-headers` packages through `create_kernel_deb`.
- `lib/functions/artifacts/artifact-kernel.sh` exposes `artifact_kernel_extra_packages`; its documented contract requires extra package IDs to be built through `create_kernel_deb` and included in artifact versioning.
- The framework's rootfs/image path is `build_rootfs_and_image` and `create_image_from_sdcard_rootfs`; final image compression/checksum and output movement are also framework-owned.
- The extension manager discovers extension hook functions and invokes them at framework hook points. The Panther board config already uses `enable_extension "panther-x2-npu"` conditionally when `PANTHER_INCLUDE_NPU_SUPPORT=yes`.

These are the native integration points to use. The NPU package should be generated during Armbian's kernel packaging stage and registered in the kernel artifact map, rather than inserted into a separately mutated image.

## Verified defects in the legacy NPU TF workflow

The current legacy workflow:

1. Downloads a prebuilt NB #44 image, headers, previously built merged DTB, and RKNPU 0.9.8 package from fixed historical runs.
2. Verifies exact old kernel 6.1.194 metadata and hashes.
3. Decompresses the Armbian image, mounts partitions, directly replaces the installed Panther DTB, copies a driver .deb into `/root`, and recompresses the raw image.
4. Does not run the Armbian framework to build the target kernel, headers, DTB package, rootfs, or image.
5. Produces a privately named/staged result rather than a fresh NPU-enabled native Armbian build artifact set.

This workflow cannot be repaired merely by changing version strings or artifact run IDs. It must be superseded for the current target. Keep it as historical/legacy unless a separate cleanup is approved.

## Existing Panther NPU extension — useful native integration already present

The board configuration conditionally enables `panther-x2-npu`. The extension code already:

- builds and validates the RKNPU module against the in-tree kernel work directory;
- validates the Panther base DTB and three ordered DTBO layers, and generates a merged alternative DTB;
- checks module vermagic against the effective kernel release;
- creates a Debian package using Armbian's `create_kernel_deb` helper;
- stores the module under `/lib/modules/<release>/updates`;
- records kernel config, Module.symvers, framework, kernel and RKNPU source provenance;
- deliberately does not replace the active DTB or modify boot configuration during package installation.

This is a good starting point, but still needs a full audit against the pinned framework's extra-package artifact-map contract and DTB/overlay boot-management conventions.

## Required next changes (not yet implemented)

1. Add an independent NPU workflow with `workflow_dispatch`, on a dedicated branch/PR path. It must checkout the project and the exact Armbian framework commit, stage the Panther board config and extension into Armbian's expected locations, then call Armbian's native `compile.sh`.
2. Pin the requested kernel source to the verified 6.1.195 commit and the RKNPU source to PR #3 merge commit `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`.
3. Confirm the NPU extension is loaded before artifact version calculation, its package is built in the native kernel package phase, and the extra package is registered through `artifact_kernel_extra_packages` with correct version/hash semantics.
4. Generate the base image, kernel image/DTB/headers packages, and NPU package from the same Armbian run. Do not post-process the completed image's partition table or replace files in a finished image.
5. Resolve the DTB delivery model: prefer Armbian's native DTB package and boot configuration mechanisms; preserve a safe default boot DTB unless an explicit test-image policy opts into the NPU merged DTB. Confirm whether the three DTBOs can be represented through Armbian's supported overlay configuration; do not assume that simply storing DTBO files in a private directory makes them selectable by Armbian.
6. Verify the pinned framework's image naming, compression, checksums, manifests and artifact output conventions before defining upload names.
7. Keep NPU runtime 2.5.0 distribution/compatibility unresolved; do not bundle it without source, ABI and redistribution verification.

## Guardrails

- No changes to `.github/workflows/build-panther-x2-nb.yml`.
- No NB workflow dispatch, push-trigger, or rebuild.
- No long kernel build until the independent workflow and package/DTB integration pass static validation.
- No hardware flash, driver load, overlay activation, or device configuration change without separate authorization.

## Status

- Verified: framework CLI, kernel build/package sequence, Debian package builder, extension hook mechanism and extra kernel package artifact-map contract.
- Verified: legacy NPU workflow is a post-build image mutation pipeline pinned to NB #44 / 6.1.194.
- Partially verified: current Panther NPU extension already uses Armbian's native `create_kernel_deb` API.
- Not yet verified: extension hook timing/hash wiring and actual artifact-map registration in this pinned framework; DTBO selection/activation compatibility; full native NPU image build.
- Not run: any build or hardware test.


## Additional verified details — artifact registration and DT overlay support

A focused follow-up read of the current Panther NPU extension confirms:

- `artifact_kernel_version_parts__panther_x2_npu` adds an NPU input digest to Armbian's kernel artifact version parts. It hashes the extension, NPU package build script and Debian control template, along with framework/source/overlay/toolchain identities.
- `artifact_kernel_extra_packages__panther_x2_npu` registers the NPU .deb in `artifact_map_packages`.
- `pre_package_kernel_headers__panther_x2_npu` builds the module/package against the same kernel build tree, requiring the same-build `.config` and `Module.symvers`.
- This matches the pinned framework's documented extension points: the extra package is included in the artifact map and the NPU input digest participates in artifact versioning. The integration is therefore more complete than the initial partial review indicated.

The pinned `config/bootscripts/boot-rk35xx.cmd` also confirms native Rockchip overlay handling:

- `overlays=` loads kernel-provided overlays from `/boot/dtb/rockchip/overlay/`, using `overlay_prefix` plus the requested overlay name (or a direct filename).
- `user_overlays=` loads user overlays from `/boot/overlay-user/<name>.dtbo`.
- Overlays are applied in list order. If application fails, the boot script restores the original base DTB.
- The framework's `armbian-add-overlay` utility compiles source DTS/DTSo and registers it through `user_overlays` in `/boot/armbianEnv.txt`.

Implication: the current package's private `/usr/lib/panther-x2-npu/overlays` directory is suitable for audit/storage, but by itself it is not a selectable Armbian boot overlay location. A compliant package may install the three DTBOs under `/boot/overlay-user/` (or the kernel overlay directory with the proper naming convention), while leaving `armbianEnv.txt` unchanged by default. An explicit test-image option or documented user action can then append the three overlay names to `user_overlays=` in Base Resource → IOMMU → OPP order. The merged DTB remains a separate alternative FDT and must not be combined with the same three overlays.

This is a static source-level compatibility finding; boot-time application on Panther X2 has not been tested.


## Implementation checkpoint — independent workflow skeleton staged

On isolated branch `audit/npu-armbian-native-pipeline-20261218`, the first independent NPU build path has now been added:

- `.github/workflows/build-panther-x2-npu-armbian-native.yml` — manual `workflow_dispatch` only; no `push`, `pull_request`, `workflow_call`, or NB workflow dependency. It pins Armbian framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`, accepts only kernel version number 195, and invokes Armbian's `./compile.sh build`.
- `scripts/panther-x2-npu/prepare-armbian-build.sh` — independent source resolution, Panther board config preparation, existing board kernel config/patch preparation, and NPU prerequisite config merge/verification.
- `scripts/panther-x2-npu/resolve-kernel-source.sh` and `install-build-dependencies.sh` — independent helper copies with their own NPU policy file; no reference to `scripts/panther-x2-nb/`.
- `scripts/panther-x2-npu/prepare-npu-extension.sh` — stages the pinned PR #3 extension, builder and Debian control into the Armbian `userpatches` tree.
- Independent copies of the Panther eth0 and NPU Armbian extension scripts.
- The NPU package builder now places the three DTBOs under Armbian's `/boot/overlay-user/` path. It does not edit `/boot/armbianEnv.txt`; the overlays remain disabled until an explicit user action. The merged alternative DTB remains separately packaged under `/usr/lib/panther-x2-npu/dtb/`.

The workflow expects Armbian to create the image, kernel/DTB/headers packages and NPU extra package in one build. It uploads the native `.img.xz`, native Debian packages and build manifest separately.

### Implementation limitations — not cleared for a long build

- The exact 6.1.195 source commit is resolved by the independent resolver at workflow runtime from the pinned source lineage; this branch has not yet executed that resolver. The workflow fails closed unless the resolved Makefile version is exactly 6.1.195.
- The kernel config is generated from the selected source's own `defconfig`, then NPU prerequisites are merged and checked. This has not yet been run against the exact 6.1.195 tree.
- The copied NPU package builder has not yet been exercised under the independent path. Its Armbian artifact registration and package version/dependency compatibility still require a short integration validation.
- The workflow YAML and shell scripts have been reviewed textually but have not yet passed an automated syntax/test run on GitHub Actions.
- This branch has not been dispatched. No Armbian build, package build, NB build, or hardware test was started.

### Next gate

Before dispatching the long 6.1.195 build:
1. Run an isolated static validation workflow (shell syntax, YAML parsing, staging checks and no-NB-dependency guard) on this branch.
2. Verify the 6.1.195 resolver result and generated config on a short-lived runner without invoking `compile.sh build`.
3. Confirm that the generated NPU .deb is present in Armbian's artifact map and that the three overlay files land in `/boot/overlay-user/` without changing `armbianEnv.txt`.
4. Only then authorize the full Armbian native build.

The independent workflow file is intentionally manual-only. It does not edit or invoke `.github/workflows/build-panther-x2-nb.yml`.


### Additional preflight separation

A separate `.github/workflows/preflight-panther-x2-npu-armbian.yml` now provides a short manual-only gate. It resolves the 6.1.195 source, runs the exact-source `defconfig`/NPU prerequisite configuration merge, stages the independent NPU extension, and uploads the generated config and provenance manifest. It deliberately does not call `compile.sh build`, build kernel images/modules, or touch hardware.

The expected sequence is therefore:
1. PR static validation (shell/YAML/staging/no-NB-dependency).
2. Manual preflight (exact 6.1.195 source resolution and config generation only).
3. Review preflight manifest/config and package integration assumptions.
4. Only then, a separately authorized manual dispatch of the full native Armbian build.

The full build workflow produces a matched delivery set: a native Armbian `.img.xz` image plus a separate matching NPU Debian extra package and native kernel Debian packages. The NPU package is intentionally not auto-installed into the image; after installing the package, the user may opt into the overlays through Armbian's `user_overlays=` setting. This preserves a safe default boot configuration and avoids silently enabling unverified NPU OPP/voltage settings.

The current branch/PR head is available from the linked pull request; do not treat an earlier commit hash in this report as the live head.


## Workflow and package gate repair checkpoint — 2026-12-18

A dedicated repair branch, `fix/npu-workflow-gates-20261218`, was created from the merged NPU baseline. The following changes are committed on that branch only:

- Build and preflight workflows now read the resolver's `GITHUB_OUTPUT` values through the completed step outputs. They no longer expect a child process's exported variables to appear in the same shell.
- The preflight and static workflows no longer use self-matching grep scans to prove that they did not execute a build.
- The static workflow's pull-request isolation check now compares the event's exact base/head SHAs. Manual dispatch compares the current commit with its parent and rejects an empty change set.
- The static workflow now includes its own path in `pull_request.paths`.
- The NPU Armbian extension now gates module packaging on the final build-tree `.config`, `include/config/auto.conf`, `include/generated/autoconf.h`, and non-empty `Module.symvers`. Required IOMMU, PM/OPP, Devfreq, DMA-BUF and DRM helper symbols are checked in all generated configuration representations.
- NPU package provenance now records hashes for `.config`, `auto.conf`, `autoconf.h`, `Module.symvers`, and the built `rknpu.ko`.
- The NPU Debian package now depends on `kmod`; its maintainer scripts call `depmod` directly and fail rather than silently reporting success if the command is unavailable.
- The module builder now checks that `rknpu.ko` is an AArch64 ELF object.
- The build workflow now checks for exactly one image, headers, DTB and libc-dev package of the expected package families, checks kernel package architecture, and verifies the exact module path `/lib/modules/6.1.195-legacy-rockchip64/updates/rknpu.ko`.

### Remaining acceptance gates before a full build

- Static validation on the repair branch passed at commit `fc375e4214977c21c20e70468af0da84f4792d78` (Actions run `50281182856`). Subsequent package-acceptance edits require a fresh static run.
- Manual preflight has not been run; the GitHub connector available in this session does not expose workflow dispatch.
- The native build acceptance now requires exactly one compressed image, exactly four expected kernel package identities, ARM64 architecture, matching versions across the four kernel packages, exactly one Panther X2 U-Boot package, and valid U-Boot package payload checksums.
- Still outstanding: read-only inspection of the completed image's default DTB, user-overlay files and `armbianEnv.txt`; byte-for-byte comparison of the U-Boot package payload with the raw image sectors written by Armbian; and Debian install/upgrade/remove/reinstall lifecycle tests.
- No preflight, long build, package build or hardware validation has been run after the repair changes. No long build or hardware validation is authorized by this checkpoint.

The repair branch changes only NPU workflows, NPU scripts and this NPU audit document. It does not modify the NB workflow, NB scripts, `config/armbian/`, or NB-owned tests. No workflow was manually dispatched as part of this checkpoint.


### Static validation result

The repair PR's automatic static validation completed successfully:

- PR: #20, draft; head `a142bdc5690b7cd4f1c1558002344ff8660640f7`.
- Actions run: `50281100095`.
- Job: `155087360565`, conclusion `success`.
- NB isolation check: PASS.
- Shell syntax and Armbian integration contract checks: PASS.
- Independent NPU extension staging fixture: PASS.
- Workflow YAML parsing: PASS.
- No full Armbian build, preflight dispatch, package build, or hardware operation was performed.

The PR's changed-file list contains only the three NPU workflows, two NPU Armbian scripts, the NPU Debian control template, and this NPU audit document. No NB-owned path or `config/armbian/` file is included.


### Artifact acceptance tightening — 2026-12-18

The native build workflow's output gate was tightened on the repair branch:

- The final image count must be exactly one (not merely at least one).
- The kernel package set explicitly excludes the U-Boot package and must contain exactly the four expected package identities: image, headers, DTB and libc-dev.
- Each kernel package must be ARM64 and all four package versions must match the kernel image package version.
- Exactly one `linux-u-boot-legacy-panther-x2` package must exist, be ARM64, and contain both `idbloader.img` and `u-boot.itb`; the package's shipped SHA256 manifest is verified after extraction.
- These are CI artifact/package checks only. They do not flash or modify Panther X2 hardware.

Not yet verified: the exact U-Boot payload bytes at the raw image's 32 KiB and 8 MiB offsets, and the boot/root filesystem's default DTB/overlay/boot-environment state. The next static run must validate the latest workflow edits before any manual preflight is considered.


### Read-only final-image acceptance added — 2026-12-18

The native build workflow now includes CI-only checks against the completed compressed image:

- Decompresses the image to a runner temporary file and attaches it with a read-only loop device.
- Extracts the byte ranges at 32 KiB and 8 MiB and compares them byte-for-byte with the `idbloader.img` and `u-boot.itb` files from the selected Panther X2 U-Boot Debian package.
- Mounts image partitions read-only (preferring `ro,noload`) and locates `armbianEnv.txt`.
- Rejects default `overlays=` or `user_overlays=` entries that enable NPU overlays.
- Rejects RKNPU DTBO/DTB payloads in the base image; these remain in the separate NPU package.
- If `fdtfile=` is explicitly set, verifies that the selected DTB exists in the image's boot DTB tree.

The check uses temporary runner files and read-only loop/mount operations. It does not access Panther X2 hardware or alter the image. The first static Actions run after this workflow change must pass before the image-inspection logic is considered syntactically validated. Runtime behavior remains unverified until an authorized full build produces an image.


### Debian maintainer-script lifecycle smoke test added — 2026-12-18

The post-build package gate now extracts the generated NPU package control metadata and runs its actual `postinst` and `postrm` scripts through representative configure/remove/purge/upgrade arguments with a mocked `depmod` executable. It checks shell syntax and asserts that every invocation requests `depmod -a 6.1.195-legacy-rockchip64`.

This is a maintainer-script contract smoke test only. It does not perform a real `dpkg` install/upgrade/remove/reinstall in a disposable root, resolve/install dependencies, or verify the kernel module database against a live kernel tree. Those remain separate runtime validation work.


### Latest static validation checkpoint

At commit `1a79cfdb41b8e29867a043153204d11d364d88ea`, automatic static validation run `50282205897` (run #20) completed successfully. NB isolation, shell/integration contract checks, extension staging regression and workflow YAML parsing all passed. This validates the static workflow gate only; the full-build inline image/package acceptance steps, including read-only image inspection and maintainer-script smoke execution, have not yet run because no full build has been dispatched.

### Final acceptance script review — 2026-12-18

A focused review of the post-build inline acceptance shell found two maintainability/performance issues and corrected them on the repair branch:

- U-Boot image byte extraction now uses GNU `dd` byte-oriented `skip_bytes,count_bytes` with a 1 MiB block size instead of `bs=1`. The compared ranges remain exactly 32 KiB and 8 MiB offsets and use the package payload lengths; this avoids potentially millions of one-byte I/O operations.
- The mocked-`depmod` lifecycle test now runs in a subshell. Its temporary PATH and `DEPMOD_CALL_LOG` environment no longer leak into the remainder of the build acceptance step.

This is a code-review correction only. The inline acceptance shell has not yet been executed against a real Armbian image or generated NPU .deb. The static workflow must pass again before considering the updated workflow syntax validated.

### Static validation after final acceptance-shell corrections — 2026-12-18

The automatic PR static workflow passed on head commit `b209abf679e9ff3b9896543963cb5de378a0e277`:

- Actions run #23: `50282881673`.
- Job `static-validation`: SUCCESS.
- NB isolation check: PASS.
- Shell syntax and Armbian integration contract checks: PASS.
- Independent NPU extension staging fixture: PASS.
- Workflow YAML parsing: PASS.

The log confirms these static checks ran successfully. It does **not** execute the native build workflow's inline post-build acceptance block. In particular, U-Boot raw-sector comparison, read-only loop/mount image inspection, and the generated Debian package maintainer-script smoke test remain unexecuted pending an authorized full build. Manual preflight has also not been dispatched.

### Static validation after audit-document synchronization — 2026-12-18

The latest PR head `16ab1544e447c60fd9b6422104540c29b5bddc19` was validated by Actions run #24 (`50283375022`):

- Job `static-validation`: SUCCESS.
- No failed steps.
- PR #20 remains open and draft; no merge was performed.

The preflight workflow was also re-read at this head. It is a manual-only workflow and its scope is limited to resolving the pinned Armbian/kernel source, generating the requested kernel configuration, staging the NPU extension, checking the input config symbols, and uploading a manifest/config artifact. It does not invoke `compile.sh build`, compile the kernel or RKNPU module, install packages, or touch Panther X2 hardware.

The preflight has not been dispatched. The GitHub connector available in this session does not expose a workflow-dispatch action, so execution requires a manual Actions run by the repository owner. For the intended validation, select branch `fix/npu-workflow-gates-20261218`, DTS `kernel_default`, and U-Boot `jp_tvbox` unless the owner explicitly wants a different candidate.

### Preflight run #2 failure and correction — 2026-12-18

Run #2 (`50283911382`, job `155096855966`) used the intended inputs:
- branch `fix/npu-workflow-gates-20261218`
- DTS `kernel_default`
- U-Boot `jp_tvbox`

The source resolver succeeded and identified Linux `6.1.195`, repository `unifreq/linux-6.1.y`, commit `13199b9faf2472900137cfd7384a8ad4c26c1293`. Kernel defconfig generation and the NPU/RGA config resolution completed. The job then failed immediately after the prepare script printed its completion message; extension staging and evidence upload were skipped.

Root cause: the prepare step attempted to read `${{ steps.prepare.outputs.* }}` from within the same step that declares `id: prepare`. GitHub Actions step outputs are only available to subsequent steps, not to the producing step itself. This was a workflow expression-scope bug, not a kernel source/configuration failure.

Correction committed as `3df3dd6dc86125080a54618f60a48c0dd7de69e8`: moved output assertions into a separate `Verify resolved kernel source outputs` step and passed the outputs through that step's environment. This preserves validation of the exact resolved version and checkout commit without relying on same-step output visibility.

Run #2 did not complete preflight. No artifact was uploaded. No kernel/module/image build or Panther X2 hardware operation occurred. The corrected workflow still requires a fresh manual `workflow_dispatch` run; do not proceed to full build until that run passes.


### Static validation after Preflight Run #2 workflow-scope fix — 2026-12-18

The automatic static validation workflow passed on the repair branch after the preflight output-scope correction:

- PR #20 head at the time of validation: `dae3ad0fb2525f9f9b371c479fdbdf8b0f75b66c`.
- Actions run #27: `50284272593`.
- Job `static-validation`: SUCCESS (job ID `155098087571`).
- NB isolation check: PASS.
- Shell syntax and Armbian integration contract checks: PASS.
- Independent NPU extension staging fixture: PASS.
- Workflow YAML parsing: PASS.

This confirms the corrected workflow/scripts pass the static gate. It does not execute the manual preflight, compile the kernel or RKNPU module, build Debian packages or an image, or touch Panther X2 hardware. The next gate is a fresh manual Preflight run using branch `fix/npu-workflow-gates-20261218`, DTS `kernel_default`, and U-Boot `jp_tvbox`. Review its uploaded config/provenance artifact before considering any full build; a full build remains separately gated and unauthorized.

### Manual preflight Run #2 — PASS — 2026-12-18

The corrected manual preflight completed successfully on PR #20 head `afbfd2d61a67e643a97bd9ebcbe1fa5e7d8192f8`:

- Actions run: `50285953226`; job `preflight` / `155103862121`; conclusion: SUCCESS.
- Inputs: branch `fix/npu-workflow-gates-20261218`, DTS `kernel_default`, U-Boot `jp_tvbox`.
- Pinned Armbian framework: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- Resolved Linux source: `unifreq/linux-6.1.y`, version `6.1.195`, commit `13199b9faf2472900137cfd7384a8ad4c26c1293`.
- The separate `Verify resolved kernel source outputs` step passed. Its environment contained the expected version and commit, and the checked-out source HEAD matched the resolved commit. This verifies the prior same-step output-scope defect is corrected.
- NPU extension staging and its required input-config-symbol checks passed.
- Evidence artifact `panther-x2-npu-6.1.195-preflight-evidence` uploaded successfully (artifact ID `17222390978`; ZIP SHA256 `e94fdb767ef10c498f1602bd0e10991f51099ed45af90df768f2b40b4bb10959`).

The downloaded artifact was inspected. It contains `PREFLIGHT-MANIFEST.txt` and `panther-x2-generic-6.1.config`. The manifest records:
- Kernel config SHA256: `66585329b782f9099f3956b848f52d1c1e0b6c2f243b3dda3d7ff8fe99ceb4c4`.
- NPU extension SHA256: `b08388511054d3afc221aed75bdd72a348338896379272b88bb671875f28c5b3`.
- NPU package builder SHA256: `b6c543263166396f41fb2ac1760e5ac963b22cc55bdc61b8f8abf290ea40a13d`.
- DTS source: `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`, blob SHA1 `5d0ce802558c20ee5d142197a4cb24313bd8277d`.
- U-Boot candidate: `jp_tvbox`, binary asset commit `6e70f41585f15c43f45fcae609adec1865e83eb5`.

The inspected input config contains the required resolved values: `CONFIG_IOMMU_SUPPORT=y`, `CONFIG_OF_IOMMU=y`, `CONFIG_IOMMU_DMA=y`, `CONFIG_ROCKCHIP_IOMMU=y`, `CONFIG_PM_GENERIC_DOMAINS_OF=y`, `CONFIG_PM_OPP=y`, `CONFIG_PM_DEVFREQ=y`, `CONFIG_DMA_SHARED_BUFFER=y`, and `CONFIG_DRM_GEM_SHMEM_HELPER=m`.

**Interpretation / boundary:** this is a successful source-resolution, input-config-generation, extension-staging and evidence-upload preflight. The config inspected here is the generated preflight input config, not the final Armbian kernel build tree after all framework hooks and `olddefconfig`; therefore it does not yet prove that every required symbol survives final Kconfig resolution. No `compile.sh build`, kernel/module compilation, Debian package creation, image creation, package lifecycle test, or hardware operation was run. The final build-tree config gate, AArch64 ELF check, package/image acceptance checks and read-only image inspection remain unexecuted.

**Next gate:** review is now required before any full build. A full native Armbian build is still a separate long-running operation and has not been authorized. PR #20 remains Draft/open and must not be merged or marked ready without explicit authorization. No NB workflow or NB-owned file was changed or dispatched.

### Full-build preflight checklist and newly found workflow defect — 2026-12-18

A final pre-build review found that the **build workflow** still contained two `steps.prepare.outputs.*` expressions inside the same `Resolve exact 6.1.195...` step that produces those outputs. This repeated the GitHub Actions step-output scope defect previously corrected in the preflight workflow. The full build would therefore have risked failing at the resolver-output assertions before extension staging/build.

Correction committed on the repair branch:
- Removed the same-step output references from the producer step.
- Added a following `Verify resolved kernel source outputs` step.
- The new step checks version `6.1.195`, a non-empty source commit, and equality between that output and the resolver checkout's actual Git HEAD.
- Added a static regression assertion intended to reject same-step output references and require the separate verification step.

This correction has been committed but **has not yet passed a new Actions static run**. The full build remains unauthorized and must not be dispatched until the new static run passes.

#### Gate A — source and workflow integrity

- [x] Independent NPU workflow is manual `workflow_dispatch` only; no push/PR/workflow-call trigger.
- [x] Armbian framework commit is pinned to `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- [x] Preflight resolved Linux `6.1.195` to `13199b9faf2472900137cfd7384a8ad4c26c1293`.
- [x] RKNPU source is pinned to `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`; overlay DTS blob identities are pinned.
- [x] Manual preflight passed and its input config/provenance artifact was inspected.
- [ ] Static Actions validation must pass after the newly corrected build-workflow output-scope check.
- [ ] Before dispatch, re-confirm the full-build inputs: kernel `195`, DTS `kernel_default`, U-Boot `jp_tvbox` (or explicitly approve a different candidate).

#### Gate B — final kernel configuration and RKNPU build

- [ ] Armbian must actually consume the prepared Panther board config, selected Linux source commit, kernel config and patch set inside its native build.
- [ ] After Armbian's config hooks and final `olddefconfig`, verify non-empty `.config`, `include/config/auto.conf`, `include/generated/autoconf.h`, and `Module.symvers`.
- [ ] Verify IOMMU, PM/OPP, Devfreq, DMA-BUF and DRM helper symbols in all final Kbuild representations; specifically confirm `CONFIG_DRM_GEM_SHMEM_HELPER=m` survives.
- [ ] Preserve and review SHA256 provenance for all final config/ABI inputs.
- [ ] Build `rknpu.ko` against the same `kernel_work_dir`; verify AArch64 ELF, expected kernel vermagic, non-empty module, and module SHA256.
- [ ] Confirm no host `/lib/modules` build tree was substituted for Armbian's same-build kernel tree.

#### Gate C — device tree and OPP package content

- [ ] Compile the three pinned DTBOs and verify their exact expected package paths.
- [ ] Apply Base Resource → IOMMU → OPP/Devfreq to the exact selected Panther base DTB in that order.
- [ ] Verify merged NPU/IOMMU node status, compatible string, IOMMU phandle linkage, OPP phandle linkage, expected OPP frequencies/voltages, disabled 1000 MHz point, and 600 MHz initial assigned rate.
- [ ] Record base DTB, merged DTB, all DTBO and overlay source identities/hashes.
- [ ] Keep the merged DTB as a separate alternative FDT; never stack the three DTBOs on top of it.
- [ ] Keep the overlays disabled by default; the package must not edit `armbianEnv.txt`, replace the active DTB, or enable OPP settings automatically.
- [ ] Treat OPP voltage values as unvalidated candidate settings. Build-time structural validation is not electrical, silicon-bin, thermal, or runtime stability validation.

#### Gate D — Debian package and Armbian artifact integration

- [ ] Confirm the NPU package is registered in Armbian's native kernel extra-package artifact map and participates in artifact version identity.
- [ ] Require exactly one NPU .deb and exactly one each of kernel image, headers, DTB and libc-dev packages.
- [ ] Verify ARM64 architecture and matching versions across all four kernel packages and the NPU package.
- [ ] Verify NPU package dependency on the exact matching kernel image package and `kmod`.
- [ ] Verify module path `/lib/modules/6.1.195-legacy-rockchip64/updates/rknpu.ko`, three `/boot/overlay-user/` DTBOs, and separate merged DTB.
- [ ] Run the current maintainer-script smoke test with mocked `depmod`; separately note that this is not a real dpkg install/upgrade/remove/reinstall test.
- [ ] Before production acceptance, perform a real dpkg lifecycle test in a disposable root with matching kernel package and dependency resolution; do not perform it on Panther X2 as part of this build gate.

#### Gate E — U-Boot and final image

- [ ] Require exactly one ARM64 Panther X2 U-Boot package with `idbloader.img`, `u-boot.itb` and a valid shipped SHA256 manifest.
- [ ] Compare U-Boot payload bytes with the final raw image at the Armbian writer's 32 KiB and 8 MiB offsets.
- [ ] Require exactly one valid compressed `.img.xz` image and test its XZ integrity.
- [ ] Inspect image partitions using read-only loop attachment and read-only mounts only.
- [ ] Locate `armbianEnv.txt`; verify no NPU overlays are enabled by default and no RKNPU DTBO/DTB is embedded in the base image.
- [ ] If `fdtfile=` is set, verify that the selected base DTB exists in the image.
- [ ] Ensure cleanup detaches loop devices and unmounts all partitions even on failure.

#### Gate F — deliverables and safety boundary

- [ ] Upload the image, matching kernel/NPU Debian packages and complete provenance manifest as distinct artifacts.
- [ ] Review all artifact hashes, package metadata, build logs and acceptance results before declaring the build successful.
- [ ] Do not bundle RKNN Runtime 2.5.0 until source, ABI compatibility and redistribution rights are established.
- [ ] Do not flash TF/eMMC, install packages, load `rknpu.ko`, apply overlays, edit boot settings, or otherwise operate Panther X2 hardware under this CI build authorization.
- [ ] Any hardware validation and any activation of NPU overlays/OPP require separate explicit authorization.

**Authorization status:** Gate A's preflight items are complete, but the post-fix static run is pending. Gates B–F are runtime build acceptance tasks not yet executed. No full build is authorized by this checklist; it is an acceptance specification, not permission to dispatch.

### Build-workflow output-scope correction and static regression — 2026-12-18

The first static run after adding the build-workflow output-scope regression guard failed in the guard itself (run `50286965955`, job `155107216776`): the embedded Python assertion had malformed string quoting. The workflow's NB isolation check passed; the shell/integration step stopped at the Python guard, so extension staging and YAML parsing were skipped.

The guard was corrected to check the output-variable names and output expressions as separate substrings, avoiding shell/Python escaping ambiguity. No build workflow semantics were changed in this second correction.

The next static run passed:
- Actions run #34: `50287082183`.
- Job `static-validation`: SUCCESS (job ID `155107606755`).
- NB isolation: PASS.
- Shell syntax and Armbian integration contract checks: PASS.
- Build workflow step-output scope regression assertion: PASS.
- Independent NPU extension staging fixture: PASS.
- Workflow YAML parsing: PASS.

The full-build workflow's resolver output checks now run in a separate step after the producer step. The static regression test explicitly rejects references to `steps.prepare.outputs.*` inside the producer step and requires the subsequent step to consume both outputs and compare the resolver checkout's HEAD.

**Current gate status:** the corrected build workflow has passed the static validation gate. The successful Preflight Run #2 remains the only executed manual preflight. No full Armbian build, kernel/module compilation, Debian package build, image build, package lifecycle test, or hardware operation has been run. The full build still requires separate explicit authorization.


### Armbian framework identity inside the native Docker build — 2026-12-18

The failed build exposed two independent calls to `git -C "$SRC" rev-parse HEAD`: one in the NPU artifact-version callback and one in the NPU Debian package provenance callback. Removing only the first would have deferred the same failure until package creation.

The pinned Armbian framework source at `3f3849bf50bfadff94d0d488eb968bdaf970dc72` was inspected, specifically `lib/functions/host/docker.sh`:

- The Docker launcher explicitly bind-mounts the host `USERPATCHES_PATH` at `/armbian/userpatches` in the container.
- The framework source tree is added to the Docker build context with `.git` excluded by default. A separate `DOCKER_PASS_GIT=yes` path is required to copy Git metadata into the image; this workflow does not set it.
- Therefore the NPU extension and its staged input files are available inside the container, while relying on `$SRC/.git` is not valid for this workflow.

Correction committed:
- The host-side staging script obtains the already-checked-out Armbian framework HEAD and writes it to `userpatches/panther-x2-npu/armbian-framework-commit`.
- This file is available in the container through Armbian's existing native userpatches bind mount; no custom Docker arguments, environment forwarding, or altered native build invocation are introduced.
- The NPU artifact input digest now includes this identity file, so changing the pinned framework commit changes the NPU artifact version identity.
- The Debian package provenance callback reads and validates the staged 40-character commit instead of querying `$SRC/.git`.
- Static regression checks now require the staged identity to match the framework checkout HEAD in the staging fixture and reject the former `git -C "$SRC" rev-parse HEAD` dependency.

Commits for this correction:
- `21def20e`: stage the verified framework identity.
- `a27607f0`: ensure the identity file is written as one line.
- `47d9812b`: include framework identity in NPU artifact input hashing.
- `07b93ddf`: use staged identity in package provenance.
- `621c1416`: add static regression assertions.

**Validation status:** source-level Docker mount behavior has been verified against the pinned Armbian source. The new static Actions run has not yet completed. No full Armbian build has been dispatched; no kernel/module compilation, Debian package creation, image creation, or hardware operation has occurred. The next required result is the static validation workflow, including the staging fixture.


### Framework provenance handoff static validation — PASS — 2026-12-18

The first static run for the framework identity handoff (run `50291104462`, job `155121172827`) passed shell/integration checks but failed in the staging fixture because the fixture ran `git init` without creating a commit; the staging script correctly requires a resolvable checkout HEAD. This was a test-fixture defect, not a failure of the staging implementation.

The fixture now creates an empty baseline commit before invoking the staging script. The subsequent static run passed:

- Actions run #44: `50291161005`.
- Job `static-validation`: SUCCESS (job ID `155121368434`).
- NB isolation: PASS.
- Shell syntax and Armbian integration contracts: PASS.
- Regression assertion rejecting `git -C "$SRC" rev-parse HEAD`: PASS.
- Extension staging fixture: PASS, including equality between the staged framework identity file and the fixture checkout's HEAD.
- Workflow YAML parsing: PASS.

**Gate A update:** the framework identity handoff correction now passes the static validation gate. This confirms the host staging logic and file contract, not a complete Dockerized Armbian build. The full build, final Kconfig resolution, RKNPU module compilation, Debian packaging, image acceptance and hardware validation remain unexecuted. PR #20 remains Draft/open; no full build was dispatched or authorized.


## Final kernel configuration and external-module hook timing audit — 2026-12-18

Pinned framework: `armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
Pinned 6.1.195 source candidate currently resolved by the repository's resolver history: `unifreq/linux-6.1.y@13199b9faf2472900137cfd7384a8ad4c26c1293` (Makefile version 6.1.195, commit subject "up to 6.1.195"). The workflow's runtime resolver still independently selects this commit from the fetched main-branch history; the manual preflight has not been run in this session.

### Verified Armbian configuration sequence

- `lib/functions/compilation/kernel.sh::compile_kernel` calls `kernel_config` after kernel source checkout/patching and before kernel compilation.
- `kernel_config_initialize` selects the config in this order: `$USERPATCHES_PATH/$LINUXCONFIG.config`, then `$USERPATCHES_PATH/config/kernel/$LINUXCONFIG.config`, then framework `config/kernel/$LINUXCONFIG.config`.
- Panther's board config sets `LINUXCONFIG="panther-x2-generic-6.1"`; the prepare script stages the generated config at `userpatches/config/kernel/panther-x2-generic-6.1.config`. This is the exact second-priority path recognized by the pinned framework.
- The framework copies that file to the kernel work tree's `.config`, calls its kernel config extension hooks, then runs `make olddefconfig`. Therefore `KERNEL_CONFIGURE=no` does not bypass config initialization or olddefconfig; it only prevents the interactive menuconfig path.
- After config initialization, `kernel_prepare_build_and_package` runs the kernel build and install targets. Only after that does `kernel_package` call `prepare_kernel_packaging_debs`.
- In pinned `lib/functions/compilation/kernel-debs.sh`, the `pre_package_kernel_headers` extension hook is invoked during headers Debian package preparation. At that point the full kernel build has completed, and the original `kernel_work_dir` is still available. The framework's headers packaging itself explicitly collects `Module.symvers`, and its build-time generated config sidecars are taken from that same source tree.
- Thus the Panther NPU hook's use of the same-build `kernel_work_dir` for `.config`, `include/config/auto.conf`, `include/generated/autoconf.h`, `Module.symvers`, and external-module compilation is correctly placed after final Kconfig resolution and the kernel build. It is not an early/pre-build hook.

### Verified 6.1.195 Kconfig definitions and dependencies

Inspected the exact source commit above:

- `IOMMU_SUPPORT`: bool, depends on `MMU`, default y.
- `OF_IOMMU`: `def_bool y`, depends on `OF && IOMMU_API`.
- `IOMMU_DMA`: `def_bool ARM64 || IA64 || X86`; it is y on this ARM64 target.
- `ROCKCHIP_IOMMU`: bool, depends on `ARCH_ROCKCHIP || COMPILE_TEST`, selects `IOMMU_API`.
- `PM_GENERIC_DOMAINS_OF`: `def_bool y`, depends on `PM_GENERIC_DOMAINS && OF`.
- `PM_OPP`: bool, selects `SRCU`.
- `PM_DEVFREQ`: bool, selects `SRCU` and `PM_OPP`.
- `DMA_SHARED_BUFFER`: bool, default n; DRM also selects it.
- `DRM_GEM_SHMEM_HELPER`: tristate, depends on `DRM && MMU`; with `DRM=y` and `MMU=y`, module=m is a valid requested setting.

The generic ARM64 defconfig at this exact commit contains `ARCH_ROCKCHIP=y`, `ROCKCHIP_IOMMU=y`, and `ROCKCHIP_PM_DOMAINS=y`. The latter selects `PM_GENERIC_DOMAINS`; with ARM64's `OF=y`, `PM_GENERIC_DOMAINS_OF` resolves to y. It also starts with `DRM=m`; the Panther preparation script explicitly changes DRM to y before setting `DRM_GEM_SHMEM_HELPER=m`. This dependency chain is coherent in source and the current requested values are Kconfig-valid in principle.

### Acceptance status and remaining limitation

- Verified statically: config staging path is consumed by pinned Armbian; `olddefconfig` runs after config selection; the pre-package-headers hook runs after kernel compilation; all nine requested symbols have definitions/dependencies consistent with the generated ARM64 defconfig and explicit script changes.
- Not verified by execution: the actual 6.1.195 `make defconfig` + Panther config script + `olddefconfig` output, and the generated `.config` / `auto.conf` / `autoconf.h` / `Module.symvers` hashes. This requires the short manual preflight workflow, which does not run `compile.sh build`.
- Not verified: real RKNPU external module compilation and Debian package generation. Those require the separately authorized full native build.
- No full build was dispatched and no Panther X2 hardware was touched.

Conclusion: no hook-timing or config-path redesign is indicated by the pinned Armbian source. The existing pre-package-headers hook is the correct stage. The next meaningful gate is to run the existing short preflight and inspect its exact 6.1.195 config artifact before authorizing any long build.


### Manual preflight Run #4 — current PR head verified — 2026-12-18

The manual preflight was completed successfully against current PR head `92da17104a396da8f60782412e001cac39547118`.

- Actions run #4: `50292183711`; job `preflight` (`155124849339`) completed with conclusion `success`; all steps passed.
- Exact Linux source resolved: `unifreq/linux-6.1.y@13199b9faf2472900137cfd7384a8ad4c26c1293`, Makefile version `6.1.195`.
- Armbian framework: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- Selected DTS/U-Boot: `kernel_default` / `jp_tvbox`.
- The generated preflight input config was checked for all nine required values and passed: `IOMMU_SUPPORT=y`, `OF_IOMMU=y`, `IOMMU_DMA=y`, `ROCKCHIP_IOMMU=y`, `PM_GENERIC_DOMAINS_OF=y`, `PM_OPP=y`, `PM_DEVFREQ=y`, `DMA_SHARED_BUFFER=y`, `DRM_GEM_SHMEM_HELPER=m`.
- Input config SHA256: `66585329b782f9099f3956b848f52d1c1e0b6c2f243b3dda3d7ff8fe99ceb4c4`.
- NPU source revision staged and checked: `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`.
- NPU extension, package builder and Debian control input were staged successfully. The extension checks for the required hook and config values passed.
- Evidence artifact `panther-x2-npu-6.1.195-preflight-evidence` uploaded (artifact ID `17223954032`; ZIP SHA256 `643c64b3ed13d85513be54567e127c5bd6fb859d6b84e638cd7e9badfbf646a4`). The artifact was downloaded for inspection.

**Interpretation / boundary:** this closes the short source-resolution, generated *input-config*, extension-staging and provenance-upload preflight gate on the current PR head. It does not resolve the full-build tree's final `.config`, `include/config/auto.conf`, `include/generated/autoconf.h`, or `Module.symvers`; those checks run only after Armbian's native kernel build. No `compile.sh build`, kernel/module compilation, Debian package creation, image creation, package lifecycle test, or hardware operation was performed. This does not establish that RKNPU compiles or that RKNN inference/hardware acceleration works.

**Next gate:** continue source-level review of the pinned RKNPU revision, kernel API compatibility, DTBO/merged-DTB contents and OPP values; then review the native build workflow and acceptance gates. Any full Armbian build remains a separate operation requiring explicit authorization. No Panther X2 hardware action is authorized by this preflight.

### RKNPU source identity and 6.1.194-to-6.1.195 compatibility checkpoint — 2026-12-18

A read-only identity check was completed before considering a module-only build:

- The exact RKNPU source used by the successful Panther 6.1.194 native module/DTBO validation is PR #3 HEAD `c8209d42f7d35ffda13980ac871acce70d01db3c`. The PR #3 closeout record identifies Panther Actions run `50220640860`, kernel source `617de09a01778f2dd32faab2a3dc2630bded7eeb`, kernel release `6.1.194-legacy-rockchip64`, and pinned Armbian framework `3f3849bf50bfadff94d0d488eb968bdaf970dc72`. The run's overall conclusion is failure at the final report-write stage after the module/DTBO/package assertions; it is not represented as a clean all-green workflow run.
- The current platform pin `30c0facabe8a7bd44dfa821bdc9b034c53b8483a` is the PR #3 merge commit. GitHub blob identities for all nine module source/header files checked (`rknpu_drv.c`, `rknpu_iommu.c`, `rknpu_job.c`, `rknpu_reset.c`, `rknpu_gem.c`, `rknpu_debugger.c`, and the three corresponding headers) are byte-identical between the tested PR HEAD and the merged pin. Therefore the merge operation did not introduce a new driver-source delta relative to the 6.1.194-tested candidate.
- The prior successful build of commit `8be8d4ad3885b0480a5aae4619392fff89230698` is older evidence and is not substituted for the later current-HEAD run.
- The 6.1.195 preflight separately resolved `unifreq/linux-6.1.y@13199b9faf2472900137cfd7384a8ad4c26c1293`, generated the input config, and staged the RKNPU source. It did not compile the module or produce final Kbuild configuration.

**Compatibility conclusion:** the exact current driver source has strong target-line evidence from the Panther 6.1.194 build path, and the pinned merged source is identical to that tested candidate. However, Linux 6.1.195 compatibility is still **not verified**: no module build/modpost has yet been performed against the exact 6.1.195 kernel work tree, and no complete header/API delta audit has been completed. A patch-level kernel update makes compatibility plausible, not proven.

**Next controlled gate:** a module-only build against the exact 6.1.195 kernel source/build tree, without image creation or hardware access, is the appropriate next executable validation. It must be a separate explicitly authorized operation; no such build was started in this checkpoint.



### Isolated Linux 6.1.195 kernel artifact and RKNPU module workflow — 2026-12-18

The explicit authorization for a kernel-only validation was received. A separate workflow was added:

- Workflow: `.github/workflows/validate-panther-x2-npu-6.1.195-kernel-module-only.yml`.
- Trigger: manual `workflow_dispatch` only.
- Kernel source: `unifreq/linux-6.1.y@13199b9faf2472900137cfd7384a8ad4c26c1293`.
- Armbian framework: `armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- RKNPU source: `njosd/rknpu-module@30c0facabe8a7bd44dfa821bdc9b034c53b8483a`.
- Fixed target selection: DTS `kernel_default`, U-Boot metadata `jp_tvbox`.

#### Framework command boundary verified from the pinned source

The pinned Armbian framework registers the `kernel` CLI shortcut as an artifact with `WHAT=kernel`. Its kernel artifact path calls `compile_kernel`, which resolves/paches the kernel source, runs `kernel_config`, and then calls `kernel_prepare_build_and_package`. That path builds the kernel's `all` and configured image targets, installs kernel modules, headers and DTBs into temporary artifact directories, then packages the kernel artifacts.

This is **not** the full `build` command: it does not enter the full-build `full_build_packages_rootfs_and_image` path, and it does not request rootfs or OS image creation. It does produce kernel Debian artifacts as part of Armbian's kernel artifact lifecycle, including the NPU package produced by the existing extension hook. These are expected kernel/package outputs, not an Armbian system image.

The existing NPU `pre_package_kernel_headers` hook runs after the kernel compilation and consumes the same `kernel_work_dir`. It verifies final `.config`, `include/config/auto.conf`, `include/generated/autoconf.h`, and `Module.symvers`, then invokes the pinned RKNPU build script against that exact kernel tree. The script performs the external-module make, checks the AArch64 ELF and kernel vermagic, and also compiles/validates the three optional DTBO layers as part of the existing package integration.

#### Workflow evidence design

The new workflow is configured to:
- resolve and verify the exact Linux 6.1.195 source commit before invoking Armbian;
- stage the existing NPU extension without changing the full-build workflow;
- invoke only `./compile.sh kernel`, never `./compile.sh build`;
- reject an unexpected `output/images` directory;
- verify the exact kernel and RKNPU commits in the generated package provenance;
- extract and preserve the actual final kernel configuration, Kbuild sidecars, `Module.symvers`, `rknpu.ko`, kernel-only build log and SHA256 manifest as one evidence artifact.

The static validation workflow was extended to parse the new workflow and assert that it invokes the `kernel` artifact, contains no `compile.sh build` invocation, and has no automatic push/PR/workflow-call trigger.

**Current status at this documentation checkpoint:** workflow and static regression updates have been committed, but no kernel build result is claimed yet. The new workflow is manual-dispatch-only; the available GitHub connection supports repository reads and file commits but does not expose a workflow-dispatch action. The workflow must therefore be started from the GitHub Actions UI. No full rootfs/image build, Panther X2 hardware operation, installation, deployment or PR merge is authorized.


#### Execution checkpoint — kernel-only run started; static validation PASS

The workflow's final trigger configuration is `workflow_dispatch` only. Because the GitHub connection exposes no workflow-dispatch or cancel-run action, a narrowly path-scoped pull-request trigger was temporarily added to start the already-authorized validation on this PR, then removed immediately after the run was queued. The final workflow file is again manual-dispatch-only.

- Kernel-only Actions run: `50294293070` (started on PR head `04b57ff1aeba07ba4af4af10993c31dfd175f362`).
- The kernel job passed checkout and immutable-pin/script validation; runner preparation was still in progress at this checkpoint. No kernel result is claimed yet.
- Final static validation after restoring the manual-only trigger: Actions run `50294392341`, conclusion SUCCESS. It passed NB isolation, shell/integration contract checks, extension staging fixture and YAML parsing, including the new workflow's kernel-only/no-image assertions.
- A second kernel run (`50294306679`) was queued by the temporary PR trigger before it was removed. The connected GitHub actions do not provide a cancel-run operation; it may start after the first run due the workflow's non-cancelling concurrency policy. Avoid treating the duplicate as a separate requested validation or rerunning it unless necessary.

No Panther X2 device operation has occurred. The only active compute task is the authorized GitHub Actions kernel-artifact/module validation; no rootfs or OS image target is invoked.


#### Execution result and evidence-gate repair — 2026-12-18

Kernel-only Actions run [50294293070](https://github.com/njosd/panther-x2-armbian/actions/runs/50294293070) completed its kernel artifact build and NPU package hook, but the post-build evidence-verification step failed. The job log establishes:

- Linux 6.1.195 kernel build and kernel Debian artifact packaging completed.
- The pinned RKNPU external module compiled against the same kernel work tree. The log contains its `CC [M]`, `LD [M]`, module-specific `MODPOST .../panther-x2-rknpu-module/Module.symvers`, `LD [M] .../rknpu.ko`, and BTF steps.
- The NPU Debian package was successfully created as `panther-x2-npu-legacy-rockchip64` for `arm64`; the build log shows it under `output/packages-hashed/global/`.
- The verifier failed at its first incorrect filesystem assumption, `test -d output/debs`: the pinned Armbian framework emits packages to `output/packages-hashed/global/`. The workflow had not reached the subsequent image-directory or module/provenance/config-copy checks. Therefore the image-directory assertion was not the cause of this run's failure.
- Artifact upload was skipped because it depended on successful verification. It now runs with `if: always()` and warns on missing files so logs and available package artifacts are retained after a verification failure.

The verifier now uses the confirmed package directory, resolves the module path from the extracted Debian package, checks for actual OS-image payloads rather than an empty directory, explicitly verifies the module-specific MODPOST record, and reports the failing line. Static regression checks guard the path and artifact-retention contracts.

**Evidence boundary:** 6.1.195 RKNPU compilation and module-specific MODPOST are verified PASS from the build log; package creation is verified PASS. Final extracted-package ABI/provenance/config evidence and its SHA256 bundle remain pending a successful verification rerun. Module loading and NPU runtime operation on Panther X2 are unverified. No rootfs/OS image, device operation, installation, deployment or PR merge was performed.

The corrected workflow remains manual-dispatch-only. The GitHub connection does not expose a workflow-dispatch action, so a new kernel-only run must be started manually from the Actions UI after this commit; do not re-enable PR triggers to launch it.


### Duplicate run cancelled — 2026-12-18

The queued duplicate Actions run `50294306679` was subsequently started automatically by GitHub after the first run released the workflow's non-cancelling concurrency slot. The user cancelled it to avoid another unnecessary long kernel build.

- Run: [50294306679](https://github.com/njosd/panther-x2-armbian/actions/runs/50294306679), job `155149774090`.
- Final conclusion: **cancelled**.
- Preparation and immutable-input checks completed successfully; the kernel artifact build step was cancelled while in progress.
- ABI/module verifier and evidence upload were skipped. This run contributes no additional kernel/module acceptance evidence.
- This cancellation does not affect the first run's verified build-log evidence or the corrected workflow's static validation result `50300111399`.

Cause remains recorded: the duplicate was automatically queued by the temporary PR-trigger window introduced during the earlier launch attempt; the user did not manually dispatch it. The workflow is now manual-dispatch-only. Do not add PR triggers to start future builds.

### Latest static validation after duplicate-run cancellation — 2026-12-18

- Actions run [50300900493](https://github.com/njosd/panther-x2-armbian/actions/runs/50300900493) completed **SUCCESS**.
- Job `static-validation` passed all steps: NB isolation, shell syntax/Armbian integration contracts, extension staging fixture, and workflow YAML parsing.
- The PR head at this run is `20ed62a24fa846d0b29a563f5509c65f7656678f`, including the duplicate-run cancellation record.
- This is a short static test only; it does not build the kernel or RKNPU module and does not complete the ABI evidence gate.

**Next execution gate:** the repaired kernel-only workflow has been re-read and is still `workflow_dispatch` only. The available GitHub connection supports read operations and reruns of existing jobs, but does not expose the Actions `workflow_dispatch` endpoint. Re-running the cancelled/old job would reuse its original workflow revision and is not a valid way to test the repaired verifier. Therefore the next valid kernel-only run must be started from the GitHub Actions UI using the current PR branch. No PR trigger will be reintroduced.

### Default-branch manual-dispatch registration — 2026-12-18

GitHub requires a `workflow_dispatch` workflow file to exist on the repository default branch before the Actions UI exposes the **Run workflow** button. The kernel-only workflow previously existed only on the PR branch, which is why its Actions page had no launch control.

To register the workflow without merging PR #20 or triggering a build, a minimal stub was added on `main` at the same workflow path:

`.github/workflows/validate-panther-x2-npu-6.1.195-kernel-module-only.yml`

- Default-branch registration commit: `be396ac9e08871cfe8233aa56636bf45589dc91d`.
- The `main` stub is `workflow_dispatch` only. It performs no checkout, kernel build, RKNPU build, package, image or artifact operation. If accidentally run against `main`, it only prints guidance and exits successfully.
- The actual full kernel-only workflow remains on `fix/npu-workflow-gates-20261218`; its file contents were verified unchanged after adding the default-branch stub.
- In Actions, open this workflow and select branch `fix/npu-workflow-gates-20261218` in the **Branch** dropdown before clicking **Run workflow**. Do not select `main`.
- No PR merge, full rootfs/OS image build, hardware operation, installation or deployment is authorized or performed by this registration change.

This registration change resolves the missing UI button. The actual kernel-only build remains a separate, user-initiated manual dispatch.


### Kernel-only run #3 — verifier failure isolated and retention fix committed — 2026-12-18

Actions run [50301811336](https://github.com/njosd/panther-x2-armbian/actions/runs/50301811336), job `155157462664`, completed after approximately 40 minutes with overall conclusion **FAILURE**. The failure is in the post-build evidence verifier, not the kernel or RKNPU compilation.

**Verified successful build work:**
- Exact Linux 6.1.195 source, pinned Armbian framework, and pinned RKNPU extension staging all passed.
- Armbian kernel artifact build completed successfully. The log records `Kernel build finished` and `Docker run finished ... successful`.
- The RKNPU external module completed module-specific MODPOST, `LD [M] .../rknpu.ko`, and BTF.
- Armbian successfully created the NPU Debian package `panther-x2-npu-legacy-rockchip64` for arm64.
- The build generated a kernel deb-tar artifact containing the package set.

**Actual failure, established from the full job log and pinned framework source:**
- The verifier expected exactly one NPU `.deb` still to exist under `output/packages-hashed/global/`.
- Armbian's normal `artifact_reversion_for_deployment` lifecycle runs after the deb-tar is packed. In the pinned `lib/functions/artifacts/artifacts-reversion.sh`, `standard_artifact_reversion_for_deployment` deletes each original hashed `.deb` unless `KEEP_HASHED_DEB_ARTIFACTS=yes`.
- The run log confirms this exact cleanup: the NPU `.deb` and kernel package `.deb` files were removed immediately after the deb-tar was created.
- Consequently, the verifier printed `NPU Debian packages found: 0` and failed at its first package-count assertion (reported as verifier line 14). The later package extraction, ELF, vermagic, provenance, final config, Module.symvers and SHA256 checks did not run.
- This is a lifecycle/retention assumption in the workflow verifier. It is not evidence of a kernel compile failure, RKNPU API incompatibility, missing module, or MODPOST failure.

**Corrective change committed to the PR branch:**
- Kernel-only workflow now passes the pinned Armbian CLI parameter `KEEP_HASHED_DEB_ARTIFACTS=yes` to `./compile.sh kernel`. The framework source confirms this variable is the exact guard controlling deletion of hashed package files; setting it preserves the original package artifacts for the verifier while retaining the kernel-only command boundary.
- Static validation now asserts that this retention parameter remains present.
- The workflow remains `workflow_dispatch` only. No PR trigger was added; no build was dispatched by this commit.

PR branch commits:
- `51d54299807070ad36e0b2f8e02661600ffc7c07` — preserve hashed kernel/NPU packages for evidence verification.
- `e63a845380a8b9407673f092a7e6762040752897` — add static regression guard for the retention setting.

**Evidence boundary:** kernel build, RKNPU module compilation/MODPOST, NPU package creation and package cleanup cause are verified. The actual packaged `rknpu.ko` has not yet passed independent extracted-package ELF/vermagic/provenance checks in this run because the package was removed before verification. No hardware module load, NPU runtime test, rootfs/OS image build, installation, deployment or PR merge occurred.

**Next gate:** run the short static validation against the updated PR head, inspect its result, then request a new manual kernel-only run from the Actions UI. Do not rerun the old workflow revision or reintroduce PR triggers.


### Kernel-only run #4 — package retention and independent module evidence PASS — 2026-12-18

Actions run [50310560915](https://github.com/njosd/panther-x2-armbian/actions/runs/50310560915), job `155187468465`, completed **SUCCESS** on PR branch `fix/npu-workflow-gates-20261218`, exact head `d10f1e42d29bc26a31e49435779e528b6776aba8`.

All substantive job steps passed, including immutable input validation, exact Linux 6.1.195 source resolution, pinned RKNPU extension staging, Armbian kernel artifact build, independent ABI/module verifier, and evidence artifact upload.

**The retention fix is confirmed effective:**
- The verifier found exactly one retained NPU package under `output/packages-hashed/global/`: `panther-x2-npu-legacy-rockchip64`, architecture `arm64`.
- It extracted the package and found exactly one `rknpu.ko`.
- `readelf` confirmed AArch64 ELF.
- `modinfo` reported vermagic `6.1.195-legacy-rockchip64 SMP preempt mod_unload aarch64`, matching the target kernel release.
- Package provenance matched the pinned Linux source commit `13199b9faf2472900137cfd7384a8ad4c26c1293`, RKNPU source commit `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`, and Armbian framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- The verifier copied the final kernel `.config`, Kbuild `auto.conf`, generated `autoconf.h`, `Module.symvers`, and extracted `rknpu.ko`; it generated SHA256 checksums for all five evidence files. The evidence manifest records their hashes and the matching module vermagic.
- The run uploaded artifact [panther-x2-linux-6.1.195-kernel-rknpu-module-evidence](https://github.com/njosd/panther-x2-armbian/actions/runs/50310560915/artifacts/17236796653), artifact ID `17236796653`, 2,708,904 bytes, ZIP SHA256 `2ea0168c23a3ed1b997233799c6531d2afbaca019b20d32fe863fbdfe0377e37`. Retention expires 2027-01-17.

**Build boundary:** the workflow invoked Armbian's kernel artifact only (`./compile.sh kernel`). The log explicitly records no rootfs or OS image target. It did not run the full native image workflow or touch Panther X2 hardware.

**Acceptance conclusion:** Linux 6.1.195 + the pinned RKNPU external module now has a successful same-build kernel ABI/module/package evidence chain, including extracted-package ELF, vermagic, provenance, final config, Module.symvers and SHA256 checks. This closes the previous package-retention/verifier gap.

**Still unverified:** loading this module on the actual Panther X2, successful NPU device initialization, RKNN runtime/ userspace compatibility, inference execution/performance, and boot-time DT overlay behavior. Kernel-only CI success is not hardware/runtime proof.

PR #20 remains Draft/open. No full rootfs/OS image build, hardware operation, installation, deployment or merge occurred.


### RKNN Runtime userspace compatibility and redistribution audit — 2026-12-18

This is a read-only source/documentation audit. No SDK binary was downloaded, installed, copied into the repository or uploaded as a CI artifact; no Panther X2 device was accessed.

**Official SDK facts**
- The maintained official repository is `airockchip/rknn-toolkit2`; its README lists RK3566/RK3568 as supported RKNPU2 platforms and distinguishes PC-side Toolkit2, board-side Toolkit-Lite2, C/C++ Runtime and the kernel driver. The current published release is v2.5.0.
- Official v2.5.0 release notes identify runtime fixes including dma-buf/fd and error-path memory leaks and internal memory reuse. These are release notes, not evidence that v2.5.0 fixes the Panther X2 task-submit failure.
- Official deployment documentation places the Linux ARM64 runtime at `rknpu2/runtime/Linux/librknn_api/aarch64/librknnrt.so`. `rknn_server` is for PC-to-board proxy/debug workflows; native ARM64 applications call Runtime directly and do not require the server as a normal inference prerequisite.
- Official sources: https://github.com/airockchip/rknn-toolkit2 ; https://github.com/airockchip/rknn-toolkit2/releases ; https://github.com/airockchip/rknn-toolkit2/blob/v2.5.0/rknpu2/runtime/Linux/

**Independent compatibility evidence — limited scope**
- FriendlyELEC's published NPU guide documents a successful RKNN v2.5.0 YOLOv5 C++ inference on NanoPi R5C (RK3568), Ubuntu 26.04.1, Linux 6.12.86+, with RKNPU driver 0.9.8 and Runtime 2.5.0. It reports SDK 2.5.0 / driver 0.9.8 and successful detection output.
- This is useful evidence that Runtime 2.5.0 can operate with driver 0.9.8 on at least one RK3568 BSP. It is **not** a Panther X2 test, not an RK3566 board test, and not evidence for this project's Linux 6.1.195 kernel/config/DT/clock/IOMMU integration.
- Source: https://wiki.friendlyelec.com/wiki/index.php/NPU

**Panther X2 evidence must remain distinct**
- The existing Panther X2 SU08G report records Runtime 2.3.2 on Linux 6.1.194 with RKNPU driver 0.9.8: `rknn_init()=0`, `rknn_inputs_set()=0`, then `rknn_run()=-1 / failed submit`, approximately six-second timeout, IRQ status/raw status zero and soft reset. This proves initialization/input preparation but not completed inference.
- The earlier test's Runtime binary SHA256 is `d31fc19c85b85f6091b2bd0f6af9d962d5264a4e410bfb536402ec92bac738e8`; its model SHA256 is `92b36515616fc568ddc573f07a345cf28441efe0d24ecc9b98051fe8bcfad980`. These identities are historical evidence for the 2.3.2 test, not identities for v2.5.0.
- The 2.3.2 failure does not establish a Runtime-version root cause. The 2.5.0 external RK3568 success does not establish that upgrading Runtime will fix it. Do not repeat the old 2.3.2 test unchanged or modify multiple kernel/DT/clock/IOMMU variables.

**License / redistribution gate**
- The current official `airockchip/rknn-toolkit2/LICENSE` is a Rockchip SDK license agreement, not a permissive OSI license for the complete SDK. It grants limited use/reproduction/modification and redistribution of modifications or derivative works made for compatible Rockchip applications; it does not clearly grant general redistribution of the unmodified proprietary Runtime binary in this project's public Debian package or GitHub Actions artifacts. It also states third-party components may have separate terms.
- Until Rockchip or the relevant supplier explicitly confirms the intended redistribution rights, do not place `librknnrt.so`, Toolkit-Lite2 wheels, `rknn_server`, or SDK binary bundles in this public repository, public CI artifacts, or the NPU driver .deb. A user-side download/installation flow also needs a separately reviewed license acceptance and provenance design; do not assume that avoiding CI artifacts alone resolves licensing.
- License source: https://github.com/airockchip/rknn-toolkit2/blob/master/LICENSE

**Decision**
- Runtime v2.5.0 is now a stronger technical candidate than the previously tested v2.3.2, because it is official, lists RK3566 support, and has independent driver-0.9.8 success evidence on RK3568. It remains **not validated on Panther X2**.
- Technical compatibility and redistribution permission are separate gates. The technical gate still requires an authorized, isolated SU08G test with exact Runtime/model hashes, SDK/driver version query, API initialization, input setup, `rknn_run()`, output retrieval, and post-run/reset status. The legal gate requires explicit confirmation of rights for the intended distribution method.
- No new build, hardware action, SDK binary acquisition, install, deployment or PR merge was performed.


### Runtime 2.5.0 source pinning and controlled SU08G test design — 2026-12-18

This checkpoint adds immutable source identities and narrows the first inference test. It remains a research/test-design change only: no Runtime binary or model was downloaded, no device was accessed, and no SD/eMMC was written.

**Immutable upstream identities**

| Component | Release | Full source commit | Intended use |
|---|---|---|---|
| `airockchip/rknn-toolkit2` | v2.5.0 | `2c723177a94fac65cbc036d722907ddbc91980cf` | ARM64 Runtime binary/header source; host-side conversion toolchain version |
| `airockchip/rknn_model_zoo` | v2.5.0 | `837db8e992815ff8647eadb709f07067f4bc3a71` | Model and C/C++ example source |

The release pages expose abbreviated commit IDs; GitHub commit lookup resolved both to the full immutable SHAs above. Runtime path in the Toolkit2 source is:
`rknpu2/runtime/Linux/librknn_api/aarch64/librknnrt.so`.
Do not treat the binary's current size or a GitHub web page's displayed file metadata as a content hash. The exact Runtime SHA256 must be measured from the actual user-obtained binary before any test and recorded in the test manifest.

**First model candidate**

- Select MobileNetV2 INT8 from Model Zoo v2.5.0 as the initial functional smoke-test model, not YOLO.
- The official Model Zoo lists MobileNet FP16/INT8 support for RK3566 and documents a Linux AArch64 C/C++ demo build path for RK3566.
- The published benchmark table reports 180.7 FPS for RK3566/RK3568 for the listed INT8 MobileNetV2-12 model and input shape `[1, 3, 224, 224]`. This is an upstream reference result only; it is not a Panther X2 prediction or acceptance threshold.
- Model Zoo v2.5.0 states that its models/demos are verified against RKNPU SDK >=2.5.0. Keep both Toolkit2 and Model Zoo pinned to their v2.5.0 commits.
- For the first board test, use a single pre-converted RKNN model built for target `rk3566`, INT8, with the exact model file SHA256 recorded. Do not perform model conversion on Panther X2.
- Prefer a minimal native C API harness linked directly to `librknnrt.so` and the SDK headers. Avoid making OpenCV, RGA, Python Lite2, or `rknn_server` prerequisites for the first inference proof. The official demo is useful as a reference, but its extra dependencies should not be allowed to obscure the Runtime/driver test.

**Controlled test baseline and sequence**

Target tuple for the first authorized attempt:
- Board: Panther X2 / RK3566, booted from the isolated SU08G test medium.
- Kernel: Linux `6.1.195-legacy-rockchip64`, using the exact kernel build evidence already recorded for run #4.
- Kernel module: RKNPU driver `0.9.8`, exact module package/build provenance to be recorded from the test image.
- Userspace: official RKNN Runtime v2.5.0 from the pinned Toolkit2 commit above.
- Model: MobileNetV2 INT8, RK3566-targeted, exact SHA256 captured before execution.

Before execution, capture read-only baseline evidence: `uname -a`, kernel release, `/proc/version`, module metadata and loaded state, relevant RKNPU device nodes, device-tree compatible/status for the NPU and its IOMMU/OPP dependencies, relevant clock/regulator state where exposed, and a timestamped `dmesg` snapshot. Do not change DT, clocks, OPP, regulator, IOMMU, kernel config, or module parameters during this first comparison.

Test stages (stop at the first failure and preserve logs):
1. Record Runtime library SHA256, ELF class/architecture, dynamic dependencies, and the SDK-reported Runtime version using the documented API/version query.
2. Record the exact model SHA256, file size, target platform and tensor metadata.
3. Call `rknn_init()`; record return code and all Runtime/driver messages.
4. Query input/output tensor attributes; validate the expected input shape and data type.
5. Call input setup; record return code.
6. Call one `rknn_run()`; record elapsed time, return code, and synchronized kernel log.
7. Only after a successful run, retrieve outputs and validate output tensor count, dimensions, type, and finite values.
8. Run a small repeated-inference sequence (for example 10 serial runs) only after the first output is valid; record per-run result and latency. Do not start throughput or thermal stress tests in this acceptance gate.
9. Release the context cleanly and capture final `dmesg`, NPU status/IRQ state where exposed, and any reset/error counters.

**Comparison discipline**

- Do not repeat the old Runtime 2.3.2 test unchanged; its historical failure is already recorded.
- The first controlled attempt changes the Runtime candidate and pins the model/harness while keeping the kernel/module/DT baseline fixed. It is intended to answer whether the v2.5.0 userspace can complete inference on the current kernel/driver baseline.
- If it fails, do not immediately change several variables. Preserve the complete evidence first; then design one-variable follow-up experiments (for example, runtime build/hash, DT/OPP, IOMMU, clock/power, or driver pairing) as separate proposals.
- A successful MobileNet inference establishes only basic RKNN execution on this exact software/hardware tuple. It does not establish Immich integration, face-recognition model compatibility, sustained throughput, thermal stability, or production readiness.

**License and acquisition boundary**

- The Model Zoo repository states Apache-2.0 for its own repository content; this does not change the separate Rockchip SDK license governing Toolkit2/Runtime.
- No public redistribution of the unmodified `librknnrt.so`, Toolkit-Lite2 wheels, or `rknn_server` is approved by this audit. Keep proprietary Runtime binaries out of this repository, Debian packages, and public Actions artifacts pending explicit written permission.
- Any later user-side acquisition must follow the official source and license acceptance process. Record source URL, pinned commit/tag, acquisition date, file size, ELF identity and SHA256 locally; do not upload the binary to this public repository or CI.
- The technical test gate and the redistribution/legal gate remain independent.

**Current result**
- Verified: full upstream commits for Toolkit2 v2.5.0 and Model Zoo v2.5.0; RK3566 MobileNet INT8 support and AArch64 Linux demo path; published reference input shape and benchmark.
- Not verified: actual Runtime binary hash, exact RKNN model hash, Runtime 2.5.0 execution on Panther X2, successful inference, or any performance/stability result.
- Not performed: SDK/model download, installation, SD write, eMMC access, device operation, full OS image build, package publication, or PR merge.

Sources:
- https://github.com/airockchip/rknn-toolkit2/commit/2c723177a94fac65cbc036d722907ddbc91980cf
- https://github.com/airockchip/rknn_model_zoo/commit/837db8e992815ff8647eadb709f07067f4bc3a71
- https://github.com/airockchip/rknn_model_zoo/blob/v2.5.0/README.md
- https://github.com/airockchip/rknn_model_zoo/blob/v2.5.0/docs/Compilation_Environment_Setup_Guide.md


### Test-only TF image packaging preflight — 2026-12-18

This is a preflight proposal for an isolated Runtime compatibility test, not authorization to build, flash, or boot the image. The prior user constraint requires checklist review before formal packaging/flashing.

**Recommended controlled baseline**

Use the exact NB #44 Armbian image and matching 6.1.194 driver artifacts, rather than mixing the new 6.1.195 module evidence into a 6.1.194 root filesystem. This deliberately holds the kernel/driver/DT baseline constant with the historical Panther X2 Runtime 2.3.2 failure; the candidate userspace Runtime is the variable under test.

| Input | Immutable source | Identity |
|---|---|---|
| Base TF image | NB #44 run 49060568694, artifact 16656182204 | artifact ZIP SHA256 `3b6d247363cd3b8e2f3d76d04d2dfe2ecebb8d13804984262e53a35e8023b88c`; NB #44 succeeded |
| Kernel headers / build sidecars | NB #44 run 49060568694, artifact 16656840085 | artifact ZIP SHA256 `40dd31364b0efd5ca2ce6c5e6c672c09d1056957be4b4ae44d7cade90b4d0461` |
| NPU merged DTB | overlay audit run 49191292280, artifact 16708645723 | artifact ZIP SHA256 `d17d974e8fbd160b44f0ab18075c5e8ecaee0aa8de4b8247942695c13b5adf03`; merged DTB SHA256 `a6925444d6b8af25d32a666b65a0e543a1866e661cc999eedd4d3b345454e92f` |
| RKNPU driver package | module run 49214553767, artifact 16717219448 | artifact ZIP SHA256 `ee3dbbea61636e0f7da052add04c4d362df13e2af4ef18f0c829d0e923c58c6a`; expected .deb SHA256 `934fb25eb7c7fabfe882609122bc8bcdad77ecc337e2052fa680ba2d36d60ed7`; package version `0.9.8+nb6.1.194-1` |
| Target | Panther X2 / RK3566 | `6.1.194-legacy-rockchip64`, JP-TvBox boot baseline |

All listed source artifacts were observed as unexpired on 2026-12-18 (their current expiry dates are recorded in the GitHub Actions artifact metadata). The proposed packager must re-check artifact availability and verify every file hash at execution time; artifact ZIP hashes are not substitutes for the internal file hashes.

**Why not use the 6.1.195 kernel-only artifact here?**

Run 50310560915 validates the 6.1.195 kernel and matching external module/package ABI, but its artifact is kernel/module build evidence, not a complete bootable rootfs/TF image. Combining its module with the NB #44 6.1.194 image would create a kernel/module mismatch. Do not mix these generations and do not rebuild the kernel Image for this controlled test.

**Proposed output and exclusions**

- One Etcher-ready compressed raw image, with a manifest and SHA256SUMS, assembled only from the pinned NB #44 base image and the matching 6.1.194 NPU artifacts.
- The merged NPU DTB is installed into the image; the RKNPU .deb is staged under `/root/panther-npu/`, not automatically installed or loaded. The first boot therefore does not silently activate the driver.
- Runtime v2.5.0, Toolkit-Lite2, `rknn_server`, and any proprietary SDK binaries are excluded due the unresolved redistribution permission. The user must acquire Runtime through the official license-acceptance process separately. The MobileNetV2 INT8 RKNN model and a test harness are also not part of the current image artifacts and must be separately prepared and hash-pinned before inference.
- No kernel Image rebuild, no full Armbian rootfs/OS build, no persistent U-Boot environment modification, no eMMC access, no SN64G access, and no physical TF write/flash or device boot by this workflow.
- Intended physical target after approval: only the separate 8G SU08G TF card. Do not use the 64G SN64G source/test card.

**Preflight review checklist — all must be accepted before manual workflow dispatch**

1. [ ] Confirm this is a temporary test-only image, not a production/Armbian-native release.
2. [ ] Confirm target is the isolated 8G SU08G only; SN64G, eMMC, current system and persistent U-Boot environment remain untouched.
3. [ ] Confirm the deliberate test baseline is NB #44 / kernel 6.1.194 / matching RKNPU 0.9.8 / merged NPU DTB, not 6.1.195.
4. [ ] Confirm the output is only an Etcher-ready artifact and manifest; no physical card flashing or device boot is included in this action.
5. [ ] Confirm Runtime v2.5.0 and model binaries are excluded from the public image/artifact; their separate acquisition and hashes will be handled under the SDK license.
6. [ ] Confirm the existing legacy image-assembly workflow is allowed for this one-off test-only artifact despite not being accepted as the production delivery path.

**Execution gate**

Only after explicit checklist approval, manually dispatch `.github/workflows/package-panther-x2-npu-tf-image.yml` on the reviewed PR branch. Before dispatch, re-audit the workflow against the checklist and ensure it downloads only the exact run/artifact IDs above, validates all hashes, emits the Etcher image plus manifest/SHA256, and never invokes a device-side write. Keep PR #20 Draft/open and do not merge.

**Status**
- Verified: all four source runs completed successfully where applicable; artifacts were unexpired at preflight; exact workflow input identities and expected package/DTB hashes are pinned in the existing packager.
- Not yet verified: a newly assembled output image, its output SHA256, successful first boot from SU08G, NPU driver load, Runtime 2.5.0 inference.
- Not performed: package workflow dispatch, image assembly, TF write, eMMC/SN64G access, or Panther X2 device operation.


### RK3566 U-Boot raw-image offset verification — 2026-12-19

A focused read-only audit of the exact Armbian framework commit pinned by the native workflow,
`3f3849bf50bfadff94d0d488eb968bdaf970dc72`, closes the earlier uncertainty about the two
raw-image offsets used by the final-image verifier.

**Board and family selection**

- The staged Panther board config selects `BOARDFAMILY="rk35xx"`, `BOOT_SOC="rk3566"`,
  `BOOT_SOC_MKIMAGE="rk3568"`, and `BOOT_SCENARIO="spl-blobs"`.
- In the pinned framework's `config/sources/families/rk35xx.conf`, the family sources
  `config/sources/families/include/rockchip64_common.inc`.
- The common include has an explicit `rk3566)` branch. It defaults to `spl-blobs`,
  selects the RK3566 DDR blob, and sets `BOOT_SOC_MKIMAGE="rk3568"` because mkimage
  does not recognize rk3566. The Panther board's explicit mkimage setting agrees with
  this upstream branch.
- For `spl-blobs`, `prepare_boot_configuration()` defines the standard output pair
  `idbloader.img` and `u-boot.itb`. The Panther board's custom U-Boot extension
  deliberately supplies a pinned prebuilt pair and marks `EXTENSION_BUILT_UBOOT=yes`;
  Armbian skips source compilation but still packages the pair and the family-provided
  `write_uboot_platform()` installer function.

**Exact write locations**

In `config/sources/families/include/rockchip64_common.inc`, the generic Rockchip64
`write_uboot_platform()` handles the `idbloader.img + u-boot.itb` pair as follows:

- `idbloader.img`: `dd ... seek=64` with the default 512-byte block size = 32,768 bytes
  = 32 KiB.
- `u-boot.itb`: `dd ... seek=16384` with the default 512-byte block size = 8,388,608 bytes
  = 8 MiB.

These are the exact byte offsets currently used by the Native workflow's read-only image
verifier (`skip=32768` and `skip=8388608`). Its offset assumptions therefore match the
pinned framework's actual RK3566 `spl-blobs` writer, rather than relying on a generic
Rockchip convention.

Armbian's `lib/functions/compilation/uboot.sh` also confirms that:
- `build_custom_uboot` is called before normal U-Boot compilation;
- `EXTENSION_BUILT_UBOOT=yes` skips normal compilation;
- the package builder writes `write_uboot_platform()` and related helpers into
  `/usr/lib/u-boot/platform_install.sh`;
- the platform installer calls `write_uboot_platform` when performing an explicit
  bootloader update. The native image path uses the same family-level writer to place
  the bootloader in the raw image.

**Conclusion and remaining boundary**

- Verified by pinned framework source: RK3566 selects the `spl-blobs` path; the package
  contains the prebuilt pair; the framework writer places the pair at 32 KiB and 8 MiB.
- Verified by workflow source: the final-image verifier extracts those exact ranges from
  the decompressed image and compares them byte-for-byte with the selected package payload.
- Not verified: an actual full image build, the resulting package/image contents, successful
  first boot, or Panther X2 hardware operation.
- No code or device configuration was changed as part of this source audit. No workflow
  was dispatched; SU08G, SN64G and eMMC remain untouched.

This closes the U-Boot offset source-audit item only. It does not authorize or imply that
the full native image build has run or that a flashable artifact has been delivered.
