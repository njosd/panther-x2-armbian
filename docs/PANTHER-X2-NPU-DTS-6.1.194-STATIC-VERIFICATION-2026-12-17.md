# Panther X2 NPU DTS 6.1.194 静态源码核对

日期：2026-12-17

## 核对范围

- Linux：`unifreq/linux-6.1.y`
- 固定 commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Panther DTS 候选：`research/npu/6.1.194/rk3566-panther-x2-npu-candidate.dtsi`
- 本记录仅核对平台 DTS 资源，不修改内核源码、不移植 NPU 驱动、不应用 DTB/overlay。

## 已确认：6.1.194 内核已有底层平台资源

1. `include/dt-bindings/clock/rk3568-cru.h` 定义：
   - `CLK_NPU`、`ACLK_NPU`、`HCLK_NPU`
   - `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`
   - `SRST_A_NPU`、`SRST_H_NPU`
2. `include/dt-bindings/power/rk3568-power.h` 定义 `RK3568_PD_NPU = 6`。
3. `drivers/clk/rockchip/clk-rk3568.c` 已注册 NPU 本地 CRU 时钟树。
4. `drivers/soc/rockchip/pm_domains.c` 的 `rk3568_pm_domains[]` 已包含 NPU domain，ID 6，名称 `npu`。
5. `arch/arm64/boot/dts/rockchip/rk356x-base.dtsi` 已定义 `qos_npu`，但没有创建 NPU power-domain 子节点；Panther X2 的板级 DTS 也没有 NPU 设备节点。
6. Panther X2 板级 DTS 已定义 `vdd_npu` regulator，DCDC_REG4，允许范围 500000–1350000 µV，初始电压 900000 µV。

结论：候选 DTS 补的是 NPU 设备节点及 NPU power-domain 节点，将已有 CRU、PMU、regulator 资源连起来；不是补写底层时钟/电源控制驱动。

## 候选 DTS 的资源引用核对

| 候选引用 | 固定源码核对 |
|---|---|
| `&cru CLK_NPU` | 符号存在 |
| `&cru ACLK_NPU` / `HCLK_NPU` | 符号存在 |
| `ACLK_NPU_PRE` / `HCLK_NPU_PRE` / `PCLK_NPU_PRE` | 符号存在，适合作为 power-domain transition clocks |
| `SRST_A_NPU` / `SRST_H_NPU` | 符号存在 |
| `RK3568_PD_NPU` | ID 6，PM domain driver 有对应实现 |
| `rknpu-supply = <&vdd_npu>` | Panther DTS 中存在 `vdd_npu`；参考 RKNPU driver 通过 regulator 名称 `rknpu` 获取该供电 |
| `&scmi_clk 2` | ID 2 已在 2026-12-14 的 Panther X2 BL31 descriptor 与只读运行数据审计中确认；固定 6.1.194 header 未提供 `SCMI_CLK_NPU` 符号别名 |

### QoS 处理

候选刻意不把 `qos_npu` 关联到 NPU power-domain。6.1.194 的 `rockchip_pmu_save_qos()` 在 power-off 路径读取 `pm_qos` 寄存器；NPU QoS 位于 NPU NoC 后方，断电转换期间不宜假设该寄存器始终可访问。该风险及此前源码审计已记录在 `PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`。保留 QoS 节点本身，不代表必须把它挂到该 domain。

## RKNPU driver 边界

固定的 `unifreq/linux-6.1.y` 6.1.194 源码树中没有 `drivers/rknpu/`，也没有 RKNPU platform driver 源文件。因此本次 CI 只能验证 DTB 编译和静态结构，不能证明该固定内核源码本身会绑定 NPU 设备。

