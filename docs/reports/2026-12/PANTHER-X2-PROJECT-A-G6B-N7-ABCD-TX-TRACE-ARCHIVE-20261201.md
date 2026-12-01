# Project A G6-B N7：ABCD-TX 发送路径与外部观测归档

- 日期：2026-12-01
- 测试编号：N7
- Run ID：`C4E91A72`
- 目标：验证单个 64-byte ABCD 测试帧从用户态提交到 STMMAC/DMA 发送处理路径，并核对 iMac 外部抓包结果。
- 环境：Panther X2 / RK3566 / Linux 6.18.63，SU08G TF 的 RAM-only 诊断环境。
- 本报告性质：测试记录与阶段性分析；不授权新的硬件操作、寄存器写入、构建、写卡或系统修改。

## 1. 测试边界

本轮只发送一次目标帧，采集内核 trace，并在 iMac 的 en0 上按 EtherType `0x88b5` 抓包。未更改内核、驱动、DTB、网络配置或系统服务；未触碰 eMMC 和旧 64GB TF（SN64G）。

## 2. 发送端记录

| 字段 | 记录 |
|---|---|
| Run ID / sequence | `C4E91A72` / `1` |
| Interface | `eth0`，ifindex `2` |
| Source MAC | `42:a4:20:89:2d:11`（仅存于受控原始记录；公开报告不复述） |
| Destination MAC | Broadcast |
| EtherType | `0x88b5` |
| Frame / payload length | 64 / 32 bytes |
| `sendto()` | `64` |
| `sendto_errno` | `0` |
| `boundary_A` | `PASS` |
| `wire_delivery` | `NOT_VERIFIED` |
| Sender exit | `0` |

Payload SHA-256：`e3ee372bc5d95aa492ddd3436138c450dacc6bdb45cbca367624e28bb467ed25`。

完整原始帧仅保存在用户控制的原始记录中；公开仓库不复制 MAC 地址或完整原始帧。

### 2.1 发送脚本观察

Shell 输出出现 `/bin/sh: [: not found`，源于条件判断使用了当前 `/bin/sh` 不支持的写法。脚本随后继续运行，sender 实际执行一次，返回 64，退出码为 0。该脚本问题需修正记录，但不改变本次 sender 已执行一次的事实；不重发目标帧。

## 3. iMac 外部抓包

- Interface：`en0`
- Filter：`ether proto 0x88b5`
- Packets captured：`0`
- Packets received by filter：`13358`
- Packets dropped by kernel：`0`
- PCAP：`g6b-C4E91A72.pcap`
- PCAP size：24 bytes（空抓包头）
- PCAP SHA-256：`84d574a2ce7d10abbbd59cd7c94ccb9e96ac3f5cada39fc68d15f396801ebb6a`

结论仅为：本次 iMac en0 抓包未捕获到目标帧。不能仅凭该结果定位 MAC、MAC-to-PHY、PHY、链路、交换机或抓包端中的哪一处未交付。

## 4. 内核 trace 关键路径

trace 中与目标帧对应的事件顺序：

1. `net_dev_queue`
2. `net_dev_start_xmit`
3. `frame_bytes`
4. `stmmac_xmit`
5. `dma_map_phys`
6. `tx_owner`
7. `tail_ptr`
8. `net_dev_xmit`
9. `wb_status`
10. `dma_unmap_phys`
11. `consume_skb`

关键值：

- `frame_bytes` 与 sender 提供的目标帧内容一致。
- `stmmac_xmit`：skb length 64，`data_len=0`。
- DMA device：`fe010000.ethernet`；direction：`TO_DEVICE`；length：64。
- TX descriptor 中 DMA 地址与本次映射地址一致。
- channel 0 tail pointer 更新已记录。
- `net_dev_xmit` 返回 0。
- 随后记录 writeback、DMA unmap 和 skb 回收。

这证明目标帧经过了本次 trace 覆盖的 Linux 软件发送路径及驱动/DMA 描述符处理步骤；**不证明 MAC 已将帧送上 RGMII，也不证明 PHY 已产生物理发送信号**。

### 4.1 Trace 完整性

原始导出文件：

- 文件名：`g6b-C4E91A72-export.txt`
- 原始大小：79,482 bytes
- 原始 SHA-256：`4c46d6e638bfce37381c7990757d174e24989daf2bdfc39e4aacdc939f061982`
- iMac 原始路径：`/Users/osd/Desktop/g6b-C4E91A72-export.txt`（仅用于来源识别，不作为仓库路径）

