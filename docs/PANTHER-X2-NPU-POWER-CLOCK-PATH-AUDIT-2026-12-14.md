# Panther X2 RKNPU 电源域与本地时钟路径静态审计

日期：2026-12-14

## 1. 固定源码版本

### Linux

- Repository：`unifreq/linux-6.1.y`
- Commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- `drivers/soc/rockchip/pm_domains.c` SHA：`2697977cf24c30f762e7e3c3bb0028ba1a2b561f`
- `drivers/clk/rockchip/clk-rk3568.c` SHA：`25cf960793648f5861246a9b2b2613b85fa32c43`
- `include/dt-bindings/clock/rk3568-cru.h` SHA：`d29890865150d3c6e371e3fd589116db91c7764e`

### RKNPU candidate

- Repository：`w568w/rknpu-module`
- Commit：`a8792fe6b633f90cf2c6808267cac327537ab4cf`
- `src/rknpu_drv.c` SHA：`81593d703e2aa54b9200adb2b3181c2cc556ca87`
- `dts/rk3566-rknpu-overlay.dts` SHA：`263a8c351e58d01050b0d926544f18986750ee4d`

本节为源码静态审计，没有加载模块、应用 overlay 或操作设备电源/时钟。

## 2. SCMI NPU clock 与本地 CRU clock 是不同对象

上一份活动 BL31 审计已经确认：

- `clk_scmi_npu` 是 SCMI CLOCK ID 2。
- BL31 对应 ops 为 get_rate / set_rate / set_status。
- set_status callback 是 no-op success。
- set_rate callback 可进入 NPU PVTPLL/CRU 配置路径，但未在实机执行。

NB 6.1.194 的 `drivers/clk/rockchip/clk-rk3568.c` 定义的本地时钟树：

- `CLK_NPU_SRC`：composite clock，源选择 NPLL/GPLL，并带本地 gate。
- `CLK_NPU_PRE_NDFT`：mux，parent 为 `clk_npu_src` 或 `dummy`。
- `CLK_NPU`：mux，parent 为 `clk_npu_pre_ndft` 或 `npu_pvtpll_out`，设置了 `CLK_SET_RATE_PARENT`。
- `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`：NPU power-domain 过渡时使用的本地 CRU 时钟。
- `ACLK_NPU`、`HCLK_NPU`：NPU 设备侧本地 gate clocks。
- `CLK_NPU_PVTPLL`：本地 CRU gate，parent 名称为 `clk_npu_pre_ndft`。

寄存器关系：

- `CLK_NPU` mux 位于 `CLKSEL_CON(7)` bit 15。
- `CLK_NPU_SRC` 位于 `CLKSEL_CON(7)`，另有独立 source/divider/gate。
- ACLK/HCLK/PCLK gate 位于 CRU CLKGATE_CON(3) 的不同 bit。

因此，SCMI `clk_scmi_npu` 的 status no-op 不等于本地 CRU ACLK/HCLK gates 或 NPU power-domain 时钟无法控制。SCMI secure clock 和本地 CRU clock tree 必须分开看待。

### 尚需确认的 parent 关系

该内核树中 `npu_pvtpll_out` 仅作为 `CLK_NPU` 的一个 parent 名称出现；未找到同名 clock provider 注册点。SCMI provider 当前注册名称为 `clk_scmi_npu`，并不会自动把它重命名为 `npu_pvtpll_out`。

因此目前不能仅凭 DTS parent 字符串认定本地 `CLK_NPU` 的第二个 parent 已正确连接到 SCMI NPU clock。需要在未修改系统的情况下读取当前 `clk_summary` 中 `clk_npu` 的 parent 关系，或继续核对完整 CCF 注册/alias 路径。不得在此之前尝试切换该 parent。

## 3. Candidate overlay 的时钟与电源域声明

候选 overlay 对 NPU device node 声明：

- `clocks = <&scmi_clk SCMI_CLK_NPU>, <&cru CLK_NPU>, <&cru ACLK_NPU>, <&cru HCLK_NPU>`
- `clock-names = "scmi_clk", "clk", "aclk", "hclk"`
- `assigned-clocks = <&cru CLK_NPU>`
- `assigned-clock-rates = <600000000>`
- `power-domains = <&power RK3568_PD_NPU>`

overlay 在 `&power` 下添加 NPU domain：

