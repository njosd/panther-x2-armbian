# Panther X2 Project A：N8-7 软件侧 TX 单帧诊断结项报告

- 日期：2026-12-07
- 阶段状态：**CLOSED / COMPLETE（诊断与证据归档完成；端到端 TX 故障未定位）**
- 后继阶段：[N8-8 MAC—PHY TX 路径软件差异审查](PANTHER-X2-PROJECT-A-N8-8-MAC-PHY-TX-SOFTWARE-DIFF-REVIEW-20261207.md)
- 目标：Panther X2 / RK3566 / Linux 6.18.63+ / STMMAC-DWMAC4 / RTL8211F
- 范围：归档 N8-7 已完成的源码审查、CI、软件探针和单帧抓包证据；不包含新的硬件测试或物理测量。

## 1. 结项摘要

N8-7 已完成一次受控 one-shot TX 诊断。发送端 sendto() 接受完整 1514-byte 帧；内核 trace 记录目标帧进入 STMMAC、完成 DMA mapping、descriptor OWN handoff、TX tail-pointer 写入与回读匹配、GMAC TX protocol engine 状态从 IDLE 经 WAIT 进入 XFER，随后 descriptor OWN 清零并由驱动 reclaim。trace buffer 未发生丢失。

与此同时，iMac en0 在同步抓包窗口内没有捕获到匹配的 N87M 目标帧。当前证据边界为：

**Linux 软件提交、DWMAC4 descriptor/DMA completion/reclaim 和 GMAC 内部 TX protocol engine 活动均有正向证据；目标帧未到达 iMac 抓包点。MAC 内部状态不能证明 RGMII 电气输出，也不能证明 RTL8211F PHY 已接收该帧。MAC—RGMII—PHY—交换机—线缆—iMac 之间的外部交付边界仍未定位。**

N8-7 的阶段目标——完成单帧软件侧证据链、确认最后一个正向观测点、明确软件观测边界并形成后续方向——已经完成。N8-7 结项不等于 TX 故障已修复或端到端网络已通过。

## 2. 冻结源码、补丁与交付物

### 2.1 源码与补丁

- Linux 源码仓库：ophub/linux-6.18.y
- 冻结源码 commit：aee4e352a15d636cbc484f56819c6e59474dfd9f
- N8-7 补丁：patches/6.18.63-n8-7/0001-net-stmmac-n87-g1-g4-tracepoints.patch
- 最终补丁 SHA-256：8d3baa65164a5ad0fc55e369c181990b78ea1d0ae616f0e157403e0848e8873b
- sender：/3e/n87/panther-n87-tx
- 测试计划：/3e/n87/N8-7-TEST-PLAN.txt

探针 G1–G4 覆盖 marker 身份、DMA/descriptor/Tail 提交、descriptor completion/reclaim 和 q0 MTL→GMAC TX 状态采样。G4 使用平台地址 helper，最多 20 次只读采样，不包含 MMIO 写入、sleep/delay、动态分配或 workqueue。

### 2.2 GitHub Actions 与最终镜像工件

