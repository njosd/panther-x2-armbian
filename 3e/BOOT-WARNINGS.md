# Panther X2 Project A — 3E boot-warning audit

Date: 2026-12-02  
Scope: host-side review of the 3E/G6-A boot log and the exact frozen Linux 6.18.63 / G5-A2 DTB / G4-P1 U-Boot inputs. No Panther device access, media write, flash, boot, or runtime test was performed for this audit.

## Findings and disposition

| Log item | Evidence from exact inputs | Classification | Action |
|---|---|---|---|
| USB PHY `Runtime PM usage count underflow` | In pinned `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`, `phy_pm_runtime_get_sync()` checks `pm_runtime_enabled()` and returns `-ENOTSUPP`, but `phy_pm_runtime_put()` unconditionally calls `pm_runtime_put()`. | Confirmed kernel-core bug matching the warning | Added separate patch `patches/6.18.63-g5-a2/0002-phy-core-guard-runtime-put-when-disabled.patch`. G5-A2 full ARM64 Image build passed in workflow run `46799140824`; the compiled symbol `phy_pm_runtime_put` is checked in the build evidence. Hardware warning clearance remains unverified until the new image is booted. |
| DRM `No available vop found` | Kernel config has `CONFIG_DRM_ROCKCHIP=y`, `CONFIG_ROCKCHIP_VOP=y`, and `CONFIG_ROCKCHIP_VOP2=y`. The exact G5-A2 DTB has `display-subsystem`, but `/vop@fe040000/status = "disabled"`; its IOMMU node is also disabled and no active display endpoint/panel path is described. | DTB headless/display-path choice, not a missing kernel driver | Keep DRM/VOP driver support available, but do not enable VOP/IOMMU or invent a panel/connector path merely to silence the log. A real display enablement must be a separately audited DTB experiment. |
| SCMI malformed reply / firmware version 0 | DTB declares `arm,scmi-smc` and protocol@14; kernel config enables SCMI SMC transport. Earlier logs show firmware version 0 and malformed reply. | Firmware/SCMI interface compatibility issue; not a missing userspace package | Keep SCMI enabled because it may provide platform clock/power services. Do not disable SCMI globally or change SMC IDs without matching firmware evidence. |
| OP-TEE absent / `opteed_fast` initialization error | Warning originates in the existing BL31/BL2 firmware chain before normal-world Linux entry; the boot continues to EL3 exit and Linux starts. The package has no matching OP-TEE payload. | Optional firmware service mismatch; not a Linux kernel config issue | Do not swap BL31/BL2 or add an unverified OP-TEE image. Treat as non-blocking while no OP-TEE consumer is required. |
| U-Boot DTB auto-load / FDT logo messages | Frozen U-Boot proper is reused. The existing G4-P1 `boot.cmd` explicitly loads the Panther DTB, but its banner incorrectly labels the image G4-P1 and says GMAC remains disabled. The actual G6-A image uses the G5-A2 DTB with GMAC/MDIO/PHY enabled. | One package metadata/script-label error plus separate U-Boot auto-display diagnostics | 3E now carries an accurately labelled boot.cmd and regenerates boot.scr with the same load addresses and boot sequence. U-Boot auto-DTB/logo diagnostics remain non-fatal if the explicit DTB load succeeds; no U-Boot binary/firmware change is made. |
| eMMC HS200 `Can't reduce the clock below 52MHz` | The controller reports the warning while the eMMC still enumerates as HS200. G6-A boot shows eMMC and TF devices available. | Non-blocking controller clock-limit diagnostic; no demonstrated I/O failure | Keep the existing eMMC mode and DTB settings. Do not force a lower mode or cap frequency without read/write error evidence. |

## Non-network components already enabled

The frozen kernel config already has built-in DRM core/Rockchip DRM/VOP/VOP2, USB host controllers, Rockchip INNO USB2 PHY, MMC/eMMC host support, and SCMI. The G5-A2 DTB enables the USB host path and eMMC/TF paths used by this test. Therefore, blindly adding duplicate Kconfig symbols would not fix the observed warnings.

