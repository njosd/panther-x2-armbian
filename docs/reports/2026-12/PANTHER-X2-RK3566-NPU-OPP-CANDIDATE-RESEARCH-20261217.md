# Panther X2 RK3566 NPU OPP 候选数据研究（2026-12-17）

## 1. 结论

未找到 Panther X2 板级原厂专属 NPU OPP 表，但已找到 Rockchip 官方 BSP 的 RK3568 NPU OPP 定义。RK3566/RK3568 使用同一代单核 RKNPU，且该表属于 RK356x SoC 级定义，可作为 Panther X2 的高可信候选来源；它仍不是 Panther X2 板级电气参数的直接证明。

本记录只形成候选数据与验证边界：
- 不修改 Panther DTS/DTB、overlay、驱动或 CI。
- 不生成可部署/可运行版本。
- 不启用 devfreq，不执行 SCMI rate/config 写操作。
- OPP 候选必须与 Panther X2 的 regulator、NVMEM/PVTM 分档和实际时钟控制路径一起审查。

## 2. Rockchip 官方 BSP 来源

来源：
- Repository: https://github.com/rockchip-linux/kernel
- Commit: `f8b9431ee38ed561650be7092ab93f564598daa9`
- File: `arch/arm64/boot/dts/rockchip/rk3568.dtsi`
- Commit message: `arm64: dts: rockchip: rk3568: support adjust opp-table by otp`

该提交明确加入 NPU OPP 的 OTP/NVMEM 分档输入、PVTM 选择、最大电压限制及低温电压调整。设备树中的 NPU 节点初始分配本地 CLK_NPU 为 600 MHz；NPU OPP 表最高 1 GHz 档标记为 disabled。

RK3566/RK3568 同属 RK356x，使用同一代单核 RKNPU；因此可将该 SoC 级表作为 RK3566 参考，但不能据此声称它是 Panther X2 板级验证值。

## 3. 官方 BSP NPU OPP 数据

以下为官方 BSP 的频率和电压（单位 mV）。L0–L3 为该表中的分档电压：

| 频率 | 默认 opp-microvolt | L0 | L1 | L2 | L3 | 状态 |
|---:|---:|---:|---:|---:|---:|---|
| 200 MHz | 850 | — | — | — | — | enabled |
| 297 MHz | 850 | — | — | — | — | enabled |
| 400 MHz | 850 | — | — | — | — | enabled |
| 600 MHz | 850 | — | — | — | — | enabled |
| 700 MHz | 875 | 875 | 850 | 850 | 850 | enabled |
| 800 MHz | 925 | 925 | 900 | 875 | 875 | enabled |
| 900 MHz | 975 | 975 | 950 | 925 | 900 | enabled |
| 1000 MHz | 1000 | 1000 | 975 | 950 | 925 | disabled |

每个 `opp-microvolt` 实际以三元组表示（目标/最小/最大），表中简写其目标值。NPU OPP table 另含：
- `rockchip,max-volt = <1000000>`
- NVMEM inputs: `npu_leakage`、`core_pvtm`、`mbist_vmin`、`npu_opp_info`
- `rockchip,pvtm-voltage-sel` 分档阈值
- 0–1000 MHz 的低温电压补偿规则（+50 mV，受 max-volt 限制）
- 1 GHz OPP 默认 disabled

不得把 L0–L3 电压误认为不同板卡型号；它们是芯片分档/校准路径的一部分。

## 4. Panther X2 现有静态证据

仓库既有 `docs/BSP-SOURCE-AUDIT.md` 第 12 节记录：
- Panther X2 `vdd_npu` 声明范围 500 mV–1.35 V，初始电压 900 mV。
- NPU OPP 的名义电压范围在该 regulator 的 DTS 声明范围内。
- NPU bus OPP 由 `vdd_logic` 供电，相关声明范围也覆盖其名义电压。
- 这是 DTS 静态范围比较，不证明实际 PCB rail 电压、负载能力、纹波、瞬态响应或 regulator 调压行为。
- Panther X2 SoC DTSI 中相关 NVMEM cell phandle 存在；实际 OTP/eFuse 内容及驱动分档结果仍未完成实机确认。

