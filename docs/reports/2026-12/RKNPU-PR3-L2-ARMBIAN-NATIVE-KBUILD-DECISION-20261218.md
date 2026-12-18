# L2 validation — Armbian-native Kbuild integration decision

Date: 2026-12-18  
Status: **SUPERSEDED — HISTORICAL RESEARCH ONLY**  
Repository: `njosd/panther-x2-armbian`

> **Superseded on 2026-12-18:** The active implementation is the standalone L2 workflow documented in `RKNPU-PR3-L2-STANDALONE-ARMBIAN-WORKFLOW-20261218.md`. The proposal below to integrate L2 into the NB workflow is retained only as historical research and must not guide current implementation. NB remains unchanged.

## 1. Scope and fixed acceptance target

L2 remains the PR #3 external-module build acceptance only. It does not include DTBO layering, DTS validation, or hardware boot validation.

- Driver repository: `https://github.com/njosd/rknpu-module`
- Driver commit: `c8209d42f7d35ffda13980ac871acce70d01db3c`
- Kernel repository: `https://github.com/unifreq/linux-6.1.y.git`
- Kernel commit: `617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Kernel release: `6.1.194-legacy-rockchip64`
- Armbian framework commit: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`

Acceptance remains: exact driver HEAD; actual external Kbuild and modpost; ELF64/AArch64; exact kernel vermagic; retained build log, module hash and provenance.

## 2. Recent workflow evidence

### 2026-12-18 NB run #50253244161 / job #154993492665

The run completed the source resolution, source-default config/DTS selection, NPU extension staging and exact PR3 input assertions successfully. The step **Build Panther X2 with Armbian native pipeline** was cancelled while the framework was compiling the kernel. It was the full-image command `./compile.sh build`, not an L2 pass/fail result. Image/package evidence steps were consequently skipped.

Do not rerun this full image build for L2.

### Earlier standalone L2 attempt

The previous standalone L2 path unpacked a packaged headers .deb and attempted `modules_prepare` against a separately checked-out source tree. Run #50214380166 stopped because the extracted headers package did not contain the source-only `arch/arm64/tools/gen-cpucaps.awk` input. This was a validation-environment construction failure; the RKNPU driver had not reached compilation. Do not repeat this headers-unpack + manual-prepare approach.

The standalone workflow `.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` is historical/reference-only and must not be dispatched as the active L2 path.

## 3. Armbian-native findings

The current NB workflow `.github/workflows/build-panther-x2-nb.yml` calls:

```bash
./compile.sh build BOARD=panther-x2 BRANCH=legacy RELEASE=noble ...
```

That is the full image lifecycle. The official Armbian command reference explicitly provides `./compile.sh kernel` as a separate command that builds only the kernel and applicable DTBs, placing Debian packages in `output/debs`. Therefore a kernel-only validation target can use the same pinned board config, resolver, framework checkout, source revision and native kernel pipeline without entering rootfs/image assembly.

More importantly, the exact pinned framework source `3f3849bf50bfadff94d0d488eb968bdaf970dc72`, file `lib/functions/compilation/kernel-debs.sh`, confirms:

- Armbian has already completed Kbuild install targets before it starts creating the kernel Debian packages.
- The kernel packaging function has the actual `kernel_work_dir` build tree, not merely the exported headers package.
- Armbian calls the documented `pre_package_kernel_headers` extension hook with both `kernel_work_dir` and `headers_target_dir` in scope.
- The kernel headers package is assembled from the real Kbuild tree, then trimmed/cleaned and packaged. This explains why an exported headers package is not equivalent to the full build tree needed by the earlier manual `modules_prepare` attempt.

The hook documentation describes `pre_package_kernel_headers` as the supported extension point for processing the headers package before packaging, and explicitly identifies `kernel_work_dir` as the location of kernel sources.

## 4. Selected implementation direction

Implement L2 as a **kernel-only validation mode/stage inside the existing NB workflow**, not as another independent workflow.

1. Keep the existing NB source resolver, pinned Armbian checkout, Panther board configuration, exact kernel commit and selected DTS logic. Do not create a second source-resolution path.
2. Use Armbian's native `kernel` command for this validation target, not `build`. This excludes rootfs creation and image assembly.
3. Attach the PR #3 external-module validation to the pinned framework's `pre_package_kernel_headers` extension hook, where the already-built kernel tree is still available. The implementation must use the actual Kbuild output tree and the framework's already-resolved build environment; it must not reconstruct a second kernel tree from the Debian headers package.
4. Do not run `modules_prepare` as a substitute for a completed kernel build. Do not copy missing kernel source files into the packaged headers tree. Do not manually assemble a second set of architecture/toolchain/release arguments from workflow inputs.
5. The hook should build the exact PR #3 commit as an external module against the just-built kernel tree, fail the validation if Kbuild/modpost fails, and record the resulting `.ko`, vermagic, ELF architecture, source commits, framework commit and SHA256 evidence.
6. Preserve ordinary NB image-build behavior. The L2 path must not alter the production image target or imply that the L2 validation itself produced a flashable image.
7. Keep L3 (DTBO composition/structural checks) separate from L2's acceptance gate; do not let L3 delay the L2 driver build verdict.

## 5. Mandatory implementation checks before dispatch

The following must be statically confirmed against the pinned framework before enabling the L2 stage:

- The exact point at which `pre_package_kernel_headers` is invoked relative to the completed Kbuild targets.
- Whether `kernel_work_dir` is the correct `O=` output tree for this source configuration, and which Kbuild invocation form Armbian itself uses for external modules.
- Which of `ARCH`, `CROSS_COMPILE`, compiler wrappers and other build environment variables are exported at hook invocation; reuse them rather than duplicating workflow-side values.
- How to provide the exact PR #3 source checkout to the hook without changing the kernel artifact hash or polluting the kernel source tree.
- How to export the hook's evidence into the Actions artifact after the native `kernel` command completes.

Until those checks are complete, do not dispatch a new build. No new kernel package, image, or independent workflow run is justified yet.

## 6. Explicit non-goals

- No 6.18/7.x work; the active acceptance baseline remains generic Linux 6.1.194.
- No L3/DTS/DTBO expansion as part of L2.
- No repeated full-image build.
- No separate headers-only workflow or manual `modules_prepare` reconstruction.
- No changes to Panther X2 hardware, eMMC, TF, running services or device configuration.
