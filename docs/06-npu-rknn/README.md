# NPU 与 RKNN

> 当前构建职责以 [NB / NC 执行控制计划](../00-project/EXECUTION-CONTROL-PLAN.md) 为准：NB 负责 Linux 6.1.y 基础软件包原生构建与验证；NC 在此基础上集成 NPU，并按 L1–L4 阶段复用成果。本文中早期“NC 唯一入口、NB 作为 NC 内部阶段”的描述已被新执行计划取代，历史记录仅作背景。

保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## Latest delivery checkpoint — 2026-12-18

- [Linux 6.1.195 TF delivery gap review and Runtime acquisition plan](../architecture/PANTHER-X2-NPU-6.1.195-TF-DELIVERY-GAP-AND-RUNTIME-ACQUISITION-PLAN-20261218.md): PR #20 contains the manual-only Armbian full-image path, same-build NPU .deb staging hook, read-only image SHA256/byte-identity verifier, license-gated Runtime v2.5.0 acquisition helper, C API smoke harness, and RK3566 INT8 MobileNetV2 preparation scripts. The helper and test assets are staged into the image rootfs by the native hook. The smoke runner now verifies installed Runtime library/header hashes against its local manifest before compiling or executing the C harness. **None of the new fixture/static/image checks has run yet; no Runtime has been downloaded, no model has been generated, and no full image build has been dispatched.** The model is built on a separate licensed Linux x86_64 Toolkit2 2.5.0 host with a pinned ONNX input and smoke-only synthetic calibration. **6.1.195 is the only target; the historical 6.1.194 TF preflight is superseded and must not be run.** No TF write/boot or device operation was performed.

## 当前进度（2026-12-15）

