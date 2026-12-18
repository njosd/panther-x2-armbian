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
