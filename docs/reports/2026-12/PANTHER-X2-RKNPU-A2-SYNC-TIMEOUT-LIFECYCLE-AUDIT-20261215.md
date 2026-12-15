# RKNPU A2：同步 timeout abort 与 job 生命周期审计

- 日期：2026-12-15
- 目标源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 主要文件：`src/rknpu_job.c`、`src/rknpu_drv.c`、`src/include/rknpu_drv.h`、`src/include/rknpu_job.h`
- 前置：A1 patch 0004（共享 IRQ 状态验证）已提交，CI 尚未完成
- 当前状态：**A2 源码审计完成；修复设计待收敛；尚未制作 A2 patch**
- 范围：同步 job 的 timeout、队列/slot/task_num、IOMMU refcount、IRQ handler 与 job free 生命周期。不做设备操作。

## 1. 确认的控制流

同步路径位于 `rknpu_submit()`：

1. `rknpu_job_schedule(job)`
2. 对 PC job 调用 `rknpu_job_wait(job)`
3. 复制 task_counter、读取 `job->ret`
4. 成功则直接 `rknpu_job_cleanup(job)`；失败则调用 `rknpu_job_abort(job)`

`rknpu_job_schedule()` 先调用 `rknpu_iommu_domain_get_and_switch()`，成功后才将 job 加入各 core 的 todo_list、增加 task_num，并尝试放入空闲 subcore slot。

## 2. 已确认的缺陷/风险

### A2-F1：排队中的 job 可能被释放但仍留在 todo_list

`rknpu_job_wait()` 在 `job->last_task == NULL` 时尝试从 todo_list 移除 job，但循环使用 `i < job->use_core_num`，把“参与 core 数量”当成“core index 上界”。

- 仅使用 core1 时，use_core_num=1，循环只检查 core0 的 todo_list，实际 core1 链表节点可能未移除。
- 使用 core1+core2 时，use_core_num=2，循环只检查 core0/core1，漏掉 core2。
- 找到并 `list_del()` 时也没有同步扣减对应 subcore_data->task_num。
- 随后同步 submit 错误路径会进入 abort 并释放 job；若链表节点仍挂在 todo_list，后续 scheduler 可解引用已释放对象（UAF）。

这不是推测性的硬件问题，是由 core mask 与循环索引语义不一致造成的源码缺陷。

### A2-F2：abort 不负责完整解除 job 的队列/slot 所有权

`rknpu_job_abort()` 只对匹配的活动 slot 执行：
`job == subcore_data->job && !job->irq_entry[i]`。
它没有统一遍历所有 core 来解除 job 的 todo_list 节点，也没有统一核对/扣减每个 core 的 task_num。

因此 queued job、部分多核 job、已经进入 IRQ 的 job 会走不同清理分支；释放 job 前没有一个明确的“所有 slot 与链表均不再引用该 job”的不变量。

### A2-F3：IOMMU domain refcount 的 acquire/release 不配对

- schedule 中 `rknpu_iommu_domain_get_and_switch()` 失败时，函数设置 `job->ret` 并返回，未获得 domain ref。
- submit 的错误路径仍调用 `rknpu_job_abort()`；abort 无条件执行 `rknpu_iommu_domain_put()`，可能对未获取的 ref 做减法。
- 正常 IRQ completion 在最后一个 core 完成时执行一次 domain_put。
- 若同步 wait 已超时、completion 在 abort 的延迟窗口内又完成，abort 仍无条件 domain_put，存在重复释放风险。

当前 job 没有记录是否成功取得 domain ref，也没有明确由 completion 或 abort 中哪一方唯一负责 release。

### A2-F4：100ms sleep 不是 IRQ/job 生命周期同步

abort 先 domain_put、`msleep(100)`，然后在 irq_lock 下检查 slot，最后可能 reset 并直接 free job。固定延迟无法证明：
- 所有共享 IRQ handler 已退出；
- 已经从 slot 取出 job 指针的 handler 不会继续访问 job；
- 多核各 core 的 handler 均不再引用 job；
- job completion 与 abort 只有一个终结者。

A1 只能避免一类错误 IRQ 置位 irq_entry；它不能单独建立上述生命周期保证。

### A2-F5：task_num 与队列状态存在失配风险

schedule 对每个选中 core 增加 task_num；job_done 在该 core 最终完成时扣减。abort 的扣减仅发生在活动 slot 匹配且 irq_entry=false 的分支。排队 job 被 wait 路径移除时没有扣减。故失败路径可能造成 task_num 泄漏或重复扣减。

## 3. A2 修复必须建立的不变量

