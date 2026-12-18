# Panther X2 Linux 6.1.195 NPU TF delivery gap review and Runtime acquisition plan

Date: 2026-12-18  
Review type: read-only source/workflow audit and delivery-plan correction.  
Target: Linux 6.1.195 only.

## Decision

The current PR #20 branch contains an independent Armbian-native full-image workflow plus source implementations for same-build NPU package staging, license-gated Runtime acquisition, and first-inference test tooling. It is **not yet a validated, immediately testable NPU TF delivery**: the new static checks have not run, the full image has not been built, the Runtime has not been acquired, and no `.rknn` model has been generated.

Implemented but unvalidated:
1. The exact same-build NPU Debian package is staged into the image rootfs through Armbian's native rootfs hook. The full-image verifier checks package metadata, SHA256SUMS, byte identity and hash equality against the separately uploaded package.
2. The three NPU DTBOs and merged alternative DTB remain in the separate NPU package and are intentionally not activated by default.
3. A user-invoked Runtime helper pins the upstream v2.5.0 objects, prompts for explicit license acceptance before network access, and provides hash-guarded installation/status/uninstall operations.
4. The rootfs staging directory also receives the C API harness, build/run scripts and a pinned MobileNetV2 INT8 model-preparation path.

The next gate is short static validation only. Do not dispatch the long full-image workflow until the static checks and source audit pass.

## Immutable review baseline

