# G6-B N2：双黄金基线与社区案例交叉核查（2026-12-01）

- 状态：N2 IN PROGRESS；离线交叉核查补充报告
- 目标源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 黄金基线：6.1.65 `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`；6.1.116 `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`
- 操作边界：只读既有仓库报告、固定源码、GitHub Actions 记录和公开社区讨论；未访问 Panther 实机、未修改配置、未挂载 tracefs/debugfs、未注册探针、未构建/烧录、未发送帧

## 1. 必须复用的既有 Panther 证据

本报告不是重新做一遍 STMMAC 四版本源码审计。以下专题已完成，后续 N2/N7 只引用其结论并把它们转化为观测点：

1. [6.1.116 vs 6.18.63 普通 STMMAC TX 路径对照](../../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md)
2. [6.1.116 vs 6.18.63 DWMAC4 reset/queue/channel 对照](../../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md)
3. [四版本 D3-4 TX descriptor 条件分支审计](../../../reports/2026-11/PANTHER-X2-B2-0-DIRECTION-3-D3-4-TX-DESCRIPTOR-REMAINING-BRANCHES-20261125.md)
4. [四版本 STMMAC/DWMAC4/DMA 静态审计结项](../../../reports/2026-11/PANTHER-X2-B2-0-DIRECTION-3-CLOSEOUT-20261125.md)
5. [既有 Linux 6.18.63 TX trace observability 审计](../../../reports/2026-11/PANTHER-X2-B2-1-TX-TRACE-OBSERVABILITY-AUDIT-20261125.md)
6. [G0.5 ABCD sender 与观测夹具设计](../../../reports/2026-11/PANTHER-X2-G0-5-ABCD-TX-SENDER-AND-OBSERVABILITY-FIXTURE-20261126.md)

## 2. 两条黄金基线对照结果

| 项目 | 6.1.65 黄金 | 6.1.116 黄金 | 6.18.63 目标 | G6-B 处理 |
|---|---|---|---|---|
| 普通线性 skb 的 stmmac_xmit 主体 | 与 6.1.116 函数体相同 | 基准 | 普通路径顺序有调整，但 DMA map、mapping_error、descriptor address/length、OWN handoff、tail-pointer flush 均保留 | 不预设 6.18 的普通 TX submit 有缺陷；观察每个交接点 |
| DWMAC4 descriptor helper | 与 6.1.116 相同 | 与 6.1.65 相同 | 普通 descriptor 的地址、长度、FS/LS、OWN 位域和 helper 主体保持 | 不重写 descriptor 格式；记录 DES0–DES3 |
| OWN/barrier | 普通路径有 OWN 发布前的 DMA 写屏障 | 同样有 | 同样保留；tail-pointer flush 前有 wmb | 不能仅凭外部 OWN 案例就添加 barrier；观测 OWN 发布和 tail-pointer 调用 |
| completion/reclaim | OWN 检查、dma_rmb、unmap/release | 同一功能顺序 | 同一功能顺序 | 观察 status、unmap、consume_skb 的同帧顺序 |
| TX coalescing timer | 默认 1000 us | 默认 5000 us | 5000 us，并加入 netdev_xmit_more 相关 IOC 决策 | 是 completion/NAPI 时序差异，不改变初次 descriptor handoff；先作为背景观察，不作为首轮修复 |
| TSO 多 descriptor mapping bookkeeping | mapping 记录在 first descriptor，存在过早 unmap 风险 | 改为 last descriptor，避免共享 linear buffer 尚被 DMA 读取时提前 unmap | 保留修正后行为 | 首轮 AF_PACKET 小帧强制线性、非 GSO/TSO；6.1.65 特殊 TSO 差异不外推为普通帧根因 |
| DWMAC4 DMA reset | 见既有四版本 D3-3 报告 | reset 前有 1500 ms 等待；失败作为错误返回 | 无该等待；reset poll 失败 warning 后继续 DMA/channel/ring 配置 | 属 G6-A interface-open/DMA-init gate，不是 G6-B 单帧发送节点；若 reset 未证实成功，G6-B 必须 STOP |

### 2.1 基线结论

- 6.1.65 与 6.1.116 的普通 `stmmac_xmit()` 主体相同；两条黄金基线的 DWMAC4 普通 descriptor helper 也一致。
- 6.1.65→6.1.116 的明确 TX 差异之一是 TSO 多 descriptor mapping 生命周期修正；计划测试的 64-byte 线性 AF_PACKET 帧不进入该分支。
- 6.1.65→6.1.116 的 TX coalescing timer 1000→5000 us 影响完成回收时序；不解释首个 descriptor 是否被 DMA 取走。
- 6.1.116→6.18.63 普通 skb 主路径仍保留 mapping、OWN、tail pointer 和 completion/reclaim 关键环节。6.18 的 queue-aware callback 变化对 Panther DWMAC4 不构成直接回归，因为 Panther DWMAC4 ops 未注册该通用 callback。
- reset delay/error policy 是实质差异，但边界在 G6-A。不得把 G6-A reset 假设与 G6-B 的 TX trace 混在一起；先核实 reset 成功与否，不能靠 TX 失败倒推 reset 一定失败。

### 2.2 证据等级限制

- 6.1.65 源码端点是高置信度候选，尚非历史 Image 的二进制级构建绑定。
- 6.1.116 有实机 1Gbps/Full 正常基线及源码对照端点，但历史 Image 与源码端点也不应夸大为密码学级绑定。
- 因此本项目将它们作为已验证工作基线状态和高置信度源码对照；任何“黄金源码一定等于历史运行二进制”的说法均不成立。

## 3. 社区相似案例检索结果

### Case C1 — DWMAC4 descriptor OWN 长时间不归还（2023）

公开 netdev 讨论报告：stmmac watchdog 因 TX queue timeout 触发；`dwmac4_wrback_get_tx_status()` 持续看到 descriptor OWN 未清，queue timer 反复触发。作者怀疑 `dma_wmb()/wmb()` 屏障顺序，但没有给出已验证根因或最终修复。

**对 Panther 的价值：**
- 支持把 OWN handoff、tail-pointer 通知、wrback status 作为同一帧最重要的观测边界。
- 不支持直接补 barrier：该案例的平台、内核版本、负载与 Panther 不同；而 Panther 6.1.65/6.1.116/6.18 普通 skb 路径已有屏障源码证据。
- 本轮最小观测应同时记录 descriptor OWN 和 tail-pointer 软件调用，避免把“OWN 被置位”误当作 DMA 已取走 descriptor。

