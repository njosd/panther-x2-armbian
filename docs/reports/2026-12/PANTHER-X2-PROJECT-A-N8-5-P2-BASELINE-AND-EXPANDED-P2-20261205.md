# Panther X2 Project A：N8-5 初始 P2 尝试与扩展 P2 实机结果（2026-12-05）

## 1. 报告范围与结论摘要

本报告归档 N8-5 初始 P2 实机观测，以及增加六类内部探针后的扩展 P2 单帧实机观察。回溯此前对话后，确认初始 P2 已有 P0、P1、P2_OWN、P3 命中记录；P2_DMA 与 P2_TAIL 未观察到记录。初始 P2 不是“没有任何有效运行时数据”，而是 TX 路径已有前后端观察、中间 DMA/Tail 环节存在证据缺口。

**核心结论：**

1. 初始 P2 已形成部分有效实机运行时记录：P0、P1、P2_OWN、P3 命中；P2_DMA、P2_TAIL 无记录。它是有价值但不完整的基线，不能写成整轮没有运行时数据。
2. 2026-12-05 扩展 P2 完成一次且仅一次 64-byte AF_PACKET 发送，trace 缓冲区记录 13/13 条事件；P0、P1、P2_OWN、六类扩展 P2 探针及 P3 观察点均有相应记录。
3. 本次帧的 TX Tail MMIO 写入/回读一致，Tail callback 返回 0，队列索引推进到 1。
4. `P2_DMA_CB rc=-22` 与既有 N8-2-R 对 Panther Synopsys ID 0x51 的静态源码结论一致：DWMAC4 的 `dwmac410_dma_ops` 未注册通用 `enable_dma_transmission` callback，该可选 callback 缺失时宏返回 `-EINVAL`，调用点忽略该返回值；Panther 每帧实际 doorbell 是 TX Tail pointer 写入。因此不能把此 `-22` 误判为 `dma_map_single()` 失败或 DMA 传输失败。
5. 本次 P3 只记录到原始 `status=00000000 last=1`，尚不足以单独认定 DWMAC4 writeback 的 `tx_done`；也没有对端抓包或 RGMII/PHY 物理观测，不能宣称物理发射成功。

**总体判断：初始 P2 已证明 TX 路径命中 P0/P1/P2_OWN，并观察到 P3 清理点，但 DMA/Tail 中间环节没有探针记录；扩展 P2 针对该缺口增加内部探针，首次直接观察到 DMA callback 返回值、Tail callback、Tail MMIO 写入/回读及启动状态。扩展结果把“中间环节没有记录”收敛为“Tail 提交成功，DMA callback -EINVAL 与已知可选 callback 缺失语义一致”。描述符 writeback 完成语义及 MAC→RGMII→PHY 物理发送仍未闭合。**

## 2. 测试身份与运行条件

| 项目 | 本次扩展 P2 记录 |
|---|---|
| 日期 | 2026-12-05 |
| 设备 | Panther X2 |
| 内核 | `Linux 6.18.63+ #1 SMP Fri Dec 4 13:07:39 UTC 2026 aarch64` |
| 设备树型号 | `Panther X2` |
| 测试接口 | `eth0` |
| 网卡链路 | RTL8211F，1Gbps / Full（本轮启动后观察） |
| 发送工具 | `/usr/local/bin/n85-tx-once` |
| 工具身份 | 静态 AArch64 ELF；build ID `329e1221e841a3ce36fbd5ee839ace4eec9bc835` |
| Trace | tracefs 挂载于 `/sys/kernel/tracing`；`tracer=nop`；trace_printk 记录可用 |
| 发送次数 | 恰好一次；工具报告一次 send call 接受 64 bytes |

本轮开始前，`eth0` 原为 DOWN。用户明确允许本测试会话临时执行 `ip link set dev eth0 up`；执行后接口为 UP/LOWER_UP，RTL8211F 链路达到 1Gbps/Full。此处只记录本轮测试前置操作，不代表授权永久修改或其他网络配置变更。

发送命令返回：

```text
N8-5: sending exactly one 64-byte frame on eth0
destination=ff:ff:ff:ff:ff:ff ethertype=0x88b5 marker=N85T sequence=00000001
sendto accepted 64 bytes; one send call completed
```

这证明 AF_PACKET `sendto` 接受 64 bytes，不等于证明数据已经从 MAC/RGMII/PHY 物理出线或被对端收到。

## 3. 初始 P2 与扩展 P2 的对照

