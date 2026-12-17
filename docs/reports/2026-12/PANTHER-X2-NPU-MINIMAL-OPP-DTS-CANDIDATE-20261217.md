# Panther X2 最小 NPU generic OPP DTS 候选（2026-12-17）

## 1. 本轮范围

基于当前 NB 6.1.194 + 已迁移 generic RKNPU driver，新增一个仅供审查的 Panther X2 DTS overlay 候选：

- 候选文件：`dts/panther-x2-rknpu-opp-candidate.dts`
- 本轮只增加 NPU device node、NPU power-domain 子节点和 generic OPP 表。
- 不修改驱动、内核、BL31、运行设备或既有服务。
- 不应用 overlay，不加载模块，不发送 SCMI RATE_SET / CONFIG_SET。

## 2. OPP 表决策

按用户确认，将 BL31 NPU 频率表中存在的七档全部纳入候选 OPP：

| 频率 | BL31 配置值 | 普通 opp-microvolt 目标值 | 电压依据 |
|---:|---:|---:|---|
| 200 MHz | 0x00 | 850 mV | Rockchip 官方 RK356x OPP |
| 300 MHz | 0x00 | 850 mV | 暂按官方 297 MHz 及相邻档 850 mV 推定，待核实 |
| 400 MHz | 0x00 | 850 mV | Rockchip 官方 RK356x OPP |
| 600 MHz | 0xfb | 850 mV | Rockchip 官方 RK356x OPP |
| 700 MHz | 0xdb | 875 mV | Rockchip 官方 RK356x OPP 普通/L0 列 |
| 800 MHz | 0xb3 | 925 mV | Rockchip 官方 RK356x OPP 普通/L0 列 |
| 900 MHz | 0xb3 | 975 mV | Rockchip 官方 RK356x OPP 普通/L0 列 |

DTS 三元组暂采用目标/最小值相同、最大值 1000 mV 的形式；具体目标值沿用 Rockchip 官方 RK356x BSP 普通 `opp-microvolt`（即 L0）列。generic OPP 候选不引入 Rockchip 私有 L0–L3 / PVTM / NVMEM selector，因此不会自动执行芯片分档电压选择。

300 MHz 是 BL31 firmware rate table 中的明确频点，但 Rockchip 官方 RK356x DTS 使用 297 MHz 而非 300 MHz。当前 850 mV 是依据官方 297 MHz 及相邻 200/300/400/600/700/800/900 MHz 档位的普通电压作出的候选推定，不是官方 300 MHz OPP 直接数据，必须单独标注并在启用前核实。

七档均先作为候选表项纳入；这不代表七档已通过 Panther X2 板级供电、实际 SCMI 输出频率或负载稳定性验证。
## 3. 时钟与供电连接

NPU node 时钟顺序：

1. `<&scmi_clk 2>`，命名 `scmi_clk`，供 generic OPP 的 set_rate 路径使用。
2. `<&cru CLK_NPU>`，命名 `clk`。
3. `<&cru ACLK_NPU>`，命名 `aclk`。
4. `<&cru HCLK_NPU>`，命名 `hclk`。

SCMI NPU clock ID 2 已由活动 BL31 描述表与实机 CLOCK_RATE_GET 记录交叉确认。

本轮刻意删除候选上游 overlay 中的：

- `assigned-clocks = <&cru CLK_NPU>`
- `assigned-clock-rates = <600000000>`

这两项设置作用于本地 CRU `CLK_NPU`，不是 SCMI NPU clock rate 请求；而且当前 live CCF 的 `clk_npu` parent 是 NPLL 路径，不能在 parent/SCMI 与本地 CCF 关系尚未闭环时强制设置。

供电继续使用 `rknpu-supply = <&vdd_npu>`。基础 Panther DTB 已有 DCDC_REG4 / `vdd_npu`，并已声明 regulator-always-on 与 regulator-boot-on；候选不重复添加 always-on 属性。

## 4. 保留和排除项

保留：