完整性核验：

- `G6B_BEGIN`、`G6B_END`、`__G6B_STATE_BEGIN__` 均存在。
- trace header：369/369 entries。
- 事件计数总数：369。
- `overrun`、`commit overrun`、`dropped events`、`read events` 均为 0。
- CPU after-stats：CPU0 368 entries、CPU3 1 entry、CPU1/CPU2 0；无丢失或 overrun。

事件计数：

| 事件 | 数量 |
|---|---:|
| `kfree_skb` | 356 |
| `tracing_mark_write` | 2 |
| `net_dev_queue` | 1 |
| `net_dev_start_xmit` | 1 |
| `frame_bytes` | 1 |
| `stmmac_xmit` | 1 |
| `dma_map_phys` | 1 |
| `tx_owner` | 1 |
| `tail_ptr` | 1 |
| `net_dev_xmit` | 1 |
| `wb_status` | 1 |
| `dma_unmap_phys` | 1 |
| `consume_skb` | 1 |

356 个 `kfree_skb` 主要是测试期间背景 ARP（EtherType 0x0806）和 IPv4（0x0800）流量；没有证据表明它们是本次目标 `0x88b5` 帧的丢弃事件。

原始 trace 含设备 MAC、内核指针和本机路径等细节，按仓库 `evidence/README.md` 隐私规则不直接提交未脱敏原件。原件由用户本机保存；本报告保存原件文件名、大小、SHA-256 和脱敏后的技术结论。

### 4.2 DWMAC4 TX writeback 状态的精确源码解码

