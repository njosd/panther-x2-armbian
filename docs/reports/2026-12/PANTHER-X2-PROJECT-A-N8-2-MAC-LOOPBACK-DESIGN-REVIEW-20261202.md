# Panther X2 Project A：N8-2 GMAC MAC Loopback 单次测试可行性复核（2026-12-02）

- 日期：2026-12-02
- 目标内核：Linux 6.18.63
- 固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 审查范围：STMMAC/DWMAC4 MAC Loopback、TX direct-xmit 前置条件、RX packet tap、帧长度语义、GMAC_CONFIG 写入点和 debugfs/remove 生命周期
- 设备操作：2026-12-03 在 Panther X2 上启动 N8-2 PREPARE-ONLY 镜像；手动置 eth0 UP；确认 RTL8211F 绑定及 1Gbps/Full carrier；执行一次 `ethtool -t eth0 offline`；未重跑测试，未修改 eMMC
- 状态：**设计复核完成；一次实机 MAC loopback 执行 FAIL（-ETIMEDOUT）；N8-2 测试结束并归档**

## 1. 结论摘要

1. 固定 6.18.63 源码已经有 STMMAC MAC Loopback 离线自测试。它使用 `stmmac_set_mac_loopback()`、`dev_direct_xmit()`、`packet_type` 和 completion；接收验证检查 IP/UDP 测试包的 magic/id，但不是对固定 60-byte Ethernet frame 做完整逐字节比较。
2. 现有 ethtool selftest runner 只接受 `ETH_TEST_FL_OFFLINE`，并要求 `netif_carrier_ok(dev)`；它运行一组自测试，不是单次独立测试。因此它可作为代码复用参考，但不能直接满足“单次、完整帧比较、无 carrier 也能运行”的要求。
3. **`dev_direct_xmit()` 有硬性前置条件：网卡必须 running、carrier 必须为 ON，目标 TX queue 不能 frozen 或 driver-stopped。** carrier OFF 时在进入驱动 TX callback 前就会 drop。若当前“网络不通”同时意味着 carrier OFF，原方案不能发出 Loopback 测试帧；不能把这一情况误报为 MAC Loopback FAIL。
4. `ETH_P_ALL` packet handler 是 RX tap，不是独占接收器。它只持有并释放自己的 skb 引用，原始 skb 仍继续后续接收分发。测试帧不能描述为由 tap “消费并阻断协议栈”。采用实验 EtherType 的目的是让测试帧易于识别；运行时是否有其他 handler 注册同一 EtherType 仍未验证。
5. RX 侧 `eth_type_trans()` 已将 14-byte Ethernet header 从 `skb->data` 对应长度中 pull 掉。对无 VLAN 的 60-byte 测试帧，接收端应按 `skb->mac_len + skb->len == 60` 验证总帧长；完成线性化后，从 `skb_mac_header(skb)` 起比较 60 bytes。不能用 `skb->len == 60`，也不能从 `skb->data` 起比较完整 Ethernet frame。
6. 固定源码中存在多个对同一 `GMAC_CONFIG` 地址的 read-modify-write writer。此前将 Panther 的 `dwmac510_ops` 选择写为完全未知并不准确：仓库归档的 Panther 6.1.116 运行日志记录 `Synopsys ID: 0x51`；6.18.63 源码定义 `DWMAC_CORE_5_10 = 0x51`，且 GMAC4 hwif 查表会选择 `dwmac510_ops`。因此这是 Panther 当前最有证据支持的 MAC ops 分支。用户在 2026-12-02 的 6.18.63 实机 dmesg 也已记录 `User ID: 0x30, Synopsys ID: 0x51`，并报告 `DWMAC4/5`；因此当前内核的硬件版本证据与黄金系统一致，`dwmac510_ops` 分支已得到当前运行时 ID 支持。该 ops 含 `dwmac5_rxp_config()`，但它是否实际执行还取决于 `dma_cap.frpsel` / `tc_entries`。当前 dmesg 片段仅见 `Enabled RFS Flow TC (entries=10)`，未见 `Enabling HW TC` 或 RX Parser 证据；RFS 与 FRP 是不同路径，现有材料不支持 RXP 已执行。
7. 因为 carrier 条件、测试框架选择、寄存器锁覆盖范围和 remove 取消顺序尚未闭合，当前不应开始编写驱动补丁。

