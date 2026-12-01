# G6-B TX Diagnostics — 独立工作流章程

> 状态：进行中；只做可观测性准备与证据定位。本文不构成任何设备操作授权。

## 1. 定位

G6-B 从 Project A 的硬件分层启用路线中拆分为独立的 TX 诊断工作流，专门回答一个问题：

**Linux 6.18.63 上的同一帧，从 AF_PACKET 提交到 STMMAC/DMA/GMAC，再到 LAN 对端捕获，究竟在哪个边界丢失？**

G6-B 是 Project A 的诊断支线，不取代 Project A 的总体目标，也不意味着另建 GitHub 仓库。Project A 继续负责 Panther X2 的 6.18 系统集成与逐层启用；G6-B 负责提供可复用、可审计、低风险的 TX 路径证据。

## 2. 固定约束

- 目标设备：Panther X2 RK3566，当前测试环境为 G6-B RAM-only initramfs。
- 测试介质：仅 SU08G。不得写入 SN64G、eMMC 或其他介质。
- 不安装软件，不修改内核、驱动、DTB、启动配置或网络服务。
- 不挂载持久文件系统，不写块设备。
- 不重复 Project B 已归档的旧 GMAC 故障实验。
- 每次真实发送、接口状态转换、tracefs/debugfs 挂载和 tracing/kprobe 注册都必须分别评估；没有当前明确授权不得执行。
- iMac 抓包必须先就绪；未取得新的明确单帧授权，不再发送测试帧。
- 每轮只改变一个变量，保留可回退的 G6-B RAM-only 环境。

## 3. G6-B 已有交付

1. RAM-only initramfs 和最小 BusyBox 环境。
2. `g6b-tx-once`：单次 AF_PACKET/SOCK_RAW 广播帧发送器，EtherType 0x88b5，60-byte frame。
3. `--check-only`：只验证 AF_PACKET socket 与接口 ioctl，不执行 `sendto()`。
4. PREPARE-ONLY Etcher 镜像和构建/哈希清单。
5. 目标机实际启动、网口 open、RTL8211F link-up、AF_PACKET check-only 和受控单帧发送观察记录。
6. 本分支中的运行时观测边界与下一阶段 trace 准备记录。

原始构建记录：
- [G6-B AF_PACKET check-only 与镜像验收报告](../../reports/2026-12/PANTHER-X2-PROJECT-A-G6-B-AF-PACKET-CHECK-ONLY-20261201.md)
- [G0–G10 / ABCD-TX 分层计划](../../reports/2026-11/PANTHER-X2-G0-G10-HARDWARE-ACTIVATION-AND-ABCD-TX-PLAN-20261126.md)

## 4. 证据分层

G6-B 必须将结论标记为：

- **已验证**：有目标机输出、对端 pcap、精确构建产物或可复核源码证据。
- **未验证**：尚未在当前目标机/当前内核运行，或缺少对端证据。
- **推测/候选**：由源码差异提出，尚未被运行时证据确认。

禁止将 netdev TX counter、sendto 成功、descriptor OWN 变化或 DMA completion 单独称为物理 TX 成功。只有对端捕获并核对同一帧，才能判定线上 TX PASS。

## 5. 诊断路线

按同一帧建立可关联证据：

A. 用户态 AF_PACKET：接口、EtherType、MAC、payload、sequence/hash、sendto 返回值。
B. 网络核心：`net_dev_queue`、`net_dev_start_xmit`、`net_dev_xmit`。
C. STMMAC：`stmmac_xmit` 入口与返回。
D. DMA：DMA map/unmap、DMA 地址/长度、TX descriptor buffer/length/FS/LS/OWN。
E. DMA/驱动完成：DMA TX status、completion、`stmmac_tx_clean`、skb reclaim。
F. MAC/PHY/link 与 netdev 统计。
G. 独立 LAN 对端抓包；必要时再使用交换机镜像口或示波器验证电气层。

软件 trace 能确定软件执行到哪里；它不能直接证明 TXD/TXC 引脚上的电气波形。

## 6. 统一排查方法：数据流主线 × 硬件条件并行核对

以同一帧的 TX 数据流为主线，每到一个边界，同时核对该层必要的软件状态与硬件前提。H0 为供电/IO-domain、clock、reset、pinctrl、PHY/RGMII 等基础前提；H1 为 netdev/queue、DMA channel/ring、MAC TX enable、IRQ/NAPI、PHY link 等运行条件；H2 为 burst、coalescing、EEE 等性能优化，基础 TX 未通过前不作为首轮变量。只检查当前边界真正需要的条件，并复用已有证据，不做无差别全量硬件扫描。

