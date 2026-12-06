# G6-B：运行数据流 + 环回分界 + 探针收敛方案（2026-12-01）

- 状态：策略确认；第一轮 6.18/6.12 源码交叉核验完成；尚未构建环回补丁、未触碰实机
- 固定目标：Linux 6.18.63+，Panther X2 RK3566，G6-B RAM-only，唯一测试介质 SU08G
- 分支：`project-g6-b-tx-diagnostics`；PR #10
- 核心原则：先用运行时数据流确定普通 TX 路径的最早缺失点；用定点环回划分 MAC/DMA 与 RGMII/PHY 边界；再用少量探针收敛，不以单一工具结果替代端到端证据。

## 1. 诊断方法正式调整

采用三条互相校验的证据线，而不是单独依赖 ftrace/kprobe：

1. **普通 TX 数据流（主线）**：ABCD 单帧 → net tracepoints → STMMAC → DMA map/descriptor/OWN/tail → completion/reclaim → iMac pcap。
2. **内部环回（分界线）**：MAC loopback、PHY loopback 分别验证内部数据路径覆盖范围；它们是定位边界的辅助实验，不代替正常 ndo_start_xmit 数据流和外部线侧验收。
3. **探针（收敛线）**：先静态 tracepoints，再只在最早异常边界附近启用 kprobe/kretprobe；不一开始启用全量函数追踪。

每个边界同步记录：
- 数据流证据：同一 skb/descriptor/帧的实际执行情况；
- 该层运行条件：queue/ring、DMA channel、MAC enable、IRQ/NAPI、PHY link 等；
- 对应配置/硬件条件：只复核能解释当前边界的必要项，复用已完成黄金基线和 G0–G5 证据。

## 2. 6.12 Rockchip 环回工具与 6.18 上游源码交叉核验

### 2.1 现有 Rockchip 工具的覆盖范围

对照源码：`unifreq/linux-6.12.y-rockchip` 的 `drivers/net/ethernet/stmicro/stmmac/dwmac-rk-tool.c`（blob `1e3f00127053d20531eeb20a614be6d6ce822c50`）。

- `mac_lb`：设置 GMAC `GMAC_CONTROL_LM`，执行独立 DMA TX/RX 测试；不经过 RGMII 和 RTL8211F 数据接口。
- `phy_lb`：设置 PHY `BMCR_LOOPBACK`，并强制 MAC/PHY 速率；测试帧从 MAC TX 经 RGMII 到 PHY，再经 PHY 内部回环和 RGMII RX 返回 MAC RX。不能验证 PHY MDI 线侧发射器、磁性器件、网线、交换机或 iMac。
- `phy_lb_scan`：反复写 Rockchip GRF RGMII delayline；属于批量硬件调参，不进入首轮方案。

### 2.2 关键限制：环回工具绕过正常 TX 主路径

`dwmac_rk_xmit()` 不调用正常 `ndo_start_xmit/stmmac_xmit()` 路径，而是自行：
1. 分配并使用工具私有 TX descriptor；
2. 直接调用 `dma_map_single(..., DMA_TO_DEVICE)`；
3. 设置 descriptor 地址并通过 `stmmac_prepare_tx_desc()` 准备 OWN；
4. 调用 `stmmac_enable_dma_transmission(..., 0)`；
5. 更新 TX tail pointer；
6. 独立轮询 DMA 状态，并检查工具私有 RX descriptor。

因此，环回 PASS 能证明其专用测试路径上的 DMA/MAC（以及 PHY loopback 时的 RGMII/PHY 内部回环）具备一定收发能力；**不能证明普通 AF_PACKET → net core → stmmac_xmit 路径正确**。环回 FAIL 也需结合其独立 ring、初始化和校验逻辑解释，不能直接等同于普通 TX 根因。

6.12 工具的 `dwmac_rk_rx_validate()` 主要检查接收帧长度（扣除 FCS 后与预期长度相等），不是完整 payload 逐字节比对。若移植到 G6-B，必须补充完整 payload/marker 校验，不能沿用弱校验作为 PASS 标准。

### 2.3 6.18.63 上游源码现状

