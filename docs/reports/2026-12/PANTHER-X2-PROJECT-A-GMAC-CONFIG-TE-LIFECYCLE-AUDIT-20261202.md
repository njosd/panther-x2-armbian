# Panther X2 Project A：DWMAC4 GMAC_CONFIG.TE 写入点与生命周期审计（2026-12-02）

- 日期：2026-12-02
- 范围：主机侧只读源码审查；固定 Linux 6.18.63 与黄金基线 6.1.65、6.1.116
- 固定源码：
  - 6.18.63：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
  - 6.1.65：`unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`
  - 6.1.116：`unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`
- 设备操作：未连接 Panther X2；未执行命令、寄存器读取、构建、写卡、重启或配置修改
- 结论：**未发现 6.18.63 独有的 TE 清零/覆盖路径；已审查的 TE 生命周期与两条黄金基线一致。无补丁依据。**

## 1. 结论摘要

1. DWMAC4 `GMAC_CONFIG` 的直接读写集中在 `dwmac4_core.c` 与 `dwmac4_lib.c`；另有 STMMAC 公共 link-up 路径通过别名 `MAC_CTRL_REG`（偏移 0）更新 speed/duplex 字段。
2. 三个固定版本中，TX DMA channel start 都会对 `GMAC_CONFIG` 做 read-modify-write 并置位 `GMAC_CONFIG_TE`；TX DMA stop 只清 `DMA_CONTROL_ST`，不清 TE。此行为并非 6.18 新增。
3. 三个版本的 DWMAC4 4.00+（`dwmac410_ops`）MAC enable/disable 都是 read-modify-write：enable 置 RE|TE，disable 清 RE|TE。另有硬件版本低于 4.00 时的 `dwmac4_ops` fallback，使用公共 `stmmac_set_mac()`；实际 Panther 选择哪个 callback 需有 MAC HW version ID 证据。N7 归档未记录该 ID，因此不把 callback 分支选择写成已验证事实。两条分支映射在三个源码版本中一致。
4. `dwmac4_core.c` 的 IPC、PMT、loopback、SARC 等配置写入均先读 `GMAC_CONFIG` 再修改各自字段，保留 TE；没有发现整寄存器常量覆盖 TE 的新路径。
5. 6.18.63 与黄金基线存在一处初始化组织差异：6.1.65/6.1.116 的 `dwmac4_core_init()` 在 `hw->ps` 非零时尝试设置 TE 并处理初始 speed 字段；6.18.63 的 `dwmac4_core_init()` 只写 `GMAC_CORE_INIT`。但 6.18 的正常 open/link-up 仍经 MAC enable 与 TX DMA start 设置 TE；未发现该差异导致 TE 被持续清零的证据。
6. 未发现 Rockchip `dwmac-rk.c` 直接访问 STMMAC MAC 寄存器 `GMAC_CONFIG`；其适配写入目标是 GRF/clock GRF/syscon，不能与 MAC 基址寄存器混为一谈。
7. 本轮不支持提交 TE 修复补丁。TE 运行时值仍未读回；即使源码调用链设置 TE，也不能据此证明当前设备运行时 TE=1，更不能证明 RGMII/PHY 物理发送。

## 2. 关键寄存器与公共调用路径

固定 DWMAC4 定义：

- `GMAC_CONFIG = 0x00000000`
- `GMAC_CONFIG_TE = BIT(1)`
- `GMAC_CONFIG_RE = BIT(0)`
- `GMAC_CORE_INIT` 不包含 TE/RE。

`stmmac_mac_set(priv, ...)` 是 `hwif.h` 中的 callback wrapper，最终调用当前 MAC hwif 选定的 `.set_mac`。DWMAC4 hwif 按硬件 version ID 选择 `dwmac4_ops` 或 `dwmac410_ops`；6.18.63 与黄金基线的映射结构一致。DWMAC4 4.00+ 路径使用 `stmmac_dwmac4_set_mac()`；较早 fallback 项使用公共 `stmmac_set_mac()`，后者读取 `MAC_CTRL_REG` 并使用公共 `MAC_ENABLE_TX/RX` 掩码。实际 Panther 当前选中的 hwif 项需要 MAC HW version ID 运行时证据；N7 归档未包含该 ID，本轮不从“DWMAC4”泛称推断具体 revision。三版本 hwif 的分支映射相同。

## 3. TE 的直接写入与清零点

### 3.1 TX DMA start：设置 TE

