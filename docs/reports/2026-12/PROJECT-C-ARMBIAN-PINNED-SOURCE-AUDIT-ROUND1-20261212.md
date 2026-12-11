# Project C — pinned Armbian source audit, round 1

Date: 2026-12-12
Status: **STATIC SOURCE AUDIT / NO CODE OR DEVICE CHANGES**
Repository: `https://github.com/armbian/build`
Pinned Armbian commit: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`

This report records the first source-level comparison between the current NA board configuration and the exact Armbian build-framework commit pinned in `config/versions.env`. It is not a build result and does not authorize a hardware test.

## 1. Source files inspected

Pinned Armbian files:

| Path | Git blob SHA | Audit use |
|---|---|---|
| `compile.sh` | `a748fb5627473dc60cdf1c546499538643854012` | Native CLI entry point; invokes `cli_entrypoint` from `lib/single.sh`. |
| `config/sources/families/rk35xx.conf` | `1e59201a68e43e79bcba7c0611d186bf1e818371` | RK35xx family source and boot-script selection. |
| `config/sources/families/include/rockchip64_common.inc` | `2a15a2f1d0ff2d05489e7bd970004d27e15ec68f` | RK3566 boot scenario, bootloader artifacts, install writer, serial-console defaults. |
| `config/boards/rock-3a.conf` | `9e25b9a2a4819699cde2e2e7b0ac34304b0feafc` | Related RK35xx board example; not a Panther configuration template to copy blindly. |
| `config/bootscripts/boot-rk35xx.cmd` | fetched at pinned commit | Standard boot-media discovery, root PARTUUID and kernel/DTB loading. |
| `lib/functions/compilation/uboot.sh` | fetched at pinned commit | U-Boot .deb packaging, platform install script and metadata generation. |
| `lib/functions/compilation/kernel.sh` | `5b5504a2fa0825e76bea8769d4ba658abd8cae83` | Native kernel build and package flow. |
| `packages/bsp/common/usr/bin/armbian-install` | `2fe0355d7ab5a0c8d8a27a98bef2134afa548434` | Pinned installer entry-point compatibility shim. |

Current Panther repository files inspected:

- `config/versions.env` (Armbian commit pin)
- `.github/workflows/build-panther-x2-na.yml`
- `scripts/panther-x2-na/armbian/panther-x2.conf`
- `scripts/panther-x2-na/build-armbian-rootfs.sh`
- `scripts/panther-x2-na/pack-image.sh` and the 2026-12-10 NA packaging correction report (previously inspected).

## 2. Confirmed Armbian-native mechanisms

### 2.1 Native build entry point

The pinned `compile.sh` is the official CLI entry point and delegates to Armbian's own `cli_entrypoint`. The intended full-image operation is the native `build` command, not the current rootfs-export-only use of the framework.

The current NA workflow invokes the pinned framework but then manually creates the final raw image. This is not yet the native Armbian image lifecycle.

### 2.2 RK3566 boot-chain path exists in the RK35xx family

The pinned `rockchip64_common.inc` contains an explicit RK3566 case:

- `BOOT_SCENARIO` defaults to `spl-blobs`.
- DDR initialization input defaults to `rk35/rk3566_ddr_1056MHz_v1.21.bin`.
- ATF input defaults to `rk35/rk3568_bl31_v1.44.elf`.
- Rockchip USB loader input is defined for RK3566.
- `BOOT_SOC_MKIMAGE` is set to `rk3568` because the mkimage tool does not know the RK3566 name.
- The environment file is `rk35xx.txt`.
- The U-Boot target map builds `spl/u-boot-spl.bin`, `u-boot.dtb`, `u-boot.itb`, and post-processes the SPL path into `idbloader.img`.

This confirms that the family has a native complete RK3566 boot-chain assembly path. It does **not** yet prove that the default Radxa U-Boot branch/configuration is correct for Panther X2, nor that the DDR/ATF blobs are compatible with Panther X2's actual memory population.

The related `rock-3a.conf` is an RK3568 board example. It uses a real board defconfig and `BOOT_SCENARIO=spl-blobs`. Its board-specific U-Boot overrides are not automatically applicable to Panther X2.

### 2.3 Standard U-Boot package and update integration

The pinned `lib/functions/compilation/uboot.sh`:

- creates a package named `linux-u-boot-${BRANCH}-${BOARD}`;
- places board U-Boot artifacts under `/usr/lib/linux-u-boot-${BRANCH}-${BOARD}`;
- generates `/usr/lib/u-boot/platform_install.sh` by embedding the board/family `write_uboot_platform()` and related platform functions;
- generates `u-boot-metadata.sh` with board, branch, U-Boot source/revision, partition type, kernel DTB and serial-console metadata;
- uses the common post-install function to source the platform installer and, when `FORCE_UBOOT_UPDATE=yes`, call `write_uboot_platform` against the device associated with the running root filesystem.

Therefore, a Panther-specific writer should be supplied through the normal board/family hook only if the common RK35xx writer is insufficient. The standard package and platform hook are the integration point; a separate Panther updater is not the target.

The precise end-user update command has not yet been established. Do not document or promise an `armbian-update` command until its presence and behavior are verified in this pinned release.

### 2.4 Standard boot script is media-variable

The pinned `boot-rk35xx.cmd`:

- uses `${devtype}`, `${devnum}`, and `${distro_bootpart}` for reading the boot partition;
- defaults `distro_bootpart` to 1 if unset;
- obtains a PARTUUID from the actual boot partition when `devtype=mmc`;
- uses that PARTUUID as the default root device;
- loads `uInitrd`, `Image`, and the DTB through the same discovered boot device and partition;
- does not hard-code `mmc 1`.

This is the correct model for removable-media independence. The script has a fallback `/dev/mmcblk0p1` only if no rootdev and no PARTUUID are available; the normal MMC path derives PARTUUID from the discovered boot medium.

### 2.5 Installer entry point

The pinned `/usr/bin/armbian-install` is a compatibility wrapper. It requires `armbian-config` and forwards arguments to:

`armbian-config --api module_partitioner`

The installer implementation therefore lives in the Armbian-config module/install-engine path, not in the old standalone shell installer. The entry-point behavior is confirmed; the module's exact RK35xx/eMMC bootloader handling still needs a targeted source audit before claiming Panther compatibility.

## 3. NA-to-Armbian configuration differences and dispositions

| Item | Current NA value | Pinned Armbian behavior | Disposition |
|---|---|---|---|
| Board identity | `BOARD_NAME=Panther X2`, `BOARD_VENDOR=generic`, `BOARDFAMILY=rk35xx` | Standard board file under `config/boards/<board>.conf`; family selects RK35xx rules | Retain board identity concept; confirm naming/vendor metadata against Armbian conventions. |
| SoC identity | `BOOT_SOC=rk3566` | Explicit RK3566 family case exists | Retain as hardware-specific value. |
| U-Boot defconfig | `BOOTCONFIG=none` | Complete RK35xx U-Boot path expects a real build target/configuration; current NA explicitly supplies U-Boot externally | Not suitable as the final native U-Boot build configuration. Exact Panther defconfig/source remains **pending**. |
| Boot scenario | Not set in Panther board file | RK3566 family defaults to `spl-blobs` | Candidate default to inherit, pending verification of Panther SPL/DDR/ATF compatibility. |
| DDR/ATF inputs | External JP-TvBox U-Boot proper only in NA image; existing eMMC SPL prerequisite | RK3566 family selects RKbin DDR blob and RK3568 BL31 by default | Material difference. Preserve old known-boot evidence, but do not assume these blobs are Panther-compatible. Verify memory variant and boot-chain behavior before selecting. |
| U-Boot source | External JP-TvBox artifact | RK35xx family defaults to Radxa U-Boot source/branch | Pending comparison. Existing U-Boot proper is a known tested boot artifact, but not a complete Armbian U-Boot build/package. |
| Serial console | `SERIALCON="ttyS2:1500000"` | Family default is `ttyS2`; boot script appends `,1500000` when constructing `console=` | Strong source-level format mismatch. Candidate correction is `SERIALCON="ttyS2"`, retaining the proven 1500000 baud. Confirm generated `armbianEnv.txt`/bootargs in a non-device build before applying. |
| DTB | `rockchip/rk3566-panther-x2.dtb` | Standard `BOOT_FDT_FILE` path and `/boot/dtb/${fdtfile}` loading | Naming/path form aligns; Panther DTS content and placement still need validation in native kernel package. |
| Kernel branch | `BRANCH=current`, requested external kernel 6.1.193 | Pinned RK35xx current branch declares `KERNEL_MAJOR_MINOR=6.18`, `LINUXFAMILY=rockchip64`, and `LINUXCONFIG=linux-rockchip64-current` | Major unresolved difference. Need determine the clean Armbian-native override/package route for the already selected 6.1.193 source without breaking standard package naming/install. Do not silently replace 6.1.193 with 6.18. |
| Filesystem | `ext4` | Native Armbian image pipeline owns partition/filesystem layout | Keep ext4 as an evidence-backed candidate; stop imposing the custom two-partition geometry. |
| Partition table | `gpt` | Armbian board configs can declare `IMAGE_PARTITION_TABLE=gpt`; RK35xx boards use native image generation | Likely aligned; verify actual image defaults for this target. |
| Root device | `LABEL=PANTHER_ROOT` in custom image | RK35xx boot script derives PARTUUID from the actual boot medium unless overridden | Replace custom LABEL dependency with native UUID/PARTUUID behavior. |
| Rootfs | Armbian Noble CLI rootfs export only | Native build path integrates rootfs, kernel, bootloader and image | Rootfs export extension is not the final architecture; remove it from the production image path once native build is validated. |
| U-Boot install | fixed U-Boot proper at LBA 16384; SPL assumed in eMMC | Native `write_uboot_platform()` handles the selected Rockchip artifacts; U-Boot package embeds the hook | Replace custom packer assumptions with the native platform hook; verify Panther boot medium and eMMC write semantics before implementing any override. |
| Installer | Current custom image not proven compatible | `armbian-install` wrapper forwards to `armbian-config` module_partitioner | Installer compatibility pending module-level source audit and eventual authorized hardware test. |

## 4. Important interpretation

### 4.1 Do not confuse a generic RK3566 recipe with Panther X2 validation

The family-level RK3566 defaults prove that Armbian knows how to build an RK3566 boot chain. They do not prove that the default DDR blob, ATF binary, U-Boot defconfig, pinmux, regulators, storage topology or boot order matches Panther X2.

The existing Panther X2 hardware-tested values remain evidence and must be compared individually. In particular, the existing eMMC SPL dependency must not be carried into the new TF/USB image.

### 4.2 Do not change the requested kernel series by accident

The pinned RK35xx `current` family configuration targets 6.18, while current NA explicitly screens a 6.1.193 source commit. This is a genuine integration decision, not a cosmetic version mismatch. The native Armbian kernel build/package code supports source checkout, build, install and package generation as separate steps; the next audit must determine how to supply the exact selected source and configuration while retaining Armbian's package conventions.

### 4.3 No raw offsets should be copied from generic examples

The common RK35xx writer has scenario-dependent behavior. For `spl-blobs`, it writes `idbloader.img` and `u-boot.itb` to the standard Rockchip locations. The `binman` and UFS paths differ. The Rock 3A board example also overrides the generic writer for a different U-Boot build path.

Do not copy a generic offset or the Rock 3A override into Panther X2 without first choosing and validating the actual Panther U-Boot build scenario.

## 5. Next source-audit tasks

1. Inspect the pinned Armbian `armbian-config` source/module implementation used by the wrapper, specifically `module_partitioner` and its install-engine calls, to establish how it discovers platform U-Boot packages and selects the eMMC target.
2. Trace the pinned Armbian image-generation entry points and how the generated image invokes the U-Boot writer.
3. Determine the exact Armbian-native kernel source/config override needed to package the requested 6.1.193 commit, or document the incompatibility if the pinned build cannot do this cleanly.
4. Identify a Panther-compatible U-Boot source/defconfig and boot scenario. Compare the known tested JP-TvBox chain with the pinned RK35xx defaults without assuming either is automatically correct.
5. Audit RK3566 DDR blob choice against Panther X2's actual memory configuration and known boot evidence.
6. Complete the NA-vs-Armbian difference register before changing the board config or workflow.

## 6. Validation status

- [x] Exact Armbian build commit confirmed from `config/versions.env`.
- [x] Pinned RK35xx family and RK3566 boot-chain rules inspected.
- [x] Pinned standard Rockchip boot script inspected.
- [x] Pinned U-Boot package/install-hook generation inspected.
- [x] Pinned `armbian-install` entry-point shim inspected.
- [x] Current Panther board config and workflow compared.
- [ ] Installer module implementation audit.
- [ ] Native image-generation call-chain audit.
- [ ] 6.1.193 native kernel package integration decision.
- [ ] Panther-specific U-Boot defconfig/source/scenario decision.
- [ ] DDR/ATF compatibility decision.
- [ ] CI build with native full-image pipeline.
- [ ] Hardware boot/install/update tests (not authorized or run).

No code, workflow, image, TF, eMMC or Panther X2 device was modified during this audit.