### 3.1 初始 P2（扩展探针之前）

回溯 2026-12-04 前序对话，初始 P2 的结果被明确记录为：

- P0：命中。
- P1：命中。
- P2_OWN：命中。
- P2_DMA：没有记录。
- P2_TAIL：没有记录。
- P3：命中。

这组结果的意义是：发送路径已到达 P0/P1 和首描述符 OWN 观察点，后续也观察到 P3 清理路径；但原有探针没有在 DMA callback 与 Tail 更新位置形成记录。因此当时不能判断 P2_DMA/Tail 中间环节究竟未执行、未触发原有插桩条件，还是原有观测点/插桩覆盖不足。尤其不能仅凭“没有记录”断言 DMA 操作失败或 Tail 寄存器没有写入。

| 初始 P2 探针 | 前序记录 | 可支持的结论 |
|---|---|---|
| P0 | 命中 | TX 驱动路径观察到帧 |
| P1 | 命中 | 有 DMA 地址/长度观察 |
| P2_OWN | 命中 | 有首描述符 OWN 相关观察 |
| P2_DMA | 无记录 | DMA 中间环节当时没有可用观测 |
| P2_TAIL | 无记录 | Tail 更新当时没有可用观测 |
| P3 | 命中 | 后续清理路径观察点命中，但不能单凭此项判定 writeback 成功 |

初始 P2 的价值在于准确定位了观测缺口：**P0/P1/P2_OWN 与 P3 两端有记录，P2_DMA/P2_TAIL 中间缺记录。** 这也是后来增加 DMA callback、start 状态、Tail callback 和 Tail MMIO 探针的直接依据。

另有一次 2026-12-04 G4-P1 启动/测试尝试，实际启动身份与预期不符，BusyBox 不兼容脚本导致 PID1 退出并触发 kernel panic；该次没有 TX 硬件证据。它是独立的失败尝试，不得覆盖或混同上述初始 P2 的部分有效结果。

### 3.2 扩展 P2 新增的六类探针

### 3.2 扩展 P2 新增的六类探针

扩展 P2 新增并在内核中实际观察到以下六类探针：

| 探针 | 本次观测 | 证据含义 |
|---|---|---|
| `P2_DMA_CB` | `q=0 rc=-22` | 可选 DMA transmission callback 的返回值；结合固定源码审查，属于 Panther DWMAC4 未注册该 callback 的预期返回，不是 DMA mapping 失败证据 |
| `P2_START_ENTER` | `chan=0 txctl_before=00080010` | 观察到 DMA TX start 入口 |
| `P2_START_ST` | `txctl=00081011 st=1` | 观察到 channel ST 状态为 1 |
| `P2_START_TE` | `gmac_config=08078203 te=1` | 观察到该次 start 路径中 TE 位为 1 |
| `P2_TAIL_CB` | 本次帧 `index=1 tail=e0182010 rc=0` | Tail callback 成功返回 |
| `P2_TAIL_MMIO` | 本次帧写入 `e0182010`，回读 `e0182010` | TX_END_ADDR 写入值与回读值一致 |

### 3.3 两次结果究竟说明什么

- **针对初始缺口补齐观测**：初始 P2 的 P0/P1/P2_OWN/P3 已命中，而 P2_DMA/P2_TAIL 无记录；扩展 P2 把 DMA callback、TX channel start 状态、TE、Tail callback 和 Tail MMIO 分别记录。
- **尾指针提交得到直接证据**：本次帧 Tail MMIO 写入/回读一致，Tail callback 返回 0，`cur_tx=1`。
- **`-22` 的解释被源码审查收敛**：它与可选 `enable_dma_transmission` callback 缺失相符，不应被当成 mapping failure 或“DMA 没有传输”的直接证据。
- **仍缺 descriptor 完成闭环**：P3 原始 status 尚未完成位定义解码；当前不能等同于 N8-2-R 报告中完整的 OWN/LAST/ERROR_SUMMARY/writeback/reclaim 证据。
- **没有物理层结论**：sendto 接受、Tail 提交、启动状态和 P3 原始记录都不能替代对端 pcap 或 RGMII/PHY 物理观测。

## 4. 扩展 P2 原始 trace 摘录

本次 tracefs 输出头部：

```text
# tracer: nop
# entries-in-buffer/entries-written: 13/13   #P:4
```

13 条记录全部在缓冲区中；该输出未报告本轮缓冲区丢失。与本次发送关联的完整关键记录如下（保留原始时间戳和参数）：