是否增加工具或重制镜像，必须先由 N2 的字段级观测设计证明必要性；优先复用内核已编译的 tracepoints/kprobes 和现有 BusyBox。若确有缺口，将 sender 标识、采集脚本和必要辅助工具集中到一次 PREPARE-ONLY 镜像准备中，避免多轮烧录。烧录和实机操作仍须单独授权。

## 7. 下一步授权边界

当前已确认 tracefs/debugfs 尚未挂载。若后续需要观察 tracing，先提交一份只包含临时挂载和只读观测的具体操作计划，列明挂载点、事件/kprobe、退出清理方式和风险，再取得用户明确授权。接口 down/up、kprobe/event 注册、写 tracefs 控制文件均不是只读操作，不得混入普通只读检查。

不再发送测试帧，直到：
1. 追踪点已准备并验证；
2. iMac tcpdump 已启动且过滤条件正确；
3. 用户在当时明确授权一次发送。

## 8. 当前阶段出口条件

- 明确 A–G 每一边界的实际可观测字段。
- 对 tracefs/debugfs 可用性和 kprobe 事件注册能力完成经授权的最小验证。
- 在同一帧上关联网络栈、STMMAC、DMA descriptor/completion/reclaim 证据。
- 对端 pcap 与软件 trace 使用唯一标记关联。
- 若软件完成而对端仍无帧，提出最小的下一步物理层补证，而不是直接修改驱动或回退黄金版本。


## 9. 黄金基线与社区经验的强制交叉核查

每个关键技术节点都必须同时对照 6.1.65、6.1.116 两条黄金基线的已验证状态，并主动检索 Linux netdev、Rockchip、STMMAC/DWMAC4 社区中的相似案例。社区案例必须记录芯片/驱动版本、触发条件、是否已合并/修复，以及与 Panther 的适用/不适用边界；不能仅凭症状相似就移植补丁。

- [N2 双黄金基线与社区案例交叉核查](./reports/2026-12-01-N2-golden-and-community-crosscheck.md)
- [N2 第一轮 trace 观测设计](./reports/2026-12-01-N2-trace-design-preliminary.md)



## 10. Project B 复用纪律与软件组件优先

G6-B 必须先复用 Project B 已归档的 P1–P4、B2-0 和 G0.5 结论。DHCP/client、MAC、offload、EEE、100M、RX/NAPI、MAC 地址来源、U-Boot 基础枚举、PHYCR2 workaround、clock tree、RGMII delay、PHY reset、普通 descriptor/OWN/barrier/tail pointer、queue/channel、DMA coherency/IOMMU、IRQ/NAPI/watchdog 等已完成方向不得重复展开。只有新的同帧运行时证据改变既有结论时，才定点回看相关组件。

工作假设优先放在当前 6.18 软件组件的配置、初始化、状态交接和驱动处理，不把硬件本体作为默认嫌疑对象。以同一帧 TX 数据流找到第一个异常边界，再检查该组件必要配置是否正确和生效。外部对端抓包仅用于最终确认帧是否真正到达，不预先扩大成硬件故障调查。

诊断工具遵循“一次准备、一次打包、一次烧录”原则：优先复用 G0.5 ABCD sender 和 pcap verifier；仅补齐当前 G6-B BusyBox 缺少的 tracefs 清理 applets 和必要 RAM-only capture/cleanup 脚本。不加入通用 tracing 工具链，不为低适用性案例安装 ethtool 等额外工具。


## 11. N2 静态设计收尾

N2 已完成离线设计并关闭（COMPLETE：静态设计完成，运行时未验证）。RAM-only trace 控制/采集/清理脚本的分阶段命令、mount ownership、tracing 全局状态前置检查、探针逐项登记与逆序回滚、幂等清理、/tmp 证据保存和 UART 导出策略，见 [N2 最终设计报告](./reports/2026-12-01-N2-trace-control-capture-cleanup-final.md)。

**当前唯一下一节点为 N3（HOLD，需单独授权）**。尚未实现或测试脚本，尚未构建/烧录新镜像，也未在目标机挂载 tracefs、注册事件/探针或发送数据帧。N2 完成不构成任何后续设备操作授权。