## 2. 现有 STMMAC Loopback 自测试

固定源码 `drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c`：

- `stmmac_test_mac_loopback()` 构造测试参数并调用 `__stmmac_test_loopback()`（约 402–425 行）。
- `__stmmac_test_loopback()` 注册 packet handler、构造 skb、调用 `dev_direct_xmit()`、等待 completion，最后 `dev_remove_pack()`（约 350–400 行）。
- 验证函数使用 `skb_unshare()`、`skb_linearize()`、`skb_mac_header()`，核对目的/源 MAC、UDP/TCP 类型、magic 和测试 ID（约 251–305 行）；它没有逐字节比较完整 Ethernet frame。
- `stmmac_selftest_run()` 只接受 OFFLINE 测试，并在执行前要求有效 carrier（约 1913 行及后续）；随后按自测试数组逐项打开/关闭 MAC 或 PHY loopback。

因此，未来实现应优先复用这些已有的 skb 构造、packet handler、completion 和 Loopback callback 经验；但应避免重复实现一整套不必要的测试基础设施。若要保持单次接口，应在“扩展现有 ethtool selftest”与“增加受控单次入口”之间先作设计选择。

## 3. TX 发送前置条件：修正此前规格

固定源码 `net/core/dev.c:5010-5045` 的 `__dev_direct_xmit()`：

- `!netif_running(dev)` 或 `!netif_carrier_ok(dev)` 时直接进入 drop 路径；
- 之后才设置 queue mapping 并取得 TX queue；
- 只有 queue 未 frozen、未 driver-stopped 时才调用 `netdev_start_xmit()`。

因此：

- “普通网络业务不通”不等于“carrier OFF”。只有确认 carrier ON，才可把 `dev_direct_xmit()` 作为候选测试发送接口。
- 不能在发送测试帧之前调用 `netif_tx_disable()` 或停止目标 TX queue，再期望 `dev_direct_xmit()` 正常工作。
- RX DMA、IRQ、NAPI 必须保持工作，否则收不到回环帧。
- 若要求在 carrier OFF 时仍进行 MAC 内部回环，需要驱动内部受控 TX descriptor 路径或其他经过完整审计的机制；这比当前 one-shot 测试设计更侵入，不纳入首轮方案。
- 若 carrier ON、TX queue 可用，仍须确认测试期间的普通流量隔离策略；不能声称当前方案已经暂停所有正常 TX/RX。

## 4. RX packet tap 与完整帧长度

固定源码依据：

- `net/core/dev.c:2517` 的 `deliver_skb()` 在调用 packet handler 前增加 skb 引用计数。
- `net/core/dev.c:6077` 起的接收分发路径先遍历 `ptype_all` taps，再进行协议专用分发。
- `net/ethernet/eth.c:155-200` 的 `eth_type_trans()` 设置 MAC header 并 pull Ethernet header。
- `net/core/dev.c:6108` 调用 `skb_reset_mac_len()`，记录 MAC header 长度。
- 现有 STMMAC `stmmac_sft_filter()` 在需要 `ETH_P_ALL` 时过滤 EtherType、克隆 skb 交给验证函数并释放 tap 自己持有的 skb 引用；`ignore_outgoing=true` 用于忽略本机 TX tap。

建议的接收比较规则：

1. packet handler 绑定目标 net_device，设置 `ignore_outgoing=true`。
2. 先快速检查设备、EtherType `ETH_P_802_EX1`（`0x88B5`）、Magic 和本次 sequence。
3. 对匹配帧使用 `skb_unshare(skb, GFP_ATOMIC)` 和 `skb_linearize()`；回调不得睡眠。
4. 对无 VLAN 测试帧验证 `skb->mac_len == ETH_HLEN` 且 `skb->mac_len + skb->len == 60`，再从 `skb_mac_header(skb)` 比较完整 60 bytes。
5. callback 释放自己持有的 skb 引用；这不会截断原始接收分发。测试 EtherType 应保持专用，且不得宣称 tap 独占接收。
6. timeout 后先 `dev_remove_pack()`，利用其同步语义等待已进入 callback 退出，再冻结最终状态；迟到帧不能将 timeout 改成 PASS。