- Panther X2 已存在的 `power`、`cru`、`scmi_clk`、`qos_npu`、`vdd_npu` 符号引用。
- RK3568 NPU power-domain ID 6。
- PRE clocks：ACLK_NPU_PRE、HCLK_NPU_PRE、PCLK_NPU_PRE。
- 原板级中断号与 reset 资源。
- `interrupt-names = "npu_irq"`。

本轮不加入：

- NPU IOMMU 节点或 `iommus` 引用。
- bus-npu / PVTM / 额外 regulator。
- `mem-supply`。
- Rockchip PVTM / NVMEM / L0-L3 私有 OPP 属性。
- 本地 CRU parent 或 assigned rate 设置。
- 对基础 `vdd_npu` regulator 的重复属性覆盖。

## 5. 静态审查结果

已由仓库现有审计记录确认：

- 基础 Panther X2 DTB 提供所需的 `power`、`cru`、`scmi_clk`、`qos_npu`、`vdd_npu` symbols。
- SCMI NPU clock ID 为 2。
- generic driver 以 `rknpu` regulator 名称和 `scmi_clk` clock 名称初始化 OPP。
- 固定 NB 6.1.194 的 generic OPP 在升频时先调 regulator、后调 clock；降频时先调 clock、后降 regulator。
- 固定 NB 6.1 SCMI clock provider 对离散频率的 round_rate 直接返回请求频率。
- 基础 DTS 已设置 `vdd_npu` always-on / boot-on，候选无需重复设置。

已完成真实基础 DTB 上的 overlay 离线验证：

- CI run：`50027409092`，commit `b50544d59532ef551940ce2c7376c3e847b4c21d`，结果 success。
- 基础 DTB artifact：run `50021439963` 产物 `rk3566-panther-x2.baseline.dtb`，为 NB 6.1.194 固定源码提交 `617de09a01778f2dd32faab2a3dc2630bded7eeb` 的 Panther X2 DTS 构建结果。
- CPP、DTC overlay 编译、OPP/SCMI 静态断言、`fdtoverlay` 应用和合并后 DTS 断言全部通过。
- 原三档版本的合并 DTB 中确认 NPU 节点、power-domain 6、SCMI clock ID 2、本地 CRU clocks、regulator supply 和 200/400/600 MHz OPP。此记录中的 CI run/artifact 仅对应原三档版本，不可作为本次七档修订的验证证据。
- 原三档版本合并后 NPU OPP 电压属性实际反编译为 `<0xcf850 0xcf850 0xf4240>`，即 850000 / 850000 / 1000000 µV。七档版本尚未重新生成合并 DTB。
- 基础 DTB 的 `vdd_npu` regulator 声明范围为 500000–1350000 µV，初始电压 900000 µV；候选 OPP 请求范围 850000–1000000 µV 落在 DTS 声明约束内。这是设备树约束静态匹配，不是 PMIC 实际输出电压或调压成功的实机证据。
- 合并产物 artifact ID `17101624098`，SHA256 `68fc66d2dbe2ae2578507e9d89920a8af66c9b3e3d15aa885edc2f60a32c7bae`。

与原始基础 DTS 的反编译文本比较时，除新增的 NPU OPP 表、NPU 节点、power-domain 6 和对应 symbols 外，DTC 输出还存在字符串列表的序列化格式差异（例如 NUL 分隔字符串显示为逗号分隔字符串）；这属于反编译文本表示差异，不是对原设备属性的修改。基础根节点原有 `interrupt-parent`，合并后的 NPU 节点继承该根属性。overlay 单独编译时出现的 `Missing interrupt-parent` warning 来自 fragment 编译上下文；最终合并树中根属性存在。

此前两轮 CI 失败均为验证脚本断言格式/范围错误，不是 overlay 编译或合并失败。当前检查已修正为匹配 DTC 反编译后的 64-bit cell 表示，并将 `assigned-clock-rates` 检查限定在 NPU 节点内。

