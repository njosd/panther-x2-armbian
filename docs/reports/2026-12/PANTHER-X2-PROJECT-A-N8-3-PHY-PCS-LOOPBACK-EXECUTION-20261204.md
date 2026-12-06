# Panther X2 Project A：N8-3 RTL8211F PHY PCS Internal Loopback 实机尝试过程与结论（2026-12-04）

- 日期：2026-12-04
- 目标板：Panther X2 / RK3566，3E BL-1 构建
- 内核：6.18.63+（编译 2026-12-02）；L2-only（无 `CONFIG_INET` / `CONFIG_IPV6`）为 3E BL-1 刻意裁剪的诊断设计，非缺陷
- 连接：本机 USB 转串口 COM7（CH340），波特率 1500000
- 目标 PHY：RTL8211F，丝印 `RTL8211F 7M78H2`（标准商用款，55nm，无 I/D/FDI/VD 变体），MDIO `stmmac-0:00`，`phy_id=0x001cc916`
- 状态：**N8-3 未完成有效闭环**。三次受控写入尝试均停在"帧未进入 MAC"，既不能判 PASS 也不能判 FAIL。板卡已恢复到基线。
- 脱敏说明：本报告不公开 UART 原始输出文件与本机网卡 MAC 全值；原件留存在操作者本机，按 G6-B N7 报告同类处理。

## 1. 背景与目标

仓库 N8-3 计划（2026-12-03）拟用 RTL8211F PHY PCS internal loopback，验证数字回环路径：

```text
RK3566 DWMAC TX -> RGMII TX -> RTL8211F PCS loopback -> RGMII RX -> DWMAC RX
```

该路径跨越 RK3566 与 RTL8211F 之间的 RGMII 数字接口与 PHY 内部 PCS，不经过 MDI 模拟线路、磁性器件、网线或对端。

**3E BL-1 的定位需要明确**：该版本不是功能缩水的普通镜像，而是专门为"排除 Panther 硬件在 6.18.Y 内核下 TX 不通"打包的最小网络诊断版本。它刻意裁掉大量网络相关组件以减少干扰，目的是在干净环境里复现并定位 TX 故障。因此：

- L2-only（无 `CONFIG_INET` / `CONFIG_IPV6`）是**实验设计变量，不是故障嫌疑点**，也不能当作"与黄金基线不可 A/B"的理由；
- 验证必须落到 L2 层（`AF_PACKET` 裸帧），本次全程如此，未依赖 ping / DNS；
- 该版本在最小配置下仍复现 TX 不通，恰恰说明故障不依赖被裁掉的组件，核心 MAC / RGMII / PHY 数字路径本身就是怀疑对象——这正是 3E BL-1 要回答的问题。

2026-12-04 的实机排查先确认了两项前置：
1. **同板硬件能力有黄金基线正向证据**（见第 5 节）：6.1.65 / 6.1.116 在同一块板上端到端工作；当前 3E BL-1 也 link up 1G/Full 且 RX 正常。但这不等于 6.18.63 当前 MAC→RGMII TX 数据路径已经被证明正常。
2. **DTB 关键值与黄金完全一致**（见第 6 节）：tx_delay / rx_delay / phy-mode / clock_in_out 均相同，delay 这个最可疑单变量可排除。

因此故障域收敛到软件配置与驱动行为，N8-3 的判别力上升，值得执行一次受控尝试。

## 2. 执行前的方法学核对（关键决策）

原设计草案（2026-12-03）要求：走 phylib `phy_loopback()` API、用 debugfs 窄模块、禁止裸写 MDIO。原因是 3E BL-1 上无任何受支持的 PHY loopback 入口：

| 候选入口 | 实测 |
| --- | --- |
| phytool / mdio / mdio-tool / mii-tool | 全部 MISSING |
| `/sys/class/net/eth0/phydev/` 下 bmcr/bmsr | 仅有 uevent/phy_id/phy_interface/statistics |
| `ethtool -t eth0` | `Operation not supported` |
| `ethtool --show-priv-flags` | `netlink error: Operation not supported` |
| `/dev/mdio*` | 不存在 |
| `/sys/kernel/debug/` | 空（无 stmmac/phy 节点） |