- Static review：[Run 47710831678](https://github.com/njosd/panther-x2-armbian/actions/runs/47710831678)
- Main build：[Run 47710817127](https://github.com/njosd/panther-x2-armbian/actions/runs/47710817127)
- 最终候选工件：[Run 47710847360](https://github.com/njosd/panther-x2-armbian/actions/runs/47710847360)
- Artifact ID：16014951376
- Artifact ZIP 大小：119,690,602 bytes
- Artifact ZIP SHA-256：0f060dfe18f3a34f8220f6609053c08822f8ebb6dc084dda3ec7e3a1d0a8b0f8
- Raw image：7,948,206,080 bytes
- Raw image SHA-256：6352c1e5edc1307be457364618fab0c67d9dc91d020ad16673bf0cd9470d914b
- Etcher 压缩镜像 SHA-256：f3441645f718844787c9456efcaea1222e2598affc0f3675feec0af4d7e6f902
- patch SHA-256：8d3baa65164a5ad0fc55e369c181990b78ea1d0ae616f0e157403e0848e8873b

CI 已验证探针程序及源码检查、镜像分区 e2fsck -fn、sgdisk -v，以及 Etcher 压缩镜像 gzip -t。冻结 patch stack、N8-7 patch 应用、静态检查、构建和打包流程成功。

**边界：** CI 成功仅证明源码补丁应用、构建、镜像打包和静态完整性检查成功，不代表硬件 TX 成功。最终 Etcher 工件用于 SU08G 测试环境；本阶段不涉及 eMMC 写入，SN64G 不属于本次测试介质。

## 3. 实机运行条件

- 目标系统：Panther X2，Linux 6.18.63+，G5-A2/N8-7 测试环境。
- 启动介质：SU08G 8GB TF；eMMC 保持不写。
- 网络接口：Panther eth0，ifindex=2。
- PHY：RTL8211F，link-up 1Gbps/Full。
- 对端：iMac en0，MAC 9c:5c:8e:bb:bf:b9，IP 192.168.9.50，1000baseT Full duplex。
- Panther sender source MAC：66:3c:df:ff:c9:b8；iMac en1 未用于本次抓包。
- tracefs：/sys/kernel/tracing；启用 N8-7 相关事件，保留全局 tracing 状态，未清空 trace buffer。

## 4. 唯一目标帧与 sender 结果

目标帧仅发送一次：广播目的地址 ff:ff:ff:ff:ff:ff，源 MAC 66:3c:df:ff:c9:b8，EtherType 0x88b5，marker N87M，sequence 1，frame length 1514 bytes（不含 FCS）。

sender 输出：

    tool=panther-n87-tx
    interface=eth0
    ifindex=2
    ifflags=0x1003
    source_mac=663cdfffc9b8
    destination_mac=ffffffffffff
    ethertype=88b5
    marker=N87M
    reserved=00000000
    sequence=1
    frame_len=1514
    frame_prefix=ffffffffffff663cdfffc9b888b54e38374d0000000000000001
    sendto_rc=1514
    sendto_errno=0
    boundary_A=PASS
    wire_delivery=NOT_VERIFIED

解释：sendto_rc=1514 证明完整帧被内核发送接口接受；它本身不证明帧已离开 GMAC 或到达 PHY/对端。

## 5. 内核 trace 证据

### 5.1 trace 完整性

- 总事件：32/32。
- CPU0：4 events；CPU1：28 events；CPU2/CPU3：0。
- overrun、commit overrun、dropped events 均为 0。
- trace buffer 未发生丢失，目标帧对应的已记录事件链完整。

事件结构：stages 1、2、4、5 各 2 条，共 8 条；G4 20 条；stages 8、9 各 2 条，共 4 条，合计 32 条。

### 5.2 G1/G2：帧进入驱动与 descriptor/Tail 提交

- G1 命中唯一 N87M marker，skb/frame length=1514。
- Stage 2 DMA mapping：DMA buffer 0xdd16a000；map_size=0x00000010000005ea，高 32 位表示 descriptor size 16，低 32 位表示 map length 1514。
- Stage 4 descriptor OWN handoff；原始 des23=0xb00005ea800005ea。
- Stage 5 TX ring DMA base 0xe0182000，Tail pointer=0xe0182010（ring + 16），写入后 readback 匹配，tail_rc=0。

Stage 5 的 dma_start=-22 对应 DWMAC4 ops 未提供可选 enable_dma_transmission callback，stmmac_do_void_callback() 对缺失 callback 返回 -EINVAL；Panther 实际 doorbell 是 dwmac4_set_tx_tail_ptr，Tail callback 返回 0 且 readback 匹配。因此该 -22 不是本帧 TX 失败。Stage 8/9 中 dma_start=0 是 tracepoint 常量字段，不代表再次调用 DMA-start callback。

### 5.3 G4：GMAC TX protocol engine 状态

20 次只读样本：
- gmac_config=0x08072203
- dma_tx_control=0x00081011
- mtl_tx_op_mode=0x003f000a
- mtl_tx_debug=0x00010012
- gmac_debug samples 0–13：0x00000000
- sample 14：0x00030000
- samples 15–19：0x00070000

按固定源码位定义：GMAC_DEBUG bit16 = TPESTS，由 0 变为 1；bits18:17 = TFCSTS，由 0 变为 1，再变为 3；状态 0=IDLE、1=WAIT、3=XFER。

sample 0 至 sample 19 总跨度约 44.041 µs，实际样本间隔约 2–3.5 µs；20 次不等于严格每 1 µs 采样。

**可证明：** 本帧发送窗口中，GMAC 内部 TX protocol engine 软件可见状态由 IDLE 推进到 WAIT/XFER。

**不能证明：** RGMII TX 引脚存在正确波形、RTL8211F 已接收帧、PHY MDI 已发射，或交换机/iMac 已接收帧。

### 5.4 G3：DMA completion 与 reclaim

- Stage 8：OWN bit31 清零，执行 dma_rmb() 后记录 completion；原始 des23=0x30000000800005ea。
- Stage 9：驱动完成 descriptor reclaim。
- 未见本次目标帧的 descriptor error summary。

**可证明：** DMA 已归还该 descriptor/buffer，驱动完成回收。descriptor completion/reclaim 不是线路发帧完成证明。

## 6. iMac 同步抓包结果

iMac 在 Panther 发送前启动 tcpdump，抓包覆盖发送窗口，之后 Ctrl+C 停止。过滤条件：

    ether proto 0x88b5 and ether[14:4] = 0x4e38374d and ether[18:4] = 0x00000000 and ether[22:4] = 0x00000001

结果：packets captured=0；packets received by filter=2385；packets dropped by kernel=0。

结论：iMac en0 在本次同步抓包窗口内没有捕获匹配 N87M/sequence=1 的目标帧。此结果不区分 MAC 外部输出、RGMII、PHY、交换机、线缆或 iMac 接收/捕获链中的具体故障位置。

## 7. 综合证据与结论分级

| 层次 | 结论 | 证据等级 |
|---|---|---|
| sender → Linux sendto | 完整 1514-byte 帧被接受 | 实机已验证 |
| STMMAC xmit / marker | 目标帧进入驱动路径 | 实机 trace 已验证 |
| DMA mapping | 成功映射目标帧 | 实机 trace 已验证 |
| descriptor OWN / Tail doorbell | OWN handoff、Tail 写入与 readback 匹配 | 实机 trace 已验证 |
| GMAC TX protocol engine | TPESTS 与 TFCSTS 进入 WAIT/XFER | 实机只读采样已验证 |
| descriptor completion / reclaim | OWN 清零并由驱动回收 | 实机 trace 已验证 |
| MAC MMC / GMII good-frame 统计 | 本轮没有新增可独立判定 good-only 的证据；N8-5 仅保留 GB 1 frame/68 bytes | 部分已验证，其余 unknown |
| GMAC → RGMII 电气输出 | 未观测 | 未验证 |
| RTL8211F 对本帧的接收 | 未观测 | 未验证 |
| PHY MDI / switch / cable / iMac 端到端交付 | iMac 未捕获目标帧，具体中间边界未知 | 端到端未通过，根因未知 |

### 可排除/可降级的简单假设

1. 不是 sender 未把帧交给内核：sendto_rc=1514。
2. 不是本帧没有进入 STMMAC：G1 marker 命中。
3. 不是本帧未完成 DMA mapping / descriptor handoff / Tail doorbell：G2 记录完整。
4. 不是本帧没有 DMA completion/reclaim：G3 stage 8/9 记录完整。
5. 不能再以“GMAC TX engine 完全没有启动”作为已证实解释：G4 观察到 TPESTS/TFCSTS 进入活动状态。
6. 不能把 N8-3 归类为 PHY PCS loopback FAIL：其三次裸写 MDIO 尝试均未形成有效 PCS 数据路径测试，帧未进入 MAC，既非 PASS 也非 FAIL。
7. RXP/FRP、MTL SF、EEE/LPI、flow-control、RK3566 1Gbps clock 源码差异：现有固定版本源码与日志对照未找到足以解释本次现象的明确 6.18 独有回归；部分发送瞬间状态未记录，故不是绝对排除所有运行态条件。

## 8. 遗留问题：全部转入 N8-8

N8-7 不再继续追踪下列问题；由 N8-8 通过固定源码、补丁和配置差分研究：

1. 6.18.63 RTL8211F driver/phylib 与 6.1.65、6.1.116 黄金基线的实际代码差异，尤其 config_init、RGMII delay、ALDPS、EEE、resume/suspend、link state 与 phylink 管理。
2. 6.18.63 STMMAC/DWMAC4 与黄金版本在 MAC TX、MTL FIFO、GMII TX protocol engine、Tail pointer、DMA/clock/interrupt 状态管理上的差异。
3. Rockchip RK3566 glue、DTS、GRF/CRU/PMUCRU 与 MAC—PHY interface 配置差异；只做源码/配置历史审查，不做寄存器写入或硬件测试。
4. Armbian 构建链究竟选择了哪些上游/厂商/社区源码、补丁、内核配置和 DTB；将“上游驱动变化”与“Armbian patch stack / Panther board integration 变化”分开归因。
5. 比较必须固定并记录三个版本的精确 commit、补丁集合、最终 config、DTS/DTB、构建来源和实机运行身份；不能只比较同名文件或推测 Armbian 自行编写了驱动。
6. 将每个差异标注为源码确认、构建输入确认、实际命中、未命中、可能相关或证据不足；只有能解释 N8-7 观测边界的差异才进入优先候选。

N8-8 默认不开展新硬件测试。默认工作范围为仓库现有源码、构建 workflow/manifest、补丁、配置、DTS/DTB 和已有日志的静态差分；若将来确有软件验证必要性，必须先单独提出可证伪假设和风险边界，不能自动恢复 N8-7 测试。

## 9. N8-7 结项判定

- [x] G1–G4 trace patch 静态审查、构建与工件完整性检查完成。
- [x] 最终 Etcher 可烧录压缩镜像工件及 SHA-256 归档。
- [x] SU08G 测试环境完成唯一 N87M one-shot。
- [x] sender、G1–G4 trace 与 iMac 同步抓包证据完成关联。
- [x] trace buffer 完整性核对完成，无丢失。
- [x] 明确最后一个正向证据点：GMAC 内部 TX protocol engine 进入 XFER；明确外部交付未获证。
- [x] 遗留软件差异问题移交 N8-8。
- [x] 不重复 N7/N8-2/N8-3/N8-5，不重复 N8-6，不执行 PHY loopback、寄存器写入或物理测量。

**最终状态：N8-7 CLOSED。** N8-7 诊断工作和证据归档完成；Panther X2 Linux 6.18 TX 外部交付问题仍 OPEN，进入 N8-8 软件差异审查。
