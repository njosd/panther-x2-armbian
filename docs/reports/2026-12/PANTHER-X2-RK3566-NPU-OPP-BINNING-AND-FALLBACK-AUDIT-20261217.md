# Panther X2 RK3566 NPU OPP 分档与回退机制源码核对（2026-12-17）

## 1. 范围与结论

本轮只核对 Rockchip 官方 BSP 的 OPP 分档 helper 与 Linux OPP 框架电压解析，不修改 DTS/overlay/驱动/CI，不生成可运行版本，不对 Panther 实机执行任何调频或供电操作。

核心结论：Rockchip BSP 在选择分档电压属性失败或属性不存在时，Linux OPP parser 会回退查找普通 `opp-microvolt`。RK356x 官方 NPU OPP 表为每个可用频率同时提供普通 `opp-microvolt` 和 L0–L3 分档属性；普通属性的目标电压与 L0 相同。因此，在该官方表和对应 helper 语义下，未取得 PVTM 分档时会采用基础/L0 电压列，而不是误用更低的 L2/L3 电压。

这是源码回退语义，不是 Panther X2 实际 OTP 数据、实际电压或稳定性的实机验证。并且必须先确认 Panther 当前目标内核的 helper 与此 Rockchip BSP 版本一致。

## 2. 固定参考源码

Rockchip 官方 BSP：
- Repository: `rockchip-linux/kernel`
- Commit: `f8b9431ee38ed561650be7092ab93f564598daa9`
- `drivers/soc/rockchip/rockchip_opp_select.c`
- `drivers/opp/of.c`
- `arch/arm64/boot/dts/rockchip/rk3568.dtsi`

链接：
- https://github.com/rockchip-linux/kernel/blob/f8b9431ee38ed561650be7092ab93f564598daa9/drivers/soc/rockchip/rockchip_opp_select.c
- https://github.com/rockchip-linux/kernel/blob/f8b9431ee38ed561650be7092ab93f564598daa9/drivers/opp/of.c
- https://github.com/rockchip-linux/kernel/blob/f8b9431ee38ed561650be7092ab93f564598daa9/arch/arm64/boot/dts/rockchip/rk3568.dtsi

## 3. PVTM 选择流程

`rockchip_init_opp_table()` 的关键步骤：
1. 初始 `bin=-EINVAL`、`process=-EINVAL`、`volt_sel=-EINVAL`。
2. 如果平台 `info->data->get_soc_info` 存在，则读取 SoC bin/process 信息。
3. 调用 `rockchip_get_scale_volt_sel()`。
4. PVTM 路径调用 `rockchip_of_get_pvtm_sel()`。
5. 取得有效 selector 后，`rockchip_set_opp_prop_name()` 将其转换成 OPP 属性后缀（例如 `L0`–`L3`，或带 process 的 `P<n>-L<n>`）。
6. 调用 `dev_pm_opp_of_add_table()` 解析 OPP。

RK356x NPU OPP 表声明 `nvmem-cells` 中的 `core_pvtm`，并设置 `rockchip,pvtm-ch = <0 5>`。

`rockchip_get_pvtm()` 首先尝试读取 NVMEM cell `pvtm`。如果读到非零 u16 值，则乘以 10 后作为 PVTM 值。若 NVMEM 读取没有得到有效值，helper 再尝试通过硬件测量取得 PVTM。

硬件测量分支需要 `rockchip,pvtm-freq`、`rockchip,pvtm-volt`、`rockchip,pvtm-sample-time`、`rockchip,pvtm-ref-temp`、`rockchip,pvtm-temp-prop`、thermal-zone 等配置。RK356x NPU OPP 表当前摘录只提供 `rockchip,pvtm-ch`，没有这组完整测量参数。因此，若 NPU 的 `core_pvtm` NVMEM 值缺失/无效，不能假定该 DTS 配置能够成功转为硬件 PVTM 测量；该路径可能返回非正值并不选择 PVTM selector。

`rockchip_get_sel()` 按表中各行的 min 阈值顺序选取最后一个满足 `value >= min` 的 selector；实现中没有用每行的 max 字段做上界比较。RK356x 表从 0 开始并以递增阈值覆盖更高值。该实现细节应在复核目标内核 helper 时保留，不要把它简化成严格的 min/max 区间检查。

## 4. OPP 电压属性回退（关键）

`rockchip_set_opp_prop_name()`：
- process 和 voltage selector 均有效时，设置 `P<n>-L<n>`；
- 只有 process 有效时，设置 `P<n>`；
- 只有 voltage selector 有效时，设置 `L<n>`；
- 两者都无效时，不设置 prop_name。

Linux `drivers/opp/of.c:opp_parse_supplies()`：
1. 若 OPP table 有 prop_name，先找 `opp-microvolt-<prop_name>`。
2. 如果该属性不存在，再找普通 `opp-microvolt`。
3. 只有普通属性也不存在且 regulator OPP 需要电压时，才报错。

因此：
- PVTM selector 无效、process 也无效：不设置 prop_name，解析普通 `opp-microvolt`。
- PVTM selector 无效、process 有效：先找 `opp-microvolt-P<n>`；若不存在，仍回退普通 `opp-microvolt`。
- PVTM selector 有效：先找对应分档属性；若缺失，也会回退普通 `opp-microvolt`。

