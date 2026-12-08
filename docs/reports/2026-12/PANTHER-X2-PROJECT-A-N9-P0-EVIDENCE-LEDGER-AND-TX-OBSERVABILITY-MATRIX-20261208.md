# N9-P0 第一轮：TX 证据账本与执行路径观测矩阵（2026-12-08）

- 阶段：N9-P0
- 状态：**PARTIAL COMPLETE（历史证据回溯与观测矩阵完成；固定源码逐函数映射待继续）**
- 工作方式：只读仓库报告与已归档资料；未访问 Panther X2，未采集新数据。
- 核心规则：不同内核、不同测试帧、不同启动会话的证据不得拼成同一条执行时间线。

## 1. 样本与证据分组

| 证据组 | 内核/样本 | 测试对象 | 能回答的问题 | 不能回答的问题 |
|---|---|---|---|---|
| N8-5 | 6.18.63+ | 单帧 64-byte AF_PACKET，N85T | DMA 地址记录、OWN、Tail MMIO、descriptor writeback/reclaim、MMC aggregate | 不能证明 RGMII/PHY/对端收到；不能代表 6.1 A/B |
| N8-7 | 6.18.63+ | 单帧 1514-byte AF_PACKET，N87M | sendto、STMMAC、DMA mapping、OWN、Tail、GMAC 内部 WAIT/XFER、completion/reclaim；iMac 未捕获 | 不能定位 MAC→RGMII→PHY→交换机/线缆/对端的具体断点；不能代表 6.1 A/B |
| N8-9 A | 6.1.134 general | 常规网络/DHCP/网关 ping 与统计快照 | 基础链路和网络可用；TX/RX 统计及 IRQ/NAPI 有活动 | 无目标帧级 DMA/descriptor/Tail/GMAC 状态 trace |
| N8-9 B-native | 6.1.99 RK35xx BSP | RX/TX 统计、IRQ、DHCP 失败 | BSP 样本出现 RX 活动、TX 异常/无有效网络交付 | 无目标帧级 DMA/descriptor/MTL/MAC/PHY 关联观测 |
| N8-9 B-wrong | A 内核 + B 非内核打包内容 | 历史混合样本 | 混合组合基础网络 PASS；样本身份必须拆分 kernel 与 non-kernel | 不能代表 B-native 内核；不得并入 B-native 证据 |

禁止合并：N85T、N87M、N8-9 A/B 统计快照不是同一帧，也不是同一内核启动。N8-5/N8-7 只能作为 6.18.63 路径层面的历史参照；N8-9 才是 6.1.134 与 6.1.99 的直接 A/B 样本。

## 2. TX 执行路径观测矩阵

状态定义：实机已观察＝原始运行日志/trace 明确记录；静态已确认＝固定源码报告确认实现语义；统计间接线索＝计数器/状态快照；未知＝现有资料不能支持结论。

| 阶段 | N8-5（6.18.63） | N8-7（6.18.63） | N8-9 A（6.1.134） | N8-9 B-native（6.1.99） |
|---|---|---|---|---|
| 应用发送入口 | sendto 接受 64 B | sendto_rc=1514 | 无逐帧 marker 证据 | 无逐帧 marker 证据 |
| netdev/STMMAC 入口 | P0 命中，帧内容可见 | G1 marker 命中 | 仅常规 TX 统计 | 仅常规 TX 统计；另有 TX=0 快照 |
| DMA mapping | P1 记录 DMA 地址/64 B | G2 mapping 成功/1514 B | 无逐帧记录 | 无逐帧记录 |
| descriptor prepare | P2_OWN first_desc=0；P3 扩展有原始字段 | descriptor OWN handoff 有记录 | 无逐帧记录 | 无逐帧记录 |
| OWN / ordering | OWN 相关观察；barrier/cache 需按源码确认 | OWN handoff 已观察 | 无逐帧记录 | 无逐帧记录 |
| per-packet doorbell | TX_END_ADDR 0x1120 写入/回读一致，Tail rc=0 | Tail 写入/readback 匹配 | 无逐帧记录 | 无逐帧记录 |
| DMA fetch/channel | descriptor writeback/reclaim 间接证明 DMA 处理 descriptor；无 payload 总线侧直接观测 | completion/reclaim 正向证据；无 DMA 总线侧 payload 直接观测 | 无 | 无 |
| MTL/FIFO | 无与该帧同步的完整 MTL TX 状态链 | G4 记录 MTL/GMAC debug 状态；TFCSTS WAIT→XFER | 无目标帧级记录 | 无目标帧级记录 |
| GMAC TX engine | TE 发送前观察；MMC GB=1 frame/68 B | TPESTS/TFCSTS 从 IDLE→WAIT→XFER | MMC TX 143 frames 等累计统计 | 某快照 MMC TX 7 frames/2422 B；另有快照 TX=0 |
| MAC→RGMII | 未观测 | 未观测 | 未观测 | 未观测 |
| PHY / MDI | 未观测 | 未观测 | 1G Full 仅说明协商状态 | 1G Full 仅说明协商状态 |
| 对端交付 | 无对端目标帧抓包 | iMac 同步窗口未捕获 N87M | DHCP、网关 ping 成功，不是目标帧抓包 | DHCP Discover 无 Offer；无目标帧 pcap |
| completion/writeback | P3：own=0,last=1,error_summary=0 | OWN 清零，dma_rmb 后 completion | 无逐帧记录 | 无逐帧记录 |
| reclaim | descriptor_released=1，skb_completion_path=1 | reclaim 已观察 | tx_clean 累计值，语义待溯源 | tx_clean=213 快照，语义待定位 |

