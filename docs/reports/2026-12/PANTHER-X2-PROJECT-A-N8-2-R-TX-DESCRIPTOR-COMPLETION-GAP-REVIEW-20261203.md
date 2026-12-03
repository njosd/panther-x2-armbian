# Panther X2 Project A：N8-2-R / STMMAC TX 回调至 descriptor 完成边界审查（2026-12-03）

## 1. 结论摘要

本报告只审查 **STMMAC TX callback 接受请求之后，到 DWMAC4 TX descriptor writeback/reclaim 之间**的代码路径，并与黄金 6.1.65、6.1.116 对照。

最重要的纠正：

**N8-2 的 `dev_direct_xmit()` 通过并不等于 TX descriptor 已提交。**

Linux 6.18.63 的 `stmmac_xmit()` 存在两个条件性“丢弃但返回 `NETDEV_TX_OK`”路径：

1. `dma_map_single()` 映射失败：记录 `Tx DMA map failed`，释放 skb、增加 STMMAC 私有 `tx_dropped`，仍返回 `NETDEV_TX_OK`。
2. EST max-SDU 条件命中：增加 `max_sdu_txq_drop`，释放 skb，并通过共同错误出口返回 `NETDEV_TX_OK`。

因此 N8-2 记录的最终 `-ETIMEDOUT` 只证明测试进入 RX completion 等待并超时；它没有证明测试帧完成 DMA mapping、descriptor OWN handoff、tail-pointer doorbell 或 TX completion。

另一个重要结论：**6.18.63 的一般 TX callback→descriptor completion 路径并非完全没有实机证据。** N7 已经对另一帧实际观察到 DMA mapping、OWN、tail pointer、writeback、reclaim，369/369 trace entries 完整。N7 证明的是该次 N7 帧成功，不得转用为 N8-2 的逐帧证据。

当前判断：源码没有发现 6.18 普通线性小帧 TX 路径的无条件黄金回归；N8-2 的具体帧是否走过 DMA mapping 成功分支仍无直接记录。当前 BL-1 实机没有由本次仓库审查直接读取，故不虚构新的运行时观测。

## 2. 固定源码身份与来源限制

| 版本 | 源码端点 | 证据等级 |
|---|---|---|
| 6.1.65 | `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc` | 高置信度候选源码；历史 Image 尚未二进制级绑定 |
| 6.1.116 | `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e` | 已锁定源码端点 |
| 6.18.63 | `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f` | 已锁定目标源码端点 |

6.1.65 的来源限制必须继续保留；不得把候选 checkout 写成历史 Image 的精确构建来源。

## 3. N8-2 的 direct-xmit 返回值究竟证明什么

N8-2 自测试的逻辑是：调用 `dev_direct_xmit(skb, 0)`，若返回值非零则记录 TX submission failed 并退出；若返回 0，则继续等待 RX completion，超时后报告 `-ETIMEDOUT`。

固定 6.18.63 `net/core/dev.c` 的 `__dev_direct_xmit()`：

- 检查 netdev running/carrier；
- 检查 skb validate 结果；
- 检查 TX queue frozen/stopped；
- 调用 `netdev_start_xmit()`；
- 将驱动回调返回值直接返回给调用者。

因此 N8-2 最终进入 RX timeout 分支，说明 `dev_direct_xmit()` 没有向测试程序返回非零错误。它说明请求通过了 direct-xmit 的前置检查，并且驱动回调返回了 `NETDEV_TX_OK`。

**它不说明驱动已成功 DMA map，更不说明 OWN 已交给 DMA。**

## 4. 关键发现：6.18.63 的 silent-drop-success 分支

固定 `stmmac_main.c: stmmac_xmit()` 中，普通非 GSO、非 jumbo、无 fragment 的小帧会执行：

```c
dma_addr = dma_map_single(priv->device, skb->data,
                          nopaged_len, DMA_TO_DEVICE);
if (dma_mapping_error(priv->device, dma_addr))
        goto dma_map_err;
```

错误出口：

```c
dma_map_err:
        netdev_err(priv->dev, "Tx DMA map failed\\n");
max_sdu_err:
        dev_kfree_skb(skb);
        priv->xstats.tx_dropped++;
        return NETDEV_TX_OK;
```

