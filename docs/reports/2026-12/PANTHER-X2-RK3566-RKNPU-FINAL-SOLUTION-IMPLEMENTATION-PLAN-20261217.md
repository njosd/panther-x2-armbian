# Panther X2 RK3566 RKNPU 最终解决方案统一实施计划

- 更新日期：2026-12-17
- 仓库：`njosd/panther-x2-armbian`
- 工作分支：`work/rknpu-a2b-combined-ci-20261217`
- 基线 HEAD：`143b06e119dbe32a21750e9ef77c0d309d706a94`
- 目标平台：Panther X2 / RK3566 / 单 NPU core / 单 IRQ
- 当前候选驱动基线：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 当前候选运行环境参考：Armbian NB 6.1.194、RKNPU 0.9.8、RKNN Runtime 2.3.2
- 本文件是统一实施路线与验收门禁；不代表任何尚未完成的项目已经通过。

## 1. 项目最终目标

交付一套在 Panther X2 正常系统中可长期使用的 RKNPU/RKNN 方案。最终功能必须通过正式 DRM、RKNPU、IOMMU、电源/时钟和 RKNN Runtime 接口工作；不依赖临时 shim、伪造接口、专用测试补丁、测试环境变量或人工绕过。

测试工具只用于观察、复现和验证。移除所有测试专用工具与临时兼容层后，正式系统仍必须具备目标功能。不能把“专用测试程序通过”写成“产品功能已解决”。

## 2. 不可违反的实施原则

1. **正式运行路径优先**：补丁修复真实系统中的根因，不能只修改测试程序使其通过。
2. **测试与产品分离**：探针、压力程序、shim、故障注入器不进入正式运行依赖；若测试工具发现接口缺陷，应修复正式接口一侧。
3. **最小必要修改**：只改运行必经路径上的问题，不为逻辑完美重写无关子系统，不引入 RK3566 不具备或不需要的通用多核机制。
4. **不以禁用代替解决**：不得通过关闭 INT8、devfreq、DRM 元数据检查或异常恢复路径来规避验收。
5. **不以构建成功代替功能成功**：patch apply、静态审查、编译、隔离测试、实机测试分别记录，不能互相替代。
6. **证据先行**：先检查已有仓库源码、报告、CI 和测试结果；不重复已完成且没有新假设的测试。
7. **风险可控**：一次只推进一个明确工作项；实机安装、模块替换、推理、复位、频率切换、重启和服务配置变更均须单独授权。
8. **状态分级**：每项明确标记已验证、源码确认、未验证、推测或阻塞；不得将未知写成通过。

## 3. 统一工作包与依赖关系

### A 类：Runtime / DRM / 模型输入正式兼容

#### A1 — DRM `.date` 元数据正式解决

**现状证据**
- 现有真实模型推理成功记录使用 `LD_PRELOAD` 注入的 `libnull_strdup_shim.so`，将 NULL 字符串替换为 `unknown`。
- DRM version ioctl 的 `.date` 字段告警与字段未设置现象一致。
- 因此既有推理成功不是无 shim 原生 DRM 路径的验收结果。

**实施**
1. 固定当前 Panther DRM 驱动、DRM core 版本及 RKNN Runtime 2.3.2 对 DRM version/name/date/description 的调用和字段约定。
2. 查清 `.date` 的来源、分配/初始化责任、长度和生命周期，确认 NULL 是 Panther 驱动遗漏、内核接口差异还是 Runtime 对可选字段处理不兼容。
3. 选择最小正式修复点：优先修正应负责提供元数据的正式 DRM 驱动/接口；只有证据证明 Runtime 本身错误处理不符合接口约定时，才考虑正式 Runtime 适配。
4. 不把 NULL shim、伪造返回值或只在测试程序中绕过作为解决方案。

**验收**
- 正常 DRM render node 和原生驱动，无 `LD_PRELOAD`、无 shim。
- 正常 RKNN Runtime 初始化、模型加载、真实推理、输出释放、Context 销毁与重建。
- DRM version ioctl 返回值、字段长度和字符串生命周期符合接口约定；无 NULL 解引用告警。
- 正式应用不需要特殊环境变量或测试专用代码。

状态：**未关闭**。根因及正式修复点待源码核实。

#### A2 — INT8 输入正式应用路径验收

