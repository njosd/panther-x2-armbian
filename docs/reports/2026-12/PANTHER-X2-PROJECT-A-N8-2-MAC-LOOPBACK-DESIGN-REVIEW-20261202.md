# Panther X2 Project A：N8-2 GMAC MAC Loopback 单次测试可行性复核（2026-12-02）

- 日期：2026-12-02
- 目标内核：Linux 6.18.63
- 固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 审查范围：STMMAC/DWMAC4 MAC Loopback、TX direct-xmit 前置条件、RX packet tap、帧长度语义、GMAC_CONFIG 写入点和 debugfs/remove 生命周期
- 设备操作：未连接/操作 Panther X2；未读取寄存器；未发送测试帧；未构建、写卡或启动 CI
- 状态：**设计复核完成；实现 HOLD；没有驱动补丁**

## 1. 结论摘要

1. 固定 6.18.63 源码已经有 STMMAC MAC Loopback 离线自测试。它使用 `stmmac_set_mac_loopback()`、`dev_direct_xmit()`、`packet_type` 和 completion；接收验证检查 IP/UDP 测试包的 magic/id，但不是对固定 60-byte Ethernet frame 做完整逐字节比较。
2. 现有 ethtool selftest runner 只接受 `ETH_TEST_FL_OFFLINE`，并要求 `netif_carrier_ok(dev)`；它运行一组自测试，不是单次独立测试。因此它可作为代码复用参考，但不能直接满足“单次、完整帧比较、无 carrier 也能运行”的要求。
3. **`dev_direct_xmit()` 有硬性前置条件：网卡必须 running、carrier 必须为 ON，目标 TX queue 不能 frozen 或 driver-stopped。** carrier OFF 时在进入驱动 TX callback 前就会 drop。若当前“网络不通”同时意味着 carrier OFF，原方案不能发出 Loopback 测试帧；不能把这一情况误报为 MAC Loopback FAIL。
4. `ETH_P_ALL` packet handler 是 RX tap，不是独占接收器。它只持有并释放自己的 skb 引用，原始 skb 仍继续后续接收分发。测试帧不能描述为由 tap “消费并阻断协议栈”。采用实验 EtherType 的目的是让测试帧易于识别；运行时是否有其他 handler 注册同一 EtherType 仍未验证。
5. RX 侧 `eth_type_trans()` 已将 14-byte Ethernet header 从 `skb->data` 对应长度中 pull 掉。对无 VLAN 的 60-byte 测试帧，接收端应按 `skb->mac_len + skb->len == 60` 验证总帧长；完成线性化后，从 `skb_mac_header(skb)` 起比较 60 bytes。不能用 `skb->len == 60`，也不能从 `skb->data` 起比较完整 Ethernet frame。
6. 固定源码中存在多个对同一 `GMAC_CONFIG` 地址的 read-modify-write writer；其中 `dwmac5_rxp_config()` 的全寄存器旧值恢复是一个**条件性并发覆盖风险**，但该函数只挂在 `dwmac510_ops`，Panther 实际 MAC HW version/ops 分支尚未由现有证据确认。不能直接把它写成 Panther 已发生的故障。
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
| `dwmac5.c:442-444,516` `dwmac5_rxp_config()` | 暂时清 RE，结束时写回保存的整个 `old_val` | **仅 `dwmac510_ops` 注册此 callback；Panther 实际 ops 未确认** |

修正此前讨论中的一项错误：固定 6.18.63 commit 的 `dwmac4_core.c` 没有 `dwmac4_set_arp_offload()` / ARPEN 写入路径；不能把其他版本或其他源码树中的 writer 混入本版本清单。

### 锁设计尚未通过审查

- 若增加统一寄存器锁，所有可能并发的运行期 RMW writer 必须共用同一把锁；只保护 LM 不够。
- `dwmac4_set_mac_loopback()`、`dwmac4_sarc_configure()`、`dwmac4_rx_ipc_enable()`、`dwmac4_pmt()`、`stmmac_dwmac4_set_mac()`、公共 fallback `stmmac_set_mac()` 等 callback 当前不都携带 `stmmac_priv *`；不能假设它们可直接访问放在 `priv` 的锁。
- `stmmac_mac_link_up()` 当前从读取到写回跨越若干配置操作。若要用短 IRQ-safe spinlock，需先重构为“先计算字段 mask/value，最后在锁内读取当前寄存器并合并写回”，不能把整个 link-up callback 包进自旋锁。
- 若 Panther 实际选择 `dwmac510_ops`，`dwmac5_rxp_config()` 的末尾 `writel(old_val)` 可能把函数执行期间其他 writer 对 TE/LM/SARC 等位的更新覆盖。应在确认实际 ops 与调用并发关系后，评估只恢复原先 RE 状态、保留其他当前位的修正；不能现在就认定 Panther 已触发此竞态。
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
1. 当前目标接口是否处于 `netif_running=1`、`carrier=1`，以及目标 TX queue 可用；若 carrier OFF，停止使用 `dev_direct_xmit()` 方案，不得把它当作 Loopback 硬件失败。
2. 优先选择复用现有 STMMAC selftest 代码的方式；若其 carrier/整组离线测试限制不适合，再单独论证 one-shot 入口。
3. 由实际 MAC HW version ID 确认 `dwmac4_ops`、`dwmac410_ops` 或 `dwmac510_ops`，再决定是否需要纳入 RXP writer。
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