## 3. N8-5/N8-7 已有证据边界

### 3.1 N8-5（64-byte N85T）
已观察：sendto 接受 64 bytes；P0 帧内容；P1 DMA 地址/长度；P2_OWN first_desc=0；P2_DMA_CB rc=-22；Tail MMIO 写入/回读一致、Tail callback rc=0；P3 扩展记录 own=0、last=1、error_summary=0、tx_err=0，descriptor release 与 skb completion path 均为 1；MMC GB 统计 1 frame/68 octets。

源码解释：Panther Synopsys ID 0x51 对应的 dwmac410_dma_ops 未注册可选 enable_dma_transmission callback，因此 P2_DMA_CB rc=-22 与可选 callback 缺失语义一致，不是 dma_map_single 失败。64-byte 帧的 68 octets 与加上 4-byte FCS 的长度相符，但 good/bad 分类未保留。无本轮对端目标帧抓包，无 RGMII/PHY 物理观测。

### 3.2 N8-7（1514-byte N87M）
已观察：sendto_rc=1514；G1 marker 命中；G2 DMA mapping、descriptor OWN、Tail write/readback 匹配；G4 20 次只读采样中 TPESTS/TFCSTS 从 IDLE 推进到 WAIT/XFER；G3 OWN 清零、dma_rmb 后 completion 并 reclaim；trace 32/32，无 overrun/drop；iMac en0 同步抓包没有捕获目标帧。

N8-7 将软件/GMAC 内部路径正向证据推进到 GMAC TX protocol engine 活动，但 MAC→RGMII→PHY 外部交付边界仍未知。

## 4. N8-9 A/B 统计证据边界

### A / 6.1.134 general
DHCP DORA 成功，取得 IPv4/默认路由，网关 ping 5/5。较后快照：TX 143 packets/9678 bytes；MMC TX 143 frames/11852 octets；tx_normal_irq_n=5、q0_tx_pkt_n=143、tx_clean=8650；所列错误计数为 0。这些是累计/快照统计，不是目标帧逐阶段 trace。

### B-native / 6.1.99 RK35xx BSP
某组快照：TX 7 packets/2394 bytes；MMC TX 7 frames/2422 octets；tx_pkt_n=7、q0_tx_pkt_n=7、tx_clean=213，但 tx_normal_irq_n=0、q0_tx_irq_n=0；所列 TX error、fatal bus error、TX process stopped、underflow、carrier error 为 0。另一个后续快照：RX 1056 packets/76563 bytes，TX 0 packets/0 bytes。DHCP Discover 未获得 Offer。

必须保留各自采样时点与累计语义；不能将 TX=7 与 TX=0 说成同一时刻矛盾，也不能由 tx_clean=213 单独推出某帧完成或物理发送。

### 样本身份
A：6.1.134 general，源码 commit c3c74d9402655c1e32aeed2276b937aa27cb067d。
B-native：6.1.99 RK35xx BSP，源码 commit e1ae5c80f59ecd3f7cdd285c35110d21d42923d8。
B-wrong 是 A 内核 + B 非内核内容的混合样本，独立封存；不能将其网络 PASS 归到 B-native。

