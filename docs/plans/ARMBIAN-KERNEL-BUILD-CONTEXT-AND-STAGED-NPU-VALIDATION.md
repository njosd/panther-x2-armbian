# Armbian Kernel Build Context and Staged NPU Validation

**Status:** Research specification, v0.1 (static source audit; implementation not yet approved)  
**Date:** 2026-12-18  
**Scope:** Panther X2 NPU validation against the pinned Armbian Framework and Linux 6.1.194 target.

## 1. Purpose and governing rule

This document defines one reusable Armbian-native kernel build context that can be consumed at different validation cutoffs:

- **L2 — external kernel module:** build the current RKNPU module against an already-built, identity-matched kernel headers/build context; complete Kbuild and modpost; verify architecture and vermagic.
- **L3 — device tree:** compile the three Panther X2 NPU overlays, merge them in the defined order into the exact target base DTB, and validate the merged FDT.
- **L4 — package lifecycle:** package the already-validated L2/L3 outputs and test Debian package metadata/install/remove behavior in an isolated test rootfs.

These are stages of one artifact/provenance pipeline, not three independently reconstructed build environments. A later stage consumes immutable outputs from earlier stages. Selecting an earlier cutoff must not run later stages.

**L2 must not rebuild the kernel Image or a complete Armbian image.** L3 must not rebuild the driver. L4 must not rebuild the kernel or driver.

## 2. Pinned source baseline audited

The Armbian Framework source reviewed for this specification is:

- Repository: `armbian/build`
- Commit: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- `lib/functions/compilation/kernel-make.sh` blob: `b79f3a5b4376304dbd5d2f57b9f8306ca31a2842`
- `lib/functions/compilation/kernel-config.sh` blob: `d948d5171caa48b8a12b248a57a5b8dc7de40817`
- `lib/functions/compilation/kernel.sh` blob: `5b5504a2fa0825e76bea8769d4ba658abd8cae83`
- `lib/functions/compilation/kernel-debs.sh` blob: `8db7c137fa80754d038c81cc09998ab9b6ec2e52`

Target kernel for the current NPU validation track:

- Kernel source commit: `617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Expected release: `6.1.194-legacy-rockchip64`
- Driver source: RKNPU PR #3 HEAD must be resolved and recorded per run; do not assume a previously observed SHA is still current.

This is a version-specific source audit, not a promise that future Armbian Framework revisions preserve the same hooks or internal variables.

## 3. What the pinned Framework actually does

### 3.1 Kernel build parameter construction

In `kernel-make.sh`, `run_kernel_make_internal()` constructs both a make-parameter array and a controlled environment array. The parameter set includes architecture, local version, compiler selection (cross-prefix or LLVM mode), kernel compiler flags, build timestamp/user/host metadata, and parallelism/compression-related options.

The function invokes the kernel make-configuration hook and then the custom make-parameter hook before executing make. It uses `env -i` and explicitly supplies the selected environment rather than inheriting the caller's full shell environment.

**Implication:** a workflow must not infer the effective Armbian build configuration from the runner's ambient environment. It must obtain the resolved values from the pinned Framework execution context or an adapter that faithfully extracts them. Do not blindly forward every Armbian parameter to an external module build; classify and pass only those required by Kbuild and the target ABI.

### 3.2 Kernel config generation

In `kernel-config.sh`, the target `.config` is selected/copied into `kernel_work_dir`, then Armbian and custom extension config hooks are applied, and `olddefconfig` normalizes the result through the Framework's kernel make wrapper.

**Implication:** the target config identity is the post-hook, post-normalization config in the actual build context. A source template config or a separately generated config is not a substitute.

### 3.3 Native build and package sequence

In `kernel.sh`:

1. `compile_kernel()` enters `kernel_prepare_build_and_package()`.
2. The normal build targets include `all` and the selected kernel image target.
3. Install targets include the kernel install target, `modules_install`, `headers_install`, and, when enabled, `dtbs_install`.
4. `kernel_build()` runs the build and install target arrays from `kernel_work_dir` through `run_kernel_make_long_running()`.
5. Only after that does the Framework enter `kernel_package()`.

**Implication:** the native build context and the packaged headers are related but distinct deliverables. The full native pipeline is useful for platform integration evidence, but is not a mandatory L2 execution path when a matching headers artifact already exists.

### 3.4 What the Armbian headers package contains

In `kernel-debs.sh`, `kernel_package_callback_linux_headers()` builds the headers package from the actual `kernel_work_dir`. It explicitly copies the build `.config`, collects kernel Makefiles/Kconfig/includes/scripts, and includes `Module.symvers` in the file list. It also preserves selected generated config state in an Armbian sidecar archive where present.

The callback then invokes the `pre_package_kernel_headers` extension hook. The hook documentation says it is for modifying the prepared headers package directory (`headers_target_dir`); the kernel source/build tree is available as `kernel_work_dir`.

The Panther NPU extension hook audited at the current full-build run commit does the following in this lifecycle:
- requires `KERNEL_HAS_WORKING_HEADERS=yes`, same-build `kernel_work_dir/.config` and `Module.symvers`, and Armbian architecture/compiler identity;
- sources `build-npu-package.sh`;
- checks out the pinned driver commit and verifies all three overlay source blob hashes;
- selects `ARCH=${ARCHITECTURE}`, `KDIR=${kernel_work_dir}`, and either GCC `CROSS_COMPILE=${KERNEL_COMPILER}` or Clang `CC=clang LLVM=1`;
- builds the module and three DTBOs, merges them against the selected installed Base DTB, validates phandles/OPPs/resources, then calls Armbian `create_kernel_deb()` to create the NPU package.

**Important boundary:** this hook runs during headers-package construction, not as a generic early kernel-build hook. It is a valid same-build native integration point because it consumes the live `kernel_work_dir` and DTB install staging paths. A standalone staged L2/L3/L4 runner must not call it blindly: it must either supply/adapt the exact Framework packaging context or define a separate package-construction path for L4. Hook execution is not equivalent to simply modifying the packaged headers directory.

### 3.5 `Module.symvers` and `modules_prepare`

The pinned Armbian headers packaging code explicitly includes `Module.symvers` from the completed kernel build tree. This is stronger evidence than assuming `modules_prepare` will produce it.

For an external module build, the adapter must verify that the matching headers artifact contains the expected `Module.symvers`. It must not silently manufacture or substitute a symbol-version file. If the artifact lacks it, fail closed and report that the prerequisite kernel build artifact is incomplete; do not escalate to a full kernel/module build without an explicit stage decision.

## 4. Stable Kernel Build Context contract

The workflow should expose a normalized, versioned context object. Its implementation is Framework-adapter-specific; its meaning is stable.

### Required identity fields

- Framework repository and exact commit.
- Kernel repository and exact source commit.
- Board/family/branch identity.
- `ARCH` and kernel source architecture (`SRCARCH`).
- Compiler mode (GCC cross-compile or LLVM/Clang), compiler identity/version, and cross-compile prefix where applicable.
- Exact kernel release from the target build tree (`make -s kernelrelease` or equivalent native result).
- Exact `LOCALVERSION`/version inputs used to produce that release.
- Post-hook normalized `.config` SHA-256.
- `Module.symvers` SHA-256.
- Headers artifact identifier, package version, and SHA-256.
- Generated headers/build-tree identity sufficient to prove it belongs to the same kernel build.
- Any ABI-relevant compiler flags required by the target config/build, recorded explicitly.
- Provenance for patches, config hooks, extension hooks, and relevant Framework scripts.

### Path and role fields

The adapter must distinguish these paths; they are not interchangeable:

- Kernel source/build tree (`kernel_work_dir` in this Framework version).
- Packaged headers root (`/usr/src/linux-headers-<release>` in a Debian package or extracted equivalent).
- External module source directory.
- Output/staging directory for validation artifacts.

Do not assume a separate `O=` output directory exists in this Framework version. The audited `kernel-make.sh` explicitly contains a TODO about introducing `O=`; this pinned Framework currently builds in `kernel_work_dir`. Future adapters must detect and represent source/output separation if a later Framework revision changes this.

### Parameter classification

The adapter must classify values into four groups:

1. **Kbuild identity/required:** architecture, source/output directory relationship, compiler mode and prefix, target release/localversion identity, and any required generated include/symbol files.
2. **ABI/compiler compatibility:** only proven necessary compiler flags and config-derived settings (for example, stack protector compatibility when required by this kernel build). Do not guess or copy all `KCFLAGS` wholesale.
3. **Reproducibility metadata:** timestamp, build user/host, source epoch; carry these when relevant to reproducibility/provenance, not as a substitute for ABI identity.
4. **Framework execution environment:** controlled PATH/PYTHONPATH, ccache/distcc and runner wrappers. These are not automatically Kbuild ABI flags; pass only what the selected toolchain/build action actually needs.

The adapter must emit the resolved command/environment manifest used by each stage, with secrets redacted.

## 5. Stage contracts

### L2 — module build and modpost

Inputs:

- Current, pinned RKNPU driver source commit.
- Exact target headers/build artifact for `6.1.194-legacy-rockchip64`.
- Validated Kernel Build Context.

Required checks:

1. Headers artifact provenance matches the requested kernel source, Framework, board/family/branch, and release.
2. `.config` and `Module.symvers` exist and their hashes are recorded.
3. Architecture/compiler selection matches the context.
4. External module build uses the driver's supported Makefile/Kbuild entry point; do not invent a parallel build recipe if the repository Makefile already defines the supported interface.
5. Kbuild completes including modpost.
6. Output is ELF64 AArch64.
7. Module vermagic exactly matches the target kernel release and expected ABI suffixes.
8. Record module SHA-256, build log, command manifest, and provenance.

Not required:

- Kernel Image rebuild.
- Complete Armbian image build.
- DTBO compilation or base-DTB merge.
- Debian package lifecycle test.

A missing or mismatched headers prerequisite is an L2 input failure, not permission to rebuild the entire kernel implicitly.

### L3 — device-tree validation

Inputs:

- Accepted L2 module artifact and its provenance (L3 does not rebuild it).
- Exact base DTB produced for the same target kernel/board/config/patch set.
- The three pinned overlay sources.

Required checks:

1. Compile Base Resource, IOMMU, and OPP/Devfreq overlays.
2. Merge in the defined order: Base Resource → IOMMU → OPP/Devfreq.
3. Use the exact target base DTB, not a similarly named DTB from another build.
4. Validate FDT structure, overlay application, NPU/IOMMU phandle relationships, enabled state, clocks/resets/power-domain references, OPP table, and expected disabled/guarded entries.
5. Record base-DTB SHA-256, overlay source blob hashes, DTBO hashes, merged-DTB hash, validation report, and provenance.

L3 may consume an existing base DTB artifact; it must not trigger a kernel rebuild solely to obtain one if a correctly identified artifact is already available. If no matching base DTB exists, report the missing prerequisite and request a separate platform-build decision.

### L4 — Debian package lifecycle

Inputs:

- Accepted L2 module artifact.
- Accepted L3 DTBO/validation outputs.
- Package metadata and install/uninstall policy.

Required checks in an isolated test rootfs/container:

1. Build package(s) without rebuilding kernel or module.
2. Validate package metadata, architecture, dependencies, file paths, permissions, and ownership.
3. Install and verify expected files.
4. Remove/purge and verify lifecycle behavior and cleanup.
5. Confirm package scripts do not automatically load a module, apply an overlay, change boot configuration, or write firmware/hardware state unless a separately reviewed policy explicitly requires it.
6. Record package hashes, logs, rootfs/test environment identity, and provenance.

L4 is a platform-package delivery gate. It is not automatically a driver-source PR merge gate.

## 6. Historical L2/L3 run reconstruction — primary evidence

The successful historical run `50075500590` / job `154381964080` was inspected from its original workflow, full job log, and evidence ZIP. It used driver source `8be8d4ad3885b0480a5aae4619392fff89230698`, not the current PR #3 HEAD; therefore it is a recipe reference, not a current-HEAD pass.

### 6.1 NB #44 headers artifact identity

- Source NB run: `49060568694`; artifact ID `16656840085`, name `panther-x2-nb-6.1.194-kernel_default-jp_tvbox-debs`.
- Artifact ZIP SHA-256: `40dd31364b0efd5ca2ce6c5e6c672c09d1056957be4b4ae44d7cade90b4d0461`.
- Headers package: `linux-headers-legacy-rockchip64_26.11.0-trunk_arm64__6.1.194-S617d-D0000-P1c28-C8bc0-H86a3-HK01ba-Vc222-Bdf9b-R448a.deb`.
- Package SHA-256: `d3554e333d5a0cf6f1b586149f81174b333bd91b6b3bd1bcadc037f8d7b9c861`; architecture `arm64`; release `6.1.194-legacy-rockchip64`.
- Debian metadata records kernel source revision `617de09a01778f2dd32faab2a3dc2630bded7eeb`, config short hash `8bc0b02d311d42f9`, patch hash `1c287e42c7eb7139`, config-hook hash `86a3f94664c3e660`, variables hash `c22207b66dc5dd57157df2cd7b9c20559b2ed8ac44b9c3c3b9704002c06b8921`, Framework bash hash `df9baea70d2c5a32`.
- Extracted `.config` SHA-256: `d5ae392c255c0c7b485cc8efa657c61fba80a96d75493933b6533678ccf8bd1e`.
- Extracted `Module.symvers` SHA-256: `4b669b067ccedc2108ac78990fed7db3f7a6d3332c23143b600a21f482014cb1` (1,215,055 bytes).
- `CONFIG_MODVERSIONS` is not set in this config. Preserve and identify `Module.symvers`, but do not claim symbol CRC enforcement was enabled.
- The package contains Makefile, `.config`, generated headers/config, and `Module.symvers`, but does not contain executable `scripts/basic/fixdep` or `scripts/mod/modpost`. The workflow generated those host tools by running kernel `prepare` against the extracted headers output tree and exact source tree.

### 6.2 Reconstructed successful command sequence

The historical workflow blob is `ec1759489c81f9f754b1c289030af3da9d208e97`. Its actual sequence:

1. Download/extract the exact NB #44 headers artifact; check release, `.config`, and `Module.symvers`.
2. Checkout exact kernel source commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`.
3. Set `ARCH=arm64`, `CROSS_COMPILE=aarch64-linux-gnu-`; verify source HEAD.
4. Resolve release with the source Makefile and `O=$KDIR`, `LOCALVERSION=-legacy-rockchip64`, `LOCALVERSION_AUTO=n`; require exact release.
5. Run top-level Kbuild `make -C "$source_tree" O="$KDIR" ... prepare` (not `modules_prepare`). Verify generated `fixdep`/ `modpost`, release header, `Module.symvers`, and stack-protector config.
6. Set `KCFLAGS="-mstack-protector-guard=sysreg -mstack-protector-guard-reg=sp_el0 -mstack-protector-guard-offset=1168"`.
7. Build the external module through the kernel source tree:
   `make V=1 -C "$source_tree" O="$KDIR" LOCALVERSION=... LOCALVERSION_AUTO=n M="$DRIVER_DIR" modules -j1`.
8. Verify the compile log contains the three canary flags; inspect modinfo; verify ELF64/AArch64; record SHA-256.

The build log explicitly shows `scripts/Makefile.modpost` invoking `scripts/mod/modpost`, followed by module finalization and linking. Modpost completion is therefore directly evidenced.

### 6.3 Historical result and caveats

- Module vermagic: `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`.
- Module SHA-256: `5789af2376b969564259b423c72510fa3206f98052df31860ea14a94d735aaf0`.
- ELF: `ELF64`, machine `AArch64`.
- The kernel package was built with GCC 13.3.0; the external module was compiled with GCC 14.2.0, and Kbuild emitted a compiler-differs warning. The build succeeded, but this is not a blanket approval of compiler mismatch. Adapter policy should prefer exact compiler identity; any mismatch must be explicitly recorded and justified.
- Historical base DTB SHA-256: `56512436e5b4edd12534133f7a7464bcf0ea8a9bc1ac4bccd542ab1a56ce1d37`; combined three-overlay DTB SHA-256: `6e20d58186ced386d2aedc4b90d11f251e13f605c9806ed3e3c6ca7b111fd075`.
- Historical evidence ZIP SHA-256: `364e69897b3a45974929ec4c49a297a76f9d4656c09413ec3496268aba8e3a57`.

