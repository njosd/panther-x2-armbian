# RKNPU A3a Recovery/Freeze Primitives Implementation Report

Date: 2026-12-15

## Scope and source baseline

- RKNPU source: `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- Kernel validation target: `6.1.194-legacy-rockchip64`
- Device topology: RK3566, `num_irqs=1`, `core_mask=0x1`
- Work branch: `work/rknpu-a3a-recovery-primitives-20261215`
- Patch: `patches/rknpu/0005-add-recovery-freeze-primitives.patch`

## Implemented in patch 0005

1. Add explicit recovery states: READY, FREEZING, RESETTING, RESTORING_IOMMU, RECOVERY_REQUIRED.
2. Add `dispatch_inflight` and a waitqueue. `rknpu_job_next()` checks READY under the same `irq_lock` used to dequeue and publish the active slot; it increments the in-flight counter before dropping the lock and decrements it after `rknpu_job_commit()`.
3. Add per-core IRQ number and registration tracking after successful `devm_request_irq()`.
4. Add `rknpu_recovery_begin()`: serialize on reset_lock, atomically publish FREEZING, wait for dispatch-inflight to drain, synchronize every registered NPU IRQ, then publish RESETTING.
5. Add `rknpu_recovery_finish()`: publish READY on proven success or RECOVERY_REQUIRED on failure, update legacy `soft_reseting`, wake synchronous waiters, and release reset_lock.
6. The IRQ handler returns IRQ_NONE for zero NPU status (A1 behavior); when recovery is not READY, it clears a nonzero NPU status and returns without acquiring or dereferencing a job pointer.

## Deliberately not connected yet

Patch 0005 does **not** call recovery_begin/finish from the legacy timeout abort or from `rknpu_soft_reset()`. This is intentional: the old abort still puts the IOMMU reference before reset, ignores reset failure, and frees the job unconditionally. Wiring the new freeze API into that path before A2 terminal ownership, queue/slot detach, IOMMU ref ownership, and quarantine exist would create a false impression that the timeout lifecycle is safe.

Also not implemented yet:
- submit/schedule READY recheck after IOMMU domain acquisition (A2 must add schedule-inflight so recovery waits for in-progress IOMMU gets);
- unique completion-vs-abort terminal ownership;
- per-core task accounting and unified detach;
- persistent synchronous args snapshot / quarantine-safe lifetime;
- checked hardware reset and IOMMU attach restore;
- recovery failure quarantine and remove/unbind policy.

Therefore patch 0005 is infrastructure only, not a standalone timeout/reset fix.

## Validation

- Run `49529088527`, head commit `77505c03032643d341b3847516fd5668f15628f1`.
- Five-patch application step completed successfully, including patch 0005 after patches 0001–0004.
- Latest observed job state: ARM64 dependencies and exact kernel checkout completed; vendor MHI NSS patch stage completed; exact NB kernel build is in progress; RKNPU module compile and strict modpost are pending.
- Earlier failed runs were patch-authoring failures only; they did not reach kernel build. The latest run is the first to pass the complete five-patch apply/static-check step.
- No artifact or build-pass claim is made until the run completes.

## Safety boundary

No module was loaded or replaced on Panther X2. No system configuration, driver, service, storage, or network state was changed. No inference or reset test was run.

## Next implementation step

Continue with A2 against the same patch stack: add terminal ownership and one-time IOMMU ref ownership, make schedule recheck READY after domain get, unify queue/slot/task_num detach, synchronize IRQ before resource release, and quarantine resources if hardware quiescence cannot be proven. Only after A2 is connected should A3b wire begin/reset/finish into the actual timeout recovery path.


## Additional concurrency boundary

The current dispatch counter covers dequeue-to-`rknpu_job_commit()` initiated through `rknpu_job_next()`. A PC segment resubmitted directly from `rknpu_job_done()` runs inside the IRQ handler; the recovery begin path's subsequent `synchronize_irq()` waits for that handler to finish. A2 must preserve this ordering and must not treat dispatch-inflight alone as complete quiescence. A2 must also add schedule-inflight around IOMMU get and queue insertion; patch 0005 does not yet cover that path.

Successful `rknpu_recovery_finish()` publishes READY and wakes synchronous waiters but does not itself kick preserved queued jobs. The A2/A3b caller must explicitly resume eligible queues only after successful cleanup and before/after READY publication according to the finalized ordering.


## 7. Patch 0005 静态复核补充（2026-12-15）

在 A2 接线前再次逐段复核 0005：

- `job_next()` 在同一个 `irq_lock` 临界区内检查 READY、从 todo_list 摘链、设置 active slot 并增加 dispatch_inflight；freeze 发布 FREEZING 后不会再有新的该路径 dispatch 开始。
- dispatch_inflight 在可能触发 `rknpu_job_commit()` 的调用返回后递减；多核 run_count 未归零的路径也会递减本次 dispatch 计数。
- recovery begin 在进程上下文持有 reset_lock，发布 FREEZING 后等待 dispatch drain，再对已登记 IRQ 执行 synchronize_irq，之后才推进 RESETTING。
- IRQ handler 在非 READY 状态下不再读取/写入 job 生命周期字段，只清除 NPU status 并返回 IRQ_HANDLED。
- IRQ number 仅在 request_irq 成功后登记；RK3566 的单 IRQ 路径同样覆盖。

当前未发现需要在 0005 上立即追加的静态阻断项。它仍然只是 freeze primitives：不等待 schedule_inflight（由 A2 增加）、不管理 job terminal owner/ref/accounting/quarantine，也不调用硬件 reset。故此复核不代表完整 recovery 安全性已建立。

## RK3566 单核减法审计（2026-12-15）

项目目标已明确收敛为 RK3566 单核。重新审查 patch 0005 后，确认其中仍有两处从通用/多核实现继承的自定义复杂度，不能直接当作最终设计：

- `irq_nums[RKNPU_MAX_CORES]` 与 `irq_registered[RKNPU_MAX_CORES]`：项目 C 只需要一个已注册 NPU IRQ，应在后续重整 patch series 时改为单一 `npu_irq` 与 `npu_irq_registered`，不为多 IRQ 配置保留自定义数组。
- recovery begin/finish 对 `config->num_irqs` 循环同步 IRQ、唤醒各 core waiter：目标配置只有一个 IRQ 和一个 core，应收敛为单 IRQ 同步及 `subcore_datas[0]` waiter 唤醒。

上游原有的 `subcore_datas[RKNPU_MAX_CORES]` 等结构不在本次自定义补丁中重构；它们属于固定 upstream 数据结构，贸然改动会扩大补丁范围。只移除项目新增、对 RK3566 无用的多核抽象。

另外，patch 0005 的 recovery enum 中 `RESTORING_IOMMU` 当前没有独立状态转换；若后续实现没有实际等待/分支依赖，应删除该状态，把 IOMMU 恢复作为 RESETTING 事务内部步骤。不要为日志阶段而增加状态。

以上是静态审查发现，尚未修改 patch 0005，也没有重新运行 CI。下一步应在统一整理 patch series 时一次性调整并重新检查 patch apply 与真实配置构建，避免直接手改已编号 patch 导致 hunk/series 不一致。
