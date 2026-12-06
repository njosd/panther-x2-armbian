# Panther X2 Project A：TX 帧完整性判别与 N8-2 既有结果复核（2026-12-04）

- 日期：2026-12-04
- 目标板：Panther X2 / RK3566，3E BL-1 构建；内核 6.18.63+
- 连接：本机 USB 转串口 COM7（CH340），波特率 1500000
- 对端：本机以太网 Realtek USB GbE Family Controller（ifIndex 10），与 Panther 同二层域
- 范围：① 对"发送过程中装帧/打包出错导致对端收不到"假设做实机判别；② 复核仓库 N8-2 MAC 内部 loopback 既有结果，撤回一项重复的"下一步"建议
- 性质：**只读诊断 + 用户态只读计数 + L2 裸帧发送**。未写 PHY 寄存器、未改 GMAC_CONFIG、未改 DTB/配置、未碰 eMMC、未构建、未写卡、未重跑任何既有测试。板卡运行身份未改变。
- 脱敏说明：不公开 UART 原始输出文件与本机网卡 MAC 全值；原件留存在操作者本机。

## 1. 背景：本轮要回答的两个问题

### 1.1 用户提出的假设

"有没有可能是装帧打包错误——发到网上的数据在发送过程中打包出错，发出的数据是错的，所以接收端收不到？"

此前判定 TX 不通使用的判据是 PC 侧 neighbor cache 无 Panther 条目、ARP reply = 0、端口计数无净增长。这些只能证明**对端没有收到有效帧**，不能区分"帧根本没发出"与"帧发出去了但 bit 流错误、对端在物理层或 MAC 层丢弃"。该假设指向一个真实存在的证据盲区，需单独判别。

### 1.2 用户指出的重复

"MAC 内部 loopback 不是做过了嘛？到仓库里看，好像是失败的。"

经核对，仓库确实已有 N8-2 MAC 内部 loopback 的单次实机记录且结果为 FAIL。上一轮把"做 MAC 内部 loopback（GMAC_CONFIG.LM bit12）"列为下一步方向①，属于重复既有测试，本轮撤回。

## 2. N8-2 既有结果复核（仓库核对）

### 2.1 已确认的事实

| 项 | 仓库记录 |
| --- | --- |
| 测试名 | N8-2：MAC-side internal loopback（`GMAC_CONFIG.LM`，bit 12） |
| 执行时间 | 2026-12-03，一次性，`ethtool -t eth0 offline` |
| 镜像 | N8-2 MAC Loopback PREPARE-ONLY，Linux 6.18.63，SU08G TF RAM-only |
| 前置 | 接口 UP、carrier=1、operstate=up、RTL8211F 1Gbps/Full、Link detected: yes |
| 结果 | **FAIL**：`N8-2 MAC Loopback -110`（`-ETIMEDOUT`）、`rx_seen=0 length_ok=0 data_ok=0` |
| 归档位置 | `N8-2-MAC-LOOPBACK-DESIGN-REVIEW-20261202.md` 第 10 节；TX 红橙绿状态图 10.3 节 |
| 状态图位置 | 挂在绿色 F 节点（DWMAC4 writeback / reclaim）之后的**独立诊断支线**，标注"不经过 PHY，失败点未定位" |

### 2.2 必须守住的证据边界

1. **失败环节未定位。** 状态图 10.3 与 N8-2 设计报告 10.3 明确：现有证据不能区分"测试帧未成功提交 / MAC loopback 配置未生效 / RX DMA 回调未捕获"等原因，**不能直接判定 MAC 硬件损坏，也不能反推故障点位置**。
2. **`dev_direct_xmit()` 返回 OK 不等于帧已提交。** N8-2-R 报告指出 6.18.63 `stmmac_xmit()` 存在两条"丢弃但返回 `NETDEV_TX_OK`"路径：`dma_map_single()` 失败与条件性 EST max-SDU drop。N8-2 未保存该帧对应的 DMA mapping / descriptor OWN / tail-pointer / writeback / TX IRQ 逐帧记录。
3. **测试后累计统计不能归因。** N8-2 归档的 TX 14 / RX 458 是接口启动以来累计值，不是该次测试的单帧增量。
4. **回环点不覆盖外部路径。** MAC 内部回环止于 RK3566 DWMAC 内部，不经过 RGMII TXC/TXD/TX_CTL、RTL8211F PCS、MDI、磁性器件、网线或对端。
5. **跨运行不可互证。** N8-2 是另一镜像（PREPARE-ONLY / TF RAM-only）、另一运行，与当前 3E BL-1 不是同一运行身份；按仓库既有纪律，不得把 N8-2 的 FAIL 与当前 BL-1 的实机结果互相印证或移植。
6. **仓库纪律：不重跑。** 状态图 11.2 明确"N8-2 只保留一次 FAIL 记录，不重跑、不修正该测试包、不为它追加驱动补丁"；N8-2 设计报告 10.4 亦声明"一次性测试已结束"。