- `reg = <RK3568_PD_NPU>`，ID 6。
- domain clocks 为 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`。
- QoS phandle 为 `qos_npu`。

### Overlay 宏定义问题

固定版本 NB kernel 的 `rk3568-cru.h` 定义 `CLK_NPU=35` 等本地 CRU IDs，但没有定义 `SCMI_CLK_NPU`。在固定版本 Linux 仓库中也没有找到该宏定义。候选 overlay 文件本身只 include CRU、GIC、power headers，没有 include 或本地 define `SCMI_CLK_NPU`。

overlay 文件注释给出的 cpp 命令也没有 `-D SCMI_CLK_NPU=2`。因此按其文档命令预处理时，`SCMI_CLK_NPU` 存在未定义标识符风险。其正确数值已由本机运行时和 BL31 descriptor 双重确认是 2；在部署前应由源码显式定义该宏或直接使用经注释的 clock index 2，并对 overlay 做独立编译验证。当前没有修改该候选文件。

此外，`assigned-clock-rates = 600000000` 指向本地 CRU `CLK_NPU`，不是 SCMI `clk_scmi_npu`。它可能触发本地 mux parent 的 rate propagation；不能把这条设置等同于调用 BL31 SCMI NPU set_rate。overlay 尚未应用，因此实际 rate propagation 和 parent 选择都未验证。

## 4. Candidate driver power sequence

固定候选源码的 `rknpu_power_on()` 顺序：

1. enable `vdd` regulator（若存在）。
2. enable `mem` regulator（若存在）。
3. `clk_bulk_prepare_enable(num_clks, clks)`，即启用 overlay 中的四个 device clocks。
4. lock devfreq。
5. 仅当 `multiple_domains` 为 true 时，才单独 resume npu0/npu1/npu2 子设备域；当前 Panther RK3566 配置为 false，因此跳过。
6. `pm_runtime_get_sync(dev)`，请求 NPU device runtime resume；设备若挂入 genpd，这一步触发 power-domain runtime resume。
7. 执行 state_init。

`rknpu_power_off()` 则先 `pm_runtime_put_sync(dev)`，再 disable/unprepare 四个 clocks，最后 disable regulator。

**历史状态勘误（2026-12-17）**：本节此前记载候选构建定义 `RKNPU_NO_DEVFREQ`、排除 devfreq 对象；该结论与当前迁移分支源码不符。复核 `njosd/rknpu-module` 分支 `work/migrate-panther-rknpu-patches-20261217`（HEAD `8aaf4ff5410d0529d663d61a2ce81e4933c3d6db`）确认，`Kbuild` 已包含 `src/rknpu_devfreq.o`，非 FPGA probe 路径调用 `rknpu_devfreq_init()`，目标频率回调通过 `dev_pm_opp_set_rate()` 请求 OPP 切换。probe 未检查 devfreq init 返回值；目前只有编译/链接和静态调用路径证据，devfreq 初始化成功、governor 实际运行及 SCMI 频率切换仍未实机验证。

## 5. NB 6.1.194 genpd 对 NPU domain 的处理

源码 `rk3568_pm_domains[]` 明确有：

```c
[RK3568_PD_NPU] = DOMAIN_RK3568("npu", BIT(1), BIT(2), false)
```

`DOMAIN_RK3568` 宏把 NPU domain 配置为：

- power mask：BIT(1)
- status mask：BIT(1)
- NIU request mask：BIT(2)
- idle mask：BIT(2)
- ACK mask：BIT(2)

NPU domain 的 ID 为 6。故 candidate overlay 添加 `power-domain@6` 与 NB 内核 domain table 对应。

### genpd power-on path

`rockchip_pd_power(pd, true)`：

1. 对 domain clocks 执行 `clk_bulk_enable()`。
2. 通过 PMU 寄存器控制 NPU power bit。
3. 请求 NPU NIU 退出 idle，等待 ACK 和 idle 状态改变。
4. 恢复 QoS。
5. 关闭临时 domain clocks。

domain clocks 来自 overlay 的 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`。

### 重要的错误处理弱点

源码存在两个静态风险：

1. `rockchip_pmu_set_idle_request()` 本身会等待 ACK 和 idle 状态，失败时返回错误；但 `rockchip_pd_power()` 调用它时没有检查返回值。
2. `rockchip_do_pmu_set_power_domain()` 是 void；即使内部等待 power status 超时，它只记录错误，不把失败返回给调用者。

因此 genpd power_on 路径在这两类硬件转换失败时仍可能返回 0。不能把 `pm_runtime_get_sync()` 返回成功或 runtime_status 变为 active 单独当作 NPU 电源域真实上电、NIU 已 de-idle 的充分证据。实机验证时必须独立检查 PMU power/status/idle/ack 状态。

