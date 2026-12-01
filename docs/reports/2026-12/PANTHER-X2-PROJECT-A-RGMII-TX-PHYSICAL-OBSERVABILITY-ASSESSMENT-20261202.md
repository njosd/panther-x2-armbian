# Panther X2 Project A：RGMII TX 物理观测可行性评估（2026-12-02）

- 日期：2026-12-02
- 范围：现有仓库板级资料与固定 DTS/pinctrl 资料复核；物理观测方案设计
- 设备操作：未连接 Panther X2；未接探头、未测量、未发送测试帧、未读取寄存器、未修改系统
- 结论：**信号定义与 SoC pad 可从 DTS/pinctrl 确认；Panther X2 实际 PCB 测试点/可安全接触位置仍未知。物理测量准备 BLOCKED，不臆造测试点。**

## 1. 本轮要回答的问题

TE 生命周期源码审计未发现 6.18.63 独有的 TE 清零/覆盖路径，不支持打补丁。下一条最有区分度的物理边界证据，是观察 MAC 到 RTL8211F 的 RGMII TX 信号：

- TXC（发送时钟）
- TXD[3:0]（发送数据）
- TX_CTL（发送控制）

本轮只评估现有资料是否足以确定安全测量位置和方法；不实施任何物理测试。

## 2. 已有板级信号定义（静态证据）

引用仓库已有报告：

- `PANTHER-X2-BOARD-HARDWARE-AND-DTB-BASELINE-20261122.md`
- `PANTHER-X2-RGMII-TX-PINCTRL-STATIC-AUDIT-AND-VALIDATION-PLAN-20261119.md`
- `PANTHER-X2-G0-7-PANTHER-X2-BOARD-RAIL-TESTPOINT-RESEARCH-20261126.md`

Panther X2 DTS 的 Ethernet 接口定义为 RGMII，使用 GMAC1 M0 pin groups。SoC pad/pinctrl 静态定义如下：

| SoC pad | GMAC1 M0 信号 | mux |
|---|---|---:|
| GPIO3_PB5 | TXD0 | 3 |
| GPIO3_PB6 | TXD1 | 3 |
| GPIO3_PA2 | TXD2 | 3 |
| GPIO3_PA3 | TXD3 | 3 |
| GPIO3_PB7 | TXEN / TX_CTL 对应控制输出 | 3 |
| GPIO3_PA6 | TXCLK / TXC | 3 |

这些是 SoC pinctrl/DTS 的逻辑映射，不是 PCB 焊盘坐标、器件引脚号或可安全接触点。最终测量应优先在 RTL8211F 的 RGMII 输入侧确认信号是否到达 PHY；但当前没有可核验的 PCB net trace 来确定实际焊盘和走线。

## 3. 板级资料缺口（继承既有结论，不重复检索）

2026-11-26 G0.7 已完成 Panther X2 专用资料检索，结论是：

- 未找到 Panther X2 专用原理图、PCB layout、netlist、BOM 或 testpoint 图；
- 公开产品资料/用户手册没有内部 Ethernet/RGMII 网表；
- Rockchip RK3566/RK3568 SoC 参考资料只能解释 SoC pad/mux，不能证明 Panther X2 PCB 的具体走线、测试点或元件位号；
- 不得套用 Firefly、Radxa、Neardi 或其他 RK3566 开发板的测点。

因此本轮不重复公开资料搜索，也不根据 SoC pad 名称猜测附近电阻、电容、过孔或芯片引脚就是 TXC/TXD/TX_CTL 测点。

## 4. 可行的观测层级与证据能力

