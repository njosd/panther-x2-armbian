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

固定 NB 构建的 Kbuild 定义 `CONFIG_ROCKCHIP_RKNPU_DRM_GEM`。在该目标分支中，`rknpu_job_alloc()` 已对 `task_obj_addr` 对应的 GEM object 执行 `rknpu_gem_object_get()`，`rknpu_job_free()` 对应 put；`first_task/last_task` 指向该 object 的 `kv_addr` 区域，因此只要 job 持有 GEM ref，任务对象本身可随 quarantine 保留。

`struct rknpu_submit` 的字段是标量和固定数组，`task_obj_addr` 是整数编码的对象地址，没有需要深拷贝的用户指针字段。将同步与 NONBLOCK 的 submit args 统一复制到 job 尾部是可行候选；但必须将内核侧修改过的输出字段在 ioctl 返回前回写给调用者，至少逐项审查 `task_counter`、`hw_elapse_time`、自动分配的 `core_mask` 和 `fence_fd`。目前 fence-in 路径还会将 `fence_fd` 改为 -1，也需确认用户 ABI 语义。

注意：`CONFIG_ROCKCHIP_RKNPU_DMA_HEAP` 分支的 `rknpu_mem_object` 当前没有可见的 job 引用计数接口，不能直接套用 GEM quarantine 的安全结论。目标 NB GEM 构建可先实现并验证；DMA_HEAP 若仍需支持，必须单独引入并审查 object lifetime 引用协议。

Quarantine 必须持有 job 本身、task GEM/object 引用、IOMMU domain ref 以及任何仍可能被硬件访问的映射。不得通过“避免泄漏”为理由在 reset 失败后强制 free。Quarantine 的释放时机、设备 remove/unbind 行为和模块卸载语义列为 A3b 实现前置审查项。

## 6. 分阶段代码实现

- **A3a**：基础补丁已在独立工作分支实现 recovery state/mutex/waitqueue、dispatch-inflight、IRQ number 记录、begin/finish API，以及 job_next/IRQ gate。submit/schedule 的 READY 二次检查尚未加入，需与 A2 的 IOMMU ref ownership 一起实现；A3a 当前不接入旧 abort，不能单独宣称 timeout 生命周期已修复。
- **A2**：加入 job terminal ownership、per-core accounting、domain ref ownership、统一 detach、IRQ quiescence、quarantine；替换旧 abort 的无条件 put/sleep/free。
- **A3b**：reset controls 与 IOMMU restore 错误传播（detach 为 void，attach 返回 int）、RECOVERY_REQUIRED fail-closed、probe reset-control 获取错误传播、成功 finish 才恢复 READY。
- **A4**：NONBLOCK timeout-clean 复用相同 recovery transaction，另行检查其时间单位比较错误。

A3a/A2/A3b 的依赖关系是硬门禁；不能先提交会被旧 abort 忽略返回值的 reset-only patch。

## 7. 尚未解决、不得隐去的实现审查点

1. `rknpu_job_done()` 多核分段提交仍在 IRQ handler 内直接调用 `rknpu_job_subcore_commit()`；A3a 的 dispatch-inflight 仅覆盖 `job_next()` 路径，此类 IRQ 内提交由 `synchronize_irq()` 等待。A2 需把 terminal claim、分段计数、slot/accounting 更新统一到 `irq_lock` 协议，并明确 IRQ handler 在 ABORTING 状态的行为。
2. reset failure 后 quarantine 的持有结构、设备 remove/unbind 和模块卸载语义需要设计，不能只写一个孤立链表。
3. `rknpu_submit` 当前同步输出 `task_counter`、fence fd 和 GEM object 指针的复制/回写语义需逐字段核对。
4. reset controls 数量为零、bypass_soft_reset、共享 IRQ 在 FREEZING/RECOVERY_REQUIRED 到达时的行为必须明确返回错误/处理状态，不能映射成成功。
5. IOMMU API 在目标内核上的 detach/attach 语义与当前 domain ownership 必须按 NB 6.1.194 头文件/实现再次核对后才写 A3b。