由此可得：

- DMA mapping 失败时，skb 会被释放；
- 不会完成正常 descriptor OWN handoff；
- 不会有对应的正常 TX descriptor completion；
- 但 netdev callback 返回 `NETDEV_TX_OK`；
- 上层 N8-2 仍可能继续等待 RX，最后表现为 timeout。

EST max-SDU 检查位于发送函数前段，仅当 `priv->est`、`est->enable` 和对应队列 `max_sdu` 条件成立且帧长超限时才触发。N8-2 的帧为 60 bytes；现有资料没有证明当时 EST/max-SDU 实际启用或配置值，故将其列为**条件性候选**，不推断为实际触发。

N8-2 归档没有保存完整、可关联到该次测试的 dmesg/私有统计前后差值。因此目前不能确认 `Tx DMA map failed` 是否出现，也不能用测试后累计的普通 TX/RX 统计排除该路径。

## 5. 6.18.63 成功路径：callback 返回前实际做了什么

对本次 60-byte 线性测试帧，6.18.63 普通 skb 路径的关键顺序为：

1. `dma_map_single(..., DMA_TO_DEVICE)` 成功；
2. 保存 DMA address/length/mapping metadata；
3. 将 DMA address 写入首 descriptor；
4. 填写长度、FS/LS、checksum 等 descriptor 字段，此时首 descriptor OWN 尚未发布；
5. 保存 skb 与队列元数据，更新 `cur_tx`；
6. 调用 `stmmac_set_tx_owner()` 发布首 descriptor OWN；
7. `netdev_tx_sent_queue()` 更新 netdev TX accounting；
8. 调用 `stmmac_enable_dma_transmission()` 宏；
9. `stmmac_flush_tx_descriptors()` 执行 `wmb()`，计算新 tail address 并调用 `stmmac_set_tx_tail_ptr()`；
10. arm TX timer；
11. 返回 `NETDEV_TX_OK`。

这里必须纠正一个容易误读的源码细节：

### 5.1 DWMAC4 的 per-packet doorbell 是 tail pointer，不是 generic poll-demand callback

Panther 的 Synopsys ID 为 0x51；固定 6.18.63 `hwif.c` 的 0x51 hwif 项选择：

- MAC ops：`dwmac510_ops`
- DMA ops：`dwmac410_dma_ops`

`dwmac410_dma_ops` 注册 `start_tx`、`stop_tx`、`set_tx_tail_ptr` 等操作，但没有注册 `enable_dma_transmission` callback。6.18 的 `stmmac_enable_dma_transmission()` 宏在 callback 缺失时返回 `-EINVAL`，而调用处不检查该返回值；因此该调用对 Panther DWMAC4 路径不产生 per-packet poll-demand 写入。

真正的 per-packet 提交动作是：

- `stmmac_flush_tx_descriptors()` 中的 `wmb()`；
- `stmmac_set_queue_tx_tail_ptr()` 计算 `dma_tx_phy + cur_tx * desc_size`；
- `dwmac4_set_tx_tail_ptr()` 将 tail address 写入对应 DMA TX channel 的 TX_END_ADDR 寄存器。

接口 open/DMA 初始化时的 `dwmac4_dma_start_tx()` 则设置 channel ST，并置 `GMAC_CONFIG.TE`；它是 DMA channel 启动前置，不是每帧重新执行的 doorbell。

所以 N8-2 真正需要留下记录的 TX 关键节点是：**DMA mapping result → descriptor prepare → OWN handoff → TX_END_ADDR tail-pointer write → descriptor writeback**。

## 6. Descriptor completion / reclaim 的证据语义

DWMAC4 writeback helper 的状态判定：

- OWN 仍为 1：`tx_dma_own`，DMA 仍拥有 descriptor；
- OWN 清零但不是 last descriptor：`tx_not_ls`；
- last descriptor 且 ERROR_SUMMARY 置位：`tx_err`；
- last descriptor、OWN 清零、ERROR_SUMMARY 清零：`tx_done`。

随后 `stmmac_tx_clean()`：