固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`。

已核对：
- `drivers/net/ethernet/stmicro/stmmac/Makefile`（blob `96e8056fcc4c249312190e432020645973d4bf4d`）只编入 `dwmac-rk.o`，没有 `dwmac-rk-tool.o`。
- `drivers/net/ethernet/stmicro/stmmac/Kconfig`（blob `1b0045ad19a576049e44132d6f4496a3cb5ce8ae`）没有 `CONFIG_DWMAC_ROCKCHIP_TOOL`。
- 上游包含通用 `CONFIG_STMMAC_SELFTESTS`（默认 n），但其 `ethtool` offline self-test runner 会遍历整组测试，而不只是 MAC Loopback；测试项还包含 MMC、EEE、过滤器、流控、VLAN、Jumbo Frame、队列/调度等。

**结论：**当前 G6-B 6.18 内核不能假定存在 Rockchip `mac_lb/phy_lb` sysfs 工具。不能直接运行 `ethtool -t` 来代替单项 MAC loopback。下一步必须先完成 6.12 工具到 6.18 的 API/结构兼容审计，再决定移植最小子集还是实现更小的诊断入口。

## 2.4 更适合验证正常 TX 路径的 6.18 STMMAC MAC loopback 单项实现

在同一固定 6.18.63 源码的 `stmmac_selftests.c` 中，`stmmac_test_mac_loopback()` 调用 `__stmmac_test_loopback()`，后者通过 `dev_direct_xmit(skb, attr->queue_mapping)` 提交测试 skb，并注册 packet_type 接收回调验证返回帧。该路径会进入 netdev 的正常发送回调（目标为 STMMAC `ndo_start_xmit/stmmac_xmit`），与 Rockchip `dwmac_rk_xmit()` 自建 descriptor 路径不同。

该测试使用 IPv4/UDP + STMMAC magic/id 做接收关联和校验；不是 ABCD EtherType 0x88b5，但它能提供一个更有价值的内部边界实验：**在 MAC 内部 loopback 打开时，验证正常 netdev/STMMAC TX → DMA/MAC → MAC 内部回环 → RX 的路径**。

限制和实施要求：
- 不能直接执行 `ethtool -t`：`stmmac_selftest_run()` 会遍历整个 `stmmac_selftests[]` 列表，并在测试期间打开/关闭 MAC loopback；这会额外运行 MMC、EEE、过滤器、流控、VLAN、Jumbo、RSS、队列/调度等测试。
- `CONFIG_STMMAC_SELFTESTS` 在 Kconfig 默认 n；当前 G6-B 不能假设该功能已经编译启用。
- 下一版专用诊断内核可考虑仅为这一单项测试提供显式入口，复用 `stmmac_test_mac_loopback()`，但不得暴露整套测试的触发路径。入口需先完成并发/队列 drain、carrier/运行状态前置检查、超时、loopback 位恢复和失败清理审计。
- 该测试 PASS 证明普通 netdev TX 路径在 MAC 内部回环条件下能到达 MAC RX；不证明 RGMII、PHY MDI、网线、交换机或 iMac 线侧接收。
- 该测试 FAIL 仍需保留返回帧校验、DMA 状态和错误日志；不能单独区分正常 TX 软件路径、DMA、MAC 内部 loopback 配置或 RX 路径。

**更新后的 MAC 环回优先方案：**优先评估从 6.18 上游 STMMAC 单项测试提取最小入口；不要首先移植旧 Rockchip `mac_lb`（其自建 TX ring 会绕过正常 `stmmac_xmit`）。PHY loopback 再单独评估是否移植 Rockchip 工具或实现 BMCR loopback + 正常 netdev TX 的更小路径。


## 2.5 本轮深入兼容性审计：两种 MAC 环回路径的风险差异

固定 6.18 源码进一步核对结果：

- `stmmac_test_mac_loopback()`（`stmmac_selftests.c`，函数位于约 402 行）构造带 STMMAC magic/id 的 IPv4/UDP skb；注册本设备的 `packet_type` 回调；调用 `dev_direct_xmit(skb, queue_mapping)`；等待回环帧返回后检查 MAC 地址、UDP 协议/端口、magic 和 id。
- `dev_direct_xmit()` 会走设备的直接发送路径，不经过普通 qdisc 排队，但仍调用设备 `ndo_start_xmit`；因此其价值是验证 STMMAC 正常驱动 TX callback，而不是复制 Rockchip 私有 descriptor ring。
- 该验证器不逐字节比较整个 UDP payload；主要以 STMMAC magic/id 和头字段作为回环身份/完整性标记。未来若需要更强验证，可在独立诊断测试中扩展 payload pattern/hash，不应误称现有测试已逐字节校验。
- `stmmac_selftest_run()` 在所有测试前等待队列排空 200ms、打开 MAC loopback，之后遍历完整测试数组，最后关闭 loopback。数组第一项是 MAC Loopback，但公开 runner 并无单项选择参数。
- `stmmac_set_mac_loopback()` 通过 MAC ops 的 `set_mac_loopback` callback 操作硬件；DWMAC4 实现读取 GMAC_CONFIG、设置/清除 LM 位。调用包装会返回 callback 是否存在的状态，但实际 callback 本身是 void。 固定 6.18 源码的 `dwmac4_core.c` 中，DWMAC4/5 MAC ops 确实挂接了 `dwmac4_set_mac_loopback`；该函数只读改写 `GMAC_CONFIG_LM`（bit 12）。G6-B 实机启动日志报告 DWMAC4/5，因此硬件实现方向吻合；但当前运行实例的 callback 指针/配置仍需在专用内核中确认。
- 当前 G6-B 的运行配置尚未实测确认 `CONFIG_STMMAC_SELFTESTS`；即使启用，也不应通过标准 offline runner 触发全套测试。

### 单项入口的设计约束

提取/复用单项函数时，必须保留以下安全语义：
1. 先检查设备已注册、运行、carrier 和 MAC ops callback 存在；拒绝并发/重复运行。
2. 取得适当的 RTNL/驱动同步保护，确认 TX 队列已停止新业务并排空；不得让家庭网络正常流量在 MAC loopback 状态下被吞掉。
3. 仅执行 `stmmac_test_mac_loopback()` 一项；超时后仍必须注销 packet_type、释放 skb/tpriv。
4. 以单一清理出口保证 loopback bit 无论 PASS/FAIL/超时都恢复为关闭；保留原始 link speed/PHY 状态，不主动 reset PHY、DMA 或 GMAC。
5. 记录测试前后 netdev/queue/link 状态和 MAC/DMA 错误计数；测试不修改 RGMII delayline。
6. 诊断入口默认关闭，只能通过明确的一次性命令触发；启动过程、`/init` 和普通网络服务绝不自动执行。

**当前最优选择：**在专用诊断内核中增加一个受控、一次性的 STMMAC 单项 MAC-loopback 入口；优先复用上游测试构造与接收验证逻辑。此实现比移植旧 Rockchip 私有 ring 更贴近真实 TX 路径，也避免旧工具的整机重初始化副作用。

### 旧 Rockchip 工具为何不应整体移植

6.12 工具 `dwmac_rk_loopback_run()` 的流程不是轻量测试：当接口原本 UP 时，它会调用 `ndo_stop`；可选 assert/deassert `stmmac_rst`；通过 MDIO 对 PHY 执行 reset；设置 loopback/强制速率；调用私有 DMA ring 初始化（其中包含 DMA reset、DMA/AXI/channel 初始化）；独立启动 TX/RX；结束后释放 ring、关闭 loopback 并重新 `ndo_open`。这会同时改变太多状态，且与正在运行的 6.18 stmmac ring 生命周期交错，存在较大风险。

此外，旧工具的 PHY loopback helper 会直接读改写 BMCR，关闭 autoneg、设置 full duplex/速率/loopback，再由清理逻辑重新打开 autoneg；它没有完整保存并恢复 BMCR 原始值。**不能直接照搬其 PHY 状态恢复逻辑。**若以后需要 PHY loopback，应单独设计保存/恢复寄存器状态、确认 RTL8211F 支持行为、同步 phylink 状态的最小测试；不将旧工具 `dwmac_rk_loopback_run()` 当作安全封装。

## 3. 历史实机结果：复用，不重跑

仓库 2026-11-16/17 记录已包含：
- 1000 Mbps `phy_lb`：FAIL；
- `phy_lb_scan` RX delayline 0x00–0x7f 未找到可用窗口，报告 `Can't find suitable delayline`；
- 曾临时测试 TX/RX delayline 0x7f/0x7f，随后恢复为设备树配置 TX 0x30 / RX 0x10；
- 当时 `mac_lb` 的明确 PASS/FAIL 结果在当前已检索记录中未找到，状态应标为 **NOT VERIFIED**，不能猜测。