## 8. 当前状态

- A1 patch 0004：strict patch apply、目标 kernel build、RKNPU module build 和 modpost 已通过（run `49513911309`；artifact `16868479637`；artifact digest `sha256:b555dcdc622afb3fbd7e0b3c9415991c56a1db8e1ccb24616d0312f9b394301c`）。
- A1 仅达到静态应用与构建通过；尚未完成 IRQ 故障注入/隔离运行时验证，也未在 Panther X2 实机验证。
- A2：源码复核与联合设计细化完成；A2 生命周期补丁尚未制作。
- A3a：基础补丁 0005 已在工作分支制作，CI run `49529088527` 五补丁应用/静态检查通过，目标 kernel build 尚在进行；未合并 main，也未接入旧 abort。
- A3b：reset/IOMMU 错误传播补丁尚未制作。
- 当前实机模块、系统配置和服务未修改。


### API 语义校正

Linux 6.1 的 `iommu_detach_device()` 返回 `void`，没有 detach 返回值可供检查；`iommu_attach_device()` 返回 `int`，必须检查。恢复实现应检查 attach 错误，并核验可观察到的当前 domain；若无法证明设备已处于预期 domain，保持 RECOVERY_REQUIRED。不得把 detach 描述为“检查返回值”。


### A3a 实现范围校正（2026-12-15）

Patch 0005 当前只在 `rknpu_job_next()` 中实现 READY gate 和 dispatch-inflight，在 IRQ handler 中实现非 READY 状态的 job-pointer gate，并增加 recovery begin/finish 基础接口及 IRQ 号记录。它尚未在 submit 入口或 schedule 的 IOMMU get 后实现 READY 检查；这两处将与 A2 的 IOMMU ref ownership 一起修改，避免冻结拒绝路径触发旧 abort 的无条件 domain_put。A3a 的具体实现与 CI 状态见 [A3a 实施报告](PANTHER-X2-RKNPU-A3A-RECOVERY-FREEZE-IMPLEMENTATION-20261215.md)。


## 9. Schedule-inflight 与全设备 active-job 收敛（2026-12-15）

### 9.1 schedule 也必须纳入 freeze drain

仅统计 `job_next()` 的 dispatch-inflight 不足以建立完整冻结边界。新的 submit 可能在 FREEZING 前通过入口检查，随后进入 `rknpu_iommu_domain_get_and_switch()`；若恢复事务不等待该路径，IOMMU ref 获取/域切换可能与 reset 并发。A2 应增加 `schedule_inflight`（可复用统一 waitqueue）：

1. schedule 入口在 `irq_lock` 下检查 READY 并增加 schedule_inflight；否则直接拒绝。
2. 锁外执行 IOMMU get。
3. get 成功后重新在 `irq_lock` 下检查 READY；只有 READY 才登记 ref ownership 并入队。
4. 若 freeze 已开始，释放本路径刚取得的 domain ref，不入队。
5. 所有出口都递减 schedule_inflight 并唤醒恢复 waiter。
6. recovery begin 在同一 `irq_lock` 下发布 FREEZING 后，等待 schedule_inflight 与 dispatch_inflight 都归零，再 synchronize IRQ。

这样关闭“入口通过检查 → freeze → 后续仍切换 IOMMU/入队”的 check-then-act 窗口。当前 patch 0005 尚未实现 schedule_inflight，A2 必须补齐。

### 9.2 Device-wide reset 与 active jobs

reset 是设备级操作，不能只清理触发 timeout 的 job。多核配置下，同一时刻其他 core 也可能有 active job；多核 job 还可能同时占有某 core slot、并在 peer core todo_list 排队。建议 A2 在 FREEZING 后：