6.18.63：`dwmac4_lib.c:45-57`

- 先设置对应 TX channel 的 `DMA_CONTROL_ST`；
- 再读取 `GMAC_CONFIG`；
- `value |= GMAC_CONFIG_TE`；
- 写回 `GMAC_CONFIG`。

6.1.65 与 6.1.116：`dwmac4_lib.c:38-48`，语义相同；旧版函数签名未携带 `priv`，但寄存器操作一致。

### 3.2 TX DMA stop：不清 TE

三版本的 `dwmac4_dma_stop_tx()` 都只对 TX channel control 清除 `DMA_CONTROL_ST`，不写 `GMAC_CONFIG`，也不主动清 TE。不能把“停止 DMA channel”解释为“清除 MAC transmitter enable”。

### 3.3 MAC enable/disable：DWMAC4 4.00+ 分支的 TE 清零语义

三版本 `dwmac410_ops` 对应的 `stmmac_dwmac4_set_mac()` 均：

- 读取 `GMAC_CONFIG`；
- enable 时置 `GMAC_CONFIG_RE | GMAC_CONFIG_TE`；
- disable 时清 `GMAC_CONFIG_TE | GMAC_CONFIG_RE`；
- 仅在值变化时写回。

因此在 DWMAC4 4.00+ 分支，disable 会清 TE，但它是明确的 MAC 关闭动作，不是隐式的 speed/clock 更新副作用。该逻辑在 6.18.63 与两个黄金版本一致。

较早 `dwmac4_ops` fallback 使用 `stmmac_set_mac()`，其公共掩码定义位于 `common.h`，并非这里的 `GMAC_CONFIG_TE/RE` 专用 helper。当前 N7 归档未提供 Panther MAC HW version ID，故 callback 选择仍属未确认项；这不是 6.18 与黄金版本之间的差异。无论 callback 分支如何，三个版本的 `dwmac4_dma_start_tx()` 都会独立 RMW 设置 TE。

### 3.4 其他 DWMAC4 配置写入：read-modify-write 保留 TE

已核对的 `dwmac4_core.c` 路径：

| 函数/用途 | 写入行为 | 对 TE 的影响 |
|---|---|---|
| `dwmac4_core_init()` | 读取现值，OR `GMAC_CORE_INIT` 后写回 | 不主动清 TE |
| `dwmac4_rx_ipc_enable()` | 只设置/清除 IPC bit | 保留 TE |
| `dwmac4_pmt()` | WOL 时只设置 RE bit | 保留 TE |
| `dwmac4_set_mac_loopback()` | 只修改 LM bit | 保留 TE |
| `dwmac4_sarc_configure()` | 只替换 SARC 字段 | 保留 TE |

6.1.65/6.1.116 还包含 ARP enable 配置路径，同样对现值 read-modify-write，只修改 ARPEN；6.18.63 对应 core 文件未保留该路径。该差异不涉及 TE，不构成 TE 清零路径。

### 3.5 公共 link-up speed/duplex 写入

`stmmac_mac_link_up()` 在 `stmmac_main.c` 中读取偏移 `MAC_CTRL_REG`（`common.h` 定义为 `0x00000000`），只清除并重设 `priv->hw->link.speed_mask` 对应的 speed 字段，再按 duplex 设置 duplex bit，最后写回。DWMAC4 的 speed mask 对应 FES/PS，不包含 TE bit1；该 read-modify-write 保留 TE。

三版本的 link-up 顺序均为：speed/duplex 与 flow-control 配置 → TX clock callback（若存在）→ `stmmac_mac_set(..., true)`。6.18 的 `set_clk_tx_rate` 错误处理差异已在 2026-12-01 N7 MAC→PHY 边界审计中核对；本轮没有发现它与 GMAC_CONFIG TE 写入发生新的覆盖交集，不重复重审时钟路径。

## 4. 初始化差异：6.1 与 6.18

6.1.65/6.1.116 的 `dwmac4_core_init()` 在 `hw->ps` 非零时包含 TE 与初始 speed 字段处理；6.18.63 的对应函数仅执行：

```c
value = readl(ioaddr + GMAC_CONFIG);
writel(value | GMAC_CORE_INIT, ioaddr + GMAC_CONFIG);
```

