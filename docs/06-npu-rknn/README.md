# NPU 与 RKNN

## 最终解决方案统一实施计划（2026-12-17）

当前统一路线见 [Panther X2 RK3566 RKNPU 最终解决方案统一实施计划](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-FINAL-SOLUTION-IMPLEMENTATION-PLAN-20261217.md)。该计划统一覆盖 DRM `.date` 正式兼容、INT8 正常应用路径、RKNPU job 生命周期与 reset 恢复、RK3566 devfreq/OPP/SCMI/CRU/电源域研究，以及 NC 正式构建交付。

**总验收原则：** 正式系统必须在移除所有测试专用 shim、hook、临时绕过和探针后仍能正常工作。测试工具只负责验证，不能成为产品功能成立的条件。当前 A2b CI 通过仅代表静态检查、模块构建与 modpost 通过，不代表实机运行时验收。未经单独授权，不进行实机模块替换、推理、reset、频率切换或系统配置变更。


保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 当前进度（2026-12-15）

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
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

## 修复实施状态

正式实施计划见 [RKNPU 故障修复实施计划](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-REPAIR-IMPLEMENTATION-PLAN-20261215.md)。

| 工作项 | 内容 | 状态 |
|---|---|---|
| P0 | 固定并复核可重复构建基线 | 静态接口研究完成；NC 生产 workflow、同次 ABI 导出/消费、DEB builder 与工具链锁定仍未实现；独立 baseline run 49510408061 已通过 kernel build 与 strict module/modpost |
| A1 | IRQ 有效性判定与 irq_entry 生命周期 | patch apply + kernel build + module/modpost passed in run 49513911309; runtime IRQ validation pending |
| A2 | 同步 timeout abort 的 job slot / task count / job 生命周期 | 源码审计及联合设计完成；A2 代码未开始，等待 A3a 基础接口 build 验证 |
| A3 | soft reset 硬件结果、软件状态与失败回滚 | A3a recovery/freeze 基础补丁已制作；CI build pending；未接入旧 abort |
| A4 | 同步 / NONBLOCK timeout 清理统一 | 未开始 |

执行顺序为 P0 静态接口审计 → A1 → A2 → A3 → A4 → 完整补丁栈复核 → 隔离环境验证 → P9 全流程与压力测试 → 正式稳定版候选。P0 静态接口审计已完成，但生产集成仍未完成，详见 [P0 构建基线静态审计](../reports/2026-12/PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)。每项单独实施、单独验收和留档；当前实机不做模块替换、timeout 注入或 reset 测试。最终 P9 质量门禁：在 A1–A4、完整补丁栈和隔离验证全部通过后，再进行全流程、长时间、压力及系统共存测试。NC 打包接口静态研究已完成，转入 A1–A4 修复补丁制作；NC workflow/ABI 同次构建集成保留为 P0 生产关闭条件。


## 最终构建与交付入口：NC

RKNPU 修复补丁最终必须由 NC 唯一正式入口集成，遵循标准 Armbian-native 构建、patch/userpatches 集成和 Debian 包生成流程。NB 是 NC 内部复用的基础构建能力，不要求用户先独立运行 NB。

当前独立 RKNPU CI 只负责源码补丁应用、编译、modpost 和故障定位；当前 TF 镜像封装流程只作为阶段性验证。两者均不是最终生产打包入口。NC 必须从同一次 Armbian 原生构建导出精确 kernel release、最终 config、Module.symvers、headers 和 provenance，再构建匹配的 RKNPU Debian 包。TF 测试和 eMMC 最终交付使用同一 NC 构建体系，不分叉打包流程。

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


## A3a recovery/freeze 基础补丁（2026-12-15）