- 在 `irq_lock` 下从所有 `subcore_datas[i].job` 收集唯一 active-job 集合；最多不超过 core 数，按 job 指针去重。
- 对所有 active jobs 认领 ABORTING；对每个 job 的所有 core mask，清除匹配 slot、unlink queue node，并以 accounting bit 确保 task_num 只扣一次。
- 尚未在任何 slot active 的 queued-only jobs 可保留在 todo_list，待 reset 成功并恢复 READY 后继续调度；但任何部分 active 的多核 job 必须整体 abort/detach。
- reset 成功后，active jobs 的 IOMMU refs 才可释放；同步 job 唤醒各自 ioctl waiter，由所属线程清理；NONBLOCK job 才能由 cleanup work 释放。
- reset 失败时，所有 active jobs 进入 quarantine，保留 job、GEM object ref、fence 与 IOMMU ref；设备保持 RECOVERY_REQUIRED。不能只 quarantine timeout 触发者，因为 reset 可能影响所有 core。

对 timeout 目标 job 本身还需区分 QUEUED 与 ACTIVE：若它从未进入任何 slot，通常只需 unlink、释放它自己的 domain ref，无需触发设备级 reset。只有 active job timeout 才进入 device-wide recovery。

### 9.3 Completion 与 abort 的唯一所有权

建议 job 在 `irq_lock` 下维护 lifecycle state 与 per-core completion/accounting masks。IRQ handler 在读取并验证 NPU status 后，只有当 job 仍为 ACTIVE 且 device 为 READY 时才能进入 completion；ABORTING/QUARANTINED 的 IRQ 只清状态，不再更新 job、put domain ref 或唤醒完成路径。completion 只有在所有选中 core 完成后才能认领 COMPLETED 与 domain ref；abort 只有在未 COMPLETED 时才能认领 ABORTING。两者不得各自依赖 `irq_entry[]` 或原子计数推断所有权。

这部分尚未编码；上述是 A2 patch 的设计门禁，不是已验证实现。


## 10. A2 实现前最后一轮 ioctl / schedule 生命周期核对（2026-12-15）

### 10.1 同步 submit args 必须改为 job 私有快照

固定源码 `rknpu_job_alloc()` 当前只为 NONBLOCK 分配 `sizeof(job)+sizeof(args)`，同步 job 的 `job->args` 直接指向 ioctl 调用者传入的结构体。同步等待期间该地址仍有效，但若 reset 失败后 job 被 quarantine 并在 ioctl 返回后继续持有，原调用栈/用户参数对象不能作为持久化资源。

A2 候选修改：同步与 NONBLOCK 都将 `struct rknpu_submit` 复制到 job allocation tail，job 内部始终只引用私有副本。同步 ioctl 返回前，按 ABI 将输出字段复制回原始 `args`。目前已核对的输出/输入输出字段至少包括：

- `task_counter`：同步 wait 结果写回。
- `hw_elapse_time`：同步 wait 结果写回。
- `core_mask`：AUTO core 分配会在 schedule 中改写。
- `fence_fd`：FENCE_IN 会写为 -1；FENCE_OUT 会返回新 fd。

不能直接整体 memcpy 回写，否则会把内部修改/归一化的输入字段也覆盖用户结构；需明确写回字段列表，并检查 DRM ioctl copy-back 语义。DMA_HEAP ioctl 直接接收内核指针，其 copy-back 契约不同，应在同一个 helper 中显式处理。

### 10.2 schedule 必须返回错误并拥有 ref 归属

当前 `rknpu_job_schedule()` 返回 void；IOMMU get 失败只设置 `job->ret=-EINVAL` 后返回，但调用者随后进入 `rknpu_job_abort()`，而 abort 无条件 `iommu_domain_put()`。这会把“get 失败、没有 ref”的路径也 put 一次。

A2 必须将 schedule 改为返回 int，并且只有成功 get 后才设置 job 的 `iommu_ref_held`。所有错误路径按 ownership 决定释放：

- get 失败：没有 ref，不得 put。
- get 成功但 freeze 后入队拒绝：由 schedule 路径释放自己刚取得的 ref，并清除/不设置 job ownership。
- 入队成功：job ownership 置 true；后续只有 completion/abort/quarantine 中一个终结 owner 能认领并释放。

