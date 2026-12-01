# G6-B 实施节点计划与跨对话续接指南

- 计划版本：v1.5
- 日期：2026-12-01
- 项目：Panther X2 G6-B TX Diagnostics
- 目标内核：Linux 6.18.63+
- 设备：Panther X2 RK3566，G6-B RAM-only initramfs
- 唯一测试介质：SU08G
- 分支：project-g6-b-tx-diagnostics
- 当前 PR：[PR #10](https://github.com/njosd/panther-x2-armbian/pull/10)
- 当前执行位置：N6 COMPLETE（iMac en0、tcpdump 与同一二层交换机/无 VLAN 拓扑已确认；尚未启动抓包或发送数据包）

> 本文件是 G6-B 后续执行顺序及跨对话续接的权威入口。新对话先读本计划和最新运行报告，再从当前节点继续。计划本身不构成任何设备操作授权。

## 1. 项目目标与固定边界

唯一核心目标：定位 Linux 6.18.63 上 Ethernet TX 路径中，同一测试帧从用户态提交到网络核心、STMMAC、DMA、MAC/PHY，直至独立 LAN 对端抓包的准确丢失边界。

G6-B 是 Project A 的 TX 诊断支线，不替代 Project A 的系统集成和硬件逐层启用路线。Project B 旧 GMAC 调查继续封存，不重复执行。

安全边界：
1. 只使用 Panther X2 G6-B RAM-only 环境；物理测试卡只允许 SU08G。
2. 严禁写入 SN64G、eMMC、iMac 内置盘及其他存储介质。
3. 不安装软件，不修改内核、驱动、DTB、boot 配置、网络服务或持久系统配置。
4. 不挂载持久文件系统，不写块设备。
5. 接口 down/up、重启、tracefs/debugfs 挂载、写 tracing 控制文件、注册/注销事件或 kprobe、发送帧，都必须单独评估并取得当次明确授权。
6. 任何真实 TX 发送必须在 iMac 抓包已就绪后重新授权；过去三次单帧授权不延续。
7. 每轮只推进一个变量；失败即停在当前节点，先归档，不越级修复。
8. TX counter、sendto 成功、descriptor OWN 清除或 DMA completion，均不能单独证明物理 TX 成功。
9. 不回退黄金内核、不增加 reset delay、不修改 DMA/descriptor 算法，除非证据已定位原因并完成独立评审。
10. 结论必须区分：已验证、未验证、候选推测。

## 2. 节点总览

| 节点 | 名称 | 当前状态 |
|---|---|---|
| N0 | 项目边界与基线冻结 | COMPLETE |
| N1 | 现有证据汇总与归档 | COMPLETE（首轮） |
| N2 | Trace 观测设计 | COMPLETE（静态设计完成；运行时未验证） |
| N3 | Tracefs/Debugfs 准入与临时挂载 | COMPLETE（tracefs mount、7 个事件 format、符号可见性、卸载已验证；debugfs 未挂载且非本轮所需） |
| N4 | 无发送条件下的探针配置验证 | COMPLETE（四项注册/注销成功；无事件启用、无探针触发、无发送；清理完成） |
| N5 | 单帧发送器与关联标识准备 | COMPLETE（构建、CPIO 集成与离线验证通过；未实机发送） |
| N6 | iMac 对端抓包夹具准备 | COMPLETE（en0/tcpdump/同一二层交换机且无 VLAN 已确认；未启动抓包） |
| N7 | ABCD + DMA 同帧跟踪 | NEXT / HOLD，需独立授权（trace 收集与单帧发送） |
| N8 | 对端 E6 物理 TX 验收 | NOT STARTED |
| N9 | 丢失边界判定 | NOT STARTED |
| N10 | 最小补证或单变量修复实验 | NOT STARTED，独立评审 |
| N11 | 回归、归档与关闭 | NOT STARTED |

状态含义：
- COMPLETE：出口条件均有可复核证据且已归档。
- IN PROGRESS：正在执行该节点允许范围内的工作。
- NEXT：唯一允许开始的下一节点。
- HOLD：等待前置条件或授权。
- BLOCKED：存在明确阻塞，必须先处理。
- NOT STARTED：尚未进入。

任一时刻只允许一个节点处于 IN PROGRESS/NEXT。授权只对明确列出的动作和当次有效。

## 2.1 TX 数据流状态图（持续维护）

> 本图按 TX 帧从内向外的实际流向排列。颜色描述的是**现有证据状态**，不是对硬件好坏的主观判断。每当节点报告、探针结果或环回测试产生新证据时，必须同步更新本图及下方状态说明。

```mermaid
flowchart TB
    A["① 用户态 AF_PACKET\nsocket / sendto()\nProject A：已有路径验证"]:::passed
    B["② Linux 网络核心\nskb / 协议栈 / 路由与邻居层"]:::passed
    C["③ netdev 发送入口\nnet_dev_queue → net_dev_start_xmit"]:::passed
    D["④ STMMAC 驱动发送\nstmmac_xmit()\n当前 6.18.63 同帧内部证据待补"]:::unknown
    E["⑤ TX descriptor 准备与交接\nOWN / FS / LS / ring"]:::passed
    F["⑥ DMA 映射与发送引擎\nDMA_TO_DEVICE / channel / completion"]:::passed
    G["⑦ DWMAC MAC 内部发送路径\nMAC TX enable / MAC loopback"]:::suspect
    H["⑧ MAC ↔ PHY / RGMII 边界\n时钟、接口时序与数据交接"]:::passed
    I["⑨ PHY TX 与外部链路\nPHY loopback（仅在证据需要时）"]:::suspect
    J["⑩ 独立 LAN 对端抓包\niMac 未观察到此前两次单帧"]:::failed

    A --> B --> C --> D --> E --> F --> G --> H --> I --> J

    P1(("探针 P1\nnet:net_dev_queue")) -.-> B
    P2(("探针 P2\nnet:net_dev_start_xmit\nnet:net_dev_xmit")) -.-> C
    P3(("探针 P3\nstmmac_xmit entry/return")) -.-> D
    P4(("探针 P4\nDMA map/unmap + descriptor/OWN")) -.-> E
    P5(("探针 P5\nwrback status / tx_clean / skb free")) -.-> F
    P6(("环回 L1\nD1 完整 Image 构建 PASS\nMAC 环回仍未运行")) -.-> G
    P7(("环回 L2\nPHY 环回\n条件触发，不先做")) -.-> I
    P8(("对端 E6\n同一 run_id / sequence / hash")) -.-> J
    N3(("N3 准入\nEtcher PREPARE-ONLY READY\nSU08G 写卡 / tracefs 挂载 HOLD")) -.-> P1

    classDef passed fill:#d9f2df,stroke:#238443,color:#123b20,stroke-width:1.5px;
    classDef unknown fill:#fff2bf,stroke:#c69a16,color:#503b00,stroke-width:2px;
    classDef suspect fill:#ffe0c2,stroke:#d97706,color:#5b2d00,stroke-width:2px;
    classDef failed fill:#f8d7da,stroke:#c62828,color:#641b1b,stroke-width:2px;
```

**颜色与证据口径**

- 🟢 绿色：Project A/Project B 既有测试或源码审计曾覆盖并通过的节点。它只对当时的内核版本、测试方式和条件成立；不能替代 G6-B 6.18.63 同一帧的运行时证据。descriptor、DMA 等绿色尤其应按此口径理解。
- 🟡 黄色：当前 G6-B 的关键发送路径尚未获得足够的同帧运行时证据，重点是 `stmmac_xmit()` 的进入、返回和实际处理结果。
- 🟠 橙色：重点待区分的边界，计划用 DWMAC MAC 内部环回先验证 MAC 内部路径；PHY 环回仅在前序证据指向 MAC—PHY/PHY 边界时再考虑。
- 🔴 红色：已观察到的端到端失败结果——此前两次单帧测试均未在 iMac 抓包端出现。**这不是对网线、交换机、PHY 或 Panther 硬件故障的定性。**

**探针与环回推进状态**

| 标记 | 位置 / 目的 | 当前状态 |
|---|---|---|
| P1–P2 | 网络核心与 netdev tracepoints | N3 实机已读取 7 个事件 format；事件尚未启用 |
| P3 | `stmmac_xmit()` entry/return | 候选探针已完成静态设计；未注册、未运行 |
| P4–P5 | DMA、descriptor、OWN、completion/reclaim | 字段与候选入口已静态审计；未注册、未运行 |
| L1 | DWMAC MAC 内部环回，走普通 STMMAC TX 路径 | D1 patch/config/object/full Image 构建 PASS（run 46625339808、46626221696）；MAC 环回尚未执行 |
| L2 | PHY 环回 | 暂不执行；等待前序边界证据 |
| E6 | iMac 对端同帧验收 | 既有两次未收到；下一轮必须重新准备抓包并单独授权发送 |

**当前定位**：用户态提交、网络核心和 netdev 入口已有前序证据；目前尚不能把故障归因到某个具体组件。D1 补丁、最终配置、三个对象编译和完整 ARM64 Image 构建均已通过；D1 Image 尚未在 Panther 上启动。N3 专用 PREPARE-ONLY Etcher 工件已构建成功（run 46630546461，artifact ID 15478507555），用户已确认写入 SU08G 并从卡启动。实机已完成 tracefs 临时挂载、7 个事件 format 读取、kallsyms 候选符号读取、kprobe_events 文件检查及成功卸载；报告见 N3 runtime audit。运行时未提供 available_filter_functions，/sys/kernel/btf/vmlinux 不存在；这不等于 kprobe 不可用。N3 COMPLETE；N4 仍需单独授权。CI 构建/trace 准入通过不代表实机探针命中、环回或物理 TX 通过。

---

## 3. 详细实施节点

### N0 — 项目边界与基线冻结（COMPLETE）

已冻结：
- Panther X2 RK3566；G6-B RAM-only initramfs；Linux 6.18.63+。
- SU08G 是唯一允许的测试卡；SN64G/eMMC 禁止触碰。
- Project B 旧 GMAC 排障封存，不重测。
- Project A G0–G10 仍为上位硬件启用路线。
- G6-B 独立分支 project-g6-b-tx-diagnostics，PR #10 为文档基线。

出口：上述边界已写入项目 README 和本计划。

### N1 — 现有证据汇总与归档（首轮 COMPLETE）

实机证据：
- G6-B RAM-only 成功启动，Linux 6.18.63+，4 CPU、4 GiB RAM。
- eth0 由 rk_gmac-dwmac fe010000.ethernet 驱动；RTL8211F attach。
- interface open 后 RGMII、1Gbps/Full、flow control rx/tx；carrier=1、operstate=up。
- AF_PACKET --check-only 成功；ifindex=2、flags=0x1043、MAC=b2:e3:de:b4:80:25；明确 sendto_calls=0。
- iMac en0 与 Panther 位于同一 LAN switch；EtherType 0x88b5 和 Panther source-MAC 过滤抓包均未见目标帧。
- 已授权并执行三次单帧发送；旧授权不得用于后续发送。
- 前两帧之后统计：tx_packets=2、tx_bytes=120、tx_errors=0、tx_dropped=0。第三次发送后没有重新读取该组统计，不推断第三帧计数。
- /proc/mounts 仅有 rootfs、proc、sysfs；tracefs/debugfs 当前未挂载或不可见；debugfs/tracing 与 STMMAC debugfs 路径不存在。

精确内核构建证据：
- Kernel 6.18.63，source commit aee4e352a15d636cbc484f56819c6e59474dfd9f，patch series A1,B,A2,A3。
- CONFIG_TRACEPOINTS、CONFIG_KPROBES、CONFIG_KRETPROBES、CONFIG_DEBUG_FS、CONFIG_EVENT_TRACING、CONFIG_TRACING、CONFIG_KPROBE_EVENTS 均启用。
- CONFIG_FUNCTION_TRACER 未启用；不得把 function_graph/function tracer 作为方案。
- 符号表含 stmmac_xmit、stmmac_tx_clean.constprop.0、dwmac4_set_tx_owner、dwmac4_wrback_get_tx_status、dwmac4_dma_start_tx、dwmac4_set_tx_tail_ptr、stmmac_reset，以及网络/DMA tracepoint 符号。
- 精确 vmlinux 有 DWARF5；已提取 skb 和 dma_desc 结构偏移，供后续探针设计参考。

候选差异：
- 6.1.116 reset 前等待 1500ms，并将 reset 失败作为致命错误；6.18.63 无该等待，reset 失败 warning 后继续。
- 当前 dmesg tail 未见 reset failure warning，但没有捕获 stmmac_reset() 实际返回值。
- reset 差异仅为候选，未证实；不得先改 delay 或回退。

出口：事实有对应报告或实机记录；新证据以追加记录修订，不覆盖历史。

### N2 — Trace 观测设计（COMPLETE：静态设计完成，运行时未验证）

目的：不接触设备，先确定每个 trace 点要抓什么、如何关联、什么结果代表什么。

**统一方法（本项目正式原则）：以 TX 数据流为主线，在每个边界同步核对该层必要硬件配置/运行条件。** 不先对所有硬件做无差别大扫荡，也不只追踪软件而延后检查硬件。每个边界记录三列：数据流证据、对应硬件条件、可观察证据/缺口。

硬件条件分层：H0 基础前提（供电/IO-domain、clock、reset、pinctrl、PHY/RGMII 连线）；H1 模块运行条件（netdev/queue、DMA channel/ring、MAC TX enable、IRQ/NAPI、PHY link）；H2 性能优化（burst、coalescing、EEE、缓存/时延）。H0/H1 只在数据流到达相关边界时核对必要项，复用已有证据；H2 在基础 TX 通过前不作为首轮变量。

本轮第一轮源码核验已归档于 [N2 初审报告](./reports/2026-12-01-N2-trace-design-preliminary.md)。双黄金基线和社区案例交叉核查见 [N2 黄金基线与社区案例报告](./reports/2026-12-01-N2-golden-and-community-crosscheck.md)。 本轮进一步确定采用“普通 TX 数据流 + 定点 MAC/PHY 环回 + 最小探针”的混合诊断路线，6.12 工具到 6.18 的兼容性与环回结果解释见 [运行数据流、环回分界与探针收敛方案](./reports/2026-12-01-DATAFLOW-LOOPBACK-AND-PROBES-PLAN.md)。

设计 A–G：
- A 用户态 AF_PACKET：接口、源/目的 MAC、EtherType、完整 payload、长度、sequence/run_id/hash、sendto 返回值和 errno。
- B 网络核心：net_dev_queue、net_dev_start_xmit、net_dev_xmit 的设备名、skb 指针、长度、返回码等实际可用字段。
- C 驱动：stmmac_xmit 入口/返回、skb、queue、长度、返回状态。
- D DMA：DMA map/unmap tracepoint；必要时用 kprobe 读取 descriptor/DMA 结构，记录 DMA 地址、长度、方向、FS/LS/OWN。
- E 完成回收：dwmac4_wrback_get_tx_status、stmmac_tx_clean、skb consume/free 等可观察字段。
- F MAC/PHY：接口统计、carrier、link speed、STMMAC debugfs（若存在且可读）。
- G 对端：iMac pcap 的源/目的 MAC、EtherType、payload/sequence/hash、抓包时间。

必须先核实 tracepoint 实际事件名和 format 字段，不能只凭符号名假定字段布局。kprobe 参数读取须根据精确 vmlinux/DWARF/架构 ABI 核验。考虑内联和 constprop，不能假定源码函数名与可探测符号一一对应。

本节点禁止：mount tracefs/debugfs、注册 event/kprobe、接口状态转换、发帧、修改 sender 或内核。

交付物：字段级 trace 设计表、候选探针清单、事件格式核验结果、每个探针的风险与预期输出、无法可靠读取字段的 NOT OBSERVED 列表。

第一轮结果：已从固定 6.18.63 源码核实 net、DMA、skb 静态事件字段；确认 stmmac 普通线性 skb 的 dma_map_single 路径最终发出 dma_map_phys 事件；确认 xmit、descriptor OWN、wrback status、tail pointer 和 reclaim 的关键源码入口。已读取 G5-A1/G5-A2 真实 full-build artifact，完成 G6-B Image SHA256 → G5-A2 vmlinux/System.map/DWARF 身份闭环，完成 ARM64 kprobe 参数 ABI 和四个候选探针的静态设计。Project B P1–P4、B2-0、G0.5 已逐项复核并建立明确跳过清单；net/DMA 事件 filter 字段、trace buffer stats/丢事件判据已从同 commit 文档核实。另核实当前 G6-B BusyBox applet 极简集合不含 umount/rmdir；G0.5 已有完整 panther-abcd-tx sender 与 pcap verifier 规格/构建流程可复用，不需要重新设计。最后完成 RAM-only trace 控制/采集/清理事务设计：默认 help/status、显式分阶段命令、mount ownership、全局 tracing 前置检查、逐项登记/逆序回滚、只清理本脚本资源、trace/stats 暂存 /tmp、UART 导出。新增最终设计报告 [N2 trace control/capture/cleanup](./reports/2026-12-01-N2-trace-control-capture-cleanup-final.md)。N2 静态设计出口条件满足，状态 COMPLETE；运行时 mount/filter/probe 仍未验证。

出口：每个 A–G 边界都有精确内核证据支持的观测设计；明确 function tracer 不可用；确定最小事件集合，避免过度追踪。最终控制/采集/清理设计及失败回滚策略见 [N2 最终设计报告](./reports/2026-12-01-N2-trace-control-capture-cleanup-final.md)。N2 COMPLETE 仅表示离线设计完成，不表示脚本已实现/测试，也不代表 N3/N4/N7 授权。



### N2 追加执行约束：Project B 复用优先

- [Project B 复用清单与明确跳过项](./reports/2026-12-01-N2-golden-and-community-crosscheck.md#17-project-b-既有成果复用清单明确跳过项与仅条件复核项) 是 G6-B 的强制检查表。
- DHCP/client、MAC、offload、EEE、100M、RX/NAPI、MAC 地址来源、U-Boot 基础枚举、PHYCR2 workaround、clock tree、RGMII delay、PHY reset、普通 descriptor/OWN/barrier/tail pointer、queue0/channel0、DMA coherency/IOMMU、IRQ/NAPI/watchdog 静态审计均不得重复展开。
- P4 pinctrl 首 pin 缺陷已降为极低/理论候选；没有新的 pinctrl/regmap errno 证据，不再调查。
- G6-B 当前优先级是同一帧运行时数据流的第一个异常点，以及该点对应的当前 6.18 组件配置/软件处理。硬件本体不是默认嫌疑；外部 E6 只用于最终验证数据是否实际到达对端。
- 新近 FBE 社区案例仅作低适用性参考；当前没有 Panther suspend/resume 触发证据，不加入 ethtool、不启用 FBE/IRQ 专项追踪。只有既有日志/现有统计已显示 fatal_bus_error_irq 增量，才回看目标 commit 的 FBE → tx_hard_error → stmmac_tx_err 软件处理链，不复制上游 patch。

### N2 一次性工具包初步清单（待 N2 最终审查）

当前 G6-B initramfs 的 BusyBox 由 allnoconfig + 精简 fragment 构建，只包含 shell、cat、dmesg、echo、ls、mkdir、mount、printf、tail、test、uname、ip 等极简 applets；没有 umount/rmdir，也没有 grep/awk/tee/sha256sum。trace capture/cleanup 不能假设这些命令存在。

G0.5 已有静态 AArch64 ABCD sender 源码、构建 workflow 和离线 pcap verifier，可直接复用，不再新设计 sender。G6-B 保留旧 g6b-tx-once 的 --check-only 用途；实际唯一单帧发送优先由 panther-abcd-tx 负责，输出 run_id、sequence、完整 frame hex、digest、sendto rc/errno。

若 N2 审查确认可行，唯一一次性 PREPARE-ONLY initramfs 更新最多包含：
1. BusyBox 增加 umount、rmdir 两个 applets，满足 tracefs 挂载/卸载与空挂载点清理；
2. 复用 panther-abcd-tx 静态 AArch64 binary（在 G6-B workflow 同步编译/自测），旧 g6b-tx-once 保留作 check-only；
3. 一个只使用 ash 内建语法、cat/echo/printf/test/mkdir/mount/umount/rmdir 的 RAM-only trace 控制/采集/清理脚本；
4. trace 原始输出和 per-CPU stats 暂存 /tmp，之后经 UART 控制台输出到 iMac 保存；不在 Panther 侧增加 ssh/scp/nc/python/trace-cmd/perf/bpftrace/awk/grep/sha256sum。

脚本默认只显示 help/status，不自动 mount、不注册 probe、不 enable tracing、不发包；各动作由用户明确运行对应子命令。kernel Image、DTB、boot.scr、boot.cmd、U-Boot、GPT 均保持不变。若任何一项证明不需要，就从清单删除，不为了“完整工具箱”增加 applet。

### N3 — Tracefs/Debugfs 准入与临时挂载（HOLD，需授权）

目的：验证目标机运行时 tracefs/debugfs 可用性，不改变持久配置。

进入条件：N2 完成；提交单独操作单，列明挂载点、文件系统类型、仅读取内容、卸载顺序和异常清理；用户对当次临时挂载明确授权。

**前置工具包构建门：COMPLETE（CI only）。**Actions run [46612114431](https://github.com/njosd/panther-x2-armbian/actions/runs/46612114431) 已成功构建 ARM64 静态 BusyBox、trace controller、ABCD sender、RAM initramfs/uInitrd，并通过 QEMU self-test、CPIO 内容核验和 SHA256 manifest。Artifact：`panther-x2-g6-b-initramfs-ip-PREPARE-ONLY`（ID `15468551902`，SHA256 `ecae4c2cf54d96046db22ff12f973da79bfec562924a13e381bdfeb1f6cf2838`）。随后 Etcher 封装 [run 46630546461](https://github.com/njosd/panther-x2-armbian/actions/runs/46630546461) 成功，Artifact：`panther-x2-g6-b-SU08G-Etcher-image-PREPARE-ONLY`（ID `15478507555`，ZIP SHA256 `a715fdd60e3ddecd5fdef03f468aad2f56eb604c209ed3e908b366ce7d7dd5c1`，16,238,985 bytes，保留至 2026-12-31）。封装校验确认 GPT、U-Boot、G6-A 基线 Image/DTB/boot.scr/boot.cmd 均保持不变；仅更新 uInitrd 与测试说明。该镜像沿用 G6-A 基线内核，不含 D1 新增 MAC-loopback 补丁，适用范围仅为 N3 tracefs 准入。该 artifact 是 Etcher-ready 压缩镜像，但**没有写 SU08G，也没有访问 Panther**。当前已烧录的旧 G6-B 镜像仍不得用于 N3。SU08G 实际写卡与 N3 tracefs 临时挂载分别独立授权；N3 本身继续 HOLD。

拟议边界：
- tracefs 挂载到 /sys/kernel/tracing。
- 只有确需读取 STMMAC debugfs 时才挂载 debugfs 到 /sys/kernel/debug，不默认挂载。
- 只读取 available_events、events 子目录、实际存在的 STMMAC debugfs 目录。
- 挂载会改变运行时 mount 状态，不能称为纯只读。
- 本节点不启用事件、不写 kprobe_events、不触发接口 down/up、不发帧。

出口：记录挂载成功/失败、实际可见内容、STMMAC debugfs 是否创建；完成卸载并确认 mount table 恢复基线。失败即停，不安装工具或重编内核。

### N4 — 无发送条件下的探针配置验证（COMPLETE）

目的：不发测试帧，验证最小 tracepoint/kprobe 注册、输出和清理能力。

进入条件：N3 完成；探针配置已审阅；用户明确授权事件/kprobe 注册与清理。

执行结果（2026-12-01，实机完成）：
- 预检通过：`tracing_on=1`（保留原值）、`current_tracer=nop`、`set_event` 空、`kprobe_events` 空、trace snapshot 为 `entries-in-buffer/entries-written: 0/0`。
- 四项探针按固定定义逐一注册并从 `kprobe_events` 读回：`g6b/stmmac_xmit`、`g6b/tx_owner`、`g6b/tail_ptr`、`g6b/wb_status`。三个返回探针由内核显示为 `r10`。
- 第二项 `tx_owner` 写入时 shell 显示 `File exists`，但注册表随即明确显示唯一一条正确的 `r10:g6b/tx_owner ...` 定义；未重复写入，后续正常清理。
- 按 `wb_status`、`tail_ptr`、`tx_owner`、`stmmac_xmit` 逆序注销；注销后 `kprobe_events` 空，`set_event` 空，trace buffer 仍为 `0/0`。
- `tracing_on=1`、`current_tracer=nop` 始终未改变；tracefs 已卸载，最终 `/proc/mounts` 仅 rootfs、proc、sysfs。
- 未启用任何 event、未触发目标函数、未发送数据包、未改变 eth0 状态、未挂载 debugfs、未访问持久存储。

出口满足：运行时解析/符号解析/注册和注销能力均已验证；探针参数值、实际 TX 数据流及物理发送仍未验证。详见 [N4 实机完成报告](./reports/2026-12-01-N4-no-send-kprobe-registration-runtime-completion.md)。

### N5 — 单帧发送器与关联标识准备（COMPLETE：构建、CPIO 集成与离线验证通过；未实机发送）

保留现有 g6b-tx-once 作为 AF_PACKET --check-only 前置检查，不修改旧工具。
实际单帧发送复用 G0.5 已有的 panther-abcd-tx 静态 AArch64 sender：
- 显式指定 interface、run_id 和 sequence；只发送一帧 64-byte Ethernet-II broadcast，EtherType 0x88b5。
- 输出源/目的 MAC、run_id、sequence、payload digest、完整 frame hex、sendto rc/errno。
- 拒绝 loopback 和管理状态 DOWN；不修改 interface、地址、路由或服务。
- 已有独立 QEMU self-test 与 iMac 侧 verify-pcap.py；不重新设计 sender，不把 Python 放进 Panther。
- 将 sender binary 集中加入下一份 PREPARE-ONLY initramfs；Image/DTB/boot.scr/boot.cmd/U-Boot/GPT 保持不变。
- 实际运行仍需 N7 当次授权。

实机前准备结果（2026-12-01）：
- 复用既有 G0.5 源码，不修改 sender；G6-B initramfs workflow 已静态交叉编译该源码，检查 AArch64 ELF 且无 PT_INTERP，并在 QEMU 执行 `--self-test`。
- 构建日志证明 CPIO 解包后 `cmp` 校验 `/bin/panther-abcd-tx` 与构建输出完全一致，并再次在 CPIO 中执行 QEMU self-test；sender ELF SHA256 `e0f29848bd4bb8378e3925ac1214731dff987a0b3d5fc2d8fe1fe6fe657bc9f9`，源码 SHA256 `7aeea423d9eefcb7837f3323f65bd1273cb869815c746d2941d18729a901845d`。
- G6-B initramfs artifact：run `46612114431`，artifact `15468551902`，SHA256 `ecae4c2cf54d96046db22ff12f973da79bfec562924a13e381bdfeb1f6cf2838`。Etcher PREPARE-ONLY package：run `46630546461`，artifact `15478507555`，ZIP SHA256 `a715fdd60e3ddecd5fdef03f468aad2f56eb604c209ed3e908b366ce7d7dd5c1`。打包 workflow 校验 sender、trace controller、自测输出存在，并验证 G6-B manifest 的帧格式和“runtime send requires separate explicit confirmation”约束。
- 固定帧：Ethernet II 64 bytes（不含 FCS），broadcast destination，source MAC 读取接口实际地址，EtherType `0x88b5`；payload 为 `ABCD` + 4-byte run_id + 8-byte big-endian sequence + 2-byte payload_len(32) + SHA-256 digest。digest 输入为 payload 前 18 bytes（magic/run_id/sequence/length）。
- sender 必须显式给出 interface/run_id/sequence；拒绝 loopback 和管理状态 DOWN；只读 ifindex/MAC/flags，不改接口、地址、路由或服务；只发送一次，不重试。`sendto` 64 bytes 仅为 boundary A PASS，不代表 wire delivery。
- 对端 `capture-abcd-macos.sh` 使用 `tcpdump -i IFACE -nn -s 0 -U -w FILE 'ether proto 0x88b5'`，要求显式接口和新文件路径，拒绝覆盖；`verify-pcap.py` 仅离线解析 classic pcap，要求唯一匹配帧并校验长度、MAC、run_id、sequence、payload_len 和 digest；不支持 pcapng。
- N7 每轮采用新 8 位十六进制 run_id、单帧 sequence=1；sender 输出与 pcap 文件作为同一轮证据保存。最终实际参数须在 N7 当次操作单中冻结，不在当前准备阶段提前执行。

出口满足：sender、帧格式、run_id/sequence 关联、pcap filter 与 verifier 规则均已固定；未在 Panther 实机执行 sender、未发送数据包、未写入 SU08G。详见 [N5 实机前准备完成报告](./reports/2026-12-01-N5-sender-and-frame-correlation-preparation.md)。

### N6 — iMac 对端抓包夹具准备（COMPLETE）

目的：确认 iMac 端抓包不会因接口、过滤器或拓扑错误漏帧。

要求：
- 确认 iMac en0、接口 MAC 和链路状态；环境变化时重新核实。
- Panther 与 iMac 必须处于可观察的同一广播域；VLAN/端口隔离不明时先澄清。
- 先启动 tcpdump，再授权 Panther 发送。
- 初始过滤 EtherType 0x88b5，同时保留完整 pcap，不只输出摘要。
- 记录抓包接口、过滤器、启动时间、抓包计数和保存位置。
- 若无帧，不能直接认定物理层故障；先排除抓包夹具和交换机可见性问题。

执行结果（2026-12-01）：
- iMac `en0` 是活动 Ethernet 接口，MAC `9c:5c:8e:bb:bf:b9`，UP/RUNNING，1000baseT 全双工，IPv4 `192.168.9.50/24`。
- `en1` inactive，不作为捕获接口。
- `/usr/sbin/tcpdump` 可用，版本 4.99.1（Apple build 148），libpcap 1.10.1。
- 用户确认 Panther X2 与 iMac 接在同一台无 VLAN 功能的二层交换机。
- 结合 N5 广播帧设计，固定 iMac 捕获接口为 `en0`，过滤器为 `ether proto 0x88b5`。

出口满足：接口、工具和二层拓扑前置条件已确认，N6 COMPLETE。此结论不等于已收到实际帧。

明确未执行：未启动 tcpdump、未创建 pcap、未发送数据包、未挂载 tracefs、未启用事件或注册探针、未修改网络配置。N7 所需动作仍需独立授权。详见 [N6 iMac 对端抓包夹具准备完成报告](./reports/2026-12-01-N6-imac-peer-capture-fixture-completion.md)。

### N7 — ABCD + DMA 同帧跟踪（PREPARATION IN PROGRESS；每次仅单帧）

进入条件：N4、N5、N6 全部完成；控制器 tracing_on 基线保护、采集窗口隔离及四个 kprobe enable 修正通过 host CI；重新只读检查 tracefs/current_tracer/events/probes、eth0/carrier/link、sender check-only；iMac tcpdump 已运行；确认本轮单帧和 trace 启停操作的明确授权。

执行：
1. 记录 trace 起始 marker/time。
2. sender 运行一次，禁止循环、重试和批量发送。
3. 记录 sendto 返回值/errno。
4. 停止采集并保存 trace 与 pcap。
5. 不在本轮中途修改探针、接口或驱动；缺字段则归档后返回 N2/N4 调整。

出口：同一帧在 A/B/C/D/E/F/G 的可见证据归档；缺失边界标记 NOT OBSERVED，不用计数器补位。

### N8 — 对端 E6 物理 TX 验收（NOT STARTED）

判定：
- TX PASS：对端 pcap 捕获同一 run_id/sequence，EtherType、MAC、长度、payload/hash 均匹配。
- TX FAIL（抓包点未见）：pcap 无该帧；只说明该抓包点未观察到，不直接定位电气故障。
- CONTENT MISMATCH：捕获到帧但字段/hash 不一致。
- INCONCLUSIVE：抓包夹具、VLAN/交换机可见性或关联标识不足。

出口：对端 pcap 与发送端 A 证据比对完成并明确分类。

### N9 — 丢失边界判定（NOT STARTED）

以同一帧最早缺失的边界为调查起点：
- A 不成立：用户态 socket/interface/sendto。
- A 成立、B 不成立：网络核心提交路径或观测点定义。
- B 成立、C 不成立：qdisc/netdev 到 ndo_start_xmit。
- C 成立、D 不成立：STMMAC xmit/DMA mapping/descriptor 准备。
- D 成立、E 不成立：descriptor OWN、DMA doorbell/tail pointer、DMA status/completion。
- E 成立、F 显示 TX 完成而 G 不成立：MAC/PHY/线路/交换机仍需区分，软件证据不能替代电气层证据。
- G 正确：当前测试条件下 TX PASS，不代表所有负载/协议均通过。

出口：只选择一个有证据支持的最早丢失边界作为后续调查对象，其余假设列为待验证。

### N10 — 最小补证或单变量修复实验（NOT STARTED，独立评审）

目的：针对 N9 定位的唯一边界提出最小风险验证或修复。

可能方向仅作为候选，不预先选定：
- 软件观测：调整探针字段/关联方式，补足缺失证据。
- STMMAC/DMA：针对特定 descriptor/status/doorbell 行为提出单变量补丁。
- reset：只有实际 reset 返回值/时序证据支持时，才评估 6.1.116 与 6.18.63 差异。
- 物理链路：软件证据到达 DMA/MAC 但对端无帧时，评估交换机镜像口、独立接收端或示波器等最小外部补证。

补丁要求：指出源文件、函数、具体差异、预期正向影响、潜在副作用和回退方法。先静态审计再构建；不把未验证补丁刷入设备。若需烧录，仅 SU08G，另行明确授权，不触碰 SN64G/eMMC。

出口：单变量实验支持或否定假设；失败回退到原 G6-B 基线并归档。

### N11 — 回归、归档与关闭（NOT STARTED）

记录镜像/内核/DTB/initramfs/sender/探针配置版本与 SHA256；设备接口/MAC/link/拓扑；完整授权和实际动作；A–G 同帧证据、pcap、trace、统计和缺失字段；根因置信等级、修复、未验证假设、残余风险；回归结果和恢复原 G6-B RAM-only 基线步骤；对 Project A 路线图的影响。

出口：报告、原始证据索引和路线图状态同步仓库；项目明确标记 PASS / PARTIAL / BLOCKED / CLOSED。

## 4. 当前节点与下一步唯一任务

当前状态：N0 COMPLETE → N1 COMPLETE → N2 COMPLETE（静态设计完成）→ N3 COMPLETE（7 个事件 format、候选符号和 tracefs 准入实机验证）→ N4 COMPLETE（四项指定 kprobe 注册、读回、逆序注销及 tracefs 卸载实机验证）→ N5 COMPLETE（sender 已集成 PREPARE-ONLY initramfs/Etcher 工件，CPIO/QEMU/hash 验证通过；未在 Panther 实机发送）→ N6 COMPLETE（iMac en0、tcpdump 与同一二层交换机/无 VLAN 拓扑已确认；未启动抓包）。下一节点 N7，trace controller 已修正基线保护、采集窗口隔离、四个 kprobe 启用及清理顺序；host CI 和 PREPARE-ONLY build 结果待确认。通过后完成 N7 操作单和只读实机预检，实际挂载/事件启用/发送仍按明确授权边界执行。D1 patch/config/object/full Image build PASS（run 46625339808、46626221696）。

N1 的运行时观察已归档：tracefs/debugfs 未挂载或不可见；精确内核构建包含 tracepoints、kprobes/kretprobes 和 event tracing；function tracer 未启用；尚未在目标机挂载或注册探针。

N2 已完成 RAM-only trace control/capture/cleanup 的静态事务设计。工具化和 CI 构建现已完成：新增 `g6b-trace.sh`、G6-B 专用 BusyBox overlay（仅增加 umount/rmdir），复用静态 ABCD sender；Actions run 46612114431 成功生成 PREPARE-ONLY artifact，且通过 ARM64 BusyBox、QEMU sender self-test、ash 语法、CPIO 内容及 SHA256 核验。Artifact 不等于已写卡或已实机验证。Host BusyBox ash 语法及 help/status/invalid-command smoke test PASS（Actions run 46580140980）。实现与验证边界见 [trace controller implementation report](./reports/2026-12-01-trace-controller-implementation.md)。Project B 已完成的 DHCP/RX/offload/PHY/clock/descriptor/queue/IRQ-NAPI 等方向复用并跳过；只在同帧 trace 显示某个组件边界异常时才回看该组件。软件组件配置/初始化/状态交接是首要研究对象，硬件本体不作为默认嫌疑。目标机运行实例 build-id 如需确认，留待获准的只读运行时核验。N2 不访问 Panther 实机、不发帧、不挂载、不注册探针、不改 sender。

当前 N4 已清理完成；其授权窗口已结束。后续授权状态：
- 不发送任何新测试帧；此前三次单帧授权已用完。
- 不执行 ip link down/up。
- 不挂载 tracefs/debugfs。
- 不写 tracing 控制文件，不注册/注销 kprobe 或 trace event。
- 不修改内核、驱动、DTB、sender 或系统配置。

## 5. 跨对话续接规则

新对话开始：
1. 读取本文件的“当前节点与下一步唯一任务”。
2. 读取 runtime observability status 报告。
3. 查看分支最新 commit 和 PR 状态，确认是否有新归档。
4. 只执行当前节点所需最小工作；不得要求用户重跑已完成测试。
5. 用户只说“继续”时，默认继续当前唯一节点，不扩大范围、不跳节点。
6. 每个技术节点必须回看 6.1.65、6.1.116 两条黄金基线的已验证状态，并主动检索 Linux netdev、Rockchip、STMMAC/DWMAC4 社区中的相似案例；明确记录案例适用条件和不适用边界，避免重复造轮子或移植不相关补丁。
7. 若缺原始输出，先检查仓库和当前对话附件；确实缺失后才提出一次针对性补证。
8. 节点完成后更新本计划状态、添加节点报告，并明确下一节点。
9. 硬件状态变化、存储写入、发送帧、tracefs/debugfs 挂载或探针注册均须单独授权。

### 新对话快速定位模板

项目：Panther X2 G6-B TX Diagnostics
计划文件：docs/projects/g6-b-tx-diagnostics/IMPLEMENTATION-PLAN.md
当前工作：N3–N6 均已完成并归档；N7 准备中。完整复核发现两个控制器缺陷：原始版本不能保留 tracing_on 基线；后续修正版仍会在 tracing_on=1 时提前启用事件，且未启用四个已注册 kprobe。现已修正为先 quiesce、再启用七个 tracepoint 与四个 kprobe、清空缓冲、开始采集；停止时先 quiesce、禁用事件/探针，再恢复基线。CI 防回归断言已更新，但运行结果尚未确认。当前未启动抓包、未启用 trace、未发送帧。详见 N7 trace-window correction report。
最近完成：N0、N1、N2、N3、N4、N5、N6；N7 tracing baseline/window/kprobe corrections committed; host CI/build pending；G6-B trace-ready initramfs 构建 PASS（run 46612114431）；N3 专用 Etcher image 构建与 GPT/boot payload/uInitrd 校验 PASS（run 46630546461，artifact ID 15478507555）；D1 补丁应用、最终配置、三个对象交叉编译及完整 ARM64 Image 构建 PASS，见 [D1 验证报告](./reports/2026-12-01-D1-patch-object-build-validation.md)；N3 操作单见 [N3 操作单](./reports/2026-12-01-N3-tracefs-preflight-operation-sheet.md)
下一项：N7 — ABCD + DMA 同帧跟踪。先确认 host CI 与 PREPARE-ONLY build 通过，再完成操作单和只读实机预检。N6 已确认 iMac en0（MAC 9c:5c:8e:bb:bf:b9，千兆活动链路）、tcpdump 4.99.1，以及 Panther 与 iMac 位于同一台无 VLAN 功能的二层交换机。固定捕获接口 en0、过滤器 ether proto 0x88b5。N7 操作单须明确全新 run_id、sequence=1、pcap 路径、trace 启停/清理顺序，并在执行前取得单独授权。N4 不授权后续事件启用或发送；N7 单帧仍需独立当次授权。D1 完整 Image 仍是独立工件，后续 L1 MAC 环回必须另行准备包含 D1 Image 的启动镜像；DWMAC4 getter 与单项 debugfs 入口尚未在 Panther 上启动或运行。`__dev_direct_xmit()` 会跳过 driver-stopped/frozen TX queue，因此不能 stop queues 后复用上游 selftest；隔离应依赖 G6-B RAM-only 无网络服务/无 IP 地址环境，并在获准 trace 窗口核对只有一笔预期 eth0 TX。`CONFIG_STMMAC_SELFTESTS` 默认 n，诊断内核需显式启用（依赖 INET），它不会自动执行测试。当前 G6-B `/init` 已核对：不自动打开接口、不发包、不启动 DHCP/网络 daemon，适合用作隔离测试环境；但接口 UP 前仍须显式检查/禁用 IPv6 自动地址生成并检查地址、路由与后台进程。此工作不访问 Panther。D1 full-kernel artifact 仅是云端构建证据，不能视为可直接刷写的 Etcher 镜像；N3 操作单准备后仍等待当次授权。不要用旧 G6-B 镜像，PREPARE-ONLY artifact 也尚未烧录。G6-B kernel Image 仍绑定 G5-A2 vmlinux/System.map
设备状态：G6-B RAM-only；eth0 曾 link-up；tracefs/debugfs 未挂载/不可见
发送授权：用户已同意启动 N7 准备；实际单帧发送待操作单确认和实时预检，不得超出一次 64-byte broadcast frame
接口 down/up 授权：无
tracefs/debugfs mount 授权：无
kprobe/event 注册授权：无
存储约束：仅 SU08G；禁止 SN64G/eMMC
原则：不重复旧测试；小步单变量；先证据后修复；不擅自修改

## 6. 关联资料

- [G6-B 项目入口](./README.md)
- [2026-12-01 运行时可观测性状态报告](./reports/2026-12-01-runtime-observability-status.md)
- [G6-B AF_PACKET / Etcher 构建报告](../../reports/2026-12/PANTHER-X2-PROJECT-A-G6-B-AF-PACKET-CHECK-ONLY-20261201.md)
- [Project A G0–G10 / ABCD-TX 上位计划](../../reports/2026-11/PANTHER-X2-G0-G10-HARDWARE-ACTIVATION-AND-ABCD-TX-PLAN-20261126.md)
- [Project A 黄金 6.1.116 与 6.18.63 DWMAC4 reset/queue/channel 对照](../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md)
- [Project A 普通 STMMAC TX 路径对照](../../reports/2026-11/PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md)
- [N2 双黄金基线、社区案例与构建符号交叉核查](./reports/2026-12-01-N2-golden-and-community-crosscheck.md)
- [Trace 控制脚本实现与 PREPARE-ONLY workflow 集成状态](./reports/2026-12-01-trace-controller-implementation.md)
- [D1 单项 MAC loopback 入口源码审计](./reports/2026-12-01-D1-mac-loopback-entry-source-audit.md)
- [D1 补丁应用、配置、对象编译与完整 Image 构建验证报告](./reports/2026-12-01-D1-patch-object-build-validation.md)
- [G6-B D1 full-kernel build workflow](../../../.github/workflows/g6-b-d1-full-kernel-build.yml)
- [N3 Tracefs 仅读挂载操作单（未执行）](./reports/2026-12-01-N3-tracefs-preflight-operation-sheet.md)
- [N3 PREPARE-ONLY Etcher image build run 46630546461](https://github.com/njosd/panther-x2-armbian/actions/runs/46630546461)

---

执行纪律：先设计，后授权；先追踪，后发送；先定位，后修复。


### D1 追加：内核补丁与构建集成边界（2026-12-01）

已完成只读仓库集成审计，见 [D1 kernel build integration audit](./reports/2026-12-01-D1-kernel-build-integration-audit.md)。

关键结论：
- `patches/6.18.63/0001..0004` 是 G5-A1 固定基线补丁序列；G5-A2 在其后额外应用 `patches/6.18.63-g5-a2/0001-...phycr2-readback.patch`。
- G5-A1/G5-A2 full-kernel workflow 固定 Linux source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`，使用冻结 G4-P1 config + G5-A1 网络 fragment。
- G6-B 当前 initramfs workflow 不 checkout/patch/build Linux kernel；G5-A1/G5-A2 kernel workflow 的 push trigger 绑定各自历史分支，不会因 G6-B 分支更新而触发。
- G5-A1/G5-A2 配置流程没有显式启用 `CONFIG_STMMAC_SELFTESTS`。D1 专用 kernel config 必须显式要求 `CONFIG_INET=y` 和 `CONFIG_STMMAC_SELFTESTS=y`，并核对 olddefconfig 后的最终结果。

D1 后续实现应隔离新增 `patches/6.18.63-g6-b/` 与 G6-B 专用 kernel diagnostic workflow；按固定顺序应用 G5-A1 四补丁、G5-A2 PHYCR2 patch、D1 patch；复用与当前 G6-B Image 对应的冻结配置，仅增加明确的 D1 配置选项。首轮 CI 只做 patch apply、目标对象编译和 config/diff 审计；完整 Image 构建另设独立步骤。不得改写 G5-A1/G5-A2 基线，不自动封装 Etcher 镜像，不操作 SU08G 或 Panther。

D1 patch/config/object/full Image build 均已通过，详见 [D1 构建验证报告](./reports/2026-12-01-D1-patch-object-build-validation.md)、[对象编译 run 46625339808](https://github.com/njosd/panther-x2-armbian/actions/runs/46625339808) 与 [完整内核 run 46626221696](https://github.com/njosd/panther-x2-armbian/actions/runs/46626221696)。完整内核 artifact ID 15476813220，ZIP SHA256 `b41f349766ee374217748f02da9ad6dcf6ad8b86e60f60111e1d80ab6911172a`；Image SHA256 `459eb01b0552dff6d3cd434177d78ebbda93fcc91e7c825618280096b30cb2b7`。N3 继续 HOLD，不能因 D1 研究或 CI 构建而视为获得实机挂载/探针授权。
