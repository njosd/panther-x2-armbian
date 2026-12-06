# 阶段性报告索引

测试/调查报告按 YYYY-MM/ 归档。长期有效的技术结论应回写对应主题文档；报告保留当时的环境、证据和结论。

## 2026-12
- [Project A N8-7：GMAC_DEBUG / MTL TX、EEE/LPI 与 RK3566 TX clock 源码差分（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#611-gmac_debug--mtl-tx-状态观测能力与-eee-tx-唤醒路径复核-2026-12-06)：确认 ethtool -S 仅在调用时采样 GMAC/MTL debug 状态且同时消费 RESET_ON_READ MMC；三版本 debug 语义一致。EEE/LPI 和 1Gbps clock path 未发现明确 6.18 回归，但发送瞬间运行态仍未知。
- [Project A N8-5 P2/P3 单帧 TX descriptor 与 MAC MMC 统计记录（2026-12-05，12-06 交叉核对）](2026-12/PANTHER-X2-PROJECT-A-N8-5-P2-BASELINE-AND-EXPANDED-P2-20261205.md)：归档单帧 DMA descriptor writeback/reclaim、TX Tail、MMC frame/octet 计数；12-06 对照 6.1.116 黄金统计及三版本 MMC 源码，确认 GB 计数只代表 good+bad，good-only 值未保留，广播分类/长度桶零值在黄金基线也存在，不能用来判定本帧 bad；发送后既有 GMAC Reg0 解码为 GMAC_CONFIG、TE=1/RE=1。
- [Project A 6.18.63 G5-A2 / 3E UART 启动日志（2026-12-05，脱敏归档）](../../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log)：完整用户提供启动会话（SPL/U-Boot、Linux kernel startup、3E BL-02 shell），用于与 6.1.116 黄金日志逐项对照；包含 GMAC ID/RGMII/delay/RFS/TSO probe 记录，未见 Enabling HW TC / RX Parser。
- [Project A N8-2-R：STMMAC TX callback 至 descriptor completion 边界审查（2026-12-03）](2026-12/PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md)：对照 6.1.65、6.1.116 与 6.18.63，确认 `NETDEV_TX_OK` 不能证明 DMA mapping/descriptor handoff；发现 DMA mapping failure（及条件性 EST max-SDU drop）可丢弃 skb 仍返回 `NETDEV_TX_OK`。DWMAC4 per-packet doorbell 是 tail-pointer 写入；N7 已有另一帧完整实机证据，N8-2 本帧仍缺逐帧 completion 记录。
- [Project A N8-2 MAC Loopback 单次测试可行性复核（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-N8-2-MAC-LOOPBACK-DESIGN-REVIEW-20261202.md)：对照固定 6.18.63 源码复核现有 STMMAC Loopback、自测试 carrier 门槛、dev_direct_xmit queue/carrier 条件、RX tap 和完整帧长度语义；发现 Panther 既有 Synopsys ID 0x51 映射到 dwmac510_ops；RXP 旧值恢复存在条件性并发风险，是否实际调用待 6.18.63 frpsel 证据确认。设计 HOLD；已完成启动/link 观察但未执行 N8-2 Loopback，不修改驱动、不构建。
- [Project A RTL8211F PHY PCS Internal Loopback 设计与单次验证计划（2026-12-03）](2026-12/PANTHER-X2-PROJECT-A-RTL8211F-PHY-PCS-LOOPBACK-PLAN-20261203.md)：归档 N8-2 单次实机 MAC loopback FAIL（rx_seen=0，-ETIMEDOUT）及边界；下一项改为 PHY BMCR bit 14 PCS loopback，需恢复 3E BL-1 后先只读确认 PHY 变体、phylib 入口与恢复路径，尚未执行。
- [Project A RGMII TX 物理观测可行性评估（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-RGMII-TX-PHYSICAL-OBSERVABILITY-ASSESSMENT-20261202.md)：复核既有 Panther X2 pinctrl 与板级资料，确认 SoC TX pad 映射，但专用原理图/netlist/testpoint 仍缺；物理测量准备 BLOCKED，不猜测测点。
- [Project A DWMAC4 GMAC_CONFIG.TE 写入点与生命周期审计（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md)：对照 6.18.63 与黄金 6.1.65/6.1.116 审查 TE 生命周期；补充并发盘点发现 DWMAC510 RXP 旧值恢复的条件性覆盖风险，Panther 实际 MAC HW version/ops 未确认，不提交补丁。
- [Project A DWMAC4 TE 只读接口审计（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md)：对照 6.18.63 与黄金 6.1.65/6.1.116，确认 ethtool get_regs 是整段 MAC + DMA dump、debugfs 仅暴露 descriptors_status/dma_cap，没有 TE 单项安全读取入口；因此 TE 继续保持橙色，不进行实机读取。

- [Project A TX 红橙绿状态图（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-TX-RED-AMBER-GREEN-STATUS-20261201.md)：综合 Project B P1–P4 已完成成果与 Project A N7 trace，标出绿色的软件/DMA descriptor 完成路径、橙色 MAC→RGMII→PHY 未验证边界，以及红色对端未观察到目标帧的端到端结果；明确 G6-A 前置证据 INCOMPLETE；2026-12-02 TE 接口审查已完成，未找到安全窄接口，TE 继续橙色未验证。

- [Project A G6-B N7 ABCD-TX 发送路径与外部观测归档（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md)：记录单次 64-byte 测试帧、sender 返回值、iMac 未捕获目标帧、369/369 trace 完整性、控制器 stop/capture 状态问题、清理结果及 MAC→PHY 未验证边界。原始 trace/pcap 保留在用户本机，不公开提交未脱敏原件。

- [Project A G6-B N7 MAC→PHY 边界源码审计（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md)：比较 DWMAC4 writeback 与 link-up/MAC enable 顺序；descriptor 完成状态无新版本回归，MAC_CONFIG.TE 运行态未读回；G6-A reset 证据状态为 INCOMPLETE。

## 2026-11

- [Panther X2 eMMC U-Boot 与 Vendor Storage 审计](2026-11/EMMC-UBOOT-VENDOR-STORAGE-AUDIT.md)：记录 eMMC BOOT/ROOTFS 只读检查、原始用户区 LBA 64/16384 与 Ophub U-Boot 二进制逐字节匹配、idbloader 内部 E25/RK3568 FDT 与旧 UART 的强指纹吻合、Vendor Storage LAN_MAC 条目结构及待验证的实际启动与 MAC 读取路径；MAC 和 UUID 已脱敏。
- [Panther X2 TF 启动故障调查](2026-11/TF-BOOT-FAILURE-INVESTIGATION.md)：汇总 6.12.81 实机 MMC 枚举后 EXT4/JBD2 I/O 错误的已知证据和未证明问题。
- [6.12.81 STMMAC 实验补丁 v2 静态审计](2026-11/61281-RTL8211F-DMA-WORKAROUND-PATCH-V2-REVIEW-20261118.md)：记录 PHYCR2 注入与 DMA 延时的代码位置、Panther X2 ethernet0 限定条件、接口核对结果及尚未完成的补丁应用/编译/实机验证。
