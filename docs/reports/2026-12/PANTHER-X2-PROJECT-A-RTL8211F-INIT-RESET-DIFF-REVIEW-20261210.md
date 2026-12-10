# Panther X2 Project A：RTL8211F 初始化与软复位差异复核（2026-12-10）

## 1. 本轮目标与边界

本轮是在既有 TX 根因调查基础上，复核 RTL8211F 普通 CG（PHY ID `0x001cc916`）在旧 6.1 系列与 6.18 系列中的初始化、PHYCR2 配置和软件复位顺序，并把本轮过程与结论归档。

研究对象：Panther X2 / RK3566 / STMMAC-DWMAC4 / RGMII / RTL8211F。

本轮仅进行 GitHub 仓库历史报告和固定源码的只读审查：
- 未访问 Panther X2；
- 未执行 MDIO/PHY/GRF/CRU 寄存器读写；
- 未切换 EEE、未 down/up 网卡、未发送测试帧；
- 未安装软件、未修改设备配置；
- 未构建镜像、未启动 Actions；
- 未修改既有报告或源码。

## 2. 本轮先回溯的仓库证据

本轮先读取并复用以下已有报告，避免重复已完成的工作：

1. `docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-8-MAC-PHY-TX-SOFTWARE-DIFF-REVIEW-20261207.md`
   - N8-8A-1 已分析 RTL8211F-CG 的 probe/config_init 调用链、PHYCR2、EEE/LPI 和旧版 soft-reset 差异。
   - N8-8F 已将旧版 config_init 尾部 soft reset 定为 C 级候选，而非已确认根因。
   - 已有 N8-01 EEE OFF 对照：关闭 EEE 后 TX 仍然零捕获；EEE/LPI 因此降为 D 级，不应重新作为主线。
   - N8-8F 明确要求：先审查 N8-7 实际补丁 0003、0002、0004；PHY reset sequencing 属于后续软件审查方向，不应直接制作恢复旧 reset 的补丁。

2. `docs/reports/2026-12/PANTHER-X2-PROJECT-A-N9-TX-EXECUTION-DATAFLOW-ROOT-CAUSE-PLAN-20261208.md`
   - N9-P0 以已有证据和源码映射为主，不重新采集硬件数据。
   - 要区分 DMA/descriptor/GMAC 内部状态与最终物理交付，不能把软件完成统计当成 wire-level 发送成功。

3. `docs/reports/2026-12/PANTHER-X2-PROJECT-A-N9-P0-EVIDENCE-LEDGER-AND-TX-OBSERVABILITY-MATRIX-20261208.md`
   - N8-7 已有证据显示 descriptor handoff、Tail、completion/reclaim 和 GMAC TX engine WAIT/XFER 等内部执行状态。
   - 这些证据不能证明 SoC TX pad 有正确电气波形，也不能证明 PHY 输入端收到了帧。
   - 现阶段首个未闭合边界仍在 GMAC 内部 TX engine 之后至 RGMII/PHY/wire 之间。

4. `docs/reports/N12A-N12B-CONFIG-COMPARISON-2026-12-10.md`
   - N12B 使用 Linux 6.18.67，GMAC probe、RTL8211F 绑定、1Gbps/Full carrier 均成功，但 DHCP 未完成。
   - N12A/N12B 的配置来源不同；不能把 6.18.63 N8-7 的旧运行样本直接等同于当前 6.18.67 镜像。
   - 本轮源码比较使用明确的源码端点；它不替代 N12B 实机镜像身份或运行状态证据。

## 3. 本轮固定源码端点

本轮直接比较的源码端点：

| 角色 | 仓库 | Commit |
|---|---|---|
| 旧版源码对照 | `unifreq/linux-6.1.y` | `6bfd4a956d896a21b0228d089a21e11b39df0d17` |
| 当前故障版本源码 | `unifreq/linux-6.18.y` | `116c075440db2f06884aa105a3246ae2b7d6aa87` |

重点文件：
- 旧版：`drivers/net/phy/realtek.c`
- 6.18：`drivers/net/phy/realtek/realtek_main.c`
- 旧版：`drivers/net/ethernet/stmicro/stmmac/stmmac_mdio.c`
- 6.18：`drivers/net/ethernet/stmicro/stmmac/stmmac_mdio.c`
- 两版通用 PHY 生命周期：`drivers/net/phy/phy_device.c`

**重要身份限制：** 上表是本轮 6.1.169 与 6.18.67 的源码比较端点，不代表已证明 6.1.116 黄金基线实际镜像就是该 6.1.169 源码。N8-8 已记录 6.1.116 的 exact Image/build commit 与 patch stack 尚未闭环；不得把源码相似或相邻版本提升为历史运行镜像身份确认。N8-8 对照中使用的 6.1.116 源码端点为 `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`，其 exact Image 对应关系仍须保留身份缺口。