- Repository: `njosd/panther-x2-armbian`
- PR: [#20](https://github.com/njosd/panther-x2-armbian/pull/20), Draft/Open
- Branch: `fix/npu-workflow-gates-20261218`
- Reviewed implementation baseline: PR branch head is tracked in the PR; this document is updated incrementally and must not be treated as a frozen commit snapshot.
- Native image workflow: `.github/workflows/build-panther-x2-npu-armbian-native.yml`
- Armbian framework: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel source resolver target: Linux `6.1.195`, exact source commit expected from the resolver and verified in the successful kernel-only run as `13199b9faf2472900137cfd7384a8ad4c26c1293`
- RKNPU source: `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`
- Kernel-only evidence: [Actions run 50310560915](https://github.com/njosd/panther-x2-armbian/actions/runs/50310560915), module evidence artifact [17236796653](https://github.com/njosd/panther-x2-armbian/actions/runs/50310560915/artifacts/17236796653)

No workflow was dispatched during this review. No full image build, SD write, device boot, module load, eMMC access or SN64G access was performed.

## What is already implemented in the native workflow

- Manual `workflow_dispatch` only; the workflow rejects every kernel version input other than `195`.
- Pinned Armbian framework checkout and independent Panther board configuration staging.
- Exact kernel source resolution and same-build kernel tree use for the RKNPU module.
- RKNPU package creation through Armbian's `create_kernel_deb` and `artifact_kernel_extra_packages` extension interfaces.
- Kernel config / generated Kbuild config / Module.symvers checks.
- RKNPU module AArch64 ELF and exact kernel vermagic checks.
- Three ordered DTBO build and composition checks against the selected base DTB; the merged DTB is included in the NPU package.
- Package metadata checks for ARM64 architecture, matching kernel package version, exact kernel-image dependency, module path, three DTBO paths and merged DTB.
- Full native Armbian image output, kernel Debian packages, U-Boot package and manifest checks.
- Read-only CI inspection of the completed image, including U-Boot raw-sector byte comparison and checks that the base image does not silently enable or embed NPU overlays.

These checks are valuable and must be retained. In particular, do not weaken the kernel/package ABI matching, module vermagic, DTBO composition, U-Boot byte checks, or read-only image inspection to make the build pass.

## Delivery gap 1 — NPU package is not part of the TF image

The current workflow uploads:
- one native Armbian `.img.xz`;
- kernel/U-Boot Debian packages;
- one separate `panther-x2-npu-legacy-rockchip64` Debian package.

The NPU package is not auto-installed into the rootfs and is not staged into the image as a local installable file. The current post-build image inspection explicitly rejects NPU DTBO/DTB files in the base image, which is correct for the safe default but does not solve local availability of the driver package.

### Required correction

Use a pinned Armbian native rootfs extension hook (not post-build image mutation) to stage the exact same-build NPU .deb and its SHA256/provenance into a dedicated directory such as:

`/root/panther-x2-npu/`

The image must retain the safe default boot configuration: do not auto-enable NPU overlays, do not change the active DTB, and do not silently load the driver during first boot.

The image acceptance step must verify, read-only:
- exactly one staged NPU .deb exists in the rootfs;
- its package name, version and architecture match the separately uploaded .deb;
- its SHA256 is byte-for-byte identical to the same-build package in `output/debs`;
- the package itself contains the exact 6.1.195 module and the three ordered DTBOs;
- the base image still has no NPU overlay enabled and no NPU DTBO/DTB extracted into the active boot tree.

The rootfs hook timing is now verified against the pinned Armbian framework source:
- `lib/functions/rootfs/post-tweaks.sh` invokes `call_extension_method "post_post_debootstrap_tweaks"`.
- The hook contract explicitly says this is the last chance to touch `${SDCARD}` before it is copied to final media.
- `lib/functions/main/rootfs-image.sh` invokes `post_debootstrap_tweaks` after kernel/U-Boot and distribution package installation, then unmounts the rootfs and only afterward prepares partitions and creates the image.
- The existing Panther eth0 extension already uses this exact hook and writes into `${SDCARD}`, proving the extension pattern is already in this project.
- The pinned `lib/functions/compilation/kernel-debs.sh` creates kernel and extra kernel packages during kernel packaging, before the rootfs/image stage. The current workflow expects the generated packages under `output/debs`.

This establishes a suitable native rootfs staging point. The implementation is now present in `post_post_debootstrap_tweaks__panther_x2_npu` in `scripts/panther-x2-npu/armbian/panther-x2-npu.sh`: it resolves the exact reversioned NPU .deb through Armbian's `artifact_map_debs_reversioned` and `DEB_STORAGE` (the hashed source can be removed during artifact reversion), validates package name/architecture/version against the same-build kernel image package, stages the byte-identical .deb under `${SDCARD}/root/panther-x2-npu/`, and writes SHA256SUMS plus manual-install instructions. The driver is not installed and DT overlays are not enabled automatically.

A focused fixture test now exists at `tests/panther-x2-npu/test-rootfs-package-staging.sh`; the static validation workflow invokes it and includes the test path in its PR path filter. This test has not yet executed in Actions: the GitHub integration available in this session can commit files but cannot dispatch workflows, and no check run is currently associated with the latest commit. Therefore the hook is implemented but not yet CI-validated. The full-image workflow's read-only verifier now locates the single `/root/panther-x2-npu/` directory across mounted image partitions, requires exactly one staged `.deb`, validates package metadata and filename, verifies the staged `SHA256SUMS`, byte-compares it with the separately uploaded same-build `.deb`, and prints the matching SHA256. This verifier is committed but has not run because the full-image workflow has not been dispatched.

## Delivery gap 2 — Runtime acquisition is known, but not implemented

The official SDK source and immutable source identities are now confirmed from the v2.5.0 repository tree:

- Repository: [airockchip/rknn-toolkit2](https://github.com/airockchip/rknn-toolkit2)
- Commit: `2c723177a94fac65cbc036d722907ddbc91980cf`
- ARM64 runtime directory: `rknpu2/runtime/Linux/librknn_api/aarch64/`
- `librknnrt.so`: 8,189,368 bytes; Git blob SHA1 `1893dd0025a39b4c466f1bdfe99d5ab88e33a5ce`
- `librknnmrt.so`: 301,760 bytes; Git blob SHA1 `ca08e584e934781d9a2cdcc13339bf977e3e0fe3`
- Runtime API header: `rknpu2/runtime/Linux/librknn_api/include/rknn_api.h`; 36,524 bytes; Git blob SHA1 `0cc4fce2ed7e688d9497859288ccc277469d58a5`
- Additional public header files in the same pinned include directory: `rknn_custom_op.h` and `rknn_matmul_api.h`.

The identities above are Git object SHA1 values, not file SHA256 checksums. The actual downloaded file must be hashed locally with SHA256 and recorded in the test manifest. Do not mislabel a Git blob SHA as a SHA256.

### License boundary

The pinned upstream `LICENSE` explicitly says not to download, install or use the SDK until the user has carefully read and accepted the agreement. It grants limited use for compatible Rockchip applications, but does not clearly grant general redistribution of the unmodified proprietary Runtime binary in this public repository, public Actions artifacts, or the project's Debian package.

Accordingly:
- Do not embed either shared library or the SDK binary bundle in this public repository, public CI artifacts, the NPU .deb, or the downloadable TF image.
- Do not automatically fetch the SDK during GitHub Actions.
- Implement a user-invoked, interactive acquisition/install helper in the image or NPU package. Before network access it must show the official license URL and require an explicit typed acceptance from the user.
- Fetch only the immutable v2.5.0 raw file URLs at the pinned commit; verify the Git blob SHA1 identity, AArch64 ELF class/machine, and dynamic dependencies. Record the actual SHA256, byte size, source URL, pinned commit and acquisition timestamp locally.
- Install both ARM64 shared libraries together into a documented library directory and run `ldconfig`; refuse to overwrite unknown existing files. Provide an uninstall/rollback path.
- Keep the license and technical compatibility gates separate. A user accepting the license does not prove the Runtime works on Panther X2.

This is a user-authorized download path, not redistribution by the project. It still needs implementation and review before it can be called complete.

## Delivery gap 3 — the image needs a test path, not just a driver binary

The current NPU package supplies the kernel module and DT data, but the overall deliverable does not yet provide a complete first-inference workflow.

The eventual TF bundle should include:
- the 6.1.195 native Armbian image;
- the exact matching NPU .deb staged in the image and separately downloadable;
- a user-invoked Runtime acquisition/installer with license acknowledgement;
- a minimal ARM64 C API smoke-test harness linked to the pinned v2.5.0 headers/runtime ABI;
- one pinned RK3566 INT8 MobileNetV2 model from Model Zoo v2.5.0, with source commit, model SHA256, input metadata and license recorded;
- a single-command test wrapper that records Runtime version/hash, model hash, kernel release, module version/vermagic, device nodes, init/input/run/output return codes, elapsed time and synchronized dmesg;
- clear explicit steps for installing the driver package and enabling the NPU DT overlay only after the user has reviewed the target DTB/OPP settings.

The first test should hold kernel/module/DT baseline fixed and vary only the Runtime candidate against the existing historical 2.3.2 failure. No OPP, clock, IOMMU, kernel config or driver variables should be changed during that first comparison.

A successful smoke test would prove only basic RKNN execution on this exact tuple; it would not prove Immich integration, face-recognition model compatibility, sustained load or production stability.

## Version policy — 6.1.195 only

The earlier test-only TF preflight section in the historical audit document describes NB #44 / Linux 6.1.194. That proposal is **superseded and must not be executed** for this delivery.

For this work:
- reject 194 as an input, base image, kernel package, module package or fallback;
- do not combine 6.1.195 modules with any 6.1.194 rootfs/image;
- use the exact 6.1.195 native Armbian build path only;
- keep the successful 6.1.195 kernel-only run as ABI/build evidence, not as a substitute for a complete image build.

## Revised acceptance gates

| Gate | Work | Pass condition | Current state |
|---|---|---|---|
| G0 | Freeze 6.1.195 source tuple | Kernel, RKNPU and Armbian commits immutable | Partially passed; kernel-only evidence exists |
| G1 | Native NPU package integration | Same-build module, ABI, DTBO and package checks | Kernel-only module/package evidence passed; full extension path not yet proven |
| G2 | Rootfs package staging | Exact NPU .deb included in image via native hook and verified against separate artifact | Hook + read-only image verifier implemented; fixture/CI and image verification pending |
| G3 | Runtime acquisition helper | License prompt, pinned download, Git blob verification, SHA256 manifest, safe install/uninstall | Implemented in source; no download/install run or CI pass yet; smoke runner now verifies installed hashes before execution |
| G4 | Smoke-test assets | C API harness + pinned RK3566 INT8 model + reproducible result manifest | C harness, build/run scripts and model-preparation path implemented; model not yet generated and no device test |
| G5 | Full native TF image build | One image and matching package set; all post-build checks pass | Not run |
| G6 | Offline artifact review | Image, staged .deb, package, Runtime helper, model/test docs and hashes form one consistent delivery set | Not run |
| G7 | User authorization for device test | Explicit approval for SU08G only; eMMC/SN64G untouched | Not granted |

## Immediate next validation sequence

1. Run the short static validation workflow and inspect every job result. It must exercise the rootfs fixture, Runtime license/order contract, C harness syntax check, extension staging, shell/Python syntax and workflow YAML parsing.
2. If static validation fails, fix only the failing gate and rerun that short workflow; do not dispatch the full-image workflow.
3. Review the RKNN model preparation path and confirm Toolkit2 conversion API/input metadata on a licensed Linux x86_64 host before generating the model.
4. After short CI passes, re-audit the complete native workflow and its rootfs image inspection logic.
5. Only then present the long full-image workflow for explicit dispatch approval.

## Safety and execution status

- Read-only repository and upstream source inspection only.
- No Runtime binary was downloaded.
- No full image build or NPU package build was run.
- No workflow was manually dispatched during this review.
- No TF card was written or booted.
- SU08G remains untouched.
- eMMC and SN64G remain untouched.
- No device driver, DT overlay, kernel, bootloader, system configuration or network service was changed.
- PR #20 remains Draft/Open and unmerged.


## Read-only image package-identity verifier added — 2026-12-18

The native full-image workflow now verifies the staged NPU package before unmounting its read-only image partitions. It requires exactly one staging directory and one `.deb`, checks the staged filename and Debian package name/version/architecture against the separately built package and image kernel version, runs the staged `SHA256SUMS`, uses `cmp` for byte identity, and independently compares the two SHA256 values. The verifier also requires the staging README to be present. The short static workflow now contains source-level assertions for these checks.

This is implementation only, not a test result. No Actions run is associated with the latest commits; the fixture and YAML/shell validation remain unexecuted in this session. The full-image workflow remains manual-only and has not been dispatched. Runtime acquisition and inference assets are still outstanding.


## Runtime helper and first-inference tooling added — 2026-12-18

### RKNN Runtime acquisition

Added `scripts/panther-x2-npu/acquire-rknn-runtime.sh`. It is user-invoked and requires an interactive typed acceptance of the pinned Rockchip SDK license before any network request. It downloads only the two ARM64 Runtime shared libraries and the matching `rknn_api.h` from Toolkit2 commit `2c723177a94fac65cbc036d722907ddbc91980cf`. It validates Git blob SHA1 identities (not confused with file SHA256), ELF64/AArch64 headers for both libraries, and writes a local manifest containing byte sizes, source URLs, Git blob SHA1 and actual SHA256 values. It installs into a versioned private library directory, uses a dedicated ld.so.conf.d entry, refuses existing paths, checks dynamic dependencies, and provides hash-guarded status/uninstall behavior. No proprietary binary is committed or downloaded by CI.

Pinned identities:
- `librknnrt.so`: Git blob SHA1 `1893dd0025a39b4c466f1bdfe99d5ab88e33a5ce`
- `librknnmrt.so`: Git blob SHA1 `ca08e584e934781d9a2cdcc13339bf977e3e0fe3`
- `rknn_api.h`: Git blob SHA1 `0cc4fce2ed7e688d9497859288ccc277469d58a5`

### C API smoke test and model preparation

Added:
- `rknn-api-smoke-test.c`: minimal C API test for model init, IO metadata query, deterministic UINT8 input submission, `rknn_run`, output retrieval/release and Runtime/driver version reporting.
- `build-rknn-smoke-test.sh` and `run-rknn-smoke-test.sh`: compile against the locally acquired header/library and capture model SHA256, Runtime manifest, kernel release, module metadata, NPU device nodes, return codes, elapsed time and before/after dmesg snapshots.
- `prepare-mobilenetv2-int8.sh` and `convert-mobilenetv2-int8.py`: user-invoked model preparation on a separate Linux x86_64 host with RKNN Toolkit2 2.5.0 already installed and licensed. The ONNX input is pinned to ONNX Models commit `8e893eb39b131f6d3970be6ebd525327d3df34ea`, SHA256 `c0c3f76d93fa3fd6580652a45618618a220fced18babf65774ed169de0432ad5`, size 13,964,571 bytes. The preparation helper also saves the matching Apache-2.0 ONNX Models license beside the generated model and records its SHA256 in the model manifest. Conversion targets RK3566 and INT8. It uses a deterministic synthetic calibration set strictly for a runtime smoke test, not accuracy evaluation.

The Model Zoo v2.5.0 release is pinned to commit `837db8e992815ff8647eadb709f07067f4bc3a71`. Its MobileNet example lists RK3566 support, defaults to INT8 quantization, and uses the same ONNX model source. The generated `.rknn` file is not yet produced or hash-pinned because the conversion has not been run on a licensed Linux x86_64 Toolkit2 host.

The rootfs hook now stages these scripts and the C source under `/root/panther-x2-npu/`. The full-image read-only verifier checks their presence, executable bits, shell/Python syntax, and byte identity against the source workspace. The short static workflow also contains a C syntax-only check against a small API-surface stub; this is not an ABI check against the downloaded proprietary header and has not yet run. The rootfs fixture and short static workflow contain staging/source assertions.

### Validation boundary

All of the above is committed implementation only. No Runtime download, installation, model download/conversion, C compilation, NPU module load, or inference has occurred. No Actions check run is associated with the latest PR head, so the fixture and static checks are not yet validated. The model hash can only be recorded after an actual Toolkit2 conversion; the smoke model's synthetic calibration is not suitable for accuracy claims.

## Runtime smoke-runner integrity gate — 2026-12-18

The smoke runner now invokes `acquire-rknn-runtime.sh status` before compiling or executing the C harness. This verifies that both installed shared libraries and the API header still match the locally recorded SHA256 manifest. The short static workflow asserts this preflight is present, and the full-image verifier compares the staged runner byte-for-byte with the repository source. This is a source-level safeguard only; it has not yet run in CI or on Panther X2.