- [RKNPU 故障修复实施计划（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)：逐项修复计划，包含 P0–P9 门禁；A1 patch 0004 已通过 strict patch apply、目标 kernel build、RKNPU module compile 与 modpost（run 49513911309）；尚未完成 IRQ 隔离运行时验证；A2 源码审计完成；已按 RK3566 单核目标收敛范围，并确认需与 A3 reset gate 配合，暂不提交独立 A2 patch；A3 源码审计与 A2 联合设计已完成，尚未制作代码补丁；A4 未开始。P0 的 NC 打包接口静态研究已完成，NC 生产 workflow 与同次 ABI 集成仍未实现。实机模块保持不动。
- [P0 构建基线静态审计（2026-12-15）](../reports/2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)：已固定上游源码、NB kernel commit、Panther config 和两条历史成功 CI；记录补丁应用来源不一致、构建流程差异和可重复构建待闭环事项。
- [RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：两次独立进程运行共 4/4 轮同 Context 推理成功；成功条件包含 DRM NULL shim 与 INT8 输入修正。源码审查确认 repeat 原始/修正版仅证据目录不同，历史 UINT8 探针未真正执行推理。
- [RKNPU 任务超时与 soft reset 源码路径审查（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-TIMEOUT-RESET-SOURCE-REVIEW-20261215.md)：实机模块 SHA256 已与 CI 构建产物闭环对应。静态审查发现 IRQF_SHARED 共享 IRQ 可在检查状态前置 irq_entry=true；invalid-status 返回不恢复该标志；同步 timeout abort 可能跳过 job slot 清理却释放 job，形成条件性 UAF/调度阻塞。reset 不清理 job slot、todo-list 或 task count。历史日志已不可恢复，历史是否触发仍未知；不复现故障。
- [RKNN Context 销毁与重建 B1 实机验证（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：同进程 C1 推理、outputs_release、destroy 后 C2 重新 init 并推理成功；两 Context 均正常销毁。测试使用 DRM NULL shim，单次成功不证明历史 timeout 已修复。
- [RKNN Runtime 初始化、推理提交与复位实机记录（2026-12-14）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：保留早期失败记录；Runtime 2.3.2 下 rknn_init()=0、rknn_inputs_set()=0；rknn_run()=-1 / failed submit，约 6 秒超时后执行 soft reset。后续成功复测见上方新报告。
- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](../reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：记录 12-14 阶段性构建曾禁用 devfreq；该状态已被后续驱动迁移构建更新，不能代表当前源码。
- [NPU 电源域与本地时钟路径静态审计](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)：记录 SCMI clock、本地 CRU、genpd 和 candidate overlay 的静态关系及未决项。
- [活动 BL31 SCMI NPU callback 审计](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)：记录 BL31 NPU SCMI callback 的源码边界。
- [RK3566 Runtime 缺失与实机推理前置检查（历史快照）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-RUNTIME-PREFLIGHT-20261214.md)：记录较早的 Runtime 安装前检查；后续状态以 12-15 新报告为准。

- [RK3566 NPU OPP 候选数据研究（2026-12-17）](../reports/2026-12/PANTHER-X2-RK3566-NPU-OPP-CANDIDATE-RESEARCH-20261217.md)：找到 Rockchip 官方 RK356x/RK3568 BSP NPU OPP 与 L0–L3 分档数据；仅形成候选基线，未修改 DTS/overlay 或生成可运行版本。

- [RK3566 NPU OPP 分档与回退机制源码核对（2026-12-17）](../reports/2026-12/PANTHER-X2-RK3566-NPU-OPP-BINNING-AND-FALLBACK-AUDIT-20261217.md)：确认 Rockchip BSP 在分档属性缺失时回退普通 `opp-microvolt`；官方 RK356x NPU 表的普通电压列等于 L0。Panther 实际 NVMEM 内容及目标 NB helper 等价性仍待验证。

- [NB 6.1.194 RKNPU generic OPP 集成核对（2026-12-17）](../reports/2026-12/PANTHER-X2-NB-6.1.194-RKNPU-GENERIC-OPP-INTEGRATION-AUDIT-20261217.md)：确认迁移版驱动已移除 Rockchip 私有 OPP selector，使用 `rknpu` regulator、`scmi_clk` 和 generic OPP；实际读取普通 `opp-microvolt`（即官方表的 L0 目标电压），不执行 PVTM/NVMEM 分档。
- [NB 6.1.194 RKNPU devfreq / DTBO CI 核查（2026-12-17）](../reports/2026-12/PANTHER-X2-NB-6.1.194-RKNPU-DEVFREQ-DTBO-CI-AUDIT-20261217.md)：记录 Run `50048922726` 模块与 overlay 构建通过、stack-protector 配置保持，以及当前 DTBO OPP 档位与本轮七档目标的差异；实机动态调频仍未验证。
- [RK3566 NPU PVTPLL rate 配置表核查（2026-12-17）](../reports/2026-12/PANTHER-X2-RK3566-NPU-PVTPLL-RATE-CONFIG-AUDIT-20261217.md)：从活动 BL31 `atf-2` 恢复频率对应的 `0xb3/0xdb/0xfb/0x00`，确认它们是写入 `GRF_NPUPVTPLL_CON0` 的固件内部配置字节，不是 DTS OPP 属性；297 MHz 的 SCMI 原样请求、fallback divider 3 与 getter 读回 297 MHz 已完成静态闭环，保留 297 MHz 候选。

## 当前判定

| 项目 | 状态 |
|---|---|
| RKNPU 模块加载 / platform binding / DRM render node / IOMMU binding | 已验证 |
| RKNN Runtime 2.3.2 初始化与 INT8 NHWC 输入 | 已验证 |
| 真实模型推理 | 已验证；12-15 两次独立运行共 4/4 轮成功，另完成 B1 两个 Context 各一轮 |
| 同一 Context 连续两轮推理 | 已验证；两次独立进程共 4/4 成功 |
| “第二轮必然失败” | 已被 12-15 结果反证；间歇性故障仍未排除 |
| 长时间/高频稳定性 | 未验证 |
| 历史超时/soft reset 根因与恢复完整性 | 未确定 |
| IOMMU 页表 root 物理地址 | 未测量 |
| DRM warning 与 NPU timeout 因果关系 | 未证明 |
| 无 DRM NULL shim 的 Runtime 行为 | 未验证 |
| devfreq 动态调频 | 驱动源码已包含 devfreq，NB 6.1.194 编译/链接通过；实机 devfreq 运行与频率切换未验证 |

## 修复实施状态

正式实施计划见 [RKNPU 故障修复实施计划](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)。

| 工作项 | 内容 | 状态 |
|---|---|---|
| P0 | 固定并复核可重复构建基线 | 静态接口研究完成；NC 生产 workflow、同次 ABI 导出/消费、DEB builder 与工具链锁定仍未实现；独立 baseline run 49510408061 已通过 kernel build 与 strict module/modpost |
| A1 | IRQ 有效性判定与 irq_entry 生命周期 | patch apply + kernel build + module/modpost passed in run 49513911309; runtime IRQ validation pending |
| A2 | 同步 timeout abort 的 job slot / task count / job 生命周期 | 源码审计完成；RK3566 适用性复核完成，需依赖 A3 reset gate 后制作 patch |
| A3 | soft reset 硬件结果、软件状态与失败回滚 | 源码审计及 A2 联合设计完成；实现未开始 |
| A4 | 同步 / NONBLOCK timeout 清理统一 | 未开始 |

执行顺序为 P0 静态接口审计 → A1 → A2 → A3 → A4 → 完整补丁栈复核 → 隔离环境验证 → P9 全流程与压力测试 → 正式稳定版候选。P0 静态接口审计已完成，但生产集成仍未完成，详见 [P0 构建基线静态审计](../reports/2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)。每项单独实施、单独验收和留档；当前实机不做模块替换、timeout 注入或 reset 测试。最终 P9 质量门禁：在 A1–A4、完整补丁栈和隔离验证全部通过后，再进行全流程、长时间、压力及系统共存测试。NC 打包接口静态研究已完成，转入 A1–A4 修复补丁制作；NC workflow/ABI 同次构建集成保留为 P0 生产关闭条件。


## NC 集成与交付

NC 在 NB 已验证的基础软件包构建能力之上集成 RKNPU，遵循固定 Armbian Framework 的原生构建、patch/userpatches 集成和 Debian 包生成流程。NB 是独立基础软件包验证目标，不是 NC 内部阶段；NC 不要求用户先运行 NB workflow，也不能把 NB workflow 直接称为 NC 正式入口。

NC 的 L1–L4 是同一构建实现中的分段验证关卡，必须记录阶段输入/输出 Hash 和构建身份，并复用未变化的上游成果。独立 RKNPU CI 与历史 TF 镜像封装仅作为辅助证据，不是 NC 最终生产打包入口。RKNPU Debian 包必须绑定精确 Kernel ABI 材料。TF 测试和 eMMC 最终交付使用同一 NC 构建体系，不分叉打包流程。

NC 规格见 [NC 构建与交付模型](../architecture/PANTHER-X2-NC-OUTPUT-MODEL.md)。NC workflow 及 ABI 导出/消费流程尚待实现。


## A1 候选补丁（2026-12-15）

- [A1 共享 IRQ 与 irq_entry 修复设计](../reports/2026-12/PANTHER-X2-RKNPU-A1-SHARED-IRQ-PATCH-DESIGN-20261215.md)
- Patch：`patches/rknpu/0004-fix-shared-irq-validation-before-job-entry.patch`
- Patch commit：`dd361153f8d3f9248d15d54f048d161628d25eb9`
- Strict build workflow 已纳入 patch 0004：commit `0339f7992556cf11d65be377f291326eb858ba01`
- CI run：`49513600030`（pending；未判定应用或编译通过）
- P0 NC ABI/DEB 接口静态审计补充：commit `f3b8b57eb061bd8dfbe7bf8e7df30b07807276ec`


## A2 同步 timeout 生命周期审计（2026-12-15）

- [A2 源码审计与修复设计](../reports/2026-12/PANTHER-X2-RKNPU-A2-SYNC-TIMEOUT-LIFECYCLE-AUDIT-20261215.md)
- 已确认 queued job 的 core index 遍历缺陷、todo_list/task_num 清理不完整、IOMMU domain refcount acquire/release 不配对风险，以及固定 sleep 不能保证 IRQ/job 生命周期安全。
- 当前：SOURCE AUDIT COMPLETE — DESIGN IN PROGRESS；尚未提交 A2 patch。


A2 适用性复核：Panther X2 RK3566 为单 NPU core/IRQ（num_irqs=1、core_mask=0x1）；通用多核 core index 缺陷不作为本机故障主因。abort 清 slot 到 reset gate 生效之间存在可能调度新任务的窗口，因此 A2 与 A3 必须共同设计。


## A3 soft reset 状态机审计（2026-12-15）

- [A3 源码审计与状态机设计](../reports/2026-12/PANTHER-X2-RKNPU-A3-SOFT-RESET-STATE-MACHINE-AUDIT-20261215.md)
- 已确认 reset 返回值语义不可靠、IOMMU attach 错误被忽略（Linux 6.1 detach API 返回 void；需核验 domain 状态）、reset 失败状态不完整、submit 入口未统一冻结、reset controls 获取错误未传播。
- 修复目标采用 READY → FREEZING → RESETTING → RESTORING_IOMMU → READY；失败保持 RECOVERY_REQUIRED，不自动解冻。


A3 进一步明确 freeze 需要覆盖 job_next 已从队列取出但尚未写硬件寄存器的窗口；schedule 在 IOMMU get 后入队时也要重新检查 READY。恢复接口按 begin/reset/finish 拆分，只有 A2/A4 完成资源清理后才可恢复 READY；失败进入 RECOVERY_REQUIRED 并保持冻结。


补丁依赖顺序已进一步明确：当前 abort 在 soft_reset 前先无条件 domain_put，随后忽略 reset 返回值并无条件 free；所以 A3 reset-only patch 不安全。实施序列调整为 A3a recovery/freeze 接口 → A2 abort 生命周期和资源所有权 → A3b reset/IOMMU 错误传播及 fail-closed → A4 NONBLOCK 统一。细节见 A3 审计报告第 10 节。


## A2/A3 联合恢复与任务生命周期设计（2026-12-15）

- [A2/A3 联合恢复与任务生命周期设计](../reports/2026-12/PANTHER-X2-RKNPU-A2-A3-RECOVERY-LIFECYCLE-DESIGN-20261215.md)：固定源码复核后，进一步明确 job terminal owner、per-core task accounting、IOMMU ref 一次性所有权、dispatch-inflight、IRQ quiescence、同步 args 持久化与 reset failure quarantine。
- A1 strict build 已通过：run 49513911309；artifact digest `sha256:b555dcdc622afb3fbd7e0b3c9415991c56a1db8e1ccb24616d0312f9b394301c`。该结果只证明 patch 应用与编译/modpost，不代表运行时 IRQ 或 timeout 恢复通过。
- A2/A3 尚未有代码补丁；实机未操作。


> IOMMU API 语义校正：Linux 6.1 的 `iommu_detach_device()` 返回 void，`iommu_attach_device()` 返回 int。A3b 必须检查 attach 错误并核验可观察到的 domain 状态，不能声称 detach 有可检查返回值。
