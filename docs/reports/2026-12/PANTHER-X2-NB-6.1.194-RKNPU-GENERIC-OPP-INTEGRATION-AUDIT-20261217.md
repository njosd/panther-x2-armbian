# Panther X2 NB 6.1.194 RKNPU generic OPP integration audit（2026-12-17）

## 1. 本报告修正的关键边界

上一份 Rockchip BSP OPP helper 研究确认了官方 vendor helper 的 PVTM/NVMEM 分档与 fallback 机制。但当前 Panther NB 6.1.194 的迁移版 RKNPU 驱动**明确移除了 Rockchip 私有 OPP helper**，而且 NB 内核源码中不存在 `drivers/soc/rockchip/rockchip_opp_select.c`。

因此，不能把上一份报告中的 Rockchip PVTM helper 执行流程直接套到当前 Panther NB 6.1.194 驱动上。

当前实现采用标准 Linux OPP/devfreq API。对于本项目当前目标，OPP 的电压选择机制更简单：generic OPP parser 直接使用普通 `opp-microvolt`；`opp-microvolt-L0/L1/L2/L3` 不会被自动选择。

## 2. 固定源码与构建证据

### NB kernel

- Repository: `unifreq/linux-6.1.y`
- Commit: `617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Release: `6.1.194-legacy-rockchip64`
- `drivers/opp/of.c` Blob SHA: `fbaa88c47b2ddc25dc99855c403786217454c8d1`
- `drivers/soc/rockchip/` 目录内容中没有 `rockchip_opp_select.c`。
- NB 6.1.194 的 `drivers/opp/of.c` 保留标准属性解析：若 OPP table 未设置 prop_name，或命名属性不存在，则查找普通 `opp-microvolt`。

### RKNPU driver

- Repository: `njosd/rknpu-module`
- Branch snapshot: `work/migrate-panther-rknpu-patches-20261217`
- `src/rknpu_devfreq.c` Blob SHA: `69137cb6dd1042a0699330ea025945037a774555`
- `src/rknpu_drv.c` Blob SHA: `e53fe40d64fc7587bf511097df43a4f2a8ebdb08`

驱动文件头注释明确说明：为主线/out-of-tree 模块重写时移除了 Rockchip 私有 helper，包括 `rockchip_opp_select`、`rockchip_system_monitor`、`rockchip_ipa` 等。

NB 6.1.194 的模块构建验证见 Panther 仓库 `docs/RKNPU-DRIVER-REPOSITORY-BOUNDARY.md`：Run `49985799206`，`rknpu_devfreq.o` 已编译并链接进 `rknpu.ko`。这是 compile/link 证据，不代表 devfreq 已在实机运行。

## 3. 当前驱动实际 OPP 初始化方式

`rknpu_devfreq_init()` 顺序调用：

1. `devm_pm_opp_set_regulators(dev, { "rknpu", NULL })`
2. `devm_pm_opp_set_clkname(dev, "scmi_clk")`
3. `devm_pm_opp_of_add_table(dev)`

因此：
- 电压由 OPP framework 管理的 regulator 名称为 `rknpu`，对应 DT 的 `rknpu-supply = <&vdd_npu>`。
- 频率由名称为 `scmi_clk` 的设备时钟控制；它是 NPU clocks 列表中的 SCMI 时钟，不是本地 CRU `clk_npu`。
- 驱动没有调用 `rockchip_init_opp_table()` 或 `rockchip_of_get_pvtm_sel()`。
- 驱动没有读取 `core_pvtm`、`npu_leakage`、`mbist-vmin`、`npu_opp_info` 来选择 L0–L3。
- 当前实现不具备 Rockchip BSP 的 PVTM/NVMEM 动态电压分档行为。

`npu_devfreq_target()` 通过 `devfreq_recommended_opp()` 获取目标 OPP，再调用 `dev_pm_opp_set_rate(dev, *freq)`。generic OPP framework 根据普通 OPP 电压和 `scmi_clk` 执行频率/电压转换。

## 4. 对官方 RK356x OPP 表的实际解释

如果将 Rockchip 官方 RK356x OPP 节点连同 `opp-microvolt` 和 L0–L3 属性一起移植到当前 NB + 当前迁移版 driver：

- generic OPP parser 使用普通 `opp-microvolt`。
- L0–L3 属性只作为未被当前驱动调用的附加数据，不会因为 DTS 中存在 `rockchip,pvtm-voltage-sel` 就自动生效。
- `rockchip,pvtm-voltage-sel`、`rockchip,max-volt`、`mbist-vmin`、`nvmem-cells` 等 Rockchip 私有属性不会由 generic OPP parser 自动执行其 vendor 语义。
- 普通 `opp-microvolt` 目标值与 Rockchip 官方 RK356x NPU 表的 L0 值相同。因此当前 generic 路径实际上采用官方表的 L0/基础电压列。

官方参考默认目标电压：
| 频率 | generic driver 实际读取的普通 opp-microvolt 目标值 |
|---:|---:|
| 200 MHz | 850 mV |
| 297 MHz | 850 mV |
| 400 MHz | 850 mV |
| 600 MHz | 850 mV |
| 700 MHz | 875 mV |
| 800 MHz | 925 mV |
| 900 MHz | 975 mV |

每个 OPP 的原始三元组还包括 min/max 电压；实际 regulator 请求会由 generic OPP/regulator framework 根据该三元组处理。上述表仅列目标值，不替代完整 DTS 属性。

1 GHz OPP 在 Rockchip 官方 DTS 中默认 disabled，继续保持禁用。

## 5. 当前建议：不移植 Rockchip 私有 PVTM helper

在 Panther NB 6.1.194 现有架构中，优先采用简单且可解释的策略：

1. 使用官方 RK356x NPU OPP 频率档和普通 `opp-microvolt` 目标值。
2. 暂不加入 PVTM selector、L0–L3 动态选择、leakage/MBIST/OTP 私有 helper 移植。
3. 不自行降低默认电压；generic 路径默认采用官方表的 L0 电压列，属于相对保守的芯片分档选择。
4. 首轮验证最高频率限制为 600 MHz；后续 700/800/900 MHz 逐档开放。频率限制应通过 OPP 可用性/表项状态实现，不通过降低电压实现。
5. 1 GHz 保持 disabled。
6. 不把 `rockchip,max-volt` 当成 generic OPP framework 会自动执行的限制；应通过每个 OPP 的标准电压三元组和 Panther regulator 实际约束表达。
7. 不移植 Rockchip 私有 helper，除非未来明确需要芯片分档节能优化，并单独证明所需 NVMEM/PVTM 数据、测量路径及目标内核兼容性。

这条路径接受暂时使用比部分芯片实际所需更高的电压，以换取无需依赖未知分档数据的简单性。它仍然不是板级电压安全认证；必须先确认 Panther `vdd_npu` 实际 regulator 绑定和电源轨能力，并在受控验证中观察真实电压/频率行为。

## 6. 动态频率控制仍有一个独立门槛

当前驱动把 OPP clock name 指向 `scmi_clk`。因此，OPP 表存在且成功解析，只能证明 Linux 有频率/电压档位描述；不能证明 SCMI firmware 能按目标频率成功执行。

此前 Panther 只读 CCF 记录显示：
- 本地 `clk_npu` 当前 parent 为 NPLL 路径；
- SCMI `clk_scmi_npu` 是独立时钟对象；
- BL31 SCMI NPU `set_status` callback 为 no-op success；
- SCMI `set_rate` 的 NPU 路径存在源码实现，但 Panther 实机 rate change 尚未验证。

所以后续仍须单独审查 SCMI NPU `set_rate` 是否真实改变 NPU 工作频率、与本地 CRU 时钟/门控是否兼容，以及 OPP 电压先后顺序是否满足要求。不得因 OPP 表解析成功就认定 DVFS 已经可用。

## 7. 状态

| 项目 | 状态 |
|---|---|
| NB 6.1.194 无 Rockchip OPP selector helper | 已静态核对 |
| 迁移版 RKNPU driver 移除 Rockchip 私有 OPP helper | 已静态核对 |
| 当前 driver 使用 `rknpu` regulator + `scmi_clk` + generic OPP | 已静态核对 |
| generic OPP 直接使用普通 `opp-microvolt` | 已静态核对 |
| 官方普通电压列与 L0 目标值相同 | 已由官方 RK356x DTS 核对 |
| Panther NPU DT/OPP 最终表 | 未制作 |
| Panther regulator 实际动态电压 | 未验证 |
| SCMI NPU set_rate 实机行为 | 未验证 |
| devfreq 实机运行及负载频率切换 | 未验证 |

## 8. 下一步

下一步只需完成 OPP/时钟 DT 的最小静态集成设计：
- 以官方 RK356x NPU OPP 表为基础，仅保留标准 generic OPP 必需属性；
- 普通 `opp-microvolt` 使用官方默认/L0 目标值及完整 min/max 三元组；
- 先规划 600 MHz 首轮上限和更高频率的分阶段开放；
- 保持 `scmi_clk` 与本地 CRU clock 关系独立，不额外增加 PVTPLL parent 改动；
- 与 Panther X2 已有 `vdd_npu` 供电范围做静态匹配。

本轮没有修改 DTS、overlay、driver 或 CI，没有生成可运行版本，也没有操作 Panther 实机。
