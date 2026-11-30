# Project A G5-A1 probe-only gate: execution boundary and remaining safety prerequisites

Date: 2026-11-30

## 1. User authorization and exact scope

The user explicitly authorized G5-A1 on 2026-11-30. This authorization is limited to one probe-only session:
- enable GMAC1 glue and STMMAC probe/bind;
- observe resource acquisition, clock/reset/pinctrl and PHY-supply behavior;
- observe `vcc_3v3` state and consumer count/`num_users` only if a supported read-only interface exposes it;
- verify eMMC remains present and operational.

Explicitly outside this authorization:
- no netdev interface open;
- no MDIO bus activation or RTL8211F driver attach (G5-A2 is separate);
- no PHY link negotiation;
- no DMA channel start, packet TX/RX, or ABCD sender;
- no eMMC/SN64G write, partition, format, install, or flash;
- no PMIC/GRF/PHY register writes from user commands, no regulator control operations, no unbind/rebind, no suspend, reboot, or poweroff during the observation session.

Physical test media remains SU08G only. The already completed G4-P1 run must not be repeated.

## 2. New source-level confirmation: MDIO can remain disabled while netdev probe proceeds

Fixed target source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.

The probe path is:
1. `__stmmac_dvr_probe()` calls `stmmac_mdio_register()`.
2. `stmmac_mdio_register()` calls `of_mdiobus_register(new_bus, mdio_node)`.
3. If the MDIO node is disabled, OF registration returns `-ENODEV`; STMMAC explicitly converts that result to success, logs `MDIO bus is disabled`, and continues.
4. STMMAC proceeds to PCS setup, `stmmac_phylink_setup()`, devlink setup and `register_netdev()`.
5. PHY link resolution is started through the netdev open/phylink start lifecycle, not merely by registering the netdev.

The DT parser's `stmmac_of_get_mdio()` locates the MDIO child by compatible regardless of its `status`. Therefore a disabled MDIO child remains discoverable as the platform's MDIO node, allowing STMMAC to distinguish “MDIO intentionally disabled” from the legacy no-MDIO-description case. If the MDIO node were simply removed and no `phy-handle` existed, the parser would classify the configuration as legacy MDIO and attempt a bus scan; with no PHY present that can fail probe with `-ENODEV`. Do not use that invalid shortcut.

### G5-A1 DTB boundary

- GMAC1 node: `status = "okay"`.
- Keep the existing PHY handle/reference so the DT parser does not enter legacy blind-scan mode.
- MDIO child node: `status = "disabled"`.
- RTL8211F PHY node: remains unavailable to MDIO enumeration because its parent MDIO node is disabled; no PHY driver bind.
- Preserve all other golden Panther GMAC properties and phandles; no clock/reset/pinctrl/PHY-supply substitutions.
- Do not enable the interface.

This is a source-supported design for probe/netdev registration without MDIO bus registration or PHY attach. The exact candidate DTB must still be built and mechanically diffed against the frozen G4-P1 DTB before hardware use.

## 3. G5-A1 does not open the MAC or start DMA

The fixed 6.18 call chain performs Rockchip glue powerup during platform probe and then enters STMMAC core probe. Netdev registration completes before any interface open. DMA engine initialization and TX ring start belong to the later open path.

Thus G5-A1 will exercise real glue-side side effects:
- clock bulk prepare/enable and the 5 ms glue clock settle;
- Rockchip GRF interface selection and RK3568 RGMII callback writes;
- `phy-supply` consumer `regulator_enable()`;
- Rockchip glue runtime-PM reference;
- STMMAC core probe and netdev registration.

It will not intentionally run `stmmac_init_dma_engine()`, open the interface, start phylink, negotiate link, or transmit packets.

## 4. Existing evidence reused

From the already completed G4-P1 runtime (do not repeat):
- Linux eMMC DF4032 enumerated and reached HS200.
- RK809 SWITCH_REG1 / `vcc_3v3` provider was present and reported enabled.
- IO-domain and all nine supply mappings were exercised in that boot.
- G4-P1 did not capture `vcc_3v3` consumer count/`num_users`.
- GMAC1/MDIO1/RTL8211F were disabled; no Ethernet TX occurred.

The G5-A1 session should record before/after values from supported read-only interfaces. If consumer count is not exposed, record `UNAVAILABLE`; do not use regulator debugfs internals, PMIC register reads, devmem or /dev/mem to manufacture it.