### 2.3 与 N8-3 的区分（避免混淆）

| | N8-2 | N8-3 |
| --- | --- | --- |
| 回环点 | DWMAC MAC 内部（`GMAC_CONFIG.LM`） | RTL8211F PHY PCS（`BMCR` bit 14） |
| 覆盖路径 | MAC TX → MAC RX | MAC TX → RGMII TX → PHY PCS → RGMII RX → MAC RX |
| 是否经过 PHY / RGMII | 否 | 是（数字侧） |
| 当前状态 | 已执行，FAIL，失败点未定位，不重跑 | 2026-12-04 三次裸写 MDIO 尝试均因 carrier off 停在"帧未进 MAC"，既非 PASS 也非 FAIL；需 phylib 窄模块新镜像闭环 |

### 2.4 撤回声明

上一轮对话中提出的"下一步方向①：MAC 内部 loopback（`GMAC_CONFIG.LM` bit12，绕开 carrier/qdisc）"**予以撤回**。理由：该测试即 N8-2，已执行且 FAIL，仓库明令不重跑；且绕开 carrier 的做法在 3E BL-1 上已被 `PACKET_QDISC_BYPASS` 验证为不可行（驱动层仍因 carrier=0 拒绝发送，见 N8-3 报告 4.2 节）。

## 3. "打包 / 发送中数据错误"假设的判别

### 3.1 假设拆分与 FCS 时序

以太网 FCS 由 MAC 按其实际发出的 bit 流计算，因此损坏发生时机会决定对端的可观测痕迹：

| 损坏位置 | FCS 是否覆盖错误 | 对端预期表现 |
| --- | --- | --- |
| DMA 搬运 / MAC 打包 / padding（FCS 之前） | 是，MAC 按坏数据算 FCS | CRC 校验通过 → 对端**收到帧**（内容错），广播/单播计数明显增长 |
| RGMII 线上 / PHY 编码 / MDI（FCS 之后） | 否，FCS 按原数据算好 | CRC 校验失败 → 对端 `ReceivedPacketErrors` / `ReceivedDiscardedPackets` 增长 |

两种"数据错误"都必须在对端留下计数字迹。**纯广播帧**是判别该假设最干净的载体：只要到达网卡就会计入广播计数，不依赖 ARP、neighbor cache 或协议栈。

### 3.2 判据工具的有效性核对（重要踩坑）

- Windows 性能计数器 `\Network Interface(*)\Packets Received Errors` / `Discarded` / `Bytes Received` 在本机返回全 0（`Bytes Received` 亦为 0，而背景流量明显存在）→ **该数据源无效，不能作判据**，已弃用。
- 改用 `Get-NetAdapterStatistics -Name '以太网'`：确认 `ReceivedPacketErrors`、`ReceivedDiscardedPackets`、`ReceivedBroadcastPackets`、`ReceivedBroadcastBytes`、`ReceivedBytes` 均为有效可读字段。
- 对端网卡身份核对：`Name=以太网`、`ifIndex=10`、`MacAddress=A0-CE-C8-C0-70-10`、`InterfaceDescription=Realtek USB GbE Family Controller`、`LinkSpeed=1 Gbps`。

### 3.3 测试方法

板上脚本 `/tmp/wb_burst5.py`：`AF_PACKET` 原始套接字持续 6 秒发送广播帧（`DST=ff:ff:ff:ff:ff:ff`、ethertype `0x88b5`、固定标记 `WB-BURST-CRC-DIFF-20261204`），前后读取 `mmc_tx_framecount_gb` 与 `mmc_tx_octetcount_gb` 差分。PC 侧在发帧窗口内以约 0.4 秒间隔高频采样上述有效统计字段，并做前后差分。共执行两轮。

发送前板卡基线：`operstate=up`、`carrier=1`、`Speed: 1000Mb/s`、`Duplex: Full`、`Link detected: yes`、`GMAC_CONFIG=0x08072203`（TE=1、RE=1）。全程未修改任何寄存器。

### 3.4 实测数据

| 轮次 | 板上发帧数 | 板上 MAC TX 计数增量 | 板上 MAC 字节增量 | PC `ReceivedPacketErrors` | PC `ReceivedDiscardedPackets` | PC 广播包增量 | PC 广播字节增量 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 579540 | 579540 | 37090560 | 0（全程） | 0（全程） | — | — |
| 2 | 593032 | **593032** | 37954048 | **0（全程）** | **0（全程）** | **+27** | **+1620** |

