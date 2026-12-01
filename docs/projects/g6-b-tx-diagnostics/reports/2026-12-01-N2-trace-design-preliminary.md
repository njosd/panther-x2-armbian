# G6-B N2：同帧 TX 观测设计初审（2026-12-01）

- 状态：N2 IN PROGRESS；本报告是第一轮离线源码核验，不代表 N2 完成
- 内核源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 目标：将数据流证据与每层硬件配置/有效性证据并行检查
- 操作边界：只读取固定源码与既有构建报告；未访问 Panther 实机、未构建、未烧录、未挂载 tracefs/debugfs、未注册探针、未发送帧

## 1. 本轮确认的核心方法

以真实 TX 数据流为主线，在每个边界同时检查该层的软件执行证据和必要硬件条件。不是先把所有硬件模块做一次大扫荡，也不是只追踪软件而把硬件状态留到最后。

| 分类 | 含义 | 本轮处理方式 |
|---|---|---|
| H0 基础前提 | 供电/IO-domain、clock、reset、pinctrl、PHY/RGMII 物理连线等 | 只在数据流到达相关层时核对必要项；复用已完成黄金基线和 G0–G5 证据，不重做无关全量审计 |
| H1 模块运行条件 | netdev/queue、DMA channel/ring、MAC TX enable、IRQ/NAPI、PHY link 等 | 与对应软件边界同步核对 |
| H2 性能/优化 | burst、coalescing、EEE、缓存/时延调优等 | 基础 TX 未通过前不作为首轮排障变量 |

## 2. 固定源码中已核验的静态 tracepoint

以下不是根据通用 Linux 文档推测，而是直接读取目标内核 commit 的源码：

- `include/trace/events/net.h` blob `dbc2c5598e35adfe0cc953231db91fcd6bbcb751`
- `include/trace/events/dma.h` blob `69cb3805ee81caebbd770d284651c6984e673e36`
- `include/trace/events/skb.h` blob `b877133cd93a80f6b130fab64f334ecdeab8c8fd`
- `kernel/dma/mapping.c` blob `35e4556b9556648a435484aafafb71cbe956d02e`
- `include/linux/dma-mapping.h`：确认 `dma_map_single()` 宏最终进入 `dma_map_single_attrs()` → `dma_map_page_attrs()` → `dma_map_phys()`

### B：网络核心事件字段

| 事件 | 该 commit 的实际记录字段 | 对同帧的用途 | 限制 |
|---|---|---|---|
| `net:net_dev_queue` | `skbaddr`、`len`、`name`、`net_cookie` | 记录 skb 进入 netdev 队列 | 没有 payload、MAC 或 EtherType |
| `net:net_dev_start_xmit` | `name`、`queue_mapping`、`skbaddr`、VLAN 字段、`protocol`、`ip_summed`、`len`、`data_len`、header offsets、GSO 字段、`net_cookie` | 确认目标设备、队列、skb 指针、长度和协议 | 不记录完整 payload/hash |
| `net:net_dev_xmit` | `skbaddr`、`len`、`rc`、`name`、`net_cookie` | 记录驱动 ndo_start_xmit 返回状态 | rc 不是物理 TX 结果 |

同一 skb 通过 `skbaddr` 关联 B 与 C；不能仅用长度或计数器关联不同帧。

### D：DMA API 事件字段及路径确认

| 事件 | 实际记录字段 | 结论边界 |
|---|---|---|
| `dma:dma_map_phys` | device、`phys_addr`、`dma_addr`、`size`、`dir`、`attrs` | 可观察 DMA 映射结果；事件本身不含 skb 指针 |
| `dma:dma_unmap_phys` | device、`addr`、`size`、`dir`、`attrs` | 可观察 unmap；不直接证明 DMA 已成功发送 |

目标 `stmmac_xmit()` 的普通线性 skb 路径调用 `dma_map_single(..., DMA_TO_DEVICE)`。本 commit 的 DMA API 实现把 `dma_map_single()` 展开到 `dma_map_phys()`，并在该函数中发出 `dma_map_phys` tracepoint；unmap 路径同理。因此该静态事件确实覆盖当前普通线性 skb 的 DMA mapping API 路径。映射失败时不会形成成功的 map 事件，需结合驱动返回/错误路径判断。