## 5. 已确认的源码语义与待映射项目

已有静态审查确认（仅限报告明确覆盖的版本）：
1. Panther Synopsys ID 0x51 选择 DWMAC4 DMA ops；dwmac410_dma_ops 未注册可选 enable_dma_transmission callback。
2. DWMAC4 per-packet doorbell 是 TX tail pointer；stmmac_flush_tx_descriptors() 执行 wmb() 后，经 stmmac_set_queue_tx_tail_ptr() 写 TX_END_ADDR。
3. dwmac4_dma_start_tx() 是接口启动阶段设置 channel ST / GMAC TE 的前置启动，不是每帧 doorbell。
4. DWMAC4 completion 判定涉及 OWN、LAST、ERROR_SUMMARY；clean 路径观察 OWN 清零后执行 dma_rmb()，再 unmap/release/consume。
5. 6.18.63 与 6.1.65/6.1.116 的普通线性小帧 mapping、OWN、DWMAC4 writeback/reclaim 主要顺序已有静态比较；不能直接外推到 6.1.99 BSP。

N9 必须对 A 6.1.134 与 B 6.1.99 固定源码逐项定位：
- stmmac_xmit() / stmmac_tx_clean() 函数体与调用者；
- DMA mapping API、mapping error 路径、DMA address/length 保存位置；
- descriptor prepare / OWN handoff helper 与 descriptor format；
- wmb()/dma_wmb()/cache sync/DMA API 的实际调用顺序；
- queue/channel 选择、ring index 更新；
- flush、queue tail helper、DWMAC4 set_tx_tail_ptr callback；
- TX_END_ADDR 计算、寄存器 base/channel offset 与 readback 语义；
- DMA current descriptor/buffer、status、interrupt status 和 queue state；
- MTL queue/FIFO allocation、GMAC TX enable/debug state；
- TX IRQ/NAPI/timer scheduling、writeback、unmap/reclaim；
- Rockchip platform glue 的 probe、clock/reset、runtime PM 与 DMA/IOMMU mapping 条件。

每项需绑定精确 commit、文件/函数、行范围、调用条件和 A/B 实际命中条件。不得把 6.1.174 源码行为直接套用到 6.1.99。

## 6. 当前最早行为分歧点：尚不能确定

6.18.63 N8-5/N8-7 的单帧已通过 STMMAC submit、DMA mapping、descriptor OWN、Tail doorbell、completion/reclaim；N8-7 的 GMAC 内部 TX engine 进入 WAIT/XFER，但对端未捕获。6.1.134 A 的常规网络正常并有 TX/IRQ/NAPI 活动。6.1.99 B-native 有 RX 活动、TX 统计异常和 DHCP 无 Offer，但没有目标帧级 mapping/OWN/Tail/DMA fetch/MTL/MAC/PHY trace。

因此首个分歧点仍未定位。现有证据既不能证明分歧在 stmmac_xmit()，也不能证明在 descriptor、DMA、IOMMU、MTL、MAC、RGMII 或 PHY。

## 7. 下一步 N9-P0 工作顺序（只读）

1. 从 N8-8 固定源码清单提取 A 6.1.134 与 B 6.1.99 的确切 commit/config/DTB 输入；不使用 6.1.174 代替 B-native。
2. 建立 A/B 对应 TX 函数调用图：ndo_start_xmit→stmmac_xmit→mapping→descriptor→OWN→tail；反向核对 TX IRQ/NAPI/timer→tx_clean→reclaim。
3. 逐项比较 DMA API、barrier/cache/coherency、IOMMU attach/domain/DMA mask 与寄存器映射。
4. 为 B-native 的 tx_pkt_n、q0_tx_pkt_n、tx_clean、tx_normal_irq_n、q0_tx_irq_n、MMC counters 定位 increment/read/reset 代码。
5. 标记第一个可能分歧与最小证据缺口；只有静态分析无法区分候选时，才提交最小探针提案，另行授权。

## 8. N9-P0 当前结论
- 历史证据回溯与阶段观测矩阵：完成。
- 跨样本证据混用风险：已显式隔离。
- 同帧 A/B 执行路径比较：尚不存在。
- 固定源码逐函数/寄存器映射：待完成。
- counter 语义溯源：待完成。
- 首个行为分歧点：未定位。
- 新设备测试/构建/刷写：本轮未执行，也未授权。