The 3E offline ARM64 tool environment is expanded with:
- `modetest` from `libdrm-tests` for read-only DRM/KMS inventory;
- `mmc` from `mmc-utils` for read-only eMMC/SD capability inspection;
- existing `lsusb`, `lspci`, `dtc`, `fdtget`, `trace-cmd`, `strace`, `dmesg`, `ethtool`, and `tcpdump`.

These tools do not run automatically. No new display/USB/MMC hardware operation is started by the package.

## Boot-script correction

The old G4-P1 boot.cmd/boot.scr banner was stale and contradicted the actual G6-A payload. The 3E package now builds boot.scr from `3e/boot.cmd`. Kernel Image, G5-A2 DTB, G6-A initramfs and JP-TvBox U-Boot proper remain frozen inputs for this packaging stage. The command addresses and boot order are unchanged.

## Validation status

- Confirmed by source inspection: USB generic PHY runtime-PM put guard is missing in the pinned source; the new patch adds the missing guard.
- Confirmed by artifact inspection: DRM/VOP config is enabled but the VOP and VOP IOMMU DTB nodes are disabled.
- Confirmed by artifact inspection: SCMI is declared in DTB and enabled in kernel config.
- Confirmed by source artifact inspection: the previous boot.cmd banner was stale.
- Confirmed by CI: G5-A2 full ARM64 kernel build completed successfully (run `46799140824`); Image, config, manifest, checksums, built-in PHY core symbol and PHYCR2 diagnostic string were generated and checked.
- Pending: 3E PREPARE-ONLY packaging CI using that exact G5-A2 Image/config and the separately audited G5-A2 DTB.
- Not claimed: that any warning is cleared on Panther hardware. That requires a separately authorized boot of the new image.

## Additional U-Boot / vendor-firmware messages

The G6-A serial log also contains U-Boot-side messages such as `Failed to load DTB, ret=-19`, `Failed to get kernel dtb, ret=-19`, `no mmc device at slot 1`, `FIT: No boot partition`, and `Failed to find reset-gpios property`. These appear before or outside the explicit 3E boot script. In the same boot, the script subsequently selects `mmc 1`, loads Image/uInitrd/G5-A2 DTB successfully, and Linux reaches the G6-A shell. Therefore these messages are not evidence that the final explicit TF load failed.

Disposition:
- Keep the explicit `mmc dev 1` and file-load checks in the boot script; they provide the operative success/failure gate.
- Do not alter U-Boot environment, MMC reset GPIO handling, FIT search, or firmware merely to hide earlier generic probe messages. Their exact internal caller is not established from the available log.
- The U-Boot model string `Radxa ROCK3 Model C` belongs to the U-Boot proper's own board description; Linux separately reports `Machine model: Panther X2`. Do not treat the U-Boot string alone as proof that the Linux DTB is wrong.
- U-Boot FDT/logo/framebuffer diagnostics are consistent with the headless display path and frozen vendor U-Boot. The Linux-side VOP node is disabled. No logo/display path is needed for this UART-driven test, so no display hardware is enabled just to remove these messages.
- The vendor `sip_smc_get_dram_map: request share memory error` and SPI dimming-panel `spi_device_id` warning are retained as non-blocking firmware/vendor-driver observations. They are not changed without a demonstrated dependency on the 3E test.

## Other non-network accelerators and media blocks

The exact G6-A kernel config already has `CONFIG_VIDEO_ROCKCHIP_RGA=y` and `CONFIG_VIDEO_ROCKCHIP_VDEC=y`; the boot log confirms the RGA at `fdeb0000` probed. The G5-A2 DTB also contains the RK3568 VPU/VEPU/VDEC hardware nodes.

However, the pinned Linux source's `drivers/media/platform/rockchip/Kconfig` and `Makefile` include only RGA, RKCIF, RKISP1 and RKVDEC subdrivers. There is no mainline VPU/VEPU driver entry to enable with an extra Kconfig symbol in this source endpoint. Do not invent a config option or import an unrelated vendor driver into the 3E package. NPU/RKNN support is a separate driver/runtime compatibility project and is not added to this orange-region test package.

The package therefore keeps the available RGA/VDEC paths enabled, adds read-only DRM/USB/MMC inventory tools, and leaves unsupported display/VPU/NPU paths as explicitly recorded limitations rather than pretending they are enabled.