实机探查发现新的可能路径：root 可读写 `/dev/mem`，`CONFIG_MII/PHYLIB/OF_MDIO=y`，mmap 可用 → Python 可直接读写 PHY 寄存器。据此决定：

- 先用只读快照验证 MDIO 读方法正确、PHY ID 三方一致；
- 再对照 Linux v6.18 源码确认 `genphy_loopback()` 的正确 BMCR 编码；
- 三方确认丝印后缀解除变体歧义后，才做受控写入尝试；
- 全程保留恢复到原值的能力（BMCR 原值 `0x1040`）。

### 2.1 源码级确认的 MDIO 方法

- 寄存器：`GMAC_MDIO_ADDR=0x200`（物理 `0xfe010200`）、`GMAC_MDIO_DATA=0x204`（`0xfe010204`），GMAC base `0xfe010000`。
- 编码：`addr_shift=21`、`reg_shift=16`、`clk_csr_shift=8`、`GBUSY=BIT(0)`、`READ_CMD=3<<2`、`WRITE_CMD=1<<2`。
- 读序列：轮询 GBUSY 清零 → 写 DATA=0 → 写 ADDR（含 READ_CMD|GBUSY）→ 轮询 GBUSY 清零 → 读 DATA 低 16 位。
- 正确 loopback 值：`genphy_loopback()` = `BMCR_LOOPBACK | mii_bmcr_encode_fixed(1000, FULL)`，关 autoneg，即 `BMCR=0x4140`。
- 区分：`PHY PCS loopback = BMCR bit14`；`MAC loopback = GMAC_CONFIG.LM(bit12)`。N8-3 目标是前者。

### 2.2 只读基线快照（2026-12-04）

| 寄存器 | 原值 | 含义 |
| --- | --- | --- |
| BMCR (reg0) | `0x1040` | AN enable=1，speed 1000，loopback bit14=0 |
| BMSR (reg1) | `0x79ad` | link up，AN complete |
| ANAR (reg4) | `0x0de1` | — |
| ANLPAR (reg5) | `0xcde1` | — |
| CTR1000 (reg9) | `0x0200` | — |
| GMAC_CONFIG | `0x08072203` | TE=1，RE=1 |

快照结论：MDIO 读方法验证通过；PHY ID `0x001cc916` 与内核、驱动、丝印三方一致；恢复目标确定为 BMCR 写回 `0x1040`。

## 3. 三次写入尝试过程与逐步结论

### 3.1 第一次：误写 `BMCR=0x5040`（保留 autoneg）

- 动作：写 `0x5040`（loopback bit + AN enable 仍在），意图"只加 loopback 位、不动 autoneg"。
- 结果：PHY link down，测试无效。
- 结论：写法错误。源码确认 `genphy_loopback()` 会关闭 autoneg 并按固定 speed/duplex 编码，正确值是 `0x4140`，不是 `0x5040`。本次未产生有效证据，已恢复。

### 3.2 第二次：写 `BMCR=0x4140`（正确 loopback 编码）

原始 UART 输出（节选）：

```text
STEP0 BMCR=0x1040 BMSR=0x79ad TE/RE=(1, 1) GCFG=0x08072203 TX=1649 RX=6433
[3133.526364] rk_gmac-dwmac fe010000.ethernet eth0: Link is Down
STEP1 BMCR_WR=0x4140 LOOPBIT=1 ANBIT=0 BMSR=0x798d LINK_UP=1 TE=0 RE=0 GCFG=0x08072200
STEP2 SENT=20 TX_DELTA=0 RX_DELTA=0 RXCRC_DELTA=0
STEP2B BMSR=0x798d LINK_UP=1 TE/RE=(0, 0)
STEP3 RESTORE BMCR=0x1040 LOOPBIT=0 BMSR=0x7989 LINK_UP=0
```