```text
ip-249 [002] 549.512703: dwmac4_set_tx_tail_ptr:
  N85 P2_TAIL_MMIO q=0 txctl=00080010 st=0 reg=00001120
  value=e0182000 readback=e0182000
ip-249 [002] 549.512711: stmmac_set_queue_tx_tail_ptr.isra.0:
  N85 P2_TAIL_CB q=0 index=0 tail=e0182000 rc=0
ip-249 [002] 549.515172: dwmac4_dma_start_tx:
  N85 P2_START_ENTER chan=0 txctl_before=00081010
ip-249 [002] 549.515179: dwmac4_dma_start_tx:
  N85 P2_START_ST chan=0 txctl=00081011 st=1
ip-249 [002] 549.515182: dwmac4_dma_start_tx:
  N85 P2_START_TE chan=0 gmac_config=08078203 te=1
n85-tx-once-257 [002] 647.478477: stmmac_xmit:
  N85 P0 q=0 len=64 frame=ff ff ff ff ff ff 0a 6a 87 9e b9 67 88 b5
  4e 38 35 54 00 00 00 00 00 00 00 01 00 00 00 00 00 00 00 00
  00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00
  00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00
n85-tx-once-257 [002] 647.478496: stmmac_xmit:
  N85 P1 q=0 dma=0x00000000de71a000 len=64
n85-tx-once-257 [002] 647.478502: stmmac_xmit:
  N85 P2_OWN q=0 first_desc=0
n85-tx-once-257 [002] 647.478504: stmmac_xmit:
  N85 P2_DMA_CB q=0 rc=-22
n85-tx-once-257 [002] 647.478508: dwmac4_set_tx_tail_ptr:
  N85 P2_TAIL_MMIO q=0 txctl=00081011 st=1 reg=00001120
  value=e0182010 readback=e0182010
n85-tx-once-257 [002] 647.478509: stmmac_set_queue_tx_tail_ptr.isra.0:
  N85 P2_TAIL_CB q=0 index=1 tail=e0182010 rc=0
n85-tx-once-257 [002] 647.478510: stmmac_xmit:
  N85 P2_TAIL q=0 cur_tx=1
<idle>-0 [000] 647.478566: stmmac_tx_clean.constprop.0:
  N85 P3 q=0 desc=0 status=00000000 last=1
```

## 5. 关键源码语义校正：`P2_DMA_CB rc=-22`

既有仓库报告 [N8-2-R：STMMAC TX callback 至 descriptor completion 边界审查](PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md) 已确认：

- Panther Synopsys ID 0x51 选择 `dwmac510_ops` 与 `dwmac410_dma_ops`。
- `dwmac410_dma_ops` 没有注册通用 `enable_dma_transmission` callback。
- `stmmac_enable_dma_transmission()` 在 callback 缺失时返回 `-EINVAL`；发送路径调用处忽略该返回值。
- DWMAC4 每帧实际 doorbell 是 `stmmac_flush_tx_descriptors()` 执行内存屏障后，经 `stmmac_set_queue_tx_tail_ptr()` 写 TX_END_ADDR。
- `dwmac4_dma_start_tx()` 是接口启动阶段的 channel ST / GMAC_CONFIG.TE 设置，不是每一帧都重新调用的 doorbell。

因此，本次 `P2_DMA_CB rc=-22` 应标记为**与已知可选 callback 缺失语义一致**，不能标记为 DMA mapping failure。DMA mapping 失败是另一条 `dma_map_single()/dma_mapping_error()` 错误路径；本次 P2_DMA_CB 记录没有证明命中该路径，也没有单独证明 DMA 硬件已读取描述符。

## 6. 时间顺序与逐帧归因

本次 trace 中：

- `P2_TAIL_MMIO/P2_TAIL_CB` 的 index 0 记录发生在 549.512 秒。
- `P2_START_ENTER/ST/TE` 发生在 549.515 秒。
- 本次唯一测试帧的 P0 至 P3 记录发生在 647.478 秒。

因此，`P2_START_*` 是本次帧发送前已发生的通道启动观察，不能描述成该帧触发了 DMA start。该时间线反而显示：通道 start 状态在本帧提交前已经被观察到；本帧随后推进了 Tail index 0→1。

本帧的直接顺序为：