这些结果来自旧测试环境/旧工具版本，不能无条件外推为 6.18.63 的当前运行结果；但也不应重复相同的 1000 Mbps PHY loopback 和 delayline 全扫描。若未来需要复核，只能在明确说明版本差异和新问题假设后，提出新的单项测试。

永久排除：
- 不运行 `phy_lb_scan`；
- 不读取 dummy-syscon 的 debugfs registers；
- 不使用 devmem 或原始 MMIO 读写；
- 不因环回失败就先改 delayline、PHY reset、MAC/DMA 寄存器或驱动配置。

## 4. 结果解释矩阵

| 普通 TX 数据流 | MAC loopback | PHY loopback | 外部 iMac pcap | 优先调查边界 |
|---|---|---|---|---|
| 在 net/core 或 xmit 前缺失 | 任意 | 任意 | 无帧 | 普通软件提交/队列/接口路径；环回结果不能替代 |
| 进入正常 xmit，但 DMA map/descriptor/doorbell 有异常 | PASS 或 FAIL | PASS 或 FAIL | 无帧 | 正常 STMMAC TX 实现与环回专用路径差异 |
| 正常 TX 数据流走到 completion，外部无帧 | PASS | PASS | 无帧 | 物理 MAC TX 输出、PHY MDI、磁性器件、线缆/交换网络；completion 仍非物理证明 |
| 正常 TX 数据流异常 | PASS | PASS | 无帧 | 优先查正常 `stmmac_xmit`/队列/descriptor 路径；环回私有 ring 已通过不代表普通 ring 正常 |
| 正常 TX 数据流走到 MAC/DMA，但 MAC loopback FAIL | FAIL | 未测 | 无帧 | MAC/DMA 内部路径或环回工具本身；先区分工具初始化/校验与硬件路径 |
| MAC loopback PASS，PHY loopback FAIL | 任意 | FAIL | 无帧 | MAC↔RGMII↔PHY 内部路径、PHY loopback 配置/状态；不直接扫描 delayline |
| PHY loopback PASS | PASS/未测 | PASS | 无帧 | PHY 内部回环之前的链路被覆盖；MDI 线侧和外部网络仍未验证 |

