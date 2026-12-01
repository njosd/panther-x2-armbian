# Project A G6-B N7 后续：MAC→PHY 边界源码审计

- 日期：2026-12-01
- 依据测试：N7 / Run ID `C4E91A72`
- 固定目标源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`（6.18.63）
- 黄金源码参照：`unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`（6.1.65 候选端点）、`unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`（6.1.116）
- 范围：只读源码对照与既有 N7/G6-B 记录复核；没有访问 Panther、读取/写入寄存器、构建、刷写、重启或重新发包。

## 1. 问题边界

N7 已确认目标帧进入 STMMAC，并经过 DMA mapping、descriptor ownership/tail pointer、writeback、DMA unmap 与 skb 回收；iMac en0 未捕获目标帧。

因此本轮不再检查 skb、DMA mapping、descriptor ownership 或 tail pointer。重点转向：**DWMAC4 descriptor 完成之后，MAC transmitter 是否处于使能状态，以及 MAC 发送时钟配置是否成功。**

## 2. DWMAC4 writeback：6.1.65 / 6.1.116 / 6.18.63 对照

固定源文件 Git blob：

| 文件 | 6.1.65 | 6.1.116 | 6.18.63 |
|---|---|---|---|
| `dwmac4_descs.c` | `8cc80b1db4cbc477037225a41b4d78ec5e72c88e` | 同 6.1.65 | `c6a8f8d73501504319da30cfe7b9b20f911fd222` |
| `dwmac4_descs.h` | `6da070ccd73746664721a297d89c31b0449554bc` | 同 6.1.65 | `fb1fea5b0e6edb87037340e4eb6a35cfc65ba636` |

三版本的 writeback descriptor 关键位定义一致：

- `TDES3_OWN`：bit 31
- `TDES3_LAST_DESCRIPTOR`：bit 28
- `TDES3_FIRST_DESCRIPTOR`：bit 29
- `TDES3_ERROR_SUMMARY`：bit 15
- `tx_done`：`0x0`

6.1.65 与 6.1.116 的 `dwmac4_wrback_get_tx_status()` 函数体一致。6.18.63 对该函数做了数据结构/统计记账调整，但核心状态判断顺序仍是：检查 OWN、检查 LAST_DESCRIPTOR、检查 ERROR_SUMMARY；无错误摘要时返回 `tx_done`。

N7 trace 的 `des3=0x30000000` 对应 FIRST/LAST 置位、OWN 清零、ERROR_SUMMARY 清零；`ret=0` 对应 `tx_done`。

**结论：** N7 观察到的 writeback 表示 DWMAC4 报告单描述符完成，且没有报告 TX error summary。该状态判定在两条黄金版本和 6.18.63 中没有发现语义回归。它仍不证明 MAC 已从 RGMII 输出电信号或对端已收到帧。

## 3. MAC link-up 与发送时钟配置顺序

### 3.1 三版本共同顺序

固定的 `stmmac_main.c` 源码对照：

| 版本 | Git blob |
|---|---|
| 6.1.65 | `0ee5132aec7e2238c241c86af0c16f87e694cfcf` |
| 6.1.116 | `b42383fbcff86b11dd0b09ea0e1981c714625d80` |
| 6.18.63 | `d96ab66401ba90535c18674ac69e0c248ac14249` |

Panther 普通 1Gbps RGMII link-up 的相关顺序：

1. 读取 MAC control/config；
2. 根据协商 speed/duplex 更新 MAC speed/duplex 字段；
3. 调用平台发送时钟配置回调；
4. 调用 `stmmac_mac_set(..., true)`，进入 MAC enable 路径。

6.1.65 / 6.1.116 使用 `fix_mac_speed` 回调；6.18.63 使用 `set_clk_tx_rate` 平台回调。三版本最终都在 link-up 路径中调用 MAC enable。

### 3.2 Rockchip speed callback 的版本差异

`dwmac-rk.c`：

| 版本 | Git blob |
|---|---|
| 6.1.65 / 6.1.116 | `514f1ac0dea2d49cd4f581a48db2b02160187d0a`（两黄金版本相同） |
| 6.18.63 | `c4db919ec1640a5e83b449d415545f635e4b1340` |

黄金版本的 `rk3568_set_gmac_speed()` 将 10/100/1000Mbps 映射为 2.5/25/125MHz，调用 `clk_set_rate()` 并检查错误、输出日志；但回调为 void，错误不会阻止后续 MAC enable。

6.18.63 将路径重构为：
- RK3568 ops 的 `set_speed = rk_set_clk_mac_speed`；
- `rk_set_clk_mac_speed()` 返回 `clk_set_rate()` 结果；
- `rk_set_clk_tx_rate()` 调用 ops callback 并向上返回负错误；
- `stmmac_mac_link_up()` 记录 `set_clk_tx_rate` 失败，但仍继续调用 `stmmac_mac_set(..., true)`。

因此 6.18.63 增加了发送时钟错误的返回/日志路径，但失败时仍不会阻止 MAC enable；黄金版本也同样不会因 `clk_set_rate()` 失败而停止 MAC enable。**没有发现一个可以直接解释 N7 现象的新增 fail-open 行为。**

Panther RK3568 ops 没有设置 `clock.gmii_clk_sel_mask`；本接口的 RGMII speed callback 不会命中通用额外 GRF divider 分支，主要设置 `clk_mac_speed`。10/100/1000 对应 2.5/25/125MHz 的目标映射保持一致。

### 3.3 MAC transmitter enable 位

6.18.63 DWMAC4 寄存器定义：
- `GMAC_CONFIG_TE`：bit 1（Transmit Enable）
- `GMAC_CONFIG_RE`：bit 0（Receive Enable）

`stmmac_mac_link_up()` 最后调用 `stmmac_mac_set(..., true)`，但 N7 trace 没有读取或记录该时刻的 `GMAC_CONFIG` 值。因此目前缺少一个直接的软件运行态证据：**MAC_CONFIG.TE 在 N7 发送时是否确实为 1。**

既有 G6-B open 日志记录 1Gbps Full Duplex、carrier=1 和 RGMII configured，支持 PHY link-up 已发生；但这些日志不能替代 MAC_CONFIG.TE 的实际 readback，也不能证明 RGMII 线上出现波形。

## 4. 复用既有 RGMII / clock / PHY 审计，不重复

以下问题已在既有报告中静态审计，本轮不重新计算或重跑：

- Panther DTS：`phy-mode = "rgmii"`、`clock_in_out = "input"`、`gmac1_clkin` 125MHz fixed-clock、TX delay 0x30、RX delay 0x10、GMAC1 M0。
- GMAC1 CRU clock IDs、mux、gate 和 parent 链在黄金与 6.18 对照中没有发现影响该路径的定义回归。
- 黄金版本 RGMII GRF 顺序为 CON0 delay value → CON1 interface/enable；6.18 先经通用路径设置 interface selection，再由 RK3568 callback 设置 CON0/CON1，并显式清 bit7。TRM 已确认 bit7=0 对应 RMII/RGMII，bit7=1 对应 SGMII/QSGMII；6.18 的显式 clear 与 RGMII 目标一致，但运行时寄存器 readback 未取得。
- RTL8211F CLKOUT pin35 仍只是 125MHz 物理来源候选；DTS fixed-clock 只是 Linux CCF 逻辑模型，不是物理波形证据。
- PHYCR2 历史 workaround 不直接回移，不把它升级为已证实根因。

参考报告：
- [G0.4 GMAC1 Clock / Reset / PHY 125MHz 来源审计](../2026-11/PANTHER-X2-G0-4-GMAC1-CLOCK-RESET-PHY-125MHZ-AUDIT-20261126.md)
- [R6 Rockchip DWMAC glue 与 Panther DTS 审计](../2026-11/PANTHER-X2-B2-1-R6-ROCKCHIP-DWMAC-GLUE-AUDIT-20261126.md)
- [G6-B N7 测试归档](./PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md)

## 5. G6-A 前置证据状态

既有 G6-B open 日志有 PHY link、RGMII 和 1Gbps Full Duplex 记录；但没有 DWMAC4 software reset 完成/timeout/warning 结果，也没有完整 TX/RX ring、IRQ、NAPI 证据。

故 G6-A 当前只能标为 **EVIDENCE INCOMPLETE**，不得补记 PASS。N7 后续 descriptor writeback 完成不能反向证明 software reset 已完成。优先检索现有原始日志；若证据不存在，则保留缺口，不重复开接口或发包。

## 6. 下一项最小化观察建议（尚未授权）

源码审计没有发现 DWMAC4 writeback 状态解码或 link-up 顺序方面的新 6.18 明确回归。当前最有价值的缺失点是 MAC transmitter enable 的运行态证据。

建议先在主机侧确认是否存在**只读取 GMAC_CONFIG 单个寄存器**的安全接口，确认读取不会触发 clear-on-read / W1C 副作用；若没有经过审查的单寄存器只读路径，不使用 `devmem`，也不直接执行会扫读整个 MAC/DMA register space 的通用 dump。

只有在用户另行授权后，才考虑一次只读核验：
- 目标：GMAC1 `GMAC_CONFIG`（TE bit 1、RE bit 0）；
- 目标状态：在 link-up 且不发送新测试帧的条件下确认 TE；
- 不触发 interface down/up、PHY reset、MDIO write、clock change、GRF write 或新发包。

即使 TE=1，也只证明 MAC 软件配置为允许发送，不证明 RGMII 电气波形；若 TE 正常而对端仍无帧，物理发送边界最终仍需独立线侧观测。任何硬件读取均须先确认安全读取路径并取得单独授权。

## 7. 本轮结论

1. N7 的 DWMAC4 descriptor writeback 为完成、无 TX error summary；这一状态语义与两条黄金基线一致。
2. 6.18.63 link-up 仍在发送时钟配置后调用 MAC enable；speed clock 配置失败虽会记录错误，但不会停止 MAC enable；黄金版本同样不是 fail-stop。
3. G6-B open 日志的 1Gbps Full Duplex / carrier=1 支持 PHY link-up，但没有 MAC_CONFIG.TE readback。
4. 现阶段最值得补的不是重复 DMA/descriptor 测试，而是安全、单寄存器的 MAC TE 状态只读证据；若无法安全读取，则不做软件寄存器探测。
5. G6-A reset 结果仍为 EVIDENCE INCOMPLETE；N7 结果有效但不替代 G6-A 记录。
6. 未访问设备、未构建、未修改任何系统或驱动；未进行新的网络发送。
