# Panther X2 NB — initial Armbian-native workflow

Date: 2026-12-12
Status: **DESIGN / PINNED-SOURCE AUDIT IN PROGRESS / NO BUILD OR DEVICE ACTION**
Repository: `njosd/panther-x2-armbian`

## 1. Decision

NB is a new, independent workflow. The existing NA workflow and scripts remain unchanged and are reference material only.

The selected initial kernel route is **generic Linux 6.1.y**, based on the current Panther X2 test evidence. Do not substitute Rockchip Vendor BSP. This is a revisable engineering decision if later evidence justifies a change; it does not pin the project permanently to 6.1.193.

Use the pinned Armbian framework as the owner of the native build lifecycle:

- official `compile.sh build` entry point;
- Armbian kernel source checkout, configuration, compilation and native `.deb` packaging;
- Armbian U-Boot package, image assembly, boot scripts and installer/update integration;
- Panther X2 board-specific settings only where hardware requires them.

Initial scope is one Panther X2 target and one kernel line. Do not add a platform matrix or a replacement image packer.

## 2. Pinned inputs

| Input | Value | Status |
|---|---|---|
| Armbian build repository | `https://github.com/armbian/build` | Source-confirmed |
| Armbian build commit | `3f3849bf50bfadff94d0d488eb968bdaf970dc72` | Pinned in `config/versions.env` |
| Generic Linux 6.1.y repository used by NA | `https://github.com/unifreq/linux-6.1.y.git` | Existing NA source; retain as initial candidate |
| Initial kernel version/ref | Workflow input: 6.1.y version + exact 40-character commit | Must be validated against source `kernelrelease` |
| Panther X2 DTS | `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts` | Present in the NA source workflow; preserve default-vs-A-version selection |
| U-Boot proper binary | `JP-TvBox-u-boot.itb`, SHA256 `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce` | Artifact-level identity verified in prior CI |
| Shared input artifact | Run `47978088692`, artifact ID `16131880469`, name `panther-x2-n8-9-shared-inputs` | Existed and was unexpired at audit time; must recheck before reuse |

The JP-TvBox binary is not a source checkout or a complete boot chain. Its recorded provenance is:
- source base artifact: run `46822082317`, artifact ID `15575948214`, artifact ZIP SHA256 `2f896a7dc5d593ce656936ff1aaa73ff9ee2e47d73913f9eab0f2e8f32e8067c`;
- the earlier packaging workflow extracts `JP-TvBox-u-boot.itb` from the frozen base image at sector offset 16384, then verifies the binary SHA256 above;
- the available evidence does not yet identify the exact JP-TvBox U-Boot source repository, commit, defconfig, or matching SPL/DDR/ATF inputs.

Do not treat the U-Boot proper hash as proof of a complete, independently bootable U-Boot chain.

## 3. Armbian kernel integration findings

The pinned framework sources `config/sources/families/rk35xx.conf`, then runs the family configuration hooks. The hook `post_family_config` is explicitly documented in `lib/functions/configuration/main-config.sh` as the board/family override point after family defaults are loaded.

The pinned RK35xx defaults do not provide the selected generic 6.1.y line:
- `BRANCH=vendor` invokes `rockchip_vendor_kernel_config()`, which selects Rockchip's `linux-rockchip` BSP 6.1 branch. This is explicitly not the selected route.
- `BRANCH=current` sets `KERNEL_MAJOR_MINOR=6.18`, `LINUXFAMILY=rockchip64`, and `LINUXCONFIG=linux-rockchip64-current`.
- the pinned framework has no `linux-rockchip64-legacy.config` or generic 6.1-specific RK35xx config. The existing `linux-rockchip64-current.config` is generated for 6.18 and must not silently be reused as a 6.1 config.

The pinned framework's native kernel config loader supports `userpatches/config/kernel/<LINUXCONFIG>.config`. A compatible NB implementation can therefore:
1. keep `LINUXFAMILY=rockchip64` for the native RK35xx package/family integration;
2. set `KERNEL_MAJOR_MINOR=6.1`, `KERNELSOURCE` to the selected generic 6.1.y source, and `KERNELBRANCH` to the exact requested commit/ref in the Panther board's `post_family_config` hook;
3. set a dedicated Panther 6.1 `LINUXCONFIG` and generate that config from the selected source's own ARM64 `defconfig`, then let Armbian run its normal `olddefconfig` and kernel package pipeline;
4. explicitly select a Panther 6.1 patch directory rather than inheriting the missing/default `archive/rk35xx-6.1` path. The exact empty/custom patch-directory behavior still needs a static check before implementation.