### E：skb 生命周期事件字段

| 事件 | 实际记录字段 | 用途与限制 |
|---|---|---|
| `skb:consume_skb` | `skbaddr`、`location` | 关联驱动完成后 skb 被 consume；不等于线上收帧 |
| `skb:kfree_skb` | `skbaddr`、`location`、`rx_sk`、`protocol`、`reason` | 区分 skb 释放/丢弃路径；需结合 location/reason 解读 |

## 3. C/D/E 候选 kprobe 设计

固定源码核验：

- `stmmac_xmit(struct sk_buff *skb, struct net_device *dev)` 是目标普通 skb 的 TX 入口；函数体中执行 DMA mapping、描述符准备、OWN 发布及队列提交。
- `stmmac_tx_clean()` 检查 descriptor status；OWN 仍置位则停止 reclaim；OWN 清除后执行 `dma_rmb()`，检查 TX 状态、unmap DMA buffer、consume skb 并释放 descriptor。
- `dwmac4_set_tx_owner(struct dma_desc *p)` 将 TDES3 OWN 位置位；入口探针可在 OWN 发布前读取 descriptor 内容，但需确认精确运行时符号及探针读取语法。
- `dwmac4_wrback_get_tx_status(struct stmmac_extra_stats *x, struct dma_desc *p, void __iomem *ioaddr)` 读取 TDES3，检查 OWN、LAST 和 ERROR_SUMMARY，并返回状态。入口/返回探针可观察 descriptor 指针及返回状态。
- 既有 G6-B 构建报告已记录相关符号和 DWARF5；`struct dma_desc` 为 16 bytes，des0/des1/des2/des3 offsets 为 0/4/8/12。目标源码的 DWMAC4 定义中，TDES3 OWN=bit31、LAST=bit28、FIRST=bit29、ERROR_SUMMARY=bit15；TDES2 buffer1 length 为 bits 13:0，TDES3 packet size 为 bits 14:0。

候选最小探针：

1. `stmmac_xmit` entry + return：记录 skb/dev 参数和 NETDEV_TX_OK/BUSY 返回值。
2. `dwmac4_set_tx_owner` entry：记录 descriptor 指针、DES2/DES3（发布 OWN 前的准备状态）。
3. `dwmac4_wrback_get_tx_status` entry + return：记录 descriptor 指针、回写 DES3 和状态返回值。
4. 仅当上述点不能解释 tail-pointer 提交时，再考虑 `dwmac4_set_tx_tail_ptr`；不得默认扩大探针数量。

注意：`stmmac_xmit`、`stmmac_tx_clean` 可能存在编译优化/constprop；只能按当前 vmlinux/System.map 中实际符号名注册。不得假定源码函数名必然是可用探针名。函数参数读取必须再按 arm64 ABI 和 kprobe event fetcharg 规则完成静态核验。

## 4. A–G 数据流 × 硬件配置 × 证据矩阵（第一轮）

| 边界 | 数据流证据 | 同步核对的硬件/运行条件 | 当前证据/缺口 |
|---|---|---|---|
| A 用户态 AF_PACKET | socket、ifindex、MAC、帧长度/标识、sendto 返回/errno | eth0 已注册且 UP/RUNNING；无需把 PHY link 当作 socket 成功的证明 | check-only 已通过；现有 sender 固定 marker，无 run_id/sequence/hash |
| B 网络核心 | queue/start_xmit/xmit 三事件；skbaddr 贯穿 | netdev TX queue 存在、队列映射有效 | 事件字段已由源码核验；目标机运行时尚未注册 |
| C STMMAC | xmit entry/return、skb、queue、长度、返回码 | 驱动已 bind、netdev open、TX queue 未停止、STMMAC 私有队列/ring 可用 | 源码路径已审；本轮不重复实机测试 |
| D DMA | map/unmap event、DMA addr/size/dir；descriptor DES2/DES3 | DMA mask/address width、DMA channel/ring、descriptor 地址和映射方向 | map/unmap 事件路径已证实；映射事件不携带 skb 指针，需单帧隔离+时间/长度/设备关联 |
| E completion/reclaim | wrback status、OWN/LAST/error、consume/free | DMA channel 完成状态、IRQ/NAPI 调度和 reclaim 运行 | 源码顺序已核验；运行时未观察 |
| F MAC/PHY | link/carrier、ethtool stats、必要时寄存器只读证据 | MAC TX enable、MTL/DMA 状态、RGMII pinmux/clock/reset/IO-domain、PHY link | 既有记录为 RGMII/1Gbps/Full/carrier=1；MAC寄存器和 TXD/TXC 波形未验证 |
| G 对端 | iMac pcap 匹配 MAC/EtherType/长度/唯一 payload 标识 | 同一 LAN/VLAN/交换机可见性、en0 抓包过滤器 | 既有三次测试未被 iMac 抓到；后续需重新启动抓包并单独授权单帧 |