**Conclusion:** L2 can reuse the matching NB #44 headers package plus exact kernel source tree, run native `prepare`, then external-module Kbuild/modpost. It does not require a kernel Image rebuild or full Armbian image build.

## 7. Current full Armbian integration run result

Run `50220640860`, job `154888740648`, has completed with overall **failure**, but the native Armbian build step itself succeeded.

- Preflight tests, pinned Framework checkout, kernel/config/DTS resolution, NPU extension staging, and exact-input assertions passed.
- `Build Panther X2 with Armbian native pipeline` passed and produced the compressed image.
- The NPU extension compiled `rknpu.ko`, built all three overlays, merged and validated them, and created the Debian package. The log records the package under `output/packages-hashed/global`.
- The later `Verify exact PR3 NPU package output` step failed immediately because it searched `output/debs`. This is an output-path assumption mismatch in the verifier, not evidence of a module, DTBO, merge, or package-construction failure.
- The NPU package creation log shows the package under `output/packages-hashed/global`; the subsequent verifier searched `output/debs`. A future verifier should use the Framework-resolved package output path or discover the exact package by package name under the known output root, then assert exactly one match.
- A separate image-build log reported inability to create `/boot/uInitrd` symlink in its rootfs environment, but Armbian nevertheless reported image creation complete. Keep this separate from NPU extension success.
- Final provenance/checksum and image/package upload steps were skipped because the verifier failed.

This run is platform-integration evidence for NPU build/package creation, not a successful end-to-end workflow and not a pure L2 result. The verifier path needs a separately reviewed correction; this audit did not modify it.

## 8. Updated evidence status and next work

### Verified from primary artifacts and pinned Framework source

- Exact NB #44 headers package, metadata, `.config`, and `Module.symvers` hashes/content were inspected.
- Historical successful L2 workflow commands were reconstructed; native `prepare`, external-module Kbuild, and modpost completion are directly evidenced for the historical driver commit.
- Current full Armbian run `50220640860` / job `154888740648` is complete: native kernel/image build, NPU module, three DTBOs, DTB merge/validation, and NPU Debian package creation succeeded. The job failed only in the subsequent exact-package verifier because it searched the wrong directory.
- Pinned Framework `compile_kernel()` is a full kernel build-and-package entry point, not a cheap context initializer. It prepares/patches the source, resolves the toolchain, configures the kernel, then calls `kernel_prepare_build_and_package()`; that path builds kernel targets and image, installs modules/headers/DTBs, and only then packages them.
- The Panther NPU `pre_package_kernel_headers` integration hook is downstream of that full kernel build. It is suitable for same-build integration, but cannot serve as the fast standalone L2 entry point.
- The Framework package writer resolves the final path as `${PACKAGES_HASHED_STORAGE}/${artifact_deb_rel_path}`; the relative path comes from `artifact_map_debs[${artifact_deb_id}]`. Therefore the observed `output/packages-hashed/global` location is a runtime-resolved artifact-store path, not a universal hard-coded `output/debs` path.

### Remaining implementation work

1. Finalize the pinned Framework adapter as a lightweight resolver/manifest exporter; it must not call `compile_kernel()` for L2/L3/L4.
2. Define a cacheable prepared-headers context keyed by Framework/kernel source identity, release, config hash, `Module.symvers` hash, architecture, and toolchain identity.
3. Finalize the compiler identity policy and distinguish `KERNEL_COMPILER` (GCC cross-prefix or the literal `clang` selector) from the actual compiler executable/version.
4. Resolve artifact-store paths from Framework maps and runtime variables; never hard-code `output/debs`.
5. Define L4's isolated package context and package-output contract without re-entering the full kernel build pipeline.

No workflow was modified and no new build was triggered during this audit.

## 9. Current PR #3 L2 workflow comparison

The current main-branch workflow `.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` (blob `dc61158ddeb6581b83c5f245ad193a2198f4f966`) was compared with the reconstructed historical successful recipe.

### What it already gets right

- Pins the current driver commit `c8209d42f7d35ffda13980ac871acce70d01db3c`, kernel source commit, NB headers run/artifact, exact headers package SHA-256, and expected release.
- Verifies the NB build manifest's source repository/commit and the downloaded headers package checksum/architecture.
- Verifies `.config`, `Module.symvers`, generated autoconf and kernel release files, then records config/symvers hashes.
- Supplies the Armbian release suffix as `LOCALVERSION=-legacy-rockchip64`; this addresses the earlier vermagic/release mismatch.
- Separates module build from full image build and uploads build evidence.

### Differences and remaining evidence requirements

1. **Preparation entry point:** current workflow runs `make -C "$KDIR" ... modules_prepare`; historical recipe checked out the exact source tree and ran top-level `make -C "$source_tree" O="$KDIR" ... prepare`. These are different Kbuild entry points/targets. However, direct inspection of the extracted headers package confirms it includes the needed source-side files (`scripts/basic/fixdep.c`, `scripts/mod/modpost.c`, their Makefiles, and `arch/arm64/Makefile`) even though the executable `fixdep` and `modpost` are absent. Thus the current `modules_prepare` route is plausible and follows the normal external-module preparation target; it is not proven defective. Its output must be checked to confirm host tools are generated and the subsequent modpost completes.
2. **External Kbuild entry:** current workflow runs `make -C "$KDIR" ... M=... modules`; historical run invoked the kernel source tree with `-C "$source_tree" O="$KDIR"`. The current driver Makefile's `all` target itself delegates to `make -C "$(KDIR)" M=... modules`, so the current workflow matches the driver's supported Makefile convention. The adapter should model both forms explicitly: packaged headers as a self-contained source/output tree versus separate source tree plus `O=` output tree.
3. **ARM64 stack protector flags:** the current headers package's `arch/arm64/Makefile` conditionally adds `-mstack-protector-guard=sysreg`, `-mstack-protector-guard-reg=sp_el0`, and the per-task canary offset when `CONFIG_STACKPROTECTOR_PER_TASK=y`. The NB #44 config has both `CONFIG_STACKPROTECTOR_PER_TASK=y` and `CONFIG_CC_HAVE_STACKPROTECTOR_SYSREG=y`. Therefore the current workflow may receive these flags automatically without an explicit `KCFLAGS`; the historical workflow's explicit `KCFLAGS` was a belt-and-suspenders measure. The current workflow should enable verbose Kbuild logging and assert the actual compiler command contains the expected flags before claiming this ABI detail is verified.
4. **Compiler identity:** current workflow installs GCC 14 for the module and host GCC from Ubuntu. NB #44 package metadata does not state the kernel compiler version; historical log shows GCC 13.3.0 for the kernel and GCC 14.2.0 for the module. Current workflow records compiler versions but does not enforce an exact match. Prefer a compiler match where feasible; otherwise preserve the observed mismatch warning and explicitly validate the resulting module.
5. **LOCALVERSION_AUTO:** historical recipe explicitly sets `LOCALVERSION_AUTO=n`. Current workflow supplies `LOCALVERSION` and checks both generated UTS release and computed `kernelrelease`; the packaged config does not enable `CONFIG_LOCALVERSION_AUTO`. Still, the adapter should record the effective value/behavior so later Framework versions do not silently alter release resolution.

**Decision:** the current L2 workflow uses a viable packaged-headers Kbuild route and the correct driver Makefile convention. It is not yet fully evidenced because it has not run against the current PR #3 HEAD with verbose compiler-command capture and a successful modpost report. The historical separate-source/`O=` recipe remains a second proven route and should be retained as an adapter option, not forced onto every Framework version.

## 10. Framework version adapter policy

Do not encode one permanent list of Armbian make variables in the L2/L3/L4 workflows.

Each adapter is keyed by the exact Framework commit or a verified compatible version range and must:

1. Verify the Framework commit before extracting behavior.
2. Detect the relevant native function/hook signatures and required variables.
3. Resolve config, toolchain, compiler mode, localversion/release, source/output paths, and header packaging behavior.
4. Prefer native Framework functions/hooks and generated artifacts over copied internal logic.
5. Export the normalized Kernel Build Context contract.
6. Fail closed when an expected hook/API or artifact layout changes.
7. Include regression tests using captured manifests/fixtures for the supported Framework pin.

When the Framework changes, add or update an adapter and its tests. Do not silently reinterpret an older adapter against a new Framework revision.

## 11. Current evidence and open items

### Verified by static source inspection at Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`

- `run_kernel_make_internal()` constructs the native make parameter array and controlled `env -i` environment. GCC mode passes `CROSS_COMPILE`; Clang mode passes `LLVM=1`. Both standard and custom make hooks can modify the arrays before invocation.
- `kernel_determine_toolchain()` treats `KERNEL_COMPILER=clang` as the LLVM selector; otherwise it checks and versions the executable named `${KERNEL_COMPILER}gcc`. In the make parameter array, GCC mode places `KERNEL_COMPILER` in `CROSS_COMPILE` (with optional ccache/distcc prefixes). The variable is therefore not itself the compiler version or a fully resolved executable path.
- Kernel config is modified through Armbian/custom hooks and normalized by `olddefconfig`.
- `compile_kernel()` proceeds to `kernel_prepare_build_and_package()`; the latter runs kernel build/install targets and then kernel package construction. This is the expensive full native path that the staged validator must avoid when consuming existing artifacts.
- `pre_package_kernel_headers` executes inside headers-package creation, after the kernel build/install stage; it is not an early or standalone L2 hook.
- The headers package is populated from `kernel_work_dir` and explicitly includes `Module.symvers`.
- The Framework package output is composed from `PACKAGES_HASHED_STORAGE` plus the artifact-map relative path. The final directory is therefore resolved from Framework state; a verifier must discover/consume that resolved path rather than assume `output/debs`.
- The audited Framework version does not use a separate `O=` output directory in its kernel make wrapper; source comments mark that as TODO.

### Not yet verified / must not be claimed

- That a minimal Framework bootstrap can safely source and resolve all required context without entering `compile_kernel()`; this requires a controlled adapter prototype and regression test.
- That all Framework globals and artifact maps required by `create_kernel_deb()` can be initialized independently for L4 without unintended kernel build/package side effects.
- That the current PR #3 HEAD has a successful L2 run with verbose compiler command capture and explicit modpost evidence.
- That compiler mismatch can be universally accepted; historical GCC 13.3.0 kernel / GCC 14.2.0 module success is evidence for that one build only.
- That any older L3 artifact is reusable until the current overlay source blob hashes and exact base-DTB identity are rechecked.

The full integration run `50220640860` is no longer in progress; its final state and failure boundary are recorded in Section 7.

## 12. Immediate next work

1. Design the Framework adapter as a **non-building context resolver**: verify the pinned Framework commit, load only the required board/family/source/toolchain/config metadata, and emit a normalized manifest. It must reject any path that would invoke `compile_kernel()` or kernel image targets.
2. Use the existing NB #44 headers artifact for L2. Prepare the extracted headers/build tree only as required for host tools, cache that prepared context by immutable input hashes, then run external-module Kbuild/modpost. A failed module compile must be rerunnable without rebuilding or repackaging the kernel.
3. Treat L3 as a separate consumer of the exact base-DTB artifact and pinned overlay sources; it must not depend on rerunning L2 or the full kernel build.
4. Prototype L4 independently. Reuse the package metadata conventions, but isolate package staging, artifact-map resolution, package creation, install/remove tests, and output collection from the kernel build lifecycle.
5. Add adapter contract tests and stage-cutoff regression tests before wiring any GitHub Actions workflow.
6. Only after the design is reviewed, request authorization for workflow changes and a short, targeted validation run.

The immediate acceptance criterion is that selecting L2 cannot enter the native kernel build/image/package path. The first test should prove this by asserting that no kernel image/build/install target is invoked, while a deliberately failing module build remains independently rerunnable.


## 13. Native CLI initialization audit — pinned Framework

Framework commit: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.

### 13.1 Native CLI parameter handling is reusable

The pinned `compile.sh` does very little itself: it establishes `SRC`, sources `lib/single.sh`, initializes logging/traps, and calls `cli_entrypoint "$@"`. The CLI entrypoint:

1. Captures the original argv.
2. Registers native commands and handlers.
3. Parses `KEY=VALUE` arguments separately from positional command/config arguments.
4. Applies command-line values before config loading and reapplies them after config files, so CLI parameters override config defaults.
5. Resolves the command and its pre-run hooks.
6. Sources selected config files.
7. Runs the selected command handler.

This is the right native parameter transport and precedence model for Panther stages. Panther should add its stage parameters at the adapter/command layer and let Armbian continue to own argument parsing, config precedence, and board/family resolution. Do not create a parallel parser.

### 13.2 A minimal configuration path exists, but it is not side-effect-free

The kernel artifact adapter's native config-prep hook calls:

`use_board="yes" prep_conf_main_minimal_ni`

The minimal initializer performs, in order:

- `config_early_init` (including process umask and configuration tracking setup);
- optionally `check_basic_host` (skipped when `CONFIG_DEFS_ONLY=yes`);
- board configuration sourcing when `use_board=yes`;
- `config_pre_main`;
- `do_main_configuration` (initializes extension manager and invokes extension preparation hooks);
- `do_extra_configuration` (also runs extension preparation work);
- `config_post_main` (runs extension finish hooks and calculates board/kernel-related derived values according to `skip_kernel`).

This path is materially lighter than a kernel build: it does not itself call `compile_kernel()`, fetch the kernel source, apply kernel patches, generate the kernel `.config`, or invoke Kbuild. It is therefore a strong candidate for resolving board/family/source-selection metadata.

However, it is not a pure read-only function. It sources board/family/user configuration and runs extension hooks. Those scripts can mutate the current shell and may perform arbitrary work. The adapter must audit the Panther-relevant hooks and guard against downloads, host package installation, source checkout, writes outside an isolated workspace, or build invocations. `CONFIG_DEFS_ONLY=yes` only suppresses the host sanity/dependency check in this path; it does not make arbitrary config/extension code side-effect-free.

### 13.3 Important trap: the normal kernel artifact command continues into artifact acquisition

The normal kernel artifact command sequence is:

- `initialize_artifact(WHAT)` resolves the artifact handler and creates artifact functions;
- `artifact_kernel_cli_adapter_pre_run()` requests basic host dependencies and may relaunch under Docker/sudo;
- `artifact_kernel_cli_adapter_config_prep()` calls the minimal board configuration path;
- `cli_artifact_run()` performs artifact setup and then calls `obtain_complete_artifact`.

Even with `CONFIG_DEFS_ONLY=yes`, `cli_artifact_run()` still reaches `obtain_complete_artifact`; the flag suppresses ORAS setup and basic-host checks, not the artifact acquisition/build lifecycle. Therefore invoking the ordinary `kernel` artifact command is not an acceptable context-only entry point.

### 13.4 Toolchain resolution boundary

`kernel_determine_toolchain()` is called inside `compile_kernel()` after kernel source checkout, clean handling, and patch application, and before `kernel_config`. It checks target-vs-host architecture and resolves the compiler executable from `KERNEL_COMPILER` (`clang` or `${KERNEL_COMPILER}gcc`), then obtains its full version.

The function itself is comparatively narrow, but its normal call site is too late in the full compile lifecycle for a lightweight resolver. A Panther adapter may reuse the same resolution semantics after native configuration has supplied `ARCH` and `KERNEL_COMPILER`, but should not call `compile_kernel()` just to reach it. It must separately account for cross-toolchain prefixes, compiler mode, executable path, and version.

### 13.5 Current design decision

