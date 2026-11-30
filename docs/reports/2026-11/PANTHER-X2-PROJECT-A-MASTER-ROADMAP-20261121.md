undefined

### 2026-11-30 G5-A1 runtime validation closed — PASS

The candidate-aware SU08G image booted Panther X2 into the RAM-only observation shell. Runtime DT confirms GMAC1 `okay`, MDIO `disabled`; `fe010000.ethernet` is bound to `rk_gmac-dwmac`; `eth0` is registered and remains DOWN (flags `0x1002`). Probe logs identify the MAC/DWMAC4/5 hardware and DMA capabilities. The G4-P1 IO-domain child is bound to `rockchip-iodomain`; eMMC (`mmcblk0`) and SU08G TF (`mmcblk1`) enumerate, with no persistent filesystem mounted by `/init`.

**G5-A1 probe-only gate: PASS.** This does not validate MDIO/PHY, carrier/link, DMA engine operation, packet TX/RX, DHCP or physical Ethernet delivery. G5-A2 is the next separate stage: enable MDIO + RTL8211F only, keep `eth0` DOWN, and preserve the no-traffic boundary. Require a separately audited candidate artifact and stop-condition review before hardware execution. SN64G and eMMC remain excluded from all writes.
