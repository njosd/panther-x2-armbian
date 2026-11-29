# Panther X2 项目 A — Linux 6.18.63 GMAC1 / STMMAC / DWMAC4 补充源码审计

- 日期：2026-11-29
- 性质：补充只读源码审计；不替代既有 R5/R6 黄金基线报告
- 目标源码：`unifreq/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 目标版本：Linux 6.18.63
- 系列参照：`unifreq/linux-6.1.y@main`（仅系列级交叉检查，不是设备 6.1.65/6.1.116 的精确源码快照）
- 精确黄金基线优先依据：[R5 STMMAC/DWMAC4 core audit](./PANTHER-X2-B2-1-R5-STMMAC-DWMAC4-CORE-AUDIT-20261126.md) 和 [R6 Rockchip DWMAC glue audit](./PANTHER-X2-B2-1-R6-ROCKCHIP-DWMAC-GLUE-AUDIT-20261126.md)。

## 1. 范围和安全边界

本报告归档本轮针对 GRF route、RGMII 配置、MAC 时钟、phylink/PHY、PHY reset/MDIO、DMA descriptor/ring、OWN 状态机、中断/NAPI 和异常恢复所做的补充核对。

本轮仅读取固定源码和 DTS，不访问 Panther X2，不运行设备命令，不构建、不加载驱动，不修改 Kconfig、DTS、驱动或网络配置，不写 TF/eMMC，不触发 PMIC/GMAC/MDIO/PHY probe，不执行网络发送。

**本报告不构成任何硬件激活或实机操作授权。** 项目 A 当前 G0/G2/G4 等准入门状态继续以总路线图和 G0–G10 计划为准；尤其 G2-PROBE 与 G4-P 的 HOLD/NO-GO 不因本报告改变。

## 2. GRF GMAC1 M0 route（补充核对）

RK3568 pinctrl route table 中：
- GMAC1 M0：GPIO3_PB1，mux 3，主 GRF offset `0x0300` bit8=0；
- GMAC1 M1：GPIO4_PA7，mux 3，主 GRF offset `0x0300` bit8=1。

`WRITE_MASK_VAL(8, 8, 0)` 使用 Rockchip hiword write-mask，M0 写入值为 `0x01000000`，只清 bit8，不影响同寄存器其他 route 字段。Panther X2 GMAC1 M0 的六组 pinctrl 中，PB1 位于 `gmac1m0_rx_bus2`，因此该 pin 的 mux 设置会触发 route 选择；其他五组不直接触发该 route bit。

`rockchip_set_mux()` 先写 route register，再更新 IOMUX；route 写失败会返回，不继续设置 IOMUX。已审查的 Panther 活动设备驱动 writer 中，没有发现其他代码覆盖主 GRF `0x0300` bit8；该结论只限已检查的驱动/DTS 范围，不扩展为 bootloader、固件和全内核绝对不存在其他写者。

6.1 `main` 与 6.18 固定 commit 的 route table 和设置顺序一致。精确 6.1.65/6.1.116 设备源码对照仍以 R6 报告为准。

## 3. RGMII interface selection 与 delay 初始化

6.18 RK3568 GMAC1 关键寄存器：
- CON0：`0x0388`，RX/TX delay 数值字段；
- CON1：`0x038c`，interface mode 与 RX/TX delay enable。

6.18 初始化链先由通用 `rk_gmac_powerup()` 通过 `gmac_phy_intf_sel_mask = GENMASK_U16(6,4)` 设置 interface selection，再调用 RK3568 RGMII 专用回调写 delay 数值和 CON1 mode/enable。两次 CON1 写入的 mask 分别覆盖 bit[6:4] 与 bit7/bit1/bit0，不重叠；CON0 delay 数值位于独立寄存器。调用链从 platform init 到 STMMAC probe 已核对。

与 6.1 系列参照相比，6.18 将 interface selection 从 RK3568 专用回调拆至通用初始化，并显式清除 CON1 bit7；6.1 RGMII 回调不把 bit7 纳入写 mask。该差异已在既有 R6 报告中结合官方 TRM 讨论，不应把“写入 mask 不重叠”误读为两版本寄存器行为完全相同。

**结论：** 当前补充检查未发现 6.18 两次 CON1 写入之间的顺序错误或字段覆盖。bit7 的板级初始状态和实际寄存器读回不是本轮静态审计可以证明的事项。

## 4. MAC TX clock / speed switching

Panther X2 DTS 将 `mac_clk_tx` 与 `clk_mac_speed` 对应到 `SCLK_GMAC1_RX_TX`。GMAC1 时钟父级配置包含 `SCLK_GMAC1_RX_TX → SCLK_GMAC1_RGMII_SPEED → SCLK_GMAC1 → gmac1_clkin`。DTS 中 fixed-clock 125MHz 是 CCF 逻辑描述，不等于本轮测得外部引脚存在 125MHz 物理波形；真实来源问题仍以 G0.4/R6 报告为准。

6.18 RK3568 speed callback 通过 `rgmii_clock()` 将 10/100/1000 Mbps 映射为 2.5/25/125MHz，再对 `clk_mac_speed` 调用 `clk_set_rate()`。phylink link-up 路径在正式 MAC enable 前执行时钟速率设置。失败会被记录，但当前上层不会因此阻止 MAC enable。

6.1 系列参照使用 `fix_mac_speed()` 分发到 RK3568 speed callback；速率映射及调用时机基本一致。6.18 的回调错误码传递更明确，但没有变成 fail-stop。

**未验证：** 实际 CCF rate、CRU mux/gate 状态、外部 125MHz 波形，以及 clk_set_rate 是否在真实 link-up 时成功。

## 5. phylink、PHY handle 与 reset/MDIO 顺序

Panther DTS：
- `phy-mode = "rgmii"`；
- `phy-handle` 指向 MDIO1 下 Clause 22 PHY address 0；
- PHY 使用通用 `ethernet-phy-ieee802.3-c22` compatible，未在 DTS 固定具体 PHY 型号；
- reset GPIO 为 GPIO3_PA1，GPIO phandle 指定 ACTIVE_LOW，延时为 `<0 20000 100000>`。

6.18 从 DT 读取 PHY interface，传入 Rockchip glue 保存，再传入 phylink；PHY 通过 `phylink_fwnode_phy_connect()` 连接。MDIO bus 注册时配置 reset callback；PHY 扫描之前执行 GPIO reset：逻辑低初态在 ACTIVE_LOW 下释放，随后逻辑高断言约 20ms，再逻辑低释放并等待约 100ms。外部 PHY 没有 `phy-is-integrated`，不会进入 Rockchip integrated-PHY reset-control 路径。

**未验证：** 实际 PHY ID/驱动绑定、MDIO address 0 读回、GPIO 物理波形、PHY 内部 delay 设置、协商结果和链路状态。源码时序核对不能代替 MDIO/PHY runtime 证据。

## 6. DMA descriptor、地址、ring 与 ownership

补充复核与既有 R5-3/R5-4 一致：
- Panther 节点按 GMAC4 core 路径选择 DWMAC4 descriptor/DMA ops；
- coherent TX/RX descriptor ring 以 DMA 地址配置 base、ring length 和 tail pointer；
- base address 有高/低寄存器；tail pointer 只有 32-bit 写入路径。现有第三方资料支持 tail 高位沿用 ring base high 的解释，但尚无对应 Synopsys IP 版本原厂手册，ring 跨 4GiB 边界行为仍未最终证明；
- 普通 GMAC4 descriptor 为 16 bytes；TX TBS 可能使用不同步长，取决于运行时 IP version/feature 和队列配置，Panther 实际能力位未读取；
- TX 提交先准备描述符，再交接首描述符 OWN，并在通知 DMA 前执行写屏障；TX completion 检查 OWN 后执行 `dma_rmb()` 再回收；
- RX refill 写地址/字段、执行 `dma_wmb()`、交 OWN，再更新 tail pointer；分配失败时不把未准备的 descriptor 交给 DMA；
- 普通 RX descriptor OWN 清除后没有观察到与 TX clean 对称的显式 `dma_rmb()`；6.1 系列参照也有相同情况。该点是内存顺序审计观察项，不据此直接认定缺陷。

**未验证：** 实际 DMA address width/mask、descriptor 内容、DMA 写回、ring 物理地址、IP version/TBS 状态、硬件跨 4GiB 行为。

## 7. DMA interrupt status、W1C acknowledgement 与 NAPI

6.18 `dwmac4_dma_interrupt()` 的核心处理：
- 读取 channel status 与 interrupt enable；
- 按 RX/TX 方向屏蔽状态范围；
- 对 abnormal summary 下的 RBU/RPS/ETI/TPS/FBE 分类计数；TPS/FBE 返回 TX hard error；
- RI 返回 `handle_rx`，TI 返回 `handle_tx`，TBU 也返回 `handle_tx`；RWT/ERI 记统计；
- 用 `intr_status & intr_en` 写回 status，按 W1C 语义确认当前启用的状态位。

NAPI 调度前先 `napi_schedule_prep()`，再在 channel lock 下屏蔽对应 RX/TX DMA interrupt，随后 schedule。poll 未耗尽 budget 且 `napi_complete_done()` 成功后，在相同 channel lock 下恢复中断；达到 budget 时继续 poll，不提前 unmask。启动阶段先初始化 DMA、注册 IRQ、启用 NAPI，最后开放 DMA interrupt。

本轮没有发现 NAPI 屏蔽/恢复顺序中的明显锁遗漏或显然的丢中断窗口。此判断仅为驱动源码控制流判断，不代表已验证 GIC 的实际电平/边沿行为或硬件中断到达。

### 7.1 RBU 的重要边界（需要保留）

RBU 在 `dwmac4_dma_interrupt()` 中增加 `rx_buf_unav_irq` 计数，但**不会单独设置 `handle_rx`**。常规 RX NAPI 调度由 RI 等 `handle_rx` 状态触发。RX poll 的收包/补充流程会调用 `stmmac_rx_refill()`，后者在补充描述符并更新 RX tail pointer 后调用 `stmmac_enable_dma_reception()` 尝试唤醒 suspend 的 RX DMA。

因此不能简单表述为“RBU 中断必然调度 RX NAPI 并完成 refill”。当 RBU 与 RI 同时出现时，RI 可以触发 poll/refill；若出现孤立 RBU 且没有其他 RX poll 触发条件，单凭当前已检查的状态映射不能证明会立即进入 refill。是否存在硬件状态保持、后续 RI/其他调度入口或可复现 starvation 场景，需要结合 IP 手册和受控 runtime 观察；当前不将其升级为已确认缺陷，也不修改驱动。

## 8. TX hard-error recovery

`stmmac_dma_interrupt()` 对每个 TX channel 的返回状态进行处理：
- 含 `tx_hard_error_bump_tc` 时尝试提高 DMA threshold；
- 仅当 `status[chan] == tx_hard_error` 时调用 `stmmac_tx_err()`；
- `stmmac_tx_err()` 停止 TX queue/DMA，释放未完成 TX skb/buffer，清理并重置 descriptor queue，重新初始化 TX channel，再启动 DMA 并唤醒 queue。

需要保留一个组合状态边界：底层 DMA interrupt 函数使用按位 OR 组合 `handle_rx`/`handle_tx` 与 hard-error 状态；若 hard error 同时伴随其他状态，返回值可能不再等于单独的 `tx_hard_error`，上层的精确相等判断可能不进入该 recovery 分支。6.1 系列参照也存在相同判断形式，因此不是本轮确认的 6.18 新回归。混合状态下的实际恢复效果需要运行时/硬件证据，当前不推断为必然丢恢复。

## 9. 与既有 R5/R6 研究的关系与结论等级

本报告是补充整理，不重新打开 R5/R6，也不替代其精确黄金版本对照：

| 项目 | 本报告结论 | 权威对照来源 |
|---|---|---|
| STMMAC/DWMAC4 初始化、DMA reset warning-and-continue | 复用已知差异，不重新判定 | R5 §7 |
| Descriptor/ring/OWN/DMA mapping | 补充细节与未决项 | R5 §8 及后续章节 |
| IRQ/NAPI/TX recovery | 补充 RBU 和组合 hard-error 边界 | R5 §9/R5-4 |
| Rockchip GRF/RGMII/clock/reset | 补充 route 0x0300 bit8 与写入链 | R6 §2–5 |
| PHY/MDIO/rail/clock 真实状态 | 未验证，不放行硬件激活 | R3/R4/R6、G0–G10 |

证据等级：
- **静态审计确认：** 本报告列出的固定 commit 源码控制流、DTS 属性、寄存器偏移/掩码、软件调用顺序。
- **系列级参照：** `unifreq/linux-6.1.y@main`，只用于补充一致性检查。
- **精确黄金版本对照：** 以 R5/R6 已锁定的 6.1.65 commit `4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`、必要时 6.1.116 实际资产报告为准；本报告不声称对 6.1.65/6.1.116 做了全量逐文件复核。
- **待验证：** 实机 probe、真实 rail、PHY ID/link、clock waveform/rate、DMA reset outcome、DMA/IRQ/NAPI 运行态、真实 TX/RX 和对端 pcap。
- **推测/风险观察：** RBU 单独出现时是否会及时触发 refill；混合 hard-error 状态是否避开精确相等恢复判断；ring 4GiB 边界行为。均未升级为已确认缺陷。

## 10. 项目路线与下一步

本轮没有改变项目 A 路线、阶段编号或授权边界。R5/R6 已有结项状态不因补充报告重开。后续应继续执行上位路线中的 G0 Golden PMIC/Regulator reverse audit 和 G0–G10 hardware activation gates；当前 G2-PROBE HOLD、G4-P NO-GO 的阻塞项未解决前，不恢复 GMAC/MDIO/PHY，不进行接口 open 或 TX。

只有当上位路线的准入门满足、具体操作计划经单独授权后，才进入对应 Panther X2 实机验证。实机阶段仍使用专用 SU08G/已批准 runtime 资产，保持 eMMC 与冻结的 SN64G 不变；按 G2→G3→G4→G5→G6→G7 顺序，单变量、逐门执行。G6 满足 interface open/DMA 条件后，按既定 G0.5 ABCD sender 和 iMac 对端 pcap 方案进行第一帧真实 TX 验收，不等待 ARP/IP/TCP/UDP。

本报告不建议修改驱动，不触发任何设备操作。
