# Panther X2 Project A：N8-7 软件侧 MAC→PHY 边界诊断计划

- 日期：2026-12-05
- 阶段：N8-7
- 类型：软件侧诊断与黄金基线差分
- 执行边界：**允许必要、受控的软件实机测试与新增测试帧；不进行物理仪器测量或硬件改造**
- 当前状态（2026-12-06）：已纳入 N8-3 与 TX 帧完整性报告；已回溯并脱敏归档 6.18.63 完整启动会话日志，并与 6.1.116 黄金日志逐项比较；N8-3 三次尝试均无效，RXP 未见实际启用证据；N8-7 G1–G4 首版 tracepoint patch 已创建并纳入静态审查 workflow，尚未 apply-check/编译

## 1. 阶段决策与边界

**N8-7 的目标是定位原始 TX 故障在软件可观测路径上的最后一个正向证据边界，并允许为此实施必要的新软件探针和受控实机验证。** 用户已明确澄清：可以增加有价值的新测试帧和软件实机测试；此前“禁止新增测试帧/不做任何实机验证”的旧限制已被修正，不得继续沿用。6.1.65 / 6.1.116 黄金基线用于证明同板历史正常及进行差分，不代表当前 6.18.63 不需要验证。

允许的工作包括：固定源码审查、G1–G7 插桩实现、静态 CI、一次性 PREPARE-ONLY 镜像打包、在指定 SU08G 测试环境进行受控软件验证、iMac 同步抓包，以及必要的只读运行态采集。新增测试必须有明确假设、唯一目标帧、可解释的观测字段和停止条件；不重复已完成的 N7/N8-2/N8-3/N8-5/N8-6 测试。

本阶段不做：
- 示波器、逻辑分析仪、探头、PCB 测点、RGMII/MDI 波形或电压测量；
- 拆机、接线、焊接、飞线或外部硬件仪器接入；
- 为 N8-7 再次执行已证明无效的裸写 MDIO/PCS loopback 流程；不做无诊断必要性的 PHY reset、BMCR/MDIO/vendor-page 写入、EEE/速率/双工切换；
- GRF/CRU/PMUGRF/IO-domain/PMIC 寄存器写入、devmem 或 regmap 写操作；
- 循环/压力/后台自动发送、自动重试、DHCP/ARP/IP 配置；
- 写入 eMMC、改动 SN64G、覆盖现有存储测试或修改现有服务；若后续确需写卡/重启/部署，必须在实施步骤中明确介质、影响和恢复方式，并由用户确认具体操作。
- 未经确认的破坏性操作或超出 N8-7 诊断目标的系统配置变更。

N8-3 正式报告现已归档并读取。**正确状态：三次裸写 MDIO 尝试均无效，既非 PASS 也非 FAIL。** 第二、三次虽设置 BMCR=0x4140，但 phylib 状态机随后将 carrier 置为 off 并清除 TE/RE；20 帧未进入 MAC。第三次手动置回 TE/RE 后，TX 仍为 0，outgoing tap 也未见帧；QDISC_BYPASS 仍因 carrier=0 在驱动层返回 ENOBUFS。报告记录最终恢复 BMCR=0x1040、carrier=1、operstate=up、TE/RE=1。禁止把这组无效尝试写成 PHY PCS loopback FAIL，也不得据此判断 PCS 数据路径失败。详见 N8-3 执行报告。

## 2. 已有证据与排重规则

### 2.1 已有实机证据

- N7：6.18.63 单帧完整观察到 skb、DMA mapping、descriptor OWN handoff、tail pointer、writeback、reclaim；证明该帧通过软件/DWMAC4 descriptor completion 路径，不证明物理出线。
- N8-5 P2/P3：目标单帧完成 DMA 地址/长度、Tail MMIO 写入与回读、descriptor OWN 清零、无 error summary、驱动 reclaim；不重复。
- N8-6：GMAC/RTL8211F 运行时 DT、pinctrl 六组、CRU/PMUCRU 时钟引用、IO-domain DT 与 driver binding/supplier links 已核查；不重复读取已完成项目。
- N8-2 MAC internal loopback：FAIL，`rx_seen=0`、`-ETIMEDOUT`；不重跑。
- N8-3 RTL8211F PCS loopback：三次裸写 MDIO 尝试均无效；carrier off 导致帧未进入 MAC，既非 PASS 也非 FAIL；设备已恢复基线。不得重跑既有尝试。

### 2.2 黄金基线决策

6.1.65、6.1.116 是同板历史黄金基线，用于核对硬件曾正常工作的条件、比较软件实现与配置差异；它们不能替代当前 6.18.63 故障路径验证。N8-7 可以进行必要的新软件测试和受控单帧验证，但不重做黄金基线已覆盖的测试，也不把历史版本的成功外推为当前版本已通过。所有新增测试只针对仍未闭合的边界，并优先复用既有设备状态与证据。

## 3. N8-7 软件工作包

### N8-7A：N8-3 无效尝试报告归档与执行路径重建

**输入：** `PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md`（已在仓库读取）。

提取并对齐：
- 实际测试内核、DTB、PHY ID/型号、MDIO 地址、driver；
- loopback 由何种 phylib API / driver callback / ethtool selftest 触发；
- 测试前 BMCR/BMSR、speed/duplex/autoneg/carrier；
- loopback 设置是否成功、设置后的软件可见状态；
- TX 发送入口是否执行、是否出现 TX mapping/drop/descriptor/tail/writeback/reclaim；
- RX DMA/IRQ/NAPI/packet handler 是否观察到目标帧；
- timeout、错误码、测试后 BMCR 和链路恢复情况。

报告已给出三次写入尝试、BMCR/BMSR、TE/RE、carrier/operstate、TX/RX 计数、outgoing tap、ENOBUFS 与恢复状态。首轮时间线已重建：第一次 0x5040 写法错误；第二次 0x4140 后 carrier 延迟转 off、TE/RE 清零，20 帧 TX/RX 增量均为 0；第三次手动恢复 TE/RE 后仍无 TX 计数/outgoing tap；QDISC_BYPASS 无法绕过驱动层 carrier 检查。最终状态恢复到基线。缺少的逐帧 descriptor/DMA/IRQ/RX 路径字段继续标记 unknown，不补猜。

### N8-7B：RTL8211F phylib / PHY driver 黄金源码差分

先做源码审查。只有发现明确、可证伪且无法由既有证据回答的 PHY 状态管理假设，才另行设计受控验证；不得重复 N8-3 已证明无效的裸写 MDIO 尝试或把其结果当作 PCS 数据路径测试。
- 对照 6.18.63 与 6.1.65、6.1.116 的 RTL8211F driver、phylib loopback API 和 ethtool selftest 调用路径；
- 检查 PHY driver 是否实现 `.set_loopback`，调用链是否真正到达该 callback；
- 检查 BMCR loopback bit 的设置/清除、autoneg 与 speed/duplex 状态处理；
- 检查 PHY state machine、link-down/up 处理、软复位或重新协商是否可能改变测试窗口；
- 检查失败/timeout/cleanup 分支是否保证 loopback 清除及状态恢复；
- 区分上游通用 phylib 行为、Realtek vendor driver 行为和 Panther DTS/平台 glue 行为。

### N8-7C：N8-3 / N8-5 既有日志的软件路径关联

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

### N8-7G：必要的软件验证与受控实机测试

N8-7A 至 N8-7F 的源码审查和既有证据映射完成后，对仍未闭合且可证伪的假设设计最小验证。允许新增软件探针、构建诊断内核、一次性测试帧和 iMac 同步抓包；按以下顺序推进：
1. 离线源码检查、静态分析、KUnit/编译检查，先消除实现错误；
2. 固定 G5-A2 六个基础补丁及 N8-5 已验证构建输入，叠加单一 N8-7 patch，完成一次完整 CI/构建；不得为同一输入重复构建；
3. 生成单一 Etcher 可烧录 PREPARE-ONLY 镜像包，核对 manifest、内核/DTB/配置/patch/artifact SHA256；
4. 明确目标测试介质为 SU08G，不触碰 SN64G/eMMC；写卡、启动或部署前说明影响与恢复步骤，并确认具体操作；
5. 在 iMac capture 已就绪、Panther eth0 状态满足前置条件时，人工触发唯一一次 N87M one-shot；禁止循环、自动重试和后台发送；
6. 采集 trace、sender 结果、buffer overrun/dropped、前后可安全取得的统计与 iMac pcap；按最后正向边界判定根因；
7. 若某一观测缺口仍影响结论，再提出下一项独立最小测试，不自动扩展测试范围。

必要测试不等于无边界测试：不做物理仪器测量，不重复 N7/N8-2/N8-3/N8-5/N8-6，不写 PHY/MDIO/GRF/CRU/PMIC/IO-domain，不改 EEE/速率/双工，不影响现有服务或存储测试。用户已明确允许必要的新测试帧与软件实机验证；涉及写卡、启动新内核、重启或部署时仍须在具体执行前说明目标介质和影响，并取得针对该操作的确认。

## 4. 交付物与验收标准

N8-7 最终交付：
1. N8-3 三次无效尝试的逐阶段证据时间线；
2. RTL8211F / phylib / STMMAC 的 6.1.65、6.1.116、6.18.63 差分矩阵；
3. N8-2、N8-3、N8-5 已有证据统一映射图；
4. 软件故障候选排序（有证据支撑，不做无依据猜测）；
5. 下一项最小软件验证建议，或明确结论“现有软件证据已到边界”。

验收条件：
- 不重复已完成实机测试；
- 不做硬件/物理测量；
- 不改 PHY/GRF/CRU/PMIC/IO-domain 状态；
- 新增测试帧仅限经 N8-7G 设计的唯一人工 one-shot；禁止循环/自动重试；
- 每条结论标注已验证、源码确认、推断或未知；
- 黄金基线和当前版本按同一字段比较；
- 未获授权不构建、不写卡、不重启、不部署。

## 5. 当前执行顺序

1. N8-7A 首轮证据重建、两份 12 月实机报告和 6.18.63 脱敏启动日志已纳入。
2. 6.18.63 与 6.1.116 完整 GMAC probe 日志已对照；6.1.65 完整原始启动日志仍未找到，RXP marker 状态保持 unknown。
3. MMC、MTL SF、EEE/LPI、flow-control、GMAC_CONFIG 与 RK3566 clock 的固定源码/既有运行态复核已完成，暂未发现明确 6.18 独有配置回归。
4. 当前优先完成 N8-7 tracepoint patch（G1–G4）和 sender/parser/capture 工具；先静态审查，再一次性完成 CI/构建与 Etcher PREPARE-ONLY 包。
5. 在具体写卡/启动前确认 SU08G 目标与恢复方案；随后安排唯一 one-shot 与 iMac 同步抓包，不触碰 SN64G/eMMC。
6. 根据新证据更新根因排序；仅当仍有明确观测缺口时才设计下一项最小验证。
7. 最终交付软件差分矩阵、单帧证据时间线、根因排序、剩余未知边界和修复/版本建议。

**N8-7 当前状态（2026-12-06）：** N8-3 三次裸写 MDIO 尝试均无效，非 PASS/FAIL；TX 帧完整性报告确认发帧数/帧长与 MAC MMC aggregate 计数一致，但 FCS 后线路错误与对端静默丢弃仍未知。6.18.63 与 6.1.116 完整启动记录均未见 RXP 启用 marker。N8-5 已验证 descriptor completion/reclaim、MMC TX aggregate 记账 1 frame/68 bytes、TX start TE=1，以及发送后 GMAC_CONFIG TE=1/RE=1、1000Mbps Full、MAC loopback off；good-only MMC 值和帧内同步状态仍未知。MTL Store-and-Forward、EEE/LPI、flow-control、RK3566 clock 源码差分未发现明确 6.18 独有回归。GMII TPESTS、MTL TXPAUSED、LPI/pause 的目标帧同步状态和 RGMII/PHY 输出仍未验证。**N8-7 已允许必要的新软件探针、一次性诊断构建及唯一人工 one-shot 测试帧与 iMac 同步抓包**；当前 G1–G4 tracepoint 仍处于设计/源码落点审查阶段，尚未实现或编译，sender/parser/capture 工具尚待完成。未触发 Actions、未构建 Image、未写卡/重启/部署、未发送 N8-7 测试帧；这些是当前进度状态，不是对后续必要测试的禁止。**

## 6. 2026-12-06 已纳入的新增实机证据与索引约定

### 6.1 TX 帧完整性报告已纳入

已读取 [TX 帧完整性判别与 N8-2 既有结果复核（2026-12-04）](PANTHER-X2-PROJECT-A-TX-FRAME-INTEGRITY-AND-N8-2-RECHECK-20261204.md)。两轮 6 秒广播裸帧发送中，第二轮板上 MAC TX 计数增加 593,032，字节增加 37,954,048（64 bytes/frame）；对端 Realtek USB GbE 的广播包增量仅 +27、广播字节 +1,620，与背景流量同量级，ReceivedPacketErrors/Discarded 全程为 0。报告支持板上发帧数与 MAC MMC 帧数/64-byte 长度一致，并强烈反对“有效广播目的地址与 FCS 均有效、只是 payload 内容错误”的情形。Realtek USB GbE/NDIS CRC/error/discard 计数未做坏帧注入验证，故不能据零值排除 FCS 后 RGMII/PHY/MDI 错误，也不能断言没有信号到达对端 PHY。目标广播未被对端报告接收，但具体故障边界仍未定位。

### 6.2 N8-3 的准确证据结论

- **已验证（报告记录的实机结果）：** BMCR 初始值 0x1040；正确 loopback 编码尝试 0x4140；phylib/link 管理使 carrier 转 off 并清 TE/RE；手动置回 TE/RE 后仍无 TX 增量、无 outgoing tap；QDISC_BYPASS 返回 ENOBUFS；最终恢复 BMCR 0x1040、carrier=1、operstate=up、TE/RE=1。
- **结论：** 本轮没有有效帧进入 MAC，故不能评价 PHY PCS loopback 数据路径。状态必须写作“无效尝试 / 未形成有效测试”，不能写作 PCS loopback FAIL。
- **未知：** PCS 在有效 TX 条件下是否能回环；本报告没有逐帧 DMA mapping、descriptor、tail-pointer、writeback 或 RX DMA/NAPI 证据。

### 6.3 启动日志脱敏归档规则