6.18 的 TX DMA start 仍与黄金版本一样置 TE；MAC enable callback 仍会置 RE|TE；link-up 仍在 speed/clock 配置后执行 MAC enable。因此静态源码证据显示的是初始化职责/时序组织变化，不是一个已证实的“6.18 把 TE 清零且不再恢复”的缺陷。没有证据支持针对该差异打补丁。

## 5. 生命周期顺序与错误路径

在常规 open 路径中，STMMAC 完成 MAC core/MTL 初始化后会调用 MAC enable；随后配置 DMA operation mode 并启动 RX/TX DMA channel。TX DMA start 再次以 RMW 方式置 TE。link-up 回调同样会在 speed/clock 设置后调用 MAC enable。

link-down、open 错误回滚、XDP release、suspend（无 WOL）及 resume 错误回滚等路径会调用 MAC disable；在 DWMAC4 4.00+ callback 分支中，这些调用清除 TE，是设计上的关闭动作。实际 Panther callback 分支尚未由现有归档中的 HW version ID 确认。随后若重新启动 TX DMA，DMA start 路径会重新置 TE。三版本的核心行为与分支映射一致。

本轮只核对上述 DWMAC4/STMMAC 源码路径；不将静态调用链当作 Panther 当前运行时寄存器值，也不把源码调用顺序当作总线写入完成/物理发送证据。

## 6. Rockchip glue 边界

6.18.63 `dwmac-rk.c` 中 Rockchip glue 的 RGMII、clock、GRF 配置通过 `regmap_write()` 写 Rockchip GRF/clock GRF 寄存器；`rk_set_clk_tx_rate()` 也是配置 GRF clock selector/divider。该文件未出现 `GMAC_CONFIG` 符号或对 STMMAC MAC register base 的直接写入。6.1.65/6.1.116 对应 glue 路径同样不直接写 `GMAC_CONFIG`。

这只排除了已审查 Rockchip glue 文件中的直接 MAC_CONFIG 写入，不意味着 GRF 时钟/IO mux/外部 PHY 物理路径已验证。

## 7. 结论与状态更新

- **源码静态结论：** 未发现 6.18.63 独有的 TE 清零或整寄存器覆盖路径。
- **黄金基线结论：** TX DMA start 置 TE、DWMAC4 4.00+ MAC disable 清 TE、其他配置 RMW 保留 TE 的关键语义与分支映射一致；实际 Panther `.set_mac` callback 分支尚缺 HW version ID 证据。
- **6.18 差异：** core-init 对 `hw->ps` 的初始 TE/speed 处理被移除/重组；后续 MAC enable 与 TX DMA start 仍会置 TE，未形成已证实的持续 TE-off 缺陷。
- **补丁决定：** 不提交补丁；当前源码证据不足以支持修复。
- **运行时状态：** TE 仍未在 Panther 实机安全读回，保持橙色未验证。
- **物理状态：** MAC→RGMII TXC/TXD/TX_CTL、RTL8211F PHY、MDI 与对端接收仍未闭合；N7 的 descriptor completion/reclaim 不升级为物理 TX PASS。

### 下一步

不再围绕 TE 做无新证据的源码循环，也不重复 N7、descriptor、DMA、tail-pointer 或 Project B 已完成的测试。下一项转为**RGMII TXC/TXD/TX_CTL 直接观测方案的主机侧/板级可行性评估**：先核实 Panther X2 已有引脚/测试点资料、可用测量设备与安全接入方式，评估是否能在不改系统配置、不安装软件的条件下获得区分度足够的物理证据。此阶段只做方案设计与资料审查；任何探测点接线、示波器/逻辑分析仪连接、实机命令或新构建均须另行明确授权。若缺少板级测试点/测量条件资料，先标记证据缺口，不臆造引脚或测试点。

## 8. 固定源码链接