1. **单一终结权**：completion 与 abort 只能有一方将 job 从 ACTIVE/QUEUED 转为 TERMINAL，并承担 IOMMU ref release 与最终 cleanup。
2. **无残留引用**：free 前，所有选中 core 的 subcore slot 均不再指向 job，所有 todo_list 节点均已 unlink。
3. **精确记账**：每个 core 的 task_num 只对实际入队的 job 增加一次、只扣减一次；queued、active、completed、aborted 各路径都有可证明的配对。
4. **IRQ quiescence**：不能以 sleep 作为保证；需要在进程上下文等待可能正在运行的 IRQ handler 退出，且要能覆盖每个已注册 IRQ。当前 `rknpu_register_irq()` 取得 IRQ number 后未保存到 rknpu_device，需评估保存 IRQ number 的最小改动。
5. **不在 irq_lock 内睡眠**：队列/slot/state 原子变更放在 irq_lock 临界区；IRQ 同步、IOMMU 操作、reset、等待与释放在锁外执行。
6. **多核按 mask 遍历**：遍历 `config->num_irqs` 并检查实际 core_mask，不能用 use_core_num 作为 core index 上界。

## 4. 候选修复结构（尚未提交代码）

建议 A2 分成三个小层次，但作为同一生命周期修复项审查：

- **A2.1 所有权/状态字段**：增加明确的 job lifecycle state 与 domain_ref_held（或等效的一次性 ownership 标记），状态转换受 irq_lock 保护；避免只靠 job->ret/irq_entry 推断所有权。
- **A2.2 原子 detach helper**：在 irq_lock 下遍历全部 core，逐个解除匹配 slot、逐个 unlink job->head[i]，仅对确实从 QUEUED/ACTIVE accounting 中移除的 core 扣减 task_num；helper 返回需要执行的后续动作，不在锁内 sleep。
- **A2.3 IRQ quiescence + single cleanup**：保存每个已注册 IRQ number；abort 在 detach 后对关联 IRQ 调用 synchronize_irq，再由唯一终结者释放 domain ref 并 free job。正常 completion 也需通过状态/引用规则避免与 abort 重复终结。

注意：需要先确认 `rknpu_job_done()` 的多核提交分段语义，以及一个 job 在多个 core 上同时 active/queued 时的状态表达；不能简单加一个全局 bool 就把合法多核 completion 误判为重复完成。

## 5. 暂不纳入 A2 的问题

- NONBLOCK timeout-clean 的统一与清理策略归 A4；但 A2 helper 设计必须考虑未来能被 NONBLOCK 路径复用。
- `rknpu_soft_reset()` 对软复位标志、硬件复位失败回滚和软件状态恢复归 A3。
- 当前 timeout-clean 中以微秒差值与毫秒 timeout 直接比较的单位问题（`ktime_us_delta()` 对比 `args->timeout`）记录为 A4 的独立检查项；不要混入 A2 首个补丁。
- 不在 A2 修改 IRQ status mask 语义（A1）。

## 6. 验证要求

- 用不同 core mask 的静态测试矩阵：core0、core1、core2、core0+1、core1+2、全 core（按硬件 config 可用项）。
- 排队中 timeout、active timeout、completion 与 timeout 同时发生、IOMMU domain acquire 失败、IRQ handler 已取出 job 指针后 abort、部分多核 core 已完成等路径逐项检查。
- 检查 task_num 与链表/slot 在每条路径上的增加/扣减配对。
- patch apply、`git diff --check`、固定 ABI 的 strict module build/modpost。
- 不执行设备加载、推理、reset 或压力测试；真实设备验证需后续单独授权。

## 7. A1/A2 依赖关系

A1 处理共享 IRQ 归属和 irq_entry 标记时序；A2 处理 job 的最终所有权与回收。A2 不应把 `irq_entry` 当成唯一生命周期锁。即使 A1 CI 通过，也必须独立完成 A2 的状态机与 IRQ quiescence 审查。


### A2-F6：abort 在硬件 quiescence 前释放 IOMMU domain ref

`rknpu_job_abort()` 的当前顺序是先 `rknpu_iommu_domain_put()`，然后 sleep 100ms，再做 slot 检查，最后才调用 soft reset。domain refcount 归零后，其他提交可能进入 domain switch；而旧 job 的硬件访问尚未由 reset 证明停止。此顺序使“domain 不再被使用”的记账早于硬件停止，可能造成 IOMMU domain 生命周期与设备 DMA 生命周期脱节。

A2 必须将 domain ref release 放到 job 已终结、硬件已安全停止、IRQ handler 已 quiesce 之后；A3 负责保证 reset 的实际执行结果和失败时的调度冻结。A2 不能把当前 `rknpu_soft_reset()` 无条件视为 reset 成功。

### A2-F7：job completion 的 per-core 与 global 终结缺少统一串行化

`rknpu_job_done()` 先在锁外更新 `submit_count`，随后在锁内清当前 core slot / task_num，再在锁外执行 `interrupt_count` 最终递减、domain_put、设置 DONE、唤醒 waiter。abort 可以在这些阶段之间并发进入。修复不能只给 abort 增加一个状态字段；必须将“每 core 完成记账”和“全 job 唯一终结权”放入同一可证明的锁/状态协议，并保留多核任务分段提交语义。
