# Panther X2 RK3566 NPU PVTPLL rate 配置表核查（2026-12-17）

## 1. 结论

已从 Panther X2 当前 JP-TvBox FIT 内嵌的活动 BL31（`atf-2`）恢复 NPU rate-set 配置表，并将用户此前指定的七组十六进制值与固件写寄存器路径对应起来。

**关键勘误：`0xb3 / 0xdb / 0xfb / 0x00` 不是 OPP 电压值、`opp-supported-hw`、PVTM/NVMEM bin selector，也不是应写进 DTS generic OPP 节点的属性。它们是 BL31 内部 NPU rate/config 表中的寄存器配置字节，由 BL31 在 SCMI NPU rate-set 路径中写入 `GRF_NPUPVTPLL_CON0`。**

因此：
- DTS 的 OPP 表仍只描述频率（`opp-hz`）和 regulator 电压（`opp-microvolt`）等 Linux OPP 属性。
- 这些十六进制配置由活动 BL31 的 rate-set 实现按目标频率自动选择，不能复制为 `opp-supported-hw` 或 `opp-microvolt`。
- 频率档位仍须与固件支持的频率匹配。固件 SCMI rate list 包含 100–1200 MHz（每 100 MHz 一档）；因此 300 MHz 是明确支持值，297 MHz 不能视为 300 MHz 的等价写法。

本轮仅做已有固件二进制与文档的静态核查；不修改 overlay、驱动、固件或设备状态，不发送 SCMI RATE_SET。

## 2. 固件数据来源与位置

