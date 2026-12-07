# Panther X2 Project A：N8-8 MAC—PHY TX 路径软件差异审查

- 建立日期：2026-12-07
- 阶段：N8-8
- 状态：**READY / NOT STARTED**
- 前置阶段：[N8-7 结项报告](PANTHER-X2-PROJECT-A-N8-7-CLOSEOUT-20261207.md)
- 研究对象：Panther X2 / RK3566 / RTL8211F / STMMAC-DWMAC4
- 目标：解释为什么同一板级硬件在 6.1.65 / 6.1.116 黄金基线下可正常通信，而 6.18.63 的单帧 TX 已完成 Linux/DMA/descriptor/GMAC 内部状态推进，却未被 iMac 抓包捕获。

## 1. 阶段目标与边界

N8-8 只研究软件栈、源码来源、补丁、配置与设备树差异，优先判断是否存在能解释 N8-7 观测结果的版本回归。研究不预设 RTL8211F 驱动就是根因，也不把 Armbian 当作网卡驱动作者。

**默认仅做静态研究：**
- 固定版本源码比较、git history/blame、补丁差异、构建 workflow/manifest、最终 .config、DTS/DTB 差异；
- 复用 N8-7/N8-6/N8-5/N8-3 已有日志、trace、报告和构建工件；
- 必要时使用离线静态脚本或源码级测试，但不触碰 Panther 设备。

**不在本阶段默认执行：**
- 新硬件测试、新测试帧、PHY PCS/MAC loopback；
- BMCR/MDIO/vendor register、GRF/CRU/PMUCRU/PMIC/IO-domain 写入；
- EEE、速率、双工、时钟、pinctrl、reset 或链路状态变更；
- 示波器、逻辑分析仪、RGMII/MDI 波形或电气测量；
- 写卡、重启、部署、安装软件或修改现有网络服务；
- 未经单独批准的新内核构建或设备运行验证。

## 2. N8-7 提供的固定故障观测边界

N8-7 已完成唯一 1514-byte N87M one-shot：
- sendto 接受完整帧；
- STMMAC G1 命中 marker；
- DMA mapping 成功；
- descriptor OWN handoff 与 q0 Tail pointer 写入/readback 匹配；
- GMAC_DEBUG TPESTS/TFCSTS 在 G4 采样中进入 WAIT/XFER；
- descriptor OWN 清零，dma_rmb 后完成记录，驱动 reclaim；
- trace 32/32，无 overrun/drop；
- iMac en0 同步抓包未捕获目标帧。

因此 N8-8 的软件审查重点是：从 MAC 内部 TX engine 已活动的边界，追查到 RGMII/PHY 发送配置与驱动状态管理中是否存在 6.18 独有差异。GMAC_DEBUG 活动不是 RGMII 电气输出证明，iMac 未捕获也不能单独定位 PHY、交换机或线缆。

完整证据、寄存器值、artifact checksum 与 CI run 见 N8-7 结项报告；不重复执行 N8-7。

## 3. 三条源码审查主线

### N8-8A：Realtek RTL8211F / phylib / phylink（第一优先级）

固定比较：
- 6.18.63：ophub/linux-6.18.y，commit aee4e352a15d636cbc484f56819c6e59474dfd9f；
- 6.1.65：unifreq/linux-6.1.y，commit 4428b96f34a16e9a0beeed1dcb0ae3d4326145fc；
- 6.1.116：黄金基线的实际构建源码 commit、patch stack 尚需从仓库构建记录固定，不得用近似 tag 替代。

重点文件/调用路径：
- drivers/net/phy/realtek/realtek_main.c（6.18）与 drivers/net/phy/realtek.c（旧 6.1 树）；
- RTL8211F PHY ID、probe/config_init、ALDPS、RGMII delay、EEE、LED/clock output、suspend/resume；
- phylib state machine、genphy_read_status、link-down/up、软复位与 autoneg；
- phylink MAC/PHY interface 配置与 Rockchip glue 的协作；
- PHY driver callback、延时/寄存器页操作、错误处理和恢复路径。

已知初始差异（待重新固定源码逐项核对，不等于根因）：
- 6.18 RTL8211F config_init 包含 ALDPS、RGMII delay、clock output、LED 和 PHY EEE 配置等分步 helper；
- 6.1 旧版 config_init 以 page/register 方式设置 ALDPS/RGMII delay，并调用 genphy_soft_reset；
- 6.18 对普通 RTL8211F 的 resume 会重新配置 RGMII delay；相关新代码必须检查具体 PHY variant 与调用条件；
- 6.18 显式 PHY-mode EEE 配置与 6.1 旧实现存在差异。
每项差异都必须追踪来源 commit、适用 PHY ID/variant、实际调用条件及是否可能影响 TX。不得仅凭函数存在差异推断因果。

### N8-8B：Synopsys STMMAC / DWMAC4 / GMAC TX 路径

固定比较 Panther Synopsys ID 0x51 对应的实际 ops/platform path，覆盖：
- stmmac_xmit、DMA mapping、descriptor OWN、tail pointer、writeback/completion；
- dwmac4_dma_ops、dwmac4_core_ops、GMAC TX enable 与 TX protocol engine；
- MTL active queue、TX FIFO allocation、Store-and-Forward、TX pause/flow-control；
- GMAC_DEBUG、TPESTS/TFCSTS、MTL TX DEBUG 状态定义及统计；
- EEE/LPI 进入/退出与 TX wakeup；
- DMA interrupt/status、runtime PM、clock enable/disable 和错误处理。

N8-7 已证明本次帧的 mapping、OWN、Tail、completion/reclaim 与 GMAC 内部 TX engine WAIT/XFER；不得把这些已验证步骤列为需要重跑的测试。比较重点是 6.18 与黄金版本是否存在能影响 doorbell 后 TX engine 到 GMII 的软件差异。