这不是推测，而是上述固定 BSP 的 `rockchip_set_opp_prop_name()` 与 OPP parser `opp_parse_supplies()` 源码直接规定的行为。

## 5. 为什么普通 opp-microvolt 是保守回退

RK356x 官方 NPU OPP 表的普通属性和 L0 值一致：

| 频率 | 普通 opp-microvolt | L0 | L1 | L2 | L3 |
|---:|---:|---:|---:|---:|---:|
| 200 MHz | 850 mV | — | — | — | — |
| 297 MHz | 850 mV | — | — | — | — |
| 400 MHz | 850 mV | — | — | — | — |
| 600 MHz | 850 mV | — | — | — | — |
| 700 MHz | 875 mV | 875 mV | 850 mV | 850 mV | 850 mV |
| 800 MHz | 925 mV | 925 mV | 900 mV | 875 mV | 875 mV |
| 900 MHz | 975 mV | 975 mV | 950 mV | 925 mV | 900 mV |

1 GHz OPP 在该 DTS 中默认 disabled，不纳入上述候选频率。

因此，若 PVTM selector 没有成功取得，普通属性对应的是官方表中较高的 L0 目标电压列，而不是较低的 L1/L2/L3。对本项目而言，这是一条值得保留的自然 fallback，优于自行添加不明来源的“保守电压”。

仍需注意：L0/默认列是 Rockchip SoC 级 BSP 参考值，并不自动证明 Panther X2 的板级供电、PMIC 动态能力、温度条件或任意频率都已安全。

## 6. 其他 NVMEM 调整项

同一 helper 还包含：

- `rockchip_adjust_opp_by_mbist_vmin()`：读取 `mbist-vmin` NVMEM index，再从 DTS 的 `mbist-vmin` 数组取对应 Vmin；对低于 Vmin 的可用 OPP 提高目标电压和最小电压。读取失败或 index 为 0 时直接不做调整。
- `rockchip_adjust_opp_by_otp()`：读取结构化 `opp-info`；读取失败或 volt 为 0 时不做调整；有效时仅对 OTP min/max 频率范围内的 OPP 增加电压，并限制在该 OPP 的 u_volt_max 内。
- `rockchip_adjust_opp_by_irdrop()`：应用可选板级 IR-drop 修正并受 `rockchip,max-volt` 限制。

这些机制不可混为 PVTM selector。需要分别核对 Panther X2 NVMEM cell 的定义、实际读取内容和目标内核 helper 的执行情况。当前没有取得 Panther 实机 NVMEM 数据，也没有验证这些分支在 Panther 上执行。

## 7. 对 Panther X2 的当前决策

1. 继续采用 Rockchip 官方 RK356x NPU OPP 表作为候选基线；不自创电压曲线。
2. 保留普通 `opp-microvolt` 属性，因为它是校准 selector 不可用时的自然回退，也是官方 L0 电压列。
3. 保留 1 GHz disabled。
4. 不把 PVTM 缺失解释为“只会性能下降”；本表下它会使用基础/L0 电压。频率上限仍应由初始验证策略限制，而不是通过故意降低电压来限频。
5. 不增加人为固定电压补丁，不手动设置 SCMI rate，不恢复 devfreq。
6. 在任何 OPP 表进入候选 overlay 前，先确认 Panther 实际目标内核的 `rockchip_opp_select.c`、`drivers/opp/of.c` 与此参考实现的差异，特别是属性后缀、NVMEM 读取失败路径和 OPP parser fallback。
7. 后续另行静态确认 RKNPU 驱动调用 helper 时传入的 regulator name、`rockchip_opp_info` data 和 `get_soc_info` 回调；不要只凭 SoC 通用 helper 推断 NPU 实际一定执行了所有校准分支。

## 8. 状态表

| 项目 | 状态 |
|---|---|
| Rockchip BSP PVTM/NVMEM selector 逻辑 | 已源码核对 |
| Rockchip BSP 无 selector 时的 OPP 属性回退 | 已源码核对 |
| 普通电压属性等于 L0 列 | 已由 RK356x DTS 核对 |
| Panther X2 实际 core_pvtm / mbist-vmin / opp-info 内容 | 未验证 |
| Panther 目标 NB 6.1.194 helper 与参考 BSP 等价性 | 待核对 |
| RKNPU 实际 helper 调用参数和 SoC data 回调 | 待核对 |
| Panther NPU rail 动态电压及频率稳定性 | 未验证 |
| OPP overlay / devfreq / 实机调频 | 未实施 |

## 9. 下一步（保持范围）

下一步只对固定 Panther 目标内核源码做定点比对：
- `drivers/soc/rockchip/rockchip_opp_select.c` 是否存在、与官方参考实现有哪些差异；
- `drivers/opp/of.c` 的属性回退逻辑是否一致；
- RKNPU devfreq 调用 `rockchip_init_opp_table()` 时传入的 info/regulator 参数和 SoC callback；
- RK3566 的 SoC data 是否会设置 process/bin，以及 NPU OPP 表是否存在对应 `P<n>` / `P<n>-L<n>` 属性。

不扩展到其他设备/电源域，不改代码，不生成可运行版本。