固定 6.18.63 源码端点：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`。

- `dwmac4_descs.h` 定义：`TDES3_OWN=BIT(31)`、`TDES3_LAST_DESCRIPTOR=BIT(28)`、`TDES3_FIRST_DESCRIPTOR=BIT(29)`、`TDES3_ERROR_SUMMARY=BIT(15)`。
- 本次 trace 的 `des3=0x30000000` 表示 FIRST_DESCRIPTOR 与 LAST_DESCRIPTOR 置位；OWN 清零；ERROR_SUMMARY 清零。
- `dwmac4_wrback_get_tx_status()` 先检查 OWN，再检查 LAST_DESCRIPTOR，之后检查 ERROR_SUMMARY；若无错误摘要则返回 `tx_done`。同版本 `common.h` 定义 `tx_done=0x0`。
- 因此本次 `wb_status ret=0` 与 `des3=0x30000000` 一致：DWMAC4 对该单描述符帧报告完成，且没有报告 descriptor TX error summary。

这是比 `net_dev_xmit rc=0` 更强的硬件描述符完成证据；但它仍是 MAC/DMA 驱动可见的 writeback 状态，不是 RGMII 波形、PHY 电信号或外部对端收帧证明。

### 4.3 G6-A 前置记录交叉核对：状态不完整

此前 G6-B interface-open 记录包含：PAGE_POOL RxQ-0、RTL8211F PHY IRQ=POLL、DWMAC4 AXI burst、PTP 注册、RGMII 配置，以及 1Gbps Full Duplex / carrier=1。它们支持接口和 PHY link 已进入运行状态。

但此前记录没有留下以下项目的明确结果：
- DWMAC4 software reset 是完成、超时还是产生 warning；
- TX/RX ring 数量及分配结果；
- IRQ 和 NAPI 的完整初始化证据。

既有 G6-A 规则明确要求证明 DWMAC4 software reset 完成；若没有完成证据、发生 timeout 或 warning，应 STOP，不得仅凭 netdev 注册或后续 packet TX 结果把 G6-A 标成 PASS。

因此：**G6-A 前置记录目前为 EVIDENCE INCOMPLETE，不得补记为 PASS。** N7 已经执行的单帧 trace 及其真实观察结果仍然有效；其后观察到 descriptor writeback 完成，不足以反向证明当时的 software reset 结果。不得为了补齐记录而重发 N7 帧或重复已完成的发送路径测试。

## 5. Trace 控制器状态与清理

控制器：`/bin/g6b-trace.sh`，来源脚本：`scripts/panther-x2-g6-b-trace/g6b-trace.sh`。

本轮发现一个控制器状态衔接问题：

- `start` 启用本轮 trace 资源。
- `stop` 关闭本轮资源，但恢复原始 `tracing_on=1`。
- `capture` 要求 `tracing_on=0`。
- 首次 capture 因状态条件不符失败；手动置 `tracing_on=0` 后导出成功。

这是 trace 控制器的 stop/capture 状态管理问题，不是 Panther 网卡故障证据。后续应修正控制器逻辑，避免重复出现。

最终清理状态：

- 控制器管理的 tracepoint/kprobe 均关闭并清理。
- tracefs 挂载及控制器创建的资源已清理。
- 原始 `tracing_on=1` 状态已恢复。
- 捕获证据已导出并核验。
- 自定义 `frame_bytes` kprobe 已禁用但仍注册；用户明确不要求额外删除，RAM-only 环境下重启可清除。无需为此额外重启。

## 6. 结论分级

### 已验证

1. 用户态 `sendto()` 成功提交 64-byte 测试帧。
2. `stmmac_xmit` 观察到的帧内容与 sender 目标帧一致。
3. 目标帧经过 `stmmac`、DMA mapping、TX descriptor ownership、tail pointer 更新、writeback、DMA unmap 和 skb 回收等 trace 覆盖步骤。
4. trace 共 369 个事件，完整性统计无 overrun、commit overrun 或 dropped events。
5. iMac en0 本次未捕获目标帧。
6. G6-B open 日志有 1Gbps Full Duplex / carrier=1 等运行状态，但 G6-A software reset 结果及 ring/IRQ/NAPI 证据未记录；G6-A 前置证据状态为 INCOMPLETE。
6. trace 控制器资源已清理，原始 tracing 状态已恢复。

### 尚未验证

1. MAC 是否实际向 MAC-to-PHY 接口输出该帧。
2. RGMII 时钟、接口时序和信号是否正常。
3. PHY 是否实际发出该帧。
4. 物理链路和交换机路径是否交付该帧。
5. iMac 抓包位置及接收路径是否能观察到该帧。

### 阶段性判断

本轮没有发现目标帧在已观测 Linux 软件发送路径中的失败证据；但 DMA/descriptor/writeback 记录不等同于 PHY 物理发送成功。当前未闭合区段为**驱动交接之后至外部抓包之前**。此外，G6-A software reset 的前置记录仍不完整，不能标记 PASS。不得据此认定 PHY 故障或硬件损坏。

## 7. 后续约束与下一步

- 不重做本轮已完成的 skb、DMA mapping、descriptor ownership、tail pointer 检查。
- 不重发同一目标帧以重复证明已有结果。
- 不将 N7 descriptor writeback 结果倒推为 G6-A software reset PASS；优先从既有日志/证据补核，若原始结果不存在则如实保留 INCOMPLETE，不重复开接口或发包。
- 不重启设备以清除已禁用的自定义 kprobe。
- 下一步先做主机侧、只读的 MAC→PHY 路径研究：核对 6.18.63 与黄金基线 6.1.65/6.1.116 的 MAC/RGMII/clock/PHY 接口配置、相关驱动调用顺序和寄存器语义；并复用已归档的 Project B 证据，不恢复 Project B 专项排障。
- 只有在静态研究指出明确证据缺口后，才提出一项最小化、只读实机验证；执行前另行说明目标、命令、影响和停止条件，并取得明确授权。
- 不修改内核、驱动、DTB、时钟、PHY、网络服务或系统配置。

## 8. 证据索引

| 证据 | 位置 / 标识 | SHA-256 |
|---|---|---|
| 完整 trace 导出原件 | 用户 iMac：`g6b-C4E91A72-export.txt`，79,482 bytes | `4c46d6e638bfce37381c7990757d174e24989daf2bdfc39e4aacdc939f061982` |
| iMac pcap | 用户 iMac：`g6b-C4E91A72.pcap`，24 bytes | `84d574a2ce7d10abbbd59cd7c94ccb9e96ac3f5cada39fc68d15f396801ebb6a` |
| Sender | Run ID `C4E91A72`，sequence 1 | 见本报告 §2 |
| Trace 状态账本 | 原始 trace 文件尾部 `__G6B_STATE_BEGIN__` | 见本报告 §4.1、§5 |

原始 trace/pcap 不在本提交中作为未脱敏文件公开；此报告是仓库内的脱敏记录与证据索引。


## 9. 后续 MAC→PHY 源码审计

已完成后续只读源码对照，精确解码 N7 的 DWMAC4 writeback，并核对 6.1.65、6.1.116 与 6.18.63 的 link-up / TX clock / MAC enable 顺序。结论及下一项最小只读观察见 [N7 MAC→PHY 边界源码审计](./PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md)。
