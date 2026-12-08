# Panther X2 Project A — N9 TX 执行行为与数据流根因定位

- 阶段：**N9**
- 状态：**N9-P0 PARTIAL COMPLETE / 新增 6.18.7X 通用内核实机失败证据；根因未闭环**
- 前置阶段：N8-9 证据冻结完成；根因未闭环
- 研究对象：Panther X2 / RK3566 板载 GMAC1、STMMAC/DWMAC4、RTL8211F 与相关 DMA/平台 glue 路径
- 研究目标：定位传统 Linux 核心与 Rockchip BSP 核心在同一硬件上的 TX 实际执行行为分歧，并以证据解释 TX 数据为何未完成端到端物理发送。

## 1. N9 的核心定义

N9 不是一般性的源码 diff 阶段。**研究单位是一个 TX 数据包在执行链各阶段的状态、可见性、控制权和实际去向。**

比较必须回答：
- 相同输入帧在 A/B 内核中进入了哪个 netdev TX queue、哪个 DMA channel/ring；
- SKB、DMA mapping、payload 地址/长度和 descriptor 字段分别是什么；
- OWN handoff、DMA 屏障/cache maintenance、tail-pointer/doorbell 的实际顺序与目标地址；
- GMAC DMA 是否真正读取 descriptor 与 payload、ring index/state 是否推进；
- MTL FIFO、MAC TX protocol engine、GMII/RGMII 边界是否观察到目标帧；
- PHY/对端是否观察到帧；
- completion IRQ、descriptor writeback、tx_clean/reclaim 与真实硬件状态是否一致。

**源码差异是线索；执行顺序、数据流、内存/寄存器可见性和硬件结果才是判断依据。** 不预设根因位于 stmmac，也不预设某个已有 DTS、PHY、EEE 或 RGMII 差异就是根因。

## 2. 冻结输入与不可重复事项

固定输入：
- A general：`unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d`（6.1.134）。
- B-native RK35xx BSP：`unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8`（6.1.99）。
- N8-9 A/B build artifacts、manifest、DTB、config、initramfs、Etcher image hashes，详见 N8-9 证据固化报告。
- N8-9 A 实机基线与 B-native 运行时统计；错误 B 历史包单独隔离。

不重复：
- N8-5 已完成的 descriptor completion/MMC aggregate 证据和已有 TE/RE 快照。
- N8-7 已完成的 sendto→descriptor→DMA/Tail→GMAC TX engine 软件观察、completion/reclaim 和对端抓包结果。
- N8-8 已完成的固定版本源码差异审查。
- N8-9 已完成的启动、PHY/link、DHCP、统计和 A/B 采集。
- 不重复 PHY loopback、宽范围寄存器 dump、重复 DHCP/基础链路测试或无新假设的整套采集。

## 3. 研究方法：同一数据包的正向与反向追踪

### 3.1 正向追踪（packet-to-wire）

按以下阶段建立 A/B 执行对照：

1. **网络栈入口**：应用层发送结果、skb 创建/长度/协议、队列选择、qdisc 与 ndo_start_xmit 入口。
2. **驱动 TX submit**：stmmac_xmit 参数、skb slot、DMA map/unmap、DMA 地址和长度、descriptor 填充。
3. **ownership handoff**：descriptor OWN/FD/LD/长度/错误字段、dma_wmb/dma_rmb 或版本对应屏障、cache sync/coherency 语义。
4. **DMA kick**：DMA channel enable、tail pointer/doorbell 地址与写入值、写入顺序、读回/状态推进。
5. **DMA fetch**：硬件是否读取 descriptor/payload、DMA current descriptor/buffer、异常/停止/总线错误状态。
6. **MTL/MAC**：TX FIFO、queue state、TPESTS/TFCSTS、MAC TX enable、GMII TX protocol engine。
7. **MAC-PHY 边界**：GMII/RGMII 发送侧软件可观测状态；物理 pin/MDI 证据仅在设备和测量条件具备且单独授权时考虑。
8. **对端观测**：同步抓包、帧 marker/长度/校验及接收端统计。
9. **completion/reclaim**：IRQ/NAPI、descriptor writeback、OWN 清零、tx_clean、DMA unmap、skb reclaim；检查 completion 是否可能在真实输出之前/之后或与输出脱钩。

