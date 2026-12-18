# 文档总索引

> **当前执行主线：NB #44 / Linux 6.1.194 基础软件包 Armbian 原生构建、打包及 eMMC 实机基础验收已 CLOSED / VERIFIED；当前推进 NC-L1，随后 NC-L2–L4 在该已验证基础上集成 NPU 并完成原生打包与整体/分包交付。** 唯一阶段顺序见 [执行控制计划](00-project/EXECUTION-CONTROL-PLAN.md)。项目 A/B 均已关闭归档。

本目录保存 Panther X2 项目 A 的架构决策、构建资料、硬件技术参考和历史测试证据，并归档独立的内核版本筛选记录（最初阶段编号 N10）。

## 当前实机基线

- [NB #42 / Linux 6.1.194 eMMC 启动与基础系统验收（2026-12-12）](reports/2026-12/PANTHER-X2-NB-42-6.1.194-EMMC-BOOT-AND-BASELINE-20261212.md)：Armbian-native NB 构建、Etcher 写入、eMMC 启动、板型识别、根分区、内存及 DHCPv4 结果。
- [NA / Linux 6.1.193 构建与 TF 实机核查（2026-12-11，历史）](reports/2026-12/PANTHER-X2-PROJECT-C-6.1.193-BASELINE-AND-HARDWARE-AUDIT-20261211.md)：保留此前 NA 流程的构建与硬件记录，不代表当前 eMMC 状态。

## 当前执行控制与 NB / NC 主线

- [Panther X2 NB / NC 构建与分段验证执行控制计划](00-project/EXECUTION-CONTROL-PLAN.md)：NB #44 / 6.1.194（CLOSED / VERIFIED）→ NC-L1 → NC-L2 → NC-L3 → NC-L4 → 单独授权的 NC 实机验证。每轮只推进当前阶段，复用未变化的上游产物。
- [PR #3 Linux 6.1.194 L2 验证记录](00-project/PR3-L2-6.1.194-VALIDATION.md)：独立 workflow 的历史/辅助验证记录，不是 NC-L2 最终生产实现。

## Armbian 内核源码快照研究（当前）

- [Panther X2 Armbian 真实内核源码快照研究（2026-12-18）](reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：真实 NB #44 / 6.1.194 源码跨 Job S1/S2 已通过独立 Runner 验收；本阶段只验证补丁前 Git 元数据与精确 checkout，不编译、不修改设备。
- 独立研究 workflow：`.github/workflows/validate-panther-real-kernel-source-snapshot.yml`；脚本：`scripts/research/validate-panther-real-kernel-snapshot.sh`。不属于生产 NB 构建流程。

## 独立内核版本筛选线：通用 Etcher 打包体系

- [N10 Linux 6.1.142 有线网络黄金基线与结项（2026-12-09）](reports/2026-12/PANTHER-X2-N10-6.1.142-ETHERNET-GOLDEN-BASELINE-AND-CLOSEOUT-20261209.md)：CI 与实机验收 PASS；SU08G TF 启动 Debian 12、RTL8211F 1Gbps/Full、DHCP 成功、启动摘要和 ttyS2 root 自动登录均已验证。UART 脱敏摘录位于 `../evidence/uart/`。N10 已 CLOSED。
- 原 N10 单版本 Workflow 已原位通用化，版本与完整源码 commit 参数化；配置/DTS 约束、根文件系统、网络服务、分区布局、镜像检查均共用，缓存按完整 commit 隔离。不另建 N11 打包脚本。
- [Linux 6.1.160 / 6.1.161 UART 启动证据归档（2026-12-09）](reports/2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.160-161-UART-RECORDS-20261209.md)：两个版本实机启动及有线 DHCP 均 PASS；完整脱敏日志、来源清单和 SHA-256 已归档于 `../evidence/uart/`。

## 项目 A 历史归档（非当前执行主线）
- [N8-5 P2/P3 单帧 TX 运行时证据与 MMC 统计复核（2026-12-05，12-06 更新）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-5-P2-BASELINE-AND-EXPANDED-P2-20261205.md)：单帧 descriptor completion/reclaim 已验证；MMC TX 聚合计数记录一帧/68 字节，good-only 值未保留；发送后既有 GMAC Reg0 解码为 GMAC_CONFIG、TE=1/RE=1；与 6.1.116 黄金基线对照后确认广播分类/长度桶零值无判别力。
- [6.18.63 启动日志与黄金基线逐次对照（2026-12-06）](reports/2026-12/PANTHER-X2-PROJECT-A-BOOT-LOG-GOLDEN-COMPARISON-20261206.md)：6.1.116 完整日志与 6.18.63 三份独立启动记录逐项对照；未见 RXP 启用 marker。6.1.65 目前只有报告摘要，完整原始日志未找到，相关 marker 状态保持 unknown。
- [6.18.63 G5-A2 / 3E UART 启动日志（2026-12-05，脱敏）](../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log)：完整用户提供启动会话的脱敏归档，含 SPL/U-Boot、Linux kernel startup 和 BL-02 read-only shell；用于与 6.1.116 黄金日志逐项对照。
- [N8-3 RTL8211F PHY PCS Loopback 实机尝试报告（2026-12-04）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md)：完整记录三次 BMCR 写入尝试、carrier/TE/RE 状态变化、20 帧发送未进入 MAC、QDISC_BYPASS 返回 ENOBUFS 及最终恢复；结论为测试无效，不能判 PHY PCS PASS/FAIL。
- [TX 帧完整性判别与 N8-2 结果复核（2026-12-04）](reports/2026-12/PANTHER-X2-PROJECT-A-TX-FRAME-INTEGRITY-AND-N8-2-RECHECK-20261204.md)：两轮广播压力发送（第二轮 593,032 帧）与对端网卡统计对照，排除发帧数/帧长不一致，强烈反对有效广播帧仅 payload 错误；NDIS CRC/error 上报未验证，FCS 后线路错误仍未知；同时重申 N8-2 不重跑、失败点未定位。
- [N8-6 GMAC / PHY / RGMII 只读运行时配置核查（2026-12-05）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-6-GMAC-RGMII-DT-READONLY-AUDIT-20261205.md)：归档 GMAC/RTL8211F、pinctrl 六组、CRU/PMUCRU 与 125 MHz fixed-clock 设备树引用；区分 DT 声明和实际运行频率/引脚/物理波形，N8-6A 至 N8-6E 只读核查完成：IO-domain 九路 supply、driver binding 与 supplier links 已验证；selector MMIO 成功、live GRF/PMUGRF、实际电压/时钟和 RGMII 波形仍未验证，后续转入 N8-7 软件侧诊断，不做硬件测试。
- [N8-7 软件侧 MAC→PHY 边界诊断计划与最终结项](reports/2026-12/PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md)：N8-7 已 CLOSED；最终 one-shot 的 sendto、G1/G2 DMA/descriptor/Tail、G4 GMAC TX engine WAIT→XFER、G3 completion/reclaim 均有正向证据，trace 32/32 无丢失；iMac en0 未捕获目标帧。GMAC 内部活动不等于 RGMII/PHY 输出，外部交付边界仍未知。历史计划与最终结论分别保留在计划 §6.23 和 [N8-7 结项报告](reports/2026-12/PANTHER-X2-PROJECT-A-N8-7-CLOSEOUT-20261207.md)。
- [N8-8 MAC—PHY TX 路径软件差异审查（2026-12-07，CLOSED；补充黄金版本/RK35xx BSP 边界审查）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-8-MAC-PHY-TX-SOFTWARE-DIFF-REVIEW-20261207.md)：追加 6.1.65→6.1.116 升级继承状态时间线、6.1.116 general kernel→6.1.174 RK35xx BSP 产品线分界、Panther GMAC DTS 对照、RTL8211F/MDIO workaround 顺序、BSP clock/DMA reset 差异与 U-Boot/SPL 未闭合项。根因仍未确认；不重跑旧测试。
- [N8-9 DTS、配置、网络驱动与 Etcher 启动链静态审计（2026-12-07，持续更新）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-DTS-CONFIG-BUILD-INPUT-AUDIT-20261207.md)：固定 6.1.134/6.1.99 A/B 源码和历史配置，重点比较板载 GMAC/RGMII/RTL8211F 初始化与 TX 路径；N8-9 范围收敛为有线网口 + SU08G TF + UART 日志。USB、Wi-Fi、蓝牙及其他非网络外设不适配、不验收。B DTS 只删除唯一未解析的非目标 USB xHCI overlay；构建只需确保 GMAC/TF 所需 DTB 可生成。
- [N8-9 前置：6.1.65→6.1.116 内核升级渠道只读溯源（2026-12-07）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-KERNEL-UPDATE-CHANNEL-PROVENANCE-20261207.md)：确认 Ophub 更新工具沿用 `/etc/ophub-release` 的 `KERNEL_REPO/KERNEL_TAGS` 选择发布渠道，不会自动从通用内核迁移到 RK35xx BSP；6.1.116 的历史 tag 记录存在 `stable`/`6.1.y` 差异，逐次升级命令与旧脚本版本仍未闭环。
 - [N8-9 错误 B 混合包实机网络补充与身份规则](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-WRONG-B-HISTORICAL-BASELINE-20261208.md)：错误 B 是 B 版非内核内容 + 误打包的 A 版 6.1.134 内核；不得按 uname/内核版本号识别整包。当前混合组合实机基础网络 PASS，正确 B 独立构建与原生内核实测仍单独记录。
- [N8-9 实机 A/B 证据固化与阶段结项（2026-12-08）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-EVIDENCE-FREEZE-20261208.md)：冻结 A 6.1.134 基础网络 PASS、B-native 6.1.99 TX/RX 异常采集、构建 Artifact/SHA、错误 B 历史样本隔离及未闭环项；不把 TX 统计等同物理发送。
- [N9 传统 Linux 6.18.7X 网口链路与 DHCP 失败（2026-12-08）](reports/2026-12/PANTHER-X2-PROJECT-A-N9-GENERAL-LINUX-6.18.7X-DHCP-FAIL-20261208.md)：GMAC/RTL8211F/RGMII 与 1Gbps Full 链路建立成功，但 ISC DHCP Client 未收到 DHCPOFFER；包体身份/打包正确性未核实，故“通用 Linux 6.18+ 在 Panther X2 上基础网络仍不可用”保留为条件性结论。
- [N9-P0 TX 证据账本与执行路径观测矩阵（2026-12-08）](reports/2026-12/PANTHER-X2-PROJECT-A-N9-P0-EVIDENCE-LEDGER-AND-TX-OBSERVABILITY-MATRIX-20261208.md)：回溯 N8-5/N8-7 单帧 trace 与 N8-9 A/B 统计证据，严格隔离不同内核/帧/启动会话，列出每一 TX 阶段的已观察事实和缺口；首个 A/B 行为分歧点仍未定位。
- [传统 Linux 6.18.67 Panther X2 有线网络测试方案（2026-12-08）](reports/2026-12/PANTHER-X2-PROJECT-A-GENERAL-LINUX-6.18-ETHERNET-TEST-PLAN-20261208.md)：按用户决定暂缓 RK35xx BSP 路线，先以 `unifreq/linux-6.18.y@2d5847180c2c39d8b4a1b1b73a75a266e24b5ca2`（Linux 6.18.67）构建单一 SU08G Etcher 测试镜像；明确复用边界、输入冻结门槛、网络验收和不触碰 eMMC/SN64G 的安全约束。目标源版本与构建输入审计见专项计划；后续 6.18.7X 实机 DHCP 失败结果另见 N9 报告，实际包体身份仍待核验。
- [N9 TX 执行行为与数据流根因定位计划（2026-12-08）](reports/2026-12/PANTHER-X2-PROJECT-A-N9-TX-EXECUTION-DATAFLOW-ROOT-CAUSE-PLAN-20261208.md)：N9 定义为同一数据包在 A/B 内核中的实际执行路径、DMA/descriptor/寄存器状态和最终数据流向比较，先只读建立证据账本与执行链，不预授权硬件测试。
- [N8-9 A / Linux 6.1.134 实机网络基线（2026-12-08，脱敏）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-A-6.1.134-ETHERNET-BASELINE-20261208.md)：记录 A 包进入 Debian 12、RTL8211F 千兆链路、DHCPv4、网关 ICMP 5/5；补充 GMAC live-DT 关键属性、MDIO/PHY ID、RGMII delay/reset/clock 引用、DWMAC4/5 能力、offload/Ring/Coalesce、扩展统计与 IRQ。标记 ext4 noatime 导致 initramfs fallback 的独立问题，并明确外网/DNS/TCP/UDP/长期稳定性尚未验证。
- [N8-9 RK35xx BSP 首次导入前后版本实机对照（计划阶段）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-RK35XX-BSP-IMPORT-BOUNDARY-TEST-PLAN-20261207.md)：A/B 仅作为诊断样本，不追求完整 BSP 功能；分别构建 Etcher 镜像，在 SU08G 上验证启动、TF 数据分区和板载有线网口，eMMC 不写入。
- [N8-2-R STMMAC TX callback→descriptor completion 源码审查（2026-12-03）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md)：对照黄金 6.1.65/6.1.116 与 6.18.63，发现 DMA mapping failure 可在丢弃 skb 后仍返回 `NETDEV_TX_OK`；确认 Panther 0x51 DWMAC4 per-packet doorbell 是 TX tail-pointer 写入。N7 有另一帧完整实机证据，N8-2 本帧未形成逐帧 TX completion 证据；未重复测试或操作设备。
- [RGMII TX 物理观测可行性评估（2026-12-02）](reports/2026-12/PANTHER-X2-PROJECT-A-RGMII-TX-PHYSICAL-OBSERVABILITY-ASSESSMENT-20261202.md)：复核 SoC TX pad 与既有板级资料；Panther X2 专用原理图/netlist/testpoint 未找到，物理测量 BLOCKED，不臆造测点。

- [TX 红橙绿状态图（2026-12-01，12-06 更新）](reports/2026-12/PANTHER-X2-PROJECT-A-TX-RED-AMBER-GREEN-STATUS-20261201.md)：绿色证据延伸到 DWMAC4 descriptor completion/reclaim 与 MAC MMC TX aggregate accounting（good-only 分类仍 unknown）；N8-5 接口 start 和发送后快照 TE=1/RE=1、1000Mbps Full 编码匹配；TX 帧完整性实测确认发帧数/帧长与 MAC MMC 计数一致，并强烈反对有效广播帧仅 payload 错误；FCS 后线路错误仍未知；N8-3 PCS loopback 三次尝试均无效、既非 PASS 也非 FAIL；GMII/RGMII/PHY 输出仍缺直接证据，对端未捕获目标帧仍为端到端未通过。

- [DWMAC4 GMAC_CONFIG.TE 生命周期审计（2026-12-02）](reports/2026-12/PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md)：对照三个固定版本的 TE 生命周期；补充并发审查发现 DWMAC510 RXP 路径存在条件性旧值恢复覆盖风险；6.18.63 与 6.1.116 完整 probe 日志均未见 RXP 启用 marker，Panther 实际 RXP 调用缺乏证据；N8-5 发送后 GMAC_CONFIG TE/RE=1，不提交补丁。

- [DWMAC4 TE 只读接口审计（2026-12-02）](reports/2026-12/PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md)：确认现有 ethtool register dump 范围过宽、STMMAC debugfs 没有 TE 单项状态文件；6.1.65/6.1.116 同样没有窄接口。N8-5 既有发送后 Reg0 已事后解码为 TE=1/RE=1，但目标帧瞬间仍未知；不做新的宽范围读取。

- [G6-B N7 MAC→PHY 边界源码审计（2026-12-01）](reports/2026-12/PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md)：对照 6.1.65、6.1.116 与 6.18.63 的 DWMAC4 writeback、link-up、TX clock 和 MAC enable 顺序；确认 descriptor 状态语义一致；N8-5 后续已解码发送后 GMAC_CONFIG TE=1/RE=1，但目标帧瞬间无同步采样，G6-A reset 证据仍不完整。

- [G6-B N7 ABCD-TX 发送路径与外部观测归档（2026-12-01）](reports/2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md)：归档 Run ID C4E91A72 的 sender、iMac pcap、369-event trace 完整性、trace 控制器清理和阶段性结论；明确 Linux 软件发送路径已观察到，但 MAC→PHY 物理发送未验证。

- [6.18.63 GMAC1 / STMMAC / DWMAC4 补充源码审计（2026-11-29）](reports/2026-11/PANTHER-X2-PROJECT-A-6.18.63-GMAC-DMA-SUPPLEMENTAL-SOURCE-AUDIT-20261129.md)：补充 DMA/GRF/RGMII/PHY/IRQ/NAPI 静态结论与未决观察项；不替代 R5/R6 精确黄金基线报告，不改变硬件准入状态。

- [Patch A/B 错误路径交叉审计（2026-11-29）](reports/2026-11/PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md)：归档资源 ownership、GRF prepare/commit/rollback、regulator 与 runtime-PM 错误路径矩阵；仅静态设计审计，硬件 probe 仍受 SWITCH_REG1 共享供电阻断。

- [项目 A 总路线图](reports/2026-11/PANTHER-X2-PROJECT-A-MASTER-ROADMAP-20261121.md)：唯一权威路线，涵盖项目边界、JP U-Boot 测试基线论证、最小系统架构、组件选择原则、安全门和 B0—B7。
- [项目 A 分阶段实施计划](reports/2026-11/PANTHER-X2-PROJECT-A-IMPLEMENTATION-PLAN-20261121.md)：B0—B7 细化为可执行子步骤、验收标准和停止条件。
- [B1 最小 RAM 启动与 eMMC 安全关口审计](reports/2026-11/PANTHER-X2-MINIMAL-RAM-BOOT-PLAN-AND-EMMC-SAFETY-GATE-20261121.md)：B1 的专项技术证据与安全审计。
- [项目 A 干净基线与网络组件隔离决策（2026-11-22）](reports/2026-11/PANTHER-X2-PROJECT-A-CLEAN-BASELINE-AND-NETWORK-COMPONENT-ISOLATION-20261122.md)：项目 A 总目标修订、B1 网络变量隔离门和逐项引入规则。
- [B1 纯 RAM 干净基线构建实施记录（2026-11-22）](reports/2026-11/PANTHER-X2-PROJECT-A-B1-CLEAN-RAM-BUILD-IMPLEMENTATION-20261122.md)：B1 构建输入、隔离边界、CI workflow 和当前未验证项。
- [2026-11 报告索引](reports/2026-11/README.md)：项目 A 文件及独立历史专题索引。
- [G4-P-R Provider / Regulator 只读运行时观察（2026-11-27）](reports/2026-11/PANTHER-X2-G4-PR-REGULATOR-READONLY-RUNTIME-OBSERVATION-20261127.md)：RK809 provider 与九路 IO-domain supply 的只读运行时映射及状态记录；不构成 IO-domain consumer 放行。

项目 A 与项目 B 已于 2026-12-11 关闭归档。新对话、新任务和仓库更新必须先回读 [项目状态索引](../projects/README.md) 与 [项目 C 路线](../projects/project-c/README.md)。项目 A/B 文档仅作为历史证据和参考；与项目 C 冲突时，以项目 C 文档为准。


## 补充设计复核（不改变当前执行主线）
- [N8-2 MAC Loopback 实机结果归档（2026-12-03）](reports/2026-12/PANTHER-X2-PROJECT-A-N8-2-MAC-LOOPBACK-DESIGN-REVIEW-20261202.md)：6.18.63 实机网卡/RTL8211F/1Gbps carrier 正常；唯一一次 MAC 内部 loopback FAIL，rx_seen=0、-ETIMEDOUT。明确该测试止于 RK3566 MAC 内部，不经过 PHY 数据回环。
- [RTL8211F PHY PCS Internal Loopback 设计与单次验证计划（2026-12-03）](reports/2026-12/PANTHER-X2-PROJECT-A-RTL8211F-PHY-PCS-LOOPBACK-PLAN-20261203.md)：依据 RTL8211F BMCR bit 14 的 PCS loopback 定义，规划覆盖 MAC↔RGMII↔PHY PCS↔RGMII↔MAC 的单次验证；先恢复 3E BL-1，只读确认 PHY 变体、phylib API 和恢复策略，尚未写 MDIO/执行。

## 项目边界

项目 A 只负责最小 RAM Linux 启动、基础硬件枚举、Panther X2 板载有线千兆以太网口的静态连通性及必要 TCP/UDP 验证、可复现构建和长期启动架构评估。Wi-Fi/无线网络、蓝牙及其所有相关控制器、驱动、固件、协议和用户空间组件永久排除在项目 A 的研究、构建、测试、验收和后续引入范围之外；USB/PCIe 外接网卡亦排除。

网卡故障根因调查、GMAC/MDIO/PHY 驱动专项根因排障仍为独立历史专题，项目 A 不恢复其根因调查。但项目 A 必须将相关历史线索作为风险输入，在 B1 干净基线中隔离 GMAC 及所有未经审查、可能影响网络行为的组件；基线通过后再按单变量顺序逐项引入。隔离和受控引入是项目 A 的实验设计与验收条件，不是项目 B 专项排障。

家庭照片中心、Immich、NPU/RKNN、正式存储采购与备份恢复属于后续独立阶段。

## 项目 B 历史成果的复用规则

项目 B 当前封存，不开展新的专项排障；但项目 A 可以并应当使用项目 B 中全部相关历史成果。项目 A 每项相关工作开始前，先检索旧报告、源码分析、实验记录和原始证据。项目 B 已完成且证据充分的实验不得重复，直接引用结果；引用时保留原始证据等级、测试条件和适用边界。仅在旧证据不能回答当前问题、环境实质变化或存在明确证据缺口时，才考虑最小化补充验证，并说明必要性。项目 A 继承成果不等于恢复项目 B。

## 文档分类

| 目录 | 内容 |
|---|---|
| [00-project](00-project/) | 项目目标、阶段规划、决策和状态 |
| [01-hardware](01-hardware/) | 硬件规格、实机识别结果 |
| [02-boot](02-boot/) | U-Boot、启动链、TF/eMMC、UART |
| [03-kernel-bsp](03-kernel-bsp/) | 内核、BSP、DTS、驱动来源 |
| [04-network](04-network/) | 基础网络资料及独立网络专题历史证据 |
| [05-storage](05-storage/) | MMC、EXT4、USB、外置存储 |
| [06-npu-rknn](06-npu-rknn/) | NPU、RKNN、RGA、VDEC |
| [07-immich](07-immich/) | Immich 架构与运行验证 |
| [08-operations](08-operations/) | 部署、维护、备份和恢复 |
| [reports](reports/) | 按日期归档的阶段性报告 |

## 旧路线与技术文档的处理规则

- 旧版最小系统 P1—P8 路线和旧 initramfs 蓝图已由项目 A B0—B7 取代；旧文件保留兼容路径和历史说明，不再作为执行指令。
- [开发阶段与启动介质原则](DEVELOPMENT-STAGES-AND-BOOT-MEDIA-POLICY.md)、[BUILD-PLAN](BUILD-PLAN.md)、[BOOT-DEPENDENCY-AUDIT](BOOT-DEPENDENCY-AUDIT.md) 等技术资料作为历史/专题参考；与项目 A 冲突时不得覆盖项目 A 决策。
- GMAC 专项报告继续保留在独立专题档案，不在项目 A 路线图中引用为待办或执行步骤。

## 维护约定

1. 项目 A 阶段状态只更新在总路线图与实施计划，并由专项报告提供证据。
2. 每次审计/验证结束后记录日期、目标版本/设备、条件、结果、证据路径/Actions、结论等级和未解决问题。
3. 区分已验证、静态审计确认、待验证、推测/候选。
4. 原始证据只追加，不覆盖；分析结论另存报告。
5. 不因目录整理删除旧文件；历史路径保留或提供映射。
6. 大型镜像和构建产物不直接提交 Git；使用 Actions Artifacts/Releases，并记录 Run、Artifact、SHA-256。

## NPU / RKNN 验证进展（2026-12-14）

- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：Linux 6.1.194 / TF SU08G 上 RKNPU 模块加载、platform binding 和 DRM render node 已验证；当前 CI 构建显式禁用 devfreq。RKNN Runtime、模型兼容性与真实推理仍未验证。专题入口见 [06-npu-rknn](06-npu-rknn/README.md)。

## Docker 与本地存储（2026-12-13）

- [Panther X2 Docker / TF 数据根目录基线与验收报告](reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)：记录 Docker Engine/containerd/runc 版本、eMMC 程序与 TF 数据分离、Docker/containerd 数据目录及 TF 挂载保护。后续已完成 Sun-Panel 2.0.2 正式恢复和 Portainer CE 2.45.5 初始化/本机 Docker 接管；测试容器保留为停止状态。
- [Panther X2 本地存储架构与 Sun-Panel 恢复计划](architecture/PANTHER-X2-LOCAL-STORAGE-ARCHITECTURE-AND-SUN-PANEL-RECOVERY-PLAN-20261213.md)：记录 64GB TF 当前用途、外置 SSD 的 Immich 目标布局及备份恢复边界。
- [Panther X2 ZRAM / Swap 与 Immich 内存规划评估](reports/2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)：记录当前 Armbian ZRAM 配置和 4GB RAM 资源快照；决策为保留现状，待 Immich 真实负载后再评估。
