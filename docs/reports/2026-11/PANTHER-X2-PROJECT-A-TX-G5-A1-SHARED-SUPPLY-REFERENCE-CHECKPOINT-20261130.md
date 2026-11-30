# Project A TX-focused checkpoint: shared vcc_3v3 regulator reference semantics

Date: 2026-11-30

## Purpose and scope

This is a narrowly scoped, read-only checkpoint for the next Ethernet TX gate (G5-A1). It revisits only the shared RK809 SWITCH_REG1 / `vcc_3v3` provider because both the Linux eMMC host and GMAC PHY supply reference it. It does not reopen the archived Project B GMAC investigation, repeat G4-P1, or expand regulator/notifier research.

Fixed Linux source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`.

## 1. Existing G4-P1 runtime evidence

The already completed G4-P1 boot established:
- Linux eMMC card `DF4032` enumerated and reached HS200 in the same boot as the full IO-domain mapping.
- RK809 provider `vcc_3v3` (SWITCH_REG1) resolved and reported `state=enabled`.
- The G4-P1 record did not capture `vcc_3v3` consumer `num_users` / enable reference count.
- GMAC1, MDIO1 and RTL8211F remained disabled; no Ethernet TX was attempted.

This is existing evidence; no repeat boot or device command is proposed.

## 2. The two consumers and their framework paths

Board DTS:
- eMMC `&sdhci`: `vmmc-supply = <&vcc_3v3>`.
- GMAC1: `phy-supply = <&vcc_3v3>`.

Fixed-source eMMC host path:
- `dw_mci_set_ios()` handles `MMC_POWER_UP` by calling `mmc_regulator_set_ocr(..., vmmc, ios->vdd)`.
- The helper sets the supported voltage and enables the VMMC regulator; the host remains powered while the card is active.
- `MMC_POWER_OFF` calls the same helper with OCR zero and disables the VMMC reference.
- The observed eMMC HS200 state is consistent with an active eMMC host/card session, but the G4-P1 observation did not directly record regulator consumer reference counts.

Fixed-source GMAC path:
- `rk_phy_powerup()` calls `regulator_enable(bsp_priv->regulator)`.
- `rk_phy_powerdown()` calls `regulator_disable()`.
- Thus GMAC power-up/down acquires/releases a distinct consumer reference to the same provider used by eMMC.

## 3. Regulator-core sharing semantics

In the fixed 6.18.63 regulator core:
- Each consumer has its own `enable_count`; the provider tracks aggregate `use_count`.
- When a provider already has `use_count > 0`, enabling another consumer increments the new consumer's reference and aggregate count without calling the provider's physical `.enable` operation again.
- Disabling a consumer does not physically disable the provider while another consumer reference remains. The provider `.disable` path is considered only when the disabling consumer is the last aggregate user and the regulator is not constrained always-on.

This means shared-provider use is not inherently unsafe. If the eMMC VMMC reference remains held while GMAC acquires/releases its PHY-supply reference, ordinary regulator-core reference counting should prevent GMAC powerdown from disabling SWITCH_REG1 underneath eMMC.

## 4. What this does and does not resolve

**Resolved statically:**
- eMMC and GMAC reference the same regulator provider.
- The two drivers use normal regulator consumer enable/disable APIs.
- The regulator core has aggregate reference-count semantics that preserve a provider while another consumer remains enabled.
- G4-P1 confirms the eMMC was operational while `vcc_3v3` reported enabled.

**Still not observed:**
- The exact eMMC consumer `enable_count` and provider aggregate `use_count` during G4-P1.
- Whether any later eMMC power-off/suspend path releases its VMMC reference before or during a future GMAC lifecycle event.
- The physical SWITCH_REG1 output waveform/board load. No physical measurement is proposed as a default prerequisite.

Therefore this audit narrows the shared-supply concern but does not claim it is fully closed. The remaining question is consumer lifetime/order, not whether the regulator framework supports sharing.

## 5. TX gate implications

- Keep the next hardware objective focused on **G5-A1: GMAC glue probe / netdev registration only**. No interface open, PHY link negotiation, or packet transmission in that gate.
- Before any G5-A1 authorization, its one-session passive observation should capture the existing `vcc_3v3` state and consumer `num_users` (if exposed) immediately before and after the probe, together with the eMMC host/card state. Do not add regulator control operations.
- The stop condition is any unexpected eMMC state loss, provider disable/enable transition, regulator error, or storage instability. Do not proceed to G5-A2 in the same session.
- If the count is not exposed, record it as unavailable; do not use debugfs internals or direct PMIC/GRF access to manufacture a count.
- G5-A1 remains separately gated by the existing GMAC source/config/DTB, clock/reset/pinctrl, PHY reset and observability/rollback checklist. This checkpoint alone is not hardware authorization.
- Once G5-A1 passes, the planned sequence remains G5-A2 MDIO/RTL8211F attach, G6-A interface open/DMA init, G6-B one-frame ABCD TX, and G7 independent peer-pcap E6 acceptance. The first success criterion remains the peer receiving the exact expected frame.

## 6. Explicit scope exclusions

- Do not repeat G4-P1 boot, nine-supply resolution, or eMMC enumeration.
- Do not continue general IO-domain notifier or selector-register auditing for its own sake.
- Do not reopen archived Project B GMAC TX investigation or rerun its historical tests.
- Do not enable GMAC/MDIO/PHY, open the interface, send packets, modify kernel/DTB, write TF/eMMC, or access hardware without separate explicit authorization.

## Sources

- `docs/reports/2026-11/PANTHER-X2-G4-P1-ELECTRICAL-EVIDENCE-GATE-REVIEW-20261129.md`, §§27–30.
- `docs/reports/2026-11/PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md`, §§7, 22–24.
- Fixed source: `drivers/regulator/core.c`, `drivers/regulator/rk808-regulator.c`, `drivers/mmc/host/dw_mmc.c`, `drivers/mmc/core/regulator.c`, `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c`, Panther X2 DTS.
