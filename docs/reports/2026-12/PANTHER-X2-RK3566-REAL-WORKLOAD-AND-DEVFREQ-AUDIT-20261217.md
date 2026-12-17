# Panther X2 RK3566：真实工作负载与 NPU 动态调频专项审查（2026-12-17）

## 1. 本次审查边界

- 只审查仓库中已有实机报告、当前 RKNPU 源码、候选 DT overlay 与已保存的 BL31 审计。
- 未访问 Panther X2，未加载模块、运行推理、发送 SCMI RATE_SET、修改 DTB/时钟/电源或安装软件。
- 结论区分已有实机证据、源码静态事实和仍待验证事项。
- 不重新展开已冻结的 reset/IRQ/job recovery 设计。

## 2. 真实模型推理证据重新定级

依据 [RKNN repeat inference report](PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md) 与 [Context rebuild B1 report](PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：

### 已验证（历史实机）

- RKNN Runtime/API 2.3.2、RKNPU driver 0.9.8。
- MobileNet V1 模型文件大小 4,470,313 bytes。
- 模型输入属性为 INT8、NHWC、1×224×224×3，150,528 bytes。
- 在同一 Context 内两次独立进程运行，各连续推理两轮，合计 4/4 轮成功。
- 同一进程内 C1 Context 推理、destroy，再创建 C2 并推理成功。
- 上述所有成功推理均通过 `LD_PRELOAD=libnull_strdup_shim.so` 注入 DRM NULL 兼容 shim。

### 不能据此宣称通过的部分

- 无 shim 的原生 Runtime 初始化与推理尚未验证。
- 现有报告没有给出模型 input `qnt_type`、`scale`、`zero_point` 的实际值及其与输入 buffer 转换的对应关系。
- 现有报告没有完整记录真实图片的解码、缩放、通道顺序、归一化/量化流程。
- 现有报告没有将输出张量与已知图片的预期类别/分数做正确性对照。
- 尚无多来源图片、长时间批量处理、真实目标应用集成、内存压力及服务共存验收。

因此当前准确状态是：**真实 MobileNet V1 模型的基础 RKNN 推理路径曾成功；完整 INT8 应用输入/输出链路与无 shim 兼容性尚未验收。**

历史 UINT8 探针因模型要求 INT8 而在属性检查阶段退出，没有执行 `rknn_inputs_set()` / `rknn_run()`，不能作为推理失败对照。

测试源文件与二进制并未完整纳入本仓库；已有报告记录了设备侧文件哈希，但仅凭哈希和摘要无法重建实际预处理代码。当前不重复运行相同探针，也不假设未记录的预处理细节。

## 3. DRM `.date` 修复状态

- 驱动分支提交 `b20a7ff534524e6c6e9d209e42cd72b397395ca9`，仅在 DRM driver initializer 增加 `.date = DRIVER_DATE`。
- `.date` 修复已由 Panther Actions run [50001983674](https://github.com/njosd/panther-x2-armbian/actions/runs/50001983674) 验收通过。该 run 实际检出 driver commit `5a3e853a4e38b00c704af2ec7af3f2e4e9994a44`，其历史包含修复 commit `b20a7ff534524e6c6e9d209e42cd72b397395ca9`。
- 构建使用 NB #44 精确内核源码 `617de09a01778f2dd32faab2a3dc2630bded7eeb` / `6.1.194-legacy-rockchip64`，通过 kernel top-level Kbuild、模块链接、modpost、`modinfo`、AArch64 ELF 与 vermagic 检查。
- 产物 `rknpu.ko` SHA256：`201ecae32010a808dce83c4ff31b204a8a847e1bef45eb31f0075b809f56ff0e`；构建证据见该 run 的 artifact。
- **结论：`.date` 补丁的 NB #44 编译验收已通过；设备加载、DRM ioctl 与无 shim RKNN Runtime 初始化仍未验证。**

## 4. RK3566 devfreq 源码审查

审查对象：driver branch `work/rknpu-a2b-a3-minimal-recovery-20261217`，文件 `src/rknpu_devfreq.c`、`src/rknpu_drv.c`、`src/include/rknpu_drv.h`。

### 4.1 目标 Linux 6.1.194 实际使用的 governor

- 自定义 `rknpu_ondemand` 仅在 `LINUX_VERSION_CODE >= 6.19` 时编译注册。
- NB #44 目标内核为 Linux 6.1.194，故当前代码走 `simple_ondemand` 分支。
- `ondemand_freq` 在 driver 源码中没有任务提交/完成路径的赋值；只在 devfreq 初始化时赋初值。它目前只被 6.19+ 自定义 governor 读取，不是 6.1.194 调频失效的直接原因。

### 4.2 采样窗口与轮询周期不一致

- `RKNPU_LOAD_INTERVAL` 为 1,000,000,000 ns；hrtimer 每 1 秒把当前累计 busy time 复制到 `total_busy_time`，再清零累计值。
- devfreq profile 的 `polling_ms` 为 50。
- `get_dev_status()` 每次读取最近一次 1 秒快照，并报告 `total_time = 1,000,000 us`。
- Linux 6.1 `simple_ondemand` 每次 governor 轮询都会调用 `devfreq_update_stats()` 并使用返回的 busy/total 比例。因此在一个 1 秒采样窗口内，约 20 次 50ms 轮询可能重复使用同一份快照，而不是获得 20 份独立样本。

这是明确的控制周期不匹配；它可能造成重复使用旧负载样本、频率响应粒度与预期不一致。实际频率响应仍需运行时验证。当前不直接改成 1s polling，也不贸然更换 governor；应先确认目标负载所需响应时间，再选最小修正。

### 4.3 devfreq 初始化失败不会阻止 probe

- `rknpu_drv.c` 在 `rknpu_power_on()` 成功后调用 `rknpu_devfreq_init(rknpu_dev)`。
- 调用者没有接收或检查返回值，随后继续创建 power-off workqueue。
- `rknpu_devfreq_init()` 内部在 regulator、clock name、OPP table 或 devfreq device 注册失败时会返回错误并记录日志，但 probe 主路径不会因此失败。

这意味着设备可能完成 driver bind，却没有成功注册 devfreq。若目标是确保自动调频能力，必须把“probe 成功”和“devfreq 成功”分开报告；不建议简单让可选 devfreq 失败导致整个 NPU probe 失败。

### 4.4 OPP 时钟与时钟数组索引

- devfreq OPP 框架指定时钟名 `scmi_clk`。
- 当前频率初始化/读取却使用 `rknpu_dev->clks[0].clk`。
- driver 通过 `devm_clk_bulk_get_all()` 获取设备 clocks。
- 候选 `dts/rk3566-rknpu-overlay.dts` 中 clocks 顺序为 `scmi_clk, clk, aclk, hclk`，clock-names 同序；在该 overlay 被实际采用且 bulk-get 保持设备时钟顺序的前提下，索引 0 对应 scmi_clk。
- 但候选 overlay 不等于当前 live DT 的完整证明；仍须以目标 NB #44 实际构建/运行所用 DTB 核实 clock-names、clocks 顺序、OPP table 与 regulator 引用，不能只凭 overlay 推断运行环境。

### 4.5 SCMI / BL31 / 本地 CCF 边界

依据活动 BL31 审计：

- SCMI NPU CLOCK_RATE_GET 已在实机观察到返回 594 MHz。
- 当前活动 BL31 存在 NPU CLOCK_RATE_SET 实现，包含 CRU / NPU PVTPLL 配置写入；但尚未实机发送 RATE_SET，目标频率是否真正达到并稳定运行未知。
- SCMI NPU set_status callback 是 no-op success；返回成功不代表时钟 enable/disable 状态真的改变。
- 历史 CCF 只读快照中，本地 `clk_npu` parent 为 `clk_npu_pre_ndft`，其上游为 `clk_npu_src` / NPLL；SCMI `clk_scmi_npu` 与本地 `clk_npu` 是不同 clock 对象。
- 因此不能把 SCMI get_rate 成功或 set_status 返回 0 当作动态调频/电源控制已验证。

### 4.6 NB #44 实际设备树与候选 overlay 闭环检查

本次固定到 NB #44 的构建记录与源码，不再用候选 overlay 代替实际 DT 输入：

- NB Actions run [49060568694](https://github.com/njosd/panther-x2-armbian/actions/runs/49060568694) 的产物名称为 `kernel_default-jp_tvbox`，对应内核自带默认 DTS，不是 Panther DTS A 版。
- 精确内核源码仍为 `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- `rk3566-panther-x2.dts` 包含 `rk3566.dtsi`；后者经 `rk3566-base.dtsi` 包含 `rk356x-base.dtsi`。
- 该基础 DTS 已提供 SCMI clock provider `scmi_clk`、PMU power controller `power`、`qos_npu`，并定义 NPU regulator `vdd_npu`（板级 DTS 中已设置 `regulator-always-on`）。
- 但基础 DTS 没有 NPU device node、NPU OPP table 或 NPU `power-domain@6`。`rknpu_reserved` 虽存在，但状态为 disabled。
- 因此 NB #44 默认 DTB 本身不具备候选 RKNPU driver 所需的完整设备节点资源；必须另行提供并验证 NPU overlay/等价 DTS 修改，不能把驱动模块编译通过视为设备已可 probe。

当前候选 `dts/rk3566-rknpu-overlay.dts` 的静态检查：

- 它补充 NPU device node、OPP table 和 NPU power-domain，并引用基础 DTS 已存在的 `scmi_clk`、`power`、`qos_npu`、`vdd_npu` 及本地 CRU clocks。
- SCMI NPU clock index 已由活动 BL31 descriptor 审计确认是 2。原 overlay 缺少 `SCMI_CLK_NPU` 定义；已在 driver commit `5a9931b4979e0791c4d51dba39c56e8fe6a7d3af` 中增加最小显式定义 `SCMI_CLK_NPU 2`。NB #44 overlay 编译尚待 CI 验收。
- overlay 对 `vdd_npu` 再次设置 `regulator-always-on`，对 Panther X2 当前基础 DTS 来说是重复声明，不是当前缺失项。
- NB CCF 源码中 `clk_npu` 的第二 parent 名称 `npu_pvtpll_out` 仍未找到对应 provider；当前历史 live CCF 选择的是第一 parent `clk_npu_pre_ndft`。本轮不修改 parent，也不把 SCMI clock、`clk_npu_pvtpll` 与 `npu_pvtpll_out` 混为一谈。

本节均为源码/构建输入静态检查；未应用 overlay、未重建或修改设备 DTB、未加载模块、未发送 SCMI rate/config 请求。

## 5. 当前结论

| 项目 | 当前状态 |
|---|---|
| MobileNet V1 基础推理 | 历史实机成功；所有成功样本均使用 DRM NULL shim |
| INT8 输入类型/布局/尺寸 | 已验证 |
| INT8 量化参数与真实预处理 | 未验证 |
| 真实图片输出正确性 | 未验证 |
| 无 shim DRM / Runtime 兼容性 | `.date` 补丁已通过 NB #44 编译；设备 ioctl / Runtime 仍未验证 |
| Linux 6.1.194 governor 选择 | 源码确认 simple_ondemand |
| devfreq 采样/轮询周期 | 源码确认 1s / 50ms 不匹配 |
| devfreq init 错误传播 | 源码确认调用者忽略返回值 |
| NB #44 默认 DTB 的 NPU 节点/OPP/domain | 缺失；需单独 overlay 或等价 DTS 配置 |
| 候选 overlay 的 SCMI index 宏 | 已在 driver commit `5a9931b4` 定义为 2；NB #44 离线编译待 CI 验收 |
| OPP clock name | overlay 顺序为 scmi_clk 首项；实际 overlay 应用与运行时关系未验证 |
| SCMI RATE_GET | 历史实机已验证 |
| SCMI RATE_SET / 自动频率变化 | 未验证 |
| 负载、功耗、温度和长期稳定性 | 未验证 |

## 6. 下一步（按最小必要顺序）

1. **`.date` 编译验收已关闭**：不重复构建同一源码提交；设备 ioctl / 无 shim Runtime 验证留待获授权的集中实机阶段。
2. **补齐 INT8 证据，不重复跑旧探针**：在取得现有 evidence-kit 源码/输入样本的只读副本后，直接审查模型 input attr（含 qnt_type/scale/zero_point）、图片预处理、输入 buffer 和输出后处理；若无法取得这些原始材料，明确记录为证据缺失，不以人工构造 tensor 代替。
3. **devfreq/DT 下一步**：已增加 `SCMI_CLK_NPU=2` 最小定义，并扩展 NB #44 CI：构建默认 Panther base DTB，检查 `cru/power/vdd_npu/scmi_clk/qos_npu` symbols，再预处理/编译 overlay。等待该 CI 验收后，再决定是否需要修正 clocks/OPP/regulator/power-domain phandle。不要先改采样周期或 CCF parent。暂不应用 overlay、发送 SCMI RATE_SET 或进行实机写操作。
4. 只有上述源码与构建工作完成、并获得单独授权后，才规划真实图片负载下的 NPU 频率响应、推理正确性、温度/功耗与长时间服务共存测试。

**本报告不授权任何实机写操作、模块替换、SCMI rate change、重启或压力测试。**