## 5. 第一轮建议的最小观测集合

静态 tracepoint：
- `net:net_dev_queue`
- `net:net_dev_start_xmit`
- `net:net_dev_xmit`
- `dma:dma_map_phys`
- `dma:dma_unmap_phys`
- `skb:consume_skb`
- `skb:kfree_skb`

动态探针候选：
- `stmmac_xmit` entry/return
- `dwmac4_set_tx_owner` entry
- `dwmac4_wrback_get_tx_status` entry/return

初始不启用 function_graph/function tracer（目标 kernel config 未启用 CONFIG_FUNCTION_TRACER）。不要求安装 trace-cmd/perf/bpftrace；若 tracefs 可用，先评估内核 trace event 的文本输出与 BusyBox 基础命令是否足够。只有确认输出保存/解析确有缺口，才将额外用户态工具纳入一次性诊断镜像。

## 6. NOT OBSERVED / 尚未完成的静态核验

- netdev tracepoint 的实际运行时 `format` 文件尚未读取；源码字段已核验，但运行时 format 仍需在 N3 挂载后验证。
- kprobe/kretprobe 的 arm64 参数 fetcharg 语法、实际符号可注册性、探针输出格式尚未验证。
- `stmmac_xmit` 与 `dwmac4_wrback_get_tx_status` 在目标最终 vmlinux 中的精确符号绑定/偏移仍需和该次构建的 System.map/vmlinux 对齐复核；不只依赖源码。
- descriptor 地址与 skb 的直接指针关联尚未形成；DMA tracepoint 不记录 skbaddr。首轮只允许单帧、短时间窗口、单一 eth0 测试条件做关联；若仍不足再考虑补充探针。
- trace buffer sizing、trace 输出采集/保存方式及事件 filter 的字段语法待确定。
- MAC TX enable/MTL 状态的安全只读入口尚未核实；不预设可用 debugfs。
- TXD/TXC/PHY 电气波形、交换机内部转发行为不由软件 trace 覆盖。

## 7. 是否需要新增诊断工具 / 烧录判断

当前判断：**尚无证据要求加入 trace-cmd、perf、bpftrace 或完整 tracing 工具链。** 目标内核已编译静态 tracepoint、kprobe/kretprobe、event tracing；tracefs 当前未挂载只是运行时可见性状态，不等于功能缺失。

潜在需要纳入一次性镜像的内容仅保留为候选：
1. 若现有 `g6b-tx-once` 的固定 marker 不足以可靠关联 A–G，准备带唯一 run_id/sequence 的 sender v2；
2. 若 BusyBox 无法安全保存/读取所需 trace 输出，准备轻量 trace capture 脚本或小型辅助程序；
3. 仅在证明必要后，才考虑额外用户态解析工具。

不先加工具、不先重编内核、不先烧录。先完成 N2 剩余静态核验，再决定是否有一份集中的 PREPARE-ONLY 诊断镜像。任何烧录仍须用户另行授权，且仅 SU08G。

## 8. 下一步

N2 继续只做离线静态核验：
1. 将当前精确 vmlinux/System.map 的符号名、地址和 DWARF 信息与探针候选逐项对齐；
2. 核验 arm64 kprobe 参数读取规则和 kretprobe 返回值读取方式；
3. 固定 descriptor 字段读取与最小输出格式；
4. 决定 sender v2 是否必要；
5. 完成 trace filter、采集和清理设计。

本报告不授权 N3 临时挂载 tracefs/debugfs，也不授权 N4 注册事件/探针，更不授权接口状态转换或任何数据帧发送。
