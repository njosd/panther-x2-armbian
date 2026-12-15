# RKNPU A1：共享 IRQ 有效性与 irq_entry 生命周期修复设计

- 日期：2026-12-15
- 目标源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标文件：`src/rknpu_job.c:rknpu_irq_handler()`
- 关联：P0 固定构建基线；后续 A2 同步 timeout abort 清理、A3 soft reset 状态恢复
- 当前状态：**候选补丁已制作，待应用/编译审查；不是已验证修复**

## 1. 已确认的原始控制流

原 handler 在取得 `subcore_data->job` 后，先将 `job->irq_entry[core_index]` 置为 true，再读取 INT_STATUS。若 `rknpu_fuzz_status(status)` 与 job 的预期 `int_mask` 不匹配，handler 记录 invalid status、清中断并返回，但没有恢复 `irq_entry`。

由于 IRQ 使用 `IRQF_SHARED`，同一 IRQ line 上的其他设备中断也可能调用该 handler。对无 NPU status 的共享中断，旧逻辑会错误地把它当作 NPU handler 进入，并可能污染活动 job 的 irq_entry。

同步 timeout abort 仅在 `irq_entry == false` 时清除匹配的 `subcore_data->job` 并扣减 task_num。因此错误置位会使 abort 跳过 slot 清理；job 随后仍被释放。这是源码可达的条件性风险，历史失败是否实际经过该分支仍未知。

## 2. A1 候选补丁的最小改动

文件：`patches/rknpu/0004-fix-shared-irq-validation-before-job-entry.patch`

1. 在 `irq_lock` 保护下读取 NPU INT_STATUS。
2. 当 INT_STATUS 为 0 时返回 `IRQ_NONE`，不清 NPU 状态、不置位 irq_entry，也不调用 job scheduler；这是共享 IRQ 不属于 NPU 的情形。
3. 当 NPU status 非零但当前没有活动 job 时，清除 NPU 中断并保留原有 `rknpu_job_next()` 调度行为。
4. 当活动 job 的 status 非零但不匹配预期 mask 时，先在锁内捕获 required mask、raw status 和 task counter，再解锁记录日志并清中断；不置位 irq_entry。
5. 只有 status 与当前 job 的预期 mask 匹配时，才在锁内设置 irq_entry 和 int_status，然后执行原有清中断与 `rknpu_job_done()`。

## 3. 锁与生命周期边界

- MMIO status read 与 job 指针/预期 mask 的读取在同一 `irq_lock` 临界区，避免检查过程中 job slot 被并发修改。
- 无效状态分支在解锁后不再解引用 job 指针；日志参数使用锁内捕获的局部副本。
- 有效状态分支仍保留原有 irq_entry 标记语义，标记后再解锁并调用 job_done。
- 该补丁不试图解决有效 IRQ handler 与 timeout abort 的完整并发生命周期；A2 必须进一步审查 abort 与 handler 完成之间的同步。
- 不改 task_num 记账、不清理 todo_list、不改 IOMMU domain refcount、不触碰 reset 控制。

## 4. 必须验证的项目

静态/构建验证：
- patch 0001–0004 顺序应用到固定 RKNPU commit。
- `git diff --check` 通过。
- 确认 status=0 分支返回 IRQ_NONE 且不触发 job->irq_entry。
- 确认 invalid non-zero status 分支不设置 irq_entry，且解锁后不再解引用 job。
- 确认 valid status 分支只设置一次 irq_entry 并调用 job_done。
- 对 Panther X2 真实 config 完成模块编译与 strict modpost。

后续源码审查：
- A2 检查 abort 是否可能在有效 handler 尚未完成时释放 job；不能仅依赖 100ms sleep 作为生命周期保证。
- 检查共享 IRQ 上 status 读取、清除寄存器语义是否与 RK3566 NPU INT_STATUS/INT_CLEAR 定义一致。

不进行设备加载、推理、主动中断或 soft reset 测试。A1 候选补丁编译成功也不代表历史根因已证实或实机修复已验证。


## 5. 当前仓库与 CI 进度

- A1 patch 文件已提交：`patches/rknpu/0004-fix-shared-irq-validation-before-job-entry.patch`
- Patch commit：`dd361153f8d3f9248d15d54f048d161628d25eb9`
- 独立编译 workflow 已加入 patch 0004 的顺序应用与关键源码断言：commit `0339f7992556cf11d65be377f291326eb858ba01`
- 对应 CI run：`49513600030`，patch apply 与源码断言已通过；kernel build 正在进行，module strict modpost 尚未开始。
- P0 静态打包接口审计已补充记录：commit `f3b8b57eb061bd8dfbe7bf8e7df30b07807276ec`。NC 内部步骤边界已足够明确，生产 workflow/ABI 集成仍未实现。
- 当前状态因此为：**A1 PATCH APPLY PASS — KERNEL BUILD IN PROGRESS**；不得标记 STATIC PASS 或 BUILD PASS。


## 6. CI 进展更新（2026-12-15）

- 先前无 A1 patch 的 strict baseline run `49510408061` 已成功完成：固定 NB 6.1.194 kernel + Panther X2 config 编译成功，RKNPU module 编译和 strict modpost 成功，vermagic 为 `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`。Artifact ID `16867071861`，SHA256 `884329c9e6fe7d7ea849fd6a041d26bb7c8656de722cb5e101d4fceb71d4f842`。该结果证明基线构建环境可用，不证明 A1 patch。
- A1 run `49513911309`：patch application / exact-context checks passed；kernel build in progress；module build/modpost pending。
- 因此 A1 当前状态：`PATCH APPLY PASS — KERNEL BUILD IN PROGRESS`，不能标记 BUILD PASS。


## 6. Strict build result update（2026-12-15）

A1 patch 0004 已在 run `49513911309` 完成 strict patch apply、目标 kernel build、RKNPU module compile 和 modpost；job `152441361901` conclusion=success。Artifact `16868479637` 的 digest 为 `sha256:b555dcdc622afb3fbd7e0b3c9415991c56a1db8e1ccb24616d0312f9b394301c`。因此状态更新为 **PATCH APPLY PASS / STRICT BUILD PASS**；隔离 IRQ 运行时测试和 Panther X2 实机行为仍未验证，不能标记完整 A1 PASS。