- 观察：BMCR 写入正确（LOOPBIT=1、ANBIT=0），PHY 侧 BMSR 显示 LINK_UP=1。但内核打印 `Link is Down` 并把 GMAC_CONFIG 的 TE/RE 清零（`0x08072203` → `0x08072200`）。
- 发 20 帧：`TX_DELTA=0`、`RX_DELTA=0`、`RXCRC_DELTA=0`。
- 结论：**测试无效**。TE/RE=0 时 MAC 发送被禁用，帧发不出；BMSR 的 LINK_UP=1 只是 PHY 内部环回假 link，不代表内核 carrier 有效。不能判 PASS/FAIL。

### 3.3 第三次：保持 `0x4140` 并手动置回 TE/RE

按用户"继续第三次，把 TE/RE 重新置回"的授权执行。原始 UART 输出（节选）：

```text
STEP0 BMCR=0x1040 BMSR=0x79ad TE/RE=(1, 1) GCFG=0x08072203 TX=1649 RX=7061
[3476.032829] rk_gmac-dwmac fe010000.ethernet eth0: Link is Down
STEP1 BMCR=0x4140 LOOPBIT=1 BMSR=0x798d LINK=1 TE=0 RE=0 GCFG=0x08072200
STEP1B AFTER_SET TE=1 RE=1 GCFG=0x08072203
STEP2 SENT=20 TXD=0 RXD=0 CRCD=0 TE=1 RE=1 GCFG=0x08072203
STEP2B TAG_RX=0 TAG_TX_TAP=0 BMSR=0x798d LINK=1
STEP3 RESTORE BMCR=0x1040 LOOPBIT=0 BMSR=0x7989 LINK=0 GCFG=0x08072203
```

- 观察：内核再次清零 TE/RE；脚本手动 `wr32(GCFG|0x3)` 置回成功（`STEP1B TE=1 RE=1 GCFG=0x08072203`）。
- 但 `STEP2` 仍 `TXD=0`、`RXD=0`、`CRCD=0`；唯一标记帧 `TAG_RX=0`，且 `TAG_TX_TAP=0`——连本机 outgoing tap 都没有抓到帧。
- 结论：**测试仍无效**。TE/RE 已置回却仍发不出帧，说明卡点不在 TE/RE 本身。

## 4. 追加验证：定位真正卡点

### 4.1 carrier 验证（`wb_carrier_chk.py`）

```text
A_BASELINE    carrier=1 oper=up   TE=1 RE=1 GCFG=0x08072203 BMSR=0x79ad
B_LB_IMMED    carrier=1 oper=up   TE=1 RE=1 GCFG=0x08072203 BMSR=0x7989
[3526.699505] ... Link is Down
C_LB_TERESET  carrier=0 oper=down TE=0 RE=0 GCFG=0x08072200 BMSR=0x798d
D_LB_AFTER2S  carrier=0 oper=down TE=0 RE=0 GCFG=0x08072200 BMSR=0x798d
E_RESTORE     carrier=0 oper=down TE=0 RE=0 GCFG=0x08072200 BMSR=0x7989
[3531.767333] ... Link is Up - 1Gbps/Full
```

- 写 `0x4140` 后，PHY BMSR link 位先掉后起（`0x7989`→`0x798d`，内部环回假 link），但内核在延迟 workqueue 执行 `netif_carrier_off`（carrier 1→0、operstate up→down）并清 TE/RE。
- 用户态在 `B_LB_IMMED` 时刻看到的 `carrier=1` 是内核尚未处理 link down 的瞬时窗口；随后内核处理完成，`carrier=0`。
- **根因**：carrier=0 让 qdisc 层直接丢弃所有发送帧，帧根本没到 MAC，TX 计数不增。单纯置回 TE/RE 不够。

### 4.2 QDISC_BYPASS 决定性验证（`wb_qdisc_bypass.py`）

