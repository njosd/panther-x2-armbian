# Panther X2 Project A — G5-A1 hardware boot and runtime validation (2026-11-30)

## Scope and safety boundary

This report records the first physical Panther X2 boot using the G5-A1 Linux 6.18.63 kernel Image on the explicitly authorized 8GB SU08G TF card.

The boot composition is intentionally mixed:
- G5-A1 Linux kernel Image (6.18.63+).
- Frozen G4-P1 Panther X2 DTB.
- Frozen G4-P1 passive RAM initramfs and boot scripts.
- Existing eMMC SPL and JP-TvBox U-Boot proper supplied by the TF image's boot layout.

The G4-P1 strings in the boot-script banner and shell prompt identify the reused DTB/initramfs environment; they do not change the identity of the running G5-A1 kernel.

This was a passive observation session. The GMAC node's live DT status was directly read as `disabled`; its MDIO bus and PHY child nodes are present in the tree, but their individual status strings have now also been directly read as `disabled`. No network probe, PHY attach, interface open, DMA start or packet transmission was attempted. The user authorized writing/booting SU08G only. No operation targeting the 64GB SN64G TF card or eMMC writes was performed or requested. The running root is RAM-backed; no persistent filesystem was mounted.

## 1. Boot result

**PASS — G5-A1 kernel reached the RAM initramfs shell.**

Observed:
- DDR initialization completed; U-Boot reported 4 GiB DRAM.
- Existing eMMC SPL handed off to U-Boot; U-Boot selected TF `mmc 1`, found `/boot.scr`, and loaded the kernel, initramfs and DTB.
- Linux banner: `6.18.63+`, ARM64, SMP, build timestamp `Mon Nov 30 05:51:10 UTC 2026`.
- Linux device model: `Panther X2`.
- Four Cortex-A55 CPUs came online.
- `Run /init as init process` was observed; the initramfs printed its passive-observation banner and presented a BusyBox 1.37.0 ash shell.
- PSCI CPU hotplug checks completed with `Hotplug tests passed OK`.

This confirms the G5-A1 Image boots on the Panther X2 with the frozen G4-P1 support environment and reaches an interactive RAM shell. It does not validate long-duration stability, suspend, or network operation.

## 2. IO-domain runtime result

**PASS — the IO-domain platform device is bound to the expected driver.**

Device:
`/sys/bus/platform/devices/fdc20000.syscon:io-domains`

Driver symlink:
`../../../../bus/platform/drivers/rockchip-iodomain`

The IO-domain device exposed supplier links to:
- regulator.9
- regulator.19
- regulator.15
- regulator.14
- I2C device `0-0020` (RK809/RK805-family PMIC MFD parent)

The restored device-tree IO-domain node was present and `status = "okay"`, with all nine supply properties present in the node:
`vccio1` through `vccio7`, `pmuio1`, and `pmuio2`.

Read-only regulator observations:

| Regulator | Name | State | Reported voltage |
|---|---|---|---:|
| regulator.9 | `vcc_1v8` | enabled | 1,800,000 µV |
| regulator.14 | `vccio_sd` | enabled | 3,300,000 µV |
| regulator.15 | `vcc3v3_pmu` | enabled | 3,300,000 µV |
| regulator.19 | `vcc_3v3` | enabled | not exposed via `microvolts` |

The missing `microvolts` sysfs attribute for regulator.19 is an unavailable observation, not evidence of a disabled regulator. Regulator-reported voltage is not a physical measurement at the board pins. This runtime check establishes driver binding and selected regulator state; it does not independently measure all nine IO bank voltages or prove every external pad's electrical behavior.

The initial attempt to test the driver symlink with shell `[ -L ... ]` was invalid because this minimal BusyBox environment did not provide the `[` command. A subsequent direct `ls -l .../driver` check confirmed the driver symlink. The earlier `NO DRIVER BOUND` text is superseded and must not be treated as the result.

## 3. MMC and storage enumeration

Both enabled MMC host controllers bound drivers and enumerated the expected media:

| Physical controller | OF alias | Bound driver | Linux card/block identity |
|---|---|---|---|
| `fe310000.mmc` | mmc0 | `sdhci-dwcmshc` | eMMC DF4032, `mmcblk0`, 29.1 GiB |
| `fe2b0000.mmc` | mmc1 | `dwmmc_rockchip` | SU08G TF, `mmcblk1`, 7.40 GiB |

The eMMC also exposed boot0/boot1 (4 MiB each) and RPMB. The TF exposed partition `mmcblk1p1`.

Important numbering clarification: in this running DTB/Linux enumeration, `mmc0` is the eMMC controller at `fe310000`, and `mmc1` is the TF controller at `fe2b0000`. Identify the media by controller address, OF alias, CID/model and capacity, not by assuming `mmc0` always means TF.

The initramfs mount table contained only:
- `rootfs` on `/` (RAM-backed)
- `proc` on `/proc`
- `sysfs` on `/sys`

No persistent filesystem was mounted by `/init`. The kernel necessarily read boot files from the TF to start; this report makes no claim that the media were never read. No storage-write command was issued in this observation session.

## 4. Other observed platform components

- RK805 power-key input registered.
- RK808 RTC registered as rtc0.
- FAN53555 regulator at I2C address 0x1c detected.
- USB xHCI host controller registered and one root-hub port detected.
- Rockchip RGA registered as `/dev/video0`.
- Four CPU hotplug tests passed.

These are device-registration observations, not complete functional qualification of USB, RTC, RGA or all PMIC rails.

## 5. Warnings and limitations to retain

The following messages appeared; none prevented reaching the RAM shell, but they remain recorded rather than silently dismissed:

1. BL31 reported no OP-TEE supplied by BL2 and an `opteed_fast` runtime-service initialization error. Boot continued. OP-TEE-dependent functionality is not validated.
2. Rockchip DRM reported no available VOP. This is consistent with the current headless observation scope, but display functionality is not validated.
3. USB2 PHY reported runtime-PM usage-count underflow twice. USB host registration succeeded; USB PHY power-management correctness is not established.
4. SCMI reported a malformed reply (`real_sz:8 calc_sz:4`) before reporting protocol v2.0. Clock/OPP/SCMI behavior is not fully qualified.
5. The eMMC SDHCI driver reported that it could not reduce the clock below 52 MHz in HS200/HS400 mode. The eMMC was nevertheless identified as HS200 and enumerated. No eMMC throughput or reliability test was performed.
6. PSCI checker skipped suspend tests because cpuidle was unavailable. CPU hotplug passed; suspend/resume remains untested.
7. Regulator.19 did not expose a `microvolts` sysfs attribute.

U-Boot identified its model as Radxa ROCK3 Model C while Linux identified the board as Panther X2. This is a bootloader model-string discrepancy; Linux's runtime device-tree model was `Panther X2`.

## 6. Validation status

| Area | Status |
|---|---|
| G5-A1 Linux kernel boot to RAM shell | PASS |
| Frozen G4-P1 DTB/initramfs integration | PASS for this boot |
| Four CPU bring-up and PSCI hotplug | PASS |
| IO-domain driver binding | PASS |
| IO-domain supplier links | PASS |
| Selected regulator enabled states/readings | PASS as reported by regulator framework |
| Physical IO bank voltage measurement | NOT TESTED |
| eMMC and SU08G enumeration | PASS |
| Persistent filesystem mount by initramfs | NONE OBSERVED |
| Persistent media write | NONE ISSUED in this session |
| USB functional qualification | NOT TESTED |
| SCMI/OPP/clock qualification | NOT TESTED |
| Suspend/resume | NOT TESTED |
| GMAC node DT status | `disabled` (directly read) |
| GMAC platform-device instantiation | NONE OBSERVED (`fe010000*` absent) |
| Linux network interfaces | only `lo` observed |
| MDIO and PHY child-node status | status files are 9 bytes each, consistent with `disabled\\0`; exact strings not yet directly read |
| GMAC/MDIO/PHY probe or bus activity | NOT TESTED |
| Network interface open / DMA / TX | NOT TESTED |
| Physical Ethernet TX delivery | NOT TESTED |

## 7. Next controlled step

Do not repeat boot, CPU, PMIC, IO-domain binding or MMC enumeration checks. Keep GMAC disabled.

The next useful step is to read the MDIO bus and PHY child `status` properties directly, then close the passive network-isolation audit. The GMAC status, absent platform device and loopback-only interface have already been observed. This remaining check is read-only: no bind/unbind, module load, register write, interface activation, storage mount or reboot.

Only after that boundary is recorded should a separate review decide whether the G5-A1 passive phase is complete and whether a future, separately authorized GMAC probe-only phase is safe. No physical TX conclusion may be drawn from this report.


## 8. Live network-isolation boundary — runtime inspection (2026-11-30)

A read-only inspection was performed from the running RAM initramfs.

Observed:
- `cat /proc/device-tree/ethernet@fe010000/status` printed `disabled`. **GMAC DT node disabled: directly confirmed.**
- `/sys/bus/platform/devices/fe010000*` did not exist. **No GMAC platform device instance was created.**
- `/sys/class/net` contained only `lo`. **No Ethernet netdev was registered.**
- The GMAC DT node still contains an `mdio` child directory and an `ethernet-phy@0` child node. Their existence is static DT description only; it is not evidence that an MDIO controller or PHY was probed. Both child status properties were subsequently read directly and printed `disabled`.
- The MDIO `status` property file and PHY child `status` property file each have length 9 bytes. This is consistent with the 9-byte NUL-terminated string `disabled\\0`, and subsequent direct `cat` commands printed `disabled` for both. Their individual states are **directly confirmed disabled**.
- The minimal initramfs lacks `tr`; the earlier attempt to strip the NUL terminator failed for that reason. A later direct `cat` successfully read the GMAC status.

No MDIO bus scan, PHY register read, driver bind/unbind, module load, interface activation, DMA or TX was attempted.

### Network-isolation status

| Boundary | Status |
|---|---|
| GMAC DT node | DISABLED — direct runtime-DT read |
| GMAC platform device | NOT INSTANTIATED — path absent |
| Linux Ethernet interface | NONE — only `lo` |
| MDIO child status | DISABLED — direct runtime-DT read |
| PHY child status | DISABLED — direct runtime-DT read |
| MDIO/PHY bus activity | NOT TESTED |
| DMA / packet TX / physical TX | NOT TESTED |

This establishes that the running kernel did not instantiate the GMAC platform device or create an Ethernet interface. It does not establish physical Ethernet behavior or validate the TX path.

### Closure of passive network-isolation audit

The final direct read-only check printed:
- `/proc/device-tree/ethernet@fe010000/mdio/status` → `disabled`
- `/proc/device-tree/ethernet@fe010000/mdio/ethernet-phy@0/status` → `disabled`

Together with the directly confirmed GMAC parent status, absent GMAC platform device and loopback-only network namespace, the **G5-A1 passive network-isolation audit is CLOSED — PASS**.

This closes only the passive isolation phase. It does not authorize enabling GMAC/MDIO/PHY, loading drivers, probing hardware, opening an interface, starting DMA, transmitting packets or changing persistent storage. A separate safety review and explicit authorization are required before any active GMAC probe-only experiment.