schedule_inflight 应在 READY 检查和 IOMMU get 前后包住整个事务；FREEZING 后 recovery begin 等待它归零，保证无正在执行的 domain switch。

### 10.3 queued timeout 与 active timeout 必须分流

同步 timeout 不一定意味着硬件正在运行该 job：

- **QUEUED**：job 仍在 todo_list、尚未进入任何 active slot。若在 `irq_lock` 下成功从所有 core queue unlink 并 claim ABORTING，且确认无 dispatch-inflight/slot 引用，则不应为此 job 单独 reset 设备；释放该 job 自己的 IOMMU ref 后结束。
- **ACTIVE / DISPATCHING**：job 已被取出 todo_list 或占据任一 active slot。必须建立设备级 FREEZING，等待 schedule/dispatch drain、synchronize IRQ，再 reset。多核 job 只要一个 core active，整个 job 及 reset 影响到的其他 active jobs 都必须纳入 recovery 集合。
- **COMPLETED**：若 IRQ 已在锁内先认领完成，timeout waiter 不得再启动 reset，也不得第二次 put/free。

分类、终结状态和队列/slot/accounting 更新必须在同一个 `irq_lock` 协议下完成，不能用 `last_task != NULL` 或 `irq_entry[]` 单独推断是否提交过硬件。

### 10.4 completion 与 timeout 的锁内所有权

当前 `rknpu_job_done()` 的 submit_count 增量、slot/task_num 清理、interrupt_count 最终减计数、domain_put、DONE 标记分散在锁内外。A2 应将生命周期终结改为明确状态：

- `QUEUED`：已排队，未占 slot。
- `DISPATCHING`：从 queue 取出并准备/正在提交硬件。
- `ACTIVE`：至少一个 core 已提交硬件。
- `COMPLETED`：IRQ 路径唯一终结 owner。
- `ABORTING`：timeout 路径唯一终结 owner。
- `QUARANTINED`：reset 无法证明 DMA 停止，保留所有潜在硬件引用。
- `RETIRED`：资源已安全释放。

状态和 per-core accounting masks 受 `irq_lock` 保护。IRQ handler 在确认 status 后调用 completion 时，必须再次在锁内检查 job 仍为 ACTIVE；若 ABORTING/QUARANTINED，则只清 IRQ，不更新 job/accounting。若 completion 先认领 COMPLETED，abort 只能观察结果并退出。每个 job 的 IOMMU ref 也由同一锁内 one-shot claim 保护。

### 10.5 A2 当前实现策略

首个 A2 patch 不直接改写所有多核提交机制。先实现生命周期字段、私有 args、schedule 返回值与 schedule_inflight、单一 ref ownership helper、queued-vs-active 分类和锁内 terminal claim；随后再实现 device-wide active-job collection、IRQ quiescence、reset result 接口及 quarantine。任何无法证明安全的路径保留资源并进入 RECOVERY_REQUIRED，而不是继续旧 cleanup。

这些是基于固定源码的实现核对与设计收敛，尚未形成代码补丁，也未在实机验证。


## 11. A2 对 IOMMU 引用与 IRQ 完成路径的源码级核实（2026-12-15）

### 11.1 IOMMU API 的引用语义

固定源码 `rknpu_iommu_domain_get_and_switch()` 在当前 domain 与请求 domain 相同、或成功切换后，都会将设备级 `iommu_domain_refcount` 增加一次；domain switch 失败和 6 秒等待超时则不增加引用。对应 `rknpu_iommu_domain_put()` 只是对设备级计数减一。

因此 job 的 ref ownership 必须在 get 成功之后登记，不能仅根据“schedule 已调用”推断持有引用。该 ref 是 device-wide domain-switch exclusion 的一部分，quarantine 时必须保留，否则其他任务可能切换 domain，而仍在 DMA 的任务会访问错误的 domain。只有确认硬件停止且任务终结 owner 已认领，才能 put。

### 11.2 completion 并非一个简单的 IRQ 末端回调