设 `PACKET_QDISC_BYPASS=20` 绕过 qdisc 直送驱动，把"PHY 数字环回能力"与"内核 carrier 状态管理"分离：

```text
S0 BASELINE carrier=1 BMCR=0x1040 BMSR=0x79ad GCFG=0x08072203
[3577.366167] ... Link is Down
S1 LB carrier=0 BMCR=0x4140 BMSR=0x798d TE=1 RE=1 GCFG=0x08072203
SEND_ERR [Errno 105] No buffer space available
S2 bypass=True sentbytes=0 TXD=0 RXD=0 CRCD=0 TAG_RX=0 TAG_TX_TAP=0
S3 RESTORE carrier=0 BMCR=0x1040 BMSR=0x7989 GCFG=0x08072203
```

- `s.send()` 返回 `ENOBUFS(105)`、`sentbytes=0`，TXD=0。
- 结论：即便绕过排队层，驱动层因 carrier=0 仍拒绝发送。**裸写 MDIO 无法在 carrier off 情况下把帧送出**，且用户态无法把 carrier 恢复回来。

## 5. 黄金基线证明与物理侧证据边界

原 N8-3 计划的判定写得过宽："若 PASS，故障收敛到 MDI 模拟侧、磁性器件、网线或对端"。本次核实后修订如下：

1. **6.1.65 是端到端实机正向验证**，不是静态审计：同一块 Panther X2 上 ping 网关 4/4、ping `223.5.5.5` 4/4、DNS 解析成功。ICMP 双向，这一条就走完 TX+RX 全程物理链路。
2. **G0 报告原话**："6.1.65 与 6.1.116 两条黄金基线已证明同一 Panther X2 板载千兆 Ethernet 能工作。"
3. **实时证据**：当前 3E BL-1 link up 1Gbps/Full，且 RX 能收到网关 STP、iPhone mDNS、PC ARP 广播。这证明 PHY 链路协商成功、对端到本机的接收方向可工作；PHY 可独立产生 1000BASE-T link-training 信号，因此 link up 本身不能证明 RK3566 MAC 已经通过 RGMII 向 PHY 交付数据帧，也不能证明本次 TX MDI 数据帧已发出。
4. **证据边界**：黄金证明同一板级硬件在 6.1.65 / 6.1.116 组合下能完成端到端 TX/RX；当前 6.18.63 的 TX 失败仍可能来自软件配置/驱动，也可能表现为当前 MAC→RGMII→PHY 数据输出路径异常。黄金基线降低了板级硬件永久损坏的可能性，但不能把当前 6.18.63 的 RGMII/PHY 输出路径宣告为已排除。

## 6. 运行时 DTB 与黄金基线核对（只读）

| 核对项 | 6.1.65 黄金实测 | 3E BL-1 当前实机（只读） |
| --- | --- | --- |
| tx_delay | `0x30` | `0x30` |
| rx_delay | `0x10` | `0x10` |
| phy-mode | rgmii | rgmii |
| clock_in_out | input | input |
| status | okay | okay |
| 驱动绑定 | rk_gmac-dwmac | `/sys/bus/platform/drivers/rk_gmac-dwmac` |
| `phydev/phy_interface` | — | rgmii |
| cmdline 外置 dtb | 无 | 无（`NO_DTB_IN_CMDLINE`） |

- 全部一致；仓库 G0 报告亦称 6.1.116 与 6.18.63 完整 DTB 字节级相同。DTB delay / phy-mode 这个最可疑单变量可排除。
- 关于 L2-only：这是 3E BL-1 为减少干扰而做的**刻意裁剪**，属于实验设计，不应列入"可能导致 TX 不通的差异点"。它带来的只是测试方法约束（必须用 L2 裸帧而非 ping/DNS），本次已遵守。若裁剪过程本身引入了配置回归，需要单独核实；但已核对的 DTB / 驱动绑定 / PHY 接口均与黄金一致。
- 真正差异点转向：内核版本差异（6.1.x→6.18.63 的 STMMAC / DWMAC4 / RK glue 驱动行为）、PHY 运行态寄存器配置（EEE / PHYCR2）、"配置相同但行为不同"的驱动层回归。