**现状证据**
- 真实模型元数据要求 INT8、NHWC、`1x224x224x3`、150,528 bytes。
- 12-15 既有测试在 INT8 输入修正后取得 4/4 轮推理成功，但同时加载了 DRM NULL shim。
- 历史 UINT8 探针在输入元数据校验处退出，没有真正执行推理，不能作为失败对照。

**实施**
1. 回溯并固定 INT8 修正的具体源码、参数和值；判断其属于正常 RKNN API 参数，还是测试程序特例。
2. 以模型元数据为准核对 tensor type、format、shape、size、stride、quantization 和 buffer 内容，不猜测或强制转换数据类型。
3. 将正确的 INT8 输入构造放入正常应用调用路径/正式样例；测试程序只负责提供合法输入和记录结果。
4. 与 A1 联动，最终在无 DRM shim 的正式 DRM 路径下验收。

**验收**
- 正常应用接口传入 INT8 NHWC 数据，Runtime 参数与模型契约一致。
- 不依赖 UINT8 伪装、专用 Runtime hook、shim 或只对测试程序生效的修正。
- 真实模型完成初始化、输入设置、推理、输出读取/释放；重复及 Context 生命周期测试通过。
- 既有 4/4 结果保留为历史证据，不重复宣称其已证明无 shim 正常路径。

状态：**部分验证，正式应用路径未关闭**。

### B 类：RKNPU 驱动任务生命周期与异常恢复

#### B1 — A1 IRQ 有效性修复
- 共享 IRQ 无关中断不得污染当前 job 的 irq_entry、slot 或 task accounting。
- 仅有效 NPU IRQ 可进入对应 completion 路径。
- 已有 patch/build 记录：A1 strict build 曾通过（run `49513911309`）；运行时 IRQ 隔离验证仍未完成。
- 后续 A2b 候选补丁栈是否包含并如何整合 A1，以当前实际 patch series 为准，不重复旧计划状态。

#### B2 — A2a/A2b job 生命周期与唯一终结权
- A2a：私有 submit args、ABI 输出回写、schedule 错误返回、IOMMU ref ownership、schedule_inflight/freeze drain。
- A2b：completion/abort 唯一终结者、queue/slot detach、task accounting one-shot、IOMMU ref one-shot、对象引用生命周期、quarantine。
- 当前已知最新候选：
  - 分支：`work/rknpu-a2b-combined-ci-20261217`
  - A2b 代码 commit：`ac5f6e77aafd00ed32fea6b1c6cb483e7c7affe5`
  - 文档基线 HEAD：`143b06e119dbe32a21750e9ef77c0d309d706a94`
  - CI run：`49952757747`，job：`153968453414`
  - 目标 RKNPU module build 与 strict modpost 通过；模块 SHA256：`f9cd9f51dc2fb9cb91d10bbadd6fed82c0dbf893a346607114408bcc95ea8079`
  - vermagic：`6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`
- 上述 CI 仅证明补丁应用、静态检查、目标模块编译和 modpost；不证明运行时生命周期正确。

#### B3 — A3a/A3b recovery 与 reset fail-closed
- A3a recovery/freeze primitives 已实现于补丁序列；其职责是阻止新任务、drain dispatch/schedule、同步 IRQ，并提供 recovery begin/finish 基础接口。
- 2026-12-17 已形成 A3b 最小实施设计：[A3b reset/IOMMU fail-closed 设计](PANTHER-X2-RKNPU-A3B-RESET-IOMMU-FAIL-CLOSED-IMPLEMENTATION-DESIGN-20261217.md)。已确认 bypass/trylock 假成功、reset controls probe 错误未传播、IOMMU attach 返回值忽略及 domain NULL 未处理；尚待只读核实 NB 6.1.194 IOMMU core attach 失败后的 domain 状态，之后才进入行为补丁。
- A3b 仍须完成真实 reset 结果传播、IOMMU attach 错误处理、软件状态恢复和失败隔离。
- Linux 6.1 `iommu_detach_device()` 返回 void，不能虚构 detach 返回码；`iommu_attach_device()` 返回 int，必须检查并核验可观察 domain 状态。
- 只有硬件停止、旧 job 资源安全终结、IOMMU 状态确认后才能恢复 READY；无法证明安全时保持 RECOVERY_REQUIRED/quarantine，拒绝新任务。
- 不补造 RK3566 不需要的多核 reset/调度框架，不擅自加入未经硬件证据支持的寄存器初始化序列。