来源：[netdev discussion — stmmac reset by netdev watchdog due to TX queue timeout](https://lists.openwall.net/netdev/2023/02/22/144)。

### Case C2 — RK3588 DWMAC4 fatal bus error / DMA channel stall（2026-11）

2026-11-20 的公开 patch 报告 RK3588-Tiger 在 suspend-to-RAM resume 后偶发 FBE：DMA channel 状态可停滞，问题可能只留下 `fatal_bus_error_irq` ethtool 统计；patch 提议将 FBE 从普通 TX hard error 中分离并触发 global recovery。2026-11-24 的 review 还指出 patch 本身有中断路径和 PM 时序等未解决问题，因此不能把 patch 当成已合并、成熟的修复。

**对 Panther 的价值：**
- G6-A/G6-B 观察记录中应保留可用的 `fatal_bus_error_irq`、DMA error/status 统计；如果没有该统计项，明确记为不可用。
- 这是 RK3588 + suspend/resume 的 RX DMA stall 案例，不是 RK3566 首次 TX 失败的直接复现；当前没有 Panther suspend/resume 证据，不提升为根因候选。
- 不复制 patch、不触发 down/up、不进行寄存器写入。只有观察到 FBE 证据后，才针对性审查目标 6.18.63 对应中断路径。

来源：[LKML patch](https://lore.kernel.org/netdev/20261120-stmmac_dma_fatal_error-v1-1-acd57921af57@cherry.de/)；[review discussion](https://lists.openwall.net/linux-kernel/2026/11/24/1925)。

### Case C3 — 2026 XDP TX barrier 讨论

近期 netdev XDP multi-buffer TX 讨论指出，XDP 路径对 OWN/barrier 的调用顺序可能存在问题；讨论明确区分普通 `stmmac_xmit()` 与 XDP TX 路径。

**对 Panther 的价值：**
- 作为提醒：STMMAC 不同 TX 子路径不能混为一谈。
- 当前 sender 是 AF_PACKET 普通 skb，不是 XDP；该案例不直接适用，首轮不加入 XDP 工具、配置或测试。
- 仅保留“普通 skb 路径和 XDP 路径分别审计”的边界。

来源：[netdev XDP multi-buffer TX discussion](https://lists.openwall.net/netdev/2026/09/27/133)。

## 4. ARM64 kprobe 参数 ABI：固定源码核验

目标源码的 `Documentation/trace/kprobetrace.rst` 定义：
- `$argN` 仅用于函数入口参数读取（N 从 1 开始）；
- `$retval` 用于 kretprobe 返回值；
- 指针解引用使用 `+/-OFFS(FETCHARG)`；
- 参数读取是 best-effort，受 ABI 和参数传递方式限制。

目标源码 `kernel/trace/trace_kprobe.c` 的 `FETCH_OP_ARG` 路径调用 `regs_get_kernel_argument(regs, n)`。同一 commit 的 ARM64 `arch/arm64/include/asm/ptrace.h` 明确把第 0–7 个参数映射到保存寄存器 x0–x7。

因此，对本项目普通函数指针参数：
- `stmmac_xmit(skb, dev)`：`$arg1` = x0 = skb，`$arg2` = x1 = net_device。
- `dwmac4_set_tx_owner(desc)`：`$arg1` = x0 = descriptor。
- `dwmac4_wrback_get_tx_status(x, desc, ioaddr)`：`$arg2` = x1 = descriptor；kretprobe 的 `$retval` 从返回寄存器读取。
- `dma_map_page_attrs(dev, page, offset, size, dir, attrs)`：前六个参数在 x0–x5；kretprobe 可记录参数与 DMA address 返回值，但需核对实际函数原型和是否被 inline/改名。

**限制：** 以上是 ABI 级静态映射，不代表目标运行时 kprobe event parser 已接受某条具体定义，也不证明符号可被 kallsyms 解析或不在 blacklist。具体事件定义仍需在 N2 完成静态语法审查，注册/格式验证留给单独授权的 N4。不得把示例语法直接写入设备。

## 5. 修订后的分层观测设计

### 5.1 首轮静态 tracepoint（最小核心）

| 事件 | 作用 |
|---|---|
| `net:net_dev_queue` | 记录 skb 进入 netdev TX 队列 |
| `net:net_dev_start_xmit` | 记录设备、queue_mapping、skbaddr、protocol、len |
| `net:net_dev_xmit` | 记录 ndo_start_xmit 返回码 |
| `dma:dma_map_phys` | 记录 phys/DMA address、size、direction |
| `dma:dma_unmap_phys` | 记录解除映射 |
| `skb:consume_skb` | 记录完成回收 |
| `skb:kfree_skb` | 记录释放/丢弃路径 |

### 5.2 首轮候选 kprobe（按数据流层次排列）

| 优先级 | 位置 | 最少字段 | 价值 |
|---|---|---|---|
| 必需候选 | `stmmac_xmit` entry | skb、dev、skb len/data、固定 magic/run_id/sequence 字节 | 把 A/B 的同一 skb 和 payload 关联到 C |
| 必需候选 | `dma_map_page_attrs` entry + return | dev/page/offset/size/dir/attrs、DMA return address | 将 DMA mapping 与当前 skb 上下文关联；补足 dma_map_phys 不含 skbaddr 的缺口 |
| 必需候选 | `dwmac4_set_tx_owner` return | descriptor pointer、DES0–DES3 | 记录 OWN 已由软件置位后的 descriptor |
| 必需候选 | `dwmac4_set_tx_tail_ptr` entry | priv/ioaddr/tail_ptr/channel | 记录驱动实际进入 tail-pointer MMIO 写入函数及目标值；不等于寄存器读回或 DMA fetch |
| 必需候选 | `dwmac4_wrback_get_tx_status` entry + return | descriptor pointer、原始 DES3、status return | 记录 OWN 是否仍在、LAST/error 位和驱动观察到的完成状态 |
| 条件候选 | `stmmac_tx_clean.constprop.0` entry/return | 实际保留参数、清理数量 | 仅在 status 与 unmap/consume 关联不清时增加；需以最终符号/反汇编确认参数优化 |
| 条件候选 | `dwmac4_dma_start_tx` | priv/ioaddr/channel | 属于接口 open/DMA start 的 G6-A 证据；不是每帧都触发，不作为 G6-B 单帧必需探针 |
| 条件候选 | `napi:napi_poll`、`irq:irq_handler_entry/exit` | napi/irq、work/budget/handler | 仅当 completion/reclaim 不出现时作为时序背景，首轮不默认全开 |

### 5.3 debugfs 描述符快照

既有源码审计确认 STMMAC 在 `CONFIG_DEBUG_FS` 下提供 `descriptors_status`，可输出 ring DMA address 和 DES0–DES3。但：
- 需要 debugfs 挂载；
- interface 未 IFF_UP 时可能没有 ring 输出；
- ring 正在被 DMA 并发更新时不是一致性快照；
- 不应高频轮询。

故它仅作为**可选静态辅助快照**：若动态探针不能可靠读取 descriptor，才在安全时点补充；不把 debugfs 设为默认依赖，也不在 N2/N3 擅自挂载。

## 6. 一次性诊断工具准备原则（复用既有 G0.5 设计）

不再重新设计 sender 帧格式。复用 G0.5 已定义的独立 `panther-abcd-tx` 规格：64-byte Ethernet II、EtherType 0x88B5、magic/run_id/sequence/payload digest、完整 frame hex 和 sendto errno。现有 `g6b-tx-once` 固定 marker 版本保持不变，作为历史工具归档。

候选工具/设施按“确实必要才加入”：
1. 优先使用内核现有 trace event + kprobe event 接口；
2. 使用 G0.5 sender 规格实现独立静态 sender（若尚未进入当前镜像）；
3. 使用 BusyBox 现有 shell/awk/od/tee 能力先评估 trace 保存与字段抽取；
4. 只有证明现有工具不能满足输出保存/校验时，才加入一个轻量采集/解析 helper；
5. 不默认加入 trace-cmd、perf、bpftrace、BPF CO-RE 或全局 function tracer。

是否需要重新构建/打包，必须等 N2 完成工具缺口审计后再决定。若需要，所有必要工具和脚本合并为一份 PREPARE-ONLY 镜像，先做静态验收和哈希清单，再单独申请 SU08G 烧录授权。

## 7. N2 剩余未闭合项

1. 将 G6-B 当前启动镜像的 kernel Image SHA256 与 G5-A1/G5-A2 相关 build manifest 精确绑定；仅有相同 source commit/version 不足以证明二进制完全相同。
2. 复核 G6-B 当前实际运行构建的 System.map/vmlinux 中上述候选函数符号地址、符号类型、函数大小、constprop/inline 情况；运行时 `/proc/kallsyms` 可见性留到 N4。
3. 根据 DWARF/反汇编确认 `stmmac_tx_clean.constprop.0` 的实际保留参数和 `dma_map_page_attrs` 的探针位置。
4. 完成每条 kprobe event 定义的静态语法/字段长度审查，确保 descriptor 只读且不越界。
5. 固定 trace buffer 容量、过滤器、单帧采集窗口、导出/清理脚本和 trace drop 统计检查。
6. 将 G6-A reset 完成状态设为 G6-B 发帧的前置 STOP/GO 条件，避免用 packet trace 替代 DMA reset 准入。
7. 最后确定是否真的需要 sender v2/轻量 helper，避免重复实现 G0.5 已定义的规格。

## 8. 当前结论

- 双黄金基线的普通 TX 主链和 DWMAC4 descriptor 编码一致；现有证据不支持先改 descriptor/barrier。
- 社区案例支持把 OWN、tail pointer、DMA FBE 和 completion/reclaim 作为观测重点，但每个案例都有不同内核/平台/负载边界，不能照搬补丁。
- ARM64 kprobe 参数寄存器映射已由目标 6.18.63 源码核验；探针运行时注册仍未验证。
- 诊断工具目前不需要扩张到完整 tracing 套件；优先复用已编入内核的静态事件和定点 kprobe。
- N2 继续 IN PROGRESS；下一步仍是离线核对目标运行镜像的精确 build provenance、符号/反汇编及 probe command syntax。N3/N4 仍 HOLD/需独立授权。


## 9. 额外社区案例：哪些适用、哪些明确不适用

### C4 — TSO context descriptor 导致 TX ring stall（2026-09）

Linux stmmac 上游讨论描述：TSO context descriptor 的 MSS 缓存状态在 DMA mapping 失败路径提前更新，后续 packet tail pointer 越过未 OWN 的 context descriptor，DMA 在该 descriptor suspend，TX ring 无法正常 wrap，最终 watchdog reset。讨论给出的修复是仅在 context descriptor 真正交给 DMA 后更新缓存 MSS。

来源：[netdev patch discussion](https://lists.openwall.net/linux-kernel/2026/09/22/1861)。

适用性：该问题专属 TSO/GSO context descriptor 和特定 mapping error 顺序。G6-B 首轮固定 64-byte、线性、非 GSO/TSO AF_PACKET frame，不触发该分支。该案例支持保留 stmmac_xmit 失败分支与 tail pointer 观察能力，但不支持把 TSO 修复移植到 Panther 普通 skb。

### C5 — TSO resume 后 TX queue timeout（2026-01）

上游报告描述 TSO descriptor 的 last_segment 状态在特定 resume 后未正确重置，造成 FIRST/LAST 标志组合不正确，DMA 停在 descriptor 并触发 TX timeout。

来源：[netdev patch discussion](https://lists.openwall.net/linux-kernel/2026/01/16/722)。

适用性：依赖 TSO 和 suspend/resume 生命周期，当前 Panther 没有此类运行时场景证据；G6-B 单帧非 TSO 测试不命中。作为未来扩展测试的案例，不进入当前首轮探针/工具集合。

### C6 — RK3566/RK3568 RGMII delay enable 顺序修正（2025-03）

Linux Rockchip 上游 patch 为 RK3566/RK3568 增加/使用 DELAY_ENABLE()，并将 GRF interface/delay-enable 配置写入顺序调整到 delay register 写入之前；patch 说明原支持路径未按 RGMII_ID/RXID/TXID 模式正确辅助使能/禁用 MAC delay。

来源：[linux-rockchip patch](https://lists.infradead.org/pipermail/linux-rockchip/2025-March/056557.html)。

适用性：这是 SoC glue/RGMII 模式配置的相关案例，和本项目硬件条件核对有关，但不能仅凭“RK3566”认定 Panther 受影响。必须把 Panther 的 phy-mode、TX/RX delay 值、delay-enable bits、GRF 写入顺序与两条黄金基线和当前 6.18 精确源码逐项对照；已有 GRF 审计已覆盖的项目不重做。G6-B 本轮不写 GRF、不改 delay；若发现差异，只先记录并评审是否已被既有 G4/G5 审计解释。

### C7 — Link up but no traffic：Rockchip RGMII/PHY checklist（2026-09）

公开技术指南将“link up but no traffic”列为需检查 RGMII TX/RX delay 的症状，并建议同时确认 PHY reset、PHY supply/crystal、MDIO/MDC、PHY address strap、125 MHz 时钟与 RGMII delay 由 MAC/PHY/PCB 中恰好一处提供。

来源：[Rock-chip Ethernet PHY debugging guide](https://rock-chip.com/zh/guides/rockchip-ethernet-phy-debugging)。

证据等级：该页面是第三方技术指南，不是 Panther X2 原理图或 Rockchip 官方规格，不作为板级事实。它只提供排查 checklist。Panther 侧应复用已完成的 PHY/RGMII/GRF/clock/power 证据，未验证的电气状态仍标为 NOT OBSERVED。

## 10. 官方硬件设计资料的使用边界

[Rockchip RK3566 Hardware Design Guide](https://lo01.g77k.com/aeb/docs/cn/RK3566_RK3568/Hardware/Rockchip_RK3566_Hardware_Design_Guide_V1.1_20220206_CN.pdf) 描述 RK3566 GMAC 的 RGMII/RMII 能力、RGMII M0/M1 对应 VCCIO5/VCCIO6 供电域，以及千兆 RGMII TX_CLK/RX_CLK 125 MHz 双边沿采样要求。

这份 SoC 设计指南可用于核对芯片级电气约束；它不能代替 Panther X2 板级原理图、PHY 数据手册、实际供电电压/波形或 PCB 走线证据。现有 Panther 报告已经将 GMAC1 映射到对应 IO domain 并对照黄金 DTS；本轮不重复做电源域审计。

## 11. 当前构建产物符号交叉核验（离线）

本轮通过 GitHub Actions 读取并下载两份既有 full-kernel evidence artifact，没有启动新 workflow，也没有修改任何构建输入：

| 构建 | Actions Run / Artifact | 内核 Image SHA256 | 关键符号 |
|---|---|---|---|
| G5-A1 基线 full build | Run 46358998489 / Artifact 15351046596 | 97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7 | stmmac_xmit、stmmac_tx_clean.constprop.0、dwmac4_set_tx_owner、dwmac4_wrback_get_tx_status、dwmac4_set_tx_tail_ptr、dwmac4_dma_start_tx、dma_map_page_attrs 均存在 |
| G5-A2 PHYCR2 diagnostic full build | Run 46419429461 / Artifact 15380120938 | add5acfeff83b720a90c307689b40a655b4997d5086d220e7e462f707bf05158 | 上述同一组符号均存在；地址因额外 PHY patch 有少量偏移 |

两份构建共同确认：
- kernel source commit 均为 aee4e352a15d636cbc484f56819c6e59474dfd9f；
- G5-A1 patch series A1/B/A2/A3、kernel.config SHA256 aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045；
- G5-A2 在相同 baseline 上额外应用一项 RTL8211F PHYCR2 readback logging patch，DTB unchanged；
- 两份 artifact 都包含同构建 vmlinux、System.map、Image、config 和 SHA256 清单。

**重要限制（现已部分闭合）：** G6-B PREPARE-ONLY 镜像的构建 provenance 已经可以逐级绑定到 G5-A2 Image：G5-A2 full-build artifact 15380120938 输出 Image SHA256 `add5acfe...05158`；G6-A packaging Run 46534055875 / Artifact 15434125053 明确从该 G5-A2 PHYCR2 diagnostic artifact 取 Image，并在 G6-A boot manifest 记录同一 SHA256；G6-B packaging Run 46561175643 / Artifact 15444659672 又从该 G6-A Etcher image 解包，只替换 uInitrd 和 TEST-INFO，最终 G6-B manifest 与 TF file hash 再次记录 Image SHA256 `add5acfe...05158`。G6-B raw Etcher image SHA256 为 `99aed7bd...e7883`，gzip SHA256 为 `ac4e1d53...d8330`。因此，**G6-B PREPARE-ONLY 镜像内的 kernel Image 已精确绑定到 G5-A2 full-build vmlinux/System.map**，可以使用本报告 §13 的 G5-A2 符号地址和 DWARF 偏移设计探针。

仍需区分：仓库/Actions 能证明 PREPARE-ONLY 包内的 Image 身份；它本身不等于目标机当前运行内核的现场 build-id 读回。若未来需要证明当前运行实例与该包一致，可在获准的运行时只读检查中比对 kernel build-id；这不是 N2 当前继续阻塞项。

## 12. 对当前诊断集合的影响

本轮新增公开案例没有改变首轮最小观测集合，也没有提供足以支持立即修改驱动的 Panther 专属证据：

- 保留普通 skb 主线的 net events、DMA map/unmap、skb consume/free。
- 保留 descriptor OWN、tail pointer、wrback status 观测。
- DMA FBE/IRQ/NAPI 作为条件背景项；只有实际发现错误状态或 completion 缺失时才启用。
- XDP、TSO、resume 专属案例不进入当前单帧首轮工具集。
- RGMII delay 案例进入硬件条件交叉核对表，不直接触发任何 delay/GRF 补丁。
- G6-A reset success 仍是 G6-B 真实发帧的前置 STOP/GO 条件。


## 13. G5-A2 同构建 DWARF / 符号地址 / 反汇编核对

已从 Artifact 15380120938 解包同构建 vmlinux，确认 .config 包含 CONFIG_DEBUG_INFO=y、CONFIG_DEBUG_INFO_DWARF5=y。使用该 vmlinux 的 DWARF 信息读取结构布局，并用 nm/objdump 检查实际目标函数。

### 13.1 结构偏移（G5-A2 vmlinux）

| 结构字段 | DWARF offset / size |
|---|---:|
| struct sk_buff.len | offset 104, size 4 |
| struct sk_buff.data_len | offset 108, size 4 |
| struct sk_buff.head | offset 184, size 8 |
| struct sk_buff.data | offset 192, size 8 |
| struct dma_desc.des0 | offset 0, size 4 |
| struct dma_desc.des1 | offset 4, size 4 |
| struct dma_desc.des2 | offset 8, size 4 |
| struct dma_desc.des3 | offset 12, size 4 |
| struct dma_desc | size 16 |

这些偏移与既有运行时报告记录的 skb.len=104、skb.data=192 以及 dma_desc 16-byte layout 一致；本轮是从 G5-A2 实际 vmlinux 再次独立读取，不把 R1 或不同 build 的偏移套用到目标。

### 13.2 G5-A2 符号实际地址和大小

| 函数 | System.map/nm 地址 | 类型 | 大小 |
|---|---:|:---:|---:|
| stmmac_xmit | ffff800080c69b10 | local text t | 0x1818 |
| stmmac_tx_clean.constprop.0 | ffff800080c66684 | local text t | 0x834 |
| dwmac4_set_tx_owner | ffff800080c76470 | local text t | 0x10 |
| dwmac4_wrback_get_tx_status | ffff800080c76a78 | local text t | 0xdc |
| dwmac4_set_tx_tail_ptr | ffff800080c77f04 | global text T | 0x34 |
| dwmac4_dma_start_tx | ffff800080c77f38 | global text T | 0x8c |
| dma_map_page_attrs | ffff800080164830 | global text T | 0x58 |

G5-A1 相同符号也存在，但 G5-A2 的额外 PHY patch 导致部分地址偏移。因此若实际 G6-B Image 属于 G5-A2 lineage，应使用 G5-A2 地址；若属于 G5-A1，则使用 G5-A1 地址。最终仍必须先绑定当前 G6-B Image SHA256。

### 13.3 参数位置和优化情况

- stmmac_xmit 反汇编入口将 x0 保存为 skb、x1 保存为 net_device，和源码原型 stmmac_xmit(struct sk_buff *skb, struct net_device *dev) 一致。
- dwmac4_wrback_get_tx_status 反汇编入口直接从 x1 读取 descriptor 的 des3（offset 12），和原型第二参数 struct dma_desc *p 一致；返回状态通过 w0/x0 返回。
- dwmac4_set_tx_owner 保留为独立 16-byte local text function，反汇编为对 descriptor des3 的 OWN 位读改写；kretprobe 在返回时读取 arg1 指向的 descriptor，可观察软件设置 OWN 后的内容。
- stmmac_tx_clean.constprop.0 确实是 constprop 后的符号。精确源码原型为 stmmac_tx_clean(priv, budget, queue, pending_packets)；反汇编入口使用 x0=priv、w1=budget、w2=queue、x3=pending_packets。该函数仍有四个入口参数，但必须用实际符号名而不是未优化的源码名注册候选探针。
- dma_map_page_attrs 在 vmlinux 中有独立 global text symbol，函数参数 ABI 可按 ARM64 x0–x5 对照其精确原型；但是否在当前 G6-B 实际 Image 中使用相同符号地址仍取决于 Image 身份绑定。

### 13.4 探针注册结论边界

G5-A1/G5-A2 System.map 与 vmlinux 证明这些符号在候选构建中存在，且关键参数寄存器映射和 descriptor 字段布局可由静态证据支持。它们仍然是 kprobe_events 注册前的静态准入材料，不证明运行时符号解析、blacklist 检查、kprobe parser 接受最终 event command 或探针实际命中。

不在 N2 写入任何 kprobe event，不访问运行时 /proc/kallsyms，这些属于 N3/N4 及授权边界。


## 14. G6-B PREPARE-ONLY 镜像的 Image 身份闭环

本轮已直接检查 G6-A 与 G6-B 两份 packaging workflow 和最终 G6-B artifact 15444659672：

1. G5-A2 full-kernel build Run 46419429461 / Artifact 15380120938：diagnostic Image SHA256 = add5acfeff83b720a90c307689b40a655b4997d5086d220e7e462f707bf05158。
2. G6-A packaging Run 46534055875 / Artifact 15434125053：workflow 明确从 G5-A2 PHYCR2 diagnostic full-kernel artifact 复制 Image；G6-A manifest 的 kernel_image_sha256 与上值相同。
3. G6-B packaging Run 46561175643 / Artifact 15444659672：workflow 从 G6-A Etcher image 解包，保留 Image/DTB/boot.scr/boot.cmd/GPT/U-Boot proper，只替换 uInitrd 和 TEST-INFO。最终 artifact 内：
   - G6-B-TF-IMAGE-MANIFEST.txt 的 kernel_image_sha256 = add5acfeff83b720a90c307689b40a655b4997d5086d220e7e462f707bf05158；
   - TF-FILES-SHA256.txt 中 Image SHA256 同值；
   - G6-B-BOOT-PAYLOAD-SHA256.txt 中 Image SHA256 同值；
   - raw image SHA256 = 99aed7bd6abc7a84e165acce10dc4d83f852451cea71126fea465a8ef2be7883；
   - gzip image SHA256 = ac4e1d53fd08b0806515654e8d10e9e20dcdb095978ca0c5c708f7d5fd6d8330；
   - G6-B PREPARE-ONLY artifact ZIP digest = 09a4b41d327464ffb183e1d0df7909889b2e15ee5c124aa663b5c0ce64d8a67e。

结论：当前 G6-B PREPARE-ONLY 候选包的 kernel Image 与 G5-A2 vmlinux/System.map 属于同一次 full build，故 §13 G5-A2 符号地址/函数大小/结构偏移适用于该候选镜像。G6-B package workflow 没有重建或替换内核。

现场运行实例 build-id 尚未单独读回；这不影响候选包静态探针设计，但未来如需核实实机当前运行实例，可将 /sys/kernel/notes 的 GNU build-id 与 G5-A2 vmlinux 的 ELF build-id 比对。该检查属于只读运行时核验，不在本轮执行。


## 15. G6-B 专用候选 kprobe event 定义（静态设计，不执行）

依据目标内核 kprobetrace 文档，入口参数使用 $argN（N 从 1 开始），kretprobe 可读取原始函数参数并使用 $retval；内存字段通过 +OFFSET(FETCHARG):TYPE 读取。ARM64 参数映射已在 §4 核验，G6-B Image 与 G5-A2 build 已在 §14 绑定。

以下是拟提交 N4 的候选定义文本，**不是当前执行命令，不得复制到设备执行**。最终仍须在 N4 获得单独授权后验证 parser、symbol resolution 和输出 format。

### 15.1 首轮必需候选（4 个探针点）

1. STMMAC xmit 入口：记录 skb/device 和线性帧长度/数据指针。
   - p:g6b/stmmac_xmit stmmac_xmit skb=$arg1:u64 dev=$arg2:u64 len=+104($arg1):u32 data_len=+108($arg1):u32 data=+192($arg1):u64
2. OWN 发布完成：在 dwmac4_set_tx_owner 返回时读取 descriptor 四个 word。
   - r:g6b/tx_owner dwmac4_set_tx_owner desc=$arg1:u64 des0=+0($arg1):x32 des1=+4($arg1):x32 des2=+8($arg1):x32 des3=+12($arg1):x32
3. TX tail pointer 提交：在 dwmac4_set_tx_tail_ptr 返回时记录四个真实函数参数。
   - r:g6b/tail_ptr dwmac4_set_tx_tail_ptr priv=$arg1:u64 ioaddr=$arg2:u64 tail_ptr=$arg3:x32 chan=$arg4:u32
4. descriptor write-back 状态：在 dwmac4_wrback_get_tx_status 返回时读取 descriptor DES3 和驱动状态码。
   - r:g6b/wb_status dwmac4_wrback_get_tx_status desc=$arg2:u64 des3=+12($arg2):x32 ret=$retval:s32

### 15.2 条件候选（首轮不默认启用）

- stmmac_tx_clean.constprop.0：只有当 wb_status 与 skb consume/free 不能解释完成/回收时才增加。已核实实际参数为 x0=priv、x1=budget、x2=queue、x3=pending_packets，返回值为 int。
  - r:g6b/tx_clean stmmac_tx_clean.constprop.0 priv=$arg1:u64 budget=$arg2:s32 queue=$arg3:u32 pending=$arg4:u64 ret=$retval:s32
- dma_map_page_attrs：仅当 dma_map_phys 静态事件无法在同帧窗口内与 xmit 关联时增加。该函数的参数是 dev/page/offset/size/dir/attrs，DMA map event 本身已记录 phys/DMA address、size、direction、device；故先不重复启用。
  - r:g6b/dma_map_page_ret dma_map_page_attrs dev=$arg1:u64 page=$arg2:u64 offset=$arg3:u64 size=$arg4:u64 dir=$arg5:u32 attrs=$arg6:u64 dma=$retval:u64

### 15.3 关联和风险边界

- net_dev_* 静态事件提供 skbaddr、device、queue、protocol、len 和 ndo_start_xmit rc；stmmac_xmit kprobe 用 skb 指针和 dev 指针将网络核心与驱动入口关联。
- dma_map_phys / dma_unmap_phys 静态事件提供 phys_addr、dma_addr、size、dir、attrs；事件具有 common_pid。普通 AF_PACKET 小帧单次测试期间，先用同一发送进程 PID + eth0 + 短时间窗口关联，不为此默认增加 map_page_attrs 探针。
- descriptor OWN 和 tail pointer 都只是软件侧 handoff 证据；OWN=1、tail-pointer 函数返回不证明 DMA 已 fetch descriptor 或线上发出。
- wrback status、skb consume/free 是驱动观察到的完成/回收证据；仍不证明 PHY TXD/TXC 电气信号或对端收帧。
- 不读完整 payload；sender marker、EtherType 0x88B5、长度、唯一单帧窗口与 iMac pcap 共同关联。当前 sender 固定 marker 足以做单次窗口区分；是否替换为 G0.5 run_id/sequence sender 留待工具缺口评审，不预先修改。
- 首轮静态事件仅过滤 eth0 的 net_dev_*；kprobe 以单帧短窗口启用。completion 事件不按发送 PID 强行过滤，避免遗漏 softirq/ksoftirqd 上下文。
- 不启用 function_graph/function tracer，不加入全局函数跟踪。

### 15.4 首轮 trace 采集规模建议

单帧窗口只启用 7 个静态 trace events + 4 个 kretprobe/kprobe 点。先检查 trace buffer overrun/drop 计数；容量以运行时 CPU 数和 event format 复核后再定，暂不写死。trace 输出存放 RAM-only /tmp，停止 tracing 后导出一次，保留原始 trace 与解析摘要，再按清理清单注销探针/事件并恢复原状态。

N2 仍须完成：trace event format 文件的运行时字段验证设计、静态 filter 语法核验、trace buffer/drop 检查方法、采集/清理脚本的 PREPARE-ONLY 审查。实际 mount/注册/启用全部留给 N3/N4 的独立授权。


## 16. 候选 G6-B Image 的 Kconfig tracing / ABI 能力核验

从 G5-A2 full-build artifact 的实际 kernel.config（SHA256 aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045）再次读取到：

- CONFIG_TRACEPOINTS=y
- CONFIG_EVENT_TRACING=y
- CONFIG_KPROBES=y
- CONFIG_KPROBE_EVENTS=y
- CONFIG_HAVE_KPROBES=y
- CONFIG_HAVE_FUNCTION_ARG_ACCESS_API=y
- CONFIG_KALLSYMS=y
- CONFIG_DEBUG_INFO=y
- CONFIG_DEBUG_INFO_DWARF5=y
- CONFIG_FUNCTION_TRACER 未启用
- CONFIG_KALLSYMS_ALL 未启用

关键点：CONFIG_HAVE_FUNCTION_ARG_ACCESS_API=y 与 ARM64 regs_get_kernel_argument() 一起，支持 kprobe event 的 $argN 读取；不能只凭通用 ARM64 ABI 规则就假设内核 tracing parser 编入该能力。本次从候选 G6-B Image 的精确 config 中确认该选项已启用。

CONFIG_KALLSYMS_ALL 未启用不妨碍当前这些位于 .text 的函数符号被 kprobe 按符号名查找；G5-A2 System.map/vmlinux 已列出这些 local/global text symbols。运行时是否被 blacklist 或 parser 注册拒绝，仍只可在单独授权的 N4 验证。


## 17. Project B 既有成果复用清单：明确跳过项与仅条件复核项

本节以主分支 Project B 的 P1–P4 总结、第三方 TX 证据报告、B2-0 方向三结项和 G0.5 sender 规格为准。目的不是把 Project B 重做一遍，而是把旧成果转换为 G6-B 的“已排除/低优先级/仍需新证据”清单。

### 17.1 已完成、G6-B 不得重复展开的项目

| Project B 已完成事项 | 既有结论 | G6-B 处理 |
|---|---|---|
| DHCP client、NetworkManager/dhcpcd、broadcast flag、MAC 更换/克隆 | 多轮测试无效，第三方收不到不是 DHCP 客户端本身造成 | 不再重测；G6-B 使用 EtherType 0x88B5 原始帧，不走 DHCP |
| TX checksum offload、全部 offload、EEE、强制 100M、电源管理 | 已有运行时对照，未恢复 TX | 不再切换或重复测试 |
| RX/NAPI、skb 分配、反向广播接收 | 有 RX 阳性证据；RX/NAPI allocation 分支已降级 | 不再做 RX-only 测试，不把精力转回 RX |
| MAC 地址来源、U-Boot GMAC 基础枚举 | 已有专项闭环 | 不重查 MAC/基础枚举 |
| PHYCR2 workaround / 四次 MDIO 写入（P1） | 来源与寄存器语义已审；Reserved bits 缺乏可靠厂商解释，停止猜测 | 不复制 workaround，不读写 PHY，不再追该假设 |
| U-Boot→Linux GMAC/PHY clock handoff（P2） | JP proper 证据不足；未找到已证实回归根因 | P2 保持关闭，不用其他 U-Boot 源码替代 |
| RK35xx GMAC glue、CCF clock、settle（P3 子项） | 已比较 clocks 获取/使能；忽略 clk_prepare_enable 返回值是代码质量问题，但 Panther 已知 provider 正常路径没有已证实 errno 触发源；100–200us settle 未有充分证据 | 不重新扫 clock tree；只有新日志明确出现 clock get/enable 错误才回查对应一处 |
| RGMII delay、DTS pin group 静态差异、PHY reset GPIO | 三版本已对照，关键 delay 值与 enable 状态一致；PHY reset 路径未发现失败证据 | 不重做 delay/DT 静态比较，不触发 reset |
| 普通 STMMAC TX、descriptor OWN/barrier/tail pointer、DWMAC4 queue/channel start | P3 与 B2-0 已完成静态审计；普通 skb 路径未发现有效共同无条件回归 | 不再做同范围源码 diff；G6-B 只观察运行时同帧交接结果 |
| DMA coherency/IOMMU、DMA API、IRQ/NAPI/watchdog/recovery | 四版本静态审计结项；普通 TX DMA_TO_DEVICE 路径未发现无条件缺失 | 不再扩大静态审计；只在 trace 真的出现 mapping/status 异常时定点回看 |
| TX queue 0 → DMA channel 0、默认 DWMAC4 register offsets、DMA PBL/AXI 配置 | 6.18 与黄金值对照已完成，Panther 默认单队列路径明确 | 直接复用 queue0/channel0，不重算 |
| P4 pinctrl 首 pin 错误吞噬 | 通用源码缺陷真实存在，但 Panther 正常 MMIO regmap 路径没有找到现实 errno 触发来源，已降为极低/理论候选 | 不再调查、不制作补丁；除非 G6-B 运行日志出现对应 pinctrl/regmap error |
| dummy-syscon debugfs / devmem MMIO 读取 | 既往曾触发 synchronous external abort 并导致设备失去响应 | 永久禁止重复该路径；不以危险寄存器读取补证 |

原始证据入口：
- [Project B P1–P4 汇总](../../../reports/2026-11/PANTHER-X2-GMAC-TX-INVESTIGATION-STAGE-1-4-SUMMARY-20261120.md)
- [Project B 第三方 TX 证据与测试排除清单](../../../reports/2026-11/PANTHER-X2-DHCP-THIRD-PARTY-TX-EVIDENCE-AND-INVESTIGATION-PRIORITY-20261119.md)
- [B2-0 STMMAC/DWMAC4/DMA 静态审计结项](../../../reports/2026-11/PANTHER-X2-B2-0-DIRECTION-3-CLOSEOUT-20261125.md)
- [G0.5 ABCD sender 与抓包夹具规格](../../../reports/2026-11/PANTHER-X2-G0-5-ABCD-TX-SENDER-AND-OBSERVABILITY-FIXTURE-20261126.md)
- [6.1.116 vs 6.18.63 普通 STMMAC TX 对照](../../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md)
- [6.1.116 vs 6.18.63 DWMAC4 reset/queue/channel 对照](../../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md)

### 17.2 只保留一次轻量确认，不重新调查

- 当前 G6-B N1 已记录 eth0 open、carrier=1、1Gbps/Full；不再重复做 link/速率/EEE 对照。
- 现有 dmesg tail 未见 DMA reset failure warning，但没有捕获 stmmac_reset() 实际返回值。把它作为 N7 之前的既有 STOP/GO 证据缺口，不在 N2 重做 reset 延时或寄存器审计。
- G6-B PREPARE-ONLY Image 已与 G5-A2 完整 build provenance 闭环；运行实例 build-id 读回只作为可选只读身份确认，不阻塞 N2。
- N3 只在获准挂载 tracefs 后读取实际 event format 文件；源码字段已核验，不重复读源码猜字段。

### 17.3 G6-B 唯一新增价值

Project B 的核心价值是：已经把旧故障的候选范围从 DHCP、RX、offload、常规 descriptor/queue 静态差异等方向收窄。G6-B 不再重复证明“第三方收不到”，也不再进行广泛的源代码审计。

当前唯一新增价值是：在 6.18.63 目标构建上，以同一帧的 A/B/C/D/E 证据定位运行时第一个断点，并把当前 build 的组件配置/运行状态映射到该断点。若链路在软件 trace 中到达 E，才保留对 MAC/PHY 外部输出的必要验证；不预先把硬件本身列为根因。

## 18. N2 静态核验：事件过滤、trace buffer 和一次性采集策略

依据目标 commit Documentation/trace/events.rst、Documentation/trace/ftrace.rst 和 Documentation/trace/kprobetrace.rst。

### 18.1 Event filter 语法和候选过滤器

目标内核事件过滤器支持字符串字段 ==/!=/~，数值字段支持 ==/!=/比较运算/位与；字段名必须来自对应 event format 文件。目标源码中：

- net events 使用 __string(name, dev->name)，故 name == "eth0" 是语法上适用的字符串过滤表达式。
- DMA map/unmap 使用 __string(device, dev_name(dev))，故 DMA 事件应按平台设备名过滤，而不是错误地使用 eth0。
- skb consume/free 事件没有 netdev name 字段，不能伪造 name filter；保持短时间窗口，按 skbaddr 与 C 点关联。

候选过滤器（仅静态设计，非设备命令）：

| 事件 | 候选 filter | 原因 |
|---|---|---|
| net_dev_queue | name == "eth0" | 只保留目标 netdev |
| net_dev_start_xmit | name == "eth0" | 同时保留 queue_mapping、skbaddr、protocol、len |
| net_dev_xmit | name == "eth0" | 同时保留 ndo_start_xmit rc |
| dma_map_phys | device == "fe010000.ethernet" | DMA API 的 dev_name 是 platform device 名；保留 dir/size/DMA address |
| dma_unmap_phys | device == "fe010000.ethernet" | 同上 |
| skb:consume_skb | 不设置过滤器 | 没有 device/name 字段；通过 skbaddr 关联 |
| skb:kfree_skb | 不设置过滤器 | 同上；短窗口保留全局释放事件以免漏掉异步释放 |

注意：fe010000.ethernet 是根据当前 N1 驱动设备名推导的候选值；N3 若获准读取运行时 event format，只验证字段是否存在/类型，不重新调查驱动命名。若运行时 platform device 名不同，按只读事实更新 filter 字符串。

### 18.2 Trace buffer 容量和丢事件判据

- 目标为 4 CPU，首轮只记录 7 个静态事件 + 4 个定点 kprobe/kretprobe，发送窗口极短。
- 不预先写死 buffer_size_kb，也不为“保险”先扩大 buffer。N3 读取当前 per-CPU buffer size；N4 先用无发送条件的探针注册/输出验证。
- 采集前后读取每个 /sys/kernel/tracing/per_cpu/cpu*/stats，至少比较 overrun、commit overrun、dropped events、entries、read events。
- 任何 CPU 的 overrun、commit overrun 或 dropped events 增量非零，均将该轮判为 TRACE INCOMPLETE；不能把缺失事件当成数据流断点。
- commit overrun 按内核文档应保持 0；非 0 表示嵌套事件写入时 ring buffer 已溢出。
- 首轮优先使用停止 tracing 后读取非消费型 trace 文件，避免 trace_pipe 的消费式读取造成二次遗漏。trace 文件写入 RAM-only /tmp；是否需传输到 iMac，在 N6 夹具阶段另定。
- 仅当实际 stats 显示容量不足，才在后续获准操作中按需调整 buffer；不为此默认加 trace-cmd/perf/bpftrace 或重编内核。

### 18.3 同帧窗口边界与 marker

- 继续采用单帧串行、eth0、queue0/channel0、非 GSO/TSO/fragment 的既定约束。
- A 端 sender 在发送前打印固定 marker、完整 frame hex、长度和 sendto 返回/errno；如果当前 sender 无唯一 run_id/hash，首轮仍可由单帧窗口 + 固定 marker + skbaddr 关联，但 A 端必须能打印足以复核的完整 frame hex。
- 在 tracing ring buffer 中以 trace_marker 写入 BEGIN/END 标签，marker 写入发生在 N4/N7 获准的 tracing 控制阶段；不得在 N2 执行。
- DMA events 无 skbaddr，使用 device + DMA_TO_DEVICE + 唯一短时间窗口 + size/address 与 descriptor 对照。若同窗口出现多条无法唯一归属的 DMA map，标记关联不确定，不得猜测。
- sender 决策以 §21.2 的复核结论为准：G0.5 已有 panther-abcd-tx，具备 run_id/sequence/digest/frame hex/sendto rc/errno；不设计 sender v2、不修改旧 g6b-tx-once。g6b-tx-once 仅保留 --check-only。

### 18.4 一次性工具/镜像决策

当前静态证据显示内核已内建所需 tracepoint、kprobe/kretprobe、event filter、ring buffer stats。不需要安装 trace-cmd、perf、bpftrace，不需要重编内核。

经 §21 工具盘点和 N2 最终设计审查，唯一一次 PREPARE-ONLY 诊断包的候选内容收敛为：
1. BusyBox 仅增加 umount/rmdir；
2. 复用 G0.5 已有 panther-abcd-tx 静态 AArch64 binary，不设计 sender v2；
3. 一个 RAM-only trace 控制/采集/清理脚本，严格按显式子命令分阶段运行，并使用 ledger 只撤销本脚本创建/启用的资源。

不加入额外校验 helper；pcap 验证、trace 保存和哈希由 iMac 侧完成。以上仅为工具包设计决定，尚未实现或构建。若后续确需构建 PREPARE-ONLY 包，仍须单独审查构建改动并在烧录前取得 SU08G 烧录授权；N3/N4/N7 仍分别授权。


## 19. 新近 STMMAC FBE 案例与 G6-B 6.18.63 源码的定点交叉核验

### 19.1 社区案例：RK3588 resume 后 fatal bus error（2026-11-20）

2026-11-20 netdev patch 报告 RK3588/DWMAC4 在 suspend-to-RAM resume 后偶发 FBE。作者观察到 FBE 计数增加；DMA 中断路径将其当作 tx_hard_error，STMMAC 只重启 TX，RX DMA 仍停机。2026-11-24 review 又指出提议的 recovery worker 生命周期存在并发风险，说明不能把该 patch 直接视为成熟可移植修复。

来源：
- [netdev patch, 2026-11-20](https://lists.openwall.net/netdev/2026/11/20/529)
- [review, 2026-11-24](https://lists.openwall.net/linux-kernel/2026/11/24/1925)

### 19.2 对 G6-B 精确 6.18.63 commit 的源码核验

直接读取 G6-B 固定源码 commit aee4e352a15d636cbc484f56819c6e59474dfd9f：

- dwmac4_lib.c 的 dwmac4_dma_interrupt() 在 DMA_CHAN_STATUS_FBE 置位时增加 x->fatal_bus_error_irq，并返回 tx_hard_error。
- common.h 的 dma_irq_status 仅有 tx_hard_error、tx_hard_error_bump_tc、handle_rx、handle_tx，没有独立 dma_fatal_error 状态。
- stmmac_main.c 的 stmmac_dma_interrupt() 对 status == tx_hard_error 调用 stmmac_tx_err()；该函数停止 TX queue、停止 TX DMA、释放/清理 TX descriptor、重置 TX queue 并重新启动 TX DMA。
- 该目标源码的上述处理与 2026-11 社区案例描述的“FBE 进入 TX hard-error recovery”机制一致。

### 19.3 对 Panther 的适用边界与行动

这不是当前首要嫌疑：
- 社区复现平台是 RK3588，触发条件是 suspend-to-RAM resume；当前 Panther G6-B 场景没有已知 suspend/resume 事件。
- 该案例的直接症状是 RX DMA 停止；Project B 已有 Panther 正常 RX 证据，当前 G6-B 要定位的是单帧 TX。
- 当前 G6-B N1 摘要没有记录 FBE 增量，但没有独立的 FBE 计数快照，不能写成已证实为 0。

只做一个条件性补充：若现有只读统计接口能够提供 fatal_bus_error_irq，则在 N7 单帧前后顺手记录该计数，不额外增加寄存器探针、不读取危险 MMIO。若计数不变，本案例降为不适用；若计数增加，再回到该 commit 的 FBE → tx_hard_error → stmmac_tx_err 处理链定点分析。**在没有 FBE 增量证据前，不加入 FBE recovery patch，不扩大 IRQ/NAPI 追踪。**

### 19.4 另一类 resume 专属案例不纳入当前范围

2026-06 上游讨论的 stale RX descriptor address / FBE 案例同样依赖 suspend/resume 后 RX descriptor 地址未重建，属于 RX ring 恢复问题，不命中当前冷启动、普通单帧 TX 场景。只归档为未来遇到 resume/FBE 证据时的参考，不纳入当前探针集合。

来源：[stmmac RX descriptor reinitialization discussion](https://lists.openwall.net/linux-kernel/2026/06/27/376)。

## 20. N2 精确函数实现补核：TX tail pointer helper

进一步读取目标 commit 的 drivers/net/ethernet/stmicro/stmmac/dwmac4_lib.c，确认：

- 函数原型：dwmac4_set_tx_tail_ptr(struct stmmac_priv *priv, void __iomem *ioaddr, u32 tail_ptr, u32 chan)。
- 函数体取得 priv->plat->dwmac4_addrs，然后执行 writel(tail_ptr, ioaddr + DMA_CHAN_TX_END_ADDR(dwmac4_addrs, chan))。
- 该函数为 void；不应记录或解释 $retval。
- 对该函数使用 kretprobe 时，记录到的是 helper 执行完 writel 后的参数值/返回时刻；它证明软件执行了 tail-pointer MMIO 写入路径，不证明 DMA 已 fetch descriptor，也不等于寄存器 readback。

因此 §15 的四参数 ABI 候选定义是与精确源码原型一致的；最终是否能在运行时注册仍留给 N4。


## 21. 当前 G6-B initramfs 工具盘点：复用现有 ABCD，不重造 sender

读取 G6-B initramfs build workflow 和 BusyBox config fragment，确认当前工具实际是 allnoconfig + 显式 applet allowlist，而不是完整 BusyBox：

- 已包含：ash/sh、cat、dmesg、echo、ls、mkdir、mount、printf、tail、test、uname、ip。
- 明确不包含常用网络配置 applets：ifconfig、route、arp、ping、nc、netstat、telnet、wget、udhcpc、udhcpd、nslookup。
- 当前 fragment 没有启用 umount/rmdir；因此当前 G6-B PREPARE-ONLY initramfs 不能独立完成 tracefs mount/unmount 的闭环清理。
- 当前没有 grep/awk/tee/sha256sum/date 等工具；trace capture 设计不能依赖这些命令。

### 21.1 最小 BusyBox 补充

只增加：
- CONFIG_UMOUNT=y，并在 initramfs 中提供 /bin/umount；
- CONFIG_RMDIR=y，并提供 /bin/rmdir。

shell 本身可完成循环、参数展开、read、test、重定向；cat/echo/printf 足以完成 trace marker、event filter、trace 文件和 per-CPU stats 保存。无需增加 grep/awk/tee/sha256sum。

### 21.2 复用已存在的 ABCD sender

主分支已有 scripts/panther-abcd-tx/panther-abcd-tx.c 和独立构建 workflow：
- 静态 AArch64 ELF；有 QEMU SHA-256/frame self-test。
- 明确指定 interface、run_id（8 hex chars）和 sequence。
- 拒绝 loopback、接口管理状态 DOWN；只读读取 ifindex/MAC/flags。
- 只发送一帧 64-byte Ethernet-II broadcast，EtherType 0x88B5。
- 输出 source/destination MAC、run_id、sequence、digest、完整 frame hex、sendto return/errno。
- 只有显式执行发送命令才会调用唯一的 sendto；--self-test 不发送。
- 配套 verify-pcap.py 在 iMac/桌面侧验证 pcap，不需要把 Python 带进 Panther。

因此不需要设计 sender v2。建议保留当前 g6b-tx-once --check-only 作为无发送 AF_PACKET/interface preflight；实际唯一单帧发送改由已有 panther-abcd-tx 完成。旧 sender 保留不修改，新的 sender 作为独立二进制加入一次性 initramfs。

### 21.3 一次性工具包的候选边界

在 N2 最终审查通过后，唯一一次 PREPARE-ONLY initramfs 更新只考虑：
1. BusyBox 增加 umount/rmdir；
2. 加入已有 panther-abcd-tx 静态 AArch64 binary（可在 G6-B build workflow 内从已审源码重编并跑 QEMU self-test）；
3. 加入只用现有 ash/cat/echo/printf/test/mkdir/mount/umount/rmdir 的 RAM-only trace control/capture/cleanup shell script。

不加入 trace-cmd、perf、bpftrace、Python、ethtool、ssh/scp/nc、awk/grep/tee/sha256sum。FBE 社区案例不具备当前 Panther 触发条件，且现有最小 initramfs 无 ethtool；不为一个 resume 专属低适用性案例单独加入 ethtool。

脚本通过 UART 控制台输出短 trace 和 per-CPU stats，iMac 终端保存原始文本并计算哈希。N2/N3/N4/N7 各自仍受授权边界约束；镜像构建/烧录也需单独授权，且仅 SU08G。


## 22. N2 RAM-only trace 控制/采集/清理设计收尾

最终阶段设计见 [N2 trace control/capture/cleanup final report](./2026-12-01-N2-trace-control-capture-cleanup-final.md)。核心安全规则：

- 默认 help/status；mount、inspect、register、start、stop、capture、cleanup 均为独立显式子命令，不提供一键全流程。
- mount 前检查 /proc/mounts；只卸载本脚本成功挂载的 tracefs，只 rmdir 本脚本创建的空目录。
- register 前要求 tracing_on=0、全局事件均未启用、目标 filter 为默认 none、动态 probe 名称无冲突；逐项登记成功资源，失败按 ledger 逆序回滚。
- start/stop/capture 分离；trace 停止后以非消费方式保存 trace 和 per-CPU stats 到 /tmp；ring-buffer loss 增量则标记 TRACE INCOMPLETE。
- cleanup 只关闭/清除/注销本脚本 ledger 中记录的资源；状态不确定或回滚失败时保留 ledger 并报告 CLEANUP INCOMPLETE，不触碰未知对象。
- 脚本尚未实现或测试；本报告不构成 N3/N4/N7 或镜像构建/烧录授权。

N2 状态：COMPLETE（仅静态设计完成）。N3 状态：HOLD，需单独操作单和明确授权。