```text
P0 frame (64 bytes)
  -> P1 DMA address/length observation
  -> P2_OWN first_desc=0
  -> P2_DMA_CB rc=-22 (optional callback absent semantics)
  -> P2_TAIL_MMIO write/readback match
  -> P2_TAIL_CB rc=0, index=1
  -> P2_TAIL cur_tx=1
  -> P3 raw descriptor status observation
```

## 7. 证据等级与未决问题

| 判断 | 状态 | 说明 |
|---|---|---|
| AF_PACKET sendto 接受 64 bytes | **已验证** | 工具报告一次 send call 接受 64 bytes |
| 驱动观察到目标 64-byte 帧 | **已验证** | P0 帧内容、长度与 marker/sequence 可见 |
| 本帧 DMA 地址/长度观察 | **已验证** | P1 记录 q=0、64 bytes 和 DMA address；不等于硬件 DMA 读取完成 |
| 首描述符编号 | **已验证** | P2_OWN 记录 first_desc=0 |
| 可选 enable-DMA callback 缺失返回 -EINVAL | **与静态源码一致** | 不是 dma_map_single mapping failure 的证据 |
| 通道 ST=1、TE=1 | **已观察（发送前）** | P2_START 时间早于本次帧约 98 秒 |
| 本帧 TX_END_ADDR 写入/回读一致 | **已验证** | reg=0x1120，value=readback=e0182010 |
| 本帧 Tail callback 成功 | **已验证** | rc=0，index=1 |
| 队列 cur_tx 推进 | **已验证** | cur_tx=1 |
| P3 descriptor 已被 DMA 正常完成 | **未闭合** | 仅有 status=0、last=1 原始值；尚需按本补丁所读字段和 writeback 位定义解码 |
| MAC→RGMII→PHY 物理发射 | **未验证** | 无波形或线侧观测 |
| 对端收到本帧 | **未验证** | 本轮没有对端 pcap 结果 |

特别说明：N8-2-R 报告中的 DWMAC4 `tx_done` 判定依赖 writeback OWN 清零、LAST 及 ERROR_SUMMARY 等语义，并结合 TX clean/reclaim 路径。不能只凭本次 P3 的 `status=00000000 last=1` 原始输出，未经字段定义核对就宣布 writeback PASS。

## 8. 与既有 N7/N8-2 证据的关系

- N7 已有独立的一帧完整 TX descriptor writeback/reclaim 实机证据；本报告不重复 N7，也不把 N7 的完成结果移植为本次 N8-5 帧的结果。
- N8-2-R 是源码静态审查，解释了 Panther DWMAC4 per-packet Tail doorbell 与可选 callback 的语义；它不是本次 N8-5 帧的运行时结果。
- 本次扩展 P2 为新的单帧运行时记录，不能与 N7、N8-2 或 Project B 历史帧合并成同一帧时间线。

## 9. 后续最小方向

1. 保留本次 trace 原始输出，不重发本帧、不清空或覆盖原始记录。
2. 先核对本次 P3 探针读取的具体 descriptor 字段、status 位定义和 `last` 来源，明确它是否能映射到 DWMAC4 writeback 的 OWN/LAST/ERROR_SUMMARY 判定。
3. 对照当前 N8-5 补丁中 `P2_DMA_CB` 的具体插桩调用点，确认其对应的可选 `enable_dma_transmission` callback；已有静态审查表明 `-EINVAL` 是预期的缺失 callback 结果。
4. 若 P3 证据不足，再设计只针对 descriptor writeback/reclaim 缺口的最小补充观察；不得重复已有 P2 Tail MMIO 观察。
5. 物理发射与对端交付仍是独立证据层，不从软件 trace 推断 PASS。

本报告不要求或执行新的设备操作、发包、构建、写卡、驱动重载或配置修改。

## 10. 最终结论

**初始 P2 已有部分有效运行时数据：P0、P1、P2_OWN、P3 命中，P2_DMA、P2_TAIL 无记录；扩展 P2 则针对这两个中间观测缺口补充探针，并形成 13/13 trace 单帧记录。** 扩展结果进一步证明本帧进入 STMMAC TX 路径，记录了 DMA 地址/长度和首描述符，成功写入并回读 TX Tail pointer，Tail callback 返回 0 且队列索引推进。此前容易误判的 `P2_DMA_CB rc=-22` 与 Panther DWMAC4 可选 callback 未注册的已知源码行为一致，不代表 DMA mapping 失败。

**当前证据终点是 TX Tail 提交成功；P3 writeback 语义尚待解码，物理出线和对端接收均未验证。**