- 工作分支：`work/rknpu-a3a-recovery-primitives-20261215`（未合并 main）。
- Patch：`patches/rknpu/0005-add-recovery-freeze-primitives.patch`。
- [A3a 实施报告](../reports/2026-12/PANTHER-X2-RKNPU-A3A-RECOVERY-FREEZE-IMPLEMENTATION-20261215.md)
- Run `49529088527` 已通过五补丁 apply/static-check，kernel/module/modpost 正在进行；未取得 build pass。
- 该补丁只加入恢复状态、dispatch-inflight、IRQ 编号记录及 begin/finish 基础接口；尚未接入旧 timeout abort，不能单独视为 timeout/reset 修复。
- 实机未操作。


### A2 实现前的最终生命周期核对

- 同步 job 也必须使用 job 私有 args 快照，避免 quarantine 持有 ioctl 调用者参数指针；按 ABI 明确回写输出字段。
- `rknpu_job_schedule()` 必须返回错误，并明确记录 IOMMU ref ownership；get 失败不得进入旧 abort 的无条件 put。
- 新增 `schedule_inflight` 与现有 `dispatch_inflight` 一起形成 freeze drain。
- queued-only timeout 可 unlink 后安全终结；active/dispatching timeout 必须进入 device-wide recovery。
- 详细分析已写入 [A2/A3 recovery lifecycle design](../reports/2026-12/PANTHER-X2-RKNPU-A2-A3-RECOVERY-LIFECYCLE-DESIGN-20261215.md)。


### A3a freeze primitives 静态复核

0005 已完成再次静态复核：dispatch gate/drain、IRQ number 登记、synchronize_irq 和 recovery state gating 的控制顺序符合设计；未发现新增静态阻断项。此结论不代表 A2/A3 完成，0005 仍未接入旧 abort/reset 路径。


### A2a/A2b 拆分

源码核实了 IOMMU get 成功才持有 domain ref；IRQ handler 还可能直接续交 PC 分段任务。A2 因此拆为 A2a 参数/schedule/ref ownership 基础和 A2b completion/abort/quarantine，避免把首次 IRQ 错当 job 完成。

A2a 新增核实：统一私有 submit args 应在共同 submit 层显式回写同步 ABI 输出字段（task_counter、hw_elapse_time、AUTO core_mask、fence_fd），NONBLOCK 不保留调用方参数指针。具体依据见 A2/A3 lifecycle design 第 12 节。



## A2a 私有参数与 schedule ownership 候选补丁（2026-12-15）

- [A2a 实施记录](../reports/2026-12/PANTHER-X2-RKNPU-A2A-PRIVATE-ARGS-SCHEDULE-IMPLEMENTATION-20261215.md)
- Patch：`patches/rknpu/0006-private-submit-args-and-schedule-ownership.patch`（commit `51dac58db89adbac60fe3e7f64220ffe3a17618a`）；其余精确源码变更由 `scripts/rknpu/apply-a2a-schedule.py` 与 `scripts/rknpu/apply-a2a-job-header.py` 完成。
- 同步与 NONBLOCK job 改用私有 args；共同 submit 层显式回写 task_counter、hw_elapse_time、AUTO core_mask、fence_fd。
- schedule 返回 int，IOMMU get 成功后在 irq_lock 下复查 READY 才入队；get 失败或 freeze 竞态不进入旧 abort 的无条件 put 路径。
- 新增 schedule_inflight drain、AUTO core task_num 锁保护，以及 schedule_done completion，避免 NONBLOCK job 在 schedule 线程仍使用 job 时被 cleanup work 释放。
- 前一版 CI `49540565373` 已通过 apply/静态检查并进入 kernel build；最新 patch 对应 run `49540836286` pending，暂不能给最新版本编译结论。
- `rknpu_job_timeout_clean()` 仍可能在同步 submit waiter 使用 job 时调度 cleanup_work 释放 job；虽然 cleanup_work 已对所有 job 初始化，该同步 waiter 生命周期冲突仍属于 A4 未解决项。
- 旧 abort/completion terminal ownership、device-wide detach/quarantine、真实 reset/IOMMU 错误处理仍未修复；A2b/A3b/A4 未完成，严禁实机部署。
