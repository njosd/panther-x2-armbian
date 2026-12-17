# NPU 与 RKNN

## 当前迁移与验证状态（2026-12-17）

- RKNPU driver-local 兼容修改已迁移至 [`njosd/rknpu-module`](https://github.com/njosd/rknpu-module)；迁移台账：[Panther RKNPU patch migration](https://github.com/njosd/rknpu-module/blob/work/migrate-panther-rknpu-patches-20261217/docs/development/panther-rknpu-patch-migration.md)。
- NB #44 / Linux `6.1.194-legacy-rockchip64` 当前 A2b/A3 候选最新源码已通过精确环境验收：[CI run 49999922032](https://github.com/njosd/panther-x2-armbian/actions/runs/49999922032)，实际检出 driver head `e092d9baf8d01828e42e6a1729c83dce78362c7d`。复用了现有 NB #44 headers、`.config` 和 `Module.symvers`，未重建内核或整机镜像。
- 最新 `rknpu.ko` SHA-256：`da5fdbcbb98d1625bcbe3816f4c544c46200199ec2dedaf5a8a63502a996e36e`；ELF64 AArch64、modinfo 与 vermagic 检查通过（`6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`）。构建证据：[Artifact 17090473998](https://github.com/njosd/panther-x2-armbian/actions/runs/49999922032/artifacts/17090473998)。
- NB 构建实际编译了 `rknpu_devfreq.o`，因此旧 `0001-disable-devfreq` 补丁不是模块编译所必需；devfreq 运行时行为仍未验证，不据此宣称已安全启用。
- A3b 已包含在本次目标内核模块构建中并通过编译/链接验证；实机加载、NPU probe、推理、timeout 与 soft-reset 恢复仍未验证。
- 旧 0002/0003/0004 patch 与 GEM 兼容脚本已标记为 RETIRED DUPLICATE，仅保留作历史来源，不再应用/执行；0001 未迁移且不需要用于 NB 6.1.194 编译，devfreq 运行时仍未验证。历史报告中的引用仅作来源记录。Panther DTS、平台时钟/电源/IOMMU 描述和内核侧支持继续由本仓库维护。
- reset/IRQ 恢复补丁范围已冻结：不再追加推测性并发防御、完整恢复状态机、多核 Panther 专项或 A4 广泛重构。NPU 功能工作继续推进，当前优先级为 INT8 输入/量化元数据核验，以及 RK3566 devfreq/OPP/SCMI 与本地 CCF 时钟路径验证。
- DRM `.date` 最小修复（driver commit `b20a7ff5`）已由 NB #44 run [50001983674](https://github.com/njosd/panther-x2-armbian/actions/runs/50001983674) 完成编译/链接/modpost 验收；仅代表模块构建通过，不代表设备 ioctl 或无 shim Runtime 通过。
- NB #44 默认 DTB 实际使用 kernel-default Panther DTS：基础树已有 SCMI provider、PMU controller、`qos_npu` 和 `vdd_npu`，但没有 NPU device node、NPU OPP table 或 NPU power-domain 子节点。候选 overlay 的 `SCMI_CLK_NPU` 已在 driver commit `5a9931b4` 最小定义为 2。
- Panther NB #44 CI 已增加 base DTB + RKNPU overlay 离线编译门禁，检查 overlay 所需 base-DTB symbols 并生成 `.dtbo`；当前等待 PR #14 对应 CI 结果。详见[真实工作负载与 devfreq 专项审查](../reports/2026-12/PANTHER-X2-RK3566-REAL-WORKLOAD-AND-DEVFREQ-AUDIT-20261217.md)。INT8 量化元数据链路和 devfreq 运行时调频仍未完成。设备加载、probe、推理、timeout/reset 运行时行为尚未验证。当前 PR 均保持 Draft；没有安装、加载或修改 Panther X2 实机。
- 新增[真实工作负载与 devfreq 专项审查](../reports/2026-12/PANTHER-X2-RK3566-REAL-WORKLOAD-AND-DEVFREQ-AUDIT-20261217.md)：重新定级 MobileNet V1 4/4（成功样本均使用 DRM NULL shim）；INT8 量化参数/真实预处理/输出正确性仍缺证据。Linux 6.1.194 使用 `simple_ondemand`，源码采样周期 1s 与轮询 50ms 不匹配；devfreq init 返回值被 probe 忽略；SCMI RATE_SET 与动态调频尚未验证。

历史进度快照见下节，不作为当前状态。

## A2b/A3 最小恢复补丁进度（2026-12-17）

- 候选驱动分支：[work/rknpu-a2b-a3-minimal-recovery-20261217](https://github.com/njosd/rknpu-module/tree/work/rknpu-a2b-a3-minimal-recovery-20261217)，Draft PR [#3](https://github.com/njosd/rknpu-module/pull/3)。
- 已实现候选改动：dispatch/reset gate 与队列入队/领取/IRQ 完成同步；保存并同步注册 IRQ；共用 reset-and-cancel 收尾路径，timeout 恢复可取消旧任务，用户手动 reset 仅在所有 core 空闲时接受；job 脱离和 IOMMU 引用释放后才开放 dispatch；每个 job 使用私有 submit 参数副本；初始化所有 per-core list head；同步等待路径传播 timeout/cancel 结果及 fence 错误。
- 本节最初记录的 `886349fd` / run `49993600516` 是历史中间检查点，已由上方最新 head `e092d9b` / run `49999922032` 取代；后续 debugger、IRQ continuation、reset-resource 与 manual-reset gate 修复均已包含在最新候选并通过编译验收。**源码静态复核已收敛并冻结**，不代表运行时恢复已验证。
- reset/bypass/锁竞争或 IOMMU 重新 attach 失败时保持 fail-closed；设备端测试、模块加载和推理均留待集中实机阶段。

## 当前非实机工作清单（2026-12-17）

本清单取代下方 2026-12-15 历史计划表中的旧“未实现”状态。当前阶段只做源码、构建和交付流程工作；设备加载、推理、timeout 注入及 reset 验证留待集中实机测试。

| 工作项 | 当前状态 | 下一步边界 |
|---|---|---|
| A1 共享 IRQ 有效性检查 | **源码已迁入驱动仓库；NB 6.1.194 编译/链接通过** | 运行时 IRQ 行为留待集中实机验证；不再应用 Panther 旧 patch 0004。 |
| A2a IOMMU domain 引用所有权 | **现有代码已有 per-job 一次性持有/释放标记** | 随 A2b 生命周期修复核对其 acquire/release 路径；不另做泛化重构。 |
| A2b 单核 timeout/abort 生命周期 | **当前候选已通过 NB 6.1.194 编译；源码范围冻结，运行时待集中实机验证** | 只复核 core0 job slot、todo_list/task_num、IRQ 并发和 IOMMU 引用的终结所有权；不做多核 Panther 专项扩展。 |
| A3a 最小 dispatch freeze | **窄版 gate / dispatch_lock 已实现并通过 NB 编译；静态复核结束，不再扩展** | 只保留单核必需的 claim-to-commit 同步；完整 recovery state machine 和泛化框架继续延期。 |
| A3b reset/IOMMU fail-closed | **已有实现；NB 6.1.194 编译/链接通过** | 不重复源码审计；reset、IOMMU 恢复和失败保持冻结的运行时结果留待集中实机验证。 |
| A4 同步/NONBLOCK 全面统一 | **延期，不是当前任务** | 只有出现具体单核必经缺陷才考虑最小局部修复。 |
| P0 / NC 正式交付入口 | **规格已确认，生产 workflow 和同次构建 ABI 交接未完成** | 后续实现 NC 唯一入口、同次导出 release/config/Module.symvers/headers/provenance，再构建 RKNPU Debian 包及分离/整合 artifacts。 |
| 6.18 内核兼容 | **不在本轮验收范围** | 等 NB 6.1.194 lifecycle patch 栈收敛后，再以明确的 6.18 基线单独评估。 |

### 当前已关闭与明确不做

- NB 6.1.194 exact-header rknpu.ko 编译/链接验收已通过至最新 driver head `886349fd`（run `49993600516`）；不要重复构建已通过的同一 commit。
- 0002/0003/0004 与 GEM 兼容脚本为 **RETIRED DUPLICATES / PROVENANCE ONLY**；保留历史文件，不再应用或执行。
- 0001 devfreq-disable patch 不属于 NB 编译依赖；devfreq runtime 未验证，不在当前补丁任务中恢复。
- A2b 多核 peer-slot/peer-queue 专项修复、A3a 完整 recovery state machine、saved IRQ registry、泛化 dispatch-inflight 框架、A4 广泛 sync/NONBLOCK 重构均不在当前最小范围。
- 实机验证集中安排；当前不安装、不加载、不重启、不进行推理或故障注入。


保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 历史进度快照（2026-12-15）

- [RKNPU 故障修复实施计划（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)：逐项修复计划，包含 P0–P9 门禁；A1 patch 0004 已通过 strict patch apply、目标 kernel build、RKNPU module compile 与 modpost（run 49513911309）；尚未完成 IRQ 隔离运行时验证；A2 源码审计完成；已按 RK3566 单核目标收敛范围，并确认需与 A3 reset gate 配合，暂不提交独立 A2 patch；A3 源码审计与 A2 联合设计已完成，尚未制作代码补丁；A4 未开始。P0 的 NC 打包接口静态研究已完成，NC 生产 workflow 与同次 ABI 集成仍未实现。实机模块保持不动。
- [P0 构建基线静态审计（2026-12-15）](../reports/2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)：已固定上游源码、NB kernel commit、Panther config 和两条历史成功 CI；记录补丁应用来源不一致、构建流程差异和可重复构建待闭环事项。
- [RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：两次独立进程运行共 4/4 轮同 Context 推理成功；成功条件包含 DRM NULL shim 与 INT8 输入修正。源码审查确认 repeat 原始/修正版仅证据目录不同，历史 UINT8 探针未真正执行推理。
- [RKNPU 任务超时与 soft reset 源码路径审查（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-TIMEOUT-RESET-SOURCE-REVIEW-20261215.md)：实机模块 SHA256 已与 CI 构建产物闭环对应。静态审查发现 IRQF_SHARED 共享 IRQ 可在检查状态前置 irq_entry=true；invalid-status 返回不恢复该标志；同步 timeout abort 可能跳过 job slot 清理却释放 job，形成条件性 UAF/调度阻塞。reset 不清理 job slot、todo-list 或 task count。历史日志已不可恢复，历史是否触发仍未知；不复现故障。
- [RKNN Context 销毁与重建 B1 实机验证（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：同进程 C1 推理、outputs_release、destroy 后 C2 重新 init 并推理成功；两 Context 均正常销毁。测试使用 DRM NULL shim，单次成功不证明历史 timeout 已修复。
- [RKNN Runtime 初始化、推理提交与复位实机记录（2026-12-14）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：保留早期失败记录；Runtime 2.3.2 下 rknn_init()=0、rknn_inputs_set()=0；rknn_run()=-1 / failed submit，约 6 秒超时后执行 soft reset。后续成功复测见上方新报告。
- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](../reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：Linux 6.1.194 / TF SU08G 上模块已加载、NPU platform device 已绑定、DRM render node 已注册；当前构建明确禁用 devfreq。
- [NPU 电源域与本地时钟路径静态审计](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)：记录 SCMI clock、本地 CRU、genpd 和 candidate overlay 的静态关系及未决项。
- [活动 BL31 SCMI NPU callback 审计](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)：记录 BL31 NPU SCMI callback 的源码边界。
- [RK3566 Runtime 缺失与实机推理前置检查（历史快照）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-RUNTIME-PREFLIGHT-20261214.md)：记录较早的 Runtime 安装前检查；后续状态以 12-15 新报告为准。

## 历史实机能力判定快照（2026-12-15；不是当前修复进度）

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
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

## 历史修复计划快照（2026-12-15；旧状态由上方 2026-12-17 清单更新）

正式实施计划见 [RKNPU 故障修复实施计划](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)。

| 工作项 | 内容 | 状态 |
|---|---|---|
| P0 | 固定并复核可重复构建基线 | 静态接口研究完成；NC 生产 workflow、同次 ABI 导出/消费、DEB builder 与工具链锁定仍未实现；独立 baseline run 49510408061 已通过 kernel build 与 strict module/modpost |
| A1 | IRQ 有效性判定与 irq_entry 生命周期 | patch apply + kernel build + module/modpost passed in run 49513911309; runtime IRQ validation pending |
| A2 | 同步 timeout abort 的 job slot / task count / job 生命周期 | 源码审计完成；RK3566 适用性复核完成，需依赖 A3 reset gate 后制作 patch |
| A3 | soft reset 硬件结果、软件状态与失败回滚 | 源码审计及 A2 联合设计完成；实现未开始 |
| A4 | 同步 / NONBLOCK timeout 清理统一 | 未开始 |

执行顺序为 P0 静态接口审计 → A1 → A2 → A3 → A4 → 完整补丁栈复核 → 隔离环境验证 → P9 全流程与压力测试 → 正式稳定版候选。P0 静态接口审计已完成，但生产集成仍未完成，详见 [P0 构建基线静态审计](../reports/2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)。每项单独实施、单独验收和留档；当前实机不做模块替换、timeout 注入或 reset 测试。最终 P9 质量门禁：在 A1–A4、完整补丁栈和隔离验证全部通过后，再进行全流程、长时间、压力及系统共存测试。NC 打包接口静态研究已完成，转入 A1–A4 修复补丁制作；NC workflow/ABI 同次构建集成保留为 P0 生产关闭条件。


## 最终构建与交付入口：NC

RKNPU 修复补丁最终必须由 NC 唯一正式入口集成，遵循标准 Armbian-native 构建、patch/userpatches 集成和 Debian 包生成流程。NB 是 NC 内部复用的基础构建能力，不要求用户先独立运行 NB。

当前独立 RKNPU CI 只负责源码补丁应用、编译、modpost 和故障定位；当前 TF 镜像封装流程只作为阶段性验证。两者均不是最终生产打包入口。NC 必须从同一次 Armbian 原生构建导出精确 kernel release、最终 config、Module.symvers、headers 和 provenance，再构建匹配的 RKNPU Debian 包。TF 测试和 eMMC 最终交付使用同一 NC 构建体系，不分叉打包流程。

NC 规格见 [NC 构建与交付模型](../architecture/PANTHER-X2-NC-OUTPUT-MODEL.md)。NC workflow 及 ABI 导出/消费流程尚待实现。


## A1 候选补丁（2026-12-15）

- [A1 共享 IRQ 与 irq_entry 修复设计（历史来源记录）](../reports/2026-12/PANTHER-X2-RKNPU-A1-SHARED-IRQ-PATCH-DESIGN-20261215.md)
- 旧 patch `0004` 已迁移至驱动仓库并通过 NB 6.1.194 模块构建；Panther 副本标记为 RETIRED DUPLICATE，仅保留历史来源，不再应用。
- 目标构建：[NB 6.1.194 migration run 49985799206](https://github.com/njosd/panther-x2-armbian/actions/runs/49985799206)；仅编译/链接验证，运行时 IRQ 行为仍未验证。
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
