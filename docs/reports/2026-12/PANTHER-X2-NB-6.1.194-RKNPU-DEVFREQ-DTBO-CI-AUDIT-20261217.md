# Panther X2 NB 6.1.194 RKNPU devfreq / DTBO CI 核查（2026-12-17）

## 1. 本轮范围

本轮只核查已完成的 GitHub Actions Run `50048922726`（Job `154290014180`）产物，并同步动态调频当前状态。

- 不重跑内核或模块构建。
- 不在 Panther X2 实机加载模块。
- 不应用 DT overlay，不发送 SCMI RATE_SET / CONFIG_SET。
- 不修改设备时钟、电压、power-domain 或 IOMMU 状态。
- 本报告区分 CI 构建证据、设备树静态证据和未完成的运行时验证。

## 2. Run #177 构建结果

Run：[`50048922726`](https://github.com/njosd/panther-x2-armbian/actions/runs/50048922726)

Job：`154290014180`  
Artifact：`rknpu-migration-panther-nb-6.1.194-build-evidence.zip`（ID `17114380972`）

**CI 已通过：**

- NB `6.1.194-legacy-rockchip64` 下 RKNPU 0.9.8 外部模块完成编译、链接及 modpost，生成 `rknpu.ko`。
- `modinfo` 显示 version `0.9.8`、alias `rockchip-rknpu`、vermagic `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`。
- 未出现此前的 `__stack_chk_guard` undefined 错误。
- overlay DTS 成功编译为 DTBO。
- DTB 构建前后内核配置文件的 mtime、size、SHA256 一致；`CONFIG_STACKPROTECTOR_PER_TASK=y`、`CONFIG_STACKPROTECTOR_STRONG=y` 等配置保持。
- ARM64 per-task stack-canary 参数已传入模块编译：`sp_el0`，offset `1168`。

关键产物摘要：

| 产物 | SHA256 |
|---|---|
| NB 配置（构建阶段前后相同） | `d853cd459a6023875acb62e9f2d706519578f7a8602787ae472f066e4750442b` |
| Panther base DTB | `56512436e5b4edd12534133f7a7464bcf0ea8a9bc1ac4bccd542ab1a56ce1d37` |
| RKNPU overlay DTBO | `44b48d965d1f47a33ab564eb7dc6a4c1ba2d4bdc5174714f0a223c940533eea7` |
| `rknpu.ko` | `7770adb9e16db105c9ae9f6501ff0a23e6d842a4239310426f37d7350b3eb457` |

以上证明 NB 6.1.194 的模块与 overlay 可以通过本轮 CI 构建，不代表它们已在 Panther X2 上运行。

## 3. DTB / DTBO 静态核查

对 Run #177 的 base DTB、DTBO 字符串表及本轮构建使用的 overlay DTS 进行只读核对，得到：

- overlay 增加 NPU power-domain ID 6，domain clocks 为 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`，并引用 `qos_npu`。
- NPU 节点地址为 `0xfde40000`，compatible 为 `rockchip,rk3568-rknpu` / `rockchip,rknpu`，IRQ 为 SPI 151。
- NPU 时钟列表包含 SCMI NPU clock（`SCMI_CLK_NPU=2`）、本地 `CLK_NPU`、`ACLK_NPU`、`HCLK_NPU`；初始本地时钟设置为 600 MHz。
- NPU 节点引用 `power-domains`、`operating-points-v2` 和 `rknpu-supply = <&vdd_npu>`。
- overlay 将 `vdd_npu` 标记为 `regulator-always-on`。
- NPU IOMMU 节点仍为 `disabled`，本轮没有扩大到 IOMMU/DMA 启用。

### OPP 表与本轮目标的差异

Run #177 实际编译出的 DTBO 中包含以下六档（这是已构建产物，不是最终目标表）：

| DTBO 当前表项 | `opp-microvolt` |
|---:|---:|
| 200 MHz | 850 mV |
| 297 MHz | 850 mV |
| 400 MHz | 850 mV |
| 600 MHz | 850 mV |
| 700 MHz | 875 mV |
| 800 MHz | 925 mV |

静态核查确认：**当前产物没有 300 MHz、900 MHz 和 1000 MHz 项；使用的是 297 MHz，而不是 300 MHz。**

### 收敛中的 OPP 电压候选表（非运行配置）

依据前序核查的 Rockchip/Firefly RK356x NPU OPP L0 电压列，当前候选表扩展为八档。1000 MHz 保留节点但明确禁用；它在 Panther X2 BL31 内部表中存在（配置字节 `0xb3`），这只证明固件有对应表项，不证明该频率在本板可稳定运行。

| 频率 | 普通 `opp-microvolt` 三元组（目标 / min / max） | 候选目标值 | 初始状态 |
|---:|---:|---:|---|
| 200 MHz | `<850000 850000 1000000>` | 850 mV | 启用（已确认） |
| 297 MHz | `<850000 850000 1000000>` | 850 mV | 启用；SCMI 请求与 BL31 getter 静态闭环为 297 MHz |
| 400 MHz | `<850000 850000 1000000>` | 850 mV | 启用（已确认） |
| 600 MHz | `<850000 850000 1000000>` | 850 mV | 启用（已确认） |
| 700 MHz | `<875000 875000 1000000>` | 875 mV | 启用（已确认） |
| 800 MHz | `<925000 925000 1000000>` | 925 mV | 启用（已确认） |
| 900 MHz | `<975000 975000 1000000>` | 975 mV | 启用（已确认） |
| **1000 MHz** | **`<1000000 1000000 1000000>`** | **1000 mV** | **保留节点，`status = "disabled"`** |

上述完整三元组与 Rockchip 官方 RK3568 BSP NPU OPP 表一致；前七档普通 `opp-microvolt` 目标值等于其 L0 目标电压。当前迁移版驱动使用 generic OPP，不调用 Rockchip PVTM/NVMEM selector，因此实际读取普通 `opp-microvolt`，不会自动选择 L1/L2/L3。所有电压均是 SoC 级参考候选，不是 Panther X2 实测值或专属验证值。

**启用策略已由用户确认：** 200、297、400、600、700、800、900 MHz 七档全部启用；1000 MHz 节点保留并设置 `status = "disabled"`。这表示完整开放 200–900 MHz 的 OPP 可选范围，不代表 900 MHz 已通过 Panther X2 实机稳定性验证。`assigned-clock-rates = <600000000>` 仍只是本地 CRU `CLK_NPU` 的初始设置，不是 SCMI devfreq 时钟的 600 MHz 上限。

### Linux SCMI clock 对 297 MHz 请求的处理（源码已确认）

固定 NB 内核源码（`unifreq/linux-6.1.y`，commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`）的 `drivers/clk/clk-scmi.c` 显示：

- 对 SCMI 离散频率时钟，`scmi_clk_round_rate()` 直接返回调用方请求的 rate，不按固件公布的离散列表将其改成邻近频点。
- `scmi_clk_set_rate()` 将该 rate 原样传给 SCMI `rate_set()`。
- `scmi_clk_recalc_rate()` 随后通过 SCMI `rate_get()` 重新读取固件报告值。

结合活动 BL31 的 rate-set 静态分析，若 Linux OPP 请求 297 MHz，SCMI 传给 BL31 的请求值就是 297 MHz；不会在 Linux SCMI clock provider 这一层自动改写成 300 MHz。BL31 内部没有 297 MHz 精确 key，因此会走已审计确认的 divider fallback（计算 divider 3）。

### 活动 BL31 getter 的精确换算（原始二进制反汇编）

从本报告所记录的活动 FIT 提取物 `atf-1.bin`（SHA256 `5938a9cdfc82a91694095542f0234a9d624767d04890af9993c5d617ceee64e9`）反汇编函数 `0x5e29c`，确认：

- 读取 CRU `0xfdd2011c`。
- 若 bit 15 置位，直接返回 0。
- 否则读取低 4 位分频字段 `D`，加 1 后作为除数。
- 使用 32-bit 无符号整数除法返回 `1,188,000,000 / (D + 1)`，结果单位为 Hz。

对 297 MHz 请求，BL31 rate-set fallback 计算 `ceil(1,188,000,000 / 297,000,000) - 1 = 3`，写入 divider 3；getter 随后返回 `1,188,000,000 / 4 = 297,000,000 Hz`。因此，**297 MHz 请求、fallback divider 和 getter 读回值在静态代码路径上精确一致**。这闭合了 297 MHz 的请求/读回算法，不代表实机已执行 RATE_SET 或完成运行验证。

300 MHz 则不能简单视为同样闭环：它命中 BL31 精确表项（配置字节 `0x00`），走表项处理分支而不是未命中 fallback 的 divider 计算分支；该精确匹配分支不执行 fallback 中的 CRU divider 写入。因此，300 MHz 的 getter 结果可能取决于请求前 CRU divider 状态，不能仅凭表中存在 300 MHz key 推断 getter 必然返回 300 MHz。

**当前静态结论：保留 297 MHz 作为候选比改成 300 MHz 更有依据。** 297 MHz 路径在 BL31 算法层面具有明确的 297 MHz 读回值；300 MHz 精确表项的配置字节为 0，且不走 divider fallback。仍未验证的内容是实机 RATE_SET 是否接受请求、CRU 写入是否生效、bit 15 状态以及真实运行频率和稳定性。

### Panther X2 的 NPU regulator 板级证据

原厂 Panther X2 DTS 中，RK809 `DCDC_REG4` 定义为 `vdd_npu`，其约束为：

- `regulator-min-microvolt = <500000>`
- `regulator-max-microvolt = <1350000>`
- `regulator-init-microvolt = <900000>`
- `regulator-always-on`、`regulator-boot-on`

来源：[Panther X2 原厂 DTS（rk3566-panther-x2.dts）](https://github.com/Lyric-c/panther-x2/blob/2ceb614fc294b4832268ec3e50716e7e9d3f1e8b/userpatches/kernel/rk35xx-vendor-6.1/dt/rk3566-panther-x2.dts)。

这证明候选电压落在 DTS 声明的 regulator 范围内，且启动初始电压为 900 mV；**不证明 PMIC/电感/PCB 在 NPU 动态负载下的供电能力，也不构成各档电压的 Panther X2 安全性验证。** L0 固定电压表是保守的参考候选，不代表芯片分档已被识别或验证。

**勘误：** 用户指定的 `0xb3 / 0xdb / 0xfb / 0x00` 并非 OPP 节点属性。它们来自 Panther X2 活动 BL31（FIT 内 `atf-2`）内部 NPU rate/config table，按目标频率由 BL31 rate-set 路径选取，并写入 `GRF_NPUPVTPLL_CON0`（`0xfdc60740`）。它们不是 `opp-supported-hw`、电压值或 generic OPP 可消费字段，因此不应写进 DTBO。完整静态核查见 [NPU PVTPLL rate 配置表报告](PANTHER-X2-RK3566-NPU-PVTPLL-RATE-CONFIG-AUDIT-20261217.md)。

当前迁移版驱动使用 Linux generic OPP/devfreq：通过 `devm_pm_opp_set_regulators(..., "rknpu")`、`devm_pm_opp_set_clkname(..., "scmi_clk")` 和 `devm_pm_opp_of_add_table()` 初始化，读取标准 `opp-hz` / `opp-microvolt`。职责分层是：Linux OPP 提供频率与电压；SCMI 将目标频率交给 BL31；BL31 根据内部 rate/config table 配置 NPU PVTPLL/CRU。

**历史产物判定：** Run #177 的 DTBO 仍缺少 900 MHz，不能代表当前已更新的 overlay。当前 overlay 已补齐 900 MHz，并保留 297 MHz：它不命中 BL31 精确表项，但 fallback 写入 divider 3，getter 静态计算读回 297 MHz；因此不需要为了匹配 300 MHz 固件表项而强行改频。300 MHz 精确命中配置字节 `0x00` 的表项，走不同处理分支，不执行 fallback divider 写入，不能仅凭该精确表项推断 getter 会返回 300 MHz。Rockchip vendor DTS 也存在 `opp-300000000` 节点名配 `opp-hz = <297000000>` 的既有写法。十六进制配置字节由 BL31 内部处理，不属于 DTS OPP 表。本轮不直接修改 overlay。

## 4. 动态调频链路现状

| 环节 | 当前证据与状态 |
|---|---|
| RKNPU 0.9.8 devfreq 源码路径 | 已纳入迁移版驱动 |
| NB 6.1.194 模块编译、链接、modpost | **CI 已通过** |
| generic OPP 属性读取路径 | 已静态核对：普通 `opp-microvolt` |
| regulator 名称 | 驱动使用 `rknpu`，DT 对应 `vdd_npu` |
| devfreq 目标时钟 | 驱动使用 `scmi_clk` |
| SCMI NPU clock ID | 静态来源核对为 2 |
| 活动 BL31 NPU SCMI set_rate 实现 | 已由既有固件静态审计闭环到 NPU CRU/PVTPLL rate-set 路径 |
| SCMI rate change 在当前 Panther 固件上的实机效果 | 未验证；本轮没有发送写请求 |
| OPP 电压切换顺序、真实 rail 电压 | 未验证 |
| devfreq governor / 负载触发频率切换 | 未验证 |
| 200–900 MHz 七档 OPP 频率完整接入 | overlay 源码已补齐并启用；尚待针对更新后的 overlay 重新构建 DTBO |
| 高负载稳定性、推理正确性与温度表现 | 未验证 |

此前只读实机观测（2026-12-14）显示 `clk_npu` 当前 parent 位于 NPLL 路径，`clk_scmi_npu` 约 594 MHz，相关 prepare/enable 计数为 0。该只读快照不构成 rate change 证据。

## 5. 当前结论

1. **构建层：已通过。** NB 6.1.194 的 RKNPU 模块与 candidate overlay 均可构建；stack-protector 配置未被 DTB 构建过程改写。
2. **平台描述层：源码配置已补齐。** NPU 节点、power-domain、SCMI/CRU clocks、reset、regulator、OPP 引用均已进入候选 overlay；最新源码已启用 NPU IOMMU 并通过 `iommus` 属性关联，尚待 DTBO 构建验证。
3. **OPP 设计层：策略已收敛，构建待验证。** overlay 源码现已包含 200/297/400/600/700/800/900 MHz 全部启用，以及 1000 MHz 保留但 disabled；Run #177 的旧 DTBO 不包含本次更新，不能当作最终产物。
4. **动态调频运行层：未验证。** 编译成功、OPP 节点存在、BL31 中有 set_rate 实现，均不能代替实机频率切换和电压联动验证。

## 6. 下一步（保持最小范围）

只需围绕当前 OPP 表做定点收敛：

- 已完成 `0xb3 / 0xdb / 0xfb / 0x00` 的 BL31 来源核对：它们是固件内部写入 `GRF_NPUPVTPLL_CON0` 的配置字节，不是 DTS 属性。
- OPP 策略已按用户确认收敛：200/297/400/600/700/800/900 MHz 全部启用，1000 MHz 保留并 disabled；overlay 源码已更新，提交见下方变更记录。297 MHz 保留，不替换为 300 MHz。
- 在 Panther X2 的 regulator 与 SCMI rate 路径静态关系未确认前，不把候选表标记为可部署配置。
- 后续如需重新构建，只针对最终收敛后的 DTS/overlay 变更运行一次对应 CI；不重复本轮已经通过的模块构建验证。

本轮没有修改设备、没有加载模块、没有应用 overlay，也没有触发新的 Actions。


## 勘误记录（2026-12-17）

本报告初版将用户给出的十六进制值暂记为未定语义的“OPP 档位标记”，并将其缺席列为 DTBO 差异。经恢复活动 BL31 的 NPU rate/config table 后，该表述已被更正：这些值属于固件内部 PVTPLL 配置，不应进入 DTS OPP。当前 DTBO 真正需要补齐的是 900 MHz，并按收敛后的 OPP 候选表补入 1000 MHz disabled 节点；297 MHz 保留有其 BL31 fallback/getter 静态依据。电压表仍需单独审查。以本节和 `PANTHER-X2-RK3566-NPU-PVTPLL-RATE-CONFIG-AUDIT-20261217.md` 为准。


## 补充勘误：297 MHz 与 300 MHz 的 BL31 处理（2026-12-17）

后续恢复 BL31 rate-set 完整查表逻辑后，修正本报告中“297 MHz 不能视为 300 MHz 等价写法、应直接改成 300 MHz”的过早结论：

- BL31 内部 rate/config 表包含 300 MHz 精确项，配置字节为 `0x00`。
- 297 MHz 不命中该精确项，但会进入 divider fallback：`ceil(1,188,000,000 / requested_rate) - 1`。
- 297 MHz 不命中精确项，走 fallback 写入 divider 3，getter 静态换算返回 297 MHz。300 MHz 命中精确表项（配置字节 `0x00`），不执行 fallback divider 写入，不能据此认定 getter 返回 300 MHz。
- Rockchip vendor DTS 存在节点名 `opp-300000000`、实际 `opp-hz = <297000000>` 的既有写法。

因此 297 MHz 仍应作为有效候选保留，不在本轮直接替换。完整配置表和回退逻辑见 `PANTHER-X2-RK3566-NPU-PVTPLL-RATE-CONFIG-AUDIT-20261217.md`。


## OPP 启用策略与 overlay 更新（2026-12-17）

用户确认首轮直接开放完整的 200–900 MHz OPP 范围，不采用先限制 600 MHz、再逐档开放的方案：

- 200 / 297 / 400 / 600 / 700 / 800 / 900 MHz：全部启用。
- 1000 MHz：节点保留，`status = "disabled"`。
- overlay 源文件：[rk3566-rknpu-overlay.dts](https://github.com/njosd/rknpu-module/blob/829f4191d9ce37b35e0288ebd2ea7e814ff84b61/dts/rk3566-rknpu-overlay.dts)。
- overlay 仓库提交：`829f4191d9ce37b35e0288ebd2ea7e814ff84b61`（`work/migrate-panther-rknpu-patches-20261217`）。

该变更只更新 OPP 表；没有修改 NPU 节点的时钟、供电、power-domain 或 IOMMU 配置，没有触发 CI，也没有在 Panther X2 实机应用 overlay 或执行调频。后续如需生成可烧录包，应对最终 overlay 统一构建一次；实机验证仍需单独安排，完整开放频率不等于各档已验证稳定。


## NPU IOMMU 启用（2026-12-17）

用户明确要求 NPU IOMMU 必须启用，不能保持关闭。已更新 overlay 源码：

- IOMMU 节点增加标签 `rknpu_mmu`，地址仍为 `0xfde4b000`。
- compatible 保持 `rockchip,rk3568-iommu`，匹配 Linux 6.1.194 的 RK3568 IOMMU v2 操作集；不改成通用 `rockchip,iommu`（该 compatible 对应 v1 操作集）。
- IOMMU 节点状态改为 `okay`。
- NPU 节点新增 `iommus = <&rknpu_mmu>;`，明确建立设备到 IOMMU 的关联。
- IRQ SPI 151、NPU ACLK/HCLK、NPU power-domain 沿用现有板级定义。

overlay 提交：`4de88612f25a47da954dbdb270aceea513286a8d`（`njosd/rknpu-module`，分支 `work/migrate-panther-rknpu-patches-20261217`）。

本次只修改设备树源码，尚未构建新的 DTBO，也未验证 NB 6.1.194 内核配置中 IOMMU 驱动的最终启用状态、实机 IOMMU probe/attach 或 NPU DMA 映射。旧 Run #177 的 DTBO 是修改前产物，其 IOMMU disabled 状态仅描述该历史产物，不代表当前 overlay 源码。