项目当前选定的外置驱动源码位于 `njosd/rknpu-module`，分支 `work/migrate-panther-rknpu-patches-20261217`。该驱动直接匹配 `rockchip,rk3568-rknpu` / `rockchip,rknpu`，通过 `devm_clk_bulk_get_all()` 获取设备节点 clocks，频率读取使用 `clks[0]`。其 devfreq 初始化明确调用 `devm_pm_opp_set_regulators(dev, { "rknpu" })`、`devm_pm_opp_set_clkname(dev, "scmi_clk")` 和 `devm_pm_opp_of_add_table(dev)`；调频目标调用 `dev_pm_opp_set_rate()`。因此当前候选的 compatible、`rknpu-supply`、`clock-names = "scmi_clk"` 及 SCMI clock 首位顺序，与项目当前 driver source 的接口要求相符。该驱动源码属于独立仓库；本任务只作只读接口核对，不修改驱动。

## OPP / 动态调频结论

- 候选中的 `npu-opp-table` 目前是空表，属于刻意保留的结构占位；它不能提供可用的 OPP 列表，不能据此宣称 devfreq 动态调频已经具备条件。
- 参考 RK356x vendor DTS 的 NPU OPP 表包含 `opp-supported-hw`、`opp-microvolt-L0..L3`、NVMEM/PVTM 等扩展字段，不能原样复制到当前项目 driver 分支。
- 当前 `njosd/rknpu-module` 分支只调用 `devm_pm_opp_set_regulators()`、`devm_pm_opp_set_clkname()` 和 `devm_pm_opp_of_add_table()`；没有调用 `devm_pm_opp_set_supported_hw()` 或 `devm_pm_opp_set_prop_name()`。
- 固定 Linux 6.1.194 的 OPP core 明确规定：如果设备未设置 supported-hw，而 OPP 节点带有 `opp-supported-hw`，该 OPP 会被禁用；如果没有设置 prop-name，OPP core 会回退读取普通 `opp-microvolt`，不会选用 `opp-microvolt-L0..L3`。
- 因此，在不修改 driver 的当前范围内，后续 OPP 候选应采用普通 `opp-hz` + `opp-microvolt` 条目，不带 `opp-supported-hw` 和命名电压变体；但频率/电压数值仍须有 Panther X2 对应的硬件/厂商依据，当前不填值。
- 当前 driver 通过 `dev_pm_opp_set_rate()` 执行 OPP 切换；有效且非空的 OPP 表是 devfreq 初始化和动态调频的必要输入。

## 状态

### 已验证
- 固定 Linux 6.1.194 基线 DTB 编译。
- 加入候选 DTSI 后 DTB 编译。
- 候选节点、资源引用、NPU power-domain ID、PRE clocks、QoS 未关联、OPP 未填值及范围约束的 CI 静态检查。
- NPU 本地 CRU clock/reset 符号与 RK3568 NPU power-domain 实现存在。

### 尚未验证
- 候选 DTB 在 Panther X2 上的实际启动和 NPU 设备 probe。
- 目标 RKNPU driver 与当前 DTS 属性/clock list 的最终匹配。
- Panther X2 适用的 OPP 频率、电压、silicon binning/PVTM 数据。
- OPP/devfreq 实际调频、调压及 suspend/resume 恢复。
- NPU PMU power/status/NIU idle/ACK 的硬件状态变化。

## 下一步

只继续核实 Panther X2 可用的 NPU OPP 数据来源及目标 driver 所需的 OPP 表格式；不修改驱动、不应用 overlay、不刷机、不执行任何时钟/电压写操作。


### 当前项目 driver 分支的 OPP 接口补充核对（2026-12-17）

当前外置 driver 分支的 `Kbuild` 已包含 `src/rknpu_devfreq.o`，且没有应用旧的 `RKNPU_NO_DEVFREQ` 禁用补丁。driver probe 路径调用 `rknpu_devfreq_init()`。该函数按顺序设置 regulator、指定 `scmi_clk` 为 OPP 管理时钟、读取 DT 的 OPP table，再根据当前 SCMI clock rate 查找推荐 OPP，最后注册 devfreq device。