## 4. 已确认的 PHY 初始化行为差异

### 4.1 PHY 识别与实际分支

Panther 历史记录的 PHY ID 为 `0x001cc916`，MDIO 地址 0，接口模式为 RGMII。该 ID 对应普通 RTL8211F-CG 分支，不是 RTL8211F-VD 变体。

6.18 的普通 RTL8211F 初始化路径可概括为：

1. PHY driver probe；
2. phylib attach 时进入 `phy_init_hw()`；
3. `phy_init_hw()` deassert PHY reset，然后调用 PHY driver `config_init()`；
4. RTL8211F `config_init()` 依次执行 ALDPS、RGMII delay、CLKOUT、LED 和 PHY EEE 相关 helper；
5. Panther DTS 未设置 `realtek,aldps-enable`、`realtek,clkout-disable`、`realtek,led-data` 等可选属性，因此相关可选分支不命中；RGMII 模式下 PHY 内部 TX/RX delay 配置为 0；
6. 6.18 的 PHY EEE helper 对 page `0x0a43`、reg `0x19` 的 PHYCR2 bit5 执行 mask-clear。

以上为源码调用路径确认；不等于已经读回 Panther 当前 PHY 的最终寄存器状态。

### 4.2 旧版 config_init 尾部的软件复位

旧版 RTL8211F 普通 CG 路径在恢复缓存的 PHYCR2 CLKOUT_EN 状态后调用：

```c
return genphy_soft_reset(phydev);
```

在 Panther 默认 DTS 条件下，6.18 的 CLKOUT helper 因没有 `realtek,clkout-disable` 属性而直接 no-op；它内部的 `genphy_soft_reset()` 不会执行。因此，旧版 config_init 尾部无条件软件复位，在 Panther 默认配置下没有对应的 6.18 调用。

需要严格区分：
- `phy_init_hw()` 中的 reset deassert，是 PHY 初始化生命周期中的 reset GPIO/复位控制步骤；
- 旧版 `config_init()` 末尾的 `genphy_soft_reset()`，是通过 PHY 通用寄存器触发的额外软件复位；
- 两者不是同一动作，不能因为 6.18 调用了 `phy_init_hw()` 就认为旧版末尾的额外软件复位仍然存在。

### 4.3 上游改动来源

本轮追到的上游提交：

- `0a4355c2b7f8ecd5e61cc262ecdbd4a2cce1ea7e`
- 提交主题：`net: phy: realtek: add dt property to disable CLKOUT clock`

该提交为 RTL8211F 增加 `realtek,clkout-disable` 属性，缓存并按需修改 PHYCR2 CLKOUT_EN。提交说明明确指出：根据 RTL8211F guide，在设置 PHYCR2 对应 bits 后应执行 PHY reset；因此在实际修改 CLKOUT 配置后调用 `genphy_soft_reset()`。

这解释了该复位在新代码中的设计语义：复位是配合 PHYCR2 CLKOUT 配置变更，而不是一个无条件、专为 TX 路径增加的初始化动作。

随后代码演进将复位放在 CLKOUT 确实需要修改的分支中。对 Panther 当前默认 DTS 而言，CLKOUT disable 分支不命中，所以新版本不执行该复位。

## 5. MDIO 注册阶段额外写入的顺序澄清

旧版 STMMAC MDIO 注册路径还包含历史遗留的 PHY 寄存器写入。对这段代码的时序必须准确描述：

1. STMMAC 调用 `of_mdiobus_register()` 注册 MDIO bus；
2. MDIO PHY device 被创建并进入设备模型，Realtek PHY driver 的 probe 路径可在设备注册/匹配时执行；
3. 随后旧版 STMMAC MDIO 注册函数继续执行其额外 MDIO 写操作，包括选择 page `0x0a43`、写 reg `0x19` 值 `0x1801`、恢复 page 0，以及写 BMCR `0x8000`；
4. 后续 PHY attach/init 路径再执行 `phy_init_hw()` 与 PHY driver `config_init()`。

因此，不能再把这些 STMMAC MDIO 写操作描述为“发生在 PHY driver probe 之前”。旧版 probe 缓存的 PHYCR2 值与随后 STMMAC 写入之间存在先后关系；后续 config_init 可能使用先前缓存状态恢复部分 PHYCR2 配置。

**限制：** 源码能证明驱动发起了这些 MDIO 写调用及其顺序，不能单独证明 PHY 接受了每一笔写入，也不能证明最终寄存器值。该历史通用 STMMAC workaround 并非 RTL8211F 专用路径，N8-8 已对其来源与适用范围作过专项审查；本轮不重开 JL2xx1 workaround 研究。

## 6. 对 TX 故障的解释力

### 已确认事实

