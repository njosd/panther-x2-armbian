# Panther X2 RKNPU A2/A3 联合恢复与任务生命周期设计（2026-12-15）

- 固定驱动源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标内核：`6.1.194-legacy-rockchip64`
- 目标硬件：RK3566，`num_irqs=1`、`core_mask=0x1`
- 本文性质：源码级设计基线；**不是已实现补丁，也不是运行时验证结论**
- 实机边界：不加载、不替换模块，不触发推理、timeout 或 reset。

## 1. 本轮重新核对的直接源码事实

1. `rknpu_job_schedule()` 先调用 `rknpu_iommu_domain_get_and_switch()`，成功后才入队；失败时设置 `job->ret` 并返回。随后同步 submit 的错误路径仍会调用 `rknpu_job_abort()`。
2. `rknpu_job_abort()` 当前无条件 `rknpu_iommu_domain_put()`，因此 schedule 获取失败时也可能错误减计数。
3. 正常完成在 `rknpu_job_done()` 最后一个 core 完成时执行 domain_put；timeout abort 与 completion 没有统一终结权，存在重复 put/竞态窗口。
4. `rknpu_job_schedule()` 在 domain get 后、进入 `irq_lock` 入队前没有再次检查 reset/freeze 状态。
5. `rknpu_job_next()` 在锁外检查 `soft_reseting`，锁内取队列节点并设置 active slot，解锁后才调用 `rknpu_job_commit()`。因此“已取出队列、尚未提交寄存器”的窗口必须被 freeze 等待覆盖。
6. `rknpu_job_done()` 在锁外更新 `submit_count`，随后才锁内清 slot/task_num；最后一个 core 的 domain_put、DONE 标志与 waiter 唤醒又在锁外执行。abort 可与这些阶段交错。
7. `rknpu_register_irq()` 使用 `IRQF_SHARED`，成功 request 后没有把 IRQ number 保存进 `rknpu_device`。
8. `synchronize_irq()` 只能等待已进入的 handler 退出，不能阻止未来共享 IRQ 再次进入。因此 handler 自身也必须遵守 recovery state gate，冻结时不能再取得 job 指针或调度新任务。
9. `rknpu_job_alloc()` 目前只为 NONBLOCK job 复制 `rknpu_submit`；同步 job 的 `job->args` 指向 ioctl 调用者内存。若 reset 失败需 quarantine 并让 ioctl 返回，不能让被保留 job 继续持有调用者栈指针。
10. `rknpu_job_wait()` 的 queued-job 清理路径会 unlink 节点，但没有同步扣减 `task_num`；该路径也必须纳入统一 detach/accounting helper。

## 2. 必须维持的不变量

### 2.1 Device recovery state

设备状态由 `irq_lock` 保护，recovery mutex 串行化完整恢复事务：

- `READY`：允许 submit、入队和 dispatch。
- `FREEZING`：拒绝新 submit/入队；不再从 todo_list 取新任务；等待已开始的 dispatch/commit 退出。
- `RESETTING`：dispatch-inflight 为零，已注册 NPU IRQ 已同步，执行硬件 reset。
- `RESTORING_IOMMU`：执行并检查 IOMMU detach/attach 或等价恢复步骤。
- `RECOVERY_REQUIRED`：任一步骤失败后保持冻结；不能假报成功或自动恢复 READY。

不能再用 `soft_reseting` 单一 bool 表达全部状态，也不能把 bypass 或 mutex busy 映射为 reset 成功。

### 2.2 Job terminal ownership

Job 的最终终结权必须在 `irq_lock` 下唯一认领：

- `ALLOCATED`：尚未获得排队资源。
- `QUEUED/ACTIVE`：已入队或至少一个 core slot 已持有该 job；多核时可能跨 core 同时呈现 queued/active，因此 per-core 链表/slot 仍是事实来源。
- `COMPLETED`：最后一个选中 core 的全部分段任务已完成，IRQ completion 赢得终结权。
- `ABORTING`：timeout/错误路径赢得终结权；后续 IRQ 不得再完成该 job、put domain ref 或唤醒另一个终结路径。
- `QUARANTINED`：reset/IOMMU 恢复失败，硬件是否停止 DMA 无法证明；job/task/GEM/IOMMU 资源保留，不 free。

不能仅以 `irq_entry[]` 或 `job->ret` 判断终结权。

### 2.3 Per-core accounting

新增或等价实现一个受 `irq_lock` 保护的 `accounted_core_mask`：