## 6. PM clock 的双重引用

`rockchip_pd_attach_dev()` 会遍历 NPU device node 的全部 clocks，并通过 `pm_clk_create()` / `pm_clk_add_clk()` 加入 PM clock list。Rockchip genpd 设置 `GENPD_FLAG_PM_CLK`，generic PM domain 在设备 runtime resume/suspend 时调用 PM clock resume/suspend。

因此：

- RKNPU driver 手动 `clk_bulk_prepare_enable()` 一次。
- genpd PM clock framework 也会围绕 runtime PM 对 device clocks 做引用管理。
- 这会形成 CCF clock reference count 的多份引用；不等于硬件必然重复开关，但必须把引用生命周期纳入后续验证。
- power-domain 自身的 PRE clocks 是另外一组临时引用。

## 7. 当前结论

### 已由源码确认

- 活动 BL31 的 SCMI NPU set_status 是 no-op success。
- NB 本地 CRU 有独立 NPU source/mux/ACLK/HCLK/PCLK clocks。
- NB genpd 已有 RK3568 NPU domain ID 6 的实现。
- candidate overlay 的 NPU power-domain clock 列表与 NB genpd 的处理方式匹配。
- candidate driver 的上电流程是先 regulator、device clocks，再通过 runtime PM 请求 genpd。
- genpd 会将 device clocks 加入 PM clock framework。
- genpd 的 idle-request 和 power-status 错误存在被上层忽略的风险。

### 尚未验证

- 当前运行 DTB 下 `clk_npu` 实际选择的 parent。
- `npu_pvtpll_out` 与 `clk_scmi_npu` 是否存在未被当前源码检索覆盖的 alias/provider 关系。
- overlay 预处理/编译能否通过（当前 `SCMI_CLK_NPU` 宏存在静态未定义风险）。
- NPU power bit、status bit、NIU idle/ACK 在 Panther 实机的状态变化。
- NPU 寄存器访问、DMA/IOMMU 和实际推理。

## 8. 下一步

下一步先只读确认当前运行系统的 CCF parent 关系与 PMU NPU domain 状态，不应用 overlay、不加载模块、不执行 rate/config writes。随后对 candidate overlay 做离线预处理/编译检查，先解决宏定义和 parent 关系问题，再决定是否需要独立 TF 的受控实机验证。


### 5.1 RK3568 PMU NPU bit/register mapping

NB `rk3568_pmu` sets:

- `pwr_offset = 0xa0`
- `status_offset = 0x98`
- `req_offset = 0x50`
- `idle_offset = 0x68`
- `ack_offset = 0x60`

With RK3568 NPU domain masks:

- PMU power register: `0xfdd900a0`, bit 1.
- PMU status register: `0xfdd90098`, bit 1 (status interpretation is inverted by `rockchip_pmu_domain_is_on()`: clear means on).
- NIU request register: `0xfdd90050`, bit 2.
- NIU idle-state register: `0xfdd90068`, bit 2.
- NIU ACK register: `0xfdd90060`, bit 2.

These are read targets for a future passive check only. Do not write them directly. The PMU register mapping is derived from NB 6.1.194 source, not yet read back from the Panther runtime.


## 9. Panther X2 实机只读 CCF / PMU 检查（2026-12-14）

本节为用户在 Panther X2 当前系统上执行的只读检查结果；未修改设备状态。

### 9.1 CCF debugfs 结果

`/sys/kernel/debug/clk`：

| Clock | Rate | Parent | Prepare | Enable |
|---|---:|---|---:|---:|
| `clk_scmi_npu` | 594 MHz | debugfs 未显示 | 0 | 0 |
| `clk_npu_src` | 600 MHz | `npll` | 0 | 0 |
| `clk_npu_pre_ndft` | 600 MHz | `clk_npu_src` | 0 | 0 |
| `clk_npu` | 600 MHz | `clk_npu_pre_ndft` | 0 | 0 |
| `aclk_npu` | 600 MHz | `aclk_npu_pre` | 0 | 0 |
| `hclk_npu` | 150 MHz | `hclk_npu_pre` | 0 | 0 |

`clk_summary` 显示当前 NPU 本地时钟树的关系：

```
npll
└── clk_npu_src
    └── clk_npu_pre_ndft
        ├── clk_npu_pvtpll
        ├── clk_npu_pvtm_core
        └── clk_npu
            └── aclk_npu_pre
                └── aclk_npu
```