`rknpu_job_done()` 对每个 core 的 `submit_count` 递增；当 PC 分段任务未全部提交完成时，它会直接从 IRQ handler 调用 `rknpu_job_subcore_commit()` 再次提交下一段，并立即返回。只有某 core 所有分段完成后，才清 active slot 和该 core 的 `task_num`；最后一个 core 完成时才 put IOMMU ref、标记 DONE、signal fence、唤醒同步 waiter 或安排异步 cleanup。

A2 的 terminal ownership 必须区分“某一段 IRQ 已到达”与“整个 job 已完成”。不能在第一次 IRQ 或单核 slot 清除时提前认领 COMPLETED / 释放 domain ref。PC 段直接 resubmit 发生在 IRQ handler 上下文；recovery freeze 的 `synchronize_irq()` 是确保该路径退出的必要屏障。

### 11.3 当前 completion/abort 竞态的具体边界

目前 IRQ handler 在锁内读取 `subcore_data->job` 并设置 `irq_entry`，随后解锁读取/校验 status，再调用 `rknpu_job_done()`。timeout abort 可以在 handler 解锁后与 status 校验/完成逻辑并发。A2 的 ABORTING 状态检查必须覆盖 IRQ handler 取得 job 指针之后的后续路径，并且在调用 `rknpu_job_done()` 前重新验证生命周期；否则仅在 handler 入口检查一次并不足以阻止已认领 abort 的 job 被继续访问。

同理，`rknpu_job_done()` 当前对 `submit_count` 的递增以及多段 PC commit 发生在锁外，A2 需要把“是否仍允许完成/续交”的判定与 ABORTING/QUARANTINED 状态协调起来。不能简单把 MMIO commit 放进 spinlock 临界区；需要锁内 claim 一个正在执行的 IRQ completion/continuation，释放锁后做必要 MMIO，最后由 synchronize_irq drain。

### 11.4 A2 实现顺序进一步收敛

按风险由低到高拆成两个可独立审查的提交：

- **A2a：submit/schedule 生命周期基础**。同步与异步 args 私有化；明确输出字段回写；schedule 返回 int；成功 get 后登记 per-job IOMMU ref；FREEZING/READY 状态下的 schedule admission 与 `schedule_inflight` drain；所有失败路径精确配对 ref。此阶段不改变 timeout reset 行为，也不宣称修复 active-job UAF。
- **A2b：completion/abort terminal ownership**。引入 job state 与 per-core completion/accounting masks；IRQ continuation claim；queued-only detach；active job device-wide collection；synchronize IRQ 后执行 reset；成功后 put/free，失败后 quarantine；同步 waiter 与 async cleanup 的单一 owner 交接。

A2a 必须先经静态检查和 NB 真实 config 的模块编译，再叠加 A2b。当前还未创建 A2a 代码补丁。


## 12. A2a 参数私有化的 ABI 回写边界（2026-12-15）

固定源码进一步确认：DRM GEM 分支的 `rknpu_submit_ioctl()` 收到的是 DRM core 已复制到内核的 `void *data`，DMA_HEAP 分支的同名入口收到的是内核态 `struct rknpu_submit *`。两者最终都调用 `rknpu_submit()`，因此“job 内私有 args + 返回前显式回写 ABI 输出”可以放在共同 submit 层实现，不应在 job 结构中保留用户态指针。

当前同步 job 的 `job->args` 直接指向 ioctl 参数；异步 job 才在 job 尾部保存副本。统一私有化后，回写字段必须以真实写入点为准：

- `task_counter`：wait 成功时写入 task_number；失败时可能写入硬件 PC task counter，提交失败时可能写 0。
- `hw_elapse_time`：仅同步 PC wait 成功路径写入；错误路径应保持调用方原值或按 ABI 明确设定，不能无意清零。
- `core_mask`：AUTO 模式在 schedule 中被解析为实际 core mask，当前同步路径因共享指针会暴露给调用方。
- `fence_fd`：FENCE_IN 成功取得输入 fence 后会写为 -1；FENCE_OUT 会写入新 fd。需要保留现有 fd 语义，并检查 fence fd 分配失败路径，避免把负值当作成功提交。