为支持与 6.1.65 / 6.1.116 黄金基线逐次对照，必要时可将启动日志脱敏后提交仓库。上传前至少移除或一致性替换：MAC 地址、IP/公网地址、序列号、设备唯一 ID、用户/主机名、路径中个人标识、Wi-Fi/蓝牙凭据及任何 token/key。保留内核版本与 build timestamp、Machine model、启动参数（脱敏敏感值）、完整 GMAC/STMMAC/PHY probe 与 link-up 初始化段、clock/regulator/IO-domain 相关日志及上下文顺序。每份日志注明运行镜像/内核、启动介质、测试日期、是否完整（从 boot 起始到登录提示或采集结束）、截取/脱敏说明和 SHA-256；不得将 `dmesg | tail` 片段标作完整启动日志。黄金基线与 6.18 记录按同一字段表一对一比较，缺失字段保持 unknown。

### 6.4 后续顺序调整

1. 先用这两份报告修正证据索引与 N8-3 状态（本次已完成）。
2. 继续回溯仓库已有 6.18.63 与黄金基线启动日志，核对 FRPSEL / `Enabling HW TC` / RXP 初始化是否真实发生；不要求用户重复上传已有材料。
3. 将 N8-3 仅作为“loopback 管理流程导致 carrier off、TX 未进入 MAC”的状态管理证据，不拿它判定 PCS 数据通路。
4. 回到原始 TX 故障主线：以 N8-5/N7 证明的 descriptor completion 为边界，重点审查 MAC TX enable/MTL FIFO/GMII TX 状态及既有软件可见证据；不重复已完成探针，不使用宽范围寄存器 dump/devmem。


### 6.5 启动日志回溯与黄金基线对照（2026-12-06）

已将用户提供的 2026-12-05 6.18.63 G5-A2 / 3E UART 启动会话脱敏后归档：
[evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log](../../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log)

- 原始会话 1,621 行；脱敏归档含说明头，共 1,637 行。覆盖 SPL/U-Boot、Linux kernel startup 和 3E BL-02 shell；不是正常 rootfs/systemd 启动记录。
- SHA-256：`f7b9571ce0c4bc13f125f94529377fc71cf87c53fee2101b48a7e718394adc45`。
- 已脱敏设备 MAC、TF 文件系统 UUID、build-runner hostname。保留 kernel build identity、bootargs、GMAC 初始化顺序及状态上下文。
- 6.18.63 probe 记录：TX/RX delay=`0x30/0x10`、clock input from PHY、RGMII、User ID=`0x30`、Synopsys ID=`0x51`、DWMAC4/5、Active PHY interface=RGMII (1)、RFS Flow TC entries=10、TSO supported/enabled、DMA host/device width=32/32。
- 该完整启动会话的 BL-02 阶段将 eth0 保持 DOWN；此时 phydev sysfs link 不存在是该只读基线条件下的预期状态，不能当作 PHY probe 失败。随后同一内核 build 的 N8-5 记录显示接口打开后 PHY 绑定、RGMII link mode 配置及 1Gbps/Full link-up。
- 对该启动会话完整 GMAC probe 段检索，未出现 `Enabling HW TC` 或 `RX Parser`。这表示当前记录没有证明 `tc_entries` 分配及 RXP 配置调用；不能仅凭日志缺失直接断言 `dma_cap.frpsel=0`，其原始 capability 值仍 unknown。
- 6.1.116 黄金基线 `evidence/network/panther-eth-baseline-redacted.txt`（1,005 行）同样记录 Synopsys ID 0x51、RGMII、TX/RX delay 0x30/0x10、RFS Flow TC entries=10、PHY RTL8211F 绑定及 1Gbps/Full link-up；该完整记录也未出现 `Enabling HW TC` 或 `RX Parser`。
- 6.1.65 目前在仓库中找到的是 [6.1.65 原始 TF 启动/以太网基线报告](../2026-11/PANTHER-X2-6.1.65-ORIGINAL-TF-BOOT-ETHERNET-BASELINE-20261124.md)，记录驱动绑定、PHY ID、RGMII 和 1Gbps/Full；尚未找到可用于逐行搜索 RXP marker 的完整原始启动日志。因此 6.1.65 的 RXP marker 状态保持 unknown，不得按 6.1.116/6.18.63 的日志缺失类推。

**当前判断：** RXP 整寄存器恢复覆盖是源码层面的条件性风险；6.18.63 与 6.1.116 两份完整 GMAC probe 记录都没有 RXP 实际启用 marker，故该候选进一步降级，不作为当前 TX 主线。没有证据证明它在 N8-5 发送窗口实际执行。

### 6.6 N8-5 TE 运行时证据的精确边界（补充）

N8-5 既有 trace 中，接口启动路径记录：
`1215.405286 dwmac4_dma_start_tx: N85 P2_START_TE ... gmac_config=08078203 te=1`。
同一记录中目标帧的 P0 时间为 `2338.758465`，相隔约 1,123 秒。由此可确认 **接口 TX channel start 时 TE=1**；但这不是目标帧发送瞬间的 TE 读回，不能证明该位在之后整个间隔内持续保持为 1。N8-5 的 P3 descriptor completion 结论不变。后续不为补这个字段而使用宽范围寄存器 dump/devmem，也不重复发送测试帧。

### 6.7 下一步优先级调整

1. RXP/FRP：保留为低优先级条件性风险，除非后续找到 `frpsel` / `tc_entries` 的正向运行证据，否则不再投入主线。
2. TE：已证明接口启动时及发送后快照时均置位；目标帧精确发送瞬间状态仍未知。只审查启动后到发送前是否存在可能清除 TE 的已知 software writer 及其调用条件，不做寄存器宽 dump。
3. TX 路径：将源码审查重心放回 DMA engine → MTL TX FIFO → GMII TX protocol engine 的状态推进、FIFO/underflow/paused 条件和对应软件计数/观测点；严格区分“源码支持”“本次启动实测”和“本帧窗口实测”。


### 6.8 N8-5 MMC TX 计数器与 6.1.116 黄金基线交叉核对

固定 6.18.63、6.1.65、6.1.116 源码中，`stmmac_mmc_setup()` 都启用 RESET_ON_READ；`dwmac_mmc_read()` 都累计读取 `mmc_tx_framecount_gb` / `mmc_tx_octetcount_gb` 与 good-only `mmc_tx_framecount_g` / `mmc_tx_octetcount_g`，并读取 underflow、late/excess collision、carrier error。三个版本这些关键 TX 聚合计数路径语义一致，没有发现 6.18 独有变化。

6.1.116 黄金日志的完整统计快照：`mmc_tx_framecount_gb=1557` 与 `mmc_tx_framecount_g=1557` 相等；`mmc_tx_octetcount_gb=156359` 与 `mmc_tx_octetcount_g=156359` 相等。与此同时，broadcast/unicast/multicast 分类计数和长度桶均为 0。因此 Panther 设备上这些分类/长度子计数不可用作成功/失败判别；N8-5 的 `mmc_tx_broadcastframe_g=0` 不表示目标帧为 bad。

N8-5 实机只保留 `mmc_tx_framecount_gb=1`、`mmc_tx_octetcount_gb=68`、`mmc_tx_underflow_error=0`、`mmc_tx_carrier_error=0`；没有保留 good-only 聚合计数。准确结论是：**MAC MMC TX 聚合统计块记录了一帧/68 字节，且没有 underflow/carrier error 计数；该帧是否被 good-only 聚合计数认可仍 unknown。** 68 bytes 与 64-byte AF_PACKET 帧加 4-byte FCS 相符，但不证明 GMII/RGMII pin output。