- 入队时对每个实际入队 core 增加 task_num，并设置对应 bit。
- 正常 core completion 或 abort detach 仅在 bit 仍置位时扣减一次并清 bit。
- 同一 helper 负责 unlink `job->head[i]`、清除匹配的 `subcore_data[i].job` 和更新 task_num。
- 所有 core 遍历必须以 `config->num_irqs` 和实际 `core_mask` 为准，不使用 `use_core_num` 作为数组下标上界。
- wait 的 queued-job 退出路径不再自行做一套不完整 unlink；统一调用 accounting/detach 原语或把 detach 留给唯一 abort owner。

这既覆盖 RK3566 单核，也避免把驱动改成只适用于 core0。

### 2.4 IOMMU reference ownership

增加受 `irq_lock` 保护的 `iommu_ref_held`（或严格等价的 claim/release helper）：

- 只有 `rknpu_iommu_domain_get_and_switch()` 成功后才置位。
- completion 或 abort 只能有一方把它从 true 原子认领为 false。
- get 失败、freeze 后入队被拒绝等路径不得 put 未取得的引用。
- abort 必须在硬件停止且 IRQ quiescence 已完成后才释放 domain ref。
- reset 失败时保留该引用，设备保持 `RECOVERY_REQUIRED`。

`iommu_domain_refcount` 是设备级计数；job 字段负责证明本 job 是否持有其中一个计数，不能仅凭调用路径猜测。

## 3. Freeze / dispatch / IRQ 协议

### 3.1 Submit 与 schedule

1. submit 入口在 `irq_lock` 下检查设备是否 READY，尽早拒绝冻结设备上的新请求。
2. schedule 完成 IOMMU get 后，必须再次在同一个 `irq_lock` 临界区检查 READY。
3. 只有检查通过，才登记 `iommu_ref_held`、将 job 链接到选中 core 的 todo_list、设置 accounting bit 并增加 task_num。
4. 若第二次检查失败，锁外释放本 job 已取得的 domain ref，返回明确错误；不能转入当前无条件 put 的旧 abort 路径。

### 3.2 job_next 与 dispatch-inflight

1. `rknpu_job_next()` 在同一 `irq_lock` 临界区检查 READY、确认 slot 空闲、取出 todo_list 节点、设置 active slot，并增加 `dispatch_inflight`。
2. 锁外执行 commit；无论 commit 成功或失败，都在结束后递减 dispatch-inflight 并唤醒 recovery waiter。
3. 多核任务的最后一个 dequeue 触发跨 core commit时，该 commit 必须被同一个 inflight 计数覆盖。
4. freeze 在同一 `irq_lock` 下从 READY 切到 FREEZING；此后不会再出现新的 dequeue。随后在锁外等待 dispatch-inflight 归零。
5. 若 IRQ completion 会提交同一 job 的下一段 PC task，也必须计入 dispatch-inflight；否则 reset 可能与分段 commit 并发。

### 3.3 IRQ handler

- 保存每个成功注册的 IRQ number 和 registered 标记。
- handler 必须先判断该共享 IRQ 是否确属 NPU，再处理 job；无 NPU pending status 返回 `IRQ_NONE`。
- 状态不是 READY 时，不得调用 `rknpu_job_next()`，不得继续使用可能由 abort 回收的 job 指针；仅按硬件要求处理/清除 NPU pending status。
- 正常状态下，job 状态检查、completion claim 与 per-core accounting 在 `irq_lock` 下串行化。
- recovery begin 在 FREEZING 生效并等待 dispatch-inflight 归零后，对所有已注册 NPU IRQ 执行 `synchronize_irq()`；不得持有 spinlock 调用。

## 4. Recovery transaction 的唯一调用顺序

1. 在进程上下文获取 recovery mutex。
2. 在 `irq_lock` 下确认设备 READY，并由 timeout 路径将目标 job 唯一标记 ABORTING；同一临界区将设备切到 FREEZING。
3. 拒绝后续 submit/queue/dequeue；等待 dispatch-inflight 归零。
4. 对已注册 NPU IRQ 执行 synchronize_irq。
5. 在 `irq_lock` 下统一 detach 目标 job 的所有 queue/slot/accounting；若策略需要 drain 其他 queued job，也必须逐个 claim 并明确资源归属，不能仅 unlink 后遗失 domain ref。
6. 执行真实硬件 reset；检查每个 reset control 的 assert/deassert 结果。
7. 检查 IOMMU restore 结果：Linux 6.1 的 `iommu_detach_device()` 返回 void，不能检查 detach 返回值；`iommu_attach_device()` 返回 int，必须检查其错误，并在可能时核验当前 domain。任何无法证明恢复成功的状态均进入 RECOVERY_REQUIRED。
8. 只有硬件停止、IOMMU 恢复、job 所有引用解除都得到证明后，才 claim 并 put domain ref、释放 job/task/GEM 资源。
9. 由唯一 finish 路径转回 READY 并唤醒等待者；失败路径转入 RECOVERY_REQUIRED，保留可能仍被 DMA 使用的资源并禁止新任务。