- 旧版普通 RTL8211F config_init 路径包含额外 `genphy_soft_reset()`；Panther 默认配置下 6.18 路径不执行该额外复位。
- 6.18 PHY config_init 会清除 PHYCR2 bit5；旧版路径不主动清除该 PHY-mode EEE bit。
- 6.18 PHYCLKOUT disable 是可选属性控制的路径；Panther DTS 未设置该属性。
- Panther 6.18 实机已建立 RTL8211F 1Gbps/Full link；N8-7 的 GMAC TX engine 内部活动已有历史采样。
- N8-01 EEE OFF 对照并未改善 TX 零捕获，因此 EEE/LPI 不应重新升为主要候选。

### 尚未证明

- 没有证据证明缺少旧版末尾软件复位会使 RTL8211F TX 失效。
- 没有当前 6.18.67 启动后 PHYCR2 最终值的本轮读回；历史 N8-6/N8-7 的寄存器快照仅适用于各自对应的镜像和时点，不能自动外推到 N12B。
- 没有 PHY reset 前后完整寄存器序列，也没有证据证明复位后 PHY 的 CLKOUT、RGMII 接收/发送状态发生了对 TX 有决定性的变化。
- 没有 SoC RGMII TX pad 到 PHY 输入端的电气波形证据；但按 N8-8F 当前边界，本项目继续遵循 software-only 审查限制，不以物理测量补救静态证据缺口。

### 候选等级

沿用 N8-8 的证据分级：
- 旧版 config_init 尾部 soft reset 被省略：**C 级**。源码差异存在，但因果机制尚未证明。
- PHY-mode EEE/LPI 管理差异：**D 级**。N8-01 EEE OFF 对照已显示关闭 EEE 不改善 TX。
- WOL PME event clear：**D 级**。普通 TX 路径无直接关联。
- 可选 CLKOUT、ALDPS、LED、resume-only 分支：按 Panther 当前设备树和冷启动路径不命中或无直接证据，不作为当前 TX 根因候选。

**本轮没有找到 A 级或 B 级软件根因，不能据此提出恢复旧版无条件 PHY reset 的补丁。**

## 7. 本轮结论与后续工作边界

1. 本轮进一步确认了旧版额外 PHY soft reset 与 6.18 条件化 CLKOUT 配置之间的关系，并追到其上游设计来源。
2. 该复位的上游语义是“修改 PHYCR2 CLKOUT bits 后执行 reset”，不是“每次启动都必须为 TX 执行 reset”。Panther 默认未请求关闭 CLKOUT，因此 6.18 不执行该分支与上游设计一致。
3. 这项差异仍保留为 C 级 sequencing mismatch，但没有证据证明它导致当前 TX 故障。
4. 本轮对 MDIO 注册阶段的顺序描述作了更正：PHY device 注册/probe 与 STMMAC 后续额外 MDIO 写入的先后不能颠倒；源码调用不等于 PHY 最终寄存器状态。
5. 不建议现在恢复旧版无条件软复位、不建议改 PHYCR2、不建议改 CLKOUT/EEE/RGMII delay，也不建议为验证该猜想而单独构建试验镜像。
6. 按 N8-8F 已定顺序，下一项源码审查仍应优先核对 N8-7 实际 patch 0003（powerup/powerdown 与 runtime-PM ownership），然后才是 patch 0002、0004。不要因本轮再次看到 PHY soft-reset 差异而改变既定优先级。
7. 所有后续工作继续只读复用既有报告、固定源码、patch、构建记录与历史日志；未经单独授权，不操作设备、不写寄存器、不构建、不写卡、不重复既有测试。

## 8. 证据状态摘要

| 项目 | 状态 | 说明 |
|---|---|---|
| Panther PHY ID / 普通 RTL8211F-CG 分支 | 历史实机已验证 | `0x001cc916`，MDIO 0 |
| 6.18 config_init helper 顺序 | 源码确认 | 固定 6.18.67 源码端点 |
| 默认 DTS 下 CLKOUT disable 分支不命中 | DTS + 源码确认 | 未设置 `realtek,clkout-disable` |
| 旧版 config_init 末尾 soft reset | 源码确认 | 旧版 RTL8211F 分支 |
| 6.18 默认路径不执行该额外 soft reset | 源码 + DTS 条件确认 | 不等于 PHY 没有其他 reset/deassert |
| 上游提交的 reset 设计语义 | 提交说明确认 | PHYCR2 CLKOUT bits 修改后 reset |
| 旧版 MDIO 写入相对 PHY probe 的顺序 | 源码调用顺序确认 | 不证明 PHY 接受写入或最终状态 |
| 软复位差异导致 TX 故障 | 未验证 | 保持 C 级，不是根因 |
| 6.18.67 N12B 的最终 PHYCR2 状态 | 未知 | 本轮不访问设备 |
| GMAC 到 PHY 的最终物理交付 | 未闭合 | 沿用 N8/N9 证据边界 |

---
报告类型：只读源码与历史报告复核  
报告日期：2026-12-10  
根因状态：未确认（software-only review）
