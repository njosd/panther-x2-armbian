# Panther X2 Project A：N8-7 软件侧 MAC→PHY 边界诊断计划

- 日期：2026-12-05
- 阶段：N8-7
- 类型：软件侧诊断与黄金基线差分
- 执行边界：**不进行任何硬件测试或物理测量**
- 当前状态：计划归纳完成；等待用户上传 N8-3 详细测试报告后，按证据调整优先级

## 1. 阶段决策与边界

用户明确决定：6.1.65 / 6.1.116 黄金基线已证明 Panther X2 板级硬件具备正常工作的能力，因此本项目后续不再安排硬件测试。N8-7 只做软件侧分析、软件可见状态核对和必要的源码/配置差分；不以物理测量作为验收前置条件。

本阶段不做：
- 示波器、逻辑分析仪、探头、PCB 测点、RGMII/MDI 波形或电压测量；
- 任何拆机、接线、焊接、飞线或外部硬件仪器接入；
- PHY reset、BMCR/MDIO 写入、loopback 再执行、EEE/速率/双工切换；
- GRF/CRU/PMUGRF/IO-domain/PMIC 的寄存器写入、devmem、regmap 写操作；
- 新发送测试帧、重跑 N7/N8-2/N8-3/N8-5，或重复已经完成的 DMA/descriptor/tail-pointer 探针；
- 未经单独授权的构建、写卡、重启、部署或系统配置变更。

N8-3 的结论目前按用户提供的摘要登记为 **FAIL**；完整日志、具体失败阶段、BMCR 前后状态和恢复记录尚待用户上传。不得在报告到达前猜测失败原因，也不得把 FAIL 自动解释为 RGMII 电气故障。

## 2. 已有证据与排重规则

### 2.1 已有实机证据

- N7：6.18.63 单帧完整观察到 skb、DMA mapping、descriptor OWN handoff、tail pointer、writeback、reclaim；证明该帧通过软件/DWMAC4 descriptor completion 路径，不证明物理出线。
- N8-5 P2/P3：目标单帧完成 DMA 地址/长度、Tail MMIO 写入与回读、descriptor OWN 清零、无 error summary、驱动 reclaim；不重复。
- N8-6：GMAC/RTL8211F 运行时 DT、pinctrl 六组、CRU/PMUCRU 时钟引用、IO-domain DT 与 driver binding/supplier links 已核查；不重复读取已完成项目。
- N8-2 MAC internal loopback：FAIL，`rx_seen=0`、`-ETIMEDOUT`；不重跑。
- N8-3 RTL8211F PCS loopback：用户报告 FAIL；完整报告待归档，不重跑。

### 2.2 黄金基线决策

以 6.1.65、6.1.116 的同板正常运行记录和已完成源码差分为基准，接受用户决策：板级硬件不作为 N8-7 的待测对象。后续重点放在 6.18.63 软件路径、PHY driver/phylib 行为、状态管理、配置差异和测试观测路径。黄金基线只能支持其记录过的硬件/软件组合与条件，不把未记录的运行态细节虚构成已测；但不因此重新开启硬件测试。

## 3. N8-7 软件工作包

### N8-7A：N8-3 FAIL 报告归档与失败点重建

**输入：** 用户随后上传的 N8-3 完整报告。

提取并对齐：
- 实际测试内核、DTB、PHY ID/型号、MDIO 地址、driver；
- loopback 由何种 phylib API / driver callback / ethtool selftest 触发；
- 测试前 BMCR/BMSR、speed/duplex/autoneg/carrier；
- loopback 设置是否成功、设置后的软件可见状态；
- TX 发送入口是否执行、是否出现 TX mapping/drop/descriptor/tail/writeback/reclaim；
- RX DMA/IRQ/NAPI/packet handler 是否观察到目标帧；
- timeout、错误码、测试后 BMCR 和链路恢复情况。

产出逐阶段时间线和失败点分类。缺失字段明确标记 unknown，不补猜。

### N8-7B：RTL8211F phylib / PHY driver 黄金源码差分

只做源码审查，不执行 loopback：
- 对照 6.18.63 与 6.1.65、6.1.116 的 RTL8211F driver、phylib loopback API 和 ethtool selftest 调用路径；
- 检查 PHY driver 是否实现 `.set_loopback`，调用链是否真正到达该 callback；
- 检查 BMCR loopback bit 的设置/清除、autoneg 与 speed/duplex 状态处理；
- 检查 PHY state machine、link-down/up 处理、软复位或重新协商是否可能改变测试窗口；
- 检查失败/timeout/cleanup 分支是否保证 loopback 清除及状态恢复；
- 区分上游通用 phylib 行为、Realtek vendor driver 行为和 Panther DTS/平台 glue 行为。

### N8-7C：N8-3 运行日志的软件路径关联

