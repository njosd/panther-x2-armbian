# Panther X2 Project-A G2-PROBE admission checklist (static draft, 2026-11-29)

## Status

**G2-PROBE: HOLD / NOT AUTHORIZED.** This checklist is a source-derived admission draft only. It is not a procedure validated on hardware.

Fixed project revision: `0c7247bc617ff4a005a174a565e8a656f635ea06`  
Fixed Linux source: `ophub/linux-6.18.y` commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`

Related review: `PANTHER-X2-G2-STOCK-RUNTIME-FINAL-STATIC-ADMISSION-REVIEW-20261129.md`.

No build workflow was dispatched, no candidate image was produced, and no Panther X2/PMIC/TF/eMMC access occurred during this review.

## A. Preconditions before any future authorization request

- [ ] Independent G2 stock-runtime build workflow completed successfully from the pinned source and frozen R1 artifact.
- [ ] Formal build artifact SHA256 inventory verified after download.
- [ ] Independent PREPARE-ONLY packaging workflow completed successfully.
- [ ] Final runtime image SHA256, Image, DTB, uInitrd, boot.scr, boot.cmd, static BusyBox and U-Boot hashes recorded in a frozen manifest.
- [ ] Candidate DTB verified: RK809 node enabled; GMAC1, MDIO and RTL8211F disabled; SDIO/Wi-Fi disabled; TF/eMMC and USB host status matches the approved B1/R1 boundary.
- [ ] Final Kconfig verified: RK8xx MFD/I2C, RTC and PWRKEY built-in; `CONFIG_REGULATOR_RK808` absent; RTC HCTOSYS/SYSTOHC absent; GMAC/MDIO/PHY and USB NIC drivers absent.
- [ ] Target confirmed as dedicated SU08G only. SN64G and eMMC are explicitly out of scope; no writes to either.
- [ ] Before/after evidence capture plan and serial console control tested without using the PMIC candidate.
- [ ] External power-removal method and responsible operator agreed in advance. This method is not yet validated by this source review.
- [ ] User gives a separate explicit authorization for this exact frozen candidate and exact single probe session.

Any changed input hash, DTB status, config option, or boot chain invalidates the approval request and requires re-review.

## B. Expected probe and side-effect inventory

| Stage | Source behavior | Expected effect / evidence | Risk handling |
|---|---|---|---|
| I2C client bind | OF compatible selects RK809 variant; regmap initialized | I2C regmap access begins; this path does not independently reread silicon ID | Record exact driver bind and error status |
| MFD IRQ setup | `devm_regmap_add_irq_chip()` | IRQ mask/status reads, conditional ACK, mask-register RMW and parent IRQ setup | Not read-only; no manual register restoration |
| MFD pre-init | `rk817_pre_init_reg[]` applied by `regmap_update_bits()` | RTC_STOP, codec setup, GPIO IRQ polarity, thermal thresholds and related register updates | Partial failure may leave earlier writes in place |
| MFD child creation | RK809/RK817 cell table instantiated | clkout, regulator, PWRKEY, RTC, codec and charger child devices are created as MFD devices | A child device existing does not prove its driver bound |
| RTC child bind | RTC probe updates RTC control then writes RTC status mask | RTC_STOP cleared, READSEL selected, RTC status W1C bits acknowledged; alarm IRQ requested | This is a PMIC write. Alarm IRQ can later write RTC status ACK |
| PWRKEY child bind | Requests fall/rise IRQs and registers input device | IRQ requests and input device appear; IRQ framework may program/unmask IRQ state | Observe only; do not press/hold power key as a test |
| Regulator child | MFD cell exists, but `CONFIG_REGULATOR_RK808` is intentionally absent | No RK809 regulator provider/descriptor should register | Verify no regulator provider appears; do not infer from absence of consumer only |
| Sys-off registration | Panther DT has `rockchip,system-power-controller`; 6.18 accepts this property | Power-off and RK809 restart handlers registered | Registration alone does not invoke them; invoking them is forbidden |
| Shutdown callback | I2C driver's shutdown callback calls `rk8xx_shutdown()` | RK809 writes `RK817_SYS_CFG(3)` sleep-pin function bits | Normal kernel shutdown/reboot is forbidden during the probe |
| Suspend/resume | PM callbacks write `RK817_SYS_CFG(3)` | Sleep-pin function changes | Suspend/hibernate forbidden |

## C. Exact stop conditions

Stop evidence collection and do not initiate any further PMIC operation if any of the following occurs:
- I2C controller, RK809 parent IRQ, regmap, MFD core or either expected child fails to bind.
- Any unexpected child driver, regulator provider, GMAC, MDIO, PHY or USB network adapter appears.
- Any kernel warning, lockup, repeated IRQ storm, unexplained reset, unexpected rail/power behavior, or serial-console loss occurs.
- Persistent media is unexpectedly mounted or any write activity to persistent media is observed.
- Observed state differs from the frozen candidate's expected DTB/Kconfig/runtime boundary.

Do not automatically retry probe, unbind/rebind, reload modules, manually write PMIC registers, run a register restore script, or continue to G3 after a failed/partial probe.

## D. Forbidden transitions and exit constraints

Forbidden during the G2-PROBE session:
- `poweroff`, `halt`, `reboot`, `shutdown`, kernel restart, suspend, hibernate;
- exiting PID 1's interactive shell as an assumed safe stop;
- triggering the physical power key;
- any regulator operation or manual PMIC write/read outside the separately approved read-only observation list.

Reason: `rk8xx_i2c_driver.shutdown` invokes `rk8xx_shutdown()` unconditionally for a bound RK809; this writes `RK817_SYS_CFG(3)`. Suspend/resume callbacks also write that register. The candidate must therefore not use a normal kernel shutdown path as its cleanup mechanism.

The future stop method must be an explicitly reviewed external power-removal procedure after evidence capture. Source review alone cannot prove the effect of that power removal on every PMIC register or retained state. Following an abnormal stop, PMIC state is **UNKNOWN** until independently assessed. Do not run a second probe until that assessment is complete.

This is not blanket advice to abruptly remove power from a normally operating system. The proposed candidate is a RAM-only diagnostic environment with persistent filesystems intentionally left unmounted, but PMIC hardware state remains a separate concern.

## E. Minimum observations to capture

Before candidate boot (without accessing PMIC beyond already authorized read-only checks):
- candidate and target-media identity;
- complete SHA256 manifest;
- boot chain and U-Boot environment used;
- power source and serial console readiness.

During boot:
- complete UART log from U-Boot handoff;
- I2C controller probe result;
- RK809 MFD probe result and any failure point;
- RTC and PWRKEY child bind status;
- IRQ counts/status snapshots only through approved, non-destructive interfaces;
- regulator provider absence;
- GMAC1/MDIO/PHY and USB NIC absence;
- mount table and persistent-media activity status.

After capture and before external stop:
- final UART log and timestamp;
- final process and mount state;
- explicit record of whether probe completed or failed partway.

After external stop:
- record power-removal method and observed board behavior;
- mark PMIC state UNKNOWN; no automatic second probe.

## F. Gate result

| Item | Result |
|---|---|
| Software side-effect inventory | STATICALLY REVIEWED |
| RTC/PWRKEY probe behavior | STATICALLY REVIEWED |
| Regulator exclusion | STATIC CONFIGURATION ASSERTION; runtime still must verify provider absence |
| GMAC/MDIO/PHY isolation | STATIC DTB/Kconfig ASSERTIONS; runtime still must verify no bind |
| External stop/recovery method | NOT VALIDATED |
| G2 build artifact | NOT YET BUILT IN THIS REVIEW |
| G2 PREPARE-ONLY package | NOT YET BUILT IN THIS REVIEW |
| Hardware probe authorization | NOT GRANTED |

**Decision: remain HOLD.** After this checklist is accepted, run only the independent build-only workflow and then the independent PREPARE-ONLY package workflow. Their success will create a frozen candidate for a separate authorization request; it will not authorize TF writing or booting.