| 观测层级 | 可能手段 | 能证明什么 | 不能证明什么 | 当前状态 |
|---|---|---|---|---|
| Linux pin ownership | 已有 pinctrl debugfs 只读方案 | framework 记录的 pin owner/function 是否为 GMAC1 | 实际 IOMUX 寄存器值、引脚电平、RGMII 波形 | 方案已在 11-19 报告记录；未执行 |
| SoC pad / PHY 输入侧 RGMII | 示波器或高速逻辑分析仪，观察 TXC、TXD[3:0]、TX_CTL | MAC→PHY 接口是否有时钟/数据/控制活动；发送测试期间信号是否符合 RGMII 时序 | PHY 内部是否正确接收/编码、MDI 是否发射、对端是否收到 | 最有区分度；物理接入 BLOCKED |
| PHY MDI 线侧 | 合适的 Ethernet 物理层分析/差分测量设备 | PHY 线侧是否产生对应发送活动 | 上游 MAC/RGMII 的具体异常位置，除非与 RGMII 同步观测 | 当前不安排 |
| 对端抓包 | 已有 iMac/hEX 外部接收记录 | 对端是否观察到帧 | 单独区分 MAC、RGMII、PHY、线缆/交换机和抓包点问题 | N7 已完成，不重复 |

## 5. 仪器与信号要求（设计层面）

RGMII 在千兆模式下使用 125 MHz TXC，并在时钟两个边沿传输数据；TXD[3:0] 与 TX_CTL 需要结合 TXC 才能判断数据时序。100M/10M 模式下时钟频率分别为 25 MHz / 2.5 MHz。

因此：

1. **只确认 TXC 是否有时钟活动**，可使用带宽/采样率足以稳定观察 125 MHz 时钟的示波器；但“有时钟”不等于数据帧正确。
2. **判断完整 RGMII 帧与时序**，需要同时观测 TXC、TXD[3:0]、TX_CTL 共六路信号，并具备适合 125 MHz DDR 的带宽、采样率和时序分析能力。低速通用逻辑分析仪或单通道频率计不足以完成完整判读。
3. 探头应为适合高速数字信号的高阻、低电容接入方式，并尽量使用短接地回路。普通长地线/高电容探头可能改变被测波形，不能为了取得波形而冒险压接细间距芯片脚。
4. 若板上没有经资料确认的测试点，不能直接在细间距 RTL8211F/RK3566 引脚上试探；不采用飞线、刮阻焊、针刺或临时焊接作为默认方案。
5. 若要捕获具体测试帧，必须有受控 TX 活动。此前 N7 单帧已完成，不重发；未来任何新发帧都需要独立授权和新的测试计划。

以上为测量能力设计，不代表已确认用户拥有相应仪器，也不构成接线或测试授权。

## 6. 推荐的最小后续路径

**当前不建议直接进入物理测量。** 应按以下顺序补齐前置条件：

1. 首先寻找 Panther X2 专用原理图、PCB 正反面高清照片或厂商提供的 RGMII net/testpoint 信息。已有 G0.7 报告说明这些资料此前未能从公开来源取得；若用户本地持有，优先使用用户提供的资料。
2. 对资料进行静态 net tracing，确认 TXC/TXD0-3/TX_CTL 的 SoC 与 RTL8211F 两端、串联电阻/测试焊盘及地参考点；无法确认的节点标为未知，不猜测。
3. 根据实际可接触点和仪器能力，设计一次只观察必要信号的测量。优先 PHY 输入侧；若只能接触 SoC 侧，报告需明确它只能证明 SoC 输出端，不证明信号完整到达 PHY。
4. 另行确定是否允许测试帧、接口速率、测量窗口、探头接入方式与停止条件。取得明确授权前，不接线、不发送帧、不测量。
5. 若无法取得板级资料或安全接入点，保持物理观测 BLOCKED；不要退回 devmem、任意 MMIO、全寄存器 dump 或其他高风险软件访问来替代物理证据。

## 7. 当前状态

- **静态确认：** Panther X2 GMAC1 M0 的 RGMII TX 信号 SoC pad 映射如 §2。
- **既有资料结论：** Panther X2 专用原理图/netlist/testpoint 仍未找到（继承 G0.7，不重复搜索）。
- **未验证：** PCB 实际走线、可接触测点、TXC/TXD/TX_CTL 电气波形、PHY 输入侧接收。
- **未授权/未执行：** 任何探头接入、物理测量、新测试帧、寄存器访问、系统修改或构建。
- **下一步唯一前置：** 获得 Panther X2 专用板级资料，或用户提供可用于静态识别的清晰 PCB 照片；在此之前不进入硬件测量。

