# Panther X2 NB — initial Armbian-native workflow

Date: 2026-12-12
Status: **NB #42 BUILD PASS / eMMC INSTALL AND BOOT PASS / FOLLOW-UP HARDWARE AUDIT PENDING**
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

Source-history nuance and explicit project exclusions: the fixed `unifreq/linux-6.1.y` repository itself has Makefile history entries for numeric releases `6.1.99` and `6.1.174`. Therefore those numbers cannot truthfully be described as absent from the generic repository. The project nevertheless explicitly excludes both candidate numbers based on the earlier RK35xx/BSP screening decisions. They are recorded in `config/panther-x2-nb-excluded-kernel-versions.txt` and rejected as a project policy before source resolution. This exclusion list is supplementary; it does not replace repository identity, branch ancestry and Makefile-version validation for every other manual version. Future exclusions must be explicitly recorded rather than inferred from a number alone.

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

Do not expose commit hashes, artifact IDs, SHA256 values, internal source-ref syntax, or cache keys as ordinary user inputs. Preserve them automatically in build metadata and logs for traceability. GitHub Actions `workflow_dispatch` does not support a true read-only display-only field or conditional visibility of inputs: the fixed source is represented as a single-option choice (the user cannot select another source), and the manual numeric field remains visible but is ignored when `latest` is selected. The interface is a design specification; it does not itself authorize a physical-device write.


## 7. Implementation baseline added 2026-12-12

The first NB implementation is kept independent of NA and uses the pinned Armbian framework.

### 7.1 Generic Linux 6.1.y source resolver

- `scripts/panther-x2-nb/resolve-kernel-source.sh` resolves `latest` from the fixed repository's `main` HEAD or finds a manual `6.1.x` commit by inspecting the repository's Makefile history.
- It verifies the repository remote, `main` ancestry, `VERSION/PATCHLEVEL/SUBLEVEL/EXTRAVERSION`, and exact source commit. It writes the resolved version/ref/commit to an output file for the build.
- `config/panther-x2-nb-excluded-kernel-versions.txt` explicitly rejects project-excluded `6.1.99` and `6.1.174`, even though those same numeric releases also appear in the generic repository's history.
- `tests/panther-x2-nb/test-kernel-source-resolver.sh` covers 6.1.193/194 exact commit resolution, the two project exclusions, invalid input and dynamic latest resolution.

### 7.2 Armbian-native board and U-Boot package integration

- `config/armbian/panther-x2.conf` is injected into the pinned Armbian source as `config/boards/panther-x2.conf`.
- The board selects Armbian branch label `legacy` for the generic 6.1 line, and overrides the family kernel source/ref/config through the board's `post_family_config` hook, before the pinned framework's common late-family validation/defaulting hook.
- The kernel configuration is generated from the selected source commit's own ARM64 `defconfig`; no project-specific kernel-driver pruning is added.
- The selected DTS is either the kernel source's own DTS or a patch from the fixed DTS A commit/blob. The A patch is generated against the exact selected kernel source and applied by Armbian's native patching stage.
- The U-Boot binary-asset source is pinned to `ophub/u-boot@6e70f41585f15c43f45fcae609adec1865e83eb5`. Because this asset-only repository has no root `Makefile`, Armbian's artifact version resolver cannot use it directly as `BOOTSOURCE`. The framework therefore uses the pinned upstream U-Boot `u-boot/u-boot@e092e3250270a1016c877da7bdd9384f14b1321e` checkout as a metadata-only anchor (no U-Boot source compilation); `UBOOT_HASH_EXTRA` includes the actual Ophub asset commit, selected variant and both blob hashes in Armbian's artifact identity. The custom package hook then records the actual Ophub repository/commit in package metadata and a provenance file. Both complete binary pairs are present at the Ophub commit:
  - JP-TvBox: `u-boot/rockchip/jp-tvbox/{idbloader.img,u-boot.itb}`; Git blob SHA1 values `4bf6c334d4bf16b83c4317286907a361de8be489` and `2e453265e2e87e0ebd41897131fa6447dff4c0d1`.
  - Panther X2 Ophub original / 6.1.116-associated baseline: `u-boot/rockchip/panther-x2/{idbloader.img,u-boot.itb}`; Git blob SHA1 values `d22b624fc90c46e656baf98894bee182316e692e` and `04cd10bddd4e823d2ea495ee95b264cb2bce1f4c`.