Use the native `compile.sh` / `cli_entrypoint` parameter parser and the native minimal board/family configuration path as the initialization substrate. Add a Panther-specific context-export command/adapter that terminates after validated configuration resolution and emits a normalized, immutable context manifest.

Do **not** use the normal kernel artifact command as the resolver, and do not treat `CONFIG_DEFS_ONLY=yes` as a global no-side-effects switch. Before implementing the adapter, inspect every extension hook reachable from the Panther board/family configuration and define an allowlist/denylist for resolver mode.

The remaining source audit is to map command registration/custom handler extension points and trace the exact `config_post_main` derived-variable path for `skip_kernel`, then prototype the resolver only in an isolated CI workspace with assertions that no source checkout, patch application, Kconfig write, Kbuild target, package creation, or host package installation occurred.


## 14. Native command extension points and resolved configuration export

Further audit of the same pinned Framework commit confirms an important distinction between native parameter extensibility and native command extensibility.

### 14.1 Parameters are genuinely extensible; command IDs are statically registered

The native parser accepts any syntactically valid `NAME=value` parameter, stores it in `ARMBIAN_PARSED_CMDLINE_PARAMS`, applies it before config loading, then reapplies it after each config file. This is suitable for Panther-owned controls such as stage selection, cutoff, context IDs, and artifact references. These names remain Panther adapter parameters; they are not claimed to be predefined Armbian options.

By contrast, `armbian_register_commands()` statically populates `ARMBIAN_COMMANDS_TO_HANDLERS_DICT` and `ARMBIAN_COMMANDS_TO_VARS_DICT`. `armbian_prepare_cli_command_to_run()` dynamically resolves handler functions named `cli_<handler>_pre_run` and `cli_<handler>_run`, but the command ID itself must already be in the dictionaries before config files are sourced.

The entrypoint contains an explicit TODO for a super-early userpatches config that could enable custom commands/interceptors. In this pinned Framework revision, ordinary userpatches config files are sourced later, after command registration and command resolution. Therefore a normal `config-*.conf.sh` file cannot register a new command in time for that same invocation.

**Decision:** do not assume that a Panther extension hook can register a brand-new Armbian CLI command. A true native command requires one of:
- a small, maintained Framework integration patch adding a supported registration hook before command resolution; or
- an existing native command used as the entry point, with Panther stage dispatch implemented in an already-loaded handler/hook.

The second option is preferable if it can meet the requirements without abusing an unrelated command. This needs a deliberate interface decision before implementation. Do not silently fork or replace Armbian's command parser.

### 14.2 Existing native `configdump` is a useful reference, not yet a complete replacement

The built-in `artifact-config-dump-json` command sets `CONFIG_DEFS_ONLY=yes` and runs `config_board_and_remove_useless()`. That function calls:

`skip_host_config=yes use_board=yes prep_conf_main_minimal_ni`

with `skip_kernel=no`, then determines artifact inputs and emits captured configuration variables as JSON.

This proves the Framework already supports a native non-interactive board/family configuration export command. It also confirms that `CONFIG_DEFS_ONLY` is intended for configuration-definition work, not as a universal side-effect sandbox.

However, configdump performs more than a simple kernel context export: it computes image artifact requirements and per-artifact input variables. It is useful as a baseline and potentially a source of canonical resolved variables, but we must test whether its output includes every required kernel context field and whether its extra artifact-discovery work is acceptable. Do not assume it exports a complete Kbuild-ready context.

### 14.3 Exact `config_post_main` kernel-derived values

When `skip_kernel` is not `yes`, `config_post_main()`:

1. invokes the `late_family_config` extension hook, allowing late source/branch/patch selection;
2. validates `BOOTDIR` and `BOOTBRANCH`, and derives boot/ATF/Crust source directories where configured;
3. validates `KERNEL_MAJOR_MINOR` against `KERNELSOURCE`;
4. derives `KERNEL_MAJOR` and `KERNEL_HAS_WORKING_HEADERS`;
5. derives `LINUXSOURCEDIR` from kernel series, family, architecture, and optional `KERNEL_EXTRA_DIR`;
6. derives U-Boot build intent from `BOOTCONFIG`;
7. validates userspace release/architecture combinations and fixes userspace package metadata;
8. invokes the `extension_finish_config` hook.

These are resolved configuration values and path identities, not evidence that the corresponding source trees have been checked out or prepared. In particular, `LINUXSOURCEDIR` is a derived relative worktree path; it is not proof of an existing source tree, a source commit, a patched tree, a generated `.config`, or a prepared Kbuild output directory.

The configuration path does read distribution metadata and may execute shell code from board/family/userpatches/extensions. `fix_userspace_packages_release_and_distro()` is also part of the path. Resolver mode must therefore be tested in a disposable workspace and must explicitly detect filesystem writes and subprocesses. The source audit alone cannot certify all third-party extension hooks as side-effect-free.

### 14.4 Updated architecture decision

The current best-fit architecture is:

- **Native Armbian owns:** CLI parameter parsing and precedence, board/family configuration, extension lifecycle, kernel branch/source selection, native source/patch/config/build semantics.
- **Panther adapter owns:** stage/cutoff policy, normalized context manifest, immutable artifact contracts, cache keys, stage resume rules, and strict side-effect policy.
- **Framework command integration:** unresolved choice between a small upstreamable early command-registration hook and dispatch through an existing command/hook. Do not rely on ordinary late-loaded userpatches config to register a new command.
- **Context manifest boundary:** configuration resolution exports intent and identity only. Actual source commit, applied patch set, final `.config`, compiler identity, `Module.symvers`, DTB/DTBO and package hashes are added only by the stage that produces or verifies them.

The next audit should compare the native `configdump` JSON schema against the exact Panther context fields required by L2/L3/L4, and inspect the Panther extension's reachable `extension_prepare_config`, `late_family_config`, and `extension_finish_config` hooks for side effects. No workflow or driver changes are authorized by this research step.


## 15. Config-dump coverage and Panther context manifest contract

Audited the pinned Framework's `artifact_kernel_config_dump()`, config-dump command, and the current Panther board/NPU extension source.

### 15.1 What native kernel artifact config-dump actually captures

The native kernel artifact input map explicitly captures:

- `LINUXFAMILY`
- `LINUXCONFIG`
- `ARMBIAN_KERNEL_DEB_NAME` (derived from family and branch)
- `BRANCH`
- `KERNEL_MAJOR_MINOR`
- `KERNELSOURCE`
- `KERNELBRANCH`
- `KERNELPATCHDIR`
- `ARCH`
- `EXTRAWIFI` (with Framework default)
- `KERNEL_CVE_PATCHES` (with Framework default)

The generic config-dump command captures the variables that survive its `do_capturing_defs` wrapper and also derives wanted artifact names and each artifact's declared input-variable set. This is useful for native artifact identity and cache invalidation. It is not a ready-made complete Kbuild context: the kernel artifact input map is intentionally a subset of the full shell state.

Notably absent from that explicit kernel input map are at least `ARCHITECTURE`, `KERNEL_COMPILER`, compiler executable/version, `LOCALVERSION`, `KERNEL_EXTRA_CFLAGS`, effective make environment, final generated `.config`, `Module.symvers`, prepared host tools, and the actual checked-out/patched source tree identity. Some of these may appear in the broad JSON variable capture depending on the loaded config and capture filters, but they are not guaranteed by the kernel artifact input contract and must not be treated as authoritative build outputs.

### 15.2 Panther-specific board and extension facts

The current Panther board config supplies, through its family hook:

- fixed kernel series `6.1`;
- source repository `https://github.com/unifreq/linux-6.1.y.git`;
- immutable kernel commit via `PANTHER_KERNEL_COMMIT` / `KERNELBRANCH=commit:<sha>`;
- `KERNEL_GIT_SHA1` pinned to that commit;
- `LINUXFAMILY=rockchip64`;
- `LINUXCONFIG=panther-x2-generic-6.1`;
- `KERNELPATCHDIR=panther-x2-generic-6.1`;
- `EXTRAWIFI=no`;
- Panther X2 base DTB identity via `BOOT_FDT_FILE`.

The NPU extension currently registers these relevant hooks:

- `artifact_kernel_version_parts__panther_x2_npu`: adds a digest based on Framework commit, driver commit, three overlay blob identities/order, architecture, base DTB, compiler/tool identity and extension input files;
- `artifact_kernel_extra_packages__panther_x2_npu`: registers the opt-in package ID;
- `pre_package_kernel_headers__panther_x2_npu`: builds module/DTBO/package using the live same-build `kernel_work_dir`, final `.config`, and `Module.symvers`.

The first two hooks participate in artifact identity/package mapping; the third is a packaging-time build hook and must never be run by context-only resolution. The extension's current input-digest hook also calls `git rev-parse`, `command -v`, and compiler/tool version commands; these are reads, but require the Framework checkout and selected host tools to exist. The header hook performs compilation, filesystem writes and Debian package creation and is explicitly forbidden in resolver mode.

### 15.3 Context fields: native resolution vs stage-produced evidence

The manifest is divided into three classes so configuration intent is never confused with completed build evidence.

**A. Native-resolved configuration (context stage):**

- Framework repository and exact commit;
- board, board type, board family, Linux family, branch;
- kernel series, source URL, source ref, pinned source commit (when board config provides it);
- kernel config selector and patch directory selector;
- target `ARCH` and Armbian `ARCHITECTURE`;
- target base DTB path;
- effective relevant feature switches, including `EXTRAWIFI`, NPU opt-in and DTB build mode;
- Armbian kernel artifact input-variable map and native artifact name/package map;
- resolved kernel worktree path *as a path intent only*.

**B. Kernel preparation/build evidence (produced by the stage that performs it):**

- actual source commit checked out;
- source tree clean-state and applied patch inventory/digest;
- final generated `.config` SHA256 after extension config hooks and `olddefconfig`;
- `Module.symvers` SHA256 and size;
- generated Kbuild host tools inventory/identity;
- kernel release / UTS release;
- compiler mode, executable path, full version, cross-prefix, LLVM selection and effective Kbuild flags;
- Framework make environment and relevant reproducibility metadata;
- source/output tree relationship (`-C source O=output` versus packaged headers as both source/output tree).

**C. Later-stage artifacts and verification evidence:**

- module source commit and input digest;
- module build log, modpost completion evidence, module metadata, architecture, vermagic and SHA256;
- Base DTB source/hash, each DTBO source/blob/hash, overlay order, merged DTB hash and structural/resource validation report;
- Debian package name/version/architecture, exact resolved output path, package SHA256 and install/remove test report;
- producer stage ID, context ID, artifact ID, input manifest hash, toolchain identity and output hashes.

### 15.4 Proposed normalized manifest schema (Panther-owned)

This is a contract proposal, not an existing Armbian schema or implemented file:

```json
{
  "schema": "panther.kernel-build-context/v1",
  "context_id": "<sha256-of-canonical-context-inputs>",
  "framework": {
    "repository": "https://github.com/armbian/build.git",
    "commit": "<40-hex>"
  },
  "target": {
    "board": "panther-x2",
    "linux_family": "rockchip64",
    "branch": "legacy",
    "kernel_series": "6.1",
    "arch": "arm64",
    "architecture": "arm64",
    "base_dtb": "rockchip/rk3566-panther-x2.dtb"
  },
  "kernel_source": {
    "url": "https://github.com/unifreq/linux-6.1.y.git",
    "ref": "commit:<40-hex>",
    "expected_commit": "<40-hex>",
    "config_selector": "panther-x2-generic-6.1",
    "patch_selector": "panther-x2-generic-6.1"
  },
  "native_artifact": {
    "name": "kernel-rockchip64-legacy",
    "input_variables": {}
  },
  "features": {
    "npu": true,
    "extra_wifi": false
  },
  "evidence": {
    "source_checkout": null,
    "patch_digest": null,
    "final_config_sha256": null,
    "module_symvers_sha256": null,
    "compiler": null,
    "kernel_release": null
  }
}
```

The context ID must hash canonicalized configuration inputs plus pinned source identities and relevant Framework/extension implementation identities. It must not include nondeterministic timestamps, runner paths, or outputs that do not yet exist. Stage-produced evidence is attached in immutable stage manifests linked to the context ID; it must not retroactively change the context ID.

### 15.5 Important correction to the proposed resolver design

Native `artifact-config-dump-json` is a strong reference and can provide native artifact input semantics, but should not automatically be the production resolver command. Its config-dump path computes the complete image artifact matrix and invokes each artifact's config-dump logic, which is broader than the Panther kernel/NPU stage context. The next implementation design should reuse the native board/family configuration and kernel artifact input map, while exporting only the fields required by Panther's stage contract. It must not invoke `pre_package_kernel_headers` or other build/package hooks.

No workflow, Framework, extension or driver code has been changed in this audit.


## 16. Kernel Prepare decomposition: source, patches, and final config are separate reusable outputs

Audited the pinned Framework implementations of `compile_kernel()`, `kernel_prepare_git()`, `kernel_main_patching()`, `kernel_config()`, and their helper functions. This establishes the practical stage boundaries and an important constraint: calling the native top-level `compile_kernel()` is not a safe way to resume at a later stage, because it always re-enters the earlier preparation sequence before reaching the build/package portion.

### 16.1 Native execution order and early-stop points

For the pinned Framework commit, the relevant order inside `compile_kernel()` is:

1. Resolve `kernel_work_dir` from `SRC/cache/sources/LINUXSOURCEDIR`.
2. Prepare/reuse the kernel bare repository and Git/ORAS bundle cache.
3. `kernel_prepare_git()`: call `fetch_from_repo` with the configured source URL, branch/ref, expected SHA and fixed worktree path.
4. Record the checked-out revision and revision timestamp.
5. Run `kernel_copy_extra_sources` extension hook.
6. Run `kernel_maybe_clean()` (conditional on `CLEAN_LEVEL`).
7. Run `kernel_main_patching()`.
8. Honor `PATCH_ONLY=yes` and return before configuration/build.
9. Resolve kernel version and toolchain.
10. Run `kernel_config()` (including finalization).
11. Honor DTS/config-only exits where applicable.
12. Run `kernel_prepare_build_and_package()`, which performs full kernel build/install/package.

The Framework's `PATCH_ONLY` is a genuine native stop after patch application and before configuration. The normal kernel-config command can also stop after `kernel_config()`, but its CLI lifecycle still needs careful validation before it is used as a standalone stage entry. Neither stop by itself exports a complete immutable stage manifest or guarantees that the next invocation will reuse the exact prior source worktree.

### 16.2 Source checkout is a distinct stage output

`kernel_prepare_git()` delegates to `fetch_from_repo` using:

- `KERNELSOURCE` (repository URL);
- `KERNELBRANCH` (branch/ref selector);
- `KERNEL_GIT_SHA1` (expected commit, when set);
- `LINUXSOURCEDIR` (fixed worktree location);
- the Framework-prepared bare repository.

For Panther, the board config pins `KERNELBRANCH=commit:<sha>` and `KERNEL_GIT_SHA1=<sha>`. The source stage must still verify the resulting `git rev-parse HEAD` against that expected SHA and record repository URL, exact commit, submodule state if relevant, worktree cleanliness and the source tree identity.

A source cache path is not an immutable identity. It is a mutable location under `SRC/cache/sources`; a later `fetch_from_repo`, clean, reset, or patching operation can change its contents. Therefore a stage manifest must identify the content, not merely save `LINUXSOURCEDIR`.

### 16.3 Patch application is not a harmless repeatable read

`kernel_main_patching()` performs two extension points before applying patches:

- `kernel_drivers_create_patches`;
- `kernel_extra_create_patches`.

It then invokes the Framework Python patching tool with `APPLY_PATCHES=yes`, the checked-out base revision, patch directory list, and any generated extra patch files/hashes. The patching tool is explicitly told to reset to the base Git revision and remove untracked files before applying the selected patch set.

Consequences:

- Re-entering this function on a previously patched worktree is not a valid resume strategy; it resets the worktree and reapplies the patch set.
- The patch stage must run once per fresh source-stage output (or on a disposable clone/worktree of that source output).
- It must record the exact ordered patch inventory, each patch hash, generated extra patch identities, patching tool/framework identity, and final resulting tree identity.
- `PATCH_ONLY=yes` is useful as a native boundary, but a separate invocation must import/restore the exact source artifact and reconstruct all required shell context before invoking it.
- A patched source tree must be published as an immutable stage output (archive or Git bundle/commit plus metadata), not left as an untracked mutable runner directory.

The Framework patching flow resets to the source revision and removes untracked files. Any Panther-owned files that must survive this operation need to be supplied through the appropriate tracked userpatches/extension mechanism or copied after patching through an explicit, hashed stage input. Do not rely on files copied into the kernel worktree before patch application surviving.

### 16.4 Final kernel config is a separate source-dependent stage

`kernel_config()` requires an existing `kernel_work_dir` and performs:

1. Select the configured `LINUXCONFIG` file (userpatches override or Framework config).
2. Copy it to `kernel_work_dir/.config`.
3. Call extension kernel-config hooks (including Panther/custom hooks).
4. Apply hook-announced options.
5. Run `make olddefconfig` using the selected Kbuild environment.
6. Finalize the configuration (preserving the prior file timestamp only when content is identical).

Thus the authoritative reusable config artifact is the resulting post-hook, post-`olddefconfig` `.config`, not the source defconfig. It is tied to the exact patched source tree because Kconfig defaults and symbols come from that tree. Its stage manifest must include the patched source artifact ID, selected config-file hash, extension/config-hook implementation identities and modifying-hash inputs, relevant make/compiler/host-tool identities, final `.config` SHA256, and generated release/autoconf evidence.

The first `olddefconfig` may build host-side Kconfig utilities. A config-stage cache hit therefore requires the prepared output tree and required host tools to be present or reproducibly reconstructible. Merely restoring `.config` into a different source tree is not a valid cache hit.

### 16.5 Reusable stage contract

| Stage | Native operations reused | Immutable outputs | Must not run |
|---|---|---|---|
| S1 Source | bare-repo preparation + `kernel_prepare_git()` | exact source tree snapshot/commit identity, checkout manifest | patching, config, Kbuild |
| S2 Patch | `kernel_copy_extra_sources`, `kernel_main_patching()` | patched source snapshot, ordered patch manifest, resulting tree digest | source re-fetch/reset on the patched output |
| S3 Config | `kernel_determine_toolchain()`, `kernel_config()` | final Kbuild output tree/config, release, config hash, generated host tools and metadata | full kernel Image build/install/package |
| L2+ | external module/DTBO/package-specific recipes | per-stage module, DTBO, package and verification outputs | implicit re-entry into `compile_kernel()` |

These are logical stage contracts. They do not imply that the existing Framework exports each result as a portable artifact today. A thin Panther adapter must initialize the same required native variables and call the native sub-functions directly, or use a controlled native stop command and then export/restore the resulting tree. It must not invoke the entire `compile_kernel()` merely to reach one sub-function.

### 16.6 Cache and resume rules

- S1 key: Framework commit + resolved board/family/kernel source URL/ref/expected commit + Git fetch semantics + relevant source-fetch extension identities.
- S2 key: S1 artifact ID + patch directory content/order + patching.py identity + kernel-driver patch generator identity + extra-patch hook identity and outputs.
- S3 key: S2 artifact ID + selected defconfig hash + kernel config hook identities/modification hashes + toolchain and host Kconfig tool identities + effective olddefconfig make parameters.
- A cache hit requires verifying the downloaded artifact's manifest and all payload hashes before use.
- If an upstream input changes, invalidate that stage and all descendants, but retain unaffected earlier stages.
- If only L2 driver source changes, S1-S3 remain reusable; rerun L2 and any downstream artifact whose inputs depend on that driver.
- If only an overlay blob changes, S1-S3 and L2 can remain reusable; rerun L3 and dependent L4.
- If the Framework pin, source commit, patch set, final config, or compiler identity changes, invalidate the stages whose contract includes that input.

### 16.7 Design decision

The correct unit of reuse is not an Armbian command invocation and not a directory name. It is a verified, immutable stage artifact with explicit inputs, outputs and provenance. Armbian's native functions remain the implementation of source acquisition, patching and config semantics; Panther's adapter supplies controlled stage entry/exit, artifact export/import and manifest validation.

No Framework, workflow, extension or driver code was changed in this audit.


## 17. Cross-job persistence: Armbian's in-tree Kbuild model and the reusable artifact boundary

The pinned Framework's kernel make implementation exposes a decisive constraint: this Armbian revision does **not** use a separate Kbuild output directory. `kernel-make.sh` contains an explicit TODO saying `O=path/to/binaries` is not introduced and notes the impact this would have on headers packaging. The standard make parameters contain `ARCH`, `LOCALVERSION`, compiler selection, `KCFLAGS`, reproducibility variables and extension hooks, but no `O=`. The kernel is built in-place in `kernel_work_dir`.

### 17.1 Consequence: source tree and build output are currently one mutable tree

Under this pinned Framework design, the working tree contains both:

- versioned source files and patch results;
- generated Kbuild state and outputs, including `.config`, `include/config`, `include/generated`, generated headers, scripts/host tools, `Module.symvers`, and (after full build) kernel objects and images.

Therefore a manifest cannot honestly describe separate source and output directories for the native build. S1/S2 represent source snapshots; S3 is a configured Kbuild workspace derived from S2. If a future Framework adapter introduces `O=`, that is a material build-context change and requires a new stage contract and validation.

### 17.2 The Debian headers package is a curated development interface, not a complete Kbuild workspace

The native headers packaging callback copies a selected subset from `kernel_work_dir`:

- Makefiles/Kconfig and relevant source/header files;
- `arch/*/include`, `include`, `scripts`, selected architecture scripts;
- `Module.symvers`;
- `.config`;
- tools source files (with later trimming/cleanup).

It deliberately cleans script/tool build outputs in the package staging directory and removes some tool subtrees. It also preserves build-time generated configuration state in `include/generated/.armbian-build.tar.gz` when `include/config/auto.conf` exists. The sidecar contains `include/config` plus generated configuration headers such as `include/generated/autoconf.h` and optional `rustc_cfg`. This protects the package from target-side post-install `olddefconfig` changing the build-time configuration.

Important distinction: this is a relocatable external-module development package, not a byte-for-byte archive of the original configured Kbuild worktree. It is not sufficient evidence that every generated host executable or every intermediate object needed to resume an arbitrary in-tree kernel build has been retained.

### 17.3 Two viable persistence profiles

**Profile A — exact workspace checkpoint (best fidelity, potentially large):**

- After S3 configuration, archive the complete configured `kernel_work_dir` including Git metadata, patched source files, `.config`, generated include/config state, generated headers, host tools and any generated Kbuild files.
- Store a manifest with the full archive SHA256, per-critical-file hashes, source HEAD, patch inventory/tree identity, config hash, release, compiler/toolchain identity and Framework pin.
- On restore, verify the archive and critical files, extract to a controlled path, and validate Git/source/config identities before allowing a later stage to use it.
- Never run `kernel_prepare_git()`, `kernel_main_patching()`, `kernel_maybe_clean()` with destructive clean behavior, or `kernel_config()` over this restored checkpoint unless deliberately invalidating and rebuilding that stage.
- This profile can resume from the exact saved state, but is likely to create large GitHub Actions artifacts and should be measured before adoption.

**Profile B — source snapshot + headers/Kbuild reconstruction (smaller, preferred for NPU L2):**

- Persist S2 patched source as an immutable source artifact (Git bundle/commit or deterministic source archive plus patch manifest).
- Persist the native headers package from the matching Armbian kernel build, and verify its package SHA, kernel release, `.config` SHA, `Module.symvers` SHA and source commit identity.
- In the L2 job, restore the exact source snapshot and extract the matching headers package into a separate Kbuild output directory.
- Run the already-reviewed native Kbuild preparation recipe against the exact source tree and headers output (source tree as `-C`, output tree via `O=`), then verify generated `fixdep`/modpost, kernel release, config, symvers and required generated headers before external module compilation.
- Do not assume `modules_prepare` creates `Module.symvers`; require the matching symvers from the kernel build/headers artifact.
- This is a reconstructed module-build context, not an exact continuation of the original in-tree kernel workspace. The L2 manifest must state that distinction.

The existing successful historical L2 recipe demonstrates Profile B is viable for the current NPU external-module task: matching Armbian headers package + exact kernel source commit + native `prepare` + external module Kbuild/modpost. It does not prove Profile B can resume a full kernel Image build.

### 17.4 Which files are authoritative for L2

At minimum, L2 must validate the following before invoking the external module build:

| Item | Required evidence | Reason |
|---|---|---|
| Source tree | exact source commit + patch result identity | Kbuild Makefiles/scripts and module source compatibility |
| `.config` | SHA256 and expected required symbols | configuration-dependent generated headers and compiler behavior |
| `Module.symvers` | SHA256, size, provenance from matching kernel build | symbol version/export metadata; do not silently substitute |
| `include/config/auto.conf` | present and consistent with config | Kbuild configuration state |
| `include/generated/autoconf.h` | present and consistent with config | C preprocessor configuration |
| Generated host tools | successful native `prepare`; executable `scripts/basic/fixdep`, `scripts/mod/modpost` | required host-side Kbuild utilities |
| Release | `make -s ... kernelrelease` equals expected Armbian release | prevents accidental ABI/release mismatch |
| Compiler | mode, executable/version, cross prefix and actual verbose command evidence | module compiler compatibility |
| Extra flags | effective `KCFLAGS` and architecture-specific stack protector flags | avoid silent ABI/codegen mismatch |

A successful `prepare` command alone is insufficient: the stage must verify the expected files and record the command log and resulting hashes. A module build must also prove modpost completed and inspect the final module architecture/vermagic.

### 17.5 Source/output path portability and relocation

Because Armbian's normal kernel build is in-tree but the historical L2 reconstruction uses `O=`, stage tooling must explicitly record the build layout:

- `layout: "in-tree"` for a native full Framework build;
- `layout: "source-plus-output"` for the reconstructed external-module context.

For the second layout, do not extract the headers package over the source tree. Keep source and output paths distinct, pass both explicitly to Kbuild, and verify the output tree's `include/config`, `include/generated`, `Module.symvers`, generated scripts and release. Avoid embedding absolute runner paths into the artifact identity; paths are runtime bindings, while source/output layout and content hashes are identity.

### 17.6 Current decision

For the Panther NPU validation objective, prefer **Profile B for L2** because the historical L2 recipe already proves the exact-source + matching-headers + native-prepare route, and it avoids uploading a full kernel build tree. Keep Profile A as an optional checkpoint profile only if a later stage genuinely needs exact continuation of the full native kernel workspace.

Do not yet change Armbian to `O=` mode. That would diverge from the pinned Framework's native in-tree assumptions and require a separate audit of headers packaging, extension hooks, DTB staging and all path-sensitive operations.

No workflow, Framework, extension or driver code was changed in this audit.


## 18. GitHub Actions artifact transport, immutability and retry semantics

This section reviews the repository's existing L2 workflow and the current GitHub Actions artifact contract. It does not change any workflow.

### 18.1 Existing Panther L2 cross-run transport is already proven at the workflow-definition level

The current `.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` downloads two artifacts from a separate completed workflow run:

- the NB 6.1.194 kernel Debian packages;
- the matching build-audit report containing `BUILD-MANIFEST.txt`.

It explicitly supplies `repository`, `run-id`, and `github-token` to `actions/download-artifact`. It then verifies source repository/commit against the manifest and checks the expected headers Debian package SHA256 before extraction. It further validates package identity, architecture, `.config`, `Module.symvers`, generated headers and kernel release.

This is a concrete precedent for cross-workflow artifact consumption. It also reveals current limitations:
- source artifacts are selected by workflow run ID + artifact name, not exact artifact ID;
- the expected package SHA is hard-coded in workflow env;
- the build manifest is hashed after download, but the expected manifest digest is not independently pinned in this workflow;
- the L2 workflow currently uses action tags `@v4`, not the repository's previously audited full-SHA action pins;
- the final L2 evidence upload uses `if-no-files-found: warn`, which can allow a nominally successful job to publish an incomplete evidence bundle.

For a staged production workflow, preserve the successful provenance checks but tighten artifact identity and fail-closed evidence publication.

### 18.2 Artifact immutability and naming

GitHub's current `upload-artifact` v4+ contract treats each uploaded artifact as an immutable archive. A second upload to the same artifact name in the same workflow run fails by default. With `overwrite: true`, the old artifact is deleted and a new artifact is created with a new ID; it is not an in-place update.

Design implications:

- Each stage invocation must publish its own uniquely named artifact exactly once.
- Never use a shared mutable name such as `latest-kernel-context`.
- Artifact names should include stage, context ID, producer run attempt or unique producer identity, and a short content digest where practical.
- Downstream stages should consume a recorded artifact ID (preferred) or a tightly pinned run ID + exact name, then independently verify the artifact payload manifest and hashes.
- Do not use `overwrite: true` for stage outputs. A corrected rerun publishes a new artifact ID and a new producer manifest; downstream references must be updated explicitly.
- An artifact name is a human-readable label, not a content identity.

The upload action exposes `artifact-id`, `artifact-url`, and `artifact-digest`. Capture these outputs in the stage result/producer record. For jobs in the same workflow, pass artifact ID through job outputs; for cross-run consumption, persist it in a small stage registry/manifest committed or uploaded with the stage record.

### 18.3 Cross-job and cross-run download

Within one workflow run, use `needs` to enforce stage dependencies and download the prior job's artifact by its unique name or artifact ID.

For a different workflow run or repository, the download action requires:
- the source repository;
- the source run ID;
- a token with permission to read that run's artifacts;
- an artifact name or artifact ID selector.

The existing L2 workflow demonstrates the run-ID/name form. For the staged pipeline, prefer artifact ID when supported by the pinned download action version, while retaining source repository and producer run metadata for auditability. Never infer the latest successful run: it can point at a different kernel commit, driver candidate or context.

### 18.4 Integrity is layered; ZIP digest alone is not enough

The upload action's artifact digest identifies the uploaded ZIP/archive. It is useful for transport integrity, but it does not replace a payload manifest.

Each stage artifact should contain:
- `stage-manifest.json` with schema version, stage name, context ID, producer repository/ref/commit, workflow run ID/attempt, Framework pin, all input artifact IDs and their payload digests, and the output file inventory;
- SHA256 for every payload file (or a deterministic archive digest for a single packed payload);
- explicit source/config/compiler/kernel identities relevant to that stage;
- a completion marker written only after all validation succeeds.

Consumer validation order:
1. Resolve the exact producer artifact ID and verify it belongs to the expected repository/run.
2. Download and verify the artifact transport digest where available.
3. Verify the stage manifest schema and expected stage/context IDs.
4. Verify every payload file hash and reject missing, extra, or path-traversal entries.
5. Verify producer commit/ref/run attempt and all parent artifact IDs/digests against the consumer's declared dependency record.
6. Only then expose the payload to the next stage.

A manifest inside the artifact cannot authenticate itself. Its expected digest or immutable artifact ID must be anchored in the downstream invocation or a separately trusted stage registry. The artifact ID and GitHub's transport digest provide the transport reference; the internal file hashes provide payload-level integrity and inventory.

### 18.5 Retention and long-lived stage reuse

Artifact retention is configurable per upload but bounded by repository/organization/enterprise retention policy. GitHub's documented maximum is 90 days unless the repository policy is lower. Expired artifacts cannot be treated as cache misses that silently trigger a full rebuild.

