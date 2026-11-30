# G4-P1 regulator notifier and voltage-change path audit

Date: 2026-11-30

## Scope and fixed source

Read-only source audit against:
- `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- Panther X2 board DTS at the same commit.
- Existing G4-P1 runtime evidence in `PANTHER-X2-G4-P1-ELECTRICAL-EVIDENCE-GATE-REVIEW-20261129.md`, §§27–30.
- Existing G4-PR regulator observation dated 2026-11-27.

No device commands, boot, register access, regulator control, or hardware changes were performed.

## 1. Notifier callback behavior

In `drivers/soc/rockchip/io-domain.c`, `rockchip_iodomain_notify()` handles:
- `REGULATOR_EVENT_PRE_VOLTAGE_CHANGE`: chooses `max(old_uV, max_uV)`, so the SoC IO selector is moved to the higher voltage before the regulator changes.
- `REGULATOR_EVENT_VOLTAGE_CHANGE`: applies the new voltage after the regulator operation succeeds.
- `REGULATOR_EVENT_ABORT_VOLTAGE_CHANGE`: restores the old voltage selection after a failed regulator operation.
- Other events: returns `NOTIFY_OK` without selector action.

The intent is to keep the SoC IO domain at least as high as the external rail during an upward transition, and defer a downward selector change until after the external rail changes.

For PRE events, the generic callback returns `NOTIFY_BAD` if the voltage exceeds `MAX_VOLTAGE_3_3` or if its SoC-specific write callback reports an error. For post-change and abort events it returns `NOTIFY_OK` after calling the write callback; an over-limit voltage is logged but cannot veto a change that has already happened.

## 2. RK3568 error-propagation defect applies to all three events

The RK3568-specific `rk3568_iodomain_write()` performs one or two `regmap_write()` calls depending on the IO-domain index, discards every return value, and unconditionally returns 0 (except for an invalid index).

Consequences:
- During PRE, a failed MMIO-regmap write is reported to the generic notifier as success. The regulator core therefore cannot use this callback to veto the external voltage change on the basis of that failed selector write.
- During VOLTAGE_CHANGE, the callback cannot report the selector-write failure to the regulator core or consumer.
- During ABORT_VOLTAGE_CHANGE, it cannot establish that the old selector was restored.
- The generic notifier's error-handling design is present, but the RK3568 implementation defeats its write-error protection.

This is the same pre-existing RK3568 behavior found in both working golden baselines; it is not identified as a 6.18-only regression.

## 3. Which Panther IO-domain providers can change voltage?

The nine IO-domain supplies map to four unique RK809 providers. Their fixed-source ops and Panther DTS constraints are materially different:

| Provider | IO-domain indices | RK809 implementation / DTS constraint | Voltage-change assessment |
|---|---|---|---|
| `vcc3v3_pmu` / LDO_REG6 | 0, 1 | RK817 voltage ops; DTS min=max 3.3V | Software constraint is fixed at 3.3V |
| `vcc_3v3` / SWITCH_REG1 | 2, 6, 7, 8 | `rk817_switch_ops`: enable/disable/is_enabled only; no voltage-setting op | No ordinary regulator-framework voltage-setting path on this provider |
| `vcc_1v8` / DCDC_REG5 | 3, 5 | RK809 buck voltage ops; DTS min=max 1.8V | Software constraint is fixed at 1.8V |
| `vccio_sd` / LDO_REG5 | 4 | RK817 voltage ops; DTS min 1.8V, max 3.3V | Adjustable within the declared range; notifier-relevant |

The generic IO-domain driver registers one notifier for every successfully acquired supply entry. Thus a provider referenced by multiple IO domains has multiple notifier blocks attached to the same regulator event chain. In particular, SWITCH_REG1 has four IO-domain references and DCDC_REG5 has two. Those shared registrations do not themselves imply that a voltage change is possible; the provider ops and constraints above govern that.

## 4. The concrete possible runtime path is the TF VQMMC supply

The Panther DTS connects:
- `vccio3-supply = <&vccio_sd>` to IO-domain index 4 (VCCIO3).
- `&sdmmc0` `vqmmc-supply = <&vccio_sd>`.
- `&sdmmc0` is the TF-card host and is `status = "okay"` in the fixed DTS.
- `&sdmmc0` advertises `cap-sd-highspeed`, but does not declare any `sd-uhs-*` capability.
- The separate `&sdmmc1` SDIO/Wi-Fi host is outside the G4-P1 test scope and was disabled in that candidate.

The DesignWare MMC host's standard `dw_mci_switch_voltage()` path calls `mmc_regulator_set_vqmmc()` when a VQMMC regulator is present. The MMC regulator helper may call `regulator_set_voltage_triplet()` if the requested signal voltage differs from the current regulator voltage. The generic MMC core also initializes signal voltage to 3.3V. Thus the TF host is a real software consumer path for `vccio_sd`; it must not be dismissed merely because G4-P1 did not mount the TF filesystem.

The absence of UHS capability flags means the fixed DT does not advertise the normal SD UHS 1.8V switching modes. It does not, by itself, prove that no initial or other VQMMC voltage-setting call can occur. The G4-PR observation reported `vccio_sd` at 3.3V, but that was a different boot. The G4-P1 record only confirms the provider was resolved and enabled; it does not contain a same-boot `microvolts` reading or a regulator notifier trace.

Therefore:
- **Source-confirmed:** `vccio_sd` is adjustable in the declared range and is shared by VCCIO3 and the TF host's VQMMC.
- **Source-confirmed:** a VQMMC signal-voltage transition can reach regulator voltage-setting code and, if the voltage actually changes, the IO-domain notifier chain.
- **Not established:** that G4-P1 actually changed `vccio_sd` voltage or delivered any PRE/VOLTAGE_CHANGE/ABORT event.
- **Not established:** the actual VCCIO3 selector latch state before or after any such event.

## 5. Evidence status and implications

| Item | Status |
|---|---|
| Notifier event sequence and pre/post/abort intent | PASS-STATIC |
| RK3568 callback drops write errors for notifier-triggered writes too | DEFECT CONFIRMED |
| Provider capability/constraint classification | PASS-STATIC |
| TF host shares adjustable `vccio_sd` with VCCIO3 | PASS-STATIC |
| G4-P1 actual voltage-change event | NOT OBSERVED |
| Per-event selector transaction success/readback | NOT VERIFIED |
| Physical rail voltage during a transition | NOT VERIFIED |

The most relevant long-running risk is not an assumed spontaneous regulator change. It is the possibility of a legitimate TF VQMMC voltage request invoking the notifier path while the RK3568 callback cannot propagate selector-write errors. This deserves retention as a bounded software/electrical risk, not a reason to repeat the completed G4-P1 boot.

## 6. Gate decision / next work

- G4-P1 first boot, full mapping probe, regulator-provider resolution and MMC enumeration remain complete as recorded. Do not repeat them.
- Do not trigger a TF voltage switch, force a regulator change, unbind/rebind the IO-domain driver, or read/write GRF/PMIC registers to manufacture notifier evidence.
- Keep GMAC1, MDIO and PHY disabled; do not start TX/DHCP validation in this audit.
- No eMMC or persistent-media changes are authorized.
- The next useful host-side audit is to inspect the exact MMC host capability/voltage-switch implementation and existing G4-P1 boot log for evidence of a signal-voltage transition. If the captured log does not expose it, record it as unobserved rather than rerunning the hardware test.

## Source locations

- `drivers/soc/rockchip/io-domain.c`: `rk3568_iodomain_write()`, `rockchip_iodomain_notify()`, and probe-time notifier registration.
- `drivers/regulator/core.c`: PRE, ABORT and VOLTAGE_CHANGE notifier sequencing in regulator voltage-setting paths.
- `drivers/regulator/rk808-regulator.c`: `rk817_reg_ops`, `rk817_switch_ops`, RK809 DCDC_REG5 and LDO_REG5 descriptors.
- `drivers/mmc/host/dw_mmc.c`: `dw_mci_switch_voltage()`.
- `drivers/mmc/core/regulator.c`: `mmc_regulator_set_vqmmc()`.
- `drivers/mmc/core/core.c`: `mmc_set_signal_voltage()` and initial signal-voltage setup.
- `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`: RK809 regulator constraints, `vccio3-supply`, `sdhci`, `sdmmc0`, and `sdmmc1` supply/capability declarations.
