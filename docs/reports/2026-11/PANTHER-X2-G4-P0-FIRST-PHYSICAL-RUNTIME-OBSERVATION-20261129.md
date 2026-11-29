# Panther X2 Project A — G4-P0 first physical runtime observation

Date: 2026-11-29

## 1. Scope and provenance

This report records the first physical G4-P0 runtime session using PREPARE-ONLY package artifact 15309568796, workflow run 46260215060, job 141337931337. Physical target: user-confirmed SU08G 8 GB TF. Runtime: Linux 6.18.63+ #1 SMP Sun Nov 29 11:57:44 UTC 2026. Device-tree model: Panther X2. Kernel command line: console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init.

The user reported writing the package to TF and inserting it, then explicitly authorized power-on with “通电”. The attached UART log was reviewed in full (1,607 extracted lines). This report does not infer unobserved physical operations.

## 2. Boot and RAM initramfs result

**PASS — the G4-P0 boot payload reached the interactive RAM initramfs shell.** UART evidence includes initramfs unpack, “Run /init as init process”, G4-P0 banner/script execution, and BusyBox v1.37.0 ash prompt: (panther-x2-project-a-g4-p0) #.

The runtime root is rootfs; reported mounts are rootfs, procfs and sysfs. This is a TF-loaded kernel/initramfs with root filesystem in RAM, not a Linux root filesystem installed on TF or eMMC. TF supplied boot assets; Linux used RAM initramfs.

The init script mounts only procfs and sysfs. Its own scope does not write block devices or mount persistent filesystems. The log does not include /proc/partitions or block-device sysfs enumeration, so this session does not establish whether Linux enumerated block devices. “No persistent filesystem mounted” must not be restated as “no block-device enumeration”.

## 3. IO-domain device and driver binding

**PASS — runtime evidence supports IO-domain platform device creation and driver binding.** The script reports:

- DT node /sys/firmware/devicetree/base/syscon@fdc20000/io-domains exists; status is okay.
- Parent PMUGRF syscon platform device fdc20000.syscon exists.
- Platform device fdc20000.syscon:io-domains exists under /sys/bus/platform/devices.
- The listing of /sys/bus/platform/drivers/rockchip-iodomain contains a symlink named fdc20000.syscon:io-domains pointing to the corresponding device under /sys/devices/platform.

The symlink in the driver directory is decisive binding evidence; this is stronger than DT-node presence or platform-device creation alone. No explicit rockchip-iodomain probe-success dmesg line appears in the captured tail, but the sysfs driver-directory symlink independently confirms the bound-device relationship at observation time.

## 4. Selector transaction evidence boundary

The exact G4-P0 design enables the IO-domain node with all nine supply properties absent. The frozen source audit predicts that the driver obtains the PMUGRF syscon regmap, then skips absent optional supplies; with no configured supply and no RK3568 PMU init callback, the IO-domain path should not perform selector voltage reads or writes.

The runtime init script did not read PMUGRF selector registers. The UART log contains no direct MMIO bus trace, register trace, or instrumentation recording all accesses to the PMUGRF address range.

Therefore:
- Observed: IO-domain driver bound; no explicit IO-domain error appears in captured log.
- Static/source-design conclusion: the exact nine-property-free G4-P0 configuration should not execute IO-domain selector transactions.
- Not independently runtime-proven: absence of selector register reads/writes during this session, and absence of PMUGRF accesses by every other subsystem.

Do not upgrade the static expectation into a runtime trace result. Do not describe this as “no MMIO access”: PMUGRF syscon regmap/ioremap creation is expected.

## 5. Inherited side effects and other observations

This is not a fully read-only hardware session. Inherited RK809 I2C/MFD/IRQ/RTC/PWRKEY/regulator probe paths execute during boot and may write PMIC registers, as disclosed by the init script and admission review.

UART observations include FAN53555 regulator detection at I2C 0-001c, RK805 PWRKEY input registration, RK808 RTC registration as rtc0, and PSCI CPU hotplug tests passing. PSCI suspend tests did not start because cpuidle was unavailable; no suspend transition was performed by that checker.

Warnings observed: USB2 PHY Runtime PM usage count underflow twice (consistent with prior G2 observation; separate USB issue); DRM reported no available VOP (headless test context); SCMI malformed reply and SOC_ID not implemented (separate firmware-interface observations).

The captured script output does not include a targeted check of the RK809 regulator child's bound driver, regulator class contents, or current rail state. Do not import G2/G3 observations as new G4-P0 evidence.

## 6. Network boundary

G4-P0 candidate DTB/build design keeps GMAC1/MDIO/RTL8211F disabled. This session did not test Ethernet activation or TX and did not perform ABCD. No conclusion about network TX can be drawn from this boot.

## 7. Result matrix

| Item | Result |
|---|---|
| Linux 6.18.63 boot on Panther X2 | PASS |
| RAM initramfs /init and interactive shell | PASS |
| IO-domain DT node enabled | PASS |
| PMUGRF syscon platform device present | PASS |
| IO-domain platform device present | PASS |
| rockchip-iodomain driver binding | PASS |
| No persistent filesystem mounted | PASS |
| No block-device enumeration | NOT ESTABLISHED |
| No IO-domain selector transactions | STATIC EXPECTATION; NOT RUNTIME-TRACED |
| No PMUGRF access by any subsystem | NOT ESTABLISHED |
| GMAC/MDIO/PHY runtime or TX | NOT TESTED / OUT OF SCOPE |
| Electrical rail state | NOT MEASURED |
| PMIC side-effect-free boot | FALSE; inherited probe side effects remain |

## 8. Session disposition and next controlled step

G4-P0's intended runtime target — boot and bind the IO-domain child with all nine supply properties absent — is achieved.

The evidence does not authorize G4-P full mapping. That stage remains NO-GO because the SWITCH_REG1 readable-voltage issue and shared-rail risk are unresolved.

The UART capture ends at the interactive shell prompt. No subsequent user-space commands or power transition are evidenced. Preserve the session/log; do not issue commands, reboot, suspend, poweroff, actuate PWRKEY, or perform manual PMIC/regulator/GRF operations as part of this stage. Any next physical step requires its own explicit authorization.

Next research step: complete a host-side, read-only source-path cross-check for the exact 6.18.63 rockchip-iodomain probe and optional-supply loop against the exact G4-P0 DTB property set. This should clarify the source-level no-selector-transaction expectation; it will not be presented as runtime tracing. No rebuild is needed for that audit.