The native package flow derives package names from `BRANCH` and `LINUXFAMILY`; it installs the kernel image, modules and DTBs and produces Armbian `.deb` packages. This is the intended route. No standalone kernel packer is permitted.

## 4. U-Boot integration gate

The pinned Armbian U-Boot pipeline has a native `build_custom_uboot` extension hook. It can skip ordinary source compilation and feed custom artifacts into Armbian's package stage; the package stage creates the standard `linux-u-boot-<BOARD>-<BRANCH>` package, `platform_install.sh`, and U-Boot metadata.

However, the existing JP-TvBox input is only a verified U-Boot proper `.itb` binary. The pinned RK35xx native RK3566 path normally assembles a boot chain with an SPL/DDR/ATF combination and U-Boot proper. The exact compatibility and provenance of pairing the JP-TvBox proper binary with Armbian-generated SPL/DDR/ATF are not established.

Therefore NB must not yet claim native JP-TvBox U-Boot support or generate a purportedly installable U-Boot package until these are resolved:
- identify the JP-TvBox source/revision/defconfig, or document that the binary is an externally sourced opaque artifact;
- identify and verify the matching DDR initialization, SPL and ATF components;
- define one complete boot chain for removable-media boot and eMMC installation;
- implement the Armbian package's board writer using the standard platform hook, with media discovery and install target behavior matching the pinned framework;
- ensure `armbian-install` and future U-Boot package updates use that same writer.

A U-Boot proper-only package that depends on an existing eMMC SPL is not acceptable as the final NB design.

## 5. Initial workflow design

Once the kernel and boot-chain gates above are resolved, NB should provide a single `workflow_dispatch` workflow with only necessary inputs:
- kernel version selection: `latest` (default, dynamically resolved from the selected generic Linux 6.1.y repository) or a manually specified final numeric component of `6.1.x`;
- Panther DTS selection: repository/kernel-version default DTS (default) or the fixed Panther X2 DTS A version;
- optional prior Actions run ID + artifact ID for a reusable verified U-Boot input;
- pinned Armbian framework commit (defaulting to the project pin).

Reuse rules:
- never use Actions cache as the only durable source of build products;
- reuse an artifact only after checking run ID, artifact ID/name, expiry, source fingerprint, and SHA256 manifest;
- publish intermediate kernel/U-Boot packages and manifests as Actions artifacts so a later run can resume from successful stages;
- a cache may accelerate work, but a cache miss must rebuild the affected stage rather than fail closed or require rebuilding unrelated successful stages.

The first workflow iteration should run native Armbian build and static/CI validation only. Do not flash TF/eMMC or perform a hardware boot test.

## 6. User-facing workflow interface and input validation

The NB workflow's user-facing interface is intentionally small. It must expose only the choices users need; source commits, artifact IDs, hashes and other provenance details are resolved and recorded automatically.

### 6.1 Kernel source repository (display first)

Show a read-only source field at the top of the interface:

**内核源码仓库（通用 Linux 6.1.y）**

`https://github.com/unifreq/linux-6.1.y`

This label and URL must make it unmistakable that the selected source is the **generic Linux 6.1.y** line, not the Rockchip Vendor BSP or another Rockchip-specific BSP. The repository URL is fixed by the workflow design and is not a user-editable input.

### 6.2 Kernel version (display second)

Provide two choices:

- **最新** — default. Dynamically resolve the latest valid version available from the fixed generic Linux 6.1.y repository at build time. Do not hard-code the currently observed version as the permanent default.
- **手动指定版本** — the user enters only the final numeric component. The prefix `6.1.` is fixed and cannot be edited. For example, entering `194` forms `6.1.194`.

The manual input accepts only digits representing the final numeric component; do not ask the user to type `6.1.`, `v`, a branch name, a suffix, or a commit. The complete version and exact source ref/commit are resolved internally.

### 6.3 Mandatory version-family and source validation

Correct numeric formatting alone is insufficient. Before starting the Armbian build, the workflow must prove that the requested version belongs to the selected **generic Linux 6.1.y** source line.

Validation must:

1. Validate that the manually entered final component contains digits only and construct the full `6.1.x` version.
2. Resolve the requested version from the fixed `unifreq/linux-6.1.y` repository; for `latest`, dynamically resolve the latest valid version from that same source.
3. Verify the resolved ref/commit is actually from the configured repository and that the source's own version metadata (including the kernel Makefile/kernel release as appropriate) matches the requested full version.
4. Reject versions that cannot be resolved from this generic source, or whose source metadata does not match. Do not substitute a similarly numbered Rockchip Vendor BSP, RK35xx BSP, or other vendor/custom kernel.
5. Record the resolved version, ref and exact commit automatically in build provenance. These implementation details are not user-entered fields.

Do not implement a hard-coded blacklist as the primary protection. Previously encountered numbers such as `6.1.99` and `6.1.174` must be rejected whenever they cannot be verified as versions in the configured generic Linux 6.1.y source. The rule applies equally to future version numbers.

If validation fails, stop before compilation and show a specific, user-readable error. At minimum distinguish:

- invalid input: **请输入有效的版本数字；这里只能填写 6.1. 后面的数字。**
- version not found in the configured source: **未找到对应的通用 Linux 6.1.y 版本，请检查版本号。**
- vendor/BSP or wrong source family: **该版本不属于通用 Linux 6.1.y，不能用于本次构建。**
- source metadata mismatch: **源码实际版本与指定版本不一致，已停止构建。**
- repository lookup/network failure: **暂时无法验证版本来源，请稍后重试。**

The UI may provide immediate numeric-format feedback, but repository membership and kernel-family validation must also run authoritatively at dispatch/build time. A client-side preview or format check must never be treated as proof that a version is valid.

### 6.4 DTS selection

Provide exactly two choices, matching the established NA interaction:

- **使用内核版本自带的默认设备树** — default; use the Panther X2 DTS supplied by the selected kernel source/version.
- **使用 Panther X2 DTS A 版** — use the project's fixed DTS A source/blob already identified in the project records.

Do not force DTS A as the only choice, and do not silently substitute DTS A when the user selects the kernel's default DTS. The selected option must be reflected in build provenance.

### 6.5 U-Boot selection

The user-facing U-Boot selector has exactly two choices:

- **JP-TvBox U-Boot** — default.
- **116 U-Boot** — the U-Boot associated with the original Linux 6.1.116 system.

Keep these as separate, mutually exclusive choices. Do not combine components from the two choices. The 116 U-Boot file set and complete boot-chain compatibility still require source/artifact verification; the UI choice does not imply that this gate has been passed.

### 6.6 Interface ordering and visibility

The interface order is:

1. Read-only **内核源码仓库（通用 Linux 6.1.y）**.
2. **内核版本**: 最新 (default) or 手动指定版本.
3. **设备树（DTS）**: kernel-source default (default) or Panther X2 DTS A.
4. **U-Boot**: JP-TvBox (default) or 116 U-Boot.

Do not expose commit hashes, artifact IDs, SHA256 values, internal source-ref syntax, or cache keys as ordinary user inputs. Preserve them automatically in build metadata and logs for traceability. The interface is a design specification; it does not itself authorize a build or any physical-device write.

## 7. Current status and next work

- [x] User decision recorded: generic Linux 6.1.y, not Rockchip Vendor BSP.
- [x] User-facing NB interface decisions recorded: fixed read-only generic Linux 6.1.y source label; latest/manual numeric version selection; mandatory source-family validation and user-readable errors; default-vs-DTS-A selection; JP-TvBox-vs-116 U-Boot selection.
- [x] Existing NA source repository and exact-commit input mechanism inspected.
- [x] Pinned Armbian board/family hook and native kernel package/config mechanisms inspected.
- [x] Existing JP-TvBox binary hash and Actions artifact lineage inspected.
- [ ] Verify the 6.1 custom kernel config and patch-directory handling against the pinned framework.
- [ ] Resolve complete JP-TvBox-compatible boot chain and native U-Boot package/install writer.
- [ ] Audit the pinned `armbian-config` installer module and native image assembly path.
- [ ] Implement `.github/workflows/build-panther-x2-nb.yml` and the minimum board config/extensions.
- [ ] Run workflow static validation and CI build; no device write.
- [ ] Only after separate explicit authorization: TF boot, eMMC installation, independent eMMC boot and update-path tests.

No NA files, device configuration, TF, eMMC or physical device were changed while preparing this design note.