STMMAC RX 路径会按接收描述符长度处理并在需要时扣除 `ETH_FCS_LEN`（固定源码 stmmac RX 路径约 5793、5989、6086 行）。因此比较范围定义为 60-byte Ethernet frame，不包含 FCS。

## 5. GMAC_CONFIG 写入点复核

固定 commit `aee4e352a15d636cbc484f56819c6e59474dfd9` 中，按寄存器地址（不是宏名）核对：

| 文件/函数 | 写入字段或行为 | 备注 |
|---|---|---|
| `dwmac4_core.c:48-49` `dwmac4_core_init()` | 读取后 OR `GMAC_CORE_INIT` 并写回 | 初始化路径；需确认与运行期无并发 |
| `dwmac4_core.c:335-342` `dwmac4_rx_ipc_enable()` | IPC bit RMW | 运行期 writer |
| `dwmac4_core.c:366-368` `dwmac4_pmt()` | 设置 RE bit | PMT/WOL 路径 |
| `dwmac4_core.c:808-815` `dwmac4_set_mac_loopback()` | LM bit RMW | Loopback writer |
| `dwmac4_core.c:820-824` `dwmac4_sarc_configure()` | SARC 字段 RMW | 运行期 writer |
| `dwmac4_lib.c:54-56` `dwmac4_dma_start_tx()` | 设置 TE bit | DMA TX start |
| `dwmac4_lib.c:81-83` `dwmac4_dma_start_rx()` | 设置 RE bit | DMA RX start |
| `dwmac4_lib.c:218-227` `stmmac_dwmac4_set_mac()` | enable 置 RE|TE；disable 清 RE|TE | 仅对应 hwif 分支 |
| `dwmac_lib.c:267-280` `stmmac_set_mac()` | 通过别名 `MAC_CTRL_REG` 更新 MAC_ENABLE_RX/TX | `dwmac4_ops` 较早硬件分支使用的公共 fallback |
| `stmmac_main.c:1116-1182` `stmmac_mac_link_up()` | 通过 `MAC_CTRL_REG`（同一偏移 0）更新 speed/duplex | 必须按寄存器地址纳入审查 |
| `dwmac5.c:442-444,516` `dwmac5_rxp_config()` | 暂时清 RE，结束时写回保存的整个 `old_val` | **`dwmac510_ops` 注册此 callback；Panther 6.1.116 记录的 Synopsys ID 0x51 映射到该 ops，6.18.63 同 ID 尚待复核** |

修正此前讨论中的一项错误：固定 6.18.63 commit 的 `dwmac4_core.c` 没有 `dwmac4_set_arp_offload()` / ARPEN 写入路径；不能把其他版本或其他源码树中的 writer 混入本版本清单。

### 锁设计尚未通过审查

- 若增加统一寄存器锁，所有可能并发的运行期 RMW writer 必须共用同一把锁；只保护 LM 不够。
- `dwmac4_set_mac_loopback()`、`dwmac4_sarc_configure()`、`dwmac4_rx_ipc_enable()`、`dwmac4_pmt()`、`stmmac_dwmac4_set_mac()`、公共 fallback `stmmac_set_mac()` 等 callback 当前不都携带 `stmmac_priv *`；不能假设它们可直接访问放在 `priv` 的锁。
- `stmmac_mac_link_up()` 当前从读取到写回跨越若干配置操作。若要用短 IRQ-safe spinlock，需先重构为“先计算字段 mask/value，最后在锁内读取当前寄存器并合并写回”，不能把整个 link-up callback 包进自旋锁。
- Panther 6.1.116 日志的 Synopsys ID `0x51` 对应固定 6.18.63 `DWMAC_CORE_5_10`，GMAC4 hwif 查表选择 `dwmac510_ops`；Rockchip RK3568 glue 不覆盖 MAC hwif 操作表。因此应按 `dwmac510_ops` 路径审查，而不是继续把它视为低概率未知分支。`dwmac5_rxp_config()` 在 `tc_init()` 检测到 `dma_cap.frpsel` 后分配 `tc_entries`，`stmmac_hw_setup()` 在接口 open 时若 `tc_entries != NULL` 就调用 RXP 配置；TC u32 filter replace/delete 也会再次调用。当前归档尚未证明 Panther 6.18.63 的 `frpsel` 是否置位、`tc_entries` 是否分配，因此 RXP writer 的运行时调用条件仍待证实；已提供日志只见 RFS Flow TC，没有 `Enabling HW TC`。若该路径执行，其末尾 `writel(old_val)` 存在覆盖函数执行期间其他 GMAC_CONFIG writer 更新的风险；后续应基于调用上下文与并发证据决定是否修正，不能把风险表述为已发生故障。
- 目前未完成所有调用入口的锁顺序、上下文、生命周期和并发证明，因此锁方案 **HOLD**，不写补丁。