## 7. Linux OPP → SCMI 静态调用链（NB 6.1.194）

核对固定源码提交 `617de09a01778f2dd32faab2a3dc2630bded7eeb`：

1. `drivers/opp/core.c` 的 `dev_pm_opp_set_rate()` 先对 OPP clock 调用 `clk_round_rate()`，再按目标频率查找 OPP。
2. `drivers/clk/clk-scmi.c` 的 `scmi_clk_round_rate()` 对 `rate_discrete` 时直接返回请求值。因此 200/300/400/600/700/800/900 MHz 不会在此层被自动改成其他频率。
3. OPP core 的 `_set_opp()` 在升频时先配置 regulator，再配置 clock；降频时先配置 clock，再降低 regulator。
4. 单 clock OPP 配置最终调用 `clk_set_rate()`。
5. SCMI clock provider 的 `scmi_clk_set_rate()` 调用 SCMI protocol `rate_set()`。
6. `drivers/firmware/arm_scmi/clock.c` 的 `scmi_clock_rate_set()` 组装 `CLOCK_RATE_SET` 消息，写入 clock ID 与 64-bit 目标频率，再经 SCMI transport 发送。

源码入口：
- [OPP core](https://github.com/unifreq/linux-6.1.y/blob/617de09a01778f2dd32faab2a3dc2630bded7eeb/drivers/opp/core.c)
- [SCMI clock provider](https://github.com/unifreq/linux-6.1.y/blob/617de09a01778f2dd32faab2a3dc2630bded7eeb/drivers/clk/clk-scmi.c)
- [SCMI clock protocol](https://github.com/unifreq/linux-6.1.y/blob/617de09a01778f2dd32faab2a3dc2630bded7eeb/drivers/firmware/arm_scmi/clock.c)

边界说明：

- 以上确认的是 Linux OPP/CCF/SCMI 框架层调用路径，不是实机调用记录。
- SCMI `CLOCK_RATE_SET` 返回成功只代表协议事务成功；实际运行频率仍需独立 `CLOCK_RATE_GET` 读回或可信硬件观测确认。
- SCMI provider 的 `recalc_rate` 使用 `CLOCK_RATE_GET` 读回频率。
- BL31 侧此前已静态定位 NPU RATE_SET 配置代码会写 CRU NPU clock config 与 GRF PVTPLL config；Linux 发起后是否实际命中该 handler、硬件频率是否变化仍未实机验证。
- `CLOCK_CONFIG_SET` enable/disable 路径不能作为本轮动态调频成功的替代证据；BL31 对应 set_status 为 no-op success 的既有结论仍然有效。
- generic RKNPU 驱动的静态 OPP 调用入口已在迁移仓库当前分支复核：`rknpu_devfreq_init()` 配置 `rknpu` regulator、`scmi_clk` 和 OPP table；`npu_devfreq_target()` 调用 `dev_pm_opp_set_rate()`。这只证明代码路径存在，不证明 probe 初始化成功或运行时 devfreq 已工作。
- `rknpu_devfreq_init()` 先读取 SCMI clock 当前值并通过 `devfreq_recommended_opp()` 选择初始 OPP（helper 会把频率指针调整到可用 OPP，例如 594 MHz 向上匹配 600 MHz）；注册 devfreq 后，驱动再次 `clk_get_rate()`，并将 `current_freq`、`previous_freq`、`last_status.current_frequency` 重置为实际报告值。因此 594 MHz 当前读数不会被永久覆盖为 600 MHz；后续目标 600 MHz 与当前 594 MHz 不同，会进入 `dev_pm_opp_set_rate()`。这是静态代码推演，尚无运行时 devfreq trace。
- PMIC 对 850 mV 三元组的实际约束、NPU 实际负载稳定性仍未验证。

## 8. 当前结论

原三档候选已完成离线 CPP/DTC 编译和真实 NB 6.1.194 基础 DTB overlay 合并验证。2026-12-17 七档修订目前仅更新了候选 DTS 和文档，尚未重新 CPP/DTC 编译或合并真实基础 DTB；仍是审查候选，不是可部署版本。

已验证（仅原三档版本）：overlay 可编译、可应用、合并后关键 NPU/OPP/clock/power 属性存在。七档修订：尚未验证编译与合并。
未验证：PMIC 电压可接受性、generic RKNPU driver 运行时是否按预期触发 OPP、SCMI RATE_SET 实机调用及硬件真实频率变化。

七档修订后的下一步：先对该 DTS 重新执行 CPP/DTC、应用到固定 NB 6.1.194 基础 DTB，并检查合并后七个 OPP 节点及各档电压；不改驱动、不向实机发送 SCMI 写操作。

## 9. 七档 OPP 候选修订（2026-12-17）

根据 BL31 payload 中 NPU rate table 的静态解析，将原三档候选扩展为七档。固件表记录为：900 MHz/0xb3、800 MHz/0xb3、700 MHz/0xdb、600 MHz/0xfb、400 MHz/0x00、300 MHz/0x00、200 MHz/0x00。配置值目前仅按原始表值记录，未解码为具体 GRF bit-field 含义。

电压采用 Rockchip 官方 RK356x NPU OPP 普通/L0 列：200/400/600 MHz 为 850 mV，700 MHz 为 875 mV，800 MHz 为 925 mV，900 MHz 为 975 mV。300 MHz 固件档在官方 DTS 中没有同频 OPP，暂按 850 mV 候选值处理（参考官方 297 MHz 及相邻频点），不得标记为已验证官方电压值。

状态边界：
- 已静态发现：BL31 rate table 含七档频率及对应原始配置值。
- 已有来源：Rockchip 官方 RK356x OPP 的 200/400/600/700/800/900 MHz 普通/L0 电压列。
- 推定候选：300 MHz 使用 850 mV。
- 未验证：Panther X2 各档真实 NPU rail 电压、PMIC 瞬态能力、SCMI RATE_SET 后的真实输出频率、GRF 配置字段含义及负载稳定性。
- 本次仅更新审查候选 DTS/文档，不应用 overlay、不恢复实机 devfreq、不发送 SCMI 写操作。
## 10. GRF_NPUPVTPLL_CON0 手册核对（2026-12-17）

Rockchip RK3568 TRM Part 1 Rev 1.1 §3.7.2 将 `GRF_NPUPVTPLL_CON0` 定义为 SYS_GRF offset `0x0740`，列出以下字段：

| 位 | 手册字段 |
|---:|---|
| 31:16 | write_enable（低 16 位逐 bit 写使能） |
| 15 | reserved |
| 14:11 | PVTPLL clock divider count |
| 10:8 | oscillator ring selection |
| 7:3 | ring length selection |
| 2 | output polarity |
| 1 | oscillator enable |
| 0 | PVTPLL start |

这确认了 NPU PVTPLL 控制寄存器及字段布局，但**还不能直接把 BL31 表中的 0xb3 / 0xdb / 0xfb 当作该寄存器的完整写入值或按低 8 位直接解释**：必须先由经过校准的 BL31 指令映射确认写入前的掩码、移位、write-enable 组合和实际寄存器写入值。尤其手册对 ring length 的编码描述与字段宽度文字存在不完全一致之处，不能仅凭表面位宽反推这些固件 flag 的含义。

因此本轮只增加一项已验证静态证据：NPU PVTPLL register offset 与字段定义已从 Rockchip TRM 找到；BL31 flag 到寄存器字段的精确映射仍未闭环。参考：Rockchip RK3568 TRM Part 1 Rev 1.1，§3.7.2，GRF_NPUPVTPLL_CON0，PDF page 403（文档印刷页码）。https://dl.radxa.com/rock3/docs/hw/datasheet/Rockchip%20RK3568%20TRM%20Part1%20V1.1-20210301.pdf

本轮未向实机读取或写入 GRF，也未执行 SCMI RATE_SET。