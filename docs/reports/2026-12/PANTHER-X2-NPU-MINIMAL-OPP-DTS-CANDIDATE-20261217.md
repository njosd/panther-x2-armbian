# Panther X2 最小 NPU generic OPP DTS 候选（2026-12-17）

## 1. 本轮范围

基于当前 NB 6.1.194 + 已迁移 generic RKNPU driver，新增一个仅供审查的 Panther X2 DTS overlay 候选：

- 候选文件：`dts/panther-x2-rknpu-opp-candidate.dts`
- 本轮只增加 NPU device node、NPU power-domain 子节点和 generic OPP 表。
- 不修改驱动、内核、BL31、运行设备或既有服务。
- 不应用 overlay，不加载模块，不发送 SCMI RATE_SET / CONFIG_SET。

## 2. OPP 表决策

首轮仅列出 200 / 400 / 600 MHz 三档：

| 频率 | opp-microvolt |
|---:|---:|
| 200 MHz | <850000 850000 1000000> |
| 400 MHz | <850000 850000 1000000> |
| 600 MHz | <850000 850000 1000000> |

普通 `opp-microvolt` 三元组沿用已审计 Rockchip RK356x 官方表中的普通电压列，不引入 L0–L3 / PVTM / NVMEM 私有选择机制。generic OPP parser 使用普通属性。

未加入 297 MHz：活动 Panther BL31 SCMI NPU 描述表报告离散频率 100 MHz 递增，包含 300 MHz；Linux 6.1 SCMI clock provider 对 discrete clock 的 `round_rate` 直接返回请求值，不会把 297 MHz 自动归整为 300 MHz。297 MHz 与 firmware 描述频点不一致，因此本轮避免该档。200/400/600 MHz 同时出现在 OPP 参考表和 BL31 描述表中。

未加入 700 MHz 及以上频点，首轮上限为 600 MHz。此处仅定义可用 OPP 集合，不代表已验证 600 MHz 实际运行稳定。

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

尚未完成：

- 候选 overlay 的实际 cpp + dtc 编译。
- 对实际基础 DTB 执行 overlay apply。
- 对合并后 DTB 做语义 diff，确认仅新增预期节点/属性。
- regulator 三元组在 Panther PMIC 实际约束下的可接受性确认。
- SCMI NPU CLOCK_RATE_SET 实机验证。
- 本地 CRU / SCMI clock 状态一致性和电源域实机验证。

本轮没有把静态审查等同于编译通过或运行验证。容器当前没有 `dtc`，因此未声称离线编译通过；下一步应在固定 NB 6.1.194 headers/toolchain 的独立 CI job 中执行 cpp/dtc，再做 base DTB overlay apply 和 semantic diff。

## 6. 当前结论

该候选是一个最小、可审查的 DTS 设计，不是可部署版本。首轮 OPP 仅 200/400/600 MHz，普通三元组沿用官方表；SCMI NPU clock 与本地 CRU clock 保持独立，不再强制本地 CLK_NPU 频率或 parent。

下一步只做离线验证，不改驱动，不向设备写入时钟/电源状态。