### Linux 6.18.63
- [dwmac4_core.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [dwmac4_lib.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4_lib.c)
- [stmmac_main.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/stmmac_main.c)
- [dwmac-rk.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c)
- [hwif.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/hwif.c)
- [common.h](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/common.h)

### 黄金基线
- [6.1.65 dwmac4_core.c](https://github.com/unifreq/linux-6.1.y/blob/4428b96f34a16e9a0beeed1dcb0ae3d4326145fc/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [6.1.65 dwmac4_lib.c](https://github.com/unifreq/linux-6.1.y/blob/4428b96f34a16e9a0beeed1dcb0ae3d4326145fc/drivers/net/ethernet/stmicro/stmmac/dwmac4_lib.c)
- [6.1.116 dwmac4_core.c](https://github.com/unifreq/linux-6.1.y/blob/5eb841b59d6ead6e264163785a634e78f0253c8e/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [6.1.116 dwmac4_lib.c](https://github.com/unifreq/linux-6.1.y/blob/5eb841b59d6ead6e264163785a634e78f0253c8e/drivers/net/ethernet/stmicro/stmmac/dwmac4_lib.c)


## 9. 补充：GMAC_CONFIG 并发 RMW writer 盘点（2026-12-02）

本节补充原报告的并发访问维度。原报告重点审查 TE 的顺序生命周期和版本差异；它不应被解读为已经证明所有运行期 read-modify-write 都具备互斥保护。

固定 commit `aee4e352a15d636cbc484f56819c6e59474dfd9` 的直接写入点按寄存器地址核对如下：

- `dwmac4_core.c`：`dwmac4_core_init()`（只 OR `GMAC_CORE_INIT`）、`dwmac4_rx_ipc_enable()`、`dwmac4_pmt()`、`dwmac4_set_mac_loopback()`、`dwmac4_sarc_configure()`。
- `dwmac4_lib.c`：`dwmac4_dma_start_tx()`、`dwmac4_dma_start_rx()`、`stmmac_dwmac4_set_mac()`。
- `dwmac_lib.c`：公共 `stmmac_set_mac()` 通过别名 `MAC_CTRL_REG`（偏移 0）更新 MAC_ENABLE_RX/TX；`dwmac4_ops` 的较早硬件 fallback 使用该 callback。
- `stmmac_main.c`：`stmmac_mac_link_up()` 通过别名 `MAC_CTRL_REG`（偏移同为 0）更新 speed/duplex。
- `dwmac5.c`：`dwmac5_rxp_config()` 暂时清 RE，并在结束时写回保存的整个 `old_val`。但固定 commit 中该 callback 只注册在 `dwmac510_ops`；`dwmac4_ops` 与 `dwmac410_ops` 没有该 `.rxp_config` 项。仓库既有 Panther 6.1.116 实机日志记录 Synopsys ID `0x51`，而固定 6.18.63 源码将其定义为 `DWMAC_CORE_5_10` 并映射到 `dwmac510_ops`；因此 Panther 的硬件分支有强证据指向 `dwmac510_ops`。用户 2026-12-02 提供的当前 6.18.63 实机 dmesg 也记录 `Synopsys ID: 0x51`，因此当前内核运行时 ID 与黄金系统一致。RXP 函数是否实际调用还取决于 `dma_cap.frpsel` / `tc_entries`，故仍不能把潜在并发覆盖写成已发生的 Panther 运行时竞态。

Panther 既有 Synopsys ID `0x51` 强烈指向 `dwmac510_ops`。若 `dma_cap.frpsel` 使 `tc_entries` 被分配，接口 open 时的 `stmmac_hw_setup()` 会调用 `dwmac5_rxp_config()`；TC u32 replace/delete 也会再次调用。若这些调用与其他 GMAC_CONFIG writer 并发，函数末尾恢复整个旧值可能覆盖期间对 TE、LM、SARC、IPC 等位的更新。合理的后续修正方向是：对清 RE 和恢复 RE 的短寄存器操作做统一互斥，恢复时只恢复本函数临时改变的 RE 位，保留寄存器其他位的当前值；不得在整个 RX parser 配置过程持有 IRQ-safe spinlock。当前仍需取得 6.18.63 的 `frpsel` / `tc_entries` 运行证据，不能把潜在覆盖写成已发生故障。

固定 6.18.63 commit 的 `dwmac4_core.c` 不包含 `dwmac4_set_arp_offload()` / ARPEN 写入路径；不得将其他源码版本的该 writer 混入本版本清单。

结论修订：原报告“未发现 TE 清零/整寄存器覆盖路径”只适用于已审查的顺序生命周期与非并发语境。并发 RMW 是否存在丢失更新风险，仍需结合 Panther 实际 MAC HW version、ops 选择、所有 callback 调用上下文及统一锁方案继续审查。当前仍不支持直接提交补丁。


## 10. Panther hwif 分支证据补充（2026-12-02）

既有 Panther 6.1.116 运行日志 `evidence/network/panther-eth-baseline-redacted.txt` 记录 Synopsys ID `0x51`。固定 6.18.63 的 `common.h` 定义 `DWMAC_CORE_5_10=0x51`，`hwif.c` 对 GMAC4 按该 ID 选择 `dwmac510_ops`；RK3568 glue 未覆盖 MAC hwif 操作表。因此 Panther 硬件分支有强证据指向 DWMAC 5.10 / `dwmac510_ops`，不应再描述为完全未知。

`dwmac510_ops` 注册 `.rxp_config=dwmac5_rxp_config`。但函数是否执行仍由 `dma_cap.frpsel` 是否置位决定：`tc_init()` 仅在该能力存在时分配 `tc_entries`，`stmmac_hw_setup()` 在 open 时仅当 `tc_entries` 非空才调用 RXP 配置。当前 6.18.63 实机 dmesg 已证明 Synopsys ID 为 0x51、对应 `dwmac510_ops`；但尚无输出证明 `dma_cap.frpsel` 置位、`tc_entries` 分配或 RXP 配置实际调用。此处将“ops 注册”与“运行时调用”分开记录。


## 10.1 当前运行状态补充（2026-12-02）

当前 6.18.63 实机输出确认：
- Synopsys ID `0x51`，与 6.1.116 黄金记录一致，映射 `DWMAC_CORE_5_10` / `dwmac510_ops`。
- 接口打开后链路最终为 1Gbps/Full、`operstate=up`、`carrier=1`；因此 `dev_direct_xmit()` 的 running/carrier 前置条件已满足。TX queue 是否 stopped/frozen 尚未单独观察。
- 配置输出有 `CONFIG_STMMAC_ETH=y`、`CONFIG_DEBUG_FS=y`，没有 `CONFIG_STMMAC_SELFTESTS`。固定源码 Kconfig 默认不启用该选项，Makefile 仅在启用时编译 `stmmac_selftests.o`；当前内核不能直接运行上游 STMMAC ethtool selftest。
- `dma_cap.frpsel` / `tc_entries` 仍未获得运行时证据，故尚不能确认本次 open 是否调用 `dwmac5_rxp_config()`。


## 7. 2026-12-06 N8-5 实机 TE 观察补充

N8-5 既有 trace 的接口启动路径记录：
`1215.405286 dwmac4_dma_start_tx: N85 P2_START_TE ... gmac_config=08078203 te=1`。
同一启动会话中目标帧 P0 记录为 `2338.758465`，相隔约 1,123 秒。

**可确认：** 在 `dwmac4_dma_start_tx()` 的该次接口/队列启动路径中，GMAC_CONFIG 读值为 `0x08078203`，TE=1。

**不可确认：** 该值不是目标帧发送瞬间的读回；不能证明从接口启动到发送窗口期间 TE 始终保持为 1。§8 随后对既有发送后 GMAC Reg0 dump 作了位级解码，补充确认发送后 TE=1/RE=1；这仍不等于帧内同步状态。不得重复 N8-5 的宽范围 `ethtool -d` dump，也不得为此使用 devmem 或重新发送测试帧。

另外，6.18.63 完整 GMAC probe 日志与 6.1.116 黄金基线日志均未出现 `Enabling HW TC` / `RX Parser`。RXP writer 仍是源码层面的条件性覆盖风险，但目前没有 Panther 6.18.63 实际调用证据；它不应被描述为本次 TE 清零的已证实原因。


## 8. 2026-12-06 既有 N8-5 发送后 GMAC_CONFIG 快照解码

N8-5 §11.3 保存的原始值为 `GMAC Reg0=0x08072203`，报告明确说明它在本次发送后读取。固定 6.18.63 源码 `dwmac4_dump_regs()` 以 `ioaddr+i*4` 顺序 dump；Reg0 对应 GMAC_CONFIG offset 0x0000。位定义为 TE=BIT(1)、RE=BIT(0)，所以发送后快照 TE=1、RE=1；DM=1、PS=0/FES=0、LM=0，与 1000Mbps Full、MAC loopback 关闭一致。

与 N8-5 `dwmac4_dma_start_tx` trace 的 `P2_START_TE=1` 合并后，已实机确认 TX start 和发送后两个观察点 TE 都为 1。**目标帧实际传输中的同步 TE 状态仍未测得**，但“接口 TX 未使能”不再是有证据支持的主因。此处只解码已存在的 dump，不重复执行 `ethtool -d`，不使用 devmem。

该快照仍不包含可供本报告确认的 GMAC_DEBUG TPESTS/MTL TX FIFO 逐帧状态，也不证明 RGMII 引脚输出。
