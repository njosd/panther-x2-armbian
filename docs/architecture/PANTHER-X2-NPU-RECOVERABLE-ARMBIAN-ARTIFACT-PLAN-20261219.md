# Panther X2 NPU — recoverable Armbian artifact pipeline design

Date: 2026-12-19  
Baseline branch: `fix/npu-workflow-gates-20261218`  
Baseline commit audited: `885bfef630141a4290073898ecec4e470de0f422`  
Pinned Armbian framework: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`  
Scope: design audit and minimal-change proposal. This document does not change the build workflow or dispatch a build.

## 1. Decision

Keep Armbian's native artifact lifecycle and image assembly. Do not replace it with a new custom kernel/rootfs/image build system.

The current workflow needs recoverable boundaries around Armbian's existing artifacts, plus a narrower NPU input identity. A later image-stage run should consume already-built artifacts and assemble the image; it should not compile the kernel again merely because a rootfs staging helper or package-copy step changed.

No new full build should be dispatched until the current run has completed and the artifact-transfer design has passed static and short integration checks.

## 2. Verified native Armbian behavior

All source observations below refer to the pinned framework commit above.

### 2.1 Native commands and execution order

- `./compile.sh kernel` is a native Artifact command. The kernel Artifact is a `deb-tar` containing the packages registered in `artifact_map_packages`.
- `./compile.sh uboot` is the corresponding native U-Boot Artifact command.
- `./compile.sh rootfs` is a native RootFS Artifact command. It creates/obtains the RootFS tarball; it is not a complete image build.
- `./compile.sh build` performs the integrated image flow: prepare configuration, obtain/build the required package Artifacts, create/obtain the RootFS Artifact, install the selected package Artifacts into the target rootfs, then assemble and finalize the image.

Relevant pinned source:
- `lib/functions/cli/cli-build.sh`: `build` calls `full_build_packages_rootfs_and_image`.
- `lib/functions/main/default-build.sh`: package Artifacts are obtained first, then `build_rootfs_and_image`.
- `lib/functions/main/build-packages.sh`: the full build iterates the package Artifact list through `build_artifact_for_image`.
- `lib/functions/rootfs/create-cache.sh`: the full build obtains the RootFS Artifact and extracts it into the target rootfs.
- `lib/functions/artifacts/artifact-kernel.sh`: the kernel Artifact maps linux-image, linux-headers (when available), linux-dtb, linux-libc-dev, and extension-registered extra packages into a `deb-tar`.
- `lib/functions/artifacts/artifacts-obtain.sh`: cache lookup, remote retrieval, build, local packing, and optional remote deployment are handled centrally.

### 2.2 Native cache behavior

For each Artifact, Armbian calculates an identity from its inputs, checks local cache, then remote OCI cache, and builds only on a cache miss. A remote cache hit is downloaded and unpacked into the expected local cache.

Important distinction:
- Normal Artifact acquisition reads local and remote caches.
- `UPLOAD_TO_OCI_ONLY=yes` sets deployment mode. The pinned implementation explicitly ignores the normal cache lookup in that mode, builds the Artifact, uploads it to OCI, and removes the local Artifact directory. It is not a general-purpose “save this successful build while still reusing the cache” switch.
- The current Panther workflow declares only `permissions: contents: read`; it does not declare `packages: write`, configure registry login, or set up an Armbian OCI upload path. It therefore does not currently provide a writable OCI cache for Panther artifacts.
- The current workflow also does not save/restore Armbian's local cache between jobs or runs.

The practical first implementation should use explicit GitHub Actions Artifacts for stage-to-stage and run-to-run transfer. OCI write-through can be considered later, after credentials, repository permissions, retention and access policy are explicitly configured.

### 2.3 RootFS Artifact is not the final installed rootfs

The RootFS Artifact is a compressed base filesystem cache. During the full image build, Armbian extracts it and then installs the selected kernel/U-Boot/board package Artifacts before image assembly.

Its identity includes the aggregated package set and RootFS-related hook/framework hashes. The current framework also prefixes the RootFS version with `YYYYMM`; therefore a saved RootFS cache is only a matching hit when the computed identity (including month) matches.

Do not label the standalone RootFS tarball as a completed image rootfs.

## 3. What the existing kernel-only GitHub Artifact actually contains

The successful run is `50310560915`, commit `d10f1e42d29bc26a31e49435779e528b6776aba8`.

Artifact:
- ID: `17236796653`
- Name: `panther-x2-linux-6.1.195-kernel-rknpu-module-evidence`
- ZIP size: 2,708,904 bytes
- ZIP SHA256: `2ea0168c23a3ed1b997233799c6531d2afbaca019b20d32fe863fbdfe0377e37`

The downloaded ZIP was inspected. It contains:
- a real NPU Debian package under `packages-hashed/global/`;
- `rknpu.ko`;
- the three NPU DTBOs and the merged alternative DTB;
- kernel `.config`, Kbuild `auto.conf`, generated `autoconf.h`, and `Module.symvers`;
- a manifest with kernel source/framework/RKNPU commits, kernel release, toolchain/config provenance and hashes.

Verified file hashes:
- NPU .deb: `14c3440215b33bb4c03e9d25987fec1c2f5b0e1bff4df5832fce2df0bcc19c81`
- `rknpu.ko`: `862fa1cc916d5d044041e039f5ea88442278da7223a1337564a519414eb5d6b6`
- `.config`: `454693038039cdf6bad5713b2d1d028fffb3bbd80e52fe871b03a45876b8d189`
- `auto.conf`: `8e3343a9eaaf170de89fbea4555b8cba2b070f676e55b1d445712fbe5ad001da`
- `autoconf.h`: `a3c038cb9038f43aa74f70ca618d4b1c7f81b7c29cac990a79a507ce49e54534`
- `Module.symvers`: `f2e8adb9da22c001167284ff3846214101926f1068bf704bda98681ffcbae209`

The module extracted from the .deb is byte-identical to the separately saved `rknpu.ko`.

**Critical limitation:** this GitHub Artifact is an NPU module/package evidence bundle. It does not contain the complete Armbian kernel `deb-tar` or the four Linux kernel Debian packages. It cannot, by itself, satisfy the full native kernel Artifact cache lookup.

Its NPU package version contains `N88f311e75939a1de`. The later full-build path used a different NPU Artifact identity (`N9245a2bdf55d6e32` in the failed run's package evidence). The old .deb must not be installed or staged as the new package without matching the kernel package version and ABI evidence.

The existing bundle is still a valid candidate source for reusing the NPU module and DTBO payloads after comparison against the current build's:
- kernel source commit and release;
- `.config`, `auto.conf`, `autoconf.h`, and `Module.symvers` hashes;
- compiler/toolchain identity;
- DTB and overlay source blob identities;
- `rknpu.ko` hash.

If those match, a package-only metadata/staging change can be handled by rebuilding/repacking the NPU .deb from the verified payload, without recompiling the Linux kernel. The package's `Version` and exact `Depends: linux-image ... (= ...)` must match the selected kernel package version.

## 4. Identified cache-key over-invalidation

In `scripts/panther-x2-npu/armbian/panther-x2-npu.sh`, `artifact_kernel_version_parts__panther_x2_npu` currently hashes the entire extension file, the entire `build-npu-package.sh`, the Debian control template and framework commit file.

Between:
- the successful kernel-only baseline commit `d10f1e42d29bc26a31e49435779e528b6776aba8`, and
- current audited commit `885bfef630141a4290073898ecec4e470de0f422`,

the extension file only gained the RootFS staging hook (99 added lines; no removed lines). The package builder only gained the 11-line preservation step that copies the just-created .deb before Armbian's package reversion. The existing `pre_package_kernel_headers__panther_x2_npu` module-build hook was unchanged.

Those RootFS staging and package-preservation changes altered the whole-file digest even though they did not change the RKNPU source, overlay blobs, kernel configuration or module-build hook. This changes the kernel Artifact identity and can cause avoidable kernel Artifact cache misses.

Armbian itself hashes the kernel-relevant extension hooks:
- `pre_package_kernel_image`
- `kernel_copy_extra_sources`
- `pre_package_kernel_headers`
- `kernel_extra_create_patches`

Therefore the NPU-specific extra digest should be narrowed to actual NPU kernel/module build inputs and package-content inputs. RootFS staging and artifact-transfer helpers must be outside that digest. Package transport code must not be mixed into the module/kernel build identity.

This should be changed only after a test proves that changing a RootFS staging helper leaves the kernel Artifact version unchanged, while changing the RKNPU source, overlay blob, kernel config, module-build hook or toolchain changes the appropriate identity.

## 5. Proposed recoverable artifact boundaries

Use immutable manifests and SHA256 checks at every boundary. Every manifest must record the Armbian framework commit, project commit, board/branch/release, kernel source commit, DTS choice, U-Boot variant, effective configuration hashes, artifact name/version, file paths, file sizes and SHA256 values.

### K — Native kernel Artifact

Preferred payload:
- the exact Armbian kernel `deb-tar` Artifact file and its computed identity; and/or
- the complete set of Armbian-reversioned kernel .debs in the exact relative cache paths expected by Armbian.

It must contain the complete matching kernel package set, not only the NPU package. Preserve the exact Artifact identity and relative destination path so the next native `build` can hit the cache without custom injection.

### N — NPU module and NPU package

Separate the NPU delivery identity from the Linux kernel build identity.

Recommended logical contents:
- `rknpu.ko` and its vermagic;
- three DTBOs and merged alternative DTB;
- the NPU Debian package;
- kernel ABI dependency identity (`.config`, `Module.symvers`, headers/release and kernel package version);
- RKNPU source and overlay hashes;
- SHA256 manifest.

Two operations must be distinguishable:
1. Module build: required only when RKNPU source, kernel ABI, toolchain or module-build inputs change.
2. Debian packaging/staging: required when package metadata, file layout, documentation or rootfs staging changes. This must be possible from an already verified module/DTBO payload without rebuilding the Linux kernel.

The current `artifact_kernel_extra_packages` integration couples the NPU .deb to the kernel `deb-tar`. A full separation requires moving NPU package assembly out of the kernel Artifact and validating that the saved kernel headers/`Module.symvers` are sufficient to build the external module independently. Do not assume this until a short integration test proves it.

### U — U-Boot Artifact

Preserve the native U-Boot package/Artifact and the exact fixed binary pair provenance. Rebuild only if the selected U-Boot variant, binary assets, packaging or relevant framework inputs change.

### R — RootFS Artifact

Preserve the exact native RootFS `.tar.zst` and its computed cache identity. It is a base rootfs cache, not the final installed rootfs. RootFS staging helpers and package-set changes must affect the RootFS/image boundary, not the Linux kernel Artifact identity.

### I — Final image

The image stage consumes verified K, N, U and R artifacts, runs Armbian's native image assembly path, and uploads the final `.img.xz`, checksums and final provenance manifest. If image assembly fails, the preceding artifacts remain available and do not need to be rebuilt.

## 6. Minimal implementation sequence

Do not implement all boundaries at once. Use these gates:

1. **Finish and preserve the current run.** Do not cancel it. Record its actual package/image outputs and hashes if it succeeds. If it fails, preserve any partial artifacts uploaded by unconditional failure-safe steps.
2. **Narrow the NPU kernel Artifact identity.** Separate kernel/module build inputs from RootFS staging and package-copy transport helpers. Add regression tests:
   - RootFS staging-only change => kernel Artifact identity unchanged.
   - NPU source/overlay/module-build/config/toolchain change => relevant identity changes.
3. **Prove native kernel Artifact export/import.** Run a short native kernel Artifact command only after this design change is reviewed. Capture Armbian's exact Artifact identity/path and all reversioned package paths. Upload them as one immutable GitHub Actions Artifact with a SHA256 manifest. Restore them in a clean runner and prove that the next native `build` reports a cache hit and does not invoke kernel compilation.
4. **Prove independent NPU packaging.** Use the saved module payload and matching kernel ABI evidence to create a new NPU .deb with the exact kernel package dependency. If headers are sufficient, move module build into its own stage; if not, keep module compilation as a K-dependent substage but keep package-only changes independent.
5. **Prove RootFS export/import.** Use native `rootfs` to create the base tarball; export its exact path/identity; restore it into a clean runner; confirm full `build` consumes it.
6. **Image assembly.** Only after K/N/U/R restoration tests pass, call native `build` for image assembly and upload the image immediately after verification.

Use GitHub Actions Artifacts for the initial cross-job/cross-run handoff. Each consuming job must download by explicit source run/artifact identity, verify the manifest and SHA256, and reject mismatched inputs. Do not select “latest successful” implicitly. A future OCI write-through cache may be added separately, with explicit package-write permission and registry authentication; do not enable it by setting `UPLOAD_TO_OCI_ONLY=yes` in a normal cache-consuming build.

## 7. Current workflow gaps

At audited commit `885bfef`:
- one job performs preparation, native `compile.sh build`, verification, then image and Debian package uploads;
- there are no independent K/N/U/R jobs or intermediate uploads;
- there is no download/restore step for the existing kernel-only evidence Artifact;
- the current evidence Artifact is not a complete native kernel `deb-tar`;
- the workflow does not persist Armbian's local Artifact cache across runs;
- the workflow permissions are `contents: read`, with no OCI package-write setup.

The in-progress run at the time of this audit was `50413919026`, job `155546974883`, on commit `885bfef630141a4290073898ecec4e470de0f422`. Its native build step was still running; no output Artifact had yet been reported. This run must be allowed to finish and must not be treated as evidence of success or failure until GitHub reports a conclusion.

## 8. Explicit non-goals and guardrails

- Do not start another full build while run `50413919026` is in progress.
- Do not cancel or mutate the running workflow.
- Do not flash the TF image or operate the Panther X2.
- Do not change eMMC, TF cards, drivers, overlays or device services.
- Keep PR #20 open and draft; do not merge.
- Do not touch the archived NB/GMAC investigation.
- Do not claim hardware NPU inference, RKNN Runtime installation or runtime compatibility from build artifacts alone.

## 9. Status

**Verified**
- Native Armbian kernel, U-Boot, RootFS and integrated image Artifact interfaces at the pinned framework commit.
- Native kernel Artifact is a `deb-tar` and supports local/remote cache lookup.
- Existing successful kernel-only GitHub Artifact was downloaded; ZIP SHA256 and NPU package/module hashes were checked.
- Existing GitHub Artifact is not the full native kernel `deb-tar`.
- The NPU extension's full-file digest changed because RootFS staging and package-preservation code were added, although the existing module-build hook did not change.
- Current full workflow does not upload intermediate artifacts or restore a previous native cache.

**Not yet verified**
- Byte-for-byte compatibility of the old NPU module/DTBO payload with the current full build's final kernel ABI and DTS outputs.
- Exact cache path export/import using a clean runner.
- Independent module build from the published Armbian kernel headers package.
- RootFS tarball restoration in a clean runner.
- A complete K/N/U/R-to-I staged workflow.

**Not performed**
- No workflow modification for this proposal.
- No new build dispatch.
- No hardware operation.


## 10. Concrete native cache restore path — confirmed

A further source check confirms that preserving the native `deb-tar` is not the only valid handoff.

- `lib/functions/configuration/main-config.sh` sets `DEB_STORAGE=$DEST/debs` when `BETA` is not enabled; for this workflow that resolves to `output/debs`.
- `artifact_is_available_in_revisioned_local_cache()` in `lib/functions/artifacts/artifacts-obtain.sh` iterates every package ID in `artifact_map_packages` and checks the corresponding `artifact_map_debs_reversioned` file under `${DEB_STORAGE}`.
- If every mapped package is present, `obtain_complete_artifact()` marks the revisioned local cache as a hit and does not rebuild or unpack the kernel Artifact.

Therefore the simplest first implementation is:

1. Run the native `kernel` Artifact command in its own stage.
2. Immediately upload the complete `output/debs/` package set, including all reversioned Linux packages and the NPU extra package, together with the exact artifact identity and SHA256 manifest.
3. In the image stage, download that specific Actions Artifact, verify it, and restore the files to `armbian-build/output/debs/` without renaming them.
4. Run the native `./compile.sh build`. Armbian should detect the complete reversioned package set and skip kernel/NPU package compilation. The stage must assert the cache-hit log markers and fail if the kernel build function is entered unexpectedly.

This avoids depending on undocumented cache-file reconstruction: it uses Armbian's own documented reversioned-package lookup path. The exact package set must be complete; restoring only the NPU .deb is insufficient.

The same pattern applies to RootFS:
- preserve the exact `cache/rootfs/rootfs-<arch>-<release>-<type>_<version>.tar.zst` file and manifest;
- restore it to the exact relative path before the native image build;
- verify that the computed RootFS identity matches before accepting the cache hit.

This is the preferred minimum viable design for K and R. Saving the `deb-tar` as an additional archival copy is optional, not required for the first cache-restore proof.


## 11. RootFS staging hook must participate in the RootFS cache identity

A final cache-key audit found a second important issue.

At the pinned framework commit, `calculate_rootfs_cache_id()` hashes:
- the aggregated RootFS package set;
- the framework RootFS cache/create scripts;
- the `custom_apt_repo` extension hook;
- selected desktop inputs.

It does **not** hash the `post_post_debootstrap_tweaks` hook used by the Panther extension to copy the NPU package and test assets into the base rootfs.

Therefore a persistent RootFS cache could silently reuse an older tarball after the NPU .deb or staged helper files change.

Before enabling R cache reuse, add an explicit Panther NPU rootfs-stage fingerprint to the RootFS cache name. The pinned framework's `calculate_rootfs_cache_id()` appends `EXTRA_ROOTFS_NAME` to `cache_type`, which is then part of the RootFS Artifact name and final path.

The fingerprint should cover at least:
- SHA256 of the exact NPU .deb being staged;
- the Panther `post_post_debootstrap_tweaks` hook implementation;
- SHA256 values of the Runtime helper, C smoke-test assets and model-preparation assets staged into the rootfs.

The same computed `EXTRA_ROOTFS_NAME` must be passed to both standalone `rootfs` and final `build` commands. If the NPU package or any staged asset changes, the RootFS cache identity must change; if they do not change, the existing RootFS tarball remains reusable.

This is a required correctness gate, not an optional optimization. Until it is implemented and tested, do not trust a restored RootFS Artifact solely because its filename exists.