### 3.2 反向追踪（status-to-packet）

从 B-native 已有异常证据反向追查：
- TX software/MAC counters 增长但外部发送缺失；
- 某快照 TX normal IRQ=0，而 tx_clean 已增长；
- 其他快照 TX=0，但 RX 持续正常；
- DHCP Discover 无 Offer；
- TX errors/fatal bus error 等统计为 0。

逐项回到对应版本源码，核实每个 counter 的 increment site、统计口径、重置/采样语义和与真实 DMA/MAC 状态的因果关系。不得用字段名称推测语义。

## 4. 必须覆盖的候选层次

候选范围由证据决定，不预设优先根因：

- STMMAC TX ring / descriptor format / queue selection / cleanup scheduling。
- DWMAC4 DMA channel register addressing、tail-pointer、poll demand、DMA state machine。
- DMA API、ARM64 cache coherency、DMA mapping attributes、barrier 与 cache maintenance。
- IOMMU / Rockchip IOMMU / DMA address translation 与 DMA mask。
- Rockchip GMAC glue：clock/reset/GRF/CRU、DMA reset 与 MAC enable 时序。
- MTL queue/FIFO、MAC TX protocol engine、EEE/LPI 与 flow-control 状态（只在证据支持时）。
- DTB、平台数据、寄存器窗口和 runtime mapping 的实际差异。
- IRQ/NAPI/completion/reclaim 的软件调度和硬件 writeback 关系。

PHY、RGMII delay、EEE、DTS 或 stmmac 中任一项都不能仅凭“版本不同”升级为根因。

## 5. 第一轮工作包（N9-P0：证据与源码映射，不做新硬件采集）

### P0.1 证据账本

将 N8-5、N8-7、N8-8、N8-9 中与 TX 相关的每条事实登记为：
- 版本/样本；
- 原始来源路径、commit/artifact/run；
- 观测阶段；
- 观测值；
- 证据类型（实机、日志、trace、源码静态审计、推断）；
- 可支持的结论；
- 不可支持的结论/缺口。

### P0.2 固定源码执行链

对 A/B 固定 commit 建立函数与数据结构映射：
- netdev queue → stmmac_priv/channel/tx_queue；
- skb → dma_map_single/page → dma_desc；
- descriptor OWN/FD/LD/buffer length/address；
- tail pointer callback 与 DWMAC4 register offset；
- DMA channel current descriptor/buffer/status；
- MTL queue / GMAC debug / MMC counters；
- IRQ/NAPI → tx_clean → DMA unmap → skb consume。

先复用 N8-8 已有函数级比较，重点检查此前未验证的执行语义；不从头重复整个源码差异审查。

### P0.3 计数器语义溯源

为 A/B 的 `tx_pkt_n`、`q0_tx_pkt_n`、`tx_clean`、`tx_normal_irq_n`、MMC TX counters、DMA IRQ/status 等逐项定位源码 increment/read/reset 点，建立“软件统计—descriptor 状态—硬件状态—物理结果”映射。特别解释为什么 B 的 `tx_clean` 与 IRQ/TX 统计看起来不一致。

### P0.4 最早分歧点候选

将每个阶段的预期不变量写成可证伪命题，按执行顺序寻找最早一个已被证据违反的不变量。只有静态源码无法区分候选时，才提出最小追加探针。

## 6. 追加探针准入规则

新增实机探针必须同时满足：
1. 能区分至少两个具体候选根因；
2. 观测位置对应明确函数/寄存器/descriptor 字段；
3. 有明确预期正反结果及结果解释；
4. 不重复已采集数据；
5. 采集范围最小、无自动重试、不改变 PHY/EEE/时钟/GRF/CRU 状态；
6. 明确设备、介质、风险和恢复方式，并在需要时取得用户单独授权。