### N8-8C：Rockchip RK3566 glue / DTS / 时钟 / pinctrl 集成

固定比较：
- stmmac platform glue（dwmac-rk 等）、SoC match data、Synopsys ID 0x51 ops 选择；
- Panther DTS 中 GMAC/MDIO/PHY 节点、phy-mode、clock inputs/outputs、TX/RX delay、reset GPIO/时序；
- CRU/PMUCRU clock parent/rate/enable 路径及错误处理；
- GRF/PMUGRF interface mode、pinctrl group、IO-domain 供电声明；
- 6.1.65、6.1.116 与 6.18.63 的设备树编译输入、overlay、DTB hash 和启动时实际加载身份。

N8-6 已完成的运行时 DT/pinctrl/clock/IO-domain 只读核查不得重复。N8-8 对这些内容只比较源码、DTS 和构建输入，明确区分 DTS 声明、driver call、运行时读数与真实电气状态。

## 4. Armbian 构建与驱动来源归因（贯穿 A/B/C）

Armbian 是构建与发行集成框架，不应预设它从零编写了 Panther 网卡驱动，也不应预设它只是原样安装厂商驱动。需要逐版本重建：
1. kernel source repository、branch/tag、commit；
2. board/family config 选择的 kernel source/branch/patch directory；
3. Armbian framework patches、Rockchip BSP patches、用户/社区 patches 的应用顺序；
4. kernel .config、DTS/DTB 来源与编译目标；
5. U-Boot、rootfs 和最终镜像的集成身份；
6. 实际运行镜像与构建 manifest、Image、DTB、模块版本的一致性。

每个驱动代码片段必须标注其来源：Linux upstream、Rockchip vendor/BSP、Realtek PHY driver、Armbian framework patch、Panther board/community patch 或本项目 patch。若来源无法确认，标记 unknown，不猜测。

## 5. 比较矩阵与证据等级

建立逐文件/逐函数矩阵，至少包含：

| 字段 | 要求 |
|---|---|
| 版本/运行镜像 | 6.1.65、6.1.116、6.18.63，记录实机身份 |
| 源码 repo/commit | 完整 SHA，不只写版本号 |
| patch stack | patch 文件、顺序、SHA-256 |
| kernel config | 原始 .config 与 SHA-256 |
| DTS/DTB | 源 DTS、编译器/目标、DTB SHA-256 |
| 差异位置 | 文件、函数、commit、代码段 |
| 差异来源 | upstream/vendor/Armbian/Panther/community |
| 触发条件 | PHY ID、interface mode、ops、feature bits、调用条件 |
| N8-7 关联 | 是否能解释 G1–G4 正向证据和 iMac 未捕获 |
| 证据状态 | 已验证 / 源码确认 / 构建输入确认 / 推断 / 未知 |

根因候选分级：
- A：差异明确存在，实际运行构建包含该差异，执行条件已满足，且能解释 N8-7 证据；
- B：差异明确且机制合理，但构建身份或实际调用条件尚缺证据；
- C：存在代码差异，但未命中本机路径或无法解释观测；
- D：无实质差异或已由现有证据降级。

禁止仅凭“6.18 与 6.1 文件不同”判定根因。

## 6. 执行顺序

1. **N8-8-0：构建身份冻结。** 先固定 6.1.65、6.1.116、6.18.63 实际运行镜像的源码 commit、补丁、config、DTS/DTB、Actions/manifest。身份不全的版本先列缺口，不补猜。
2. **N8-8A：RTL8211F/phylib/phylink。** 从精确 commit 追踪差异和历史来源，建立函数级矩阵。
3. **N8-8B：STMMAC/DWMAC4。** 只审查 N8-7 正向证据之后的 TX 状态推进与各版本软件路径差异。
4. **N8-8C：Rockchip glue/DTS/clock/pinctrl。** 复用 N8-6 结论，只做版本输入与代码差分。
5. **N8-8D：Armbian patch/build provenance。** 逐个 patch 映射到上游文件与最终构建，不把框架集成误认为驱动作者。
6. **N8-8E：统一差异矩阵与根因排序。** 对每个候选说明证据链、实际命中条件和反证。
7. **N8-8F：结论与下一步建议。** 输出最小、可证伪的软件验证建议；若现有证据不足以继续，明确停止边界，不为完成阶段而新增设备测试。

## 7. 本阶段明确不重复的工作

- 不重跑 N7/N8-2/N8-3/N8-5/N8-6/N8-7。
- 不重复 N8-7 G1–G4 trace、N87M one-shot、iMac capture。
- 不重复 N8-6 DT/pinctrl/CRU/PMUCRU/IO-domain 运行时审计。
- 不重新做 PHY PCS loopback，不写 MDIO/PHY/GRF/CRU/PMIC 寄存器。
- 不重新构建或打包 N8-7 Etcher 镜像。
- 不同时启动多个重复 workflow；每个必要 CI 任务先检查是否已有可复用成功工件。

## 8. 结项交付

N8-8 最终交付：
1. 三个内核版本的精确构建身份清单；
2. RTL8211F/phylib/phylink 函数级差分报告；
3. STMMAC/DWMAC4 MAC TX→MTL→GMII 差分报告；
4. RK3566 glue/DTS/clock/pinctrl 差分报告；
5. Armbian patch stack 与驱动来源归因表；
6. 统一根因候选矩阵，清楚标注已验证/源码确认/推断/未知；
7. 软件修复或版本选择建议；如没有足够证据，明确结论与停止条件。

**当前状态：N8-8 READY / NOT STARTED。** 首项工作仅为回溯仓库并冻结三版本构建身份；不操作 Panther 设备。