Define explicit behavior:
- If an input artifact exists and validates, reuse it.
- If the exact artifact ID is expired or deleted, mark the stage input unavailable and require an explicit rebuild/republication of that stage.
- Do not substitute a newer artifact with the same human-readable name.
- Keep small manifests, logs and validation reports longer than large source/header payloads where repository policy permits.
- Large S2 source and S3 headers payloads may need shorter Actions retention plus a durable release/package store if reuse must exceed the Actions retention window. That storage choice remains open and must be cost/permission assessed before implementation.

The current L2 workflow sets 30-day retention for its evidence bundle. Existing archived workflows also commonly use 14- or 30-day retention. These are repository precedents, not a final retention policy for staged S1-S3 artifacts.

### 18.6 Retry and resume semantics

GitHub Actions rerun behavior is not itself the project's stage cache contract. A rerun may reuse artifacts from the original workflow run, but the pipeline must explicitly identify the successful producer attempt and validate its outputs. A failed job's partial upload (for example an `if: always()` diagnostic bundle) must never be accepted as a successful stage artifact merely because the artifact exists.

Recommended stage state model:

- `NOT_STARTED`: no producer attempt recorded.
- `RUNNING`: producer has not published a success manifest.
- `FAILED`: diagnostic evidence may exist, but no consumable stage artifact is published.
- `SUCCEEDED`: immutable payload artifact plus verified success manifest and artifact ID are recorded.
- `EXPIRED/UNAVAILABLE`: previously successful artifact cannot be retrieved; explicit stage rebuild required.
- `INVALIDATED`: one or more declared inputs changed; this stage and its descendants must be rebuilt.

Publish diagnostics separately from the consumable payload. A success artifact should be uploaded only after all stage checks pass; use `if-no-files-found: error` for required payloads. If diagnostic artifacts are uploaded under `if: always()`, name them distinctly and mark them non-consumable in their manifest.

A retry of stage S2 should consume the same validated S1 artifact ID and publish a new S2 artifact ID. It must not rerun S1 unless S1 is missing, expired, invalidated or explicitly requested. The same applies to S3, L2, L3 and L4. Re-running a stage with changed inputs creates a new context/producer identity, not an overwrite of the previous result.

### 18.7 Proposed artifact naming and stage registry

Human-readable names (illustrative only):

- `panther-s1-source-<context-short>-<producer-run>`
- `panther-s2-patched-source-<context-short>-<producer-run>`
- `panther-s3-kbuild-context-<context-short>-<producer-run>`
- `panther-l2-module-<context-short>-<driver-short>-<producer-run>`
- `panther-l3-dtbo-<context-short>-<overlay-set-short>-<producer-run>`
- `panther-l4-deb-<context-short>-<package-recipe-short>-<producer-run>`

The authoritative registry entry should record artifact ID, artifact digest, source repository, run ID, run attempt, artifact name, retention/expiry metadata, stage/context IDs, parent artifact IDs and payload manifest SHA256. Names aid navigation; registry identities control reuse.

### 18.8 Current decision and remaining verification

- Use Actions artifacts for short/medium-lived immutable handoff between jobs and workflow runs.
- Capture artifact ID and artifact digest at upload; do not rely on artifact name alone.
- Require an independently anchored stage manifest and per-file payload hashes.
- Separate success payloads from always-uploaded diagnostics.
- A failed/expired artifact is not permission to select a newer artifact or silently rebuild ancestors.
- Keep retry/resume decisions in the Panther stage adapter/registry, not implicit in GitHub's rerun button.
- Before implementation, verify the exact pinned versions of upload/download actions support artifact-ID download and cross-run permissions; pin those action commits by full SHA.
- Measure S2/S3 artifact sizes and transfer times before selecting retention and any durable external artifact store.

No workflow, driver, Framework or extension code was changed in this audit.


## 19. Re-entering Armbian's native lifecycle without invoking the full kernel build

This audit compared the pinned Framework CLI lifecycle, kernel artifact command path, kernel native subfunctions, and the current Panther NPU extension. The goal is to identify a safe stage entrypoint, not to implement it in this change.

### 19.1 Native initialization and configuration are reusable, but not a stage runner

The normal entry sequence is:

`compile.sh` → source `lib/single.sh` → `cli_entrypoint` → register commands → parse `NAME=value` parameters → command pre-run → source userpatches config files → command run.

The command registry is populated before ordinary userpatches config files are sourced. The pinned Framework explicitly has a TODO for a super-early userpatches config hook that could register custom commands/interceptors. Therefore a normal Panther config file or Extension hook cannot register a new CLI command in the same invocation.

The native `prep_conf_main_minimal_ni` path is reusable for resolving the board/family/extension configuration. It does not fetch kernel source, apply kernel patches, generate final `.config`, or compile the kernel. However, it does execute board/family code and extension prepare/finish hooks, so the stage adapter must use the same pinned repository/config inputs and treat these hooks as executable code, not as a pure data parser.

### 19.2 Existing `kernel` / `kernel-config` commands are not independent stage entrypoints

The native artifact CLI pre-run calls `initialize_artifact` and its adapter. The run path calls artifact configuration preparation and eventually `obtain_complete_artifact`.

The `kernel-config` shortcut reaches the normal `compile_kernel()` path. It performs source acquisition, extra-source hooks, clean handling, patching, toolchain resolution and `kernel_config()`; it stops after config only when `KERNEL_CONFIGURE=yes` and the command is `kernel-config`. It is therefore a useful native stop point for a one-shot source→patch→config preparation, but not a way to run S1, S2 or S3 as independently restartable jobs. It also enters artifact initialization/version/cache logic, which is broader than a minimal stage context resolver.

Similarly, `PATCH_ONLY=yes` is a valid stop after native patching, but it still follows the normal kernel artifact invocation and does not export/restore an immutable S2 artifact by itself.

Do not treat `CONFIG_DEFS_ONLY=yes`, `configdump`, `artifact-config-dump-json`, or the ordinary `kernel` artifact command as a complete stage runner. Configdump is a useful native configuration export reference, while the ordinary kernel artifact lifecycle eventually builds/packages the full kernel.

### 19.3 Native subfunctions can be reused if Panther supplies their required invocation context

The native functions remain the implementation of Armbian semantics:

- S1 uses the same bare-repository/fetch logic and `kernel_prepare_git()`.
- S2 uses `kernel_copy_extra_sources`, `kernel_maybe_clean()` (with a controlled non-clean policy), and `kernel_main_patching()`.
- S3 uses `kernel_determine_toolchain()` and `kernel_config()`, including the extension config hooks and `olddefconfig`.

But these functions are not all self-contained. The normal `compile_kernel()` wrapper creates important invocation state such as `kernel_work_dir`, bare-repository/bundle paths, checked-out revision variables and the base revision timestamp. It then calls the subfunctions in a strict order. The stage adapter must reconstruct that minimal state explicitly, rather than calling `compile_kernel()` and trying to interrupt it later.

The adapter must also preserve native destructive semantics deliberately:
- S1 may fetch/checkout the exact source but must verify expected HEAD and worktree state.
- S2 must start from the exact S1 snapshot because the patching tool resets to the base revision and removes untracked files.
- S3 must start from the exact S2 snapshot and use the native config hooks/olddefconfig.
- A restored S3 artifact must never be passed through source fetch, clean, patch or config initialization again.

This is the key distinction between reusing native functions and re-entering the full native artifact lifecycle.

### 19.4 Recommended command integration: one small early-registered Panther stage command

The cleanest interface is a narrow Framework adapter patch:

1. Add one command ID, for example `panther-kernel-stage`, to the static command registry in `lib/functions/cli/commands.sh`.
2. Add a small handler that accepts the already-supported `NAME=value` parameters and dispatches only the requested stage/cutoff.
3. The handler invokes native board/family configuration preparation, then calls the corresponding native kernel subfunctions through a Panther-owned wrapper that initializes their required local/global state.
4. Keep stage orchestration, artifact export/import, manifest validation and resume decisions in Panther-owned scripts; keep source/patch/config semantics in Armbian native functions.
5. Do not add a second kernel source/patch/config implementation, and do not call `compile_kernel()` from the stage handler.

This is a small, reviewable Framework integration point and is preferable to abusing `kernel-config`, overriding `cli_artifact_run`, or relying on a config file to register a command too late. The new command can be proposed upstream or maintained as a small pinned Framework patch if upstream acceptance is not practical.

An alternative is to add a Panther stage dispatch to an existing handler, but that couples stage behavior to an unrelated command and its pre-run artifact initialization. It is not recommended unless the Framework maintainers reject the small registry/handler extension.

### 19.5 Proposed invocation contract

Illustrative CLI:

```bash
./compile.sh panther-kernel-stage \
  BOARD=panther-x2 BRANCH=legacy \
  BUILD_STAGE=S2 BUILD_CUTOFF=S2 \
  FRAMEWORK_REF=3f3849bf50bfadff94d0d488eb968bdaf970dc72 \
  KERNEL_SOURCE_REF=<pinned-kernel-commit> \
  INPUT_ARTIFACTS=<validated-stage-input-manifest> \
  OUTPUT_ARTIFACTS=<stage-output-directory>
```

The command should validate:
- allowed stage/cutoff combinations;
- exact Framework and Panther adapter commits;
- exact board config, family, source ref, patch set and extension inputs;
- required parent artifact IDs and payload hashes;
- clean stage work directory and no accidental reuse of mutable state;
- that the requested operation cannot fall through into `kernel_prepare_build_and_package()`.

The command should return a machine-readable stage result and exit non-zero on any missing/mismatched input. No package/image build is implied by S1-S3.

### 19.6 S1/S2/S3 stage execution outline

| Stage | Native operations | Panther wrapper responsibility | Stop condition |
|---|---|---|---|
| S1 Source | bare repo preparation + `kernel_prepare_git()` | initialize native paths; pin/verify checkout; export immutable source snapshot and manifest | source identity verified |
| S2 Patch | extra-source hook + controlled clean + `kernel_main_patching()` | restore S1; reconstruct base revision vars; export patch inventory/tree identity | patch tree verified |
| S3 Config | `kernel_determine_toolchain()` + `kernel_config()` | restore S2; supply final config/toolchain context; export config/Kbuild inputs | final .config and generated state verified |

S3 must not invoke `kernel_prepare_build_and_package()`. L2/L3/L4 are separate consumers of S3 (or its derived headers package) and their own exact input artifacts.

### 19.7 Existing Panther extension boundary

The current NPU extension's `pre_package_kernel_headers__panther_x2_npu` hook is intentionally tied to the same-build `kernel_work_dir`, final `.config`, `Module.symvers` and DTB install staging path. It is a valid full native build/package integration hook, not a standalone stage entrypoint.

The staged architecture should therefore keep two explicit modes:
- **Native full-build packaging mode:** existing extension hook remains responsible for packaging from the live Framework build context.
- **Staged validation mode:** Panther stage adapter restores verified S3/L2/L3 inputs and invokes the NPU module/DTBO/package recipes without entering the full kernel artifact build. Any packaging callback that requires `tmp_kernel_install_dirs` or other live full-build staging state must receive an explicit staged equivalent or be replaced by a dedicated L4 adapter.

Do not silently call the existing full-build callback with fabricated partial globals. The callback's dependency contract must be made explicit before reusing its packaging subroutines.

### 19.8 Decision

Use a single early-registered `panther-kernel-stage` CLI command backed by a small Framework adapter patch. Reuse native initialization and native kernel subfunctions; do not use `compile_kernel()` as a stage dispatcher. Keep the existing full-build extension hook intact for ordinary Armbian builds, while staged L2/L3/L4 receive explicit input/output contracts.

This conclusion is a source-level design review. The command, Framework patch, adapter, workflows and tests have not been implemented or executed.


### 19.9 Framework adapter patch footprint: generated function library must be updated

A follow-up check of the pinned Framework's `lib/single.sh` and `lib/library-functions.sh` found that `single.sh` sources the generated `library-functions.sh`, which statically sources the individual function files. A new `cli-panther-stage.sh` file will not become available merely by adding it to the repository.

If the dedicated handler is implemented as a new file, the Framework patch must also regenerate/update `lib/library-functions.sh` using the pinned Framework's library-generation mechanism. The minimal patch footprint is therefore:
- `lib/functions/cli/commands.sh`: register the command ID and handler;
- `lib/functions/cli/cli-panther-stage.sh`: define the handler's pre-run/run functions;
- `lib/library-functions.sh`: generated source inclusion for the new handler.

To reduce the patch surface, another option is to define the two handler functions in an already-included CLI source file and change only that file plus `commands.sh`. Prefer the dedicated file plus generated index if the generator can reproduce it deterministically and the resulting diff remains small. This must be confirmed by running the pinned generator in a disposable checkout before implementation.

The command's pre-run must remain lightweight and must not initialize a kernel artifact. The run handler executes after ordinary config files are sourced, so it can call the native board/family configuration preparation with the final parsed Panther parameters. This preserves Armbian's normal CLI parameter precedence while avoiding the artifact CLI's `initialize_artifact()` and `obtain_complete_artifact()` path.


## 20. Native stage invocation dependency inventory (pinned Framework 3f3849b)

This section records the concrete state that the normal `compile_kernel()` wrapper creates around the reusable native subfunctions. It is a source-level inventory for the Panther adapter; it is not yet a tested minimal-variable list.

### 20.1 S1 Source: native bare-repository and worktree context

The normal wrapper establishes the following before `kernel_prepare_git()`:

| State | Normal initialization / producer | Stage adapter requirement |
|---|---|---|
| `kernel_work_dir` | `${SRC}/cache/sources/${LINUXSOURCEDIR}` | Set explicitly and ensure the path is isolated for this stage |
| `kernel_git_bare_tree` | `kernel_prepare_bare_repo_decide_shallow_or_full()` | Choose/restore an exact bare repository or use a separately validated source transport |
| `git_bundles_dir` | `${SRC}/cache/git-bundles/kernel` | Set if native bundle cleanup/transport helpers are called |
| `bare_tree_done_marker_file` | `.git/armbian-bare-tree-done` | Required by the native bare-repository decision helper |
| `git_kernel_ball_fn`, `git_kernel_oras_ref` | decision helper | Required by the ORAS gitball preparation path |
| `checked_out_revision`, `checked_out_revision_ts` | initialized before `kernel_prepare_git()`, populated by `fetch_from_repo` | Capture exact commit and timestamp from the native fetch |
| `kernel_git_revision` | copied from `checked_out_revision` | Required by later patch generator invocation |
| `kernel_base_revision_ts`, `kernel_base_revision_date` | derived immediately after checkout | Preserve for reproducibility metadata and later Kbuild |
| `KERNELSOURCE`, `KERNELBRANCH`, `KERNEL_GIT_SHA1`, `KERNEL_MAJOR_MINOR`, `LINUXSOURCEDIR` | resolved board/family configuration | Pin and verify source URL/ref/expected commit and worktree path |

Important details:
- `kernel_prepare_bare_repo_decide_shallow_or_full()` is not a pure resolver. It reads filesystem backing-device/free-space state, examines existing cache state, may choose full vs shallow, and can prompt interactively on a TTY before the ORAS gitball path runs. A reproducible CI stage must set `KERNEL_GIT=shallow` or `KERNEL_GIT=full` explicitly (or bypass this policy through a separately verified bare-repo provisioning adapter); it must not depend on runner cache contents or interactive choice.
- The normal compile wrapper declares several variables locally. A standalone stage handler must deliberately initialize them in the scope expected by the native functions; simply exporting similarly named environment variables is not equivalent to Bash local/global variable state.
- `kernel_prepare_git()` delegates to `fetch_from_repo` with fixed workdir, expected SHA, bare repo and initial branch. S1 must verify the resulting Git HEAD against the pinned expected commit and record the native checkout timestamp.
- Do not assume the worktree path alone is its identity. Record source remote, requested ref, expected/resolved commit, bare-repo mode, and worktree state.

### 20.2 S2 Patch: state carried across source checkout

After S1, the normal wrapper derives `kernel_git_revision` and `kernel_base_revision_ts/date`, then performs the following exact order:

1. `call_extension_method kernel_copy_extra_sources`
2. `kernel_maybe_clean()`
3. `kernel_main_patching()`