审计对象：
- 当前 Panther X2 JP-TvBox FIT：`docs/research-assets/bootloader/panther-x2/JP-TvBox-U-Boot/u-boot.itb`
- FIT SHA256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`
- `atf-2` load address：`0x68000`
- `atf-2` SHA256：`0965dc802219fc88189a8b9c30a76866e21b5b6078a1fd768b385b0c9278f7bd`

NPU rate/config table：
- `atf-2.bin` 文件偏移：`0x48e0–0x49a0`
- 运行地址：`0x6c8e0–0x6c9a0`
- 每项步长：`0x20` bytes
- 每项的配置字段位于 `+0x1c`
- BL31 rate-set 核心会按输入目标频率查找对应配置项。

这张内部 rate/config table 与 SCMI 描述记录指向的 12 项可用频率表是不同的数据结构：SCMI rate list 用于向 Linux 枚举名义可请求频率；内部 rate/config table 则供 BL31 rate-set 路径选择 PVTPLL 配置。内部表的 8 个频率 key 为 1000、900、800、700、600、400、300、200 MHz，另有一个终止项。

## 3. 用户指定频率与固件配置值

| 目标频率 | BL31 内部配置值 | 寄存器配置解释 |
|---:|---:|---|
| 1000 MHz（保留 OPP 节点但初始禁用） | `0xb3` | PVTPLL ring-length selector = 22；oscillator enable/start 置位 |
| 900 MHz | `0xb3` | PVTPLL ring-length selector = 22；oscillator enable/start 置位 |
| 800 MHz | `0xb3` | PVTPLL ring-length selector = 22；oscillator enable/start 置位 |
| 700 MHz | `0xdb` | PVTPLL ring-length selector = 27；oscillator enable/start 置位 |
| 600 MHz | `0xfb` | PVTPLL ring-length selector = 31；oscillator enable/start 置位 |
| 400 MHz | `0x00` | 清除该配置字节；oscillator enable/start 不置位 |
| 300 MHz | `0x00` | 清除该配置字节；oscillator enable/start 不置位 |
| 200 MHz | `0x00` | 清除该配置字节；oscillator enable/start 不置位 |

按 RK3568 TRM 对 `GRF_NPUPVTPLL_CON0` 的字段定义：
- bit 7:3：PVTPLL ring-length selector；
- bit 2：PVTPLL output polarity；
- bit 1：oscillator enable；
- bit 0：PVTPLL start；
- bit 10:8：oscillator ring selection；
- bit 31:16：低 16 位逐 bit 写使能。

例如：
- `0xb3 & 0xf8 = 0xb0`，selector 字段值为 22；bit1/bit0 均为 1。
- `0xdb & 0xf8 = 0xd8`，selector 字段值为 27；bit1/bit0 均为 1。
- `0xfb & 0xf8 = 0xf8`，selector 字段值为 31；bit1/bit0 均为 1。
- `0x00` 不使能 oscillator，也不启动 PVTPLL。

这里的 22/27/31 是寄存器 selector 字段值，不将其直接等同于延迟单元数量；TRM 对该字段的编码说明存在宽度/枚举表述不完全一致之处，不在本报告中外推物理 cell 数。

## 4. BL31 写寄存器路径

活动 BL31 的 NPU SCMI ops 表已经静态闭环：
- NPU SCMI clock ID：2（描述表第三项，名称 `clk_scmi_npu`）。
- set_rate callback wrapper：BL31 VA `0x5e3a8`。
- rate-set 核心：BL31 VA `0x5e2d4`。
- 核心直接写入：
  - CRU `0xfdd2011c`（NPU CLKSEL_CON7）；
  - GRF `0xfdc60740`（`GRF_NPUPVTPLL_CON0`，GRF base + offset `0x0740`）。

对 GRF 配置字段的写入采用 Rockchip GRF 高 16 位 write-enable 机制：
1. 先写 `0xffff0000`，使低 16 位各字段可写并清除原配置；
2. 再将目标配置值与 `0xffff0000` 组合写入同一寄存器，即 `0xffff0000 | config`。

这说明配置值由固件 rate-set 内部直接消费，不需要也不应该由 Linux DTS 把这些字节传给 generic OPP。

## 5. 297 MHz 与 300 MHz：BL31 请求/读回路径已静态闭环

Firefly/Rockchip RK3568 BSP DTS 中存在一个值得保留的写法：OPP 节点名为 `opp-300000000`，但 `opp-hz` 写为 297000000。它与 Panther 当前候选 overlay 的 297 MHz 选择相符。

NB 6.1.194 的 Linux SCMI clock provider 对离散频率请求原样传递 rate，不会将 297 MHz 自动改写成 300 MHz。活动 BL31 rate-set 核心对内部配置表采用精确频率 key 匹配；未命中时才按 `ceil(1,188,000,000 / requested_rate) - 1` 计算 divider。

对 297 MHz：
- 不命中 BL31 内部表精确 key，进入 divider fallback。
- `ceil(1,188,000,000 / 297,000,000) - 1 = 3`，因此写入 divider 3。
- 活动 BL31 getter `0x5e29c` 读取 CRU `0xfdd2011c` 的低 4 位分频字段 `D`，返回 `floor(1,188,000,000 / (D + 1))`。
- divider 3 对应读回 `297,000,000 Hz`。所以 297 MHz 的请求值、fallback divider 和 getter 算法读回值在静态路径上精确一致。

对 300 MHz：
- 命中内部表精确 key，配置字节为 `0x00`。
- 精确匹配分支不会执行未命中时的 fallback divider 写入；因此不能将 fallback 公式套用到 300 MHz，也不能仅凭表中有 300 MHz 精确项就推断 getter 一定返回 300 MHz。getter 结果可能取决于请求前 CRU divider 状态。

因此当前证据支持的结论是：
- 297 MHz 是有明确 BL31 请求/读回算法依据的有效候选，当前应保留。
- 300 MHz 与 297 MHz 不是等价请求；300 MHz 精确项的行为不能替代 297 MHz fallback 的读回闭环。
- 以上为静态反汇编结论，不代表实机已发送 RATE_SET、验证 CRU 写入、观察真实频率或验证 NPU 稳定性。

## 6. 对当前 NB 6.1.194 generic OPP 方案的影响

当前迁移版 RKNPU 驱动使用 Linux generic OPP/devfreq：
- regulator 名称：`rknpu`（DT 对应 `vdd_npu`）；
- devfreq clock 名称：`scmi_clk`；
- OPP 通过 `devm_pm_opp_of_add_table()` 解析标准 `opp-hz` / `opp-microvolt`；
- 当前迁移版未调用 Rockchip 私有 PVTM/NVMEM OPP selector helper。

这是合理的职责分层：Linux generic OPP 决定目标频率和所需 regulator 电压；SCMI 请求把目标频率交给活动 BL31；BL31 再按自己的内部 rate/config table 编程 NPU PVTPLL/CRU。

因此，前一份 CI/DTBO 报告中“DTBO 没有体现七档标记值”的表述需要更正：**DTBO 不应包含这些十六进制值。** 真正需要对齐的是 OPP 频率节点与固件可接受频率，以及每档电压设计与 Panther X2 regulator 能力。

Run #177 DTBO 仍有实际频率表差异：
- 当前有 200、297、400、600、700、800 MHz；
- 缺少 900 MHz；
- 297 MHz 不在 SCMI 名义离散频率列表中，但 Linux SCMI provider 会原样传递请求，BL31 fallback/getter 静态路径明确对应 297 MHz；因此保留 297 MHz 是有依据的候选，不把它标成 300 MHz 等价频点。

本轮不决定每档 `opp-microvolt` 的最终值，也不把固件内部 PVTPLL 配置字节当作电压安全证据。

## 7. 已验证 / 未验证边界

| 项目 | 状态 |
|---|---|
| 活动 FIT / `atf-2` payload 完整性 | 已由既有 FIT 审计验证 |
| NPU SCMI clock ID = 2 | 已静态闭环，并与历史只读 RATE_GET 请求一致 |
| BL31 内部 rate/config table 位置、stride、字段偏移 | 已从既有二进制分析恢复 |
| 七个用户指定频率对应的配置字节 | 已从 BL31 table 对应项核对 |
| BL31 对 `GRF_NPUPVTPLL_CON0` 的写入 | 已由反汇编路径确认 |
| 高 16 位 write-enable 机制 | 与 RK3568 TRM 一致 |
| Linux generic OPP 对这些配置字节的消费 | 不消费；它们不属于 OPP binding |
| Panther X2 实际 SCMI RATE_SET 结果 | 未验证；本轮没有发送写请求 |
| NPU PVTPLL 实际起振、频率精度及稳定性 | 未验证 |
| 各 OPP 电压与实际 NPU rail 动态电压 | 未验证 |
| 真实推理负载下的 DVFS、功耗、温度与稳定性 | 未验证 |

## 8. 后续最小步骤

1. 把这些 hex 保留在固件审计记录中，不写入 DTS OPP 属性。
2. 当前运行档位继续按 200/297（或 300）/400/600/700/800/900 MHz 收敛；1000 MHz OPP 节点保留，但初始设置 `status = "disabled"`，不纳入当前运行档位。
3. 1000 MHz 在 BL31 内部表中有精确项（配置字节 `0xb3`），但固件表项存在不等于 Panther X2 已验证可运行，不能据此启用。
4. 297 MHz 的 SCMI 请求传递、BL31 fallback divider 和 getter 读回算法已完成静态闭环；保留 297 MHz 候选。实机 RATE_SET/读回仍未验证，不在本阶段执行。
5. 另行依据 regulator/供电证据收敛 `opp-microvolt`，不从 PVTPLL config byte 推导电压；当前参考 L0 候选表和 Panther `vdd_npu` regulator 约束，见同目录 NB 6.1.194 RKNPU DTBO CI 审计报告。
6. 最终 DTS/overlay 改动完成后再运行一次针对性 overlay CI；不重跑已经通过的模块编译。
7. 在用户明确授权前，不发送 RATE_SET、不加载模块、不应用 overlay、不在 Panther 实机执行调频。

## 9. 参考

- 项目已有 BL31 审计：`docs/PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md`
- 项目已有 NPU clock/power path 审计：`docs/PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`
- RK3568 TRM Part 1，`GRF_NPUPVTPLL_CON0`，offset `0x0740`，PDF page 403：https://dl.radxa.com/rock3/docs/hw/datasheet/Rockchip%20RK3568%20TRM%20Part1%20V1.1-20210301.pdf#page=403
- RK3568 TRM register summary：`GRF_NPUPVTPLL_CON0` offset `0x0740`，说明为 NPU PVTM control register。