#### B4 — A4 同步 / NONBLOCK 清理统一
- 在 A2b/A3b 所有权协议稳定后，统一同步与 NONBLOCK 的必要清理原语。
- 明确 hard IRQ、worker、process context 的可睡眠边界和锁顺序。
- 解决同步 waiter、schedule/cleanup worker 并发访问 job 的生命周期问题。
- 不重复实现第二套状态机；只抽取确有必要的公共清理路径。

#### B 类验收门禁
1. 静态状态迁移矩阵覆盖正常完成、无关共享 IRQ、有效 IRQ、queued timeout、active timeout、IRQ/timeout 竞争、重复 abort、reset 成功和失败。
2. 逐项证明 job 唯一终结、slot/queue/accounting 一致、IOMMU 引用一次性释放、DMA 未停止前资源不释放。
3. 目标 NB 6.1.194 严格构建、modpost、补丁栈复核通过。
4. 在隔离环境验证异常路径；构建通过不能代替运行时验证。
5. Panther X2 实机验证必须另行授权；首次推理、紧接第二次推理、同步/异步任务、恢复后再次提交等按独立计划执行。不得把本计划视为实机操作授权。

状态：**补丁代码与 CI 已推进到 A2b；A3b、A4 和运行时验收仍未关闭**。

### C 类：NPU 电源、时钟与 devfreq 动态调频

**目标**：在 RK3566 实际硬件和固件能力范围内，恢复或实现正式 devfreq 动态调频；不能因为当前构建使用 `RKNPU_NO_DEVFREQ` 就关闭此项。

**已有证据**
- 当前构建的 `0001-disable-devfreq-for-nb-6.1.patch` 从对象列表移除 `rknpu_devfreq.o` 并定义 `RKNPU_NO_DEVFREQ`，因此 devfreq 不存在是构建选择，不是硬件不支持的证据。
- 原驱动 devfreq 路径使用 OPP/devfreq 框架，并以 `scmi_clk` 作为目标时钟。
- 本地 CCF `clk_npu` 与 SCMI `clk_scmi_npu` 是不同 clock 对象，不能混为一谈。
- 活动 BL31 静态审计：NPU SCMI ID 2 的 RATE_GET 已有运行时成功记录，返回约 594 MHz；RATE_SET 存在修改 CRU/PVTPLL 的实现但尚未实测；set_status callback 是 no-op success，不能当作真实 enable/disable。
- 曾观测 `clk_npu_src` 约 600 MHz、parent=npll；属于历史静态快照，不证明动态调频能力。

**实施顺序**
1. 固定并审查上游 devfreq 源码、Kconfig、Makefile、OPP、regulator、runtime PM 回调及禁用补丁，明确恢复 devfreq 的最小改动。
2. 审查 RK3566 live DT/候选 DT 中 NPU OPP、voltage、clock、power-domain、thermal/cooling 节点；确认频点和电压表来源可信且与 Panther X2 板级电源设计匹配。
3. 对照活动 BL31 SCMI RATE_SET、Linux SCMI clock provider、本地 CRU、genpd、regulator 和驱动 power_on/off，明确真正控制 NPU 频率/电压/供电的链路。
4. 明确 set_status no-op 的影响；不能把 SCMI enable/disable 当成有效控制。确认是否应由 Linux CCF/genpd 管理 enable 状态。
5. 检查 runtime PM suspend/resume、devfreq target、OPP 电压切换顺序和 NPU busy/idle 期间的时钟安全性。
6. 先做源码/设备树/固件静态闭环和最小补丁设计，再在隔离构建中恢复 devfreq 对象并严格编译。
7. 只有在明确安全边界和用户单独授权后，才制定独立 TF 实机频率切换验证；当前常驻设备不发送 RATE_SET/CONFIG_SET、不切 parent、不改电压。

**验收**
- devfreq 正式注册，OPP/clock/regulator 关系正确，正常 runtime PM 下能安全请求和切换频点。
- 频率请求值、实际 CCF/硬件读数、供电状态及温度/稳定性观察相互吻合。
- 负载上升/下降能按策略调整频率，空闲能回到合理状态。
- 不依赖 debugfs 手工写频率或专用测试工具维持功能。
- 若最终不实现，必须用源码、DT、BL31、板级电源和可验证测试证据证明不支持或成本明显不合理；仅“当前禁用”不构成理由。