- An internal Panther X2 prebuilt-asset `BOOTCONFIG` sentinel enables Armbian's native U-Boot package stage; it is not a U-Boot defconfig and no U-Boot source compilation is performed. The board's `build_custom_uboot` hook places only the selected pair into the standard Armbian U-Boot package. Armbian still generates the package, `platform_install.sh`, image layout and installation/update integration. The default Rockchip writer installs `idbloader.img` and `u-boot.itb` using the pinned framework's standard RK35xx offsets.
- JP-TvBox remains an experimental candidate: the existing Panther X2 boot log verifies the main U-Boot can run and load Linux, but its SPL/DDR strings do not match the archived JP idbloader. The build manifest must preserve this evidence boundary; image generation is not a hardware validation claim.

### 7.3 Initial CI build

Workflow: `.github/workflows/build-panther-x2-nb.yml`

- Manual inputs follow the approved order and choices. On a code push affecting NB implementation files, CI uses defaults: latest generic 6.1.y, kernel-default DTS, JP-TvBox U-Boot.
- It runs resolver regression tests, injects the Panther X2 board config into the pinned Armbian tree, prepares the source-default kernel config/DTS patch, and calls Armbian's native `./compile.sh build`.
- It builds the initial server image on Ubuntu 24.04 LTS (`RELEASE=noble`), because the pinned framework otherwise opens an interactive release selector for the `legacy` branch in a non-terminal runner. This OS release is an internal initial default, not an extra user-facing input.
- It publishes the Armbian image, Debian packages and a provenance/checksum manifest as a prepare-only Actions artifact.
- The workflow itself only builds and publishes artifacts; subsequent user-directed Etcher writing and physical boot validation are recorded separately in [NB #42 hardware acceptance](../reports/2026-12/PANTHER-X2-NB-42-6.1.194-EMMC-BOOT-AND-BASELINE-20261212.md).

## 8. Current status and next work

### Completed

- [x] User decision recorded: generic Linux 6.1.y, not Rockchip Vendor BSP.
- [x] NB user-facing interface and source-family validation implemented.
- [x] Generic Linux 6.1.y source resolver, explicit exclusions, and regression tests implemented.
- [x] Panther X2 Armbian board configuration, kernel-default/DTS-A selection and U-Boot asset choices implemented.
- [x] Armbian-native NB workflow implemented.
- [x] NB #42 Actions run `48975274782` completed successfully for Linux 6.1.194.
- [x] Kernel source commit resolved to `617de09a01778f2dd32faab2a3dc2630bded7eeb`; Armbian framework remained pinned at `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- [x] Main Etcher image, Debian packages and audit report artifacts uploaded successfully.
- [x] User confirmed Etcher image write to eMMC and successful boot of Linux 6.1.194.
- [x] Runtime confirmed Panther X2 board identity, eMMC ext4 root filesystem, approximately 4GB RAM, onboard `eth0`, DHCPv4 and IPv4 default route.

### Pending / not yet verified

- [ ] Static/hardware evidence review of JP-TvBox SPL/DDR provenance; do not infer source provenance from a successful Linux boot.
- [ ] Audit the pinned `armbian-config` installer module and future native U-Boot update path.
- [ ] Read-only hardware inventory on the running 6.1.194 system: CPU details, NPU device-tree/driver/device-node layers, MMC/USB enumeration, Ethernet driver/link speed and `wlan0` sysfs origin.
- [ ] NPU/RKNN Runtime and Immich acceleration compatibility.
- [ ] Docker/Immich, storage performance, backup/restore and long-term reliability.

The full build and runtime evidence is recorded in [NB #42 / Linux 6.1.194 eMMC boot and baseline report](../reports/2026-12/PANTHER-X2-NB-42-6.1.194-EMMC-BOOT-AND-BASELINE-20261212.md).

The eMMC installation and boot are already completed user actions. This status update does not authorize further writes, package installation, service changes, driver changes, configuration changes, or stress testing.