## 9. N9-P0 固定源码首轮映射补充（A 6.1.134 vs B-native 6.1.99）

本节直接读取以下固定源码端点，不以 6.1.174 或 6.18.63 代替：
- A：unifreq/linux-6.1.y @ c3c74d9402655c1e32aeed2276b937aa27cb067d
- B-native：unifreq/linux-6.1.y-rockchip @ e1ae5c80f59ecd3f7cdd285c35110d21d42923d8

### 9.1 第一批可直接确认的函数/文件关系

| 项目 | A / 6.1.134 | B-native / 6.1.99 | 当前结论 |
|---|---|---|---|
| stmmac_main.c blob | f3cffb050cd1568853fc3ed31dc7dae34e032bbd | 0671017f170691ceefb30a4e641d3175fcabc58f | 文件不同 |
| stmmac_xmit() | 函数体 7132 bytes | 函数体 7132 bytes | 逐字相同；不支持普通 TX submit 主体存在直接差异 |
| stmmac_flush_tx_descriptors() | 函数体 688 bytes | 函数体 688 bytes | 逐字相同；均选择 descriptor size、执行 wmb()、计算 dma_tx_phy + cur_tx*desc_size、调用 set_tx_tail_ptr |
| stmmac_tx_clean() | 签名含 bool *pending_packets | 无 pending_packets 参数 | 函数体/调度结构不同，需进一步细化 |
| dwmac4_dma.c blob | d99fa028c6468ef988482c80dc5a941283e530f9 | d99fa028c6468ef988482c80dc5a941283e530f9 | 文件完全相同 |
| dwmac4_lib.c blob | 7c26394f665e450a02ceeceeca8e7f7dc7e9580e | 3b9e4db3717a67f28350a4d8bf46564e29b37475 | 文件不同；已确认 reset poll interval 差异 |
| stmmac_platform.c blob | c368ef3cd9cb4e83d19ec004a3a2a804f3532847 | be80ca6534ac99634160c54b8057efaf740f968f | 文件不同，待逐函数映射 |
| dwmac-rk.c blob | 514f1ac0dea2d49cd4f581a48db2b02160187d0a | a0d227a6fec2cc49f5d31bcc3d37d478efde0f59 | 文件不同，平台 glue 为重点待查层 |

### 9.2 已核实的 completion/reclaim 调度差异

A 版 stmmac_tx_clean()：
- 入口签名：stmmac_tx_clean(priv, budget, queue, &pending_packets)。
- 每次进入函数立即执行 priv->xstats.tx_clean++。
- 检查 descriptor OWN；OWN 清零后执行 dma_rmb()。
- 根据 tx_not_ls / tx_err 判定是否增加 tx_packets、tx_pkt_n 和 queue tx_pkt_n。
- 完成 DMA unmap、descriptor release、skb consume 与 dirty_tx 前移。
- 若 dirty_tx != cur_tx，则设置 pending_packets=true；由 stmmac_napi_poll_tx()/stmmac_napi_poll_rxtx() 在 clean 返回后调用 stmmac_tx_timer_arm()。

B-native 版 stmmac_tx_clean()：
- 入口签名：stmmac_tx_clean(priv, budget, queue)。
- 同样每次进入函数立即执行 priv->xstats.tx_clean++。
- descriptor OWN 检查、dma_rmb()、tx_pkt_n 增量条件、DMA unmap、descriptor release、skb consume 的核心顺序在已读片段中一致。
- 若 dirty_tx != cur_tx，则在 stmmac_tx_clean() 内部直接调用 stmmac_tx_timer_arm(priv, queue)。

这意味着 B 的 tx_clean=213 **是函数调用/清理轮次计数，不是已清理 213 个 descriptor 或发送 213 帧**。它不能单独证明 213 帧 DMA completion。B 的 tx_pkt_n=7 与 q0_tx_pkt_n=7 则来自 last-segment 且 status 未报 tx_err 的完成统计路径；它们比 tx_clean 更接近 descriptor completion accounting，但仍不是 PHY/线路输出证明。