状态：**必须继续研究，尚未实现/验证**。

### D 类：正式构建与交付（NC）

1. NC 是唯一正式交付入口；NB 是 NC 内部可复用基础，不要求用户分别执行 NB 再执行 NC。
2. NC 必须采用 Armbian-native 构建和正式 patch/userpatches、Debian package 流程。
3. 同一次内核构建导出精确 kernel release、最终 config、Module.symvers、headers、工具链和源码 provenance；RKNPU 模块/DEB 必须消费同次 ABI 材料。
4. 独立 RKNPU CI 只承担补丁应用、静态检查、模块编译和 modpost 验证，不等于正式镜像交付。
5. TF 验证和 eMMC 最终系统使用同一 NC 交付链；不默认运行 armbian-install、不写 eMMC。
6. NC workflow、ABI export/consume、DEB builder、工具链锁定、manifest/checksum 尚待完成。

状态：**设计边界明确，生产 workflow 未闭环**。

## 4. 推荐执行顺序

| 顺序 | 工作项 | 当前状态 | 下一步动作 |
|---|---|---|---|
| 1 | A2b 候选补丁冻结与最终静态核对 | CI strict build/modpost PASS | 不新增补丁；只确认当前候选栈、依赖和报告准确性 |
| 2 | A3b reset/IOMMU fail-closed | 未完成 | 以 A2b 终结权/引用协议为基础，先做最小源码差异设计 |
| 3 | A4 同步/NONBLOCK cleanup 收敛 | 未完成 | 解决 waiter/worker/job 引用冲突，不重写已稳定路径 |
| 4 | A1–A4 完整补丁栈审查与隔离验证 | 未完成 | 建立覆盖矩阵并在隔离环境执行 |
| 5 | A1 DRM `.date` 正式接口修复 | 未关闭 | 独立调查 Runtime 预期与 DRM 元数据责任边界 |
| 6 | A2 INT8 正常应用路径 | 部分验证 | 审查现有 INT8 修正，转为正式应用路径并与无 shim 验收结合 |
| 7 | C devfreq/OPP/SCMI/CRU/电源域 | 未关闭 | 先静态核实原驱动恢复条件与 RK3566 板级能力 |
| 8 | NC 正式构建交付 | 未完成 | 建立同次 kernel ABI 导出/消费和 Debian 包流程 |
| 9 | 最终集成验证 | 未开始 | A/B/C/D 补丁及构建闭环后，先隔离环境，再另行授权实机验收 |

注：A 类与 B 类可以并行进行只读源码研究，但补丁实施必须按单项、单变量推进。devfreq 不应被排到项目结束才临时处理：在 NC 正式集成前必须完成能力结论和实现决策，避免最终构建时才发现接口冲突。

## 5. 最终验收定义

只有同时满足以下条件，才能称为 Panther X2 正式 RKNPU/RKNN 解决方案：

- 正常 DRM render node 原生路径无 shim，`.date` 元数据接口正确。
- 正常应用接口可稳定使用真实 INT8 模型。
- RKNPU 正常完成、IRQ、timeout、abort、reset、IOMMU 恢复及失败隔离路径正确。
- devfreq 已在 RK3566 可行范围内正式实现并验证；或以完整证据形成不实现的技术决策。
- runtime PM、电源域、时钟、OPP、电压和温控策略协调一致。
- NC 可从同一次 Armbian 构建产出 ABI 匹配的内核、RKNPU 包、镜像、manifest 与校验和。
- 最终隔离验证和获授权的实机验证通过，长时间运行及系统共存没有未解释的阻断问题。
- 移除全部测试专用 shim、hook、临时绕过和探针后，正式系统功能仍成立。

## 6. 当前操作边界

本计划同步到仓库只更新研究/实施文档，不代表授权对 Panther X2 实机操作。当前禁止未经单独授权进行：
- 安装/替换/卸载驱动或 Runtime；
- 运行新的推理、timeout 注入、reset 或压力测试；
- 发送 NPU SCMI RATE_SET/CONFIG_SET，切换时钟 parent 或电压；
- 修改设备树、内核配置、服务或系统设置；
- 重启、刷写或写入 eMMC。

每项实机验证须在执行前单独列明设备、操作、影响、停止条件和回滚办法，并取得明确授权。