任何单项 PASS/FAIL 都要保留原始日志、运行版本、速率、环回类型和校验规则。环回与普通 TX 必须分开记录，不能把它们拼成同一条帧的端到端证据。

## 5. 下一步执行顺序

### P0 — 先完成准备，不触碰实机
1. 完成 `dwmac-rk-tool.c` 中 loopback 依赖函数与 6.18.63 `stmmac_priv`、DMA ops、descriptor ops、reset/PHY API 的逐项兼容审计。
2. 评估移植最小 `mac_lb` 和 `phy_lb` 所需补丁范围；剔除 delayline scan、sysfs 可写缓存接口、非必要测试功能。
3. 强化 RX 校验为完整帧内容/长度/marker 校验；记录 TX descriptor status、RX descriptor status、DMA IRQ 状态及超时原因。
4. 设计显式的单项命令入口，默认不执行；不得暴露一条命令触发整组 self-tests。
5. 环回诊断内核与现有 G6-B trace 方案保持独立补丁/配置开关，便于归因和回退。

### P1 — 先运行时数据流
1. 使用已准备的 G6-B trace controller，在获准后只读检查 tracefs 事件格式和 buffer stats。
2. 在不发送帧时验证最小 tracepoint/kprobe 注册、读取、注销。
3. iMac pcap 准备好后，单独确认一次 ABCD 单帧测试；先只启用静态 net/DMA/skb events，记录正常 ndo_start_xmit 路径。
4. 只有最早缺失边界明确后，才在该边界增加一个或两个探针；不重复已完成的 descriptor/OWN/barrier/queue/channel 静态审计。

### P2 — 用环回缩小硬件边界
1. 先根据 P0 的兼容审计确认工具安全性和恢复路径。
2. 优先单项 MAC loopback（仅在用户当次批准接口中断/GMAC reset 后执行）。
3. PHY loopback 作为第二个单项实验；历史 1000 Mbps FAIL 作为先验，只有能回答新的 6.18 假设才重测。
4. `phy_lb_scan` 永久不进入常规诊断序列。

### P3 — 结合结果收敛
- 先看同一普通 TX 帧的 trace，环回结果用于判断内部硬件通路覆盖到哪里。
- 仅当 trace 证据指向特定函数/descriptor/status/doorbell，才增加相应 kprobe。
- 若软件 trace 到 completion、MAC/PHY loopback 也 PASS，但 iMac 无帧，则软件侧不再无差别扩展；下一步转向安全的外部物理观测（交换机镜像口/第二接收端/必要时 TXC/TXD 测量），不以 MMIO 危险读写补证。

## 6. 当前状态与授权边界

- 已完成：6.12 工具关键 TX/RX 路径核对；6.18 上游 Makefile/Kconfig/selftest 入口核对；历史环回结果检索；混合诊断策略设计。
- 未完成：6.12→6.18 loopback API 兼容矩阵；移植补丁；专用诊断内核构建；任何新的环回实机测试。
- 未执行：tracefs 挂载、探针注册、接口 down/up、PHY/MAC reset、寄存器访问、环回、数据帧发送、存储写入。
- 所有需要改变接口/GMAC/PHY 运行状态的环回动作，仍需提交具体操作步骤、影响范围和恢复方案并取得当次授权。用户对诊断方向的支持不等同于已批准某一次实机 reset/loopback 执行。
- 继续仅使用 SU08G；SN64G/eMMC 不动。Project B 关闭归档，不重做旧调查。

## 7. 关联资料

- [G6-B 实施节点计划](../IMPLEMENTATION-PLAN.md)
- [N2 同帧 TX trace 设计初审](./2026-12-01-N2-trace-design-preliminary.md)
- [N2 trace controller 实现审计](./2026-12-01-trace-controller-implementation.md)
- [旧 Rockchip 环回工具物理边界审计](../../../reports/2026-11/PANTHER-X2-ETHERNET-TX-PHYSICAL-BOUNDARY-AND-SOURCE-AUDIT-2026-11-17.md)