仅使用 N8-3 已保存的日志/trace，不新增帧：
- 将 N8-3 测试帧（若报告中有唯一标记）与 N8-5 已有 TX 探针字段对齐；
- 检查是否存在 DMA mapping failure、skb drop、queue stop、descriptor handoff、tail pointer、writeback/reclaim 的已有记录；
- 对照 RX DMA、IRQ/NAPI、packet handler 的已有记录；
- 若 N8-3 没有逐帧证据，明确记录为“观测缺口”，不通过重跑补齐。

### N8-7D：只读 PHY 状态与 MDIO 软件可见性审查

优先复用已有输出，不重复采集已有 PHY ID、driver、1000/full、carrier、EEE 状态。若 N8-3 报告显示某个状态缺失，再评估是否有安全、只读、受支持的 sysfs/ethtool/phylib 读取接口。

可研究的只读字段：
- PHY ID、BMCR、BMSR（注意 BMSR latch-low 语义）；
- autoneg advertisement / link partner ability；
- 1000BASE-T control/status；
- RTL8211F 已由精确数据手册和当前 driver 源码确认语义的 vendor status；
- MDIO read 错误、超时和读值稳定性。

约束：不得为访问扩展页而写 page selector；不得写 BMCR、PHYCR、EEE、reset 或任何 vendor register。若没有不改变 PHY 状态的受支持读取方法，该字段标记 unavailable，不绕过驱动直接访问硬件。

### N8-7E：MAC link-up / TX enable / clock 配置的软件调用链审查

复用 G0.4、N8-4 和 TE 生命周期报告，不重做寄存器定义：
- 检查 6.18.63 `stmmac_mac_link_up()` 到 Rockchip glue、clock set-rate、MAC enable 的调用和错误处理；
- 与 6.1.65/6.1.116 对照返回值处理、执行顺序和条件分支；
- 复核 Panther Synopsys ID 0x51 对应 `dwmac510_ops` 的已知分支；
- RXP writer 仅在已有证据满足调用条件时纳入；不重复无条件源码搜索；
- TE 无安全窄只读接口的既有结论继续有效，不用 ethtool 全寄存器 dump、devmem 或 dummy-syscon debugfs 代替。

### N8-7F：黄金基线差分矩阵与根因排序

将 N8-3 报告中的实际失败步骤映射到以下层次：
1. PHY loopback 控制 API / driver callback；
2. PHY 状态机与链路管理；
3. STMMAC TX queue / skb / DMA mapping；
4. DWMAC4 descriptor / tail / completion；
5. MAC link-up / TE / clock 软件配置；
6. STMMAC RX DMA / IRQ / NAPI / packet delivery。

每项标注：
- 6.1.65 结果/实现；
- 6.1.116 结果/实现；
- 6.18.63 结果/实现；
- 实机证据；
- 差异是否实际命中；
- 结论：已排除 / 降级 / 保留 / 证据不足。

不得因代码存在差异就判定为根因；必须证明差异路径在当前测试条件下实际执行，或能解释 N8-3 的观测结果。

### N8-7G：纯软件验证方案评审（候选，不自动执行）

只有 N8-7A 至 N8-7F 仍留下可证伪的具体假设时，才设计新的软件验证。优先顺序：
1. 离线源码测试 / KUnit / 静态检查；
2. 不连接 Panther 硬件的仿真或独立软件测试；
3. 目标机只读状态采集（不写寄存器、不改 PHY 状态）；
4. 如必须改变运行态、发送帧或构建部署，先提交独立风险说明并等待明确授权。

不把“需要更多数据”当成自动重跑测试的理由。

## 4. 交付物与验收标准

N8-7 最终交付：
1. N8-3 FAIL 逐阶段证据时间线；
2. RTL8211F / phylib / STMMAC 的 6.1.65、6.1.116、6.18.63 差分矩阵；
3. N8-2、N8-3、N8-5 已有证据统一映射图；
4. 软件故障候选排序（有证据支撑，不做无依据猜测）；
5. 下一项最小软件验证建议，或明确结论“现有软件证据已到边界”。

验收条件：
- 不重复已完成实机测试；
- 不做硬件/物理测量；
- 不改 PHY/GRF/CRU/PMIC/IO-domain 状态；
- 不新增测试帧；
- 每条结论标注已验证、源码确认、推断或未知；
- 黄金基线和当前版本按同一字段比较；
- 未获授权不构建、不写卡、不重启、不部署。

## 5. 当前执行顺序

1. 等待用户上传 N8-3 完整测试报告。
2. 先完成 N8-7A，按实际失败点调整 N8-7B 至 N8-7F 的优先级。
3. 优先静态源码差分和现有日志重建，不进行新实机实验。
4. 只有出现明确、可证伪的软件假设，才提出最小软件验证方案。
5. N8-7 完成后给出软件侧可排除范围、剩余不确定性和最终软件修复/版本选择建议。

**N8-7 当前状态：计划建立；N8-3 FAIL 为用户初步结论，详细证据待上传；未执行任何新测试。**
