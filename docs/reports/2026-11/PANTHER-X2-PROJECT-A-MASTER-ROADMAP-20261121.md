undefined

### 2026-11-30 MAC internal-loopback feasibility review

A read-only audit of fixed Linux 6.18.63 source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f` confirms DWMAC4/5 has a MAC loopback control bit (`GMAC_CONFIG.LM`, bit 12) and a dedicated STMMAC packet-loopback selftest. The packet test uses `dev_direct_xmit()` and exercises the TX/RX path, but the stock ethtool selftest runner requires OFFLINE mode **and valid carrier**, then runs the entire selftest array rather than only MAC Loopback. Opening the interface also initializes/starts DMA and attempts PHY attachment. The current G5-A1 state has MDIO disabled and `eth0` DOWN, so this is not currently an admissible test; do not run `ethtool -t`, open the interface or start DMA at this stage.

G5-A1 remains probe-only PASS. Preserve a later isolated MAC loopback data-path test as a candidate after G5-A2 establishes PHY/link. Before execution, design a narrow single-test mechanism (not the broad stock selftest suite), audit its interface/DMA/clock/PHY side effects and restoration path, and obtain explicit runtime authorization. `CONFIG_STMMAC_SELFTESTS` defaults to n and is not set in the G5-A1 config fragment; final built `.config` state remains NOT VERIFIED. No code/config/hardware changes were made by this source audit.