## 7. 方法学结论

1. **裸写 MDIO 做 PHY PCS loopback 在 3E BL-1 上不成立**：它绕过 phylib 状态机，内核检测到 link down 就 `netif_carrier_off` 并延迟清 TE/RE，用户态无法恢复 carrier；QDISC_BYPASS 也无法绕过驱动层 carrier 检查。
2. **三次测试都不算 N8-3 的有效执行**：测试停在"帧未进 MAC"，既不能判 PASS 也不能判 FAIL。
3. **关键陷阱**：loopback 后 BMSR 显示 LINK=1（`0x798d`）只是 PHY 内部环回假 link，内核 carrier 仍可为 0，不能据此判数据路径通过；同样，本机 outgoing tap 抓到自发帧属 PACKET_OUTGOING，不能当 RX 证据。
4. **闭环路径**：必须回到原设计草案路线——经 `phy_loopback()` 的窄诊断模块，由 phylib 管理锁与 link 状态通知。这需要 GitHub Actions 用交叉工具链构建新镜像（本机无工具链、WSL 被拒、板子无内核头），并改变 BL-1 运行身份，必须重新做身份闭环（新 run / artifact / manifest / 哈希），不能沿用 3E 身份。

## 8. 板卡恢复状态（重要）

- 三次写入后均已完全恢复到基线，最终只读确认：

| 项 | 恢复值 |
| --- | --- |
| BMCR (PHY_REG_00) | `0x1040` |
| BMSR (PHY_REG_01) | `0x79ad` |
| carrier | 1 |
| operstate | up |
| GMAC_CONFIG | `0x08072203`（TE=1，RE=1） |
| 内核日志 | `Link is Up - 1Gbps/Full - flow control rx/tx` |

- 全程只写 PHY BMCR 与 GMAC_CONFIG；未碰 eMMC、配置、其它 PHY 寄存器、RGMII delay、EEE、MAC loopback。未构建、未部署、未写卡，BL-1 运行身份未改变。

## 9. 当前结论与下一步建议

**当前结论**：端到端 TX 不通的实机结论不变——对端没有报告收到目标帧（状态图红色 L 失败），但不能据此断言信号未到达对端 PHY。黄金基线证明同板硬件在 6.1.x 组合下可端到端工作；当前 6.18.63 的 MAC→RGMII→PHY 数据输出路径仍未闭环。DTB delay/phy-mode 与黄金一致；N8-3 未形成有效 PCS loopback 测试，不能据此判 PHY 数字路径好坏。

需要强调 3E BL-1 的诊断意义：该版本本就是为在 6.18.Y 上隔离 Panther TX 故障而刻意精简网络组件的专用测试镜像。L2-only 是实验条件，不是不能判断 TX 的理由；但它仍未证明当前 MAC→RGMII→PHY 数据帧输出。结合黄金基线、相同 DTB 关键值和 RX 正常，嫌疑集中于 6.18.63 的 TX 软件路径及其对 MAC/RGMII/PHY 数字接口的配置与状态管理，具体边界仍待软件证据闭环。

**下一步（择一）**：

1. **构建 phylib 窄模块重做 N8-3（推荐）**：按 `N8-3窄诊断入口设计草案.md` 第 3 节实现 `panther-phy-diag`，经 `phy_loopback()` 管理状态，用 debugfs 单文件暴露 `loopback=0/1`，强制恢复路径；通过 GitHub Actions 构建新镜像，重新做身份闭环。这是唯一能闭环 N8-3 的路径。
2. **接受"当前无安全入口"的现状**：把 N8-3 保持为 BLOCKED，转而从内核版本差异（6.1.x→6.18.63）做源码级 A/B 审计，重点看 STMMAC/DWMAC4/RK glue 中 link-up 与 MAC enable 顺序、carrier 管理、以及 PHY 运行态 EEE/PHYCR2 配置差异，寻找"配置相同但行为不同"的回归点。
3. **N8-2 FAIL 路径只读静态复核（仓库状态图 P0）**：不重跑 N8-2，只用已有源码与归档日志追踪 `rx_seen=0` 停在 which 层（LM 位设置/清除、selftest 入口、silent-drop-success 分支、TX queue 状态、RX/NAPI/回调）。