补充说明：

- 第 2 轮 `37954048 / 593032 = 64.0` 字节/帧，与 60 字节以太网帧（含 padding）+ 4 字节 FCS 精确一致，逐帧长度恒定；MAC 计数与发帧数逐帧精确同步。
- PC 广播包 +27 / 广播字节 +1620 与静默期背景基线（约 7.5 秒 +50 包）同量级，且窗口内均匀分散，属于办公室网络背景广播，不是 Panther 突发。总字节增量 16633 亦全为背景。
- 板上 MMC TX 错误计数（`underflow`、`carrier_error`、`excessdef`、`latecol`、`oversize`、`tx_payload_error`、`tx_ip_header_error`）全为 0。

### 3.5 结论与局限（2026-12-06 收窄）

**结论：** 本轮排除了“板上发帧调用数量与 MAC MMC 计数不一致 / 帧长异常”，并强烈反对“目标广播帧以有效 FCS、有效广播目的地址被对端正常接收但 payload 内容错误”这一情形。它**没有完全排除所有形式的帧内容/封装错误，也没有排除 FCS 之后的 RGMII/PHY/MDI 线路错误**。

- 第 2 轮板上发帧数、MAC TX frame count 增量均为 593,032，octet count 为 37,954,048（64 bytes/frame），支持 MAC 统计层的帧数/长度一致；它不是逐帧 payload hash 或 wire capture。
- 若帧在 FCS 前发生 payload 错误，但广播目的地址和长度仍有效，MAC 对错误 payload 计算 FCS 后，对端应能把它作为有效广播帧接收，广播计数应明显增加；实测没有出现该增量。因此这种“有效广播帧被接收、只是 payload 内容错”的假设受到强烈反证。
- 若错误发生在 FCS 之后（RGMII/PHY/MDI bit error），对端可能丢弃坏帧；本机 `ReceivedPacketErrors` / `ReceivedDiscardedPackets` 均为 0，但没有独立注入坏帧验证 Realtek USB GbE/NDIS 是否完整上报这些计数，故不能把零值当成“线上无 CRC 错误”的证明。
- 如果目的 MAC、长度字段或帧边界本身被错误改变，帧也可能被 NIC 分类到其他计数或直接丢弃；本轮没有对端逐帧抓包或 payload hash 对照，不能逐项排除。

因此，本轮可靠结论是：**对端没有报告接收到这批目标广播帧；板上 MAC MMC 记录了匹配的帧数与长度；错误究竟发生在 MAC 输出、RGMII/PHY/MDI，还是对端 PHY/MAC 的接收/丢弃路径，仍未定位。** 不得据此断言“信号根本没有到达 PC 网卡物理层”。

**局限（如实记录）：** Realtek USB GbE 的 NDIS CRC/error/discard 计数未经过独立坏帧注入校验；PC 侧未保存目标 marker 的 pcap；MAC MMC 的 GB 计数本身也不是逐帧 good-only 证明。

## 4. 合并后的证据边界

把本轮两条证据与仓库既有状态图对齐后：

| 节点 / 结论 | 状态 |
| --- | --- |
| 绿色 A–F（用户态 → skb → stmmac_xmit → DMA mapping → descriptor/OWN/tail → writeback/reclaim） | 仓库 N7 已验证，不动 |
| MAC MMC TX 计数逐帧精确增长、帧长 64.0 B 恒定、打包长度一致 | 本轮 3E BL-1 实机只读确认 |
| “帧数/帧长不一致；有效广播帧仅 payload 内容错误” | **本轮排除或强烈反证**；FCS 后线路错误、目的地址/帧边界错误仍未排除 |
| 板级硬件能力 / 当前 TX 物理路径 | 黄金基线证明同板硬件在 6.1.x 组合下可端到端工作；当前 link up/RX 证明 PHY 协商与 RX 方向可用，但 6.18.63 MAC→RGMII→PHY TX 数据路径仍未知 |
| DTB `tx_delay` / `rx_delay` / `phy-mode` / `clock_in_out` | 与黄金完全一致，已排除 |
| 速率特异性（1000M RGMII 时序） | 100M 下 ARP reply 同为 0，已排除 |
| PHY 变体识别（RTL8211F 后缀） | 丝印 `RTL8211F 7M78H2` 标准商用款，已排除 |
| N8-2 MAC 内部 loopback | **已执行 FAIL，失败点未定位，不重跑，不跨运行互证** |
| N8-3 PHY PCS loopback | 三次尝试无效，既非 PASS 也非 FAIL |
| 橙色 G–K（TE 运行态 / RGMII 波形 / PHY 编码 / MDI 发送 / 对端物理接收） | 仍全部橙色，缺直接证据 |
| 红色 L（对端抓到正确帧） | 端到端交付未通过 |