N8-9 B 快照中 tx_normal_irq_n=0、q0_tx_irq_n=0，而 tx_clean 有调用，并不必然矛盾：TX clean 可以在 NAPI poll/timer 调度路径运行；必须继续追踪该版本 TX timer、NAPI、IRQ 计数器各自 increment 点，才能解释这组计数的来源。不得仅凭 IRQ 计数为 0 推断 clean 不可能执行。

### 9.3 已确认的 DMA reset poll 间隔差异

dwmac4_dma_reset()：
- A 6.1.134：readl_poll_timeout(..., 10000, 1000000)，poll interval 10000 µs，timeout 1000000 µs。
- B-native 6.1.99：readl_poll_timeout(..., 500, 1000000)，poll interval 500 µs，timeout 同为 1000000 µs。

这是实际源码差异，但该函数属于 DMA software reset 路径；目前没有证据证明它在本次 B 实机启动时遇到 reset 延迟/超时，也没有证据证明它直接造成每帧 TX fetch 失败。列为“平台初始化候选/需确认运行条件”，不得升级为根因。

### 9.4 Rockchip powerup 初步差异

A/B 的 rk_gmac_powerup() 在 RGMII 分支都调用 set_to_rgmii(tx_delay, rx_delay)；B 版在调用前增加 ops/function pointer 空值检查。RGMII_ID/RXID/TXID 分支的参数处理不同，但 N8-9 live DT 显示使用普通 RGMII，因此不能将这些其他 interface mode 的差异直接关联到本机故障。

此处仅完成 powerup 函数局部核对；尚未完成 A/B 对 gmac_clk_enable()、clock/reset sequence、rk3568_ops 的实际 Panther 命中函数和 GRF 写入顺序的全链追踪。

### 9.5 当前判断更新

1. 已排除一个简单方向：A/B 的 stmmac_xmit() 函数体相同，stmmac_flush_tx_descriptors() 函数体相同，DWMAC4 DMA ops 文件也完全相同；因此下一步不应把精力放在重复比较这几个相同函数的文本。
2. A/B completion/reclaim 的调用/调度框架确有差异；B tx_clean 统计的正确语义已明确为调用次数，不是 descriptor 数量。
3. DMA reset poll interval 与 Rockchip glue 存在差异，但还没有运行时因果证据。
4. **首个行为分歧点仍未定位。** 当前最值得继续读的是 A/B TX timer/NAPI/IRQ 触发关系、stmmac_tx_clean() 全部差异、Rockchip gmac clock/reset/init 路径，以及 DMA API/IOMMU 映射配置；不进行新硬件采集。


## 10. N9-P0 计数器语义首轮溯源（B-native 6.1.99）

固定源码：unifreq/linux-6.1.y-rockchip @ e1ae5c80f59ecd3f7cdd285c35110d21d42923d8。

| 统计字段 | 源码位置/触发条件 | 可解释内容 | 不可解释内容 |
|---|---|---|---|
| tx_clean | stmmac_main.c / stmmac_tx_clean() 入口处无条件 ++ | clean 函数调用次数 | 不是 descriptor 数、TX frame 数或物理发送数 |
| tx_pkt_n | stmmac_main.c / stmmac_tx_clean()：last segment 且 status 不含 tx_err 时 ++ | 驱动完成路径认可的 TX packet 计数 | 不证明 RGMII/PHY/对端交付 |
| q0_tx_pkt_n | per-queue txq_stats[queue].tx_pkt_n；与 tx_pkt_n 同一完成统计路径 | 指定 TX queue 的完成包统计 | 不等于 queue submit 次数 |
| tx_normal_irq_n | dwmac4_lib.c：DMA channel interrupt status 含 DMA_CHAN_STATUS_TI 时 ++ | 收到并识别 TX normal interrupt 的次数 | 不能代表所有 TX clean 调度来源 |
| MMC TX GB frame/octet | mmc_core.c 从 MMC TX_OCTETCOUNT_GB / TX_FRAMECOUNT_GB 寄存器读取并累加 | MAC MMC good+bad 聚合统计寄存器读值 | 不是 good-only 分类，也不是对端接收证明 |

因此 B-native 某快照的 tx_clean=213 应改读为“TX clean routine 被调用 213 次”；tx_pkt_n=7 / q0_tx_pkt_n=7 则表明驱动 clean/completion 统计路径记录了 7 个无 TX error 的 last-segment packet。tx_normal_irq_n=0 只表示该计数器没有记录到 DMA TI normal interrupt；不能据此排除 TX timer/NAPI 等其他 clean 调度来源。