建议 A2a 在共同 submit 层使用一个小型 helper，仅复制上述已确认的输出字段；不要整体 memcpy 私有 args 回调用方，因为 flags、task 地址、timeout、subcore_task 等均为输入或内部状态。DMA_HEAP 和 DRM GEM 入口都必须通过同一 helper，且只在内核态结构体之间赋值。

另一个重要边界：同步调用在 wait/abort 返回前可安全复制结果；NONBLOCK 调用返回后调用方结构体已失效，不能回写。NONBLOCK 需要保留现有立即返回语义；其结果应通过既有 fence/异步机制表达，不能靠保存调用方 args 指针。

A2a 尚未动代码。下一步应先补充可执行静态断言，确认同步/异步都不再把调用方 args 指针保存在 job 中，并确认四个输出字段的回写只发生在同步路径；再开始实现 schedule admission 和 IOMMU ref ownership。




## 13. A2a 候选补丁实现（2026-12-15）

已在独立工作分支新增 patch 0006 和两个固定源码变换脚本，实施记录见 [A2a 实施报告](PANTHER-X2-RKNPU-A2A-PRIVATE-ARGS-SCHEDULE-IMPLEMENTATION-20261215.md)。

### 13.1 参数所有权

- 同步与 NONBLOCK job 都在同一 allocation 尾部保存 `struct rknpu_submit` 私有副本。
- 只在 submit 返回前回写 `task_counter`、`hw_elapse_time`、AUTO 解析后的 `core_mask`、`fence_fd`；不整体覆盖调用者参数。
- FENCE_IN 对 `fence_fd=-1` 的修改改为落在 job 私有副本，之后由统一输出回写决定是否返回。
- NONBLOCK fence fd 仍在 ioctl 返回前回写；异步 cleanup 不再引用调用方参数。
- `schedule_done` 在 job allocation 时初始化；`cleanup_work` 等待该 completion。schedule 在完成 copyback、结束 job 指针访问后才 complete_all，避免早期 IRQ 导致的异步 UAF。

### 13.2 Schedule 与 IOMMU ref

- schedule 先在 irq_lock 下确认 READY 并增加 schedule_inflight。
- IOMMU get 失败返回真实错误，不进入旧 abort。
- get 成功后再次在 irq_lock 下检查 READY；只有通过后才设置 `iommu_ref_held` 并入队。
- 若 freeze 在 get 与入队之间开始，schedule 自行 put 新取得的引用并返回 `-EBUSY`。
- recovery_begin 还需等待 schedule_inflight 归零，再完成 IRQ quiescence。
- AUTO core 负载选择对 task_num 的读取纳入 irq_lock。

### 13.3 当前验证与限制

- Patch：`patches/rknpu/0006-private-submit-args-and-schedule-ownership.patch`，commit `51dac58db89adbac60fe3e7f64220ffe3a17618a`；源码变换脚本：`scripts/rknpu/apply-a2a-schedule.py`、`scripts/rknpu/apply-a2a-job-header.py`。
- 前一版 CI run `49540565373` 已通过 patch apply、锚点检查与静态断言并进入 kernel build；最新 patch run `49540836286` pending，尚无最新版本 build/modpost 结论。
- `iommu_ref_held` 目前仅建立记录，旧 completion/abort 还未改为 one-shot claim/release。
- `rknpu_job_timeout_clean()` 会对 todo_list 中的 job 调度 cleanup_work，不区分同步/异步。当前已将 cleanup_work 初始化扩展到所有 job，避免未初始化 work_struct；但同步 submit waiter 仍可能与 cleanup work 竞争释放 job，A4 必须先解决此冲突。
- 旧 abort 仍先无条件 domain_put、忽略 reset 返回值并 free；因此 A2a 不能独立接入 timeout abort。
- A2b 仍需实现终结权、队列/slot/accounting detach 和 quarantine；A3b 仍需真实 reset/IOMMU 错误传播；A4 统一 NONBLOCK cleanup。
- 实机未操作；本补丁仅供独立 CI 审核，不得用于部署。