1. 检查当前 dirty descriptor；
2. 若仍为 DMA OWN 则停止本轮 reclaim；
3. 观察到 OWN 清零后执行 `dma_rmb()`；
4. 检查 last-segment TX status/error；
5. DMA unmap；
6. clean/release descriptor；
7. consume skb；
8. 前移 `dirty_tx` 并更新 netdev completed queue；
9. 若仍有 pending packet，安排后续 TX clean。

这些步骤可以证明 DWMAC4 对 descriptor 的完成状态及驱动回收；**不读取或复核 RGMII 引脚上的帧内容**。

TX completion 是异步发生的。ndo_start_xmit 返回不等待硬件 completion。TX IRQ 的 TI/TBU 进入 TX handling/NAPI；TX timer 是补充的 clean 调度机制。未记录 IRQ/NAPI/descriptor 的逐帧事件，就不能从最终 RX timeout 反推 TX completion 成败。

## 7. 黄金基线与 6.18.63 对照

### 7.1 普通小帧 `stmmac_xmit()`

- 6.1.65 与 6.1.116 的 `stmmac_xmit()` 函数体在既有四版本审计中确认一致。
- 三版本普通线性 skb 都使用 `dma_map_single(..., DMA_TO_DEVICE)` 并检查 `dma_mapping_error()`。
- 三版本 mapping failure 都可能在 netdev callback 返回 `NETDEV_TX_OK` 的同时丢弃 skb；因此这不是 6.18 独有的返回值语义。
- 6.1.65/6.1.116 在 mapping 前已经推进部分 queue bookkeeping 并挂接 skb；6.18 将线性 head mapping 前移到 queue bookkeeping/ skb 关联之前，失败清理顺序更稳妥。
- 6.18 新增 EST max-SDU 条件 drop；只有 EST/max-SDU 实际启用且长度超限时才触发。没有证据表明 N8-2 当时命中该分支。

### 7.2 Descriptor OWN 与 writeback

- `dwmac4_set_tx_owner()` 的 OWN 发布语义三版本一致。
- DWMAC4 writeback 的 OWN、LAST、ERROR_SUMMARY 判定三版本一致。
- `stmmac_tx_clean()` 的 OWN 检查、`dma_rmb()`、DMA unmap、descriptor release、skb consume 主顺序一致。
- 6.18 主要调整 per-queue/per-CPU 统计与 pending-packet/timer 协作；未发现改变普通 skb OWN handoff 或 completion 判定的无条件回归。

### 7.3 Tail pointer 与 DMA enable

- 6.1.65/6.1.116 的 flush helper 计算 descriptor size，执行 `wmb()`，再写 TX tail pointer。
- 6.18 将 descriptor-size 计算收敛到 `stmmac_get_tx_desc_size()` / `stmmac_set_queue_tx_tail_ptr()`，保留 `wmb()` 后写 tail pointer 的顺序。
- 6.18 的 queue-aware `enable_dma_transmission` callback 变化不构成 Panther 0x51 的直接行为变化：`dwmac410_dma_ops` 没有该 callback，tail-pointer callback 才是 DWMAC4 per-packet doorbell。

### 7.4 Completion timer 差异

既有 D3-4 审计确认 TX coalescing timer 默认值从 6.1.65 的 1000us 变为 6.1.116/6.18 的 5000us；6.18 还调整 pending NAPI 条件。它可能影响 TX clean 的调度时间，不改变 DMA mapping、OWN handoff 或 tail-pointer doorbell。N8-2 没有保存 TX IRQ/NAPI/timer 事件，因此不能据此认定 completion timer 是故障原因。

**源码审查结论：未发现 6.18.63 普通线性小帧 TX callback→descriptor completion 的无条件黄金回归。** 仍需把 Panther 实际 register-map/queue/channel 运行状态与单次测试事件关联；不能把源码结构相同当作运行时成功。

## 8. 已有实机观测：N7 与 N8-2 必须分开

### N7（另一轮测试，已验证）

N7 6.18.63 的 64-byte 测试帧已实际观察到：