## 5. Mandatory failure-path safety before hardware execution

The fixed 6.18.63 driver has known failure-path issues documented in `PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md`:
- **A1:** `rk_gmac_exit()` obtains the netdev through `dev_get_drvdata()` and dereferences it. The STMMAC wrapper can call exit after an early core-probe failure before drvdata is installed. This can turn a recoverable probe failure into a null dereference.
- **A2:** Rockchip powerup/powerdown resource ownership and failure unwind are not represented by a complete idempotent state machine. The GRF writes may already have side effects on a failed write; regulator, PM and clocks must be released exactly according to successfully acquired ownership.
- **B:** RK3568 RGMII callback is void and ignores the return values of CON0/CON1 regmap writes. The 6.18 generic interface-selection write also precedes the RK3568 callback. A failed write can be silently accepted and leave a partially configured interface.
- **A3:** STMMAC core probe error labels do not consistently release the core's own PM usage reference/enable state. Keep core PM ownership separate from the Rockchip glue reference.

These are not proven causes of the historical TX failure. They are probe-stage safety and observability concerns. G5-A1 must not proceed on the unmodified stock failure paths if the test intends to safely tolerate a failed probe and preserve a clean stop boundary.

### Minimal implementation needed

Implement and review only the failure-safe subset required for G5-A1:
1. A1 bsp_priv-only, NULL-safe and idempotent glue exit; never depend on netdev drvdata during early failure.
2. A2 explicit ownership flags and reverse-order unwind for clocks, GRF transaction, PHY supply and glue PM reference; successful probe retains exactly the intended glue references. Do not change the normal successful powerup order.
3. B checked RK3568 GRF transaction covering interface selector plus CON0/CON1, with readback and safe failure handling; preserve the golden final field values and CON0-before-CON1 ordering.
4. A3 balanced STMMAC core PM reference cleanup on probe failure without releasing the Rockchip glue reference.

Do not implement unrelated MMSV/FPE, generic queue, RX, Wi-Fi/BT, or broad STMMAC rewrites. DMA reset timeout policy is a G6-A observation/STOP gate, not a G5-A1 prerequisite patch.

## 6. One-session G5-A1 observation and STOP rules

Before probe, capture:
- boot identity, kernel commit/config identity and exact Image/DTB/initramfs hashes;
- eMMC host/card presence and current block device identity;
- `vcc_3v3` state/status and supported consumer count, if exposed;
- relevant regulator state and existing provider errors;
- current clock summary and platform-device/driver binding baseline;
- kernel log tail and current deferred-probe state.

After probe, capture the same read-only state plus:
- GMAC1 platform device driver symlink/bind state;
- netdev registration (`/sys/class/net`, but do not bring interface up);
- Rockchip glue probe/powerup logs and resource acquisition failures;
- MDIO bus absence and RTL8211F unbound state;
- eMMC still enumerated and readable through the already existing read-only identity/status paths;
- `vcc_3v3` still enabled and no provider error/disable transition.

Immediate STOP: any eMMC disappearance/error or state degradation; `vcc_3v3` unexpected disable/error or unexplained state transition; clock/reset/pinctrl/regmap/regulator error; probe failure; kernel warning/oops/panic; unexpected MDIO/PHY activation; netdev unexpectedly UP; any persistent storage instability. Do not attempt in-session unbind/rebind or power cycling as rollback.

A successful G5-A1 result means only glue probe and netdev registration. It does not prove MDIO, link, DMA, or TX.

## 7. Remaining progression

- G5-A1: authorized, but hardware execution remains **HOLD pending** minimal failure-safe A1/A2/B/A3 implementation, exact DTB construction/diff and frozen artifact review.
- G5-A2: separate authorization; MDIO bus and RTL8211F ID/driver attach only.
- G6-A: separate gate; interface open and DMA init. Record DMA software reset completion; timeout is STOP even if 6.18 emits only a warning and continues.
- G6-B: one 64-byte 0x88B5 ABCD frame, same run_id/sequence/hash through the trace.
- G7: independent peer capture; only the exact expected frame received by the peer is TX PASS.

No broad static TX audit is required before G5-A1 once the listed gate prerequisites are satisfied.

## 8. Status of this report

Read-only source and repository review only. No patch implementation, build, artifact creation, TF write, reboot, hardware probe, interface open, MDIO operation, DMA start or packet transmission occurred.
