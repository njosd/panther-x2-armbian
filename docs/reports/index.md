# 阶段性报告索引

测试/调查报告按 YYYY-MM/ 归档。长期有效的技术结论应回写对应主题文档；报告保留当时的环境、证据和结论。

## 2026-12
- [Project A RGMII TX 物理观测可行性评估（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-RGMII-TX-PHYSICAL-OBSERVABILITY-ASSESSMENT-20261202.md)：复核既有 Panther X2 pinctrl 与板级资料，确认 SoC TX pad 映射，但专用原理图/netlist/testpoint 仍缺；物理测量准备 BLOCKED，不猜测测点。
- [Project A DWMAC4 GMAC_CONFIG.TE 写入点与生命周期审计（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md)：对照 6.18.63 与黄金 6.1.65/6.1.116，核对 core-init、TX DMA start/stop、MAC enable/disable、link-up speed/duplex 与 Rockchip glue；未发现 6.18 独有的 TE 清零/覆盖路径，不打补丁，转向评估 RGMII TXC/TXD/TX_CTL 直接观测。
- [Project A DWMAC4 TE 只读接口审计（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md)：对照 6.18.63 与黄金 6.1.65/6.1.116，确认 ethtool get_regs 是整段 MAC + DMA dump、debugfs 仅暴露 descriptors_status/dma_cap，没有 TE 单项安全读取入口；因此 TE 继续保持橙色，不进行实机读取。

- [Project A TX 红橙绿状态图（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-TX-RED-AMBER-GREEN-STATUS-20261201.md)：综合 Project B P1–P4 已完成成果与 Project A N7 trace，标出绿色的软件/DMA descriptor 完成路径、橙色 MAC→RGMII→PHY 未验证边界，以及红色对端未观察到目标帧的端到端结果；明确 G6-A 前置证据 INCOMPLETE；2026-12-02 TE 接口审查已完成，未找到安全窄接口，TE 继续橙色未验证。

- [Project A G6-B N7 ABCD-TX 发送路径与外部观测归档（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md)：记录单次 64-byte 测试帧、sender 返回值、iMac 未捕获目标帧、369/369 trace 完整性、控制器 stop/capture 状态问题、清理结果及 MAC→PHY 未验证边界。原始 trace/pcap 保留在用户本机，不公开提交未脱敏原件。

- [Project A G6-B N7 MAC→PHY 边界源码审计（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md)：比较 DWMAC4 writeback 与 link-up/MAC enable 顺序；descriptor 完成状态无新版本回归，MAC_CONFIG.TE 运行态未读回；G6-A reset 证据状态为 INCOMPLETE。

## 2026-11

- [Panther X2 eMMC U-Boot 与 Vendor Storage 审计](2026-11/EMMC-UBOOT-VENDOR-STORAGE-AUDIT.md)：记录 eMMC BOOT/ROOTFS 只读检查、原始用户区 LBA 64/16384 与 Ophub U-Boot 二进制逐字节匹配、idbloader 内部 E25/RK3568 FDT 与旧 UART 的强指纹吻合、Vendor Storage LAN_MAC 条目结构及待验证的实际启动与 MAC 读取路径；MAC 和 UUID 已脱敏。
- [Panther X2 TF 启动故障调查](2026-11/TF-BOOT-FAILURE-INVESTIGATION.md)：汇总 6.12.81 实机 MMC 枚举后 EXT4/JBD2 I/O 错误的已知证据和未证明问题。
- [6.12.81 STMMAC 实验补丁 v2 静态审计](2026-11/61281-RTL8211F-DMA-WORKAROUND-PATCH-V2-REVIEW-20261118.md)：记录 PHYCR2 注入与 DMA 延时的代码位置、Panther X2 ethernet0 限定条件、接口核对结果及尚未完成的补丁应用/编译/实机验证。