由此确认：
- 空的 `npu-opp-table` 不能作为运行时最终配置；`devm_pm_opp_of_add_table()` 需要可用 OPP 条目，随后还要以当前频率成功找到推荐 OPP。
- OPP framework 管理的是 `scmi_clk`，而不是本地 `&cru CLK_NPU`。本地 CRU clock 与 SCMI clock 仍是不同对象。
- 当前候选将 SCMI clock 放在首位并命名为 `scmi_clk`，同时提供 `rknpu-supply`，符合当前 driver OPP 初始化接口。
- 该分支源码编译包含 devfreq object；是否在 NB #44 运行内核实际进入 devfreq 分支，还取决于该内核的 `CONFIG_PM_DEVFREQ` 和设备 probe/runtime 状态，不能以对象编译成功替代运行时验证。
- 当前 driver branch 已经迁移到独立仓库；本记录不重新审计或修改其 A1/A2/A3 生命周期工作。



### OPP core 对 vendor 扩展字段的实际处理

固定 Linux 6.1.194 的 `drivers/opp/of.c` 中，`_opp_is_supported()` 明确规定：若平台没有设置 `opp_table->supported_hw`，但某个 OPP 节点含 `opp-supported-hw`，该 OPP 不启用。当前项目 driver 分支没有设置 supported-hw，因此照搬 RK356x vendor OPP 表会有 OPP 全部不可用的风险。

同一文件的电压解析逻辑只有在 OPP table 设置了 `prop_name` 时才查找 `opp-microvolt-<name>`；否则回退到普通 `opp-microvolt`。当前 driver 没有调用 `devm_pm_opp_set_prop_name()`，所以不应依赖 `opp-microvolt-L0..L3` 的分档选择。

这将 OPP DTS 结构范围收敛为普通 OPP v2 节点；硬件频率/电压数值的来源仍待核实，不从参考 DTS 直接照搬。


## RK3566 参考 OPP 数据交叉比较（2026-12-17）

只读比较了两份独立 RK3566 参考 DTS；它们只能作为候选数据来源线索，不能直接视为 Panther X2 的安全工作点。

| 来源 | OPP 频点 | 普通 `opp-microvolt` 基准值 | 备注 |
|---|---|---|---|
| `cm9vdA/build-linux`，commit `a8d827610502635b9fac0e4011c24e4431bb085e`，`rk3566-ym08.dts` | 200 / 300 / 400 / 600 / 700 / 800 / 900 / 1000 MHz | 850 / 850 / 850 / 875 / 900 / 925 / 975 / 1000 mV | 表内含 L0-L2 命名电压列及 NVMEM/PVTM 扩展；1 GHz 条目标为 disabled |
| `w568w/rknpu-module`，commit `d54da0ea6c2e9fe86b1fef9472a3943dc65edd89`，`rk3566-rknpu-overlay.dts` | 200 / 297 / 400 / 600 / 700 / 800 MHz | 850 / 850 / 850 / 850 / 875 / 925 mV | 简化 OPP overlay；未提供 Panther X2 板级实测依据 |

比较结果：
- 同为 RK3566 参考资料，600 MHz 对应的普通电压分别为 850 mV 和 875 mV；700 MHz 分别为 875 mV 和 900 mV。说明这些值不能当作跨板通用常数。
- 活动 BL31 的 SCMI NPU rate descriptor 列出 100 MHz 至 1.2 GHz 的固件支持频率，但固件可接受的频率不等于 SoC/板级可长期稳定运行的 OPP；参考板甚至把 1 GHz OPP 标为 disabled。
- 当前 driver 的 OPP parser 不启用 `opp-supported-hw`，也不选择 `opp-microvolt-Lx`，所以若采用静态表，必须明确使用普通 `opp-microvolt` 基准值。不能依赖参考表中的 leakage-bin 电压列自动生效。
- Panther X2 板级 DTS 的 `vdd_npu` regulator 范围为 500 mV–1.35 V、初始 900 mV；这只证明 regulator 描述允许该范围，不证明上述任何频率/电压组合对 Panther X2 稳定安全。

**当前结论：** 已找到 RK3566 级别的参考频点和电压范围，但不同板级资料存在差异，尚不足以确定 Panther X2 OPP 表。暂不把任何一份参考表写入候选 DTSI；下一步应优先查找 Panther X2 原厂/同板固件 DTS、NPU bin/PVT 信息或可追溯的板级电压测试依据。