MMC RESET_ON_READ 已由 setup 路径配置；`ethtool -S` 读取硬件计数器后由驱动累加软件值。N8-5 原始读取已消费该次硬件计数，重读不是独立的发送瞬间快照；不重复读取或补发帧。详细源码对照和黄金数据见 [N8-5 报告 §12](PANTHER-X2-PROJECT-A-N8-5-P2-BASELINE-AND-EXPANDED-P2-20261205.md#12-2026-12-06-mmc-tx-计数器语义与黄金基线交叉核对)。

**主线含义：** TX descriptor completion 之后，已有 MAC MMC 统计块记账证据；good/bad 分类缺失，GMII/RGMII 输出仍未验证。继续重点审查 MAC TX core、MTL FIFO 与 GMII TX 状态路径，不从 MMC aggregate counters 直接推断物理出线。


### 6.9 MTL TX FIFO / Store-and-Forward 配置路径差分（2026-12-06）

本轮继续核对 6.18.63 与两个黄金版本的 MTL TX 配置路径，重点检查 FIFO size 分配、TXQEN/TQS、store-and-forward 与 scheduler。

**FIFO size 分配：**
- 6.1.65 / 6.1.116 的 `stmmac_dma_operation_mode()` 对所有核心类型都将 `txfifosz` 除以 `tx_channels_count`。
- 6.18.63 改为仅在 `dwmac_is_xmac(core_type)` 时除以队列数；固定源码 `common.h` 中 `dwmac_is_xmac()` 明确包含 `DWMAC_CORE_GMAC4` 和 `DWMAC_CORE_XGMAC`。
- Panther 日志报告 DWMAC4/5、Synopsys ID 0x51，因此 6.18.63 的 Panther GMAC4 路径仍会按 TX channel 数拆分 FIFO。该改动不是 Panther 上“取消 FIFO 分摊”，不能据此认定每队列 TQS 被扩大，也不是已发现的回归。

**Store-and-Forward 条件：**
- 6.18.63 启动日志明确打印 `TX Checksum insertion supported`。
- 固定源码中，当 HW TX COE 可用且没有 force-threshold 覆盖时，`stmmac_dma_operation_mode()` 将 `txmode=SF_DMA_MODE`；随后 `dwmac4_dma_tx_chan_op_mode()` 走 SF 分支，设置 `MTL_OP_MODE_TSF`。
- 6.1.65 / 6.1.116 的相同条件也走 SF 分支。
- 6.1 版本 threshold/cut-through 分支中 `mtl_tx_op &= MTL_OP_MODE_TTC_MASK` 与 6.18 的 `mtl_tx_op &= ~MTL_OP_MODE_TTC_MASK` 存在差异；但本次启动证据支持 TX COE / SF 路径，threshold/cut-through 分支不是当前目标帧使用的配置路径，不能把这项差异列为本次故障原因。

**TX scheduler：**
- 6.1 的 `stmmac_mtl_configuration()` 直接使用 `plat->tx_sched_algorithm`；6.18 使用 `xmit_qdisc.algo`，但 probe 初始化时将 `xmit_qdisc.algo` 赋值为 `plat->tx_sched_algorithm`。
- 只有运行时 mqprio/offload 改写 scheduler 后，两者才可能不同。N8-5 记录的是 `qdisc mq`，未见 `mqprio` 配置证据；不能推断 scheduler 已被改写。
- `numtxqueues=8` 是 netdev 输出的队列数量信息，不足以单独证明 `plat->tx_queues_to_use=8` 或实际 MTL TX channel 数；本次真实 queue count / per-queue TQS / qmode 的运行时值仍 unknown。

**结论：** 目前没有发现 6.18.63 在 Panther 实际 Store-and-Forward 路径上相对两个黄金版本的明确 MTL TX FIFO 配置回归。该结论是源码路径与启动 capability 的组合判断，不等于 MTL 寄存器运行时 readback。后续不做宽范围寄存器 dump；将重点转回 GMII TX protocol engine 与 MAC→RGMII 边界的现有证据。


### 6.10 对 N8-5 既有 GMAC Reg0 的事后位级解码（2026-12-06）

N8-5 §11.3 已保存的发送后 dump 中，`GMAC Reg0=0x08072203`。固定 6.18.63 源码 `dwmac4_dump_regs()` 按 `ioaddr + i*4` 顺序读取 MAC regs；Reg0 对应偏移 0x0000，`GMAC_CONFIG` 正好位于 0x0000。头文件定义 `GMAC_CONFIG_TE=BIT(1)`、`GMAC_CONFIG_RE=BIT(0)`，故该快照 TE=1、RE=1；同一值还显示 DM=1、PS=0/FES=0、LM=0，与 1000Mbps Full、MAC loopback 关闭相符。

这是一项对既有宽范围 dump 的**事后解码**，不是新增寄存器读取。N8-5 报告将该 dump 明确记录为本次发送后采集，因此证据链现在是：
- 接口 TX channel start 时 `P2_START_TE=1`；
- 目标帧完成后、发送后 GMAC_CONFIG 快照 `TE=1/RE=1`；
- 目标帧发送瞬间没有同步 TE readback。

因此，“TE 一直未使能”或“发送后 TE 仍为 0”已可排除；短暂的帧内 TE 状态变化仍 unknown。不要将既有宽 dump 变成重复读取方案，也不要把 TE=1 扩大为 GMII/RGMII 物理输出成功。


### 6.11 EEE / LPI TX 唤醒路径三版本差分（2026-12-06）

N8-5 既有状态记录 EEE enabled-active，PHY 与 link partner 均支持 100/1000base-T Full EEE。该状态证明 EEE 已协商/启用，不等于证明目标帧发送瞬间 PHY/MAC 正处于 LPI。

**三版本源码路径：**
- 6.1.65 / 6.1.116：`stmmac_eee_init()` 根据 GMAC4 能力和 `tx_lpi_timer` 选择硬件 LPI entry timer；`dwmac4_set_eee_lpi_entry_timer()` 写 timer 并设置/清除 LPIATE。
- 6.18.63：由 phylink 的 `mac_enable_tx_lpi` callback 调用 `dwmac4_set_lpi_mode(STMMAC_LPI_TIMER)`；该函数写同一 GMAC4 LPI entry timer，并在 timer 非零时设置 LPIATE。
- 三版本 `STMMAC_ET_MAX=0xFFFFF`；默认 `eee_timer=1000ms`，初始化为 `tx_lpi_timer=1,000,000us`，在 GMAC4 的 1,048,575us 上限内。按默认值，6.1 GMAC4 特殊分支与 6.18 phylink callback 都使用硬件 LPI timer，不走软件 timer fallback。
- 三版本软件 timer 都检查所有 TX queue 的 `dirty_tx == cur_tx` 后才进入软件 LPI；TX xmit 只在 `eee_sw_timer_en` 时执行软件 LPI exit。默认 GMAC4 硬件 timer 路径依赖 MAC 硬件自动退出 LPI，三版本没有发现明显的 TX wakeup 语义回归。
- 6.18 `dwmac4_set_lpi_mode(DISABLE)` 清除 LPIATE/LPIEN/LPITXA/LPITCSE；6.1 的 `dwmac4_reset_eee_mode()` 清除 LPIEN/LPITXA。两者在各自软件 timer exit 路径中的目标均是停止软件 LPI；默认硬件 timer 模式的正常 TX 退出依赖硬件，不触发该软件 exit 分支。
- Rockchip `dwmac-rk.c` glue 未设置 `STMMAC_FLAG_EN_TX_LPI_CLOCKGATING` 或 `STMMAC_FLAG_EN_TX_LPI_CLK_PHY_CAP`；按平台默认，TX LPI clock-stop/gating 未启用。没有证据表明 N8-5 时 MAC TX clock 被 EEE clock gating 停止。

**N8-5 运行时证据边界：**
- EEE enabled-active 已记录；目标帧在 link-up 约 1,119 秒后发送。如果期间没有其他 TX 流量，默认 1 秒 LPI timer 有足够时间使 MAC 进入 LPI；但该期间的 TX 活动与实际 LPI state 未记录。
- 驱动提供 `irq_tx_path_in_lpi_mode_n` / `irq_tx_path_exit_lpi_mode_n` 等计数；N8-5 报告没有保留这些字段，也没有目标帧前后的 LPI IRQ 状态。
- `GMAC_CONFIG TE=1` 的发送后快照不等于 LPI 状态；TE 可以保持置位而 LPI state 另行变化。

**结论：** EEE/LPI 仍是一个实际启用但发送瞬间状态未知的次级条件；三版本源码显示默认 GMAC4 硬件 timer / TX wakeup 机制基本一致，暂未发现 6.18 独有回归。不得把 EEE enabled-active 直接等同于“目标帧时处于 LPI”，也不得仅凭它认定根因。下一步只做现有 LPI IRQ/状态字段的历史材料回溯与 GMAC_DEBUG 语义分析，不更改 EEE、不发送新帧。


### 6.12 GMII TX / MTL debug 状态的既有证据缺口（2026-12-06）

固定 6.18.63 源码映射：
- `GMAC_DEBUG=0x0114`，在 GMAC core dump 中对应 Reg index `0x114/4=69`；`TPESTS=BIT(16)`，`TFCSTS[18:17]` 描述 TX frame-control 状态。
- `dwmac4_dump_regs()` 读取 `GMAC_REG_NUM=132` 个 MAC core words（offset 0x000–0x20c），所以该宽 dump 范围本来包含 Reg69；但 N8-5 报告只保留 Reg0、2、20、28、36、44、45、52、53、54，没有保留 Reg69/GMAC_DEBUG 的原始值。
- MTL TX debug register 位于 `MTL_CHAN_BASE_ADDR=0x0d00`，每 channel 间隔 0x40；`MTL_CHAN_TX_DEBUG` 在 channel base +0x8（q0 offset 0x0d08）。它不在上述 0x000–0x20c GMAC core dump 范围内。
- N8-5 报告没有保留 `mac_gmii_tx_proto_engine`、`mac_tx_frame_ctrl_xfer`、`mtl_tx_fifo_not_empty`、`mtl_tx_status_fifo_full`、`mtl_tx_fifo_ctrl_active`、`mtl_tx_paused` 等 `ethtool -S` 采样字段；历史粘贴记录检索也未找到这些字段或 LPI TX IRQ counters。

因此，现有 N8-5 dump 能解码 Reg0 的 TE/RE，但不能恢复目标帧的 GMAC_DEBUG TPESTS/TFCSTS 或 MTL FIFO 状态。即使当时执行过 `ethtool -S`，驱动的 GMAC_DEBUG/MTL debug 统计是调用时采样累计，不是硬件事件历史；未保存的字段不能事后推算。MMC RESET_ON_READ 还使重复 `ethtool -S` 不能作为原发送窗口的独立快照。

**当前边界：** 已证实 descriptor completion/reclaim、MMC TX aggregate 记账、TX start TE=1、发送后 TE/RE=1；尚无目标帧时刻的 GMII TX protocol engine 或 MTL TX FIFO 状态。没有新增设备读取、寄存器 dump 或发送帧。


### 6.13 Flow Control / Pause 状态：N8-5 既有寄存器快照补充（2026-12-06）

N8-5 发送后既有 GMAC dump 还保存了：
- `GMAC Reg28=0xFFFF0002`，Reg28 对应 offset `0x70`，源码定义为 `GMAC_QX_TX_FLOW_CTRL(0)`；`TFE=BIT(1)`，`PT[31:16]`。因此 q0 的 TX pause-frame generation 已使能，pause time 字段为 `0xFFFF`。
- `GMAC Reg36=0x00000001`，Reg36 对应 offset `0x90`，源码定义为 `GMAC_RX_FLOW_CTRL`；`RFE=BIT(0)`。因此 MAC 接收并响应 link partner pause frames 的功能已使能。

这证明的是 **flow-control configuration enabled**，不是本帧发送时实际收到 pause frame，也不是 queue 当时确实 paused。实际 pause 状态应看 MTL q0 `MTL_CHAN_TX_DEBUG`（offset 0x0d08）的 `TXPAUSED=BIT(0)`；N8-5 没有保存该寄存器/对应 `ethtool -S` 的 `mac_tx_in_pause` 样本。

对照 6.1.116 黄金日志：
- ethtool 记录本端与 link partner 的 pause advertisement 为 `Symmetric Receive-only`；
- `mac_tx_in_pause=0`、`mac_tx_frame_ctrl_pause=0`，未采样到 TX paused 或 MAC pause-frame-control 活动。
- 6.18.63 N8-5 没有保存对应 pause negotiation / pause sample，不能与黄金基线作同窗口比较。

6.1.65 / 6.1.116 / 6.18.63 的 `dwmac4_flow_ctrl()` 对 RFE/TFE 的配置逻辑一致；6.18 phylink link-up 传入协商得到的 `flow_ctrl`，6.1 link-up 则保存到 `priv->flow_ctrl` 后调用同一核心配置路径。未发现 6.18 独有 flow-control 配置回归。

**判断：** pause reception enabled 是 N8-5 的真实运行配置；是否在目标帧窗口收到 pause frame / q0 被暂停仍 unknown。将其保留为次级状态候选，但没有证据将其列为根因。不得重复执行宽范围 dump；不发送新帧。


### 6.14 GMAC_DEBUG / MTL 状态采样与 RK3566 TX clock 路径复核（2026-12-06）

本节只复核现有驱动观测语义和 TX 路径源码，不读取设备寄存器、不重读 `ethtool -S`、不发送帧。

#### 6.14.1 GMAC_DEBUG / MTL TX 状态采样不是硬件事件历史

固定 6.18.63、6.1.65、6.1.116 的 `dwmac4_debug()` 实现，关键 TX 采样字段语义一致：
- 每次调用读取每个启用 TX queue 的 `MTL_CHAN_TX_DEBUG`，观察 `TXSTSFSTS`、`TXFSTS`、FIFO read-controller 状态和 `TXPAUSED`。
- 随后读取一次 `GMAC_DEBUG`，按采样瞬间的 `TFCSTS` 状态累加 `mac_tx_frame_ctrl_xfer/pause/wait/idle`；若该瞬间 `TPESTS=1`，累加 `mac_gmii_tx_proto_engine`。
- 6.18 将寄存器地址通过 `dwmac4_addrs` 结构提供，6.1 使用固定宏地址；没有发现 TX 状态位的采样语义发生版本变化。

`stmmac_get_ethtool_stats()` 在一次 `ethtool -S` 调用中先读取 MMC 计数器，再调用 `stmmac_mac_debug()` 采样 MTL/GMAC debug 状态。MMC 已配置 RESET_ON_READ，所以该命令不是对硬件完全无副作用的快照；MTL/GMAC debug 也只在命令执行时各采样一次，不是连续硬件事件计数器。发送后读到 idle/zero 不能证明帧内状态机未活动；累计 sample counter 非零也不能直接归因于目标帧。

N8-5 原始报告没有保存 `mac_gmii_tx_proto_engine`、`mac_tx_frame_ctrl_*` 或 `mtl_tx_*` 的目标帧同步采样值。6.1.116 黄金基线中相关 debug sample 值为零，但同样不是逐帧同步采样。现有资料无法判定 N8-5 目标帧是否进入 GMII TX protocol engine。

**安全结论：** 不重复读取 `ethtool -S`，不做新的宽范围 `ethtool -d`，不 mount debugfs。当前没有现成的、无 MMC 消费副作用且能对单一 TX 帧同步采样的窄接口。

#### 6.14.2 RK3566 1Gbps TX clock link-up 顺序对照

- 6.1.65 / 6.1.116：`stmmac_mac_link_up()` 调用 Rockchip `rk_fix_speed()`，RK3568 ops 最终执行 `clk_set_rate(clk_mac_speed, 125000000)`。
- 6.18.63：`stmmac_mac_link_up()` 先配置 MAC speed 字段，再调用 `set_clk_tx_rate()`；RK glue 的 `rk_set_clk_tx_rate()` 调用 `rk_set_clk_mac_speed()`，对 1000Mbps 同样设置 `clk_mac_speed=125000000`。RK3568 ops 未配置额外的 RGMII `gmii_clk_sel_mask`，故本路径没有新增的 GRF divider 写入。
- 三版本均在最终 `stmmac_mac_set(..., true)` 使能 MAC 前完成对应 speed/clock callback；没有发现 6.18 在 Panther RK3566 1Gbps RGMII 的目标时钟值或明显启用顺序回归。
- N8-5 的 TX start trace 证明 DMA ST=1、TE=1；发送后 GMAC_CONFIG 快照也为 TE=1、RE=1、1000Mbps Full 编码。它们不提供 `clk_mac_speed` 实际频率证据。N8-6 clock refs 是 DT/clock framework 引用，不是发送窗口 live rate readback。

**判断：** 静态代码差分没有找到明确的 125MHz 配置回归；运行时 `clk_mac_speed` 真实频率仍 unknown。启动日志未出现 speed-clock callback error，但启动阶段接口保持 DOWN，不能将该日志缺失当作 link-up callback 成功证据。

#### 6.14.3 阶段结论

本轮没有发现 MTL FIFO 配置、GMAC_DEBUG 采样实现或 RK3566 1Gbps clock link-up 路径中足以解释当前现象的明确 6.18.63 回归。EEE/LPI 和 flow-control 已分别在 §6.11、§6.13 记录为已启用但发送窗口状态未验证的次级条件。

现有证据链已延伸到：DMA descriptor completion/reclaim → MMC TX aggregate accounting → TX start 与发送后 TE/RE=1。目标帧是否触发 GMII TX protocol engine、MTL FIFO 是否实际出队、发送窗口 LPI/pause 状态及真实 TX clock rate 仍未验证。

下一步继续限定在 TX 实际经过的 MAC core → GMII TX protocol engine 逻辑与其可观测性；不安排新的物理测量、宽寄存器 dump、MMC 重读、EEE 开关试错或新帧发送。


### 6.15 MTL active TX queue count：区分 netdev allocation 与实际启用队列（2026-12-06）

本节补充 N8-7 先前对 `numtxqueues=8` 的保守解释；只用固定 DTS/源码与既有 netlink 输出，不改接口、不读取寄存器。

#### 源码确认

- Panther X2 6.18.63、6.1.65、6.1.116 三份 `rk3566-panther-x2.dts` 的 GMAC 节点都没有 `snps,tx-queues-to-use` 或 `snps,tx-queues-config` 属性。
- 6.18.63 `stmmac_plat_dat_alloc()` 默认 `tx_queues_to_use=1`；6.1.65 / 6.1.116 `stmmac_platform.c` 的平台数据初始化也默认设为 1。只有 DT 明确提供 `snps,tx-queues-to-use` 才会覆盖该值；Panther DTS 没有提供。
- 三版本 STMMAC 都把 netdev 最大 TX queue allocation 设为 `MTL_MAX_TX_QUEUES`（8），但 open/setup 时通过 `netif_set_real_num_tx_queues()` 设置实际队列数：6.18 取 `priv->xmit_qdisc.num_tx_queues`，其默认值来自 `plat->tx_queues_to_use`；6.1 直接使用 `plat->tx_queues_to_use`。
- Linux rtnetlink 的 `IFLA_NUM_TX_QUEUES`（即 `ip link` 输出的 `numtxqueues`）读取的是 `dev->num_tx_queues`，即分配上限，不是 `real_num_tx_queues`。因此 N8-5 `numtxqueues=8` 和 `qdisc mq` 不能证明 8 个 MTL TX queues 实际启用。
- 运行时仍可通过 ethtool `set_channels`（`ethtool -L`）调用 `stmmac_reinit_queues()` 修改队列数；DWMAC510 也提供 mqprio queue mapping/offload 路径。现有 N8-5 记录没有 `ethtool -l` / `ethtool -L` / mqprio 配置快照，故不能排除测试前存在运行时 override。

#### 当前结论等级

- **源码默认值已确认：** Panther DTS 未配置队列数，STMMAC 默认 active TX queue count 为 1。
- **netdev allocation 已确认：** `numtxqueues=8` 是驱动预分配的最大队列数，不等于 active MTL queue count。
- **N8-5 实机 active count：** 仍未直接读取 `ethtool -l eth0`，运行时 override 是否发生未知；但现有材料没有任何 override 证据，故默认 1 是当前最有根据的预期值，不写成已实测值。
- **本帧路径：** N8-5 目标帧实际映射 q=0；即使 active queue count >1，本帧也只走 q0。TX FIFO 的实际 q0 TQS/readback 仍未取得。

这使 MTL FIFO 配置分析的默认输入更明确：无运行时 queue override 时为单 TX queue，6.18 与两个 6.1 黄金版本在该条件下分摊结果相同；当前不需要为了 `numtxqueues=8` 重新进行 8-queue FIFO 假设或重测。


### 6.16 DWMAC4 MTL TX operation-mode 写入逻辑与硬件 FIFO capability 差分（2026-12-06）

#### A. 目标路径条件

N8-5 启动日志明确出现 `TX Checksum insertion supported`。三版本 `stmmac_dma_operation_mode()` 在 `priv->plat->tx_coe` 为真时均选择 TX Store-and-Forward（`SF_DMA_MODE`）；因此目标 q0 走 SF 分支，而不是 TX cut-through threshold 分支。

#### B. 三版本 MTL TX operation mode 差异

固定源码：
- 6.18.63：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 6.1.65：`unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`
- 6.1.116：`unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`

`dwmac4_dma_tx_chan_op_mode()` 的 SF 分支在三版本均置 `MTL_OP_MODE_TSF`；之后均设置 TXQEN 和 TQS。一个可见差异在非-SF/cut-through 分支：6.18 使用 `mtl_tx_op &= ~MTL_OP_MODE_TTC_MASK`，6.1 两个黄金版本使用 `mtl_tx_op &= MTL_OP_MODE_TTC_MASK`。但 Panther/N8-5 已确认 TX COE capability，目标路径进入 SF 分支，不执行该差异分支；不能把它当作本次故障原因。

三版本 `dwmac4_get_hw_feature()` 对 TX FIFO size 与 TX queue count 的 capability decode 一致：
- `tx_fifo_size = 128 << ((HW_FEATURE0 & GMAC_HW_TXFIFOSIZE) >> 6)`
- `number_tx_queues = ((HW_FEATURE1 & GMAC_HW_FEAT_TXQCNT) >> 6) + 1`

N8-5 保存的 `ethtool -d` GMAC dump 截止于 Reg54，未包含 GMAC HW_FEATURE0/1，也没有 MTL `TXQ_OPERATION_MODE` 或 `MTL_CHAN_TX_DEBUG` 读数。因此真实 `dma_cap.tx_fifo_size`、硬件最大 TX queues、q0 TQS/TXQEN 的实机值仍 unknown；不从 netdev 的 8 个预分配队列推算硬件 capability。

#### C. 当前判断

在 DTS 默认单 active TX queue、TX COE 使 q0 进入 SF mode 的条件下，6.18 与两个 6.1 黄金版本的 MTL TX 配置路径没有发现会阻断 q0 的明确版本差异。N8-5 已证明 q0 descriptor/tail/complete/reclaim 路径执行，但没有 MTL TX operation-mode 的硬件 readback，也没有 TX FIFO 出队状态采样。

**结论：** MTL TX FIFO 仍是 MAC 内部到 GMII 前的未验证硬件状态边界；目前证据不支持将其归因于 6.18 的软件配置回归。下一步若要跨过此边界，需要在目标帧窗口同步观察 q0 MTL TX debug/TQS 状态；现有历史报告无法补回该值。


### 6.17 下一项最小化软件观测方案（提案；未授权执行、未构建、未发帧）

当前源码/历史报告审查已把未闭环点收敛到 **q0 MTL TX FIFO → GMAC GMII TX protocol engine**。既有 `ethtool -S` 采样不同步且会消费 MMC RESET_ON_READ，`ethtool -d` 是宽寄存器 dump；因此若继续实机验证，建议用固定版本内核中的窄范围只读观测，而不是重复上述命令。

#### 探针设计

- 基于固定 6.18.63 源码，仅增加 N8-7 one-shot instrumentation；不改 TX queue 配置、DMA 描述符、PHY、EEE、clock、link 或网络参数。
- 只读寄存器范围：
  1. `GMAC_CONFIG`：确认发送窗口 TE；
  2. DMA q0 `TX_CONTROL`：确认 ST；
  3. `MTL_CHAN_TX_OP_MODE(q0)`：记录 TSF/TXQEN/TQS；
  4. `MTL_CHAN_TX_DEBUG(q0)`：记录 FIFO full/not-empty、read-controller 与 TXPAUSED；
  5. `GMAC_DEBUG`：记录 TFCSTS 与 TPESTS。
- 在目标帧 tail-pointer 提交前读取配置快照；提交后以 1 µs 间隔做最多 20 次 `GMAC_DEBUG` / `MTL_CHAN_TX_DEBUG(q0)` 只读采样；描述符 completion 后再读一次 TE/ST 与 q0 MTL 配置。采样数据先放入内存缓冲区，窗口结束后再输出，避免每个采样点的文本日志开销。
- 探针只执行 `readl()`，不写寄存器；不使用 `devmem`、不 mount debugfs、不调用 `ethtool -d` 或 `ethtool -S`，不读写 MDIO/PHY/GRF/CRU/PMIC。

#### 唯一测试帧提案

- 恰好 **1 帧**，AF_PACKET raw frame，经 `eth0`、queue 0 发送。
- Ethernet frame 长度：**1514 bytes（14-byte Ethernet header + 1500-byte payload；不含 FCS）**，标准 MTU 内；较 N8-5 的 64-byte 帧提供约 12 µs 的 1Gbps 线速发送窗口，便于 1 µs 采样。
- 目的 MAC：broadcast；源 MAC：当次运行接口 MAC；EtherType：`0x88b5`；payload 含唯一 marker `N87M`、sequence=1，其余为固定可复现填充。
- 不配置 IP，不触发 ARP/DHCP，不建立连接；对局域网的影响仅为一个可被同网段设备看到的广播测试帧。可由 iMac 同步抓取唯一 marker，作为独立外部观察。

#### 安全与执行门槛

此方案目前只是研究提案，**尚未执行、尚未构建探针内核、未烧录 TF、未重启设备、未发送任何新帧**。实际执行前必须由用户明确批准该 one-shot frame 及探针内核准备；后续若需要写入 SU08G TF/重启，还需单独确认操作步骤。SN64G TF、eMMC 和现有服务不触碰。

**预期判别：**
- `TE=0` 或 `ST=0`：回到 MAC/DMA enable 状态；
- `TE=1, ST=1`，但 MTL FIFO 状态不推进：聚焦 q0 MTL TX queue/FIFO 配置或 DMA→MTL 交接；
- MTL TX FIFO 有活动而 `TPESTS` 始终无活动：聚焦 MTL→GMII TX protocol engine；
- `TPESTS=1` 且 TX control 状态推进，但 iMac 仍未捕获唯一 marker：软件可见 MAC TX engine 已运行，剩余边界收敛到 GMII/RGMII 输出及后续物理路径（不以此单独宣称 PHY MDI 波形已验证）。


### 6.18 N8-7 one-shot 探针源码落点与可行性复核（2026-12-06）

本节只审查固定 6.18.63 源码中的插桩位置与寄存器访问路径；未修改源码、未构建、未读取 Panther 设备、未发帧。

#### A. TX 提交后采样点

源码调用顺序已确认：
1. `stmmac_xmit()` 完成 DMA mapping、descriptor 填充、设置 OWN、更新 `cur_tx`；
2. 调用 `stmmac_enable_dma_transmission()`；
3. 调用 `stmmac_flush_tx_descriptors()`；
4. `stmmac_flush_tx_descriptors()` 执行 `wmb()`，再调用 `stmmac_set_queue_tx_tail_ptr()`；
5. `stmmac_set_queue_tx_tail_ptr()` 计算 tail DMA 地址并调用 DWMAC4 `set_tx_tail_ptr` callback。

因此，**帧特征匹配后，在 `stmmac_flush_tx_descriptors()` 返回点采样，才是确定 tail-pointer doorbell 已执行后的正确窗口起点**。不能把 OWN 设置或 `stmmac_enable_dma_transmission()` 调用本身当作 tail 已提交。

#### B. descriptor completion 采样点

`stmmac_tx_clean()` 在读取 descriptor status、确认 OWN 已清零后进入 reclaim；单段 AF_PACKET 帧的 skb 指针仍在该 descriptor 的 `tx_skbuff[entry]` 中，且在 `dev_consume_skb_any(skb)` 之前可检查唯一 payload marker。因此可在该处识别同一目标 skb，并在释放 skb 前记录 completion 时的：
- descriptor status / TX error bits；
- GMAC_CONFIG.TE；
- DMA q0 TX_CONTROL.ST；
- q0 MTL TX operation-mode；
- q0 MTL TX debug。

该 hook 不需要等待轮询，也不需要新增第二帧。这里的 descriptor completion 只表示 DMA 已归还 descriptor/buffer 使用权，不等于 GMII/RGMII 已完成整帧发送。若目标 skb 未到达 `stmmac_tx_clean()`，则应明确记录“没有观察到 descriptor completion hook”，不能伪造 completion 后快照。

#### C. 精确匹配与失败路径

探针必须只对一个明确 marker 的 AF_PACKET skb 生效（EtherType 0x88b5 + payload marker N87M + sequence 1），其余流量完全不采样。还应为目标 skb 保留以下分支结果：
- `stmmac_xmit()` 入口匹配；
- DMA mapping / descriptor preparation 成功；
- OWN handoff；
- tail-pointer callback 已执行；
- 若在 `dma_map_err` / max-SDU drop / TX busy 分支退出，记录对应原因；
- descriptor completion / reclaim（若发生）。

这样才能避免只看到“没有 GMII 活动”却不知道目标帧是否真正到达 DMA/doorbell 的歧义。N8-5 已验证过的帧路径不重复；新探针的价值在于把 GMII/MTL 采样与单帧身份关联。

#### D. 采样可行性与限制

- GMAC_CONFIG、DMA q0 TX_CONTROL、MTL q0 TX operation-mode、MTL q0 TX debug、GMAC_DEBUG 在固定源码中均由驱动通过 `readl()` 读取；本方案只读，不写这些寄存器。
- MTL channel 地址应使用当前平台 `dwmac4_addrs` / 驱动地址 helper 解析，不在探针中硬编码 `0x0d08`；q0 的默认宏偏移虽为 0x0d08，但 DWMAC510 地址结构可能重映射。
- 帧窗口内的目标节奏为约 1 µs、最多 20 次采样，属于短时 busy-wait instrumentation，仍会增加一次 TX callback 的 CPU 占用/发送延迟；必须只对唯一 marker 启用，不能变成常驻轮询。每个样本必须同时记录 `ktime_get_ns()` 时间戳和真实相邻采样间隔，不能假定调度/中断干扰下仍严格每 1 µs 执行。
- 1514-byte MAC frame 在 1Gbps 下线速序列化时间约 12.1 µs（不含 preamble/IFG），比 N8-5 的 64-byte 帧提供更长的状态可见窗口；但 1 µs 轮询仍可能错过短暂状态，阴性结果不能绝对证明 TPESTS 从未置位。
- `stmmac_xmit()` 与 NAPI `stmmac_tx_clean()` 可能在不同 CPU 上并行运行；目标 skb marker、queue/descriptor identity 与 one-shot state 必须用原子状态或受保护的 per-queue 记录关联，避免重复/错配快照。采样循环不应在每个样本上 printk，先写入有界内存缓冲区，窗口结束后再输出。
- `TPESTS=1` / MTL FIFO active 只证明 MAC 内部状态机采样时活动，不证明 RGMII pad 上一定出现正确电气波形，也不证明 PHY MDI 发射。反之，20 µs 内未采到活动也不能单独证明引擎从未活动，需结合每样本时间戳、MTL FIFO 状态、TXPAUSED 和 descriptor status 解读。
- completion hook 的快照发生在帧发送完成之后，只能回答“完成后配置是否仍在”，不能替代 tail-pointer 后的短窗口采样。

#### E. 当前决策门

源码落点可行，但该方案仍需独立授权：先批准 one-shot instrumentation 内核准备，再单独批准 SU08G TF 写入/启动，最后在发出唯一一帧前再次确认。当前仍为 **提案 / 未构建 / 未写卡 / 未重启 / 未发帧**；SN64G TF、eMMC 和现有服务均不触碰。


### 6.19 TX 帧完整性报告的结论范围复核（2026-12-06）

重新逐句审查原始报告后，收窄其 §3.5 的两处过强表述：
- PC `ReceivedPacketErrors` / `ReceivedDiscardedPackets` 为零，不能证明 FCS 后的 RGMII/PHY/MDI 错误不存在；Realtek USB GbE/NDIS 是否完整上报 CRC 错误未经独立坏帧注入验证。
- “信号根本没有到达 PC 网卡物理层”不是现有统计能推出的结论。对端只证明没有报告接收到目标广播突发，不能区分 PHY/MAC 丢弃、驱动计数缺失或物理信号未到达。
- 593,032 frame / 37,954,048 bytes（64 bytes/frame）证明板上 MAC MMC 的帧数/长度计数与发帧数吻合；它不是逐帧 payload hash、good-only 计数或 wire capture。
- 若错误 payload 仍保留有效广播目的地址与帧边界，且 MAC 对该内容生成有效 FCS，对端应接收并计入广播统计；该特定假设受到强烈反证。但目的地址/长度/边界错误及 FCS 后线路错误仍未排除。

后续引用统一采用修正结论：**对端没有报告收到目标广播帧；板上 MAC MMC 记录了匹配的帧数与长度；MAC 输出至对端接收链路之间的具体故障边界仍未知。**


---

## 6.20 N8-7 实施计划 V2：单帧 TX 断点定位（2026-12-06，当前执行基线）

> **本节取代 §1、§3.7、§4、§5 中“不得新增测试帧 / 不构建 / 不部署”的旧阶段限制。** 用户已澄清：并未禁止有价值的新测试帧或软件实机验证；限制对象是没有必要、黄金基线已能排除的重复硬件测试。N8-7 可以在不做物理仪器测量、不改 PHY/时钟/EEE/寄存器配置的前提下，进行一次有明确诊断价值的软件 one-shot TX。旧文字保留为历史决策，不再作为当前 N8-7 的执行禁令。

### 6.20.1 目标

N8-7 的完成标准不是“探针运行成功”，而是确定目标帧在 TX 路径上**最后一个有正向证据的边界**，以及下一个边界是否有证据接收/推进。路径边界为：驱动入口 → DMA mapping/descriptor/OWN → q0 tail doorbell → descriptor completion/reclaim → q0 MTL TX FIFO → GMAC TX protocol engine/GMII 状态 → MMC 统计 → PHY 只读状态上下文 → iMac 对端抓包。

N7/N8-5 已有的 descriptor、tail-pointer、completion/reclaim、TE、MMC 聚合记账和 PHY link-up 证据必须作为历史证据引用，不能伪装成 N8-7 同一帧的同步观测。N8-7 新帧数据单独编号、独立记录。

### 6.20.2 七组逻辑探针 V2

| 组 | 位置/数据 | 实施要求 | 要回答的问题 |
|---|---|---|---|
| G1 帧身份 | stmmac_xmit() 入口匹配 EtherType 0x88b5、payload marker N87M、sequence；记录 skb/queue/len/time | 唯一帧关联；不能仅按长度或广播地址匹配 | 目标帧是否进入驱动 |
| G2 提交/doorbell | descriptor DMA addr/len/status、OWN handoff、q0 TX tail pointer 写入及 readback、DMA channel ST/状态 | 复用已审查 hook；区分 optional enable_dma_transmission callback 的 -EINVAL 与 mapping failure | DMA 是否接管目标帧、doorbell 是否提交 |
| G3 completion/reclaim | stmmac_tx_clean() 中 marker 对应 descriptor writeback、OWN/LAST/ERROR_SUMMARY、skb reclaim | 按固定版本 descriptor 定义解码并保留原始值；OWN 清零不等于 GMII 发帧成功 | DMA 是否完成并归还该帧 buffer |
| G4 MTL→GMII 时间窗 | tail-pointer 写入后采样 q0 MTL_TX_OPERATION_MODE、MTL_CHAN_TX_DEBUG、GMAC_DEBUG、必要的 GMAC_CONFIG/DMA q0 状态 | 最多 20 个样本、目标约 1µs；记录真实 monotonic 时间戳和实际间隔；预分配内存缓冲；MTL 地址经平台 helper 获取，禁止硬编码 | FIFO 是否推进、GMAC TX protocol engine 是否出现活动/停滞 |
| G5 MAC MMC | TX good+bad/good-only frames、octets、underflow/carrier 等可用计数的前后差值 | 纳入 MMC RESET_ON_READ；不得在 hot path 随意读硬件计数器或重复调用造成计数消费；优先使用驱动已累计统计并串行化唯一快照 | MAC 统计将帧计入何种类别 |
| G6 PHY 状态上下文 | 复用 N87 已有 1Gbps/Full、carrier/link-up 记录；必要时只用现有受支持只读接口 | 不写 MDIO/PHY/vendor page selector，不 reset、不切换 EEE/速率/双工；无安全接口则不采集 | PHY 状态是否变化；link-up 不等于收到目标帧 |
| G7 对端抓包 | iMac 同步抓取唯一 N87M marker、sequence、EtherType、长度和源/目的地址 | 发送前启动 capture，发送后停止；记录接口、过滤器、capture drop/统计和 pcap SHA256 | 目标帧是否抵达对端抓包点 |

七组是逻辑证据组，不是源码插桩点数量。G4 为核心新增探针；G1/G2/G3 复用并补强现有 N7/N8-5 的关联语义。G6 以既有 N87 link-up 证据为主，不为凑组数重复读取 PHY。

### 6.20.3 帧与发送行为

- 单次、人工显式触发 one-shot；工具默认 check-only / 不发送，只有唯一明确的 send-once 参数可发一帧。
- 帧格式固定为单个 1514-byte Ethernet frame（不含 FCS）：bytes 0–5 广播目的地址，6–11 为 eth0 当前源 MAC，12–13 为 EtherType `0x88b5`，14–17 为 ASCII `N87M`，18–21 固定为 `00 00 00 00`，22–25 为 big-endian sequence `00 00 00 01`，26–1513 为确定性填充。sender、内核 matcher、iMac filter 必须使用同一偏移定义。
- 禁止循环、自动重试、DHCP、ARP、IP 配置和后台自动发送。
- 发送前检查 eth0 已处于 N87 记录的 1Gbps/Full link-up 状态；若不满足则退出，不主动改变接口/PHY 状态。
- iMac 必须先开始 capture；capture 未就绪不得触发发送。只允许一次 send call；sendto 返回值、工具退出码、pcap 结果分别记录。
- 不做示波器、逻辑分析仪、RGMII/MDI 波形或电气测量；不触碰 SN64G/eMMC，不修改现有服务。

### 6.20.4 时间关联与探针抗扰动

- 所有软件事件使用同一 monotonic clock 域，输出 ns/us 时间戳、CPU、queue、descriptor index、skb/marker 关联键。
- G4 在实际 tail-pointer doorbell 返回后立即开始；completion 独立记录，不假设一定落在 20µs 窗口内。
- 热路径只做 marker 判断、固定长度结构写入预分配 per-queue 缓冲；禁止 printk、动态分配、sleep、workqueue 调度和用户态读取。
- 处理并发：目标 marker 仅一个；关联状态需有明确生命周期与并发保护；不能仅用 skb 指针跨越释放后引用。
- 记录 buffer capacity/written/overrun/dropped；若有丢失，阴性结论降为 inconclusive。
- 1µs 是目标采样间隔而非保证值；以实际时间戳为准。没有观察到 TPESTS/FIFO 活动不能单独证明硬件从未活动。

### 6.20.5 根因分支判定

| 观测组合 | 优先定位 |
|---|---|
| G1 命中，G2 mapping/OWN/doorbell 不完整 | STMMAC skb/DMA mapping/descriptor 提交路径 |
| G2 完整，G3 未完成或出现 writeback error | DMA fetch/completion/descriptor 状态路径 |
| G3 completion/reclaim 正常，G4 FIFO 无推进证据 | DMA→MTL 交付、MTL queue/FIFO 条件 |
| G4 FIFO 有活动但 GMAC TPESTS/GMII 状态无推进，且采样完整 | MTL→GMAC TX protocol engine 软件可见边界；不能直接推断电气故障 |
| G4 有 TX engine 活动、G5 good-only 增加但 G7 未收到 | MAC 统计之后至对端捕获点之间；PHY link-up 不足以进一步细分 |
| G5 仅 GB 增加、good-only 未增加或错误计数变化 | 先核实 MMC 累计/RESET_ON_READ 语义，再判断 MAC frame classification/error |
| G7 收到完全匹配帧 | 本次 TX 路径端到端通过；再比较原故障条件，不宣布历史问题自动解决 |

任何单一寄存器、descriptor OWN 清零、MMC aggregate 增长或对端未捕获，都不能独自给出超出其观测边界的结论。

### 6.20.6 仓库实施任务

**A. 源码核验（先做）**
- 固定 6.18.63 G5-A2 实际源码/补丁基线，定位 stmmac_xmit()、stmmac_flush_tx_descriptors()、stmmac_tx_clean() 和 DWMAC4 MTL address helper。
- 核对 GMAC_DEBUG/TPESTS、MTL TX DEBUG/operation mode、DMA TX_CONTROL 位定义与访问副作用。
- 复核 G4 q0 地址计算、寄存器访问和时序。
- 检查 MMC RESET_ON_READ 与驱动累计统计调用路径，禁止破坏现有统计。

**B. 实现**
- 新增 N8-7 one-shot probe patch/source，严格 marker gating。
- 新增 one-shot sender（check-only 默认、显式 send-once）。
- 新增 trace/log parser：按 marker/queue/descriptor/time 关联 G1–G6。
- 新增 iMac capture/filter/结果核验说明（仓库只存脚本/命令和脱敏摘要，不存私人原始 pcap，除非另行确认）。
- 新增 manifest：kernel/source identity、DTB identity、probe version、frame definition、probe groups、safety policy、artifact checksum。

**C. CI 静态验收**
- 验证 patch 只作用于目标 STMMAC/DWMAC4 路径。
- 验证唯一 marker gating、固定容量 buffer、无 printk/sleep/动态分配/循环发送。
- 验证默认不发送，只有显式 send-once 路径。
- 验证无 DHCP/ARP/IP 配置、PHY/MDIO/EEE/GRF/CRU/PMIC/IO-domain 写操作、无 devmem。
- 验证 sender、probe matcher、iMac filter 的 EtherType/marker/sequence/长度一致。
- 验证 manifest、checksums、包内 README 和 artifact 内容。
- CI PASS 只代表构建/静态检查通过，不代表 Panther 实机测试通过。

**D. 实机执行**
- 先在 iMac 启动 capture；确认过滤器和接口正确。
- 在 SU08G N87 Debian 环境人工执行 check-only，再由操作人员显式执行一次 send-once。
- 采集 sender stdout/stderr、probe trace、前后统计和 pcap；不重启、不写 eMMC、不修改 PHY/EEE/时钟。
- 若探针要求启动新内核，必须在测试说明中单列影响；不自动写卡或部署。

**E. 结论交付**
- N8-7 单帧完整时间线；
- 每组探针 PASS/FAIL/UNKNOWN/INCONCLUSIVE；
- 最后一个正向证据边界和第一个缺失/异常边界；
- 根因候选按证据强度排序；
- 若仍无法区分 GMAC 输出与 PHY 输入，明确软件观测边界，不以软件状态冒充物理测量。

### 6.20.7 当前状态与后继对话接续点

- [x] 用户澄清：允许有价值的新测试帧和软件实机验证；不安排重复硬件/物理测量。
- [x] N8-7 V2 七组探针逻辑与单帧判定树已形成。
- [ ] 固定源码树、补丁基线和仓库当前分支/HEAD。
- [ ] 完成寄存器 helper/字段/副作用二次核验。
- [ ] 完成 G1–G6 插桩与 sender/parser/capture 协作工具。
- [ ] 完成 CI 静态安全检查与 PREPARE-ONLY artifact。
- [ ] 人工触发 SU08G 上唯一 one-shot，并由 iMac 同步抓包。
- [ ] 生成 N8-7 根因定位报告并更新主路线图。

**后继对话第一任务：** 先读取本节与报告索引，检查仓库最新 HEAD 和当前工作分支，再从 A（源码核验）继续；不要重新讨论是否允许测试帧，不要重跑 N7/N8-2/N8-3/N8-5，不要重复 N8-6 的 DT/pinctrl/clock 审计。当前尚未声称 N8-7 probe 已实现、CI 已通过或实机测试已完成。


---

## 6.21 N8-7A：固定 6.18.63 源码 TX hook 与寄存器定义复核（2026-12-06）

### 6.21.1 本次核验基线与证据等级

本次从仓库 G5-A2 PREPARE-ONLY workflow 的 manifest 读取到：
- kernel source repository：`ophub/linux-6.18.y`
- kernel source commit：`aee4e352a15d636cbc484f56819c6e59474dfd9ff`
- G5-A2 Image SHA256：`97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`
- kernel config SHA256：`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`
- G5-A2 DTB SHA256：`5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0`

本次直接读取并检查了上述固定源码 commit 的：
- `drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`（blob `d96ab66401ba90535c18674ac69e0c248ac14249`）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_descs.c`（blob `c6a8f8d73501504319da30cfe7b9b20f911fd222`）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4.h`（blob `696846531229570fe301e59e98afea7efb7da782`）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_dma.h`（本次读取的固定 commit 文件）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_dma.c`（blob `14ac3f0e51f779e63ffcf785e4b2015cde3b8040`）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c`（blob `259e2ebed8c14dfdb9318da9be03c5f1dc9b1284`）
- `drivers/net/ethernet/stmicro/stmmac/stmmac.h`（blob `b76acfe0d958be6ffbca54374dfa9981590a8c14`）

以上是**固定源代码层核验**。尚未把 G5-A2 Image 的完整构建输入、所有额外 patch、最终 .config 与源码树逐项复现；因此不能把这些源码检查误称为独立可复现的完整构建审计。后续实施前仍须从 G5-A2 构建记录/工件核对补丁集合和构建配置。

### 6.21.2 TX 主路径的源码事实

固定版本 `stmmac_xmit()` 的普通线性 skb 路径已确认：
1. 读取 queue mapping；对普通线性 skb 执行 `dma_map_single(..., DMA_TO_DEVICE)` 并检查 `dma_mapping_error()`；
2. 将 DMA address/length 写入 TX bookkeeping 和 descriptor；
3. 设置 descriptor 内容与 LAST 状态；
4. 将 skb 指针放入 `tx_q->tx_skbuff[entry]`（skb 保存在该帧最后一个 descriptor 对应槽位；单 descriptor 测试帧即该 descriptor）；
5. 更新 `tx_q->cur_tx` 和提交侧统计；
6. `stmmac_set_tx_owner(priv, first_desc)`；
7. `stmmac_enable_dma_transmission()`；
8. `stmmac_flush_tx_descriptors()`；
9. 启动 TX clean timer 并返回 `NETDEV_TX_OK`。

两个 silent-drop 分支仍必须由 G1/G2 覆盖：DMA mapping failure 和 EST max-SDU drop 均可释放 skb 并返回 `NETDEV_TX_OK`。不能仅用 netdev callback 返回值判定已提交。

`stmmac_flush_tx_descriptors()` 的实际函数体只有：
- `wmb()`；
- `stmmac_set_queue_tx_tail_ptr(priv, tx_q, queue, tx_q->cur_tx)`。

`stmmac_set_queue_tx_tail_ptr()` 以 `tx_q->dma_tx_phy + index * stmmac_get_tx_desc_size()` 计算 tail address，再调用硬件 callback。对 Panther 0x51 / `dwmac410_dma_ops`，N8-2-R 已确认 per-packet doorbell 是 DWMAC4 TX tail-pointer callback；不能把 generic `enable_dma_transmission` 当成独立的第二个 doorbell。

### 6.21.3 Completion 的正确关联位置

固定版本 `stmmac_tx_clean()`：
- 先从 `tx_q->tx_skbuff[entry]` 取得该 descriptor 关联的 skb；
- 调用 `stmmac_tx_status()` 读取 descriptor status；
- OWN 仍置位时退出本轮 clean；
- OWN 清零后执行 `dma_rmb()`；
- 再处理 last-segment/error 状态；
- DMA unmap、descriptor 清理，最后 `dev_consume_skb_any(skb)` 并清空 skb slot。

因此 G3 最可靠的插入点是 **OWN 清零且 `dma_rmb()` 已执行之后、DMA unmap/descriptor 清理和 skb consume 之前**。在该点对仍存活的 skb 重新匹配 marker，可避免跨越 skb 释放生命周期保存裸指针。单 descriptor 的 1514-byte 目标帧是首轮关联条件；若实际 sender 产生非线性 skb/多 descriptor，必须先记录并扩展关联，不能假设单 descriptor。

### 6.21.4 G4 寄存器字段与地址 helper

固定版本源码定义：
- `GMAC_DEBUG` offset `0x114`；
- `GMAC_DEBUG_TPESTS` bit 16；
- `GMAC_DEBUG_TFCSTS_MASK` bits 18:17（IDLE/WAIT/GEN_PAUSE/XFER）；
- MTL qx TX channel base 由 `mtl_chanx_base_addr(addrs, q)` 计算；有 platform `dwmac4_addrs` 时使用 `addrs->mtl_chan + q * addrs->mtl_chan_offset`，无 platform override 才使用默认常量；
- `MTL_CHAN_TX_DEBUG(addrs, q)` 为该 channel base + `0x8`；
- TX debug 的 `MTL_DEBUG_TXFSTS`、`MTL_DEBUG_TRCSTS_MASK`、`MTL_DEBUG_TXPAUSED` 分别表示 FIFO 非空、TX FIFO 控制器状态和队列 pause 状态；
- q0 DMA TX control 的地址由 `DMA_CHAN_TX_CONTROL(priv->plat->dwmac4_addrs, 0)` 计算，ST 为 bit 0；DMA channel status 位于另一寄存器，不应把中断状态寄存器当普通状态寄存器无条件采样。

`dwmac4_debug()` 既有实现使用 `readl()` 读取各 active TX queue 的 MTL TX DEBUG 和 `GMAC_DEBUG`，并把瞬时状态折算成 ethtool 累计统计。该事实支持这些 debug register 可被驱动只读采样；但它不证明所有寄存器在任意芯片版本均无副作用，也不替代 Panther 运行态地址核对。不得读取/写入 MMC RESET_ON_READ 计数器来填补 G5。

### 6.21.5 对 V2 探针方案的具体修订

1. G1 marker 匹配应在 `stmmac_xmit()` 内完成，建议仅检查 skb 线性头部中 EtherType + 固定 marker/sequence；检查 skb headlen/数据边界，不能无条件解引用 payload。目标 sender 必须保证 marker 位于固定、明确的 payload offset。
2. G2 记录应覆盖 DMA map 成功/失败、skb buffer DMA 地址/长度、TX ring `dma_tx_phy`、descriptor size/index/address/length/control、OWN handoff、推进后的 `cur_tx`、64-bit Tail 计算值及最终 u32 Tail 参数；同时记录 `stmmac_enable_dma_transmission()` 与 `stmmac_set_tx_tail_ptr()` wrapper 的返回值。前者的 `-EINVAL` 表示可选 callback 缺失，不等同 DMA mapping failure；Panther 实际 per-packet doorbell 是 DWMAC4 TX tail-pointer callback。
3. G3 marker 应在 `stmmac_tx_clean()` 的 OWN-clear + `dma_rmb()` 后、skb consume 前重新匹配；不要以 skb 指针作为释放后的跨阶段 cookie。
4. G4 采样应位于普通 skb 的 `stmmac_xmit()` 路径中，紧接 `stmmac_flush_tx_descriptors(priv, queue)` 返回之后、`stmmac_tx_timer_arm()` 之前。该位置紧邻 tail-pointer callback 返回，同时保留当前 skb 的 marker 关联；不要把采样放进所有 XDP/XSK 共用的 flush helper，除非明确传递 marker 上下文。
5. G4 只读集合暂定 GMAC_CONFIG、DMA q0 TX_CONTROL、MTL q0 TX operation mode、MTL q0 TX DEBUG、GMAC_DEBUG。地址必须来自当前 platform `dwmac4_addrs` helper；禁止硬编码 `0x0d08` 或默认 DMA offset。
6. G4 20 个样本/约 1µs 的目标仍是待评估设计，不是既定可实现的实时保证。必须测量代码路径自身耗时和实际 sample interval；若 20 轮 MMIO 读取明显延长 `ndo_start_xmit`，应减少寄存器组/样本数或改成可控短 burst，而不是为了满足计划数字强行 busy-wait。首轮不加入 `udelay()` / `ndelay()` 来人为制造间隔。
7. G5 不通过 `ethtool -S` 重读 RESET_ON_READ MMC 硬件计数器。先评估驱动已经累计的 software stats 与一次性读取的可用性；good-only MMC 若不能无副作用读取，标 UNKNOWN，不得为凑齐探针而消费全局计数。
8. G6 复用 N87 已确认的 1Gbps/Full link-up 证据，不在 one-shot 热路径读取 PHY/MDIO。
9. G7 iMac capture 是独立对端证据；capture 先启动，帧只发送一次，未捕获不能推导“PHY 未收到”。

### 6.21.6 当前实施判断

- [x] 已从 G5-A2 workflow manifest 固定上游 kernel source commit、Image/config/DTB SHA256。
- [x] 已直接核对固定源码的 xmit、flush、tx_clean、descriptor status、GMAC_DEBUG/MTL TX DEBUG 与 DMA address helper。
- [x] 已明确 G3 的 skb 生命周期安全位置。
- [x] 已把 G4 采样起点收敛到 tail-pointer callback 返回后，并明确不能硬编码 MTL/DMA 地址。
- [x] 已发现 G4 20×多寄存器 MMIO burst 的时序扰动需要先量化，不应直接按 1µs busy-wait 实现。
- [x] 已核对 G5-A2 六个基础/诊断补丁、N8-5 P2/P3 追加补丁、最终 `.config` 与两代 instrumented Image 的构建链；P2/P3 运行证据按各自 Image 分开归档。
- [ ] 评估运行时 tracepoint 可用性与 trace buffer 配置；不以 `System.map` 中存在 local symbol 推断 kprobe 一定可用。
- [ ] 完成最小 N8-7 tracepoint patch 设计审查，再决定唯一一次完整内核构建。
- [x] 已核对 `struct dwmac4_addrs` 定义、`stmmac_plat_dat_alloc()` 的零初始化，以及 Panther `dwmac-rk.c` 未赋值该字段；固定源码静态路径为 NULL/default helper 分支。
- [ ] Panther 运行时指针值与 MMIO 实际读取结果仍未采集；本轮不做硬件寄存器读取。
- [ ] 检查目标内核运行时 kprobe/static symbol 可用性；不假定 static `stmmac_xmit` / `stmmac_tx_clean` 能被按符号名探测。
- [ ] 完成最小诊断 tracepoint patch 设计审查，再决定是否需要新内核构建。
- [ ] sender/parser/iMac capture 工具实现与 CI 静态验收。

**结论：** N8-7A 已把固定源码 TX 主链、寄存器 helper 和 G5-A2/N8-5 构建输入链核对到函数与 artifact 级。G5-A2 六个补丁、功能配置及 N8-5 P2/P3 两代 Image 已建立可追溯关系；Panther 运行时地址值与 MMIO 读数仍 unknown。当前不应直接用 kprobe 方案强行实现所有组，也不应直接把 20×MMIO 采样写进 TX 热路径。下一步审查最小 tracepoint 事件、marker 生命周期、队列并发和 bounded G4 采样设计。未修改内核源码、未构建新 Image、未操作 Panther、未写 SU08G/eMMC、未发送测试帧。


### 6.21.7 G2 / G4 Tail 地址与寄存器映射静态审查（2026-12-06）

本节仅依据固定源码 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f` 和仓库已有 N8-5 记录进行静态复核；不代表本轮重新发送数据帧或读取 Panther 寄存器。

#### G2：descriptor ring 与 Tail 地址计算

固定源码 `stmmac_get_tx_desc_size()` 按模式返回：
- 普通 `struct dma_desc`：4 个 32-bit word，即 16 bytes；
- `struct dma_extended_desc`：8 个 32-bit word，即 32 bytes；
- TBS `struct dma_edesc`：8 个 32-bit word，即 32 bytes。

TX descriptor ring 由 `dma_alloc_coherent()` 分配，DMA 基址保存在 `tx_q->dma_tx_phy`（类型 `dma_addr_t`）。skb 数据 buffer 则由 `dma_map_single()` 映射；两者不可混为同一个 DMA 地址。

`stmmac_set_queue_tx_tail_ptr()` 的真实计算是：

```c
desc_size = stmmac_get_tx_desc_size(priv, tx_q);
tx_tail_addr = tx_q->dma_tx_phy + index * desc_size;
stmmac_set_tx_tail_ptr(priv, priv->ioaddr, tx_tail_addr, chan);
```

`tx_tail_addr` 的局部类型是 `u32`，而 ring 基址是 `dma_addr_t`。G2 必须记录完整 64-bit ring 基址与计算结果、最终 u32 参数及其高位，显式检查是否发生截断；不能仅凭 32-bit MMIO readback 推断完整 DMA 地址。

普通 skb 单 descriptor 路径先推进 `cur_tx` 到下一个空闲 descriptor，再完成 OWN handoff、调用可选 DMA-enable callback，随后执行 `wmb()` 并写 TX tail pointer。因此，帧使用 descriptor index 0 时，提交后的 Tail index 应为 1；Tail 指向下一个可用 descriptor，而不是刚提交的 descriptor。

`hwif.h` 中 `stmmac_set_tx_tail_ptr()` 通过 `stmmac_do_void_callback` 包装 void callback：callback 存在并被调用时返回 0，不存在时返回 `-EINVAL`。因此 N8-5 patch 中将 wrapper 返回值保存为 `ret` 是合法的；不能把底层 `dwmac4_set_tx_tail_ptr()` 的 void 返回类型与 wrapper 的 int 返回值混淆。

已有 N8-5 P2 记录中的 ring Tail 基址 `0xe0182000` 与 index 1 的 `0xe0182010` 相差 `0x10`，与普通 16-byte descriptor 相符。已有 P1 的 `0xde607000` 是 skb buffer DMA 地址，不是 TX ring 基址。该记录是既有运行证据，本轮没有重测。

G2 静态结论：**地址公式、descriptor size 分支、cur_tx 语义及 callback 返回值语义均已核实**。尚未通过本轮实机读取重新确认 DMA ring 高位或当前运行 descriptor mode。mapping failure 与 EST max-SDU drop 均可能释放 skb 并返回 `NETDEV_TX_OK`，故发送函数返回值不能作为提交成功证据。

#### G4：Panther q0 寄存器地址

`struct dwmac4_addrs` 允许平台覆盖 DMA/MTL base 与 stride。固定源码中：
- `stmmac_plat_dat_alloc()` 使用 `devm_kzalloc()`；
- Panther Rockchip glue `dwmac-rk.c` 未给 `plat_dat->dwmac4_addrs` 赋值；
- 因而该固定源码静态路径使用 NULL/default helper 分支。

默认 helper 计算：
- DMA channel base：`0x1100 + channel * 0x80`；
- MTL channel base：`0x0d00 + queue * 0x40`；
- TX_CONTROL：DMA channel base + `0x04`；
- TX_END_ADDR：DMA channel base + `0x20`；
- MTL TX DEBUG：MTL channel base + `0x08`。

因此 q0 静态地址为：

| 寄存器 | q0 offset | 计算依据 |
|---|---:|---|
| GMAC_CONFIG | `0x0000` | 固定 MAC register |
| DMA q0 TX_CONTROL | `0x1104` | `0x1100 + 0x04` |
| DMA q0 TX_END_ADDR | `0x1120` | `0x1100 + 0x20` |
| MTL q0 TX operation mode | `0x0d00` | `0x0d00 + 0 * 0x40` |
| MTL q0 TX DEBUG | `0x0d08` | `0x0d00 + 0x08` |
| GMAC_DEBUG | `0x0114` | 固定 MAC register |

`dwmac4_set_tx_tail_ptr()` 最终执行 `writel(tail_ptr, ioaddr + DMA_CHAN_TX_END_ADDR(dwmac4_addrs, chan))`。探针必须复用 `DMA_CHAN_TX_CONTROL()`、`DMA_CHAN_TX_END_ADDR()`、`MTL_CHAN_TX_OP_MODE()`、`MTL_CHAN_TX_DEBUG()` 等 helper；上表用于静态审查和 CI 断言，不得将这些默认常量直接写死为探针地址。

G4 采样集合为 GMAC_CONFIG、DMA q0 TX_CONTROL、MTL q0 TX operation mode、MTL q0 TX DEBUG、GMAC_DEBUG。采样只使用 `readl()`，不写寄存器。既有 `dwmac4_debug()` 已通过 `readl()` 读取 MTL TX DEBUG 与 GMAC_DEBUG；这支持只读采样路径的源码合理性，但不替代芯片手册对所有寄存器副作用的最终确认。

#### G2/G4 插桩约束

1. G2 只关联唯一 N87M marker；记录 ring base、buffer DMA、descriptor、OWN、cur_tx、Tail 64-bit 计算值和 callback 结果。
2. 不沿用 N8-5 对所有 q0 Tail/START 事件无条件输出的方式；N8-7 必须 marker-gated，且不得在 TX 热路径使用 `trace_printk()`、动态分配、sleep 或 printk。
3. G4 在普通 skb 的 `stmmac_xmit()` 中，于 flush 返回后、clean timer arm 前采样，以保留 skb marker 上下文；不修改公共 flush helper 的参数。
4. G4 20 个样本及约 1µs 间隔仍是目标，不是实时保证。记录 monotonic 时间戳、真实样本间隔和整个 burst 耗时；不使用 `udelay()`/`ndelay()` 强行制造间隔。
5. G4 地址运行时值、G2 DMA 高位和 burst 实际扰动均标记为 UNKNOWN，等待后续受控的软件验证；本轮不触发硬件操作。

### 6.21.8 静态审查工作流与本轮边界

新增手动触发的 N8-7 G2/G4 fixed-source audit workflow。该 workflow 拉取固定 Linux 源码 commit，重建并校验 G5-A2 六个补丁及 N8-5 P2/P3 两个追加补丁的 SHA256，再对冻结 overlay 执行 apply/check，最后分别检查基础源码与 overlay 中的 G2/G4 helper 契约。它不编译内核、不生成镜像、不下载 artifact、不写存储介质，也没有 push trigger。工作流尚未手动运行，不能宣称 CI PASS。

本轮仅更新审查报告与手动审查 workflow 定义；未修改 kernel patch、未构建 Image、未触发 Actions、未操作 Panther X2、未写入 SU08G/eMMC、未发送测试帧。后续在 G1–G6 插桩 patch 完成后，再将 N8-7 kernel overlay 接入单次 Etcher PREPARE-ONLY 打包流程，避免先做一次静态包、再做一次内核包造成重复构建。


### 6.21.9 G5-A2 / N8-5 构建输入闭环与旧探针可复用性审计（2026-12-06）

本节核对 G5-A2、N8-5 P2、N8-5 P3 三段构建定义及已保存 artifact；未重新构建 Image。

#### G5-A2 冻结构建
- Run `46799140824`，success；definition commit `39d4344a9c94b0150cc8c55179cd37989d8cef77`；artifact ID `15567506004`。
- Source commit `aee4e352a15d636cbc484f56819c6e59474dfd9ff`，kernel `6.18.63`。
- G5-A1 baseline Image SHA256：`97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`。
- G5-A2 diagnostic Image SHA256：`1aaae7756db1c2ae821c2cfcdab524b03c31e5db3c9a6ab09100730f63351696`。
- kernel.config SHA256：`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`，与 G5-A1 verified config 相同。
- G5-A2 source lock 固定 4 个 6.18.63 baseline patch + 2 个 G5-A2 patch。N8-5 P2/P3 workflow 从 definition commit 取回这 6 个 patch，并按 G5-A2 artifact 的 SOURCE-LOCK SHA256 校验后应用。
- G5-A2 artifact 内部 SHA256SUMS 本轮逐项验证通过。其冻结 G4-P1 DTB（SHA256 `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`）不是后续独立 G5-A2 MDIO/PHY DTB；PREPARE-ONLY packaging 使用的独立候选 DTB SHA256 为 `5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0`。

#### N8-5 P2 overlay
- Run `47337780315`，success；definition commit `6d9fdda858fc47518ee89b66bdc65694ec163b33`；artifact ID `15843492798`。
- manifest 固定相同 source commit、相同 kernel.config SHA256，kernel release `6.18.63+`。
- P2 Image SHA256：`a9f90aef96071e29f0c361b7711d739fe07421ba28f58b151896700184341ae0`；内层 package SHA256：`aa2e3e929032f668ef1aaac61a0ce1c25d753558389242472ff47e9a61668731`。
- 已有 P2 runtime report 对应 build timestamp `Fri Dec 4 13:07:39 UTC 2026`。64-byte N85T 单帧记录已包含 DMA mapping、OWN handoff、optional DMA callback `-22`、Tail callback `rc=0`、TX_END_ADDR 写入/读回一致和 `cur_tx=1`；不重测。

#### N8-5 P3 overlay
- Run `47462139578`，success；definition commit `5a18a8e553b0e8f0c53a850ddf8694185476c0f5`；artifact ID `15908796916`。
- 在 N8-5 P2 patch 后再应用 P3 descriptor completion patch；source commit/config SHA256 仍与 G5-A2 相同。
- P3 Image SHA256：`254d411a22825d154a9f2c12c55e449ed63cee35ea0c28ec4177d23c85ba0e0f`；内层 package SHA256：`b113af9866d864f431278f7b3b017d084d5dd80e03f572aacd67dc8fff6a9a0d`。
- P3 runtime report 对应另一 build timestamp `Sat Dec 5 01:52:20 UTC 2026`，不能与 P2 Image SHA 混为同一 Image。既有 P3 trace 已观察 OWN clear、LAST=1、ERROR_SUMMARY=0、descriptor words 和 reclaim；不重复 N8-5。

G5-A2、N8-5 P2、N8-5 P3 artifact 内部 SHA256SUMS 本轮均逐项验证通过。

#### 旧探针不能原样复用
1. N8-5 matcher 只识别 64-byte N85T sequence 1；N8-7 目标为 1514-byte N87M sequence 1。
2. P2 patch 有 11 个 `trace_printk()` 调用点；P3 patch 删除旧 P3 单行事件、增加 DMA-owned / descriptor / reclaim 三个事件，最终 P3 源码共 13 个 `trace_printk()` 调用点。与 N8-7 禁止 TX 热路径 printk 的要求冲突。
3. Tail callback/MMIO 记录以 q0 为条件，不以目标 marker 为条件；DMA start 记录也不是 marker-gated。
4. 旧 patch 没有同时输出完整 64-bit `dma_tx_phy + index * desc_size`、ring DMA base 和 descriptor size；仅有最终 u32 Tail 参数。N8-7 必须显式检查高位截断。
5. N8-5 已观察 Tail MMIO write/readback 和 ST/TE，但没有 MTL TX operation mode、MTL TX DEBUG、GMAC_DEBUG 的 G4 时间窗采样。
6. P3 的 OWN-clear + `dma_rmb()` 后 descriptor 读取位置可作为 G3 语义参考，但 N8-7 必须改为 N87M marker 和非 printk 事件输出。

#### 下一步
保留 G5-A2 六个补丁、固定源码 commit、功能配置及独立 DTB 输入，不重建 G5-A2。N8-5 P2/P3 仅作为历史运行证据和 G3 语义参考，不重跑，也不复制旧 trace_printk 插桩。下一步先审查 N8-7 tracepoint event schema、唯一 marker/one-shot 生命周期、TX queue 并发关联、Tail callback 返回值回传及 bounded G4 MMIO burst，再决定最终单次 Image 构建。

本节只完成构建链与旧探针适用边界审计；未构建内核、未运行 Actions、未操作 Panther X2/存储介质、未发送测试帧。


### 6.21.10 N8-7 最小 tracepoint 插桩设计审查（2026-12-06）

本节将 N8-5 实际 patch、固定源码调用图和 N8-7 V2 要求合并为实施设计。此处是设计冻结候选，不代表 patch 已实现或编译通过。

#### 1. 事件输出机制

G5-A2 `kernel.config` 已确认：
- `CONFIG_TRACEPOINTS=y`
- `CONFIG_TRACING=y`
- `CONFIG_EVENT_TRACING=y`
- `CONFIG_FTRACE=y`
- `CONFIG_DEBUG_FS=y`
- `CONFIG_FUNCTION_TRACER` 未启用

因此优先新增静态 trace event，不采用 kprobe，也不沿用 N8-5 的 `trace_printk()`。新增 `include/trace/events/stmmac.h`，定义：
- `stmmac_n87_tx`：G1/G2/G3 阶段、marker、queue、descriptor、DMA、Tail、callback 和 reclaim 字段；
- `stmmac_n87_g4`：sample index、`ktime_get_ns()` 和五个寄存器原始值。

在 `stmmac_main.c` 创建 tracepoint。仅当对应 event enabled 且 marker 命中时写入 trace ring buffer；不 printk、不动态分配、不 sleep、不 workqueue、不人为 delay。tracefs 每 CPU buffer 的 capacity、entries、overrun、dropped 由采集工具在发送前后读取并归档；发生丢失时，阴性结论为 inconclusive。

#### 2. G1 marker 和 one-shot 生命周期

- matcher 只复制/检查前 26 bytes，不复制整个 1514-byte skb；检查总长 1514、EtherType、N87M 和 sequence 1。
- matcher 还记录 `skb_headlen`、`data_len`、`nr_frags`、queue；不假设一定是单 descriptor。
- 在普通 `stmmac_xmit()` 入口识别 candidate；为避免 `NETDEV_TX_BUSY` 重试消耗 one-shot，只有通过 TX ring availability 检查后才用 per-device `atomic_t` claim。EST max-SDU drop 分支单独 claim 并记录 drop reason。
- G1 timestamp 在入口采集，event 可在 ring availability 检查后写出；mapping failure / max-SDU drop 必须有明确终止事件。
- per-device `atomic_t` 状态机：0=idle，G1 claim 0→1，mapping/drop/tail callback 失败时 1→3 terminal，G3 在 OWN-clear + `dma_rmb()` 后用 1→2 原子 claim completion；reclaim 记录只允许状态 2。这样并发队列或重复 marker 不会产生多个 G1/G3 归属。
- 不保存跨越 skb 生命周期的裸指针。G3 在 clean 阶段重新匹配 skb marker；只有状态仍为 1 的首个完成 skb 可以推进状态。

#### 3. G2 hook 和 callback 结果回传

固定源码中普通 skb 路径的关键位置：
- head buffer `dma_map_single()` 成功后；
- 每个 fragment `skb_frag_dma_map()` 成功后（如有）；
- descriptor 填充和 `stmmac_set_tx_owner()` 后；
- `stmmac_flush_tx_descriptors()` 返回后。

记录 buffer DMA 地址/长度、head/frags、first/last descriptor index、descriptor ring DMA base、descriptor size、descriptor DMA address、descriptor 原始控制字、OWN handoff、推进后的 `cur_tx`。

为获得实际 Tail callback wrapper 返回值：
- `stmmac_set_queue_tx_tail_ptr()` 从 `void` 改为返回 `int`，返回 `stmmac_set_tx_tail_ptr()` wrapper 结果；
- `stmmac_flush_tx_descriptors()` 从 `void` 改为返回该 `int`；
- 5 个现有调用点全部更新；XSK/TSO/XDP 等非目标调用忽略返回值，普通 skb 目标路径保存并记录。
- 普通 skb 路径在 flush 返回后、timer arm 前读取 Tail register readback；使用 `DMA_CHAN_TX_END_ADDR(priv->plat->dwmac4_addrs, queue)` helper，不修改 DWMAC4 callback，也不对非目标帧增加 MMIO read。

Tail 地址必须同时记录：
`dma_addr_t tail_full = dma_tx_phy + (dma_addr_t)index * desc_size`、
`u32 tail_arg = (u32)tail_full`、`upper_32_bits(tail_full)`、callback rc、Tail register offset 和 readback。mapping failure、EST drop、optional `enable_dma_transmission` callback `-EINVAL`、Tail callback `0/-EINVAL` 必须分别标记，不能混为同一种失败。

#### 4. G4 bounded sample

G4 紧接目标帧的 `stmmac_flush_tx_descriptors()` 返回之后、`stmmac_tx_timer_arm()` 之前开始。最多 20 轮，每轮依次 `readl()`：
- `GMAC_CONFIG`
- `DMA_CHAN_TX_CONTROL(addrs, queue)`
- `MTL_CHAN_TX_OP_MODE(addrs, queue)`
- `MTL_CHAN_TX_DEBUG(addrs, queue)`
- `GMAC_DEBUG`

所有地址使用当前 platform helper，记录实际 queue，不硬编码 q0 offset。每轮在读取前记录 `ktime_get_ns()`，parser 计算实际相邻间隔和 burst 总时长。没有 `udelay()`/`ndelay()`；20 轮是上限而非硬性实时保证。若 patch 静态审查或后续一次性运行显示热路径扰动过大，减少样本数/寄存器组，不为满足 1µs 目标强行 busy-wait。

#### 5. G3 completion

复用 N8-5 P3 已验证的生命周期位置：`stmmac_tx_clean()` 中确认 OWN 清零、执行 `dma_rmb()` 后，且在 DMA unmap、skb consume、descriptor release 前重新匹配 N87M。读取并记录原始 `des0–des3`、`stmmac_tx_status()` 返回值、OWN/LAST/ERROR_SUMMARY、descriptor index；在 `stmmac_release_tx_desc()` 后记录 reclaim。若 skb 使用多 descriptor，必须依据实际 last-segment skb 所在 entry 关联，不能默认首 descriptor 持有 skb 指针。

#### 6. Patch 范围与 CI 验收

候选最小 patch 文件范围：
- 修改 `drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`；
- 修改 `drivers/net/ethernet/stmicro/stmmac/stmmac.h`（per-device one-shot state）；
- 新增 `include/trace/events/stmmac.h`；
- 不修改 DTB、PHY、时钟、EEE、MAC 配置和 DWMAC4 hardware callback。

source-only CI 必须验证：
1. 基于固定 commit 应用 G5-A2 六个 patch，再应用 N8-7 patch，`git apply --check` 与 `git diff --check` 通过；
2. trace event 定义、enabled gating 和 per-device one-shot state 存在；
3. 所有 flush 调用点均适配 int 返回类型；
4. N87M matcher 的长度/偏移/sequence 与 sender manifest 一致；
5. 无 `trace_printk`、`printk`、`udelay`、`ndelay`、sleep、workqueue 或热路径动态分配；
6. G4 只用 helper 宏和 `readl()`，没有硬编码寄存器 offset 或 `writel()`；
7. G2 full 64-bit Tail 与 u32 参数都记录，mapping failure 和 optional callback 状态区分。

以上设计尚未转成 patch。本轮未触发 Actions、未构建 Image、未操作 Panther X2/存储介质、未发送测试帧。


### 6.21.11 N8-7 插桩精确源码落点复核（2026-12-06）

本节直接读取 ophub/linux-6.18.y 固定 commit aee4e352a15d636cbc484f56819c6e59474dfd9f 的实际源码，复核 §6.21.10 的 hook 顺序和状态归属；不是补丁实现或编译结果。

#### 1. 普通 skb TX 入口与 one-shot claim

stmmac_xmit() 的实际顺序为：

1. LPI 软件状态处理；
2. GSO skb 直接转入 stmmac_tso_xmit()；
3. EST max-SDU 检查，超限时跳到 max_sdu_err；
4. TX ring 可用 descriptor 数检查，不足时返回 NETDEV_TX_BUSY；
5. 分配/映射 head 与 fragments，准备 descriptor；
6. 将 skb 指针只存入最后一个 descriptor 的 tx_q->tx_skbuff[entry]；
7. 推进 tx_q->cur_tx；
8. 更新队列统计、设置首 descriptor OWN；
9. 调用 stmmac_enable_dma_transmission()；
10. skb_tx_timestamp()；
11. stmmac_flush_tx_descriptors()；
12. stmmac_tx_timer_arm()。

因此 candidate 可在函数入口识别，但 one-shot claim 必须放在 ring availability 检查之后、首次 DMA mapping 之前。EST drop 发生在 ring 检查之前，必须在独立的 drop 分支完成 claim 与终止事件；不得因 NETDEV_TX_BUSY 把 one-shot 状态消耗掉。当前 1514-byte marker 不走 GSO 分支，但 matcher 仍须记录 skb 的 head/data/fragments 形态，不预设它一定是单 descriptor。

#### 2. DMA start callback 与 Tail callback 必须分开记录

普通 skb 路径先调用 stmmac_enable_dma_transmission()，之后才调用 flush 内的 Tail-pointer callback。二者不是同一操作，返回状态必须分开记录：

- DMA start callback：通过 stmmac_enable_dma_transmission() wrapper 记录其返回值（wrapper 在 callback 缺失时返回 -EINVAL，callback 存在时返回 0）；它不等同于 Tail callback。
- Tail callback：stmmac_set_tx_tail_ptr() 同样经 stmmac_do_void_callback wrapper，返回 0 或 -EINVAL。将 stmmac_set_queue_tx_tail_ptr() 和 stmmac_flush_tx_descriptors() 改为返回 int，可把这个 wrapper 结果回传给普通 skb 目标路径。
- Tail callback 的 rc 只说明 callback 是否存在并被调用；底层 callback 是 void，rc=0 不代表寄存器写入或 DMA 行为已成功。Tail register readback 是独立证据，不能将 callback rc 解释成硬件成功。

普通 skb 目标路径的 G4 起点仍是 flush 返回后、timer arm 前；非目标路径不增加 Tail MMIO read 或 G4 采样。其余 XSK/TSO/XDP flush 调用点可以忽略 int 返回值，不改变原有行为。

#### 3. G3 completion 与 reclaim 的真实生命周期

stmmac_tx_clean() 对每个 descriptor 的顺序为：

1. 从当前 entry 取得 skb（仅最后一个 segment entry 有 skb 指针）；
2. 读取 descriptor status 并检查 OWN；
3. OWN 已清零后执行 dma_rmb()；
4. 随后处理 LAST/error status；
5. DMA unmap；
6. 清理 descriptor 辅助字段并消费 skb；
7. stmmac_release_tx_desc()；
8. 推进 dirty entry。

因此 G3 marker re-match 和 raw descriptor 快照应放在第 3 步之后、DMA unmap 之前，并限定 skb != NULL 且该 descriptor 为 LAST。将 G3 completion 状态用 per-device atomic 1→2 claim；在 descriptor release 后用保存的本地字段发 reclaim event。不得跨越 skb 生命周期保存裸指针，也不得把任一非 LAST fragment 的 OWN 清零误记为整帧 completion。

#### 4. 观测结果语义

- G1：marker 已进入普通 STMMAC skb xmit 路径；
- G2：DMA mapping / descriptor ownership / Tail callback 与 Tail register readback 的软件可见结果；
- G3：DMA 已归还目标 descriptor，驱动随后 reclaim；这不等同于 GMII 发帧完成；
- G4：flush 后短窗口内寄存器原始快照；时间戳反映实际读取时间，不保证固定 1µs 周期。

#### 5. 本次边界

本次只完成固定源码的精确 hook 顺序核对和设计语义校正；尚未创建 N8-7 kernel patch，尚未修改 workflow 以应用该 patch，未触发 Actions、未构建 Image、未操作 Panther X2/存储介质、未发送测试帧。下一步才进入 patch 编写，并先做静态 apply/contract 审查。


### 6.21.12 N8-7 总体计划纠偏：恢复必要软件测试授权（2026-12-06）

本节纠正前一版 §6.21.12 的错误解释。此前将“不得新增测试帧、只做静态分析、运行时插桩必须重新单独申请授权”写入总体计划，与 §6.20.7 已记录的用户明确澄清相矛盾。**该限制现正式撤销，以本节及修订后的 §1、§3、§4、§5、§6.20 为准。**

#### 正确的 N8-7 总体原则

1. 用户已明确允许为定位 MAC→PHY TX 故障增加必要的软件测试，包括新的软件探针、诊断内核构建、目标机软件验证、唯一人工触发的 N87M 测试帧，以及 iMac 同步抓包。不得再询问“是否允许新增测试帧”，也不得把“继续”误解为仅允许静态分析。
2. 仍禁止物理仪器测量、拆机/飞线、重复已完成的 N7/N8-2/N8-3/N8-5/N8-6 测试，以及无关的 PHY/MDIO/GRF/CRU/PMIC/IO-domain 写操作、EEE/速率/双工切换。
3. 测试必须最小化、可控、单变量、有明确假设和停止条件。N8-7 计划中的 N87M 1514-byte 帧只允许一次人工 one-shot；不得循环、自动重试或后台发送。
4. 内核 patch、静态审查、CI 和构建工作可按计划推进；为避免重复构建，先完成 patch 与静态审查，再一次性执行完整 CI/构建并生成最终 Etcher 可烧录 PREPARE-ONLY 包。不得先做临时镜像再重复构建。
5. 实机介质边界：使用独立 8G TF SU08G；保护 64G TF SN64G 和 eMMC，不触碰现有存储测试。写卡、启动新内核、重启或部署前，明确目标介质、影响和恢复步骤并取得针对该具体操作的确认；这不是重新申请“是否允许软件测试”。
6. iMac capture 必须先就绪；Panther eth0 状态满足既定前置条件后才执行唯一 send-once。采集 sender 结果、trace、ring-buffer 完整性、可安全读取的前后统计和 pcap，并按 G1–G7 证据边界判定。
7. 若首轮结果仍有明确观测缺口，可提出下一项最小软件验证；不得无依据扩展为压力测试或重复历史测试。

#### 当前真实进度

- 已完成：N8-3 无效尝试定性；TX 帧完整性报告和启动日志脱敏归档；6.18.63/6.1.116 对照；MTL/EEE/LPI/flow-control/clock 等既有源码审查；N8-7 V2 七组逻辑探针计划；固定源码 hook、descriptor 生命周期、Tail callback 与 G4 register helper 静态落点核验。
- 未完成：N8-7 patch 的 apply-check/编译验收与静态 workflow 执行；sender/parser/iMac capture 工具；最终一次性内核构建与 Etcher PREPARE-ONLY 包；SU08G 上的唯一 one-shot 和 iMac 同步抓包；最终根因报告。
- 现有 G2/G4 manual-only workflow 是旧源码契约审查流程，不等于完整 N8-7 patch CI；不应误报为已通过，也不应单独运行它来替代最终一体化验收。
- 当前尚未触发 Actions、未构建 Image、未写卡/启动/部署、未发送 N8-7 帧。后续按上述步骤推进，不再回退到“仅静态分析”的错误限制。

**本节优先级高于此前报告中所有与其冲突的旧边界描述。** §6.21.8、§6.21.10、§6.21.11 中的设计和 hook 核验继续有效；此前 §6.21.12 的“暂不编写/应用运行时 patch、不发帧”决定作废。


### 6.21.13 N8-7 G1–G4 首版 tracepoint patch 落盘（2026-12-06）

**已创建首版独立内核补丁：** `patches/6.18.63-n8-7/0001-net-stmmac-n87-g1-g4-tracepoints.patch`。补丁针对固定源码 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`，不修改 DTB、PHY driver、DWMAC4 callback 实现或 MAC/PHY 配置。

#### 实现内容

- 新增 `include/trace/events/stmmac.h`，提供 `stmmac_n87_tx` 与 `stmmac_n87_g4` 两类 trace event；不使用 `trace_printk`。
- 在 `stmmac_priv` 增加 per-device `atomic_t n87_probe_state`，probe 初始化为 0；状态约定 0=idle、1=G1 claimed、2=G3 completion、3=terminal/reclaimed。
- G1 matcher 只在 TX trace event enabled 时工作；只用 `skb_copy_bits()` 读取前 26 bytes，并校验总长 1514、广播目的 MAC、接口源 MAC、EtherType 0x88b5、N87M、保留零字节和 sequence=1。
- one-shot claim 放在 ring availability 检查之后、首个 DMA mapping 之前；EST max-SDU drop 单独记录，ring full 不消耗 one-shot。
- G2 记录 head/fragment DMA map、ring DMA base、descriptor size/index、descriptor 原始字、OWN handoff、DMA-start callback rc、64-bit Tail 计算值、u32 Tail 参数、Tail callback rc 与 Tail register readback。
- `stmmac_set_queue_tx_tail_ptr()` 与 `stmmac_flush_tx_descriptors()` 改为返回 int；普通 skb 路径捕获 Tail rc，XSK/TSO/XDP 四个其他调用点显式忽略返回值，保持原行为。
- G3 在 OWN clear + `dma_rmb()` 后、DMA unmap/consume 前重新匹配；completion event 记录原始 descriptor 与状态，release 后只用保存的标量记录 reclaim。
- G4 仅在目标 marker 的普通 skb 路径中、Tail flush 返回后和 timer arm 前运行；最多 20 次只读采样 GMAC_CONFIG、DMA channel TX_CONTROL、MTL TX OP_MODE、MTL TX DEBUG、GMAC_DEBUG，地址使用 helper，时间戳为实际 `ktime_get_ns()`；不写寄存器、不 delay。

#### 静态审查状态

- 已核对补丁中 21 个现有源码 hunk 的旧文本与固定上游源码逐行一致，新增 trace header 的 126 行与 hunk 计数一致。
- 已核对 G5-A2 六个基础 patch 的文件触及范围；其中 runtime-PM patch 在 `stmmac_main.c` 的 probe 路径有改动，N8-7 probe 初始化 hunk 与其位置相邻但不直接重叠，仍需在 workflow 中以真实 patch stack 执行 `git apply --check` 确认。
- 已扩展 `.github/workflows/audit-panther-x2-n8-7-g2-g4-static.yml`：在干净 worktree 上依次应用 G5-A2 六个基础补丁，再应用 N8-7 patch，执行 `git diff --check` 和源码契约断言；该 workflow 不编译内核、不生成镜像。
- **尚未运行该 workflow，尚未得到 git apply / CI PASS，也尚未编译。** 目前不能宣称补丁已通过编译或运行验证。
- 尚未实现 sender/parser/iMac capture 工具；尚未构建 Image、写 SU08G、启动新内核或发送 N87M 帧。

**后续顺序：** 先执行一次 N8-7 static audit workflow，若 apply/check 失败只修复 patch 后重跑该静态 job；静态验收通过后再做 sender/parser/capture 工具审查，最终只进行一次完整内核构建与 Etcher 包装。

### 6.21.14 N8-7 工具首轮构建与 patch CI 纠错进度（2026-12-06）

#### N87M sender / capture / verifier 工具

- 已新增 scripts/panther-n87-tx/，包含 AArch64 C one-shot sender、macOS tcpdump capture fixture、classic-pcap offline verifier 和操作说明。
- sender 固定构造 1514-byte Ethernet-II frame（不含 FCS）：广播目的 MAC、当前接口源 MAC、EtherType 0x88b5、N87M、4-byte zero reserved、big-endian sequence 1，以及确定性 filler；仅一次 sendto()，无循环/重试，不修改接口配置。
- pcap verifier 检查 exactly-one matching frame、完整长度、源/目的 MAC、marker/reserved/sequence、全部 filler bytes，并计算帧 SHA-256；支持 classic pcap，不支持 pcapng。
- macOS capture 脚本要求显式指定接口和一个不存在的新输出文件；使用与 sender/kernel matcher 一致的 EtherType、marker、reserved、sequence BPF filter；不会自动安装工具或改网络配置。
- 构建 workflow：Run 47664238854，成功；Artifact 15993547706（panther-x2-project-a-n87-one-shot-tools-static-aarch64）。
- 已验证 AArch64 static ELF、无 PT_INTERP；sender frame_format_test=PASS、self_test=PASS；verifier synthetic_pcap_test=PASS、frame_corruption_test=PASS、self_test=PASS。
- 该构建只验证工具与离线数据格式，没有访问 Panther、创建 raw socket、发送帧或修改网络配置。

#### N8-7 kernel patch 与 static audit workflow

- 首版 N8-7 patch 已落盘：patches/6.18.63-n8-7/0001-net-stmmac-n87-g1-g4-tracepoints.patch。首轮静态检查发现一处 unified-diff hunk 行数不一致，已修正；当前补丁 22 个 hunk 的 old/new 行数均通过本地文本计数校验。
- 代码审查中发现 post-doorbell stage-5 trace 若继续解引用 skb，可能与快速 TX completion 竞争；已改为该事件只传标量数据、不再访问 skb 指针。
- Static audit workflow 的阶段结果：
  - Run 47666998499：固定源码 fetch、冻结 patch lineage 重建、G2/G4 源码契约检查均通过；N8-7 patch apply 因 hunk 行数错误失败。
  - Run 47667089658：同一旧 patch 快照仍因 hunk 行数错误失败。
  - Run 47667143267：N8-7 patch hunk 修正后，冻结定义仓库的三个浅层 commit 连续 fetch 遇到 Git “shallow file has changed since we read it”，尚未进入 G2/G4 或 N8-7 patch 检查。
- 已将冻结定义仓库的三个 commit fetch 合并为一次 Git fetch。Run 47667345322 中，源码 fetch、冻结 patch lineage、G2/G4 基础检查与 N8-5 overlay 检查全部通过；N8-7 patch 在 stmmac_main.c 约 4878 行处 apply 失败。该失败是补丁上下文不匹配，不是编译错误。
- 为定位具体失败 hunk，workflow 已增加 apply-check 失败时运行 git apply --reject 并打印 .rej。Run 47667576109 显示 hunk #12 被拒绝；第一次收窄后 Run 47668961874 显示 hunk #11 被拒绝、hunk #12 已通过。检查 `.rej` 发现上次文本编辑残留一行带前导空格的旧 hunk 标题，被 Git 误当作源码上下文；这不是源文件差异。
- 上述失败属于 CI patch/workflow 校验问题，不构成硬件故障结论；当前不能宣称 N8-7 patch apply 或编译通过。该 workflow 不编译内核、不生成 Image。


#### N8-7 patch hunk 重叠修正（2026-12-06）

- 已将 `stmmac_xmit()` 入口 hunk #11 收窄到 GSO 分支结束，不再包含 EST 检查首行；hunk #12 保留完整 EST/max_sdu 与 ring availability 改动。
- 已删除残留的 ` @@ -4864,14 +4978,19 @@` 伪上下文行，并将 hunk #11 的真实计数校正为 `@@ -4864,13 +4978,18 @@`；hunk #12 保持 `@@ -4878,16 +4996,21 @@`。
- 第二次修正提交：`50e84f5686ac25a72c98ade00db0d55dc413f0ce`。本地统一 diff 解析器复核 22 个 hunk 的 old/new 行数全部匹配；新的 Run `47706601794` 已触发，目前执行中。
- 两次修正均只涉及补丁格式/上下文，不改变 N87M 匹配条件、G1/G2/G3/G4 逻辑、寄存器访问或硬件配置。Run `47668961874` 仍失败，因此不能将 patch apply 或静态断言标记为通过。

#### 当前边界与下一步

- 已验证：N87M sender/verifier 工具静态构建及离线自测；G5-A2/N8-5 冻结 patch lineage 的 G2/G4 源码契约检查曾通过。
- 待验证：Run `47706601794` 的冻结 patch fetch、N8-7 patch git apply --check、完整 apply、git diff --check 与 G1–G4 源码断言；只有全部通过后才进入一次性 kernel compile/build。
- 未执行：kernel compile、Image/package build、Etcher 包装、SU08G 写卡、Panther 启动、tracefs 配置、N87M one-shot、iMac 实际抓包。
- SN64G 与 eMMC 未操作。当前没有任何实机测试帧已发送的结论。

后续动作：等待 Run 47668961874 完成；只有静态 apply 与 G1–G4 契约断言全部通过后，才评估一次性 kernel compile/build，不重复工具构建。