### 10.1 IRQ 与 timer 调度路径

A 6.1.134：
- stmmac_tx_clean() 在 dirty_tx != cur_tx 时通过 pending_packets 输出待清理状态；
- stmmac_napi_poll_tx()/stmmac_napi_poll_rxtx() 在 clean 返回后检查 pending_packets，再 arm TX timer。

B-native 6.1.99：
- stmmac_tx_clean() 在 dirty_tx != cur_tx 时直接调用 stmmac_tx_timer_arm()；
- NAPI poll 调用 clean routine，clean 与 timer arm 的组织位置和 A 不同。

两者的 timer arm 所在层级不同，但仅凭静态调用位置不能证明 B 的 timer 实际触发过，也不能解释某次统计快照中的 IRQ 来源。下一步应固定比较 stmmac_tx_timer_arm() 的实现、timer callback、IRQ handler 对 NAPI scheduling 的调用顺序，以及 B 版 qstats 的导出/聚合代码。

### 10.2 MMC 计数器注意事项

MMC GB 字段命名与源码定义均指向 good+bad aggregate 类计数。驱动 ethtool 读取会调用 MMC counter read/accumulate 路径；若 MMC 配置了 RESET_ON_READ，读取本身会消费硬件计数并累加软件 shadow。故不同时间的 ethtool -S 快照不能简单相减或当作独立、无副作用的瞬时读数，必须保留读取顺序与基线状态。

### 10.3 证据状态

- tx_clean 的调用次数语义：**固定源码已确认**。
- tx_pkt_n / per-queue tx_pkt_n 的 completion accounting 语义：**固定源码已确认**。
- tx_normal_irq_n 的 TI interrupt increment 条件：**固定源码已确认**。
- B 快照中 213 次 clean 是否对应 timer、NAPI 或其他具体调度：**未确认**。
- B 的 MMC 读数与目标帧物理发送的逐帧关联：**未确认**。

## 11. N9 新增样本：传统/通用 Linux 6.18.7X 实机链路与 DHCP（2026-12-08）

独立报告：[N9 传统 Linux 6.18.7X 网口链路与 DHCP 失败](./PANTHER-X2-PROJECT-A-N9-GENERAL-LINUX-6.18.7X-DHCP-FAIL-20261208.md)。

样本 ID：**N9-GENERAL-6.18.7X-DHCP-FAIL**。本样本与 N8-5/N8-7 的 6.18.63 单帧 trace、N8-9 的 6.1.134/6.1.99 A/B 运行快照严格隔离。

- 实机已观察：`eth0` 可置为 UP；`rk_gmac-dwmac fe010000.ethernet` 初始化；RTL8211F PHY 绑定；RGMII 配置；随后链路为 1Gbps/Full，RX/TX flow control。
- 实机已观察：ISC DHCP Client 4.4.3-P1 正常启动并多次打印 DHCPDISCOVER；单轮尝试结束时报告 `No DHCPOFFERS received`，没有获得租约。
- 独立用户空间问题：`dhclient-script` 因当前 `/bin/sh` 不支持 `$((arith))` 而报错。该问题可能影响租约后的地址/路由配置，但不能解释没有收到 DHCPOFFER。
- 证据边界：客户端日志不能证明帧已物理发出或被对端收到；无对端 pcap、网关 ping 或双向 TCP/UDP 证据。不能据此定位 TX/RX/回程断点。
- 包体身份边界：本轮未核对实际镜像 manifest、精确 kernel release/source commit、构建 Run/Artifact 与 SHA-256。6.18.7X 是当前测试包标签；不能把它直接等同于已冻结的 6.18.67 计划输入，也不能将打包正确性记为已验证。
- 条件性判断：**若包体打包正确，本次结果支持“传统/通用 Linux 6.18+ 在 Panther X2 上仍未实现可用基础网络通信”的阶段性结论**；目前不应推广为所有 6.18+ 内核的普遍结论。
- 不追加探针、不重复 DHCP；若后续需要提升证据等级，先只读核对本次实际镜像身份与既有 Artifact/SHA，不先重建或刷写。

本样本不涉及 B1 RAM-only 环境，也不恢复已关闭的 Project B / 6.12 GMAC 调查。
