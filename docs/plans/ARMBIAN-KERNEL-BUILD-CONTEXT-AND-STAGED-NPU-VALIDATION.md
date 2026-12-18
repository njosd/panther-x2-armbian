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

**Important boundary:** this hook runs during headers-package construction, not as a generic early kernel-build hook. Do not treat it as a free-standing L2 entry point or assume its package-directory mutations are equivalent to modifying the live kernel build tree. Any Panther extension behavior using this hook must be described according to the exact variables and paths it actually consumes.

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

## 6. Framework version adapter policy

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

## 7. Current evidence and open items

### Verified by static source inspection

- The pinned Framework constructs kernel make parameters and a controlled environment in `run_kernel_make_internal()`.
- Kernel config is modified through Armbian/custom hooks and normalized by `olddefconfig`.
- Native kernel build and install targets run before kernel package creation.
- The headers package is populated from `kernel_work_dir` and explicitly includes `Module.symvers`.
- `pre_package_kernel_headers` is called during headers packaging and is documented to modify the prepared headers package directory.
- The audited Framework version does not yet use a separate `O=` output directory in its kernel make wrapper; source comments mark this as TODO.

### Not yet verified / must not be claimed

- That the currently available NB #44 headers artifact is complete and identity-matched until its contents and provenance are inspected for the current run.
- That every required compiler flag can be reconstructed solely from the packaged headers.
- That the historical successful L2 workflow and current L2 workflow are command-for-command equivalent.
- That the current full Armbian build run has succeeded. At the time of this audit, run `50220640860`, job `154888740648`, was still in progress.
- That L3 evidence from an earlier driver commit can be reused without checking the current overlay source blob hashes.
- That the normalized context contract has been implemented in code or covered by CI tests.

## 8. Immediate next work

1. Finish read-only inspection of the historical successful L2 run and its exact commands/artifact contents.
2. Inspect the current NB #44 headers artifact and prove its release, config, Module.symvers, and source provenance.
3. Inspect the current Panther NPU extension hook implementation and map each consumed variable/path to the Framework lifecycle.
4. Finalize the adapter contract and a concrete adapter for Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
5. Add regression tests and a single staged validation entry point only after the contract is reviewed.
6. Keep the current full native Armbian run as separate platform-integration evidence; do not redefine it as the mandatory L2 path.

No workflow has been changed and no new build has been triggered as part of this specification.