**收窄后的定位**：在 3E BL-1 上，板上 MAC MMC 计数与用户态发帧数量/64-byte 长度一致；对端未报告接收到目标广播突发。有效广播目的地址与 FCS 下仅 payload 内容错误的情形受到强烈反证，但 FCS 后线路错误、帧头/帧边界错误及对端静默丢弃仍未排除。黄金基线证明同板硬件具备正常工作的能力，当前 6.18.63 MAC→RGMII→PHY 输出与对端接收边界仍未直接观察，不能把故障限定为 MAC 计数之后的某个单一器件。

**关于 N8-2 FAIL 的推论边界**：N8-2 是唯一一个不经过 PHY 的实机回环测试且结果为 FAIL，方向与"故障在 MAC 内部或 MAC 出口附近"并不矛盾；但因其失败环节未定位、且属另一运行另一镜像，**不能据此把故障判定到 MAC 内部，也不能用它替代 3E BL-1 上的直接证据**。状态图颜色不因本次复核改变。

## 5. 修正后的下一步（去除重复项）

按仓库状态图第 11 节既有的禁止重复纪律，以下均为**未做过或尚未闭环**的方向，不含 MAC 内部 loopback：

1. **N8-2 FAIL 路径只读静态复核（仓库 P0，推荐先做）**：不重跑 N8-2，只用已有源码与归档日志追踪 `rx_seen=0` 可能停在哪一层——LM 位设置/清除、selftest 入口、测试帧提交、`silent-drop-success` 分支（DMA map failed / EST max-SDU）、TX queue 是否 stopped/frozen、RX descriptor/NAPI/回调。此项为纯只读复核，可解释独立支线的 FAIL 而不改变任何运行状态。
2. **构建 phylib 窄模块闭环 N8-3**：按 `N8-3窄诊断入口设计草案.md` 实现 `panther-phy-diag`，经 `phy_loopback()` 管理锁与 link 状态，debugfs 单文件 `loopback=0/1` + 强制恢复；需 GitHub Actions 交叉构建新镜像，重新做身份闭环（新 run / artifact / manifest / 哈希）。这是唯一能闭合 PHY 数字路径的实机测试。
3. **对端真实抓包**：需管理员权限运行 pktmon，或换装 Wireshark/npcap 的机器直连，直接观察线上有无坏帧。本机非管理员、无 npcap/Wireshark，当前受限。
4. **TE 单项只读（P4）/ EEE 受控 ON/OFF 对照（P5）**：仅在有明确新证据问题时推进；现成 TE 窄接口不存在，EEE 受控 A/B 结果仍不完整，不抢占主线。
5. **RGMII TXC/TXD/TX_CTL 物理观测（P2）**：需 Panther 专用 PCB/netlist/testpoint 资料，当前 BLOCKED，不猜测焊盘。

## 6. 附：本轮留存

- 板上脚本：`/tmp/wb_burst5.py`（6 秒持续广播发帧 + MMC 差分；仅用户态发帧与只读计数）。
- 本地留存：UART 输出、PC 侧统计采样记录留存在操作者本机，未公开提交。
- 相关仓库文档：TX 红橙绿状态图（2026-12-01，含 10.3 / 11.2 / 12 节）、N8-2 MAC Loopback 设计复核（第 10 节）、N8-2-R 边界审查、N8-3 实机尝试过程与结论（2026-12-04）。


## 7. 2026-12-06 结论范围复核

本报告原 §3.5 中“FCS 后错误必然使 PC CRC/error counter 增长”及“信号根本没有到达 PC 网卡物理层”的表述过强。原因是对端 Realtek USB GbE 的 NDIS 错误计数没有做独立坏帧注入验证；计数为零不能证明驱动完整上报所有 CRC/PHY 接收错误。

后续引用本报告时，采用本节修正后的结论：板上 MAC MMC 帧数/字节数与用户态发帧数/64-byte 长度相符；对端没有报告接收到目标广播突发；这强烈反对“有效广播帧只是在 payload 内容上错误”，但不排除 FCS 后物理/编码错误、目的地址/帧边界错误、NIC 静默丢弃或对端计数漏报。**本报告不能把故障定位到 MAC 之后某一个特定器件，也不能证明没有任何电气信号到达对端 PHY。**