## 6. debugfs 与设备移除生命周期

若最终仍选择单次 debugfs 入口，必须先解决以下顺序问题：

- 设备 remove 当前先 `unregister_netdev()`、后 `stmmac_exit_fs()`；仅依赖 debugfs 文件移除时的 cancellation，不能证明测试会在 unregister 前退出。
- 需要在 unregister 前设置 removing 标志并显式取消/唤醒活动测试，等待测试线程完成 Loopback 清理、`dev_remove_pack()` 和资源释放。
- 或单独调整该 debugfs 节点的移除/取消时序，使活动测试在 netdev unregister 前结束；不得未经审查直接重排整个 stmmac debugfs teardown。
- packet callback 只做快速过滤、比较、原子状态更新和 completion；不睡眠、不获取可能阻塞 RX 的锁。
- 超时、取消、发送失败、remove、前置条件失败必须汇入同一 cleanup 路径。

上述生命周期目前只有设计约束，没有实现或构建验证。

## 7. 当前决策与下一步

**当前决策：N8-2 只保留为补充诊断候选，尚未批准实现。**

实现前必须先确认：
1. 当前 6.18.63 实机已观察到接口从 down 打开后，链路先短暂 `carrier=0`，随后日志报 `Link is Up - 1Gbps/Full`，再观察到 `operstate=up`、`carrier=1`；因此 `netif_running` / carrier 前置条件已有通过证据。目标 TX queue 是否处于 stopped/frozen 状态仍未单独核实。
2. 优先选择复用现有 STMMAC selftest 代码的方式；若其 carrier/整组离线测试限制不适合，再单独论证 one-shot 入口。
3. 已由当前 6.18.63 dmesg 确认 Synopsys ID `0x51` / `dwmac510_ops`。RXP 仅在 `frpsel` 置位时分配 `tc_entries`；现有日志只见 RFS Flow TC，未见 HW TC/RX Parser。若需结清，只核对完整启动日志有无 `Enabling HW TC`。
4. 完成统一寄存器锁的所有 writer 与调用上下文审计。
5. 完成 unregister 前取消测试的生命周期设计。

N8-2 的 PASS 只证明该条件下 MAC-side loopback 收发及帧内容正确；不能证明 RGMII TXC/TXD/TX_CTL、RTL8211F PHY 或 MDI 物理发送。它不替代当前 RGMII 物理观测路线，也不恢复 Project B 已归档的外部 TX 根因排查。

**本报告只归档静态源码复核；未修改驱动、未构建、未运行实机测试、未写入 TF/eMMC、未启动 CI。**

## 8. 固定源码链接

