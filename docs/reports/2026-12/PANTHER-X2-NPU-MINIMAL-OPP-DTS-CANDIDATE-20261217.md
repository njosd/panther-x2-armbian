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

已完成真实基础 DTB 上的 overlay 离线验证：

- CI run：`50027409092`，commit `b50544d59532ef551940ce2c7376c3e847b4c21d`，结果 success。
- 基础 DTB artifact：run `50021439963` 产物 `rk3566-panther-x2.baseline.dtb`，为 NB 6.1.194 固定源码提交 `617de09a01778f2dd32faab2a3dc2630bded7eeb` 的 Panther X2 DTS 构建结果。
- CPP、DTC overlay 编译、OPP/SCMI 静态断言、`fdtoverlay` 应用和合并后 DTS 断言全部通过。
- 合并 DTB 中确认 NPU 节点、power-domain 6、SCMI clock ID 2、本地 CRU clocks、regulator supply 和 200/400/600 MHz 三档 OPP。
- 合并后 NPU OPP 电压属性实际反编译为 `<0xcf850 0xcf850 0xf4240>`，即 850000 / 850000 / 1000000 µV。
- 基础 DTB 的 `vdd_npu` regulator 声明范围为 500000–1350000 µV，初始电压 900000 µV；候选 OPP 请求范围 850000–1000000 µV 落在 DTS 声明约束内。这是设备树约束静态匹配，不是 PMIC 实际输出电压或调压成功的实机证据。
- 合并产物 artifact ID `17101624098`，SHA256 `68fc66d2dbe2ae2578507e9d89920a8af66c9b3e3d15aa885edc2f60a32c7bae`。

与原始基础 DTS 的反编译文本比较时，除新增的 NPU OPP 表、NPU 节点、power-domain 6 和对应 symbols 外，DTC 输出还存在字符串列表的序列化格式差异（例如 NUL 分隔字符串显示为逗号分隔字符串）；这属于反编译文本表示差异，不是对原设备属性的修改。基础根节点原有 `interrupt-parent`，合并后的 NPU 节点继承该根属性。overlay 单独编译时出现的 `Missing interrupt-parent` warning 来自 fragment 编译上下文；最终合并树中根属性存在。

此前两轮 CI 失败均为验证脚本断言格式/范围错误，不是 overlay 编译或合并失败。当前检查已修正为匹配 DTC 反编译后的 64-bit cell 表示，并将 `assigned-clock-rates` 检查限定在 NPU 节点内。

## 7. Linux OPP → SCMI 静态调用链（NB 6.1.194）

核对固定源码提交 `617de09a01778f2dd32faab2a3dc2630bded7eeb`：

1. `drivers/opp/core.c` 的 `dev_pm_opp_set_rate()` 先对 OPP clock 调用 `clk_round_rate()`，再按目标频率查找 OPP。
2. `drivers/clk/clk-scmi.c` 的 `scmi_clk_round_rate()` 对 `rate_discrete` 时直接返回请求值。因此 200/400/600 MHz 不会在此层被自动改成其他频率。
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

该候选已完成离线 CPP/DTC 编译和真实 NB 6.1.194 基础 DTB overlay 合并验证，可作为继续做静态审查的 DTS 候选；它仍不是可部署版本。

已验证：overlay 可编译、可应用、合并后关键 NPU/OPP/clock/power 属性存在。
未验证：PMIC 电压可接受性、generic RKNPU driver 运行时是否按预期触发 OPP、SCMI RATE_SET 实机调用及硬件真实频率变化。

下一步只继续核对 BL31 RATE_SET 对 Linux 目标频率的处理约束，以及 generic driver OPP 调用入口是否与该 DTS 的 clock/regulator 命名一致；不改驱动、不向实机发送 SCMI 写操作。