> **本节后续修正（2026-12-04 下午）**：以上"下一步"清单中不得再包含 **MAC 内部 loopback**——该测试即仓库 N8-2，已于 2026-12-03 单次实机执行并 FAIL（`rx_seen=0`、`-ETIMEDOUT`、失败点未定位），状态图 11.2 明令不重跑；且其与当前 BL-1 跨运行不可互证。另已完成帧完整性实机判别；后续 2026-12-06 复核将其结论收窄为：发帧数/帧长与 MAC MMC 计数一致，强烈反对有效广播帧仅 payload 错误，但 NDIS CRC/error 上报未验证，FCS 后线路错误仍未知。详见同日报告 `PANTHER-X2-PROJECT-A-TX-FRAME-INTEGRITY-AND-N8-2-RECHECK-20261204.md`，其中给出修正后的完整下一步清单。

## 10. 附：板上诊断脚本与本地留存

- 板上脚本（均在 `/tmp/`）：`wb_phy_snap.py`（只读 PHY 快照）、`wb_phy_loopback2.py`、`wb_phy_loopback3.py`、`wb_carrier_chk.py`、`wb_qdisc_bypass.py`。
- 本地 UART 输出：`uart_phy_loopback2.txt`、`uart_phy_loopback3.txt`、`uart_carrier_chk.txt`、`uart_qdisc_bypass.txt`、`uart_dtb_check.txt`、`uart_final_check.txt`（留存在操作者本机，未公开提交）。
- 相关文档：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-RTL8211F-PHY-PCS-LOOPBACK-PLAN-20261203.md`（设计与单次验证计划）、本仓库 TX 红橙绿状态图（2026-12-01）。


## 11. 2026-12-06 当前处置：冻结 N8-3 实机重做建议

本节更新 §9 的历史建议，以用户后续明确的项目边界为准。

- N8-3 三次裸写 MDIO 尝试均无效：帧未进入 MAC，既非 PHY PCS loopback PASS 也非 FAIL。该报告不能用来判断有效 PCS 数据路径是否工作。
- §9 中“构建 phylib 窄诊断模块并重做 N8-3”是 2026-12-04 当时的历史建议，**现已不再执行**。用户已决定后续只做软件分析、黄金版本源码差分和已有日志重建；不再安排新的硬件测试、PHY loopback、寄存器写入、物理测量或新测试帧。
- 最终恢复状态以 §8 的 BMCR=0x1040、BMSR=0x79ad、carrier=1、operstate=up、GMAC_CONFIG=0x08072203 为准。
- 后续主线转至 N8-7：复用 6.18.63 脱敏启动日志、6.1.116 黄金日志、N8-5 既有 trace/统计与固定源码版本差分；不重复 N8-2/N8-3/N8-5。


## 12. 2026-12-06 物理侧证据范围补充

本报告早期“物理侧已被独立排除”的表述需按以下边界理解：
- 6.1.65 / 6.1.116 黄金基线证明同一块 Panther X2 板级硬件在黄金软件组合下能完成端到端网络通信，支持“硬件具备正常工作能力”。
- 当前 6.18.63 的 1Gbps/Full link-up 与 RX 正常，证明 PHY 链路协商和对端→本机 RX 方向工作；PHY 可自行发出 link-training 信号，不能由 link-up 推断 MAC→RGMII TX 帧数据已到达 PHY。
- 因而不能把当前 6.18.63 运行中的 RGMII TX 数据路径或 PHY TX frame path 标为已排除。N8-3 又没有形成有效 PCS 数据路径测试，故这两项仍未知。