The patch function consumes:
- `kernel_work_dir`;
- `kernel_git_revision` (passed to `kernel_drivers_create_patches`);
- `KERNELPATCHDIR`, `USERPATCHES_PATH`, `SRC`;
- patch-generation/hook state including `kernel_drivers_patch_file` and `kernel_drivers_patch_hash` (declared/filled around the driver patch hook);
- patching runtime inputs such as `PYTHON3_VARS`, `PYTHON3_INFO`, `PATH`, `HOME`, `COLUMNS`, `COLORFGBG`, `GITHUB_ACTIONS`, and asset-log context.

The patcher resets to the base revision and removes untracked files. Therefore:
- extra-source hooks that run before patching may have their files removed unless those files are represented by the patch set or copied again at the correct later hook;
- the adapter must preserve native ordering and capture the final patched tree, not merely the patch directory hashes;
- S2 must receive the exact S1 checkout timestamp and revision metadata, not reconstruct them from a mutable branch name;
- `kernel_maybe_clean()` can run `git clean -xfdq` when `CLEAN_LEVEL` includes `make-kernel`; the stage contract must explicitly control and record this setting. Never run it against a restored S2/S3 artifact.

### 20.3 S3 Config: required source-tree and make context

The normal wrapper executes `kernel_determine_toolchain()`, re-reads the kernel version from the patched tree, then calls `kernel_config()`.

The relevant context includes:

**Resolved configuration**
- `ARCH`, `ARCHITECTURE`, `BRANCH`, `LINUXFAMILY`;
- `LINUXCONFIG`, `KERNEL_MAJOR_MINOR`, `KERNEL_MAJOR`, `KERNEL_HAS_WORKING_HEADERS`;
- `KERNEL_COMPILER`, `KERNEL_EXTRA_CFLAGS`, `KERNEL_CONFIGURE`, `KERNEL_MENUCONFIG`;
- `KERNEL_KEEP_CONFIG`, `DEST`, `USERPATCHES_PATH`;
- `KERNELSOURCE`, `KERNELBRANCH`, `KERNEL_GIT_SHA1`, `KERNELPATCHDIR`, `LINUXSOURCEDIR`.

**Source and reproducibility state**
- `kernel_work_dir` and exact S2 source tree;
- `kernel_git_revision`, `kernel_base_revision_ts`, `kernel_base_revision_date`;
- the post-patching `grab_version(kernel_work_dir)` result;
- final compiler executable/version from `kernel_determine_toolchain()`.

**Kconfig and make runtime**
- `kernel_config()` requires the worktree and resolves the defconfig from userpatches or Framework config.
- `call_extensions_kernel_config` invokes both `armbian_kernel_config` and `custom_kernel_config`, with the documented possibility that hooks are called in more than one lifecycle context and may see no `.config`. Panther hooks must retain their `[[ -f .config ]]` guards and stable modification announcements.
- `run_kernel_make_internal()` requires the controlled make environment, including `CCACHE_TEMPDIR`, `PYTHON3_INFO[USERBASE]`, `PYTHON3_INFO[MODULES_PATH]`, `PYTHON3_VARS` where used, and relevant host tools. It constructs the actual make parameter array, calls `kernel_make_config` then `custom_kernel_make_params`, and executes make with `env -i`.
- `olddefconfig` may build host-side Kconfig tools on first use. The host compiler and required host tools are therefore S3 inputs; target cross-compiler identity alone is insufficient.
- For a non-interactive staged config run, explicitly require `KERNEL_CONFIGURE=no`; otherwise the native config path can enter a dialog/menuconfig path.
- Do not call `kernel_config_export()` as part of S3 unless writing back to Framework/userpatches config is explicitly intended. The normal export is an interactive/configuration workflow, not required to produce the final authoritative `.config`.

### 20.4 Configuration initialization boundary and hook side effects

`prep_conf_main_minimal_ni()` initializes global configuration, board/family state and Extension lifecycle. It also runs:
- `config_early_init` (including `umask 002` and tracking setup);
- board configuration sourcing;
- `config_pre_main`;
- `do_main_configuration` and extension prepare hooks;
- `do_extra_configuration`;
- `config_post_main`, including `late_family_config` when kernel configuration is not skipped, derived kernel paths/series/header support, and extension finish hooks.

This is the correct native configuration basis, but not a side-effect-free parser. The adapter must audit Panther and enabled global extension hooks for each stage invocation and must not run packaging-only hooks in the resolver. The NPU `pre_package_kernel_headers` hook remains outside S1-S3.

The config preparation path can also read host/distro metadata and invoke host checks unless the appropriate skip controls are set. `CONFIG_DEFS_ONLY=yes` only suppresses particular host checks; it does not neutralize extension/config shell code.

### 20.5 Stage-specific dependency contract

| Stage | Minimum conceptual context | Must not execute |
|---|---|---|
| Resolve | pinned Framework + CLI params + board/family/extension config lifecycle + resolved kernel selectors | source fetch, patching, Kbuild, packaging |
| S1 | Resolve context + source fetch inputs + bare-repo transport decision + worktree path + fetch revision outputs | extra-source hook, patch, config, Kbuild |
| S2 | S1 artifact + exact checkout revision/timestamp + patch dirs/hooks/Python patch runtime + clean policy | source ref re-resolution/fetch over restored S1; full kernel build |
| S3 | S2 artifact + config selectors/hooks + target compiler + host Kconfig toolchain + exact make environment | source fetch, clean, patch, full Image/modules_install/headers_install/package |
| L2 | verified S3 source/config/headers context + matching Module.symvers + driver pin | implicit `compile_kernel()` |
| L3 | verified base DTB + overlay set + compiler/DT tooling | full kernel build |
| L4 | verified L2/L3 payloads + explicit package metadata/root staging | implicit full kernel artifact lifecycle |

### 20.6 Implementation risks now explicitly identified

1. **Bash scope:** several normal-wrapper variables are local declarations. The adapter must use an explicit wrapper function with controlled local variables and invoke native functions inside that scope, or refactor the Framework wrapper to expose a supported context initializer. Environment-variable injection alone is insufficient.
2. **Bare-repo policy:** the native full/shallow chooser is cache- and filesystem-dependent and may prompt. CI must make this deterministic.
3. **Patch ordering:** `kernel_copy_extra_sources` is before patch reset/clean; untracked files can disappear. The Panther extension must declare which inputs are staged as patches and which must be copied after reset.
4. **Clean policy:** `CLEAN_LEVEL` can destructively remove untracked and ignored files. It must be explicitly set and recorded per stage.
5. **Kconfig host dependencies:** S3 needs a prepared host runtime and may build host tools. A container image/toolchain digest belongs in the stage context.
6. **Interactive path:** S3 must force non-interactive config behavior and reject unexpected menuconfig.
7. **Native hook identity:** Extension hooks are executable code and can mutate the tree/config. Record extension commit/content hashes and hook modification announcements; do not rely only on board config hash.
8. **Artifact isolation:** each stage restores into a fresh work directory. Never run fetch/reset/clean/config initialization on a verified downstream checkpoint.

### 20.7 Current confidence

- **Source-verified:** the normal wrapper's variable declarations/order, native subfunction dependencies above, the bare-repo decision's cache/storage/interactive behavior, the patcher's reset-and-clean behavior, and Kconfig's make/runtime dependency.
- **Not yet verified by execution:** a Panther stage wrapper that initializes only this inventory; whether every globally enabled extension hook can safely run in the stage lifecycle; exact minimal host package/runtime set; deterministic stage artifact export/restore; whether a fresh runner can reproduce the S3 host-tool state without a full kernel build.
- **Next validation (still non-deployment):** implement no code yet. First produce a per-function call graph for the Panther-enabled Extension hooks and a shell-scope prototype in a disposable Framework checkout, then test Resolve-only with side-effect monitoring before attempting S1.


### 20.8 Current Panther NPU extension hook audit

The current branch's `scripts/panther-x2-nb/armbian/panther-x2-npu.sh` was inspected directly.

- It defines `artifact_kernel_version_parts__panther_x2_npu`, which is artifact identity logic. It reads the Framework HEAD, pinned driver/overlay identities, base DTB selector, compiler identity and host tool versions, and hashes the extension/build-script/control inputs. It is not a source/patch/config hook.
- It defines `artifact_kernel_extra_packages__panther_x2_npu`, which registers the opt-in package name.
- It defines `pre_package_kernel_headers__panther_x2_npu`, which requires the live `kernel_work_dir`, final `.config`, `Module.symvers`, architecture and compiler identity, then sources `build-npu-package.sh` and runs `panther_x2_npu_build_and_package`.
- It does **not** currently define Panther-specific `kernel_copy_extra_sources`, `kernel_extra_create_patches`, `custom_kernel_config`, `kernel_make_config`, or `custom_kernel_make_params` hooks. This narrows the current Panther-specific S1/S2/S3 hook surface; it does not eliminate other Armbian/global Extension hooks or future Panther hook additions.
- The NPU extension's artifact-version function invokes tool discovery/version commands and reads input files. It must only run in the artifact identity lifecycle where its dependencies are expected; it is not necessary for a stage-only S1/S2/S3 invocation unless the stage adapter deliberately uses the kernel artifact identity machinery.
- The existing packaging hook is opt-in gated by `PANTHER_INCLUDE_NPU_SUPPORT=yes`. A resolver or S1/S2/S3-only run must not enter `pre_package_kernel_headers`; a stage dispatcher should reject any fallthrough to `obtain_complete_artifact()` / full kernel packaging.

**Verified scope:** no Panther-specific source-copy, patch-generation, Kconfig, or make-parameter hook is present in this extension file at the current reviewed branch. **Not verified:** the complete set of globally enabled Armbian extensions and all functions they may register for this board/family; that requires auditing the resolved Extension manager inventory in the pinned build environment.


## 21. Extension Manager resolution for the current Panther X2 NB build profile

This audit follows the pinned Framework's Extension Manager and the current Panther board config/workflow. It identifies extensions that are statically enabled by the current build profile and separates them from extensions that depend on runtime configuration. It does not claim to be a captured runtime extension trace.

### 21.1 How the Extension Manager constructs the active set

The pinned Framework's `enable_extension()`:
- searches `${USERPATCHES_PATH}/extensions` before `${SRC}/extensions`;
- sources the selected extension file immediately;
- records functions newly defined by that file;
- recursively enables extensions requested by the sourced extension;
- rejects attempts to enable more extensions after `initialize_extension_manager()` has run.

`initialize_extension_manager()` then scans the currently defined Bash functions for names containing `__`, groups them by hook point, orders implementations by their numeric/name sort key, and generates the composite hook functions. Therefore the final hook inventory is a function of **all extension files sourced before initialization**, not just the board's explicit `enable_extension` statements.

The manager exposes runtime trace data under `EXTENSION_MANAGER_TMP_DIR`, including hook call order and per-hook source/line maps. This runtime trace is the authoritative way to confirm the actual set and execution order for a given resolved build profile.

### 21.2 Panther board and family extensions

Current project board config `config/armbian/panther-x2.conf` is copied into the pinned Framework as `config/boards/panther-x2.conf`. It explicitly enables:

| Extension | Condition | Evidence / role |
|---|---|---|
| `panther-x2-eth0` | Always | Panther stable onboard Ethernet naming extension |
| `panther-x2-npu` | Only when `PANTHER_INCLUDE_NPU_SUPPORT=yes` | NPU package/artifact integration; current NB production workflow fail-closes before the full build when NPU is requested |

The board declares `BOARDFAMILY=rk35xx`. The pinned `rk35xx.conf` sources `rockchip64_common.inc`, which enables `rkbin-tools`, and also sources `rockchip_vendor_common.inc`. This is a family-level dependency even though the board's late hook changes `LINUXFAMILY` to `rockchip64`; `BOARDFAMILY` and `LINUXFAMILY` have different roles and both must be represented in the resolved context.

The board's `post_family_config` hook pins the generic 6.1 source, kernel commit, config/patch selectors and U-Boot metadata anchor. This hook executes during the family configuration lifecycle, before the late family hook/default validation.

### 21.3 Extensions enabled by the current NB workflow's configuration

The current workflow passes:
- `BUILD_DESKTOP=no`
- `BUILD_MINIMAL=no`
- `RELEASE=noble`
- `KERNEL_CONFIGURE=no`
- `UBOOT_CONFIGURE=no`

For this profile, the pinned Framework's main configuration:
- always enables `armbian-config`;
- always enables `uboot-binman-fix-pkg-resources`;
- always enables `uboot-fix-pylibfdt-swig`;
- defaults `ROOTFS_TYPE=ext4`, which does not add a filesystem extension;
- defaults `NETWORKING_STACK=network-manager` when `BUILD_MINIMAL=no`, and therefore enables `net-network-manager` and `net-chrony`;
- leaves `KERNEL_CVE_PATCHES=no` by default; even if enabled, the current Panther source is a vendor kernel URL rather than the Framework mainline kernel source, so the CVE extension is not enabled by this branch of the logic.

Thus, the statically derivable extension set for the current normal NB profile is:

- Board: `panther-x2-eth0`
- Family: `rkbin-tools`
- Main config: `armbian-config`, `uboot-binman-fix-pkg-resources`, `uboot-fix-pylibfdt-swig`
- Networking defaults: `net-network-manager`, `net-chrony`
- Optional NPU: `panther-x2-npu` only for opt-in (the current workflow intentionally stops before build when selected)

Each of these extension files may itself call `enable_extension` and add transitive dependencies. The table above is therefore the directly established set, not yet a proven transitive closure.

### 21.4 Why a stage-only resolver must not blindly reuse the full image extension set

S1/S2/S3 need the native board/family/kernel configuration and any extensions that actually affect:
- kernel source/ref and patch selection;
- kernel config hooks;
- kernel make parameters/toolchain;
- kernel artifact identity inputs.

They do not inherently need rootfs/image/networking extensions such as `panther-x2-eth0`, `net-network-manager`, `net-chrony`, or `armbian-config`. Loading these can define unrelated hooks and execute configuration-time code even if no image is built.

However, skipping an extension merely because its name sounds image-related is unsafe: an extension may also define kernel-related hooks. The correct filtering rule is based on hook inventory and declared dependencies, not extension name.

Recommended adapter behavior:
1. Preserve the board/family config source and the native values/hooks needed for kernel resolution.
2. Build a deterministic extension allowlist for Resolve/S1/S2/S3, including `rkbin-tools` only if the pinned family lifecycle requires it for kernel configuration (its current known purpose is Rockchip binary/U-Boot support and its kernel relevance must be checked).
3. Include the Panther NPU extension only if a specific stage requires its artifact identity or NPU hook definitions; do not run its packaging callback in S1-S3.
4. Record every loaded extension name, resolved file path, content digest, recursive dependency edge, and the hook functions it defines.
5. Record the runtime `hook_point_calls.txt` plus hook function trace maps for each stage invocation.
6. Fail closed if an unexpected extension is loaded or a kernel-affecting hook differs from the approved inventory.

Do not implement this allowlist by disabling arbitrary Extension Manager internals. Prefer a Panther stage-mode config contract that resolves the needed extension set before manager initialization, while leaving ordinary full image builds unchanged.

### 21.5 Important correction: native configuration can load extensions before manager initialization

The board file and family files call `enable_extension()` before `initialize_extension_manager()`. The manager is initialized inside `do_main_configuration()`, after board and family sourcing and after several core configuration-time extensions are enabled. `ENABLE_EXTENSIONS` / `EXT` are also auto-enabled when the manager initializes.

Therefore the stage command must determine its extension policy **before** `prep_conf_main_minimal_ni()` reaches `do_main_configuration()`. Filtering after the manager initializes is too late: the hook composites have already been generated, and `enable_extension()` explicitly rejects later additions.

### 21.6 Current status and next evidence needed

