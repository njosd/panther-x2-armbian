# RKNPU PR #3 L2 — standalone workflow consuming the existing NB #44 artifact

Date: 2026-12-18  
Status: **IMPLEMENTED / STATIC REVIEW IN PROGRESS / CURRENT PR #3 L2 NOT YET RUN**

## User direction and boundary

L2 is a separate manually dispatched workflow. It does not edit, trigger, or depend on a new NB workflow run. It consumes the already successful NB #44 / Linux 6.1.194 kernel artifact and builds only the current PR #3 external module.

The earlier implementation proposal that ran Armbian's `./compile.sh kernel` and used a `pre_package_kernel_headers` hook has been removed. That would have rebuilt and repackaged the kernel, violating the artifact-reuse boundary. No such hook remains in this PR.

## Pinned reusable parent artifact

Verified from GitHub Actions metadata and the NB #44 audit artifact:

- NB workflow run: `49060568694` (success; head SHA `be87f88492eb06b6b86da23c0fd22c542b9144b8`)
- Kernel artifact ID: `16656840085`
- Kernel artifact name: `panther-x2-nb-6.1.194-kernel_default-jp_tvbox-debs`
- Kernel artifact ZIP SHA-256: `40dd31364b0efd5ca2ce6c5e6c672c09d1056957be4b4ae44d7cade90b4d0461`
- Headers DEB SHA-256: `d3554e333d5a0cf6f1b586149f81174b333bd91b6b3bd1bcadc037f8d7b9c861`
- Audit artifact ID: `16656685525`
- Audit artifact name: `panther-x2-nb-6.1.194-kernel_default-jp_tvbox-audit-report`
- Audit artifact ZIP SHA-256: `908eb2b95fca6a1d5004be1b70fa27af8fb138dedbdca6f5cde1bf9d2bc5bfdb`
- Extracted `BUILD-MANIFEST.txt` SHA-256: `2b67abf7fbbfe3e460a9f61b1317a9b1981a3d3e4a77cf36f4419fd948130f87`
- Kernel source: `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Kernel release: `6.1.194-legacy-rockchip64`
- Armbian framework: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- NB audit manifest confirms `Build result: SUCCESS`, `kernel_default` DTS and `jp_tvbox` U-Boot.

The artifact list API confirmed both artifacts exist, are unexpired, and have the pinned digests. The audit ZIP was downloaded and inspected; its manifest contains the expected kernel source/framework identities and exact headers DEB checksum.

## Reuse the existing exporter

The workflow calls the repository's existing `scripts/panther-x2-nb/export-kernel-build-inputs.sh`; it does not implement a second headers exporter.

This PR extends that helper to:
- validate the headers package, architecture, kernel release and generated UTS release;
- validate `UTS_MACHINE`, `CONFIG_ARM64`, compiler identity consistency between `compile.h` and `.config`;
- derive `ARCH=arm64`, `CROSS_COMPILE=aarch64-linux-gnu-`, `LOCALVERSION=-legacy-rockchip64` and the GCC version from the actual headers package;
- export a machine-readable `KBUILD-CONTEXT.env` and manifest;
- optionally copy the extracted headers tree to a disposable L2 workspace for Kbuild preparation.

A regression test builds a small fixture headers DEB and verifies the exported Kbuild context.

For the pinned NB #44 artifact, the compiler identity is GCC 14.2.0. The previously successful historical module-build log independently recorded Armbian's `LOCALVERSION_AUTO=n`; the workflow carries that setting and requires Kbuild's computed `kernelrelease` to equal the packaged release before module compilation.

## L2 execution

1. Verify the two immutable NB #44 artifact IDs/digests through the GitHub Actions API.
2. Download the existing NB #44 kernel Debian artifact and matching audit report. No NB workflow is dispatched.
3. Verify the audit manifest and exact headers DEB SHA-256.
4. Stage only the single headers DEB and call the shared exporter.
5. Check out the exact kernel source commit solely to supply source-only Kbuild inputs omitted from the packaged headers tree.
6. Derive Kbuild context from the exported headers and verify the source tree's computed `kernelrelease` against the package.
7. Run `modules_prepare` only against a disposable copy of the NB #44 headers tree. This prepares required generated host tools/headers; it does not rebuild the kernel Image, in-tree modules or kernel Debian packages.
8. Build the exact RKNPU PR #3 driver commit as an external module using the derived `ARCH`, `CROSS_COMPILE`, `LOCALVERSION` and host compiler.
9. Fail on Kbuild/modpost errors or warnings; validate module name, ELF64/AArch64 and exact vermagic.
10. Upload the module, logs, config, Module.symvers, derived Kbuild context, parent artifact identity and checksums.

## Fixed L2 source identity

- Driver repository: `https://github.com/njosd/rknpu-module.git`
- Driver commit: `c8209d42f7d35ffda13980ac871acce70d01db3c`

L3 DTBO compilation/composition is not part of this L2 gate. Historical L3 evidence is tracked separately and does not substitute for current HEAD L2.

## Repository and workflow boundaries

- NB workflow `.github/workflows/build-panther-x2-nb.yml` remains unchanged. Its blob SHA is identical on `main` and this PR branch: `220c3149efa91d365843d3ffa46f5fcee09c14b3`.
- The standalone L2 workflow is `.github/workflows/test-rknpu-pr3-l2-artifact-reuse.yml`; it consumes existing artifacts and does not run an Armbian kernel build.
- The old Armbian in-process extension hook was removed.
- No Panther X2 device, storage, production kernel pin, or services are touched.
- PR #3 is not merged by this work.

## Validation status

- NB #44 parent artifact and audit manifest: **verified**.
- Existing helper extended; fixture regression test: **PASS locally**.
- Exporter and test shell syntax: **PASS (`bash -n`)**.
- Workflow YAML parse and all embedded Bash run blocks: **PASS locally**.
- Workflow has not been dispatched; runtime L2 result remains pending.
- Current PR #3 HEAD L2 runtime result: **pending**.
- No kernel rebuild, kernel package rebuild, or L2 module build has been triggered from this PR.
