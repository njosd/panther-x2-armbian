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
- generic Linux 6.1.y version and exact source commit;
- Panther DTS selection (`current_default` or `a_version`, only when they differ);
- optional prior Actions run ID + artifact ID for a reusable verified U-Boot input;
- pinned Armbian framework commit (defaulting to the project pin).

Reuse rules:
- never use Actions cache as the only durable source of build products;
- reuse an artifact only after checking run ID, artifact ID/name, expiry, source fingerprint, and SHA256 manifest;
- publish intermediate kernel/U-Boot packages and manifests as Actions artifacts so a later run can resume from successful stages;
- a cache may accelerate work, but a cache miss must rebuild the affected stage rather than fail closed or require rebuilding unrelated successful stages.

The first workflow iteration should run native Armbian build and static/CI validation only. Do not flash TF/eMMC or perform a hardware boot test.

## 6. Current status and next work

- [x] User decision recorded: generic Linux 6.1.y, not Rockchip Vendor BSP.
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