RK3566 datasheet 的 VDD_NPU recommended operating condition 为 0.81 V minimum、0.9 V typical；绝对最大值表列为 1.2 V。绝对最大值不是建议工作电压，不能用来推导 OPP。

## 5. 候选策略（尚未批准为运行配置）

建议以 Rockchip BSP 原表作为候选基线，不自行重造电压曲线：
1. 保留官方 200/297/400/600/700/800/900 MHz 频率档及其 L0–L3/NVMEM/PVTM 选择机制，前提是 Panther X2 实际 OTP/NVMEM 读取和 OPP helper 路径确认正确。
2. 1 GHz 继续 disabled，不作为本轮目标。
3. 首轮动态频率验证建议先把最高档限制在 600 MHz；稳定后再按 700、800 MHz 逐档放开。900 MHz 留作后续性能验证，不作为初始验收条件。
4. 若 NVMEM/PVTM 分档不可用，不得擅自套用其他芯片分档；应采用明确标注的保守 fallback，并先确认 OPP helper 的实际 fallback 语义。
5. 不以提高电压解决尚未查明的时钟/复位/IRQ/任务超时问题。

“保守”应优先体现为较低的最高频率和渐进验证，而不是把电压任意压低。欠压不只会降频，也可能导致计算错误、超时或系统不稳定。

## 6. 与当前 Panther X2 动态频率问题的边界

仓库 `docs/PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md` 已记录：
- 实机只读 CCF 显示 `clk_npu` 当前 parent 为 `clk_npu_pre_ndft`，其上游为 NPLL 路径。
- `clk_scmi_npu` 报告约 594 MHz，但 prepare/enable 计数为 0。
- 当前 candidate driver build 使用 `RKNPU_NO_DEVFREQ`，devfreq 路径被 stub 掉。
- SCMI NPU rate set 尚无实机写入验证；候选 overlay 中 `npu_pvtpll_out` parent 名称与固定内核 clock provider 的命名仍有待厘清。

因此，OPP 表有数据并不代表动态调频已经可用。恢复 devfreq 前，必须先厘清 OPP helper 的电压分档行为、`scmi_clk` 与本地 CRU `CLK_NPU` 的 rate/parent 关系，以及 Panther X2 的实际 regulator 约束。

## 7. 状态

| 项目 | 状态 |
|---|---|
| Rockchip 官方 RK356x/RK3568 BSP OPP 数据 | 已找到，源码静态确认 |
| RK3566 作为同代单核 RKNPU 的 SoC 级参考 | 有来源支持 |
| Panther X2 板级专属 OPP 数据 | 未找到 |
| Panther X2 regulator DTS 声明范围 | 已静态核对 |
| Panther X2 实际 NPU rail 动态电压 | 未验证 |
| Panther X2 OTP/NVMEM 分档结果 | 未验证 |
| 动态频率/SCMI rate set | 未验证 |
| 候选 OPP 应用、devfreq 恢复、可运行版本 | 未进行 |

## 8. References

1. Rockchip BSP commit: https://github.com/rockchip-linux/kernel/commit/f8b9431ee38ed561650be7092ab93f564598daa9
2. Rockchip BSP DTS: https://github.com/rockchip-linux/kernel/blob/f8b9431ee38ed561650be7092ab93f564598daa9/arch/arm64/boot/dts/rockchip/rk3568.dtsi
3. RK3566 datasheet Rev 1.1 recommended operating conditions: https://www.rocktech.com.hk/wp-content/uploads/sbc-datasheet/Rockchip%20RK3566%20Datasheet%20V1.1-20210305.pdf
4. Existing project audit: `docs/BSP-SOURCE-AUDIT.md` §12
5. Existing project clock audit: `docs/PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`