如果 abort 开始前 IRQ completion 已在 `irq_lock` 下赢得 COMPLETED，abort 不得再 reset 或 put；它只需等待 IRQ handler 退出并按完成路径规则收尾。

## 5. Quarantine 与 args 生命周期

当前同步 job 的 args 指向调用者传入的 ioctl 内存，不能在 ioctl 返回后继续引用该指针。实现 quarantine 前必须解决这一点。优先评估将 submit args 在 job 分配时统一复制到 job 自身分配尾部（同步和 NONBLOCK 统一私有副本）；需要核对结构内指针字段语义以及同步输出字段回写行为。若不采用统一复制，必须提供等价的持久化快照，且证明 quarantine 和后续释放路径不再访问调用者栈/用户缓冲区。

Quarantine 必须持有 job 本身、task GEM/object 引用、IOMMU domain ref 以及任何仍可能被硬件访问的映射。不得通过“避免泄漏”为理由在 reset 失败后强制 free。Quarantine 的释放时机、设备 remove/unbind 行为和模块卸载语义列为 A3b 实现前置审查项。

## 6. 分阶段代码实现

- **A3a**：只加入 recovery state/mutex/waitqueue、dispatch-inflight、IRQ number 记录及 submit/schedule/job_next/IRQ gate；与 A2 同一连续补丁栈审查，不能单独宣称 timeout 生命周期已修复。
- **A2**：加入 job terminal ownership、per-core accounting、domain ref ownership、统一 detach、IRQ quiescence、quarantine；替换旧 abort 的无条件 put/sleep/free。
- **A3b**：reset controls 与 IOMMU restore 错误传播（detach 为 void，attach 返回 int）、RECOVERY_REQUIRED fail-closed、probe reset-control 获取错误传播、成功 finish 才恢复 READY。
- **A4**：NONBLOCK timeout-clean 复用相同 recovery transaction，另行检查其时间单位比较错误。

A3a/A2/A3b 的依赖关系是硬门禁；不能先提交会被旧 abort 忽略返回值的 reset-only patch。

## 7. 尚未解决、不得隐去的实现审查点

1. `rknpu_job_done()` 多核分段提交与 completion accounting 的锁内/锁外边界，需要按 per-core completion mask 重写或严格证明等价。
2. reset failure 后 quarantine 的持有结构、设备 remove/unbind 和模块卸载语义需要设计，不能只写一个孤立链表。
3. `rknpu_submit` 当前同步输出 `task_counter`、fence fd 和 GEM object 指针的复制/回写语义需逐字段核对。
4. reset controls 数量为零、bypass_soft_reset、共享 IRQ 在 FREEZING/RECOVERY_REQUIRED 到达时的行为必须明确返回错误/处理状态，不能映射成成功。
5. IOMMU API 在目标内核上的 detach/attach 语义与当前 domain ownership 必须按 NB 6.1.194 头文件/实现再次核对后才写 A3b。

## 8. 当前状态

- A1 patch 0004：strict patch apply、目标 kernel build、RKNPU module build 和 modpost 已通过（run `49513911309`；artifact `16868479637`；artifact digest `sha256:b555dcdc622afb3fbd7e0b3c9415991c56a1db8e1ccb24616d0312f9b394301c`）。
- A1 仅达到静态应用与构建通过；尚未完成 IRQ 故障注入/隔离运行时验证，也未在 Panther X2 实机验证。
- A2/A3：源码复核与联合设计细化完成；**尚无 A2/A3 代码补丁**。
- 当前实机模块、系统配置和服务未修改。


### API 语义校正

Linux 6.1 的 `iommu_detach_device()` 返回 `void`，没有 detach 返回值可供检查；`iommu_attach_device()` 返回 `int`，必须检查。恢复实现应检查 attach 错误，并核验可观察到的当前 domain；若无法证明设备已处于预期 domain，保持 RECOVERY_REQUIRED。不得把 detach 描述为“检查返回值”。