- [dwmac4_core.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [dwmac4_lib.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4_lib.c)
- [dwmac_lib.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac_lib.c)
- [dwmac5.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac5.c)
- [stmmac_main.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/stmmac_main.c)
- [stmmac_selftests.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c)
- [net/core/dev.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/net/core/dev.c)
- [net/ethernet/eth.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/net/ethernet/eth.c)


## 9.1 补充：Panther MAC HW version 与 hwif 选择证据

仓库现有实机基线 `evidence/network/panther-eth-baseline-redacted.txt`（6.1.116）第 138–140 行记录：

```
rk_gmac-dwmac fe010000.ethernet: User ID: 0x30, Synopsys ID: 0x51
rk_gmac-dwmac fe010000.ethernet: DWMAC4/5
```

固定 Linux 6.18.63 源码对应关系：

- `common.h`：`DWMAC_CORE_5_10 = 0x51`。
- `hwif.c:21-50`：GMAC4 从 `GMAC4_VERSION` 读取 version register，日志中的 Synopsys ID 取 `DWMAC_SNPSVER` 字段；User ID 是另一个字段。
- `hwif.c:165-247,293-314`：GMAC4 按 Synopsys ID 由高到低查找 hwif，ID 0x51 匹配 `DWMAC_CORE_5_10`，MAC ops 为 `dwmac510_ops`。
- `dwmac-rk.c:1650-1710`：RK3568 glue 设置 platform/core type、时钟和 BSP hooks，没有为 Panther 替换 `plat_dat->mac_setup` / MAC ops；因此在该 core type 下使用上述通用 hwif 映射。

所以，旧黄金系统读取到的 0x51 是 Synopsys MAC IP version 字段，不是 User ID 0x30，也不只是“DWMAC4/5”家族标识。该证据强烈支持 Panther 的硬件分支为 DWMAC 5.10 / `dwmac510_ops`。由于当前 6.18.63 运行日志尚未重新记录该寄存器，报告仍将“6.18.63 当前启动再次读到 0x51”列为跨版本复核，而不是伪称已在当前内核实测。

`dwmac510_ops` 确实注册 `.rxp_config = dwmac5_rxp_config`。但函数实际执行有额外条件：`tc_init()` 只有在 `dma_cap.frpsel` 为真时才分配 `tc_entries`；`stmmac_hw_setup()` 在 `tc_entries != NULL` 时调用 `stmmac_rxp_config()`，TC u32 replace/delete 也会调用。当前 6.18.63 运行记录只见 `Enabled RFS Flow TC (entries=10)`，未见 `Enabling HW TC (entries=...)` / `RX Parser`；不能将 RFS 记录当作 FRP parser 已启用的证据。

因此，当前最准确的判断是：**Panther MAC ops 分支已有强证据指向 `dwmac510_ops`；RXP writer 是否在该次启动/接口 open 中实际执行，仍待 6.18.63 运行证据确认。** 不将“函数已注册”误写成“函数已执行”，也不把潜在并发覆盖写成已发生故障。


## 9.2 补充：2026-12-02 当前 6.18.63 实机证据

用户在本项目 2026-12-02 的实机输出已提供：

- 内核：`Linux none 6.18.63+ #1 SMP Wed Dec 2 03:24:59 UTC 2026 aarch64 GNU/Linux`。
- dmesg：`User ID: 0x30, Synopsys ID: 0x51`，并识别为 `DWMAC4/5`。
- 网卡从 down 打开后，最初一次读取 `carrier=0`；随后日志报告 `Link is Up - 1Gbps/Full - flow control rx/tx`，再读取到 `operstate=up`、`carrier=1`。
- PHY 为 RTL8211F，`phydev` 存在。
- 当前内核配置检查输出 `CONFIG_STMMAC_ETH=y`、`CONFIG_DEBUG_FS=y`，没有 `CONFIG_STMMAC_SELFTESTS` 项。

固定 6.18.63 源码的 `drivers/net/ethernet/stmicro/stmmac/Kconfig` 中，`STMMAC_SELFTESTS` 位于 `if STMMAC_ETH` 内，依赖 `INET`，默认 `n`；Makefile 仅在 `CONFIG_STMMAC_SELFTESTS` 启用时编译 `stmmac_selftests.o`。因此当前运行内核不能直接调用上游 STMMAC ethtool selftest；若要复用它，必须改变测试内核配置并重新构建。当前不构建、不改配置。

对 `dev_direct_xmit()` 前置条件的更新判断：当前实机已证明网卡可进入 running 状态并最终 carrier ON，故此前最主要的 carrier 阻断风险已消除；但 TX queue stopped/frozen 状态尚未有证据。当前网络无 IP/端到端连通性，不等于 carrier OFF。

当前最关键未闭合项缩减为：
1. 当前 dmesg 仅见 RFS Flow TC、未见 HW TC/RX Parser 日志；如需彻底结清 RXP 风险，只需核对完整启动日志是否确实没有 `Enabling HW TC`，不重复做寄存器测试。
2. 目标 TX queue 在接口 carrier ON 后是否可用。
3. 测试入口选择：当前 `CONFIG_STMMAC_SELFTESTS` 未启用；复用上游测试需调整配置/重建，而单次 debugfs 入口需要单独完成生命周期审计。暂不写补丁。


## 9.3 补充：RFS 与 RX Parser 证据不可混淆

用户此前提供的 6.18.63 dmesg 片段显示 `Enabled RFS Flow TC (entries=10)`，但未见 `Enabling HW TC (entries=...)`、`RX Parser` 或 `frpsel` 相关输出。固定源码中 `tc_init()` 先执行独立的 `tc_rfs_init()` 并打印 RFS 信息，随后才检查 `dma_cap.frpsel`；只有 FRP capability 存在才分配 `tc_entries` 并打印 `Enabling HW TC`。因此 RFS 日志不代表 RX Parser 已启用。

现有 dmesg 片段没有证明 `tc_entries` 分配或 `dwmac5_rxp_config()` 调用。若后续要结清该项，只需确认完整启动日志中是否存在 `Enabling HW TC`；不需要进行 GMAC 寄存器读取或重复网络测试。


## 10. 2026-12-03 N8-2 实机单次测试结果（最终归档）

### 10.1 运行环境与前置条件

- 测试镜像：N8-2 MAC Loopback PREPARE-ONLY，Linux 6.18.63，启动自 SU08G TF。
- 网卡驱动：`st_gmac`，设备 `fe010000.ethernet`。
- PHY：`RTL8211F Gigabit Ethernet`，MDIO 地址 0，PHY ID `0x001cc916`。
- 初始网卡处于 DOWN。该 initramfs 不含 `ifconfig`、`ip`、`sleep`、`printf`；通过 shell 内置 `echo 0x1003 > /sys/class/net/eth0/flags` 将接口置 UP。读回 flags `0x1003`。
- 网卡 UP 后，内核重新注册 RX page pool、绑定 RTL8211F 并配置 `phy/rgmii`；随后报告 `Link is Up - 1Gbps/Full - flow control rx/tx`。
- 测试前确认 `operstate=up`、`carrier=1`、`ethtool` 显示 1000Mb/s Full Duplex、`Link detected: yes`。

### 10.2 唯一一次测试结果

执行命令：`ethtool -t eth0 offline`（一次；没有重复执行）。

```text
rk_gmac-dwmac fe010000.ethernet eth0: N8-2 timeout: rx_seen=0 length_ok=0 data_ok=0

The test result is FAIL

1. N8-2 MAC Loopback -110
```

`-110` 为 `ETIMEDOUT`。测试接收回调未观察到目标帧：`rx_seen=0`；没有可验证的长度或数据：`length_ok=0`、`data_ok=0`。

### 10.3 测试后统计与边界

测试后读取到的接口累计统计（从接口启动以来累计，不是测试单次增量）：

| 统计项 | 累计值 |
|---|---:|
| TX packets / bytes | 14 / 1122 |
| RX packets / bytes | 458 / 33787 |
| TX errors / dropped | 0 / 0 |
| RX errors / dropped | 0 / 0 |
| RX CRC errors | 0 |

测试后接口仍为 `flags=0x1003`、`operstate=up`，PHY 链路仍为 1Gbps/Full，`carrier=1`。

**最终判定：N8-2 MAC-side internal loopback FAIL。** 这只说明该次测试没有在 RK3566 MAC 内部回环接收验证路径观察到测试帧。现有证据不能区分测试帧未成功提交、MAC loopback 配置未生效、RX DMA/回调未捕获等原因；累计 TX/RX 统计不能归因到测试帧。

该回环点位于 RK3566 DWMAC MAC 内部，不经过 RTL8211F PHY 的数据回环路径，不验证 MAC→RGMII TX 引脚、PHY 接收/发送及 MDI 线路侧。测试前的 PHY 链路协商成功只证明 link/carrier 状态，不表示 PHY 参与了 MAC 内部回环。

### 10.4 处置

- N8-2 一次性测试已结束；不重复运行、不再修正其打包流程、不为该包追加驱动补丁或构建。
- N8-2 结果作为 MAC 内部回环补充证据保留，不替代 Project A 原有 TX 分层路线。
- 下一项候选改为 RTL8211F PHY PCS internal loopback：通过 PHY BMCR（寄存器 0）bit 14 使 RGMII TX 数据路由至 RGMII RX 数据路径。该测试需在恢复 3E BL-1 后另行准备和授权；先只读确认 PHY 型号/ID、BMCR 原值、MDIO 访问方式及恢复策略，再决定执行。
- PHY PCS loopback 能覆盖 MAC↔RGMII↔PHY PCS↔RGMII↔MAC 的数字路径，但不验证 PHY 模拟线路侧、MDI 差分输出、磁性器件、网线或对端接收。


## 11. 2026-12-03 N8-2-R：TX callback 返回值与 descriptor completion 证据边界补充

对照 6.18.63 `net/core/dev.c` 与 STMMAC `stmmac_xmit()` 后，必须修正对 N8-2 TX 提交状态的解释：

- N8-2 代码在 `dev_direct_xmit()` 返回非零时会报告 TX submission failed；本次实际进入 RX timeout 分支，说明 direct-xmit 没有返回非零错误，驱动回调返回了 `NETDEV_TX_OK`。
- 但 6.18.63 `stmmac_xmit()` 在 DMA mapping 失败时会记录 `Tx DMA map failed`、释放 skb、增加 STMMAC 私有 `tx_dropped`，仍返回 `NETDEV_TX_OK`。
- 6.18.63 还存在条件性 EST max-SDU drop 路径，也通过同一错误出口返回 `NETDEV_TX_OK`。
- 因此 N8-2 的 direct-xmit 返回状态只证明请求通过 API/驱动回调返回层；**不能证明 DMA mapping 成功、descriptor 已准备、OWN 已 handoff 或 TX completion 已发生。**

N8-2 归档没有保存与本次测试帧对应的完整 dmesg、mapping/drop 结果、descriptor index/OWN、tail-pointer、writeback、TX IRQ/NAPI 和 reclaim 时间线。测试后累计 TX/RX 统计不是单帧增量，不能补足这些缺口。

同时，N7 已在另一轮 6.18.63 实机测试中观察到完整的 DMA mapping→OWN→tail pointer→writeback/reclaim 路径，369/369 trace entries 完整。这证明 N7 那一帧的 TX descriptor 路径成功，但不等于 N8-2 那一帧成功。

详细固定源码对照、黄金版本差异、DWMAC4 tail-pointer doorbell 语义和后续最小化观察方案见：[N8-2-R / STMMAC TX callback 至 descriptor completion 边界审查](PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md)。

**修正后的 N8-2 结论：** direct-xmit/ndo_start_xmit 层没有向测试返回提交错误；TX DMA mapping 与 descriptor handoff/completion 仍未验证；RX handler 未观察到目标帧；故障仍未定位。N8-2 原测试保持关闭，不重跑、不修补原包。


## 2026-12-06 启动日志证据补充

已归档 6.18.63 G5-A2 / 3E 完整启动会话脱敏日志：
`../../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log`。
该日志记录 Synopsys ID 0x51、DWMAC4/5、Active PHY interface RGMII (1)、TX/RX delay 0x30/0x10、RFS Flow TC entries=10 与 TSO；完整 GMAC probe 段未见 `Enabling HW TC` / `RX Parser`。6.1.116 黄金基线的完整脱敏采集 `evidence/network/panther-eth-baseline-redacted.txt` 也未见这两个 marker。该证据使 RXP 实际调用候选进一步降级，但不能从日志缺失反推 frpsel 原始 bit 必为 0；6.1.65 完整原始启动日志尚未在仓库找到。

同一 6.18.63 启动记录中，BL-02 阶段 eth0 按只读测试策略保持 DOWN，故 phydev sysfs link 不存在不代表 PHY probe 失败。随后 N8-5 记录同一 kernel build 下接口打开、RTL8211F 绑定并 link-up。

N8-5 trace 还提供了此前摘要未突出的一项运行时事实：`dwmac4_dma_start_tx` 在 1215.405286 记录 `gmac_config=08078203 te=1`。目标帧 P0 则发生在 2338.758465，二者相隔约 1,123 秒。因此 TE 在接口 TX start 时已置位，但并非目标帧发送瞬间的读回；不把它扩大为发送窗口内持续置位的证明。