不得为“多收集一些数据”而追加探针。不得因静态审计尚未得出结论而启动无差别构建或大规模测试。

## 7. N9 阶段交付物与验收

1. A/B TX 完整执行路径图（含调用顺序、关键数据结构和寄存器）。
2. 数据包状态/数据流矩阵：SKB、DMA mapping、descriptor、OWN、tail pointer、DMA fetch、MTL/MAC、PHY/对端、completion。
3. 关键统计字段源码语义表。
4. 正常 A 与异常 B 的首个可证实行为分歧点；若尚不能定位，明确最小证据缺口。
5. 根因候选排序及每个候选的支持/反证。
6. 最小修正设计（仅在根因有充分证据后提出），以及独立的 A/B 验证方案。
7. 修正后必须证明实际发送恢复，不能以编译成功、驱动加载、TX counter 增长或 descriptor reclaim 单独作为 PASS。

## 8. N9 状态边界

- 当前状态：**N9-P0 PARTIAL COMPLETE**。历史证据账本与 TX 执行路径观测矩阵已完成；固定 A/B 源码逐函数映射、计数器 increment/read/reset 语义仍待完成。另已追加传统/通用 Linux 6.18.7X 独立实机样本：PHY/link 初始化成功但 DHCP 无 DHCPOFFER；包体身份/打包正确性仍待只读核验。详见 [N9-P0 证据账本与观测矩阵](PANTHER-X2-PROJECT-A-N9-P0-EVIDENCE-LEDGER-AND-TX-OBSERVABILITY-MATRIX-20261208.md) 与 [6.18.7X 实机结果](./PANTHER-X2-PROJECT-A-N9-GENERAL-LINUX-6.18.7X-DHCP-FAIL-20261208.md).
- 本文不授权构建、刷写、设备运行、寄存器写入或新硬件采集。
- 已完成第一步：只读回溯 N8-5/N8-7/N8-8/N8-9 报告，建立跨样本证据账本与执行路径观测矩阵。下一步继续只读固定 A/B 源码函数、DMA/descriptor/register 映射及计数器语义。
- 所有结论继续标记为已验证、静态确认、推断、待验证；根因未确认前不得写成已解决。


## 9. N9 新增实机证据：传统/通用 Linux 6.18.7X（2026-12-08）

- 新样本：**N9-GENERAL-6.18.7X-DHCP-FAIL**；详细日志与边界见 [独立实机报告](./PANTHER-X2-PROJECT-A-N9-GENERAL-LINUX-6.18.7X-DHCP-FAIL-20261208.md)。
- 已验证：GMAC 驱动初始化、RTL8211F PHY binding、RGMII 配置、1Gbps/Full carrier。
- 已验证：ISC DHCP Client 4.4.3-P1 运行并打印 DHCPDISCOVER；最终未收到 DHCPOFFER，未取得租约。
- 另有 dhclient-script 算术扩展不兼容错误；它影响后续配置脚本，不解释 DHCPOFFER 缺失。
- 结论采用条件表述：若实际包体无误，本次结果支持传统/通用 Linux 6.18+ 在 Panther X2 上仍无法完成基础网络通信；但不能据此断言所有 6.18+ 版本均失败。
- 未取得本次运行镜像的 manifest、精确 kernel release/source commit、Artifact/Run 与 SHA-256；打包正确性未验证。
- 没有对端 pcap、网关 ping 或双向 TCP/UDP；DHCPDISCOVER 日志不是物理发送证明，TX/RX 断点仍未定位。
- 本次不追加探针或重复 DHCP；后续若需继续，只读核实实际镜像身份及现有 Artifact/SHA。

此样本独立于 6.18.63 N8-5/N8-7 单帧 trace、6.1.134/6.1.99 N8-9 A/B 样本；不涉及 B1，也不恢复已关闭的 Project B。
