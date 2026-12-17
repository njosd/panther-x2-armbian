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

作为兼容性参考，公开的 Rockchip/Armbian RKNPU driver 使用 `rockchip,rk3568-rknpu` / `rockchip,rknpu` 匹配，并以 `devm_clk_bulk_get_all()` 获取设备节点 clocks；其频率查询读取 clock list 的第一个时钟。因此候选把 SCMI clock 放在 clocks 列表首位，与该参考实现的预期顺序一致。该参考源码不是本次固定 Linux commit 的组成部分，也不替代项目已转移出去的驱动适配工作。

## OPP / 动态调频结论

- 候选中的 `npu-opp-table` 目前是空表，属于刻意保留的结构占位；它不能提供可用的 OPP 列表，不能据此宣称 devfreq 动态调频已经具备条件。
- 参考 RK356x vendor DTS 的 NPU OPP 表不仅包含频率、电压点，还包含 silicon binning、NVMEM、PVTM、电压修正等平台数据。该表的 OPP 条目和电压值没有直接复制到 Panther 候选。
- Panther X2 的 SoC/板级供电、NVMEM/PVT 数据路径及实际 driver OPP parser 尚未在本任务中完成逐项确认。未确认前不填入频率/电压，不设置 `assigned-clock-rates`。
- 参考 RKNPU devfreq 实现通过 `dev_pm_opp_set_rate()` 执行 OPP 切换；这说明有效 OPP 表是动态调频链路的必要输入，但具体驱动实现仍以项目当前选定版本为准。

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