- `stmmac_xmit` 入口帧内容；
- DMA mapping；
- descriptor OWN handoff；
- channel 0 tail-pointer 更新；
- DWMAC4 writeback：`des3=0x30000000`、OWN=0、ERROR_SUMMARY=0、`ret=0/tx_done`；
- DMA unmap 与 skb reclaim；
- 369/369 trace entries 完整，无 overrun/drop。

因此 N7 已经提供**一般 6.18.63 TX callback→descriptor completion/reclaim 路径成功的一次实机证据**。禁止重跑 N7 或重复它的四个核心探针。

### N8-2（原始单次 MAC loopback，未定位）

N8-2 只记录：

- `dev_direct_xmit()` 没有返回非零提交错误，随后进入 RX 等待；
- 最终 `rx_seen=0`、`length_ok=0`、`data_ok=0`、`-ETIMEDOUT`；
- 测试后接口累计 TX/RX 统计，不是本次测试的单帧增量。

N8-2 没有保存其测试帧对应的 DMA mapping 成功记录、descriptor index/OWN、tail-pointer、TX writeback、TX IRQ/NAPI 或 reclaim 记录。

因此：
- 不能说 N8-2 的 TX descriptor 一定没有提交；
- 不能说 N8-2 的 TX descriptor 一定完成；
- 也不能把 N7 的成功结果移植成 N8-2 的逐帧成功证据。

## 9. 当前 BL-1 实机观测条件

用户本轮说明设备环境已经恢复到 3E BL-1。本次审查只访问仓库源码和归档资料，没有 Panther X2 shell/serial 连接，故没有执行或伪造当前 BL-1 的运行时读取。

仓库中的 3E SU08G PREPARE-ONLY 包归档明确属于 build/package-only，不能作为当前 BL-1 实机运行状态的证据；它与用户本轮报告的当前环境状态必须分开记录。

当前没有可由本次会话直接读取的 N8-2 原始运行态。若 N8-2 当时的完整 dmesg 仍有保存，首先只需查找：
- `Tx DMA map failed`
- EST/max-SDU drop 相关日志
- STMMAC 私有 `tx_dropped` / `max_sdu_txq_drop` 统计
- N8-2 测试前后 TX queue / IRQ / NAPI 事件

若原始日志已丢失，不能通过当前 BL-1 的空闲 descriptor 状态倒推 N8-2 历史事件。

## 10. 下一步最小化方案

1. 不重跑 N8-2，不改 N8-2 原包，不重复 N7 探针。
2. 若 N8-2 原始完整 dmesg/统计仍在，先只读查找上述 mapping/drop 证据。
3. 在决定任何新帧测试前，先只读确认当前 BL-1 内核身份、STMMAC/DWMAC4 驱动绑定、TX queue/IRQ/NAPI 状态，以及现有 trace/kprobe/debugfs 能力。
4. 若历史 N8-2 证据不可恢复，而用户仍希望实机闭合该边界，再单独设计一个新的、独立 run ID 的单帧 TX-only 诊断；它不是 N8-2 重跑，也不依赖 RX loopback 成功。诊断必须把 mapping failure / max-SDU drop 与 descriptor OWN / tail-pointer / writeback / reclaim 关联到同一帧。
5. 新诊断是否需要窄范围 trace patch、重新构建或写入 SU08G，须在只读前置核对后单独说明风险与操作，并取得明确授权。当前不构建、不写卡、不启动新帧。

## 11. 最终状态

| 事项 | 结论 |
|---|---|
| 6.18.63 普通 TX 源码路径 | 静态审查完成，未发现无条件黄金回归 |
| `NETDEV_TX_OK` 语义 | 不能证明 DMA mapping/descriptor commit；存在 silent-drop-success |
| DWMAC4 per-packet doorbell | TX tail pointer write；generic enable callback 在 Panther 0x51 路径未注册 |
| N7 TX callback→descriptor completion | 已有一次完整实机 PASS，禁止重复 |
| N8-2 对应帧 TX completion | 未验证，缺逐帧记录 |
| 当前 BL-1 运行态 | 用户报告已恢复；本次未直接读取 |
| 新的实机补充测试 | 仅有设计条件，未执行、未授权写卡 |

本报告仅归档固定源码静态对照与已有实机证据边界；没有修改驱动/内核/配置，没有构建、刷写、重启、发包或访问 Panther X2。
