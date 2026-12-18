# 阶段性报告索引

测试/调查报告按 YYYY-MM/ 归档。长期有效的技术结论应回写对应主题文档；报告保留当时的环境、证据和结论。

## 2026-12

- [Panther X2 NB Patch-input closure 与 Kernel Artifact Hash 核对（2026-12-18）](2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：静态核对 kernel source/config/patch 与 NPU 自定义 N 段的输入覆盖，指出未来外部 DTB 必须纳入 SHA256；当前 NPU true 路径仍被 workflow guard 阻止，实际 hash/cache/package 未验证。

- [Panther X2 Armbian Hook 3：kernel_main_patching 静态审查（2026-12-18）](2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：固定 Framework 的 patch reset/clean、BASE_GIT_REVISION、NB userpatches 路径及补丁优先级已静态核实；实际 patch apply 与最终 patch hash 未验证。下一步为 patch-input closure 清单。

- [Panther X2 Armbian Hook 2：kernel_maybe_clean 静态审查（2026-12-18）](2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：固定 Framework 下仅在 CLEAN_LEVEL 包含 make-kernel 时对 kernel worktree 执行 git clean -xfdq；NB workflow 未显式传入该变量，NB/NC 实际值与触发状态未验证。未执行清理；下一项审查 kernel_main_patching。

- [Panther X2 Armbian Hook 1：kernel_copy_extra_sources 静态审查（2026-12-18）](2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：固定 Framework 下 Panther 当前 extension 集合没有该 Hook 实现，故当前为 no-op；其后 kernel_maybe_clean / kernel_main_patching 会清理早期复制内容。SOURCE AUDIT PASS，实际 Hook 未执行；下一项审查 kernel_maybe_clean。

- [Panther X2 Armbian 真实内核源码快照 S1/S2 验收（2026-12-18）](2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：Actions Run #50240498282 的真实 NB #44 / Linux 6.1.194 源码快照 S1 与独立 Runner S2 均 PASS；79,130 个目标 blob 完整，S1/S2 Artifact digest 一致。关闭真实源码跨 Job 快照门禁；下一步审查 kernel_copy_extra_sources → kernel_maybe_clean → kernel_main_patching，不启动内核编译。

- [RKNPU P0 构建基线静态审计（2026-12-15）](2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)：固定 RKNPU/NB kernel 源码身份、Panther config、现有兼容层及两条成功 CI；发现 patch 0003 与 workflow 内嵌修改双轨、构建流程和工具链尚未统一，P0 暂时阻塞。

- [Panther X2 RK3566 RKNPU 故障修复实施计划（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)：正式逐项修复计划，按 P0–P9 门禁推进 A1 IRQ 有效性、A2 同步 timeout job 生命周期、A3 soft reset 与失败回滚、A4 同步/NONBLOCK 清理统一，并在全部修复及隔离验证通过后执行 P9 全流程与压力测试。当前代码修复尚未开始，实机模块保持不动。

- [Panther X2 RK3566 RKNPU 任务超时与 soft reset 源码路径审查（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNPU-TIMEOUT-RESET-SOURCE-REVIEW-20261215.md)：实机模块 SHA256 与 CI 构建产物闭环对应。静态审查确认 IRQF_SHARED handler 在验证状态前设置 `irq_entry`，invalid-status 分支不清除；同步 timeout abort 可能因此保留悬空 job slot 并释放 job，构成条件性 UAF/调度阻塞风险。soft reset 不清理软件 job slot/todo-list/task count。历史 `/tmp` 日志已不可恢复，故历史是否触发仍未知；不为补日志复现故障。
- [Panther X2 RK3566 RKNN Context 销毁与重建 B1 实机验证（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：同进程 C1 完成推理并成功 destroy，随后 C2 重新 init、完成推理并成功 destroy；两轮均成功。测试使用 DRM NULL shim，单次 B1 成功不证明历史 timeout 根因已消失。

- [Panther X2 RK3566 RKNN Context 销毁与重建 B1 实机验证（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：同一进程中 C1 完成推理并成功 destroy，随后 C2 重新 init、完成推理并成功 destroy；两轮均成功，运行前后 dmesg 差异未发现匹配指定 NPU/IOMMU/DRM/timeout/fault/reset/BUG/WARNING 关键词的新增行。测试使用 DRM NULL shim；单次 B1 成功不证明历史 timeout 根因已消失。

- [Panther X2 RK3566 RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：重启后同一启动周期内两次独立运行测试程序，每次同一 Context 连续两轮推理均成功，共 4/4 轮；反证“第二轮必然失败”，但不证明故障根因已消失。记录 DRM NULL shim、INT8 输入修正、IOMMU trace/IRQ 的解释边界；下一步先静态比较测试源码，不重复推理、不先换驱动。

- [Panther X2 RK3566 RKNN Runtime 初始化、推理提交与复位观察（2026-12-14）](2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：归档 Runtime 2.3.2 / RKNPU 0.9.8 实机测试；rknn_init() 与 rknn_inputs_set() 成功，rknn_run() 返回 -1 / failed submit，约 6 秒超时后 soft reset；记录 IRQ status/raw status=0、复位后 power off/load 0% 等观察，并明确区分早期 SIGSEGV 探针与后续实际任务提交失败。首次成功推理保留为用户报告、原始成功日志待补。

- [Panther X2 ZRAM / Swap 运行状态与 Immich 内存规划评估（2026-12-13）](2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)：记录 4GB RAM 空闲快照、Armbian zram0 Swap / zram1 日志盘 / zram2 预创建状态、lzo-rle、swappiness=100、无磁盘后备 Swap 的只读证据；结论为保留现有配置，待 Immich 实际负载后再评估，不增加 TF Swap 或调整 ZRAM。

### N10 independent kernel-version screening

- [Panther X2 Linux 6.1.169 UART 实机验收（2026-12-09）](2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.169-UART-ACCEPTANCE-20261209.md)：6.1.169+ 从 SU08G TF 启动 Debian 12，RTL8211F 建立 1Gbps/Full 链路并完成 DHCPv4；固定配置、内核 commit、DTS blob 和运行时来源摘要一致。仅验证内建网卡路径；长期稳定性、吞吐、模块加载及 NPU/RKNN 未测试。下一候选为 6.1.170。
- [Panther X2 Linux 6.1.160 / 6.1.161 UART 启动证据归档（2026-12-09）](2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.160-161-UART-RECORDS-20261209.md)：两份用户提供的完整启动会话完成隐私脱敏并归档；两个版本均实机启动 Debian 12、建立 1Gbps/Full 链路并成功 DHCP。含源码/配置/DTS 身份、脱敏日志和 SHA-256 清单。6.1.161 模块未构建/安装/打包，结论仅覆盖内建网卡路径。

- [Panther X2 N10 — Linux 6.1.142 wired-network golden baseline and closeout (2026-12-09)](2026-12/PANTHER-X2-N10-6.1.142-ETHERNET-GOLDEN-BASELINE-AND-CLOSEOUT-20261209.md)：N10 CLOSED；CI 构建和 SU08G TF 实机验收均 PASS。Linux 6.1.142+ 启动 Debian 12，RTL8211F 建立 1Gbps/Full 链路，DHCPv4 成功；启动来源摘要和 ttyS2 root 自动登录均实机验证。摘要 Link 字段与内核 link-up 事件不一致，作为显示缺陷单独记录。原 N10 单版本 Workflow 已原位通用化；后续版本输入版本号与准确 commit，复用同一套配置、DTS、根文件系统、网络服务和 Etcher 打包流程。下一样本为 6.1.160。


> 状态说明：N8-7 的最终状态以本索引首条结项报告及专项计划 §6.23 为准。其后列出的 N8-7A/§6.xx 条目是当时的阶段性历史记录，不能按其中“未构建/未执行”的旧状态覆盖最终结论。
N8-7 的最终状态以本索引首条结项报告及专项计划 §6.23 为准。其后列出的 N8-7A/§6.xx 条目是当时的阶段性历史记录，不能按其中“未构建/未执行”的旧状态覆盖最终结论。
- [Project A N8-7 软件侧 TX 单帧诊断结项报告（2026-12-07）](2026-12/PANTHER-X2-PROJECT-A-N8-7-CLOSEOUT-20261207.md)：N87M 唯一 1514-byte one-shot；sendto、G1/G2 DMA/descriptor/Tail、G4 GMAC TPESTS/TFCSTS WAIT→XFER、G3 completion/reclaim 均有正向证据；trace 32/32 无丢失；iMac en0 未捕获目标帧。N8-7 CLOSED，外部交付边界仍未知，遗留软件差异移交 N8-8。
- [Project A N8-8 MAC—PHY TX 路径软件差异审查（2026-12-07，CLOSED；software-only continuation）](2026-12/PANTHER-X2-PROJECT-A-N8-8-MAC-PHY-TX-SOFTWARE-DIFF-REVIEW-20261207.md)：黄金基线已证明板级硬件 Ethernet 正常，撤销物理测量建议；EEE OFF 未改善 TX；C 级差异为 PHYCR2 bit5 clear 后省略旧版 soft reset。G5-A1 patch 0003 初步 API 核对：`pm_runtime_get_sync()` 返回 `-EACCES` 时 usage counter 仍已递增，特殊放行逻辑符合 API；继续审查全生命周期引用配对，再核查 0002/0004/G5-A2 PM 路径。明确不安排硬件测试。
- [Project A N8-7 G1–G4 trace patch：冻结基线静态审查通过（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#622-n8-7-g1g4-trace-patch冻结基线静态审查通过-2026-12-06)：固定 Linux commit `aee4e352` 与 G5-A2/N8-5 patch stack；N8-7 补丁成功应用，`git diff --check` 及 G1–G4 静态源码契约通过。仅静态审查，不代表编译/运行时/实机通过；未构建、未打包、未写卡、未发帧。
- [Project A N8-7A：6.18.63 固定源码 TX hook / GMAC_DEBUG / MTL TX DEBUG 函数级核验（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#621-n8-7a-固定-61863-源码-tx-hook-与寄存器定义复核-2026-12-06)：固定 G5-A2 上游源码 commit `aee4e352`；直接核对 xmit/flush/tx_clean、OWN 与 skb 生命周期、MTL 地址 helper、TPESTS/TFCSTS 及 DMA q0 TX_CONTROL。明确 G4 起点为 tail-pointer callback 返回后；20×MMIO burst 需先量化扰动，不能机械 busy-wait；G5 避免 RESET_ON_READ MMC。尚未实现补丁/构建/实机发送。
- [Project A N8-7 实施计划 V2：七组探针、单帧 TX 断点定位与后继接续点（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#620-n8-7-实施计划-v2单帧-tx-断点定位-2026-12-06当前执行基线)：明确用户允许有价值的新测试帧与软件实机验证；采用 G1–G7 七组逻辑探针，重点观测 q0 MTL→GMII，单次人工触发并由 iMac 同步抓包；不做物理仪器测量、不改 PHY/EEE/时钟配置。包含实施任务、CI 门禁、根因判定树和后继对话接续点。当前仅为计划，尚未实现/构建/实机执行。
- [Project A N8-7 §6.17：q0 MTL→GMII TX 窄范围只读探针提案（2026-12-06，未执行）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#617-下一项最小化软件观测方案提案未授权执行未构建未发帧)：拟只读采样 GMAC_CONFIG、DMA ST、q0 MTL TX operation/debug 与 GMAC_DEBUG；测试帧为单个 1514-byte AF_PACKET 广播帧。明确需用户批准；源码落点已复核，当前未构建/烧卡/重启/发帧。
- [Project A N8-7 §6.16：DWMAC4 MTL TX operation-mode 与 FIFO capability 差分（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#616-dwmac4-mtl-tx-operation-mode-写入逻辑与硬件-fifo-capability-差分-2026-12-06)：TX COE 使 N8-5 目标帧走 SF 分支，6.18 与黄金版本该分支一致；非-SF 分支有差异但不命中。硬件 FIFO size/TQS/readback 仍未知。
- [Project A N8-7 §6.15：MTL active TX queue count 与 netdev allocation 区分（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#615-mtl-active-tx-queue-count-区分-netdev-allocation-与实际启用队列-2026-12-06)：三版本 Panther DTS 均未指定 TX queue count，STMMAC 源码默认 active queue=1；`numtxqueues=8` 是最大分配数，不是 MTL active queue 数。N8-5 runtime override 未实测。
- [Project A N8-7 §6.18：one-shot 探针源码落点与可行性复核（2026-12-06，未执行）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#618-n8-7-one-shot-探针源码落点与可行性复核-2026-12-06)：确认 tail-pointer 后采样应放在 `stmmac_flush_tx_descriptors()` 返回点；descriptor completion 快照应在 `stmmac_tx_clean()` 释放 skb 前按 marker 关联。地址必须使用平台 helper；每个样本记录真实时间戳；descriptor completion 只表示 DMA 归还 buffer，不等于 GMII 发帧完成。1µs/20次采样有短时 CPU 延迟且阴性结果不绝对。仍需用户分别授权构建、写卡启动和唯一一帧。
- [Project A N8-7 软件侧 TX 边界诊断计划（2026-12-05，12-06 更新）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md)：汇总 N8-3 无效尝试、6.18.63/6.1.116 启动日志对照、MMC good/bad 计数边界、GMAC_CONFIG TE/RE/speed/duplex 发送后解码、MTL Store-and-Forward、EEE/LPI、pause flow-control 与 RK3566 clock 源码审查；未发现明确 6.18 独有回归；§6.19 已收窄帧完整性报告结论，NDIS CRC/error 上报未验证，FCS 后线路错误仍未知；GMII TPESTS/MTL TXPAUSED/LPI/pause 的目标帧同步状态仍未知。
- [Project A N8-7 §6.19：TX 帧完整性报告结论范围复核（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#619-tx-帧完整性报告的结论范围复核-2026-12-06)：修正原报告对 NDIS CRC/error counters 的过度推断；只确认对端未报告收到目标广播及 MAC MMC 帧数/长度相符，FCS 后线路错误、帧头/边界错误与 NIC 静默丢弃仍未知。
- [Project A N8-5 P2/P3 单帧 TX descriptor 与 MAC MMC 统计记录（2026-12-05，12-06 交叉核对）](2026-12/PANTHER-X2-PROJECT-A-N8-5-P2-BASELINE-AND-EXPANDED-P2-20261205.md)：归档单帧 DMA descriptor writeback/reclaim、TX Tail、MMC frame/octet 计数；12-06 对照 6.1.116 黄金统计及三版本 MMC 源码，确认 GB 计数只代表 good+bad，good-only 值未保留，广播分类/长度桶零值在黄金基线也存在，不能用来判定本帧 bad；发送后既有 GMAC Reg0 解码为 GMAC_CONFIG、TE=1/RE=1。
- [Project A 6.18.63 启动日志与黄金基线逐次对照（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-BOOT-LOG-GOLDEN-COMPARISON-20261206.md)：对照 6.1.116 完整脱敏日志与 6.18.63 三份独立完整启动记录；均未见 Enabling HW TC/RX Parser。6.1.65 目前只有报告摘要，原始完整日志未找到，RXP marker 状态保持 unknown。
- [Project A 6.18.63 G5-A2 / 3E UART 启动日志（2026-12-05，脱敏归档）](../../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log)：完整用户提供启动会话（SPL/U-Boot、Linux kernel startup、3E BL-02 shell），用于与 6.1.116 黄金日志逐项对照；包含 GMAC ID/RGMII/delay/RFS/TSO probe 记录，未见 Enabling HW TC / RX Parser。
- [Project A N8-3 RTL8211F PHY PCS Loopback 实机尝试报告（2026-12-04）](2026-12/PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md)：三次裸写 MDIO 尝试均无效，carrier off / TE/RE 清零使帧未进入 MAC；既非 PASS 也非 FAIL，最终恢复基线。不得用作 PCS 数据路径失败证据。
- [Project A TX 帧完整性判别与 N8-2 既有结果复核（2026-12-04）](2026-12/PANTHER-X2-PROJECT-A-TX-FRAME-INTEGRITY-AND-N8-2-RECHECK-20261204.md)：第二轮 593,032 帧、37,954,048 bytes（64 bytes/frame）；对端广播增量仅背景水平，错误/丢弃为零，排除发帧数/帧长不一致，强烈反对有效广播帧仅 payload 错误；NDIS CRC 错误上报未经坏帧注入验证，FCS 后线路错误仍未知；不证明 RGMII/PHY 物理发射。
- [Project A N8-2-R：STMMAC TX callback 至 descriptor completion 边界审查（2026-12-03）](2026-12/PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md)：对照 6.1.65、6.1.116 与 6.18.63，确认 `NETDEV_TX_OK` 不能证明 DMA mapping/descriptor handoff；发现 DMA mapping failure（及条件性 EST max-SDU drop）可丢弃 skb 仍返回 `NETDEV_TX_OK`。DWMAC4 per-packet doorbell 是 tail-pointer 写入；N7 已有另一帧完整实机证据，N8-2 本帧仍缺逐帧 completion 记录。
- [Project A N8-2 MAC Loopback 单次测试可行性复核（2026-12-02，12-06 更新）](2026-12/PANTHER-X2-PROJECT-A-N8-2-MAC-LOOPBACK-DESIGN-REVIEW-20261202.md)：保留 N8-2 已有 FAIL 的证据边界；RXP 旧值恢复仅为条件性源码风险。6.18.63 与 6.1.116 完整 GMAC probe 日志均未见 Enabling HW TC/RX Parser，尚无 Panther RXP 实际调用证据，候选降级。
- [Project A RTL8211F PHY PCS Internal Loopback 设计与单次验证计划（2026-12-03，历史计划）](2026-12/PANTHER-X2-PROJECT-A-RTL8211F-PHY-PCS-LOOPBACK-PLAN-20261203.md)：原始 N8-3 计划，已由 12-04 实机执行报告取代；不要按旧计划重跑。
- [Project A RGMII TX 物理观测可行性评估（2026-12-02）](2026-12/PANTHER-X2-PROJECT-A-RGMII-TX-PHYSICAL-OBSERVABILITY-ASSESSMENT-20261202.md)：复核既有 Panther X2 pinctrl 与板级资料，确认 SoC TX pad 映射，但专用原理图/netlist/testpoint 仍缺；物理测量准备 BLOCKED，不猜测测点。
- [Project A DWMAC4 GMAC_CONFIG.TE 写入点与生命周期审计（2026-12-02，12-06 更新）](2026-12/PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md)：保留 RXP 旧值恢复的条件性风险；N8-5 发送后既有 Reg0 解码为 GMAC_CONFIG，TE=1/RE=1，DM=1、1000Mbps 编码、MAC loopback 关闭；目标帧瞬间仍无同步采样。
- [Project A DWMAC4 TE 只读接口审计（2026-12-02，12-06 更新）](2026-12/PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md)：仍无 TE 单项安全读取入口；但 N8-5 已有发送后宽 dump 可事后解码为 TE=1/RE=1，目标帧瞬间仍未知，不重复 dump。

- [Project A TX 红橙绿状态图（2026-12-01，12-06 更新）](2026-12/PANTHER-X2-PROJECT-A-TX-RED-AMBER-GREEN-STATUS-20261201.md)：绿色证据延伸到 descriptor completion 与 MAC MMC aggregate accounting；N8-5 接口 start 和发送后快照 TE=1/RE=1，1000Mbps Full 配置匹配；GMII TPESTS、MTL TXPAUSED、RGMII/PHY 输出仍未验证，对端未捕获目标帧的红色端到端结果不变。

- [Project A G6-B N7 ABCD-TX 发送路径与外部观测归档（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md)：记录单次 64-byte 测试帧、sender 返回值、iMac 未捕获目标帧、369/369 trace 完整性、控制器 stop/capture 状态问题、清理结果及 MAC→PHY 未验证边界。原始 trace/pcap 保留在用户本机，不公开提交未脱敏原件。

- [Project A G6-B N7 MAC→PHY 边界源码审计（2026-12-01）](2026-12/PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md)：比较 DWMAC4 writeback 与 link-up/MAC enable 顺序；descriptor 完成状态无新版本回归；N8-5 后续已解码发送后 GMAC_CONFIG TE=1/RE=1，但目标帧瞬间无同步采样；G6-A reset 证据状态为 INCOMPLETE。

## 2026-11

- [Panther X2 eMMC U-Boot 与 Vendor Storage 审计](2026-11/EMMC-UBOOT-VENDOR-STORAGE-AUDIT.md)：记录 eMMC BOOT/ROOTFS 只读检查、原始用户区 LBA 64/16384 与 Ophub U-Boot 二进制逐字节匹配、idbloader 内部 E25/RK3568 FDT 与旧 UART 的强指纹吻合、Vendor Storage LAN_MAC 条目结构及待验证的实际启动与 MAC 读取路径；MAC 和 UUID 已脱敏。
- [Panther X2 TF 启动故障调查](2026-11/TF-BOOT-FAILURE-INVESTIGATION.md)：汇总 6.12.81 实机 MMC 枚举后 EXT4/JBD2 I/O 错误的已知证据和未证明问题。
- [6.12.81 STMMAC 实验补丁 v2 静态审计](2026-11/61281-RTL8211F-DMA-WORKAROUND-PATCH-V2-REVIEW-20261118.md)：记录 PHYCR2 注入与 DMA 延时的代码位置、Panther X2 ethernet0 限定条件、接口核对结果及尚未完成的补丁应用/编译/实机验证。