**Source-verified:**
- Extension Manager loading order, recursive enablement, hook discovery/composition and runtime trace facilities.
- Panther board's direct extension enables and optional NPU gate.
- `rk35xx` → `rockchip64_common.inc` → `rkbin-tools`.
- Current workflow's explicit build profile and the corresponding directly enabled main/networking extensions.

**Not yet verified:**
- Full recursive dependency closure for every extension in the profile.
- Exact hooks defined by all extensions in that closure and whether any alter S1/S2/S3.
- Actual runtime extension/hook trace for a clean pinned Framework build with the Panther board injected.
- Whether `rkbin-tools` or another family extension must be loaded for any kernel-specific native operation.

**Next validation:** in a disposable pinned Framework checkout, run only the native configuration preparation for the exact Panther NB parameter set with filesystem/network side-effect monitoring, capture the extension list and hook trace, and compare the result against the proposed stage allowlist. This is a build-host research test only; it does not touch the Panther device or trigger the production workflow.


### 21.7 Hook ordering and execution semantics

The pinned manager does not implement a simple "last extension wins" model.

- It discovers hook points from functions named `<hook_point>__<implementation>`.
- Implementations without a numeric prefix are normalized to sort prefix `500_`.
- Implementations are sorted by the numeric/name key using general numeric sort, case-insensitive.
- Every implementation for a hook point is invoked sequentially in that order.
- Each invocation receives `EXTENSION`, `EXTENSION_DIR`, `EXTENSION_FILE`, `HOOK_ORDER`, and `HOOK_POINT_TOTAL_FUNCS`.
- Because these functions execute in the same shell and may mutate globals, later implementations observe earlier mutations. A variable assignment can effectively overwrite an earlier value, but that is ordinary sequential shell behavior, not a manager-level last-wins policy.
- A pre-existing function with the exact hook-point name causes the generated extension hook composition to be ignored with a warning; this is a conflict condition that the stage audit must detect.

The resolved hook manifest must therefore preserve the ordered implementation list, not merely a set of hook names. Function implementation identity should include the source file digest and the normalized function name.

### 21.8 Direct hook audit for the current Panther profile

The following is based on the actual pinned Framework extension files and the current Panther extension files.

| Extension | Hook(s) found | Effect if invoked during configuration / stage preparation | S1/S2/S3 relevance |
|---|---|---|---|
| `panther-x2-eth0` | `post_post_debootstrap_tweaks__panther_x2_eth0` | Writes a systemd .link file into the target rootfs; requires `SDCARD` | None; must not run in Resolve/S1/S2/S3 |
| `panther-x2-npu` | `artifact_kernel_version_parts__...`, `artifact_kernel_extra_packages__...`, `pre_package_kernel_headers__...` | Artifact identity hook probes tools and hashes inputs; package hook mutates artifact package map; headers hook builds module/DTBO and Debian package using live kernel/install staging | None in `prep_conf_main_minimal_ni`; artifact identity hook belongs to artifact resolution, package build hook is L4/full-build packaging only |
| `rkbin-tools` | `fetch_sources_tools__...`, `build_host_tools__...` | Fetches rkbin source; installs host executables under `/usr/local/bin` when its host-tool hook runs | Not a config hook; must not execute in Resolve/S1/S2/S3 |
| `armbian-config` | `custom_apt_repo__...`, `post_armbian_repo_customize_image__...` | Writes target-rootfs APT source and installs package in chroot | Image/rootfs only; not S1/S2/S3 |
| `uboot-binman-fix-pkg-resources` | `pre_config_uboot_target__...` | Edits U-Boot source `tools/binman/control.py` if legacy import exists | U-Boot preparation only; not S1/S2/S3 |
| `uboot-fix-pylibfdt-swig` | `pre_config_uboot_target__...` | Edits U-Boot pylibfdt source files if old calls exist | U-Boot preparation only; not S1/S2/S3 |
| `net-network-manager` | `extension_prepare_config__...`, `pre_install_kernel_debs__...` | Adds image packages during config; later changes target services/config files | Config hook is unrelated to kernel source/patch/config and should be excluded from a kernel-only resolver |
| `net-chrony` | `extension_prepare_config__...` | Adds the chrony image package | Unrelated to S1/S2/S3 |

Important distinctions:
- The `rkbin-tools` extension is enabled by the RK35xx family, but its source fetch and host-tool installation are separate hooks. Merely sourcing its extension file and registering those hooks does not itself fetch or install rkbin.
- The two U-Boot compatibility extensions define `pre_config_uboot_target` hooks. Their presence in the Extension Manager does not imply those hooks run during kernel-only stages.
- `net-network-manager` and `net-chrony` are the only directly identified extensions in this profile that define `extension_prepare_config` implementations. They mutate image package configuration, not kernel build inputs.
- `panther-x2-npu` has no `extension_prepare_config`, kernel config, kernel patch, kernel make, or source-copy hook in its current implementation.
- `panther-x2-eth0` has no configuration or kernel hook; its only hook is a target-rootfs write during later image customization.

### 21.9 Configuration-stage side effects and implications for a stage resolver

For the current profile, `prep_conf_main_minimal_ni()` invokes the native `extension_prepare_config` hook after user_config. This runs the NetworkManager and Chrony package-list mutations. The current extension set does not show a Panther-specific S1/S2/S3 hook being executed at this point.

There are still non-Extension side effects in the native configuration lifecycle:
- `config_early_init()` changes the process umask to 002 and initializes configuration tracking.
- `prep_conf_main_minimal_ni()` creates/uses Framework logging and extension-manager temporary directories.
- `do_main_configuration()` changes process working directory to `${SRC}`, resolves output/cache paths, and can inspect host timezone and proxy environment.
- If an APT proxy variable is present, the configuration code may perform a TCP reachability probe to that proxy and may unset proxy environment variables if the probe fails.
- It derives host DNS information from resolver files.
- The extension manager creates generated hook definitions and cleanup files under its temporary directory.
- The native family and board configuration files are executable shell code; they are not declarative data.

Therefore, even after excluding image-only extensions, native configuration preparation is not a pure, side-effect-free resolver. A safe stage adapter needs an explicit side-effect policy and a disposable workspace. For a kernel-only mode it should avoid enabling `net-network-manager` and `net-chrony` where possible, while preserving the native values required by the kernel path. It must also preserve the board/family hooks that resolve Panther's pinned kernel identity.

### 21.10 Extension audit conclusion

The source audit now establishes the direct hook inventory and ordering rules for the statically known Panther NB profile. It does **not** establish the complete recursive extension closure or actual runtime invocation trace; the Extension Manager trace is still required to close that gap.

A practical next implementation experiment is now narrower:
1. Create a disposable checkout of Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
2. Inject the current Panther board and userpatches files without changing their content.
3. Run the exact NB configuration parameter set in an isolated runner/container, with no kernel source fetch/build command.
4. Capture enabled extension file paths/digests, recursively enabled dependencies, defined hook functions, hook call order/source maps, environment/config deltas, filesystem writes, and outbound network attempts.
5. Compare normal NB config preparation with a proposed kernel-stage profile that omits image-only extensions.
6. Do not run `fetch_sources_tools`, `build_host_tools`, U-Boot preparation, `compile_kernel()`, artifact packaging, or any rootfs/image hook.

This experiment is not yet run. No CI workflow, Framework code, production extension, driver source, or Panther device has been modified as part of this audit.


### 21.11 Corrected lifecycle timeline and exact NB configuration

A further line-by-line review of the pinned `main-config.sh` and current NB workflow clarifies the exact ordering. The Extension Manager is initialized **inside** `do_main_configuration()`, but not at the beginning of that function:

1. `config_source_board_file()` has already sourced `panther-x2.conf`; the board has already enabled `panther-x2-eth0` and, when requested, `panther-x2-npu`.
2. `do_main_configuration()` enables the always-on `armbian-config`, `uboot-binman-fix-pkg-resources`, and `uboot-fix-pylibfdt-swig` extensions.
3. It resolves `NETWORKING_STACK`. The current NB workflow does not pass this variable, and `BUILD_MINIMAL=no`, so the pinned Framework defaults it to `network-manager` and enables `net-network-manager` plus `net-chrony`.
4. It sources the family configuration. For `BOARDFAMILY=rk35xx`, `rk35xx.conf` sources `rockchip64_common.inc`, which unconditionally enables `rkbin-tools`, and then `rockchip_vendor_common.inc`.
5. It evaluates kernel CVE extension selection. The current Panther board resolves to vendor source `https://github.com/unifreq/linux-6.1.y.git`, so the mainline CVE extension is not selected by the vendor-source branch.
6. It initializes the Extension Manager. At this point all extensions enabled by the board, main config, family, `ENABLE_EXTENSIONS`/`EXT`, and any recursive dependencies must already have been sourced.
7. It calls `post_family_config` and branch-specific family hooks.
8. Later in `do_main_configuration()`, it calls `user_config` and `extension_prepare_config`.
9. `config_post_main()`, with `skip_kernel=no` as set by `prep_conf_main_minimal_ni` when `use_board=yes`, calls `late_family_config`, derives kernel paths/header support, then calls `extension_finish_config`.

This corrects any reading that the Extension Manager is initialized only after all of `do_main_configuration()`: the manager is initialized partway through it, before post-family, user-config, and extension-prepare hooks.

The current NB workflow invokes `./compile.sh build` on `ubuntu-24.04`. The `build` command's pre-run redirects the actual build into Docker when the runner has usable Docker and the default Docker preference is active. Docker preparation also performs a separate host-side extension scan for `add_host_dependencies` and `host_dependencies_known`; see §21.21. The container-side Board/Family configuration and normal Extension Manager lifecycle are a distinct second context. The workflow does not explicitly pass `EXT` or `ENABLE_EXTENSIONS`; capture their effective values inside the container rather than assuming they are empty.

### 21.12 Kernel-stage extension profile: safe reduction candidate

For a kernel-only staged invocation, the current workflow's `NETWORKING_STACK=network-manager` is an image-userspace choice, not a kernel source/patch/config input. A stage invocation can explicitly pass `NETWORKING_STACK=none` to avoid enabling `net-network-manager` and `net-chrony`, provided the runtime comparison confirms no Panther kernel context field or approved hook depends on those extensions.

Other extensions are enabled earlier or unconditionally:
- `panther-x2-eth0` is enabled by the board file before main configuration.
- `armbian-config`, `uboot-binman-fix-pkg-resources`, and `uboot-fix-pylibfdt-swig` are enabled unconditionally by main configuration.
- `rkbin-tools` is enabled unconditionally by the RK35xx family include.

The family include's `rkbin-tools` extension supplies Rockchip host-tool/source hooks used by U-Boot paths; the Panther kernel-only S1/S2/S3 stages do not need to execute those hooks. The Panther board's `BOOT_SCENARIO=spl-blobs` and `RKBIN_DIR` still matter to a full image/U-Boot build, but do not imply that S1/S2/S3 should fetch rkbin or install its host tools.

A first-stage implementation should therefore distinguish:
- **Loaded for native board/family compatibility:** extensions that native config currently enables and whose top-level source is proven safe.
- **Allowed to execute in kernel-stage mode:** only hooks explicitly approved for Resolve/S1/S2/S3.
- **Forbidden during kernel-stage mode:** rootfs/image, networking package, U-Boot source/tool, kernel artifact identity and packaging hooks unless a later stage explicitly consumes them.

Do not simply omit an extension whose enablement is hard-coded in board/family/main config. Either retain it but block unapproved hook execution through a small, explicit stage policy in the Panther adapter, or make a narrowly scoped Framework adapter change that skips only the known image-only enablement paths. The choice must be validated against the native full-build path, which must remain unchanged.

### 21.13 Runtime trace capture: what the pinned manager actually exposes

The Extension Manager provides more evidence than a plain log:
- `extension_function_info`: functions defined by each sourced extension, with extension name, resolved file path and enabling stack trace.
- `defined_hook_point_functions`: all hook implementations discovered when the manager is initialized.
- `hook_point_function_trace_sources` and `hook_point_function_trace_lines`: implementations that were actually invoked, with Bash source and line traces.
- `EXTENSION_MANAGER_TMP_DIR/hook_point_calls.txt`: hook points called, in order.
- Per-hook `.orig.md`, `.compat`, `.exports`, and `.vars` files: call-site documentation and environment-name snapshots.

Important lifecycle detail: the arrays are in-memory Bash associative arrays. The normal `run_after_build__999_finish_extension_manager` hook exposes them to `extension_metadata_ready`, after which the manager's temporary directory is cleaned. A configuration-only test that returns directly from `prep_conf_main_minimal_ni()` should not assume the normal post-build metadata callback will run. Its disposable wrapper must dump the arrays and trace files immediately after configuration preparation returns, before process exit or cleanup.

The runtime harness should also capture the complete `extension_function_info` map. `hook_point_calls.txt` alone records hook-point names, not the extension files that defined them; the in-memory maps are needed to connect loaded files, defined functions, and actually executed functions.

### 21.14 Revised confidence and next test boundary

**Source-verified after this pass:**
- Exact ordering of board, main-config, family, network-extension selection, manager initialization, post-family, user-config, extension-prepare, late-family and extension-finish phases.
- Current NB workflow is direct-host `compile.sh build`, not Docker launcher.
- Current NB workflow leaves networking stack at the Framework default, so network-manager and chrony are enabled in normal image mode.
- The manager's in-memory and on-disk trace structures and their cleanup lifecycle.

**Still not runtime-verified:**
- Actual values of `EXT`/`ENABLE_EXTENSIONS` and all host environment inputs in the workflow runner.
- Recursive extension dependency closure and actual sourced file list for this exact build.
- All top-level source-time effects and actual Hook call trace under the Panther profile.
- Whether setting `NETWORKING_STACK=none` changes any non-image context used by the kernel stages.

**Next test:** use a disposable pinned Framework checkout and a temporary wrapper that calls the same native configuration functions with the NB inputs, but does not call `compile_kernel()`, any artifact acquisition command, U-Boot build/fetch hooks, rootfs preparation or image packaging. Dump the Extension Manager maps immediately after `prep_conf_main_minimal_ni()` returns. Run two profiles side-by-side: exact NB image configuration, and the candidate kernel-stage configuration with `NETWORKING_STACK=none`. Compare resolved kernel context fields and approved kernel-hook inventory. Instrument filesystem writes and outbound network attempts. This remains a local disposable research test; do not dispatch a GitHub Actions workflow or modify production code as part of it.


### 21.15 Correction: the production NB workflow does run the build inside Docker

The earlier statement in §21.11 that the current NB workflow runs directly on the GitHub-hosted Ubuntu host was incorrect.

The workflow invokes `./compile.sh build`. In the pinned Framework:
- `build` maps to `cli_standard_build_pre_run()` in `lib/functions/cli/cli-build.sh`.
- That pre-run calls `cli_standard_relaunch_docker_or_sudo()`.
- On a non-root Linux runner with usable Docker and default `PREFER_DOCKER=yes`, the command is redirected to the Docker launcher.
- The Docker launcher prepares/relaunches the original build command inside the Armbian container.

Therefore the production NB build is expected to run its actual configuration/build inside Docker on the GitHub-hosted runner. This also means the runtime experiment must distinguish host-side preparation (the NB scripts, source resolver and host APT dependency installation) from the container-side Armbian configuration and Extension Manager execution.

This correction supersedes the sentence in §21.11 claiming that Docker's host-dependency extension discovery path is not part of the workflow. It is part of the normal `build` command's Docker relaunch path, and must be included in the production-build provenance analysis. The actual container-side extension closure still needs runtime capture.

### 21.16 Why the existing config-dump command is not a sufficient trace harness

The native `configdump` command calls `do_capturing_defs config_board_and_remove_useless`, which invokes:

```bash
skip_host_config=yes use_board=yes skip_kernel=no do_logging=no prep_conf_main_minimal_ni
```

This is useful for native configuration preparation, but it then calculates the full image artifact set and serializes selected configuration variables. It does not export the Extension Manager's in-memory associative maps (`extension_function_info`, `defined_hook_point_functions`, and the hook trace source/line maps) as a durable trace artifact.

