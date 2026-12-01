# G6-B N2：双黄金基线与社区案例交叉核查（2026-12-01）

- 状态：N2 IN PROGRESS；离线交叉核查补充报告
- 目标源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 黄金基线：6.1.65 `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`；6.1.116 `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`
- 操作边界：只读既有仓库报告、固定源码、GitHub Actions 记录和公开社区讨论；未访问 Panther 实机、未修改配置、未挂载 tracefs/debugfs、未注册探针、未构建/烧录、未发送帧

## 1. 必须复用的既有 Panther 证据

本报告不是重新做一遍 STMMAC 四版本源码审计。以下专题已完成，后续 N2/N7 只引用其结论并把它们转化为观测点：

1. [6.1.116 vs 6.18.63 普通 STMMAC TX 路径对照](../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md)
2. [6.1.116 vs 6.18.63 DWMAC4 reset/queue/channel 对照](../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md)
3. [四版本 D3-4 TX descriptor 条件分支审计](../../reports/2026-11/PANTHER-X2-B2-0-DIRECTION-3-D3-4-TX-DESCRIPTOR-REMAINING-BRANCHES-20261125.md)
4. [四版本 STMMAC/DWMAC4/DMA 静态审计结项](../../reports/2026-11/PANTHER-X2-B2-0-DIRECTION-3-CLOSEOUT-20261125.md)
5. [既有 Linux 6.18.63 TX trace observability 审计](../../reports/2026-11/PANTHER-X2-B2-1-TX-TRACE-OBSERVABILITY-AUDIT-20261125.md)
6. [G0.5 ABCD sender 与观测夹具设计](../../reports/2026-11/PANTHER-X2-G0-5-ABCD-TX-SENDER-AND-OBSERVABILITY-FIXTURE-20261126.md)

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
