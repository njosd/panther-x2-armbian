# Panther X2 Project A — G4-P1 electrical evidence gate review

Date: 2026-11-29

## 1. Purpose and scope

Consolidate existing G0.6/G0.7, G4-P-R, G4-P0 design and G4-P0 first-runtime evidence to determine whether a real IO-domain supply/selector experiment can be admitted.

This is a host-side, read-only evidence review. No hardware access, build, device command, register access, power transition or media write was performed.

## 2. Current confirmed supply mapping

The fixed Linux 6.18.63 source and Panther X2 DTS establish the software-described mapping:

| IO-domain index | Supply | DTS regulator | SoC domain | Existing DTS / use context |
|---:|---|---|---|---|
| 0 | pmuio1 | vcc3v3_pmu / RK809 LDO_REG6 | PMUIO1 | DTS describes 3.3 V, always-on/boot-on |
| 1 | pmuio2 | vcc3v3_pmu / RK809 LDO_REG6 | PMUIO2 | UART2 M0 and I2C0 use PMUIO2 |
| 2 | vccio1 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO1 | Software mapping only; physical consumer topology not established |
| 3 | vccio2 | vcc_1v8 / RK809 DCDC_REG5 | VCCIO2 | DTS mapping |
| 4 | vccio3 | vccio_sd / RK809 LDO_REG5 | VCCIO3 | DTS mapping |
| 5 | vccio4 | vcc_1v8 / RK809 DCDC_REG5 | VCCIO4 | DTS mapping |
| 6 | vccio5 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO5 | GMAC1 M0 uses VCCIO5; GMAC1 PHY supply also references vcc_3v3 |
| 7 | vccio6 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO6 | Software mapping only |
| 8 | vccio7 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO7 | Software mapping only |

SoC-domain attribution is based on the Rockchip RK3568 Hardware Design Guide and the Panther DTS pin groups. It does not establish PCB copper connectivity or measured rail voltage.

## 3. Why SWITCH_REG1 remains the decisive blocker

Existing G4-P-R runtime observation on the G3 provider environment established:

- RK809 regulator provider was bound.
- The framework reported SWITCH_REG1 / vcc_3v3 state as enabled.
- Its regulator class entry had no microvolts, min_microvolts or max_microvolts attributes.
- Its reported num_users was 0 at that observation time.

These are Linux regulator-framework observations only. They do not prove physical output voltage, ripple, load capacity, or whether the rail is held up independently of Linux regulator control.

The board-level public-document search and prior user-photo review did not establish a Panther X2 H1GW V04 netlist, schematic, BOM, or verified VCC_3V3 testpoint. Therefore the physical SWITCH_REG1 output and safe probe point remain unknown.

The earlier report also notes that G4-P full mapping can encounter a partial-write-then-failure path: the IO-domain supply loop processes indices in order, and the SWITCH_REG1 regulator voltage query can fail after earlier domain processing. In addition, the RK3568 VSEL2 write return handling is not sufficient to infer selector success solely from a successful probe. A full nine-supply trial remains prohibited.

## 4. G4-P0 status after physical runtime

G4-P0 is now complete for its narrow purpose:

- G3-derived DTB delta: IO-domain child enabled and all nine supply properties removed; no other DTB changes found.
- Kernel config delta: only CONFIG_ROCKCHIP_IODOMAIN=y.
- Physical boot on SU08G reached RAM initramfs shell.
- IO-domain child platform device was created and rockchip-iodomain driver binding was evidenced by the driver-directory symlink.
- The no-selector-transaction conclusion remains a source-path expectation for this exact no-supply DTB, not a runtime MMIO trace.
- G4-P0 did not measure rails, activate GMAC/PHY or test TX.

No repeat G4-P0 boot is justified.

## 5. Safer experiment design implications

The previous G0.6 static review found that fixed-regulator providers with no GPIO/control ops can describe an already-powered, externally verified rail without controlling RK809 or writing PMIC registers. This is not a source of power and can lie about a rail that is off, unstable or not actually 3.3 V. Therefore it cannot be used until the exact board rail and its stable voltage have been independently established.

The same review found that fixed-regulator does not eliminate PMUGRF selector writes. For example, PMUIO2 (index 1) and VCCIO5 (index 6) can lead to selector writes. PMUIO1 (index 0) has no selector write in the RK3568 implementation, but still requires a correct physical rail description and a deliberate consumer-isolation design. No such experiment is authorized by this review.

A future staged design must:
1. Avoid stock RK809 MFD/regulator activation if the goal is to avoid inherited PMIC probe writes.
2. Provide only verified rails required by the one target domain.
3. Leave every unrelated supply property absent and ensure no unrelated consumer can probe.
4. Predict the exact IO-domain index sequence and every selector transaction before building.
5. Independently audit the final DTB/config diff and prepare a PREPARE-ONLY artifact.
6. Obtain separate explicit authorization before any physical boot/probe.

## 6. Gate decision

**G4-P1 electrical/selector runtime: BLOCKED. G4-P full mapping: NO-GO.**

Blocking evidence:
- No board-revision-matched H1GW V04 schematic/netlist/BOM.
- No traceable Panther X2 testpoint/net identification for VCC3V3_PMU and VCC_3V3.
- No independent physical voltage/stability evidence for those rails.
- SWITCH_REG1 has no regulator-framework voltage telemetry in the existing runtime observation.
- No verified PMUGRF VSEL readback interface; do not use debugfs/devmem or trigger selector writes merely to obtain a reading.

The G4-P0 success does not waive any of these blockers.

## 7. Next actionable input

The most useful missing source is a Panther X2 H1GW V04 board-revision-matched schematic PDF or PCB netlist. It must cover RK809 output pins, the VCC3V3_PMU and VCC_3V3 nets, RK3566 PMUIO1/PMUIO2/VCCIO5, and RTL8211F supply. If unavailable, manufacturer-confirmed testpoint/net identifiers are the next-best evidence.

Existing user-supplied board photos have already been reviewed; do not request duplicate board-wide photos. A new image is useful only if it exposes a specific unreadable component marking or trace needed after a netlist-based review.

Until such evidence arrives, retain G4-P0 as the completed binding-only checkpoint and continue host-side research only. Do not rebuild, boot, probe, measure at guessed points, or touch SN64G/eMMC.