It also runs the normal `extension_prepare_config` and `extension_finish_config` lifecycle, so it is not a safe shortcut for the proposed kernel-only profile unless its loaded extensions and hooks are intentionally being measured.

### 21.17 Revised disposable runtime harness design

Use a **temporary, isolated CLI command** in a disposable checkout of the pinned Framework, rather than dispatching the production `build` command or reusing the image-oriented `configdump` output.

Harness outline:

1. Create a disposable checkout at exactly `3f3849bf50bfadff94d0d488eb968bdaf970dc72`; inject the exact Panther board file and the exact userpatches files produced by the NB preparation scripts. Do not edit the production repository or its workflow.
2. Add a temporary command name and handler only inside that disposable checkout. Its pre-run must not request basic build dependencies, Docker, sudo, or a build relaunch. It should execute the normal native CLI initialization and then call the native configuration preparation function.
3. Pass the same board/kernel inputs as NB: `BOARD=panther-x2 BRANCH=legacy RELEASE=noble BUILD_DESKTOP=no BUILD_MINIMAL=no KERNEL_CONFIGURE=no UBOOT_CONFIGURE=no`, plus the resolved `PANTHER_KERNEL_COMMIT`, `PANTHER_UBOOT_VARIANT`, NPU selection and the same userpatches tree. The temporary command must explicitly set `CONFIG_DEFS_ONLY=yes`, `skip_host_config=yes`, `use_board=yes`, and `skip_kernel=no` where required, and must not invoke the image build handler.
4. Run `prep_conf_main_minimal_ni()` in the same Bash process that loaded the Framework libraries. Immediately after it returns, serialize all Extension Manager maps and trace files before process exit. Also serialize the resolved kernel-context variables and the exact values of `EXT`, `ENABLE_EXTENSIONS`, `NETWORKING_STACK`, `USERPATCHES_PATH`, `BOARD`, `BOARDFAMILY`, `LINUXFAMILY`, `BRANCH`, `KERNELSOURCE`, `KERNELBRANCH`, `KERNELPATCHDIR`, `LINUXCONFIG`, `KERNEL_MAJOR_MINOR`, `ARCH`, `ARCHITECTURE`, `KERNEL_COMPILER`, and `KERNEL_EXTRA_CFLAGS`.
5. Run two separate disposable checkouts (not two profiles in one shell): (A) exact NB config with default `NETWORKING_STACK`; (B) the same config with `NETWORKING_STACK=none`. Separate processes avoid readonly/global state contamination and Extension Manager one-shot initialization.
6. Place both checkouts under disposable temporary directories. Capture process environment, filesystem writes (including outside the checkout), and outbound network attempts. If reliable syscall/network tracing is unavailable, mark that evidence unavailable rather than claiming zero side effects.
7. Assert that the harness never enters `compile_kernel()`, `kernel_prepare_git()`, U-Boot source/tool hooks, package builders, rootfs/image code, or any artifact download path. The purpose is config lifecycle observation only.

The temporary command is an experiment aid, not the proposed production `panther-kernel-stage` interface. The production adapter still needs its own design and review.

**Execution status:** this pass only inspected the pinned source and NB repository scripts. The disposable runtime harness has not been created or run; no workflow was dispatched and no production code or Panther hardware was changed.

**Correction to §21.11:** the exact NB workflow's Docker relaunch path is now source-verified. The container-side extension dependency closure and runtime hook trace remain unverified.


### 21.18 `NETWORKING_STACK=none` is a valid native setting

The pinned `main-config.sh` explicitly handles `NETWORKING_STACK=none`:
- it emits the “Not adding networking extensions” path;
- it does not fall through to an invalid-value warning;
- it adds neither `net-network-manager`/`net-chrony` nor the `systemd-networkd` pair.

This confirms that the proposed B profile is using a supported Framework value, not an undocumented sentinel. It remains a **candidate for the kernel-only resolver profile**, not a proposed change to the normal NB image configuration. The normal image build must retain its existing default NetworkManager/Chrony behavior.

### 21.19 Runtime test harness decision

The current native `configdump` command is not sufficient because it runs the full image artifact resolver and does not persist the in-memory Extension Manager maps. The normal `build` command is also unsuitable for this experiment because its pre-run deliberately relaunches into Docker or sudo.

The clean experiment entry point is therefore a temporary CLI command registered only in the disposable Framework checkout. It must have no Docker/sudo pre-run and must call `prep_conf_main_minimal_ni()` directly after normal CLI argument/config initialization. This retains the Framework's native parameter parsing, config loading and library runtime without invoking the production image build path.

A useful guard is to make the temporary handler abort if any of the following functions is called: `compile_kernel`, `kernel_prepare_git`, `kernel_main_patching`, U-Boot source/tool preparation, artifact download/build handlers, rootfs preparation, or image packaging. The harness should export trace state immediately after configuration prep, before any post-build cleanup path can run.

The two profiles should use separate fresh checkouts and separate processes. The candidate B profile changes only `NETWORKING_STACK=none`; all other inputs, including the prepared Panther Board and userpatches files, must be byte-identical. A profile comparison is invalid if the two resolved kernel-context variable manifests differ beyond expected image-only/package variables.

**Source-verified in this pass:** `NETWORKING_STACK=none` is explicitly supported; the normal `build` command invokes the Docker-or-sudo relaunch pre-run; the config-dump command has a different image-artifact resolution path.

**Not yet executed:** no disposable checkout was created, no temporary CLI command was registered, and no runtime trace was collected.


### 21.20 Disposable trace command patch prepared

A research-only patch is now stored at `research/armbian-extension-manager-trace-command.patch`. It adds a temporary `panther-extension-trace` CLI command to the pinned Framework's `lib/functions/cli/commands.sh`, without changing the production Armbian checkout or Panther NB workflow.

The command:
- has no Docker/sudo relaunch pre-run and requests no host dependency installation;
- invokes the native `prep_conf_main_minimal_ni()` path with `skip_host_config=yes`, `use_board=yes`, and `skip_kernel=no`;
- does not call the normal image artifact resolver or any build dispatcher;
- overrides the top-level kernel/image/Docker build entry functions with fail-fast guards;
- exports the four Extension Manager maps and copies the manager temporary metadata directory before the CLI cleanup handler removes it;
- writes a whitelist of resolved configuration variables, rather than dumping the complete environment (which could contain secrets);
- restricts the trace output directory to a child of the disposable checkout's `DEST`.

The command should be invoked from inside an already available disposable Armbian build container, with the pinned checkout mounted read-write and network disabled. Example argument profile:

```bash
./compile.sh panther-extension-trace \
  BOARD=panther-x2 BRANCH=legacy RELEASE=noble \
  BUILD_DESKTOP=no BUILD_MINIMAL=no \
  KERNEL_CONFIGURE=no UBOOT_CONFIGURE=no \
  CONFIG_DEFS_ONLY=yes COMPRESS_OUTPUTIMAGE=sha,img,xz
```

Profile A leaves `NETWORKING_STACK` unset. Profile B adds `NETWORKING_STACK=none`. Use two fresh disposable checkouts/processes, each with the exact prepared Panther board file and userpatches extension files. The board's `PANTHER_KERNEL_COMMIT` must be replaced by a real 40-character commit SHA recorded by the NB source resolver; do not use an invented or placeholder commit in the evidence run. Keep NPU disabled for the baseline NB profile unless deliberately testing the opt-in extension closure.

### 21.21 Docker host-dependency preflight is a separate extension lifecycle

The Docker build path has a second Extension Manager lifecycle on the Runner host, distinct from the board/family configuration inside the build container:

1. `cli_docker_run()` calls `docker_cli_prepare()`.
2. `docker_cli_prepare_dockerfile()` calls `enable_extensions_with_hostdeps_builtin_and_user("add_host_dependencies", "host_dependencies_known")`.
3. That function scans built-in `extensions/` and `USERPATCHES_PATH/extensions` for files defining those two hook families, enables the matching extensions, and initializes a separate Extension Manager.
4. The Docker preparation path then calls `early_prepare_host_dependencies` to construct Dockerfile host-dependency layers.

This preflight is not the same as loading the Panther Board file or running the container's `prep_conf_main_minimal_ni()`. It must not be conflated with the S1/S2/S3 extension profile. A repository search of the current Panther NB source found no `add_host_dependencies__*`, `host_dependencies_known__*`, or `early_prepare_host_dependencies__*` functions in its Panther-specific extension files, so those files do not currently add a Panther-specific host-dependency hook to this scan.

For the kernel-stage design, record these as two separate contexts:
- **Docker host-dependency context:** generic extension scan used only to prepare the build container image.
- **Kernel configuration context:** Board/Family/main configuration and its normal Extension Manager hooks inside the container.

The research patch captures only the second context, which is the one needed to compare the NB image profile against the kernel-only resolver profile. The first context has been source-audited and does not need to be rerun for every kernel stage.

### 21.22 Harness status and remaining validation

**Prepared but not executed:**
- the research-only CLI patch exists in the Panther research branch;
- the patch is not applied to Armbian's production source and is not part of any production workflow;
- no Docker container was started and no runtime trace was collected;
- the patch has not yet been tested with `git apply --check`, ShellCheck, or an actual Framework process.

**Next validation sequence:**
1. In a disposable local checkout, verify the patch applies cleanly to exactly Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
2. Run `bash -n` on the patched `commands.sh`; then execute the trace command in an already available disposable build container with `--network=none`.
3. Confirm the fail-fast guards are not reached, Extension Manager initialization count is exactly one, and all expected trace files are copied before cleanup.
4. Run the two profiles from clean checkouts and compare extension file closure, defined hooks, executed hook order/source, and the selected kernel-context variables.
5. If the patch fails, fix only the disposable research patch and rerun the affected validation; do not alter the production Workflow or Framework pin.

No production code, Workflow, NPU driver, or Panther device was changed by preparing this patch.


### 21.23 Harness source-level corrections after reviewing the exact CLI and cleanup code

A further pass checked the trace command against the pinned `commands.sh`, `utils-cli.sh`, `config-prepare.sh`, and `extensions.sh` implementations.

Confirmed:
- The command dictionary maps command IDs to handler names, and dispatch constructs exactly `cli_<handler>_pre_run` and `cli_<handler>_run`; the proposed `panther-extension-trace` → `panther_extension_trace` naming is correct.
- `commands.sh` is already part of the normal CLI library load path; this command does not require a new `lib/library-functions.sh` include entry.
- `prep_conf_main_minimal_ni()` runs `config_early_init`, board source, config pre-main, main configuration/Extension Manager initialization, extra configuration, and post-main configuration. It does not itself dispatch `compile_kernel()`.
- `initialize_extension_manager_counter` is a real integer global initialized by `extension_manager_declare_globals()`; it is incremented by `initialize_extension_manager()`.
- The Extension Manager cleanup handler is registered as an exit cleanup. Therefore the trace command can export the in-memory maps and copy the temporary directory after `prep_conf_main_minimal_ni()` returns but before the CLI process exits.
- The patch's output directory is now resolved only after native configuration preparation, because `DEST` is finalized during `config_early_init()`/configuration preparation. This avoids relying on a possibly unset early CLI value.
- The patch hunk line counts have been reconciled against the actual pinned source context.

**Still not established:** successful `git apply --check`, Bash syntax validation, and execution. The research patch remains untested as a patch artifact; corrected hunk counts are not equivalent to a successful apply.

The exact Framework source review also confirms that `prep_conf_main_minimal_ni()` sets `skip_kernel=no` for Board builds and runs `config_post_main()` with kernel configuration enabled. That is intentional: the experiment needs the final Board/Family-derived kernel identity fields, while the fail-fast guards prevent any source acquisition, patching, Kbuild, or packaging path from being entered.


### 21.24 Trace patch output-path fix and validation attempt

The research patch was corrected so `trace_out` is resolved and created **after** `prep_conf_main_minimal_ni()` returns. This ensures the default path uses the finalized native `DEST`. The second patch hunk count was also corrected to match its actual three context lines and 81 added lines.

Updated research patch commit: `1c80ae5b175717d88fb528e4f5cbebac906bae3b`.

A real local validation was attempted by cloning the pinned Armbian Framework commit into a disposable `/tmp` checkout, but the execution environment could not resolve `github.com`. Therefore:
- `git apply --check`: **NOT RUN** (checkout unavailable);
- `bash -n`: **NOT RUN** (patched file unavailable locally);
- trace command runtime: **NOT RUN**.

Static inspection confirms the two unified-diff hunk counts now match their contents. This is not a substitute for applying and parsing the patch. No production Framework, Workflow, driver, or device was changed.


### 21.25 Rechecked patch context against the pinned upstream file

Fetched `armbian/build/lib/functions/cli/commands.sh` directly at Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` and compared it with the research patch context.

Confirmed by source content:
- The command registry is `ARMBIAN_COMMANDS_TO_HANDLERS_DICT`, and the `build` / `distccd` / `flash` entries occur in the expected location for the first hunk.
- The file ends after `ARMBIAN_CLI_RELAUNCH_CONFIGS=()` and the closing function brace, matching the second hunk's end-of-file context.
- The handler naming convention documented above matches the CLI dispatch comments in this exact file.

This improves confidence in patch context compatibility, but still does **not** establish `git apply --check` or Bash parser success. No CI workflow was added or triggered; the remaining executable validation is still pending.


### 21.26 Isolated handler syntax check

The latest patch and the exact pinned upstream `commands.sh` were fetched again. The newly added handler block was extracted from the patch and passed `bash -n` in the local analysis runtime (exit status 0).

An attempted `git apply --check` against a small synthetic file containing the expected hunk context did not apply. That fixture did not reproduce the complete upstream file and its exact line layout, so this result is **not** evidence that the patch itself is invalid; equally, it cannot establish that the patch applies. Full-file `git apply --check` remains pending. No production checkout, workflow, CI run, or device was changed.


### 21.27 Corrected an actual EOF-context mismatch in the research patch

A full line-by-line hunk comparison against the fetched pinned Framework file found that the second patch hunk was not actually aligned: its context omitted the existing comment `# Keep a running array of config files needed for relaunch.` and therefore did not match the upstream EOF region. This was missed by the earlier visual/context review.

Corrected `research/armbian-extension-manager-trace-command.patch`:
- EOF hunk changed from `@@ -169,3 +171,81 @@` to `@@ -168,4 +170,82 @@`;
- restored the existing comment as an unchanged context line;
- retained the handler body unchanged.

Re-ran an exact hunk comparison against Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`: both hunks now have matching declared/actual old and new line counts, and every context/removal line matches the pinned source. This is a deterministic source-context check, **not** an actual `git apply --check`; the latter and full-file `bash -n` remain pending. Updated patch commit: `3dffe2de15376f4d3f2fb0c1c2852ec25c8a8133`.


### 21.28 Local full-file patch application and CLI registration checks

Using the complete `commands.sh` content fetched from pinned Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` and the latest research patch (`3dffe2de15376f4d3f2fb0c1c2852ec25c8a8133`), a disposable local fixture was reconstructed and checked:

- Base file line count: 171, matching the fetched pinned file.
- `git apply --check research.patch`: **PASS**.
- `git apply research.patch`: **PASS**.
- `bash -n` on the base file: **PASS**.
- `bash -n` on the patched full file: **PASS**.
- Sourcing the patched file, calling `armbian_register_commands()`, and checking the new command-to-handler mapping plus both handler definitions: **PASS**.
- Reverse-apply check also passed, confirming the patch can be cleanly removed from the fixture.

This is now an actual `git apply` and full-file Bash parse check against a local reconstruction of the fetched pinned file, rather than only a hunk-context comparison. It is still not a runtime test of a complete Armbian checkout. The current execution environment has no Docker executable and does not contain the full pinned Framework tree, so the Extension Manager trace command itself has **not** been run. No production workflow, CI, device, driver, or system configuration was changed.