另有 `hclk_npu_pre -> hclk_npu` 和 `pclk_npu_pre -> pclk_npu_pvtm` 分支。

重要解释：`clk_npu` 的 debugfs `clk_parent` 明确为 `clk_npu_pre_ndft`；`clk_npu_pre_ndft` 的 parent 为 `clk_npu_src`，其 parent 为 `npll`。因此当前 CCF 报告的 NPU 核心时钟 parent 路径是 NPLL -> `clk_npu_src` -> `clk_npu_pre_ndft` -> `clk_npu`。虽然 `clk_npu_pvtpll` 是 `clk_npu_pre_ndft` 的子节点，但它不是当前 `clk_npu` 的 parent。不可将其误读为 NPU 当前使用 PVTPLL。

所有上述 NPU clock 的 prepare/enable 计数均为 0；这与当前没有加载 RKNPU 驱动、没有 NPU 设备 runtime PM 引用的状态相符。频率读数反映 CCF 当前报告的配置，不证明 NPU 正在执行计算或电源域已可访问。clk_summary 的 hardware enable 列也不单独构成 NPU 功能可用的证据。

### 9.2 PMU regmap 未提供真实寄存器读数

检查 `/sys/kernel/debug/regmap` 时，发现的唯一匹配项为：

```
/sys/kernel/debug/regmap/dummy-power-management@0x00000000fdd90000
name: nodev
```

该项是 dummy/no-device regmap，未暴露真实 PMU 寄存器内容。因此本次没有获得 NPU power/status/NIU request/idle/ACK 位的实机值。此前依据 NB 源码计算的寄存器地址仍只是静态映射，不能写成已从 Panther 硬件读回。

### 9.3 更新后的结论

已由实机只读结果确认：

- SCMI NPU clock 报告 594 MHz，prepare/enable 计数为 0。
- 本地 `clk_npu` 报告 600 MHz，parent 为 `clk_npu_pre_ndft`。
- `clk_npu_pre_ndft` parent 为 `clk_npu_src`，再上溯至 NPLL。
- NPU 本地 ACLK/HCLK 分支的 parent 和频率可见，prepare/enable 计数为 0。
- 当前没有实机证据证明 NPU 电源域已上电、NIU 已退出 idle，或 NPU 正在运行。

仍未解决：

- candidate overlay 所写 `npu_pvtpll_out` 与当前 CCF clock tree 的实际 provider/alias 关系。
- PMU NPU power/status/idle/ACK 的实机值。
- NPU 电源域切换、寄存器访问、DMA/IOMMU、驱动加载和推理。

下一步优先检查当前 live DT 中 CRU clock provider 的输出命名/alias，以及 candidate overlay 对 parent 的引用是否匹配；PMU 状态暂不通过直接物理地址访问。保持不加载模块、不应用 overlay、不发送 SCMI RATE_SET / CONFIG_SET。


## 10. NB clock provider 名称核对：`npu_pvtpll_out` 未见对应 provider

进一步复核固定版本 `drivers/clk/rockchip/clk-rk3568.c`（commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`）：

- `clk_npu_p` 的 parent 列表是 `"clk_npu_pre_ndft"`、`"npu_pvtpll_out"`。
- 同一 NPU clock table 注册的 PVTPLL gate 输出名称是 `"clk_npu_pvtpll"`，其 parent 是 `"clk_npu_pre_ndft"`。
- 在该文件中没有发现名为 `"npu_pvtpll_out"` 的 clock provider。
- Linux SCMI clock provider 暴露的 NPU 时钟名称是 firmware CLOCK_ATTRIBUTES 提供的 `clk_scmi_npu`，不是 `npu_pvtpll_out`。

因此，在当前固定 NB clock provider 源码中，`clk_npu` 第二个 parent 名称 `npu_pvtpll_out` 没有找到对应 provider；它也不能直接等同于本地 gate `clk_npu_pvtpll` 或 SCMI clock `clk_scmi_npu`。当前 live CCF 实际选择第一个 parent `clk_npu_pre_ndft`，所以这个未解析的第二 parent 尚未妨碍当前 NPU clock tree 的显示。

这是固定源码中的命名/连接疑点，不足以证明 candidate overlay 必然无法运行；但部署前必须明确它的预期来源，不能自行把三个不同名称视为同一时钟。需要检查 overlay / 厂商 DTS / 其他 clock provider 是否有 alias 或 clock-output-names 连接，并离线验证 CCF parent 是否能解析。当前不修改源码。
