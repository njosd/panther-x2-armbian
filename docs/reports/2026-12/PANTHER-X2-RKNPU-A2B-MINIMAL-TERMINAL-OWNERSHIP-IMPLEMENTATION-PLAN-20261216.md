# Panther X2 RK3566 RKNPU A2b 最小终结权与引用接入计划

- 日期：2026-12-16
- 固定 upstream：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 基础分支：`work/rknpu-a3a-recovery-primitives-20261215`
- 目标：RK3566 单 NPU core / 单 IRQ / DRM GEM / NB 6.1.194
- 性质：只读源码审计与实现计划；本文件不表示行为补丁已实现，也不表示运行时验证。

## 1. 结论先行

A2b 不应重写 submit/wait/IRQ/queue/workqueue。应在现有 `rknpu_job.c` 的关键所有权交接点加入一个小型 job 生命周期状态、`kref` 和 one-shot IOMMU ref claim，并修正 timeout-clean 对同步 job 的处理。

真正需要改变的核心函数集中在：
- `rknpu_job_alloc()` / `rknpu_job_free()`
- `rknpu_job_schedule()` / `rknpu_job_next()`
- `rknpu_job_done()` / `rknpu_irq_handler()`
- `rknpu_job_abort()` / `rknpu_job_timeout_clean()`
- `rknpu_job_cleanup_work()` / `rknpu_submit()`

不需要修改正常硬件提交寄存器序列、PC task 分段算法、DMA/GEM 映射方式、IRQ status 判断规则（invalid IRQ 标记缺陷另列）、原有等待 API 或 fence ABI。

## 2. 当前基础 patch 的准确边界

### 0006 A2a
- 所有 job 都持有尾随私有 args 副本，消除同步 job 对 ioctl 调用方 args 指针的依赖。
- 增加 `iommu_ref_held` 字段，但当前尚未在所有终结路径统一 claim/clear。
- schedule admission 与 inflight/freeze 协作已存在。

### 0007
- cleanup worker 等待 `schedule_done`。
- schedule 成功入队后回写 ABI 输出并 complete schedule_done。
- 此屏障仅保护 schedule/copyback；不是 submitter 的整个生命周期引用。
- NONBLOCK 在 schedule 返回后仍读取 `job->ret`，且错误时调用 abort；因此不能把 schedule_done 当作允许 cleanup worker 释放对象的充分条件。
- 对同步任务，waiter 在 `rknpu_job_wait()` 和 submit 收尾阶段仍访问 job。

### A3a recovery freeze
- freeze 可等待 schedule/dispatch inflight 并同步 IRQ。
- 它不自动赋予 job terminal owner，也不处理 queue/slot detach、IOMMU ref one-shot put 或 job memory lifetime。

## 3. 必须区分的两种所有权

### 3.1 Terminal/resource ownership
每个 job 只能有一个路径赢得终结转换。建议在现有 `irq_lock` 下增加精简状态：
- `RKNPU_JOB_LIVE`：已分配，允许 schedule/queue/active。
- `RKNPU_JOB_COMPLETING`：IRQ 正常完成已认领，禁止 abort 再终结。
- `RKNPU_JOB_ABORTING`：abort/recovery 已认领，禁止 IRQ 再完成。
- `RKNPU_JOB_QUARANTINED`：reset/IOMMU 恢复失败，资源必须保留。
- `RKNPU_JOB_RETIRED`：任务资源已释放，不允许再次终结。

不必把 QUEUED、DISPATCHING、ACTIVE 全部重复编码进 job state；它们可由现有 queue/slot 位置与锁内操作体现。仅当实现发现某个锁外阶段无法从现有结构辨认时，再增加一个最小状态，不预先造完整状态机。

在同一个 `irq_lock` 临界区完成：
- LIVE → COMPLETING 或 LIVE → ABORTING 的唯一 claim；
- 从 todo queue unlink；
- 从 active slot detach；
- accounting 只扣减一次；
- 对 `iommu_ref_held` 做 test-and-clear，取出“由谁负责 put”的结果。

真正的 `iommu_domain_put()` 放在锁外。只有 claim 成功的终结者能执行它。若 reset 未证明 DMA 停止，不能 put/释放 GEM，必须转 QUARANTINED。

### 3.2 Object memory lifetime
job 采用一个初始 submitter 引用和少量实际必要的临时引用：
- 分配：初始 ref 属于 submitter。
- queue/active publication：入队前取得一个 publication ref；queue→active 在同一 irq_lock 临界区转移，不增减 ref。
- IRQ：不单独增加IRQ-local kref。active-slot publication ref覆盖handler；abort/recovery必须先freeze并`synchronize_irq(npu_irq)`，之后才允许detach并释放publication ref。
- dispatch：`rknpu_job_next()` 从 queue 取出并在锁外 commit 时持有独立 local ref；commit 路径结束 put。
- cleanup work：只有 one-shot 成功排队前取得 work ref；worker结束 put。
- timeout：锁内取得 active/queue job 的 local ref，锁外 reset/处理期间持有。
- quarantine：保留 publication ref 或显式增加 quarantine ref，直至硬件已停止且资源清理完成。
- submitter：同步 submit 在 wait/copyback/abort 全部结束后 put；NONBLOCK submit 在 schedule/copyback/最终不再读取 job 后 put。

`kref_put()` 不在持有spinlock时执行。最后一个put的release callback只排入内嵌`release_work`；worker在可睡眠上下文执行唯一GEM put、fence put及`kfree(job)`，确保task buffer覆盖所有job引用者的生命周期。

## 4. 三条竞争路径如何汇合

### 4.1 IRQ 正常完成 vs timeout/abort
1. IRQ在`irq_lock`下读取active slot并验证status/recovery状态；publication ref在handler退出前保持有效。
2. PC中间段只在锁内确认job仍为LIVE且拥有slot，锁外执行原PC continuation；中间段不做terminal claim。
3. 最后一段在同一`irq_lock`临界区竞争LIVE→COMPLETING，并原子完成slot detach、accounting扣减及IOMMU ownership test-and-clear。
4. timeout若先claim ABORTING，IRQ不得完成或继续PC；IRQ最后段若先claim COMPLETING，timeout不得reset/abort/free。
5. 锁外执行唯一IOMMU put、fence signal及waiter通知。publication ref只有在唯一终结者detach且必要IRQ同步屏障完成后才释放。
6. 外部abort/recovery必须先FREEZING、drain dispatch/schedule并`synchronize_irq()`，然后才能detach active slot；不需要重复增加IRQ-local kref。

注意：PC分段任务的中间IRQ不应提前terminal claim。保留原`submit_count`语义；中间段在`irq_lock`下确认LIVE/active后调用原PC continuation。active-slot publication ref覆盖整个handler；外部abort/recovery必须先`synchronize_irq()`再detach。

### 4.2 同步 waiter vs timeout-clean
- timeout-clean 摘除同步 job 后，不能 schedule cleanup_work。
- timeout 终结者写入错误结果并唤醒该 job 的 waiter。
- 同步 submitter 的初始引用保证 waiter 可继续读取 args/last_task/ret；由 submitter 收尾 GEM/fence/job resource，并最终 put submitter ref。
- 如果同步 job 只在 queue 中、从未 active，也必须从 queue 摘除、扣减 accounting、写入终止错误并唤醒 waiter，避免永久等待。
- timeout-clean 对 active slot 的第一次读取必须在 irq_lock 内完成并取得 local ref，不能锁外读取裸指针后再补 get。
- `rknpu_job_wait()` 的 wait condition 需要识别明确的 abort/terminal error；不能仅依赖 `soft_reseting` 这个设备级临时标志，否则 reset 完成后 waiter 可能再次睡眠或误判。

### 4.3 NONBLOCK submit/schedule vs cleanup worker
- 0007 的 schedule_done 保留，但不作为 job lifetime 的替代品。
- 正常 IRQ 完成可在 submit 尚未返回时安排 cleanup work；worker持 work ref，并等待 schedule_done。
- NONBLOCK submitter 在 schedule 返回、ABI copyback完成、处理 schedule error/abort并且不再访问 job 后释放 submitter ref。
- 若 schedule失败且未入队，不能有 publication ref/work ref；submitter释放自己的 ref。
- 若 schedule已入队后 commit失败，abort必须先赢 terminal claim 并完成安全 detach，再决定资源释放；不能让 submitter和cleanup worker各自直接 free。

## 5. timeout-clean 最小修正流程

对 RK3566 单核，只处理 core0：

1. 在锁内读取 active slot；若非空，取得 timeout-local ref。
2. 锁外读取 timestamp/timeout 前，local ref 必须已持有。
3. 若确认超时，启动 recovery freeze；新 schedule/dequeue停止，等待 inflight drain 并 synchronize 唯一 NPU IRQ。
4. freeze 后在锁内重新检查状态和 active slot；若 IRQ 已完成，则不执行 abort/reset。
5. 若仍是 LIVE active job，唯一 claim ABORTING；detach active slot。
6. reset 按原版 reset control 顺序执行；检查每个 assert/deassert 返回值。保留原 IOMMU detach/attach机制，但必须检查 attach 错误。
7. 只有 reset 成功且 IOMMU attach 成功，才将该 active job资源终结；否则 quarantine。
8. 清理 queue 时逐个在锁内摘除并持有 local ref；每个 job分别按同步/NONBLOCK处理。不能把触发 reset 的 active job与剩余 queued job混为一个 cleanup owner。
9. 同步 job写错误并唤醒 waiter；NONBLOCK job由唯一终结者安排受引用保护的 cleanup work。
10. 所有本地引用在不再访问对象时 put；恢复 READY 仅在所有必需恢复步骤成功后进行。

**重要限制：** 目前 `rknpu_job_timeout_clean()` 的原设计是调用原版 `rknpu_soft_reset()` 并清理队列。把它接入 A3a freeze 后，需要确保 reset 只执行一次、freeze owner 唯一，不能在 A3a 外围再套一个并发 reset 状态机。

## 6. 另一个独立的 IRQ 缺陷：invalid status 的 irq_entry

原 IRQ handler 在读取并验证 `INT_STATUS` 之前就设置 `job->irq_entry[core_index] = true`。invalid-status 分支清中断后直接返回，没有清除此标志。原 abort 依赖该标志决定是否清 active slot，因此共享 IRQ 误入可能使 abort 跳过 slot detach。

建议最小处理：将“有效 NPU job IRQ 已进入”的标志设置移到 status 验证成功之后；或更稳妥地取消该标志对 slot detach 的决定权，由统一 terminal claim/slot ownership 决定。不能仅在 invalid 分支清标志而继续保留 abort 中其它不安全的裸指针/free 顺序。

该路径静态可达；历史故障是否触发未知，不据此认定历史故障根因。

## 7. 哪些原版流程明确保留

- 原始 reset-control assert/deassert 顺序。
- 原 IOMMU detach/attach方式（仅补 attach 错误检查及恢复失败冻结）。
- 原 PC task分段与寄存器提交序列。
- 原 IRQ status读写与有效中断判定（只修生命周期 claim 时序）。
- 原 wait_event_timeout机制和同步 ioctl ABI。
- 原 fence signal语义。
- 原 queue、completion、workqueue 基础结构。
- 原 GEM 引用获取/释放路径（释放时机纳入 terminal owner；DMA_HEAP仍排除）。

## 8. 实施拆分与验收门槛

不要先加一个孤立的 kref 字段。第一个行为补丁必须一次性覆盖所有指针发布、引用转移、临时引用和 put 路径，否则不能称为生命周期保护。

建议 A2b 实施顺序：
1. 先完成 job state + kref helper + resource-release helper，并同时改 alloc/free。
2. 同一补丁中接入 queue/slot publication、queue→slot transfer、dispatch-local、IRQ-local引用。
3. 同一补丁中接入 completion/abort terminal claim、one-shot IOMMU put。
4. 同一补丁中改 timeout-clean：同步 waiter通知、NONBLOCK work ref、锁内取 active引用。
5. 更新 submitter最后访问点和 cleanup worker one-shot安排。
6. 加静态检查：每个 kref get/put配对；没有 spinlock内 kref release；没有 timeout裸指针锁外读取；同步 job不进释放型 cleanup work；只有terminal owner清理 GEM/fence/IOMMU。
7. 完整 patch series apply、目标 NB 6.1.194 kernel/module strict modpost。

如果任何一个所有权点不能在同一行为补丁中闭合，应先停下并重新设计，不提交半套 kref。

## 9. 明确不在本轮做的事

- 不改 reset control 顺序，不更换 reset 驱动机制。
- 不重写 job queue / waitqueue / IRQ handler 框架。
- 不引入通用多核兼容抽象。
- 不处理 DMA_HEAP；固定快照缺少 mem object创建/销毁实现。
- 不把 CI build成功表述为 runtime安全。
- 不操作 Panther X2 实机。

## 10. 当前结论

- 已验证（源码静态）：同步 waiter可能被 timeout-clean安排的 cleanup work提前释放；IRQ/abort共享 job裸指针；dispatch锁外commit持有job；timeout active slot锁外读取；invalid IRQ提前设置 irq_entry。
- 已有基础：私有 args、schedule_done、schedule/dispatch freeze primitives、RK3566单核 schedule路径。
- 设计判断：用精简 terminal state + kref覆盖实际执行上下文；保留原有控制流和硬件机制。
- 未验证：新生命周期行为、reset/recovery运行时正确性、实机重复推理与复位可靠性。
- 尚未实现：本文所有 A2b行为修复。


## 11. 关键修订：GEM / fence 资源必须跟随最后一个 job 引用

再次沿固定源码的真实访问点核对后，原第 3.2 节“terminal owner 在可睡眠上下文释放 GEM/fence，kref release callback 只 kfree”还不够严谨，需要修订：

- 同步 waiter 在 IRQ 完成后仍可能通过 `job->last_task` 读取 `last_task->int_status`；`last_task` 指向 GEM task buffer。
- 同步 submitter 在 `rknpu_job_wait()` 返回后仍可能读取 job args/ret 并完成 ioctl copyback。
- 因此 IRQ terminal claim 后立即 `rknpu_gem_object_put()`，即使 job 结构体仍由 submitter kref 保活，也可能使 waiter 访问已释放的 GEM backing memory。
- fence 对象同样应维持 job-owned 引用，直至所有可能访问 job/fence 的执行上下文引用结束；signal 与 final put 是两件事。

### 11.1 推荐的最小安全析构方式

给 job 增加一个专用的 `release_work`（或等价 deferred finalizer）：

1. 所有执行上下文结束后，最后一个 `kref_put()` 调用 release callback。
2. release callback **不直接释放 GEM/fence，也不直接 kfree**；只把内嵌 `release_work` 排入系统 workqueue。
3. release worker 在可睡眠上下文中：
   - 释放 job 持有的 GEM object ref；
   - 对仍持有的 fence 执行 `dma_fence_put()`；
   - 最后释放 job allocation（包含尾随私有 args）。
4. release_work 只能在 kref 到零后排入一次；此时没有其他 job 引用者，worker可安全独占对象。

这样 GEM/fence 的生命周期自然覆盖 IRQ、dispatch、timeout、waiter、cleanup worker 等全部 job 引用者，不需要 terminal owner猜测哪个路径已不再读取 task buffer，也避免 hard IRQ 最后一次 put 执行复杂析构。

### 11.2 Terminal owner 的资源职责重新界定

terminal owner负责的是**硬件/调度资源**，不是立即释放 job 所有对象：
- 从 queue/active slot detach；
- accounting 只更新一次；
- one-shot claim 并释放 IOMMU domain ref（仅在 DMA 已安全停止/完成时）；
- signal fence（正常完成）或记录错误并唤醒同步 waiter；
- 选择同步 submitter收尾或 NONBLOCK cleanup worker路径；
- reset失败时保留 publication/quarantine ref。

GEM/fence 最终 put 延迟到最后一个 job kref 消失后的 release worker。同步 waiter仍可安全访问 `last_task` 所在 GEM buffer。

### 11.3 需要在实现时增加的静态断言

- `rknpu_job_free()` 不再允许被多条路径直接调用；改成 submitter/worker统一 `rknpu_job_put()`。
- `rknpu_gem_object_put()` 和最终 `dma_fence_put()` 只出现在 release worker。
- 不允许 IRQ/timeout terminal claim 直接释放 GEM backing object。
- job 的初始 submitter ref 必须覆盖所有同步 wait/copyback 读取；IRQ/dispatch/timeout/work各自的临时引用覆盖其锁外访问。
- 最后一个 kref put 即使发生在 hard IRQ，也只排队 release_work，不睡眠、不直接析构 GEM/fence。

**状态：** 这是对前一版设计文档的必要安全性修订；尚未实现或编译验证。


## 12. CI 实际应用链核对

检查当前分支 `.github/workflows/test-rknpu-nb-6.1.194.yml` 与 `scripts/rknpu/apply-a2a-schedule.py` 后，确认：

- CI 依次 apply 0001–0006。
- 之后运行 `apply-a2a-job-header.py` 与 `apply-a2a-schedule.py`。
- `apply-a2a-schedule.py` 本身包含 0007 当前所表达的 `schedule_done` 初始化、cleanup worker wait、schedule copyback/complete、queued 状态及 submit 分支转换。
- CI 当前没有单独 `git apply 0007`；0007 patch 文件是并行保留的 patch 表达，但不是这条 CI 实际验证链的独立输入。

因此此前“Run #119 SUCCESS”验证的是 CI 中 0006 + 两个 source transformation 的实际组合，而不是独立 apply 0007 文件。后续 A2b 的验收必须以 CI 真正运行的 patch/script 链为准，并避免把同一逻辑重复应用两次。

另一个重要结论：现有 workflow 只对 A2a transformation 做 anchor/static assertions；尚无 A2b terminal-state、kref配对、deferred finalizer、timeout waiter行为检查。A2b 实现后必须明确新增这些验证步骤，再运行完整构建。


## 13. A2b 实现前的固定源码逐函数核对（2026-12-16）

本轮重新读取固定 upstream `a8792fe6b633f90cf2c6808267cac327537ab4cf` 的完整 `src/rknpu_job.c` 与 job header。以下是源码事实，不是补丁已实现的声明。

### 13.1 IRQ terminal claim 必须放在 PC 分段判断之后

`rknpu_job_done()` 的第一段逻辑：

- `submit_count[core]` 尚未达到 `ceil(task_number / max_submit_number)` 时，会调用 `rknpu_job_subcore_commit()` 并立即返回。
- 只有该 core 最后一段 IRQ 才清除 active slot、扣减 task accounting。
- 对 RK3566 单 core，`interrupt_count` 最终归零时才释放 IOMMU ref、置 DONE、signal fence、唤醒 waiter。

所以A2b不能在IRQ入口无条件claim COMPLETING。有效status后由现有`irq_lock`串行化段次判断和terminal claim；active-slot publication ref覆盖handler。中间PC IRQ保持LIVE并继续原PC commit，最后一段才claim COMPLETING。

### 13.2 IRQ handler 的对象存活边界

原handler在`irq_lock`下读取active slot，随后锁外处理status并调用`rknpu_job_done()`。A2b不另加IRQ-local kref：active slot持有publication ref；任何外部abort/recovery必须先发布FREEZING、drain dispatch/schedule并`synchronize_irq(npu_irq)`，同步完成后才允许detach并释放publication ref。正常IRQ完成由当前handler自身执行slot detach，terminal claim由`irq_lock`串行化。

当前固定 upstream 先设置 `irq_entry[core]` 再验证 IRQ status。invalid status 会直接返回，未清除此标记。该点必须与 terminal claim/slot detach 一并处理；不能让旧布尔标记继续决定是否可以 detach。

### 13.3 queue→active slot 的引用转移点

`rknpu_job_next()` 在 `irq_lock` 内从 todo list 摘下 job 并写入 active slot，然后锁外调用 `rknpu_job_commit()`。因此唯一 publication ref 应在 schedule 入队前取得，并由 queue 持有；queue→slot 在同一个锁临界区转移所有权，不额外 get/put。

但锁外 commit 期间还必须有 dispatch-local 引用，不能仅依赖 active-slot ref：IRQ可能在硬件启动后快速到达并 detach slot，而 dispatch 仍可能处于提交函数调用链。现有 `dispatch_inflight` 是 recovery drain 计数，不等同 job kref，不能替代 dispatch-local 引用。

### 13.4 同步 wait 路径的真实访问范围

`rknpu_job_wait()` 在 wait_event 返回后仍会读取：
- `job->last_task`；
- `job->int_status[core]` 并写入 `last_task->int_status`；
- `job->flags`、`job->hw_elapse_time`；
- job args 的 task counter、timeout 等字段。

当 `last_task == NULL` 时，它还会扫描并从 todo list 移除 job。故 submitter 初始引用必须覆盖完整的 wait、copyback、terminal-result处理与最终 put；terminal claim/slot detach 不能释放 job 或 GEM。

### 13.5 原版 GEM 引用的准确位置

固定源码的 `rknpu_job_alloc()` 已对 `task_obj_addr` 对应 GEM object 执行 `rknpu_gem_object_get()`；`rknpu_job_free()` 执行对应 put。问题不是缺少 GEM get，而是原版 job 可被多个路径直接 free，无法证明 put只发生一次、也无法保证同步 waiter访问 `last_task` 期间 GEM仍存活。

A2b 应保留这对 get/put 的语义，把唯一 GEM put移至最后一个 job kref归零后的可睡眠 release worker；不要再增加第二个 GEM get，避免重复引用。

### 13.6 当前不能直接开始编码的两个未闭合点

1. **NONBLOCK work handoff：** IRQ完成、timeout-clean、submit schedule-error/abort都可能触发清理。必须定义一个在 `irq_lock` 下原子取得 cleanup-work one-shot ownership 的 helper；先取得 cleanup-work kref，再 schedule_work；若 schedule_work 返回 false，必须按状态证明已有 worker持有引用，或撤销本次引用。不能让多个路径各自无条件 schedule同一个 work并重复 terminal cleanup。
2. **同步 timeout 与 reset失败：** 同步 waiter可能因 `soft_reseting` 被唤醒，但 reset失败时不能释放 queue/slot publication ref或 GEM。必须由唯一 abort owner将 job置 QUARANTINED，保留明确 quarantine ref，并将错误交给 waiter；waiter结束只能释放 submitter ref，不能释放硬件仍可能访问的资源。

### 13.7 实施结论

本轮确认了 terminal claim 的精确位置、IRQ-local/dispatch-local 引用边界、queue→slot转移点、waiter实际访问范围和 GEM 引用原有位置。也确认 A2b 必须同时处理 cleanup-work one-shot handoff 与 reset-failure quarantine。

因此暂不提交不完整的 kref 行为补丁。下一次编码应先把上述两个未闭合点转成明确状态转移表和所有出口引用配对表，再实现一份完整的 A2b 行为补丁；CI需新增逐路径静态断言并执行完整 patch/apply/build/modpost。


## 14. A2b 状态转移与引用配对表（实现前冻结版）

本节把前述两个未闭合问题收敛为可实现的协议。状态保护的是 terminal/resource ownership；kref保护对象内存及其 GEM/fence 依赖。两者不能混用。

### 14.1 状态定义及唯一合法迁移

| 当前状态 | 事件/竞争者 | 新状态 | 唯一职责 |
|---|---|---|---|
| LIVE | 最后一个有效 PC IRQ，IRQ赢得 terminal claim | COMPLETING | 从 active slot detach；扣减 accounting；one-shot 释放 IOMMU ref；记录结果、signal fence、唤醒 waiter；之后不再访问硬件任务 |
| LIVE | 同步 timeout/submit abort 赢得 claim | ABORTING | 关闭新 dispatch；执行 freeze/drain/synchronize/reset；成功后detach并完成错误收尾 |
| LIVE | NONBLOCK timeout-clean赢得 claim | ABORTING | 同上；成功后由唯一 cleanup worker接管终结及资源收尾 |
| ABORTING | reset + IOMMU恢复全部成功 | RETIRED | 清除queue/slot发布；同步job唤醒waiter，异步job交给唯一worker |
| ABORTING | reset、assert/deassert或IOMMU attach任一步失败 | QUARANTINED | 不释放可能被硬件访问的 GEM/IOMMU资源；保留 quarantine ref；禁止重新调度 |
| COMPLETING | IRQ重复到达/timeout竞争 | COMPLETING | 不重复扣 accounting、不重复domain_put、不重复signal |
| QUARANTINED | 尚无经过验证的硬件停止/设备销毁证明 | QUARANTINED | 任何 waiter/cleanup退出均不能释放 quarantine ref |
| RETIRED | 所有执行上下文释放各自引用 | RETIRED | 最后 kref触发 release_work；worker释放GEM/fence并kfree |

终态claim必须在 `irq_lock` 下以 LIVE→COMPLETING 或 LIVE→ABORTING 的单次比较/赋值完成。若原子状态操作适合在锁内使用，也仍应保持queue/slot/accounting detach与claim同一临界区，避免出现状态与发布位置不一致。

### 14.2 引用持有者与释放点

| 引用 | 取得时机 | 释放时机 | 约束 |
|---|---|---|---|
| Submitter | job_alloc成功，初始ref=1 | sync：wait/copyback/错误处理全部结束；async：ABI copyback与worker handoff完成 | 覆盖submit所有job/args访问 |
| Queue/publication | LIVE job准备入队且schedule确定可提交时，在发布前get | 正常完成或成功abort时，从queue/slot detach后put；reset失败则转为quarantine ref | queue→slot仅转移，不重复get/put |
| Dispatch-local | job_next在锁内从queue取出并准备锁外commit时get | commit函数完全返回后put | 不得依赖slot ref覆盖锁外commit |
| IRQ-local | 不单独设置 | 由active-slot publication ref覆盖handler；外部detach前必须`synchronize_irq()` | 避免重复引用；若未来出现绕过barrier的detach路径再重新评估 |
| Timeout-local | timeout-clean在锁内读active slot并get_unless_zero | timeout/reset/复查流程全部结束 | 不允许锁外裸指针后再get |
| Cleanup-work | 唯一cleanup handoff helper在确认job可异步收尾后get | worker完成后put | 先get再schedule_work；排队失败不能丢引用 |
| Quarantine | LIVE→ABORTING后、执行可能失败的硬件恢复前，取得/保留独立ref | 只有未来证明硬件已停止且资源可安全回收时 | 当前实现阶段没有自动释放条件；reset失败必须永久保留至受控恢复/设备销毁协议 |

### 14.3 Cleanup worker one-shot handoff

不能用 `schedule_work()` 返回值本身作为terminal ownership。采用以下顺序：

1. 调用者先通过 terminal state claim 或在已claim的ABORTING/COMPLETING状态下确认自己是唯一收尾者。
2. 在 `irq_lock` 下设置独立 `cleanup_queued` 标志；只有从false变true的调用者有权安排worker。
3. 成功取得one-shot权后get cleanup-work ref，再在锁外调用 `schedule_work()`。
4. 如果 `schedule_work()` 返回false，视为work已pending/running的异常/重复交接：不得再由当前路径执行第二次cleanup；核实既有worker确实持有其引用。若无法证明，CI/代码审查必须拒绝该路径，不能简单put后继续。
5. worker只执行一次terminal资源收尾，不再次claim或重复detach；完成后put cleanup-work ref。

更优的实现是让 `cleanup_queued` 与唯一terminal owner绑定，避免多个调用者都能进入handoff helper。同步job永不安排cleanup_work：成功abort后写入ret、置完成条件并唤醒waiter，由submitter在退出wait/copyback后释放初始引用。

### 14.4 IOMMU domain ref one-shot规则

- `iommu_ref_held` 仅在schedule成功取得domain ref、二次READY检查通过且queue publication即将完成时置true。
- IRQ正常终结或成功abort终结，在terminal claim/detach临界区将其test-and-clear；真正 `rknpu_iommu_domain_put()` 在锁外执行。
- freeze发生在domain get与publication之间时，由schedule本身put临时取得的ref，不写入job ownership位。
- reset失败/QUARANTINED时不得把尚未证明安全的job-owned IOMMU ref提前put。
- 每个job最多一次job-owned put；无ref的job不得put。

### 14.5 仍需明确的实现前置检查

1. `rknpu_job_schedule()` 的所有失败出口必须区分“publication尚未发生”和“已发布后由terminal owner接管”，确保queue ref与submitter ref不重叠释放。
2. dispatch在`job_next`锁内取得dispatch ref后，若commit前发现recovery冻结，必须走明确取消/put路径；不能留下active slot或漏put。
3. 正常IRQ完成时，terminal claim发生在PC最后一段判断之后；但在“最后一段判断”与terminal claim之间，timeout可能先赢。此时IRQ必须在重新提交PC continuation前确认仍为LIVE；若ABORTING则不再写硬件寄存器。
4. `rknpu_job_wait()` 的超时返回不等于terminal owner已完成abort。submitter必须参与或等待唯一abort owner完成；不能直接free/put publication ref。
5. reset失败时，所有等待者可收到错误并释放自己的local/submitter ref，但quarantine ref与GEM/fence资源必须保留。
6. release_work需在设备workqueue生命周期内保证可执行；驱动remove必须先停止新提交、处理/保留quarantine、flush release work，再销毁workqueue/设备状态。

### 14.6 实施闸门

本协议已把状态和引用责任列明，但**还不等于实现证明**。编码前必须逐个核实固定版本的 `rknpu_job_schedule()`、`rknpu_job_next()`、`rknpu_job_done()`、`rknpu_job_wait()`、submit及cleanup worker在当前合成源码中的调用关系，特别是wait timeout后谁发起同步abort、recovery freeze期间dispatch如何取消。

若发现上表与现有函数调用约束冲突，先修订协议，不允许为了凑表而引入双terminal owner、锁内sleep或hard IRQ析构。


## 15. 对当前 A2a 合成源码的反向核对：实现前阻断项

本轮直接检查当前分支实际被 CI 执行的两个 transformation 脚本及 workflow。这里发现若干必须在 A2b 中处理的现存缺口；它们不是新发现的 upstream事实，而是 A2a 合成结果仍未提供的保护。

### 15.1 当前 schedule 尚无 publication ref

`apply-a2a-schedule.py` 的 NEW schedule：
- 通过 recovery READY检查并增加 `schedule_inflight`；
- IOMMU get成功后设置 `iommu_ref_held=true`；
- 直接把 job加入 core0 todo list；
- 没有 `kref_get()` 或等价 publication ref。

因此现阶段queue/slot生命周期仍依赖原版“某一路径最终free”的隐式约定。A2b必须在queue publication前取得唯一publication ref，并为所有发布前失败与发布后终结出口定义对应put。

### 15.2 当前 job_next 没有 dispatch-local ref

现有合成链仅通过0005增加 recovery state gate；`rknpu_job_next()` 从todo list摘job、写active slot后，锁外执行 `rknpu_job_commit()`。没有独立dispatch-local ref。

即使未来active slot持有publication ref，也不能自动覆盖锁外commit：IRQ/recovery可能在commit调用链尚未返回时摘除slot。因此A2b需在锁内queue→slot转移时另取dispatch-local ref，commit所有出口统一put。

### 15.3 当前 cleanup_work 仍直接free

当前 `CLEANUP_NEW` 只等待 `schedule_done`，随后直接调用 `rknpu_job_cleanup(job)`；cleanup最终进入 `rknpu_job_free()`，直接put GEM/fence并kfree。

这只解决schedule仍在访问job时worker不能抢先释放的问题，不提供：
- cleanup one-shot terminal ownership；
- cleanup-work自身kref；
- IRQ/timeout与worker并发时的唯一终结；
- GEM/fence延迟到最后job引用消失后的release_work。

因此不能把当前0007/schedule_done误认为已具备安全的异步对象生命周期。

### 15.4 当前 submit 仍有直接free与多路径abort

当前 transformation 的 submit：
- schedule未发布时直接 `rknpu_job_free(job)`；
- schedule返回错误且已queued时调用 `rknpu_job_abort(job)`；
- 同步wait结束后成功路径直接cleanup，错误路径直接abort；
- NONBLOCK正常路径返回后由IRQ/timeout cleanup路径负责后续生命周期。

A2b必须把所有这些出口改为明确的引用释放/terminal handoff，最终不允许任一路径绕过状态协议直接调用free。同步submitter初始ref必须覆盖wait、copyback及错误处理；异步submitter ref必须在ABI copyback与handoff完成后释放。

### 15.5 当前 IRQ patch的局部改善及剩余工作

0004已把invalid-status检查移到设置 `irq_entry` 之前，并在status为0时返回 `IRQ_NONE`。这修复了旧handler在无效/共享中断上提前设置irq_entry的特定缺陷。

但A2b仍需：
- active-slot publication ref覆盖handler；外部abort/recovery必须先freeze并`synchronize_irq()`再detach/put；
- 对有效status的job在进入锁外完成路径前确认LIVE/active ownership；
- 让`irq_entry`不再作为terminal detach的所有权判据，或确保其语义不与状态claim冲突。

### 15.6 workflow当前验收能力不足

当前workflow静态断言只验证schedule_done、schedule_inflight、单核队列及recovery gate，没有验证：
- job kref取得/释放配对；
- 所有job直接free路径消失；
- dispatch/IRQ/timeout/cleanup local ref；
- GEM/fence put只在deferred release worker；
- terminal state单次迁移；
- cleanup one-shot；
- quarantine ref保留；
- PC中间段不terminal claim。

A2b必须增加针对生成后的`rknpu_job.c`与header的静态检查，并增加可在CI runner执行的路径/状态模型测试。单纯grep数量不足以证明所有控制流出口配对，但可作为基础防回归检查；更关键的控制流约束需由小型脚本解析固定函数结构或用可执行模型测试覆盖。

### 15.7 实施结论更新

现在已明确当前合成源码并没有任何完整的job对象引用保护；A2a提供的是私有args、schedule/recovery互斥及schedule/cleanup屏障，不是完整生命周期修复。

因此A2b应作为一次完整的`rknpu_job.c`生命周期改造提交，配套job header字段和CI检查；不能拆成“先给job加kref”或“先让cleanup worker refcount化”的半成品。优先保持原有函数与机制，围绕发布、终结和释放点做最小改动。


## 16. IRQ completion 与 PC continuation 的关键竞态：实现约束

本轮重新逐行检查固定 upstream 的 `rknpu_job_done()`、`rknpu_job_subcore_commit_pc()`、`rknpu_irq_handler()`，并对照当前0004/0005/0006合成路径。确认以下竞态必须在A2b行为补丁中解决。

### 16.1 PC中间段提交不能只检查一次状态

原版 `rknpu_job_done()` 在锁外递增 `submit_count[core]`。若尚未达到最后一段门槛，就直接调用 `rknpu_job_subcore_commit()`，重新编程PC寄存器并启动下一段任务。

可能的交错：
1. IRQ handler确认当前段status有效，准备处理job。
2. timeout-clean开始recovery freeze，并赢得 LIVE→ABORTING。
3. IRQ路径继续执行中间段分支，调用 `rknpu_job_subcore_commit()`，对已进入ABORTING的job重新写PC寄存器。
4. reset与新一段硬件提交发生交错，破坏“freeze后不再向硬件派发”的保证。

因此A2b不能在IRQ入口无条件terminal claim（会误杀PC中间段），也不能只在最后一段才检查状态。每次IRQ处理必须在状态/所有权协议下决定“继续PC下一段”还是“终止/忽略”；对中间段，必须在允许寄存器提交的临界协议内确认job仍是LIVE且仍拥有active slot，并保证timeout不能在确认后、实际寄存器提交前完成freeze/reset。由于PC寄存器提交可能需要多个MMIO写，不能简单把整个提交函数搬入spinlock；需要用dispatch/IRQ inflight屏障或专用commit-inflight计数，让recovery freeze先阻止新continuation，再等待已获准的continuation完成，最后再reset。

### 16.2 最后一段完成的slot detach与terminal claim必须原子化

原版在最后一段路径中：
- 先在 `irq_lock` 下清 `subcore_data->job` 并扣task_num；
- 解锁后再递减 `interrupt_count`；
- 归零后才释放IOMMU ref、设置DONE/ret、signal fence和唤醒waiter。

这留下slot已经为空、job尚未完成terminal状态迁移的窗口。此时另一路timeout/recovery可能认为active slot无job，而job仍在IRQ路径继续访问；或者新job被dispatch进slot，而旧job仍在做terminal处理。

A2b应在同一个 `irq_lock` 临界区中：
- 确认这是最后一个必要core/最后一段；
- claim LIVE→COMPLETING；
- detach active slot并扣accounting；
- test-and-clear IOMMU ownership；
- 发布completion结果的状态/标记。

随后在锁外执行domain_put、fence signal及waiter wakeup。对于RK3566单核，唯一core使判断更简单，但仍不能把“slot为空”与“job已终结”分成两个可竞争步骤。

### 16.3 IRQ handler 的存活保障与状态授权

0004把status读取和job字段验证移到`irq_lock`内，修复invalid IRQ提前写`irq_entry`的问题。A2b不增加IRQ-local kref：active-slot publication ref在handler退出前保持；任何外部abort/recovery都必须先freeze并`synchronize_irq()`，之后才可detach/put。有效status仍需在`irq_lock`下确认job为LIVE且slot归属匹配；非LIVE、无job、invalid status或recovery非READY时只ack并退出，不得进入PC continuation或完成逻辑。

### 16.4 Recovery freeze屏障应覆盖PC continuation

当前0005的 `dispatch_inflight` 只在 `rknpu_job_next()` 锁外commit期间计数；它不覆盖IRQ触发的PC中间段 continuation。故当前freeze等待dispatch_inflight归零，并不能证明没有IRQ路径正在重新提交PC段。

PC continuation保持在同步IRQ handler调用链内，由`synchronize_irq()`覆盖；不增加IRQ-local inflight或独立continuation计数。freeze顺序应为：
1. 在锁内发布FREEZING，拒绝新schedule和新PC continuation；
2. 等待已获准的dispatch与PC continuation退出；
3. synchronize唯一NPU IRQ；
4. 再进入RESETTING并执行硬件reset。

不得以 `synchronize_irq()` 单独替代PC continuation计数：IRQ handler若在调用同步点之前已退出，但把PC提交委托给其他上下文，仍需要独立屏障。当前固定路径是handler内同步调用continuation，故一个准确覆盖handler整个有效处理区间的IRQ inflight计数可满足要求；若实现仍完全在hard IRQ内执行，必须确保计数从取得job引用前后正确建立并在所有出口递减。

### 16.5 本项结论

这是A2b实现的阻断项。若只做terminal state/kref而不收敛“PC中间段继续提交”与“recovery freeze”之间的竞争，仍可能在reset期间向硬件写入新任务。必须在行为补丁和CI中明确覆盖：
- IRQ有效status与LIVE状态检查；
- PC中间段不terminal claim；
- PC continuation获准/拒绝；
- freeze等待已获准continuation退出；
- 最后一段完成时原子terminal claim + slot detach；
- publication ref持续覆盖handler；外部detach前必须`synchronize_irq()`。


## 17. Recovery屏障复核：IRQ同步足够覆盖PC continuation，但schedule drain缺失

- 审计日期：2026-12-16
- 固定对象：A3a `0005-add-recovery-freeze-primitives.patch`、A2a `apply-a2a-schedule.py`、upstream `src/rknpu_job.c@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 本节为源码静态审计，不代表补丁已修改或CI/实机验证。

### 17.1 不应额外引入IRQ inflight计数

固定upstream中，PC中间段 continuation由 `rknpu_job_done()` 在hard IRQ调用链内同步执行 `rknpu_job_subcore_commit()`，没有把continuation委托给workqueue或其他异步上下文。0005记录的 `npu_irq` 是成功注册的唯一NPU IRQ，`synchronize_irq(npu_irq)` 会等待该IRQ当前正在执行的handler退出。

因此，当前结构下最小屏障不需要再增加独立IRQ inflight计数。正确性来自以下顺序：
1. 在 `irq_lock` 下发布FREEZING；此后新进入的handler在检查recovery state后只能ack并退出，不能进入job_done/PC continuation。
2. 已经在FREEZING发布前通过READY检查的handler，可能继续执行PC continuation；但它仍处于该IRQ handler调用期间。
3. process-context recovery路径调用 `synchronize_irq(npu_irq)`，等待这些已获准的handler（包括PC寄存器提交）完全退出。
4. synchronize完成后才进入RESETTING并执行reset。

这避免了把多个MMIO写序列放进spinlock，也避免为同一同步IRQ调用链重复维护计数。若未来把PC continuation移出hard IRQ、委托异步worker，必须重新增加独立continuation lifetime屏障；当前结论不适用于该架构变化。

### 17.2 当前0005的等待顺序仍不完整：缺少schedule_inflight drain

A2a schedule transformation在 `irq_lock` 下通过READY检查后增加 `schedule_inflight`，随后在锁外执行IOMMU domain get/switch；完成后再次在锁内检查READY，才发布job到queue。FREEZING若发生在两次检查之间，schedule会在第二次检查失败后put临时domain ref并退出。

但当前0005 `rknpu_recovery_begin()` 只等待 `dispatch_inflight == 0`，没有等待A2a引入的 `schedule_inflight == 0`。因此recovery可能在某个schedule仍执行domain get/switch或临时ref回滚时进入reset/IOMMU recovery。第二次READY检查可以阻止晚到的queue publication，却不能证明锁外IOMMU操作已结束。

这是当前冻结屏障中真实存在的缺口，优先级高于新增IRQ计数。最小修正是在FREEZING发布后、reset之前，先等待schedule_inflight归零，再等待dispatch_inflight归零，最后synchronize_irq。schedule路径必须保证每个成功增加schedule_inflight的出口都恰好递减并唤醒schedule_wait。建议顺序：
1. 锁内READY→FREEZING并置 `soft_reseting=true`；
2. `wait_event(schedule_wait, schedule_inflight == 0)`；
3. `wait_event(dispatch_wait, dispatch_inflight == 0)`；
4. `synchronize_irq(npu_irq)`（仅当已成功注册）；
5. 锁内设置RESETTING。

先等待schedule可确保schedule触发的job_next/dispatch及IOMMU临时ref回滚全部完成；dispatch drain仍保留，因为dispatch也可能由IRQ完成路径触发，不能只依赖schedule计数。

### 17.3 不会形成锁等待死锁的必要条件

- 两个wait_event都必须在释放 `irq_lock` 后执行；当前0005满足这一点。
- schedule/dispatch退出路径不得等待recovery_finish，也不得持有reset_lock或等待一个由recovery线程释放的资源。
- schedule的所有出口（IOMMU get失败、二次READY失败、成功发布及后续job_next返回）必须汇入唯一inflight decrement。
- dispatch计数必须在锁外commit完整返回后递减；当前0005满足这一点。
- `synchronize_irq()` 必须在process context调用，不能由NPU IRQ handler自身调用；当前recovery_begin契约为process context。
- handler在FREEZING分支只能ack并return，不能等待schedule/dispatch drain或reset completion。
- 需要同时考虑schedule在`rknpu_iommu_domain_get_and_switch()`中的等待：不同domain且`iommu_domain_refcount`非零时，该函数会轮询等待，固定超时为`RKNPU_SWITCH_DOMAIN_WAIT_TIME_MS=6000 ms`。FREEZING期间IRQ不再释放active job的domain ref，因此等待中的schedule可能走满该6秒超时后才退出；这是有界恢复延迟，不是永久死锁。不得把它描述为无限等待。
- 是否为该IOMMU等待增加recovery-aware提前退出，需先证明不引入`domain_lock`与`irq_lock`的反向嵌套；若不能用无锁/READ_ONCE方式安全实现，则保留现有6秒上限，不为缩短恢复时间扩大锁设计。

若任一后续实现让IRQ handler等待recovery线程，或让schedule/dispatch等待reset_lock持有者完成，则上述顺序会形成死锁，必须重新审查。

### 17.4 当前结论与下一步

**已由固定源码确认：**
- PC continuation完全处于同步NPU IRQ handler调用链中；
- 因此 `synchronize_irq(npu_irq)` 可覆盖已获准continuation，不需重复增加IRQ inflight计数；
- A2a确实增加schedule_inflight，而0005 recovery_begin没有等待它。

**尚未验证：**
- 需要新增CI断言检查FREEZING后等待schedule_inflight、dispatch_inflight，再synchronize_irq，最后进入RESETTING；
- 需要CI检查schedule所有出口的inflight递减/唤醒配对；
- 尚无该修正的GitHub Actions结果，更无实机验证。

下一步应先制作一个只修复recovery_begin等待顺序的窄补丁及workflow断言，不同时改job terminal/kref行为。通过CI后，再继续审计同步wait timeout与abort owner交接。


## 18. 第17节结论更正：A2a 0006 已经补齐 schedule drain

复核实际提交链后，发现第17节有一处遗漏：不能只看0005原始patch判断最终合成源码。A2a的 `0006-private-submit-args-and-schedule-ownership.patch` 已经增加：
- `schedule_inflight` / `schedule_wait` 设备字段及probe初始化；
- `rknpu_recovery_begin()` 中等待 `schedule_inflight == 0`；
- A2a schedule变换中的统一 `out:` 出口，所有成功增加inflight的路径都递减，并在归零时唤醒waiter。

因此，**当前0005+0006+A2a脚本的实际CI合成源码已经具备schedule drain**。第17节所称“当前recovery_begin遗漏schedule_inflight drain”只适用于单独查看0005，不能作为当前分支最终源码的缺陷结论。无需新增驱动补丁。

### 18.1 当前等待顺序是合理的，不要调整

当前0006的顺序是：
1. FREEZING发布；
2. 等待 `dispatch_inflight == 0`；
3. 等待 `schedule_inflight == 0`；
4. `synchronize_irq(npu_irq)`；
5. RESETTING。

这里先等dispatch、再等schedule是有意且安全的：schedule事务在成功发布job后会同步调用 `rknpu_job_next()`，可能在schedule_inflight仍未递减时产生dispatch。先等待dispatch让这些已启动的提交退出；再等待schedule则证明整个schedule事务（包括IOMMU临时引用回滚或成功发布后的收尾）已经退出。反过来先等待schedule也未必有问题，但没有必要改动已验证的顺序。

PC continuation仍由hard IRQ handler同步执行，最后的 `synchronize_irq()` 覆盖其完整执行期。当前没有理由增加IRQ inflight计数，也没有理由增加额外的continuation计数。

### 18.2 实际结论

- **已验证（源码/CI链）：** 0006增加schedule drain；schedule统一出口递减；recovery先drain dispatch再drain schedule，随后同步唯一NPU IRQ。
- **已验证（已有CI基线）：** Run #119通过，commit `4c441d997eebdeb14c2b7c907889d655150a30d8`，但它验证的是当时整条patch/脚本构建链；不是实机运行验证。
- **未验证：** recovery begin/finish尚未接入实际timeout abort终结路径，故尚未验证真实reset期间的全生命周期行为。
- **行动：** 不制作重复的schedule drain补丁，不改当前等待顺序。下一步转向同步wait timeout与submit abort的owner交接审计。


## 19. 同步wait timeout与submit abort交接审计

固定对象：upstream `src/rknpu_job.c@a8792fe6b633f90cf2c6808267cac327537ab4cf`，结合0006/A2a实际submit变换。静态审计，无行为补丁。

### 19.1 同步submit的实际收尾规则

同步分支仍由submitter持有job并负责最终收尾：
- schedule未成功入队：copyback后直接释放job；
- schedule已入队且wait成功：copyback后正常cleanup；
- schedule已入队但wait或schedule返回错误：copyback后进入 `rknpu_job_abort()`。

因此，同步job不能像NONBLOCK job那样直接交给cleanup_work。waiter仍需要读取job结果、`last_task`、`int_status`及args输出；必须由submitter在wait结束后完成copyback并释放其持有的对象引用。

### 19.2 wait的三个重要返回场景

1. **正常完成：** wait condition因 `RKNPU_JOB_DONE` 满足，检查DONE后返回0；submitter正常cleanup。
2. **真正等待超时：** `wait_event_timeout()`返回0，经过最多三轮等待后进入超时分支；若存在last_task，读取PC task status并返回 `-ETIMEDOUT`。submitter将 `job->ret` 设为该错误，再调用abort；旧abort因此尝试soft reset。
3. **被soft_reseting唤醒：** wait condition也包含 `rknpu_dev->soft_reseting`。若因reset唤醒但job尚未DONE，wait函数不会把它当作成功，而是返回 `-EINVAL`。submitter随后进入abort；由于ret不是 `-ETIMEDOUT`，旧abort只做旧清理，不会发起reset。

第三种场景是关键的owner交接点：如果未来recovery_begin设置soft_reseting并唤醒waiter，不能让submitter再独立执行旧abort并释放IOMMU/job资源。recovery owner必须先决定该job的terminal状态；waiter只能在醒来后读取结果、copyback并释放自己的object reference，不能二次终结job。

### 19.3 当前wait本身还有两个不应扩大处理的边界

- `last_task`在wait结束后从job读取，随后访问 `last_task->int_status`；IRQ完成路径可能已唤醒waiter。A2b必须保证waiter的job/GEM对象引用覆盖这段读取，且GEM最后put延后到可睡眠release worker。
- `job->last_task`和超时状态采样并非一个原子terminal判定。不能仅凭wait返回 `-ETIMEDOUT` 就认定timeout赢得terminal ownership；必须在统一terminal锁内检查当前state并claim LIVE→ABORTING。若IRQ已先claim COMPLETING，timeout只能观察最终结果，不得再detach/put/free。

### 19.4 最小交接规则

A2b只需明确以下规则，不另造一套waiter状态机：
- 同步submitter始终持有submitter object ref，负责wait、ABI copyback，最后put。
- IRQ完成或timeout/recovery只有一个terminal owner，负责LIVE→COMPLETING/ABORTING的唯一迁移、queue/slot/accounting detach及IOMMU ref one-shot释放。
- recovery冻结唤醒同步waiter时，waiter不得因 `-EINVAL` 自动执行旧abort；应观察terminal state，若仍由recovery持有终结权，只返回/等待其结果并完成copyback。
- 只有terminal owner已成功完成abort且硬件/IOMMU安全后，才允许释放发布引用；reset失败进入QUARANTINED，不能由waiter清理资源。
- NONBLOCK仍由唯一cleanup worker承担其submitter handoff后的object ref；同步路径不安排cleanup_work。

### 19.5 结论

**已确认：** soft_reseting是wait condition；reset唤醒但未DONE会返回`-EINVAL`，同步submitter随后进入旧abort；旧abort对该错误不会再次reset，却会直接释放IOMMU ref并cleanup job。这与未来recovery owner接管终结权的模型冲突。

**设计要求：** A2b必须把同步submitter的“wait/copyback/object put”与“terminal abort/资源detach”分开。无需增加复杂的waiter状态机，也不能让waiter和recovery各自调用abort。

**未验证：** 目前recovery API尚未接入abort路径，以上是静态调用链推演，不是运行时竞态复现。


## 20. IRQ完成与同步timeout竞争：最小串行化点

固定源码逐行核对upstream `rknpu_job_done()`、0004 IRQ校验改动、A2a submit路径。结论是：不需要新锁；现有 `irq_lock` 足以作为terminal claim串行化点，但claim必须覆盖PC分段判断，不能只包住最后的slot清理。

### 20.1 当前竞态的实际窗口

当前有效IRQ路径在 `irq_lock` 下读取active job、验证status并设置 `irq_entry`，随后释放锁；`rknpu_job_done()` 才在锁外递增 `submit_count`，判断是否还有PC分段：
- 若不是最后一段，锁外直接调用 `rknpu_job_subcore_commit()`，重新写PC寄存器；
- 若是最后一段，稍后才重新取得 `irq_lock` 清active slot并扣task_num；
- 最后才递减interrupt_count、释放IOMMU ref、设置DONE、signal fence并唤醒waiter。

同步wait timeout由submitter进入abort；timeout-clean只在NONBLOCK新submit前执行。timeout/abort与IRQ可在上述两个锁区间之间交错。特别是中间PC段已经通过IRQ校验、设置irq_entry后，timeout可能先reset/abort，而IRQ随后仍执行PC continuation。仅在最后一段清slot时claim terminal不够。

### 20.2 最小修复：在同一irq_lock内判定段次并授权continuation

有效IRQ处理在持有 `irq_lock` 时，必须完成以下短操作：
1. 验证当前active job仍是LIVE且recovery仍允许处理；
2. 依赖active-slot publication ref保持job存活，不另取IRQ-local ref；
3. 在锁内更新该job的本段完成计数并判断PC中间段或最后一段；
4. 中间段：在锁内确认LIVE并获准continuation，随后锁外执行原有`rknpu_job_subcore_commit()`；handler保持执行直至该提交返回，由`synchronize_irq()`覆盖该区间；
5. 最后一段：在锁内claim LIVE→COMPLETING，并同时detach slot、扣task_num、one-shot摘取IOMMU ref ownership；锁外执行domain_put、DONE/ret、fence signal和waiter wake。

这里的continuation计数只覆盖“已获准但尚未完成的PC寄存器提交”，不是通用IRQ inflight。recovery在锁内发布FREEZING后等待该计数归零，再synchronize_irq。若选择让整个有效IRQ handler由synchronize_irq覆盖，也可以省去continuation计数，但必须保证terminal段次判定与FREEZING的授权检查处于同一个irq_lock临界区，且handler在锁外continuation完成前不退出。**两种屏障只能选一种，优先使用现有synchronize_irq覆盖整个handler，避免额外计数。**

### 20.3 timeout/abort如何与IRQ竞争

timeout/abort必须在同一 `irq_lock` 下尝试LIVE→ABORTING：
- timeout先claim成功：摘除queue/slot/accounting并取得terminal ownership；随后FREEZING阻止新IRQ有效处理，synchronize_irq等待已经进入的IRQ退出。已被允许的中间段continuation完成后才reset。IRQ若看到非LIVE，只ack并退出，不再done或continuation。
- IRQ最后段先claim成功：timeout看到COMPLETING，不得reset、domain_put或cleanup；同步submitter等待/观察IRQ发布的完成结果，随后copyback并put自己的submitter ref。
- IRQ中间段先获准：它尚未terminal claim，但该handler必须在完成PC continuation后才退出；timeout可claim ABORTING并发布FREEZING，随后synchronize_irq等待这段continuation结束，再reset。不能因中间段曾设置 `irq_entry` 就拒绝清slot或放弃abort。

### 20.4 waiter读取结果的安全边界

IRQ最后段在锁外写DONE/ret并唤醒waiter。submitter ref持续到wait/copyback完成；active-slot publication ref覆盖handler；terminal detach后由唯一owner释放publication ref。这样waiter仍可安全读取job args和`last_task->int_status`。GEM资源最终put由最后一个job kref触发release_work执行。

### 20.5 不扩大范围的实现约束

- 不增加新mutex，不改变PC分段算法，不改变 `rknpu_job_subcore_commit()` 的寄存器写入序列。
- 仅把段次计数/continuation授权和terminal claim移动到现有 `irq_lock` 下；MMIO提交仍在锁外。
- recovery继续使用已有FREEZING + dispatch/schedule drain + `synchronize_irq()`；不另加通用IRQ计数。
- 同步timeout与NONBLOCK timeout-clean共用同一个terminal claim/abort helper；不同之处仅是同步由submitter收尾、异步由cleanup worker收尾。
- `irq_entry` 不再作为是否允许detach/cleanup的所有权判据；它只是诊断/历史字段，不能替代terminal state。

### 20.6 本轮结论

**已确认：** 当前段次判断在锁外，PC continuation与timeout/reset存在检查-使用竞态；最后段slot detach也晚于段次判断。现有irq_lock可提供唯一串行化点。

**实现决策：** 不增加额外IRQ inflight计数。利用现有 `synchronize_irq()` 覆盖整个有效handler，新增逻辑仅需在irq_lock下完成授权/claim，handler必须在PC continuation完成后才返回。

**待验证：** A2b CI需覆盖中间段不claim、timeout先claim时IRQ不再continuation、IRQ最后段先claim时timeout不reset、FREEZING后新IRQ只ack退出、已获准continuation在synchronize_irq返回前完成。


## 21. Cleanup handoff 与全部引用出口：实现冻结协议

重新对照固定 upstream 的 alloc/free/cleanup、A2a 合成 submit/schedule 和 IRQ done 后，将 cleanup one-shot 与 quarantine 收敛为以下可直接编码的规则。这里不引入第二套 worker，也不改变现有 cleanup_work 的用途。

### 21.1 两种 work 的职责必须分开

- `cleanup_work`：只用于 NONBLOCK job 的 terminal resource cleanup。它持有一个明确的 cleanup-work kref，等待 `schedule_done` 后由唯一terminal owner安排；完成终结收尾后 put该引用。
- `release_work`：只用于 job kref归零后的最终析构。release callback只queue该work；worker执行原版唯一的 `rknpu_gem_object_put()`、`dma_fence_put()`，最后kfree job及尾随args。
- 同步job不使用cleanup_work；submitter在wait/copyback及terminal结果处理结束后释放自己的引用。
- 不允许cleanup_work直接调用旧 `rknpu_job_free()`；它只执行terminal owner指定的一次性收尾，再释放自己的job引用。

### 21.2 cleanup one-shot helper

所有NONBLOCK cleanup触发点（IRQ正常完成、timeout-clean/abort、schedule入队后错误）必须统一调用同一个helper，不得直接调用 `schedule_work(&job->cleanup_work)`。

helper的顺序固定为：
1. 持 `irq_lock` 检查job state及 `cleanup_queued`。
2. 只有当前terminal owner且 `cleanup_queued == false` 时，置true并取得cleanup-work kref；其他调用者不再排队、不再取得引用。
3. 解锁后调用 `schedule_work()`。
4. 如果返回true，work引用归worker。
5. 如果返回false，视为work已处于pending状态；本次持有的引用仍归该pending worker，不得put。该情况必须记录为静态/运行时异常，因为正常设计下one-shot位应阻止第二次排队。
6. worker先等待 `schedule_done`，再执行唯一terminal cleanup；结束时put cleanup-work kref。

helper不得在持有spinlock时调用schedule_work、等待completion或执行资源释放。若状态已是COMPLETING/ABORTING，只有记录在状态中的唯一terminal owner可以安排worker；输家不能凭“看到ASYNC”自行排队。

### 21.3 引用配对表（RK3566 DRM GEM）

| 引用类别 | get/取得位置 | put/释放位置 | 覆盖范围 |
|---|---|---|---|
| submitter初始ref | job alloc初始化kref=1 | 同步submit所有wait/copyback/结果读取结束；异步submit schedule/copyback及ret处理结束 | submit函数内全部job访问 |
| publication ref | schedule在irq_lock下准备发布queue前 | 唯一terminal owner完成安全detach后；reset失败则转为quarantine持有 | todo list或active slot，queue→slot只转移不改计数 |
| dispatch-local ref | job_next在锁内从queue取job并确认发布active时 | 锁外commit路径完全结束 | job_commit及其锁外访问 |
| IRQ handler保护 | 不单独get；active-slot publication ref覆盖handler | 外部abort/recovery在`synchronize_irq()`后才detach/put | 避免重复IRQ-local引用 |
| timeout-local ref | timeout-clean在锁内读取active slot并get | timeout判定/terminal竞争/recovery处理结束 | 锁外读取timestamp/args和reset路径 |
| cleanup-work ref | one-shot helper锁内取得，排队前 | cleanup_work全部访问结束 | schedule_done等待及异步终结收尾 |
| quarantine ref | reset/IOMMU恢复失败时，由publication ref转移或另行get | 仅在设备销毁/硬件停止已被证明后 | 防止仍可能DMA时job/GEM过早释放 |

同一引用不能同时记作publication和quarantine；失败转换必须在同一锁保护下完成明确的所有权转移。kref_put一律在irq_lock外执行。

### 21.4 terminal资源收尾与object析构的边界

- COMPLETING：IRQ最后段已从slot detach并取得唯一terminal权。锁外释放one-shot IOMMU ref、设置DONE/ret、signal fence、wake waiter；NONBLOCK再调用cleanup one-shot helper。同步submitter自行读取结果并结束。
- ABORTING成功：recovery owner确认reset及IOMMU attach成功后，完成queue/slot/accounting detach和one-shot IOMMU put；写错误并唤醒同步waiter，或为NONBLOCK安排cleanup_work。
- QUARANTINED：禁止IOMMU domain put（除非另有独立证明该job不再拥有该ref）、禁止GEM/fence final put、禁止清除最后一个publication/quarantine ref；同步waiter可以收到错误并释放submitter ref，但job及其GEM仍由quarantine ref保活。
- RETIRED：表示terminal资源收尾已经完成，不表示对象立即free；剩余submitter/IRQ/dispatch/worker refs自然归零后才触发release_work。

### 21.5 alloc/free必须同步改造，不能保留旁路

固定upstream的 `rknpu_job_alloc()` 仅对NONBLOCK分配尾随args，并仅为NONBLOCK初始化cleanup_work；A2a转换后所有job均分配尾随args并初始化schedule_done。A2b应在这一合成alloc路径上：
- 所有job统一初始化kref、release_work及state=LIVE；
- cleanup_work仍只初始化/使用于NONBLOCK，或统一初始化但严格禁止同步路径排队；
- 保留原alloc中一次 `rknpu_gem_object_get()`，不增加第二次get；
- 删除直接free语义，将所有旧 `rknpu_job_free()` 调用改为对应持有者 `rknpu_job_put()`；
- release worker成为唯一包含GEM put、fence put和kfree的函数。

### 21.6 本节实现验收条件

- 全源码只有release worker包含GEM put、fence final put及kfree(job)。
- 所有cleanup_work排队调用都经过one-shot helper。
- 同步submit路径没有cleanup_work排队，也没有terminal输家执行abort cleanup。
- queue→slot仅转移publication ref；dispatch/IRQ/timeout/work均有独立局部ref。
- reset失败时publication ref明确转quarantine，waiter退出不会释放该ref。
- `schedule_done` 仍只保护schedule transaction，不被误当作submitter/job lifetime ref。
- 每个kref_get/put出口、每个IOMMU ref get/put路径均有静态配对检查；无spinlock内put。
- CI除strict modpost外，检查上述唯一析构点、one-shot调用点、同步/异步分流和quarantine路径。

**状态：** 这是实现协议冻结，不代表代码已修改或验证。若实际合成源码与上述任一入口不匹配，先修订协议，不得以局部补丁绕过。


## 22. A2b 首轮代码落点与不可拆分边界（固定 upstream + A2a 合成链）

本轮重新核对固定 upstream 的完整 `rknpu_job.c`，并结合CI中A2a的真实合成步骤，确定行为补丁必须覆盖的函数边界。避免把旧upstream函数名误当成A2a后的最终源码。

### 22.1 必须在同一行为变更中覆盖的函数

| 函数/位置 | A2b必须完成的事 | 不允许留下的旧行为 |
|---|---|---|
| job header | state、kref、release_work、cleanup one-shot、IOMMU ownership字段 | 只有kref字段却仍直接free |
| alloc | 所有job统一尾随私有args；初始化kref/state/work；保留单次GEM get | 同步job仍指向调用者args栈内存 |
| free/cleanup | 改成持有者put；唯一release worker做GEM/fence put及kfree | 任意submit/IRQ/abort/work直接kfree |
| schedule | READY检查后取得publication ref；实际queue发布与ref ownership原子关联 | queue中job没有publication ref |
| job_next | 锁内queue→slot转移publication ownership；另取dispatch-local ref；锁外commit后put | 仅靠dispatch_inflight保护job内存 |
| IRQ handler | 由active-slot publication ref覆盖handler；有效status后进入job处理；invalid status不污染terminal标记 | 不增加重复IRQ-local ref；外部detach必须先`synchronize_irq()` |
| job_done | 在锁内更新PC段次；中间段只获准continuation；最后段claim COMPLETING并detach/扣accounting/摘IOMMU ownership | submit_count在锁外与timeout竞争；多个路径重复domain_put |
| abort/recovery | 唯一claim ABORTING；freeze/drain/synchronize/reset；成功后detach；失败QUARANTINED | reset失败仍清理/free或忽略attach错误 |
| timeout_clean | 锁内取得active/queue local ref；不再批量无条件cleanup所有queue job；同步job唤醒submitter，async由唯一worker接管 | 对所有drained job一律schedule cleanup_work |
| wait | submitter ref覆盖wait及last_task访问；明确识别terminal结果；不在输掉terminal claim后再次abort | soft_reseting唤醒后走旧abort重复释放 |
| submit | 所有失败/成功出口按submitter ref put；同步与NONBLOCK handoff严格分开 | 保留直接job_free/abort多出口 |
| remove | 先阻止新submit并停止IRQ/dispatch；处理quarantine；flush release work后释放设备资源 | WARN后继续销毁仍被job引用的设备对象 |

### 22.2 两个必须在编码前处理的实现细节

**A. PC段次计数与最后段claim必须同锁。** 当前 `rknpu_job_done()` 在锁外执行 `atomic_inc_return(submit_count)`。A2b应将“增加段次、判断是否最后段、确认state仍LIVE”放入irq_lock。中间段解锁后执行原 `rknpu_job_subcore_commit()`；最后段在锁内claim并detach。因为IRQ handler在PC continuation结束后才返回，已有 `synchronize_irq()` 可以覆盖这个锁外寄存器提交，无需增加另一套IRQ计数。

**B. timeout_clean不能把队列中所有job都当作异步job。** 当前函数仅由NONBLOCK submit触发，但它会drain同一core的整个todo_list，并对每个job调用 `schedule_work(&job->cleanup_work)`。队列中的job可能属于同步submitter。A2b必须对每个摘除job取得明确的terminal claim和local/publication引用：
- NONBLOCK：唯一owner安排cleanup_work；
- 同步：设置错误并wake对应waitqueue，submitter完成wait/copyback后put；
- 任何reset失败：保留quarantine ownership，不得让waiter或worker释放硬件仍可能访问的GEM。
不得通过“只清理ASYNC job”简单跳过同步job，因为同步job仍须从queue摘除、扣accounting并唤醒。

### 22.3 A2b最小提交组织

虽然A2b必须一次闭合所有job引用路径，但仓库提交可以分成两个可审查提交，不形成不完整行为状态：
1. **先提交CI测试基础设施**：新增合成源码导出/断言脚本和workflow步骤；此提交不改变驱动行为，CI仍运行旧行为基线。
2. **再提交单一A2b行为实现**：job header、job.c转换、必要的reset glue和静态断言一起进入；任何引用路径未闭合就不合并此行为提交。

行为补丁不再拆成“先加kref、以后再接IRQ/timeout”的多个可独立应用patch。A2b完成后再跑目标6.1.194真实配置build与strict modpost。

**状态：** 函数级落点已静态确认；本节是编码约束。尚未创建行为patch、尚未跑新CI、没有实机结论。


## 23. A3a recovery mutex与原版soft_reset的调用契约（新增阻断项）

本轮把 A3a 的 `rknpu_recovery_begin()/finish()` 与固定 upstream 的 `rknpu_soft_reset()` 放在同一调用链中复核，发现一个必须在 A2b 编码前解决的锁契约问题。

### 23.1 已确认的锁冲突

- `rknpu_recovery_begin()` 首先执行 `mutex_lock(&rknpu_dev->reset_lock)`，成功后一直持有该 mutex，直到配对的 `rknpu_recovery_finish()`。
- 固定 upstream 的 `rknpu_soft_reset()` 自己执行 `mutex_trylock(&rknpu_dev->reset_lock)`。
- 因此，recovery owner 在 `rknpu_recovery_begin()` 成功后若直接调用 `rknpu_soft_reset()`，`mutex_trylock()` 必然失败，函数会返回 0，却不会执行任何 reset control 或 IOMMU detach/attach。
- 这会把“没有执行reset”伪装成“reset成功”。不能用该组合实现 A2b recovery。

### 23.2 最小修正方向

保留 A3a begin/finish 对 reset mutex 的所有权，不改变原 reset-control 顺序；将 reset-control及IOMMU detach/attach主体提取为一个明确的“调用者已持有 reset_lock”内部函数，例如 `rknpu_soft_reset_locked()`：

1. 内部函数不再 trylock/unlock `reset_lock`。
2. 内部函数执行原版 assert/deassert顺序、delay及IOMMU detach/attach。
3. IOMMU attach错误必须传播，不能忽略。
4. recovery owner按 `begin → soft_reset_locked → job terminal detach/ownership resolution → finish(success)` 顺序执行。
5. 原有 `rknpu_soft_reset()` wrapper若仍需保留给非A2b调用者，可继续使用trylock，然后调用同一个locked内部函数并解锁；但A2b路径不得再调用wrapper。
6. reset或IOMMU恢复失败时，调用 `recovery_finish(false)`，设备保持RECOVERY_REQUIRED；相关job进入QUARANTINED并保留publication/quarantine引用。

该拆分只整理reset函数的锁所有权，不改变 reset control 的硬件顺序，也不引入第二把锁。

### 23.3 timeout queue drain的accounting补充

再次核对固定 upstream `rknpu_job_timeout_clean()` 与 `rknpu_job_schedule()`：

- schedule对每个目标core增加 `subcore_data->task_num`。
- 正常完成时 `rknpu_job_done()` 在清active slot时扣减对应task数。
- 旧timeout-clean在移除active/queued job的list/slot后，没有对被摘除的queued job逐core扣减 `task_num`。
- 因而A2b统一detach helper必须按每个core的实际位置恰好扣减一次：若 `subcore_data->job == job`，清slot并扣减；否则若该job仍在该core todo list，unlink并扣减。queue→active本身不改变task_num。
- 不得对同一job/core同时按slot和list重复扣减；也不得在已经由正常completion detach的job上再次扣减。

这项accounting修正与terminal claim必须在同一个 `irq_lock` 临界区完成，避免timeout和IRQ完成各自扣减。

### 23.4 状态

- **已确认（源码静态）：** recovery_begin持有reset_lock；原soft_reset使用trylock；二者直接嵌套会跳过真实reset并返回0。
- **已确认（源码静态）：** timeout-clean移除queued job时缺少task_num扣减。
- **已实现；Run #141暴露并已修正一个目标API编译错误：** Linux 6.1目标中的`iommu_detach_device()`返回`void`，不能检查其返回值；0008现直接调用detach，并检查/传播`iommu_attach_device()`的返回值。Run #141失败于该API误用；修正提交`6980730`，CI断言同步提交`efcbc1e`，Run #144等待执行。补丁仍要求调用者持有`reset_lock`，recovery路径的bypass/FPGA返回`-EOPNOTSUPP`，原wrapper保留trylock/bypass旧契约。
- **尚未实现：** A2b统一detach/accounting、terminal ownership、reset失败quarantine，以及由recovery owner实际调用locked helper。
- **实施阻断：** 在完整A2b行为补丁接入前，仍不得把timeout/abort路径直接接入原`rknpu_soft_reset()` wrapper。


## 24. GEM finalizer与device remove顺序：quarantine释放边界（新增阻断项）

本轮继续追踪固定upstream `src/rknpu_gem.c`，确认job最后一次 `rknpu_gem_object_put()` 并不是简单释放一个独立内存对象。

### 24.1 GEM finalizer实际依赖仍存活的RKNPU设备

固定源码中：
- `rknpu_gem_free_object()` 从 `obj->dev->dev_private` 取回 `rknpu_device`，调用 `rknpu_power_get()`，随后执行 `rknpu_gem_object_destroy()`，最后 `rknpu_power_put_delay()`。
- `rknpu_gem_object_destroy()` 再次通过 `rknpu_device` 获取/切换IOMMU domain；成功后才释放buffer/pages、GEM资源并执行 `rknpu_iommu_domain_put()`。
- 因此，job release worker不能在 `rknpu_device`、DRM private data或IOMMU domain已拆除后才释放job持有的最后一个GEM引用。

### 24.2 当前remove顺序存在明确风险窗口

固定 `rknpu_remove()` 的顺序包括：
1. 检查各core active slot与todo list（当前只是WARN）；
2. `rknpu_iommu_free_domains()`；
3. `rknpu_drm_remove()`；
4. 后续才完成其余设备资源拆除。

若A2b quarantine/job引用仍存活，之后才触发job release worker中的GEM put，就可能让GEM finalizer访问已经释放的IOMMU domain或失效的 `dev_private`。单纯保留job kref并不能解决remove生命周期。

### 24.3 A2b必须明确的remove协议

在进入 `rknpu_iommu_free_domains()` 和 `rknpu_drm_remove()` 前，必须保证：
- 新submit已被阻止，现存dispatch/IRQ/work均已drain；
- active slot与todo queue已处理，不能只WARN后继续拆除；
- 所有可安全终结的job，其publication/submitter/dispatch/IRQ/cleanup引用已归还；
- job release worker已完成所有job-owned GEM/fence final put；
- 不存在仍可能在remove后运行、并访问 `rknpu_dev`、DRM private data或IOMMU domain的release worker。

reset/IOMMU恢复失败的QUARANTINED job不能简单地在remove时无条件释放：必须先由remove路径证明设备DMA已停止、IOMMU映射不再被硬件使用，并且GEM finalizer仍能在IOMMU domain有效期间安全完成。若无法证明这些条件，安全策略是阻止正常remove完成/保留资源，而不是释放仍可能被DMA访问的GEM。

### 24.4 实施影响

- A2b的job kref release worker必须纳入per-device outstanding-job计数/等待协议，或提供等价的可证明drain机制。
- remove在IOMMU domain teardown前等待release worker完成；不能在domain free之后才flush。
- quarantine不能只是一枚永久kref而不定义remove时如何安全解除；必须给出“硬件停止证明→解除quarantine→GEM finalizer完成→IOMMU/DRM teardown”的顺序。
- 需要继续检查DRM unregister/open-file与platform remove的调用约束，不能假定remove天然等待所有用户submitter结束。

### 24.5 状态

- **已确认（源码静态）：** GEM finalizer通过DRM `dev_private`访问 `rknpu_device`，并使用电源及IOMMU domain接口。
- **已确认（源码静态）：** remove在IOMMU domain释放前未显式等待job release worker；当前active/queue检查只是WARN。
- **尚未确认：** 当前DRM remove/unregister对open file、GEM handle和in-flight ioctl的完整同步语义。
- **实施阻断：** A2b完整行为补丁必须包含per-device job drain与remove顺序修正；在此之前不能宣称kref/release_work生命周期闭合。


## 25. DRM open-file lifetime跨越platform remove（固定6.1.194内核源码已确认）

本轮对照目标NB内核固定提交 `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb` 的DRM core实现，进一步确认：第24节的“remove前等待job release worker”还不足以覆盖完整GEM生命周期。DRM文件和GEM handle可以跨越platform remove存活。

### 25.1 已确认的DRM core语义

目标内核 `drivers/gpu/drm/drm_drv.c`：
- `drm_dev_unregister()` 将device标记为unregistered、注销client/modeset/minor；它不等待所有已经打开的DRM file关闭，也不等待这些file持有的GEM handle全部释放。
- `drm_dev_put()` 只是减少 `drm_device` 的kref；最终 `drm_dev_release()` 要等该kref归零才运行。
- `drm_minor_acquire()` 在打开路径取得 `drm_device` 引用；现有file在close时经 `drm_release()` → `drm_file_free()` → `drm_gem_release()` 释放其GEM handles，最后 `drm_minor_release()` 才归还device引用。
- 因此，platform remove调用 `drm_dev_unregister()` 和 `drm_dev_put()` 后，已有open file仍可能稍后触发GEM object finalizer。

目标RKNPU固定源码：
- `rknpu_drm_remove()` 调用 `drm_dev_unregister()`，随后 `drm_dev_put()`。
- `rknpu_device` 由 `devm_kzalloc()` 分配，platform remove返回后其内存随devres释放。
- `rknpu_gem_free_object()` 从 `obj->dev->dev_private` 取 `rknpu_device`，再访问电源管理及IOMMU domain；GEM destroy还会通过该device执行domain get/switch和put。

因此，现有open file在platform remove之后关闭时，GEM finalizer可能访问已释放的devm `rknpu_device` 或已拆除的IOMMU/power资源。这不是job kref能单独解决的问题。

### 25.2 drm_dev_unplug也不是自动修复

目标内核的 `drm_dev_unplug()` 会先标记unplugged并通过SRCU等待已进入 `drm_dev_enter()/exit()` 的临界区，再执行unregister；但DRM core文档要求驱动自行在访问硬件资源的entry points中使用这对API。

固定RKNPU DRM ioctl/fops路径当前没有建立覆盖所有设备资源访问的统一enter/exit协议。因此不能仅把 `drm_dev_unregister()` 替换成 `drm_dev_unplug()`，就声称已阻止在途ioctl或延迟GEM finalizer访问失效资源。

### 25.3 A2b必须扩展为device lifetime方案

在任何job kref/release_work行为补丁合并前，必须先确定并实现以下所有权边界：

1. **Device object lifetime：** `rknpu_device` 不能继续完全依赖platform devm寿命；至少需要由DRM device、open-file/GEM objects及异步job持有的明确device lifetime reference，确保其内存晚于所有引用者。
2. **Hardware-resource lifetime：** 单独区分“device结构体仍存活”和“硬件/时钟/电源/IOMMU仍可访问”。platform remove必须先阻止新入口、等待在途硬件访问及job/IRQ/work drain；不能让晚到的GEM finalizer调用已经拆除的power/IOMMU接口。
3. **Late GEM finalizer：** 必须选择可证明的策略：
   - remove前等待所有GEM object refs归零（可能被用户长期持有的fd无限期阻塞）；或
   - 将GEM backing store/IOMMU cleanup改造成可在device unplug后安全完成的orphan finalizer，并在硬件停止后先完成所有依赖硬件的拆卸；或
   - 保留独立的device-resource object，直到最后一个GEM object释放后再执行最终IOMMU/domain/resource teardown。
   不能假设unregister会自动关闭用户fd。
4. **Entry-point serialization：** 对所有可访问硬件/电源/IOMMU的DRM ioctl和相关路径建立统一的unplug gate/inflight drain。单独保护submit不足以覆盖MEM_SYNC、ACTION、GEM create/destroy及其他入口。
5. **Remove顺序：** 先阻止新用户入口并同步在途操作，再处理active jobs/IRQ/dispatch/work；DRM file/GEM object的延迟释放和device lifetime必须有独立闭环；最后才允许释放IOMMU domain、power/clock和devm资源。

### 25.4 对A2b范围的调整

- A2b job terminal/object lifetime仍然必须实现，但其release worker只能把job自身引用归零；它不能越权决定DRM GEM object及整个device已可销毁。
- GEM final put可能触发RKNPU GEM finalizer；job release worker执行该put时，必须持有一个仍有效的device/resource lifetime guarantee。
- 在device lifetime策略确定前，不应把“per-device job count归零”当作DRM/GEM teardown安全的充分条件。
- 需要先制作独立的DRM/device teardown设计和静态检查，再决定A2b行为补丁是否可在单个提交中安全闭合；若不能，必须明确拆分为前置device-lifetime补丁与后续job-lifetime补丁，不能伪装成一个小改动。

### 25.5 状态

- **已确认（目标6.1.194内核源码）：** `drm_dev_unregister()` 不等待既有open file/GEM handles释放；现有file在close时执行 `drm_gem_release()`。
- **已确认（固定RKNPU源码）：** `rknpu_device` 是devm分配；GEM finalizer通过DRM `dev_private`访问该对象及其IOMMU/power资源。
- **已确认（组合推论）：** 既有DRM file/GEM handle可跨platform remove存活，晚到GEM finalizer存在访问已释放device/resource的风险。
- **尚未实现：** device object kref、hardware-resource orphaning/延迟teardown、全DRM entry-point unplug/inflight gate。
- **实施阻断：** 先解决device lifetime，再启用job kref与release_work；不能只加remove等待计数。


## 26. IOMMU domain teardown与晚到GEM finalizer的直接冲突

继续检查目标固定RKNPU `src/rknpu_iommu.c`，确认第25节风险不只是抽象的device pointer问题：

- `rknpu_gem_object_destroy()` 对每个GEM对象调用 `rknpu_iommu_domain_get_and_switch(rknpu_dev, obj->iommu_domain_id)`，成功后才释放该对象的DMA buffer/pages，最后 `rknpu_iommu_domain_put()`。
- `rknpu_iommu_free_domains()` 自己先切换到domain 0，再遍历并detach/free domain 1..N，随后释放其临时domain ref。
- `rknpu_iommu_domain_get_and_switch()` 依赖仍有效的 `rknpu_dev->domain_lock`、`iommu_domains[]`、`iommu_domain_id`、设备IOMMU attach状态；目标domain若已被remove释放，晚到的GEM finalizer不能安全完成原版destroy流程。
- `rknpu_iommu_domain_refcount` 仅保护当前domain切换/使用窗口，不是每个GEM对象持有的长期domain lifetime reference；因此它不能阻止remove释放一个仍被GEM对象记录为 `iommu_domain_id` 的domain。
- `rknpu_iommu_free_domains()` 若切换domain 0失败只记录错误并return；原版remove随后仍会继续 `iommu_group_put()` 和DRM remove，存在teardown继续推进但domain cleanup未完成的路径。

由此确认：不能简单地在remove时“先drain job worker，再free domains”。用户态仍持有的GEM object本身也需要domain及设备资源支持其最终销毁。

### 26.1 A2b之前必须确定的资源策略

对于DRM GEM配置，设备解绑时至少要满足以下其中一种完整策略：

- **延迟整个RKNPU资源对象销毁：** 将设备状态与资源从devm寿命中分离，保留IOMMU domains、domain lock、必要的DMA设备上下文及GEM finalizer所需资源，直到最后一个GEM object释放。
- **明确的orphan GEM teardown：** 在硬件停止、用户入口关闭后，为每个存活GEM object建立不再依赖已释放RKNPU domain/clock的安全销毁路径；必须证明DMA映射解除和CPU映射撤销顺序，不得直接跳过domain切换或unmap。
- **拒绝/延迟remove：** 若平台总线/驱动卸载契约允许，等待所有GEM object与open file释放后再拆除domain和设备资源；需评估长期fd导致remove永久阻塞的代价。

仅增加 `iommu_domain_refcount`、job kref或DRM device kref都不足以替代上述资源策略。

### 26.2 当前结论

- **已确认（固定RKNPU源码）：** GEM object destroy要求切换到对象所属IOMMU domain；remove会释放非零domain。
- **已确认（固定RKNPU源码）：** 当前domain refcount不是per-GEM长期引用。
- **已确认（目标内核+驱动组合）：** DRM GEM object可以随已有open file存活到platform remove之后，形成晚到finalizer与domain teardown冲突。
- **实施阻断：** A2b job lifetime patch暂不进入编码；先完成device/GEM/IOMMU orphan lifetime方案，并把它纳入CI源码审计。避免在错误的remove模型上实现一套表面闭合的job kref。

## 27. A2b范围控制：只修正常运行时必经路径（优先级高于第24–26节的扩展建议）

用户已明确要求：**只修改正常 NPU 运行时必经路径上已确认的缺陷，采用最小修改；不得为了通用、完美的卸载语义扩大工程。** 本节是本计划当前有效的范围约束；若前文第24–26节与本节冲突，以本节为准。

### 27.1 A2b必须解决的运行时问题

A2b只围绕实际 submit → queue → dispatch → IRQ/PC continuation → wait/cleanup → reset/recovery 运行链：

1. job terminal ownership 唯一化：正常完成与 timeout/abort 只能有一方完成终结及资源回收。
2. job内存生命周期闭合：建立submitter、queue/slot publication、dispatch及必要cleanup-work引用；IRQ由publication ref + synchronize_irq屏障覆盖，timeout通过freeze后重新锁内读取slot避免裸指针引用；每个实际引用均有明确取得、转移和归还点。
3. 同步/异步分流：同步 job 由 submitter/waiter 完成收尾；NONBLOCK job 才交给受引用保护的 cleanup worker。timeout queue drain 不得把同步 waiter 的 job 交给异步 worker释放。
4. queue/active slot detach 与 task accounting 在同一 irq_lock 临界区完成，每个 job/core 只扣减一次。
5. IOMMU job ref one-shot：只允许唯一 terminal owner 取得并执行一次 put；reset未证明DMA停止时不得释放相关硬件资源。
6. reset/recovery锁契约正确：recovery持有 reset_lock 时调用 locked reset主体，不能再调用会 trylock 同一 mutex 的 wrapper；reset或IOMMU attach失败必须明确进入恢复失败状态，不得假报成功。
7. 保留现有单核 IRQ、queue、completion、workqueue、GEM/fence、reset-control及IOMMU detach/attach基本机制；只在上述必经路径的交接点作必要修改。

### 27.2 明确不属于A2b的工作

以下项目不作为A2b前置条件，也不加入本轮实现或CI行为要求：

- 为任意长期持有的 DRM fd/GEM handle 提供跨 platform remove 的延迟销毁保证；
- 将 devm `rknpu_device` 改造成通用 device-kref/orphan-resource 架构；
- orphan GEM、延迟整个设备资源销毁、全 DRM ioctl unplug/inflight gate；
- 为非正常卸载顺序、设备热拔除或任意 open-file 生命周期重写 DRM/GEM/IOMMU teardown；
- 为了覆盖上述场景而增加全局 DRM 生命周期框架或大规模重构。

第25–26节记录的是固定内核与驱动组合下的**异常/非目标卸载风险边界**，保留作为已知限制，不继续向下设计，也不据此阻止正常运行时 A2b 修复。

### 27.3 remove路径的最小边界

只检查并修复正常驱动停止流程中必需的部分：阻止新的 NPU job 提交，等待已经开始的 dispatch/IRQ/cleanup/release 工作完成，再按现有驱动契约执行资源拆除。`rknpu_remove()`当前在最前面就销毁`power_off_wq`，但job最终GEM put会经`rknpu_gem_free_object()`调用`rknpu_power_put_delay()`并可能向该workqueue提交延迟关机任务；因此必须先完成job-owned GEM final put并等待job计数归零，再`cancel_delayed_work_sync()`/销毁`power_off_wq`，随后才能释放IOMMU domains和其他硬件资源。不得仅因第25–26节描述的长期 fd 跨 remove 风险，就引入 device kref、orphan GEM 或全 DRM entry-point gate。

如果源码显示某项 remove 改动并非正常 NPU 推理、超时恢复或既有驱动正常停止流程所必需，则不纳入 A2b。对用户长期持有 fd 后强制卸载的情形，只记录为已知限制，不在本轮解决。

### 27.4 实施顺序与停止条件

1. 先对照固定 upstream 与 CI A2a 合成后的实际源码，逐函数列出最小改动点。
2. 先证明每个运行时 job 指针发布点及其最后访问点；不引入没有对应实际访问者的引用。
3. 将 terminal claim、queue/slot detach、task accounting、IOMMU one-shot ownership 收敛到现有锁与现有流程。
4. 同步 waiter 与 NONBLOCK cleanup 分开处理；保留原 wait/IRQ/PC continuation语义。
5. 只提取 locked reset helper并修正错误传播，不改变 reset-control 顺序或引入第二套恢复框架。
6. 形成一个完整的 A2b 行为补丁；CI静态检查只覆盖这些实际运行时不变量，并执行目标 NB 6.1.194真实配置 build 与 strict modpost。

若某个设想只能通过引入通用 DRM/device lifetime 架构才能实现，先判断它是否真是正常 NPU 运行时路径的必要条件；若不是，明确排除，不扩大A2b。不得以“理论上更完整”为理由继续加码。

**当前状态：** 范围已收缩并冻结；A2b行为补丁尚未实现。第24–26节不再构成A2b实施阻断项。

## 28. 引用计数进一步收敛：不为每个执行上下文机械增加引用

对固定 upstream、A2a合成脚本和A3a freeze原语再次逐条核对后，引用设计继续收敛。第3.2节和第11节中“每个IRQ/timeout都单独取引用”以及专用 `release_work` 的建议不再作为默认实现要求；优先使用现有 publication ownership 与 recovery barrier，只有证明无法覆盖时才增加额外引用。

### 28.1 最小引用候选

- **submitter ref：** alloc时取得，覆盖同步wait/copyback/last_task访问；NONBLOCK submit在schedule返回、ABI copyback及最后一次job访问后put。
- **queue/active publication ref：** schedule在queue发布前取得；queue→active slot在同一个 `irq_lock` 临界区转移，不额外get/put。terminal detach后由原owner释放，或转交给异步cleanup worker。
- **dispatch-local ref：** `rknpu_job_next()` 锁内从queue取job时取得；锁外 `rknpu_job_commit()` 返回后put。原因是IRQ可能在commit函数返回前完成并detach active slot；现有 `dispatch_inflight` 只用于recovery drain，不保护job内存。
- **cleanup-work ref：** 只有NONBLOCK终结路径需要；在成功安排cleanup work前取得，worker结束时put。也可在确认唯一terminal owner后将publication ref直接转移给worker，但必须保证handoff期间引用不断档。

### 28.2 不单独增加IRQ-local ref的条件

RK3566当前只有一个active slot和一个已登记NPU IRQ。active slot持有publication ref。recovery路径先发布FREEZING，再等待dispatch/schedule inflight并执行 `synchronize_irq()`，之后才允许detach slot。因此：
- IRQ handler从active slot读取job后，publication ref持续有效至handler完成；
- 正常IRQ完成由handler自身取得terminal ownership，并在handler退出前完成publication ref释放或cleanup handoff；
- timeout/recovery不能在handler仍运行时摘除slot，因为必须先经过 `synchronize_irq()`。

在以上协议保持不变时，单独IRQ-local kref是重复保护，不纳入最小方案。若实际实现存在绕过recovery barrier的slot detach路径，再针对该路径补引用，而不是预先给所有IRQ增加引用。

### 28.3 不单独增加timeout-local ref的条件

timeout-clean首次检查active slot时，只在 `irq_lock` 内读取指针并比较timestamp/timeout，不把job指针带到锁外解引用。若初检超时，再执行recovery_begin；freeze完成并同步IRQ后，重新在锁内读取和验证当前active slot及其timestamp。只有此时才detach并接管publication ref。

这样即使初检job在freeze前正常完成，也不会使用已释放的裸指针；freeze后检查的是仍由slot/queue publication ref保护的当前job。若实现必须跨锁保存并解引用初检job，才需要timeout-local ref。

### 28.4 最后一次put的执行上下文

必须增加专用`release_work`，原因是异步job在IRQ上下文完成时会调用`rknpu_job_next()`，后者可在当前hard IRQ链路中启动下一个job并持有dispatch-local ref。若旧异步job的cleanup worker先归还publication/work refs，dispatch-local ref可能成为最后一个引用；不能在hard IRQ中直接释放GEM/fence或执行可能睡眠的析构。因此：
- kref release callback只排入job内嵌`release_work`，不直接GEM put/fence put/kfree；
- release worker在可睡眠上下文执行原有GEM put、fence put和kfree；
- 不增加第二个GEM get，不改变原有GEM引用数量；
- remove必须等待已接纳job及release_work排空后，才销毁`power_off_wq`和IOMMU资源。

这不是通用生命周期框架，而是现有IRQ→job_next→dispatch引用交接的必要延迟析构出口。

### 28.5 本节状态

- **已核对（源码/脚本）：** A3a recovery_begin等待dispatch与schedule inflight并synchronize唯一NPU IRQ；A2a schedule已在queue发布前后进行READY检查。
- **已确认（设计必要性）：** dispatch-local ref不可由dispatch_inflight替代。
- **设计收敛（待实现验证）：** IRQ-local和timeout-local引用可由publication ref + recovery barrier / 锁内重新读取替代。
- **设计收敛（待实现验证）：** release_work是必需的最小延迟析构出口；其唯一职责是让hard IRQ中的最后一次kref_put转为可睡眠GEM/fence finalizer。
- **停止条件：** 不得为了形式上“每个线程一个ref”增加重复引用；每一个额外引用必须对应一个无法由现有publication ownership或barrier覆盖的真实裸指针生命周期。

## 29. 固定源码核对后的最小函数修改清单

本节把 A2b 收敛到固定 upstream 函数和 A2a 实际转换后的真实入口，不增加新的子系统。

| 函数 | 必要修改 | 明确保留 |
|---|---|---|
| `rknpu_job_alloc/free` | 每个job初始化kref、LIVE状态及release_work；初始submitter ref；保留A2a尾随私有args及单次GEM get；free改为最终put入口 | 不增加第二个GEM get；release_work只延迟最终析构 |
| `rknpu_job_schedule` | A2a现有schedule_inflight/READY/IOMMU二次检查保留；在queue发布前取得publication ref；只有实际入队才持有该ref | 保留core0队列与现有schedule_done |
| `rknpu_job_next` | 在irq_lock内queue→slot转移publication ownership，并取得dispatch-local ref；commit返回后put | 保留现有dispatch_inflight与原寄存器提交 |
| `rknpu_irq_handler` | 继续由active-slot publication ref保护handler读取的job；invalid status不再设置irq_entry；有效status才进入job_done；终结路径负责publication ref释放/异步handoff | 不增加重复IRQ-local ref；保留共享IRQ status检查和清中断流程 |
| `rknpu_job_done` | PC段次递增、LIVE检查、最后段terminal claim、slot detach和task_num扣减放入同一irq_lock临界区；只有最后段claim成功才释放IOMMU ref、signal/wake或安排cleanup | 中间PC段仍调用原subcore commit；保留原task分段和fence语义 |
| `rknpu_job_abort` | timeout路径走A3a recovery_begin → locked reset → detach/terminal resolution → finish；非timeout且确认是提交前错误时走最小锁内claim/detach；所有路径都不得无条件domain_put/free | 非timeout提交失败不为“完美恢复”额外执行硬件reset |
| `rknpu_job_timeout_clean` | 首次active检查仅在锁内读取；超时后freeze并同步IRQ；freeze后重读active；成功reset后detach active及core0 queue；每个queue job扣task_num；同步job写错误并wake，NONBLOCK才handoff cleanup_work | 不增加timer/thread；保持它只由NONBLOCK submit调用 |
| `rknpu_job_wait` | wait condition增加明确terminal状态；abort唤醒后先处理job->ret；submitter ref覆盖last_task/GEM访问；commit失败摘queue时统一扣task_num | 保留wait_event_timeout和ioctl ABI |
| `rknpu_job_cleanup_work` | 保留schedule_done等待；由唯一terminal owner安排；worker只释放异步job持有的publication/work引用，不与同步waiter竞争free | 保留现有workqueue |
| `rknpu_submit` | 所有早退/成功/失败出口恰好put submitter ref；同步路径由submitter收尾；NONBLOCK返回前完成args copyback并put submitter ref | 保留A2a私有args及字段级copyback |
| `rknpu_soft_reset` | 已由0008提供持锁`rknpu_soft_reset_locked()`；recovery路径待A2b接入；IOMMU detach/attach错误传播；bypass/FPGA不能被recovery误认为reset成功 |不能在recovery中伪装成功 | reset control顺序、delay、IOMMU detach/attach机制不变 |

### 29.1 已由源码确认的关键细节

- `rknpu_iommu_domain_get_and_switch()` 每个成功调用增加一次 `iommu_domain_refcount`；`rknpu_iommu_domain_put()` 仅执行一次atomic decrement。因此A2b的one-shot claim必须和job的publication/terminal状态同步，不能让abort与IRQ各减一次。
- `task_num` 同时统计排队与active任务；queue→slot转移不改变计数。job从queue或active slot真正摘除时才扣减一次。
- 原 `rknpu_job_timeout_clean()` 对drain出来的queued job只unlink，没有扣 `task_num`；原 `rknpu_job_wait()` 的last_task为空分支也只unlink，没有扣计数。这两处必须复用同一detach/accounting规则。
- 原 `rknpu_job_cleanup()` 只是调用 `rknpu_job_free()`；它没有独立的queue/IOMMU/terminal语义。因此A2b必须先完成terminal detach与资源所有权交接，再允许cleanup worker put引用。
- A2a cleanup worker已等待 `schedule_done`；此屏障继续保留，但不替代submitter/publication/work引用。
- `rknpu_job_subcore_commit()` 对非PC任务在提交路径返回 `-EINVAL`；该提交错误与真实运行中的timeout/reset必须区分，不能把每个普通提交失败都升级成硬件reset。

### 29.2 仍需在编码前做的最后一次核对

- 在A2a合成后的 `rknpu_job.c` 中确认所有 `rknpu_job_free()`、`rknpu_job_cleanup()`、`schedule_work(cleanup_work)` 和 `iommu_domain_put()` 调用点，确保没有未列出的出口。
- 确认RK3566配置下 `num_irqs=1)、core_mask仅core0，且正常路径不依赖其他core slot；不因保留的通用数组而扩展多核实现。
- 确认submit ioctl在remove期间的既有停止契约；若没有正常运行路径问题，不据此引入全DRM unplug gate。
- 完成以上核对后直接制作单一完整行为补丁，不再增加新的审计章节或泛化生命周期设计。

**当前状态：** 函数修改边界已收敛到表中范围；行为代码尚未修改，未执行实机测试。

## 30. 最终调用出口盘点：必须由A2b统一收口的现有路径

本节基于固定 upstream `a8792fe6b633f90cf2c6808267cac327537ab4cf` 的完整函数体及A2a转换脚本逐项核对。A2a合成路径 = upstream + 0001–0006 + `apply-a2a-job-header.py` + `apply-a2a-schedule.py`；不能把原始upstream submit/schedule分支误当成当前合成源码。

### 30.1 原始释放与cleanup调用点

固定upstream `rknpu_job_free()`调用点共7处（含函数定义）：
- `rknpu_job_cleanup()`内部一次；
- `rknpu_submit()`中FENCE_IN失败、FENCE等待失败、FENCE_OUT分配失败、FENCE配置不可用四个早退出口；
- `rknpu_submit()`同步成功路径经 `rknpu_job_cleanup()`间接释放；
- `rknpu_job_abort()`经 `rknpu_job_cleanup()`间接释放。

A2a转换后还增加两个 `!queued` 直接free出口（同步/异步各一处），并将已入队的schedule错误路径交给abort。所有这些出口都必须改成明确的submitter/publication引用归还；不能保留绕过kref的直接free。

`cleanup_work`原始调度点有三类：
1. `rknpu_job_done()`：最后一个core完成且job为ASYNC时调度；
2. `rknpu_job_timeout_clean()`：active超时job；
3. `rknpu_job_timeout_clean()`：drain出来的queued jobs。

A2a的cleanup worker先等待 `schedule_done` 再调用 `rknpu_job_cleanup()`。A2b必须让每个调度点先赢得唯一terminal claim，并持有/转移恰好一个work/publication引用。同步job绝不能从timeout queue drain路径安排cleanup_work。

### 30.2 IOMMU put出口与唯一owner

固定upstream只有两个job运行期 `rknpu_iommu_domain_put()`出口：
- `rknpu_job_done()`最后一个core完成时；
- `rknpu_job_abort()`入口无条件put。

A2a schedule在成功IOMMU get、二次READY检查并实际入队后设置 `iommu_ref_held=true`。因此A2b只允许terminal owner在irq_lock保护下把该布尔ownership从held切为released，再在锁外执行唯一put。正常IRQ完成与timeout/abort竞争时，失败的一方不得put。schedule失败且未入队的临时get仍由schedule本身立即put，不应设置job-held标记。

### 30.3 新确认的IRQ invalid-status悬空slot缺陷

原 `rknpu_irq_handler()`在读取并校验 `RKNPU_INT_STATUS` 之前就设置 `job->irq_entry[core_index]=true`。若 `rknpu_fuzz_status(status)` 不匹配 `job->int_mask[core_index]`，handler清中断后直接返回，但不清该标记，也不完成job。

原 `rknpu_job_abort()`只有在 `job == subcore_data->job && !job->irq_entry[i]` 时才清slot及扣减task_num。因此invalid-status分支会令abort跳过slot detach；之后abort仍cleanup/free job，留下active slot悬空指针。是否曾在用户历史故障中触发尚无证据，但这是固定代码可直接证明的生命周期缺陷，属于正常IRQ/timeout竞争路径，必须修复。

最小修复：把 `irq_entry` 的“handler正在处理该job”语义限制在status有效之后，或更直接地删除其对terminal detach的决定权，统一由irq_lock下的terminal state/claim判断。不能仅在invalid-status出口把flag清零后继续保留旧abort的无锁所有权判断；timeout可能与handler并发。recovery_begin发布FREEZING并synchronize_irq后，timeout/abort再统一claim和detach。

### 30.4 timeout-clean的两类job必须分流

A2a转换后 `rknpu_job_timeout_clean()`仍沿用upstream行为：超时active job后，清空slot及所有queue node，再把active job交给cleanup_work；随后drain该core todo_list，并把每个queued job都交给cleanup_work。该函数只由NONBLOCK submit调用，但queue中可能包含其他submitter提交的同步job。

A2b在freeze + IRQ同步 + reset成功后，必须：
- active job：terminal claim成功后，按job的ASYNC属性决定异步cleanup handoff还是同步waiter错误唤醒；
- drain queued jobs：每个job在irq_lock下从core0队列摘除并扣减task_num；同步job写入错误并唤醒其submitter，异步job才安排cleanup_work；
- active job和已进入todo_list的queued job都可能持有IOMMU job ref：`rknpu_job_schedule()`先成功执行`rknpu_iommu_domain_get_and_switch()`，随后才设置`iommu_ref_held=true`并入队。因此timeout drain对每个被摘除的active/queued job都必须由唯一terminal owner在锁内one-shot claim该标记，并在锁外执行一次domain put；只有尚未成功入队的临时get由schedule自身put；
- 每个job从queue/slot detach只能发生一次。

### 30.5 submitter引用出口表

A2b的 `rknpu_submit()`必须用统一出口或等价结构保证：
- alloc失败：无job引用；
- fence-in/out失败、fence wait中断/失败：只归还初始submitter ref；
- schedule未入队（IOMMU get失败、recovery冻结）：copyback需要的输出字段后归还submitter ref；
- schedule已入队、NONBLOCK成功：完成copyback及最后一次submitter侧job访问后归还submitter ref；publication ref留给运行完成/timeout terminal owner；
- schedule已入队、NONBLOCK失败：abort/recovery负责terminal及publication ownership；submitter在返回前归还自己的ref；
- 同步成功/失败：wait/copyback/last_task访问及terminal协商结束后，由submitter归还最后的submitter ref；
- 同步wait被recovery唤醒：submitter只消费错误并归还自身ref，不得再调用旧abort重复清理。

### 30.6 本轮边界与下一步

- **已确认源码缺陷：** invalid IRQ status先设置irq_entry，导致abort跳过slot detach并可能free后留悬空slot。
- **已确认源码缺陷：** timeout-clean把queue中的同步job也安排cleanup_work。
- **已确认源码缺陷：** abort与IRQ completion分别无条件/独立执行IOMMU put，缺少唯一terminal owner。
- **已确认源码缺陷：** timeout-clean和wait的commit-failed queue unlink未一致扣减task_num。
- **待行为补丁证明：** 所有submitter/publication/dispatch/work引用的取得、转移、put出口完整闭合。
- **未做：** 驱动行为修改、实机操作。

到此停止增加生命周期专题。下一步进入A2b单一行为补丁的函数级实现；只在实现中发现新的必经路径缺陷时才更新设计。

## 31. 修正第28节：dispatch-local ref可能在IRQ上下文成为最后引用

再次沿固定源码调用图核对后，必须修正第28.4节“dispatch-local ref不能成为最后引用”的暂定结论：

- `rknpu_job_done()`在IRQ handler中完成一个job后会调用 `rknpu_job_next()`；
- `rknpu_job_next()`会在当前IRQ上下文直接调用 `rknpu_job_commit()`，即可能在hard-IRQ上下文dispatch下一个已排队job；
- 对已经由异步submit返回、submitter ref已归还的NONBLOCK job，若新job的IRQ完成发生在dispatch-local ref仍持有期间，cleanup worker可能先完成并归还work/publication ref；
- 此时dispatch-local ref可能成为最后一个引用，而它是在IRQ调用栈中归还。job finalizer包含 `rknpu_gem_object_put()` 和 `dma_fence_put()`；GEM最终释放会进入需要切换IOMMU domain及power管理的可睡眠路径，不能在hard IRQ执行。

因此，**延迟最终释放确实是正常单核运行时所需的最小机制**，但不需要建立通用释放框架：

1. job结构只增加一个内嵌 `release_work`。
2. kref release callback只负责判断执行上下文：若处于中断/原子上下文，安排该job自己的release_work；若处于可睡眠上下文，可直接执行现有GEM/fence/free析构。
3. release worker执行现有 `rknpu_job_free()` 中的GEM put、fence put和最终kfree；不增加第二个GEM引用。
4. job只有在kref归零时才进入release callback，release_work因此只会安排一次。
5. 正常remove等待活动job及其cleanup/release工作排空后，再按原顺序拆IOMMU domain；不扩展为跨open-file的通用DRM生命周期管理。

这不是为了理论完美而增加的机制，而是因为现有 `rknpu_job_next()` 的真实调用图允许最后一次put发生在hard IRQ。若实现时能通过更小的所有权转移证明该出口不再可能发生，也可去掉release_work；在此之前不能假定最终put总在进程上下文。

**修正状态：** 第28.4节关于“无需release_work”的设计结论被本节覆盖；第29节job alloc/free及job_next落点需要包含此最小延迟析构。其他范围控制不变。

## 32. 更正第30.3节：invalid-status的早期标记缺陷已由0004修复

重新对照当前CI实际应用顺序后，确认第30.3节把一个**已修复的历史缺陷**误列为A2b待修项，需要更正：

- `patches/rknpu/0004-fix-shared-irq-validation-before-job-entry.patch` 已将 `INT_STATUS` 读取、零状态 `IRQ_NONE`、expected-mask校验移到 `job->irq_entry[core_index] = true` 之前。
- 非零但不匹配的status在锁内采集诊断后，解锁、清中断并返回；不会设置 `irq_entry`。
- 当前workflow明确先应用0004，再应用0005及A2a变换，因此A2a合成源码已经包含这项修复。
- 所以“invalid IRQ status导致abort因irq_entry而跳过slot detach”不是当前A2b新增待修项；不得重复实现或把它列入A2b验收缺陷。

仍需保留的A2b问题是：有效IRQ与timeout/recovery的终结竞争必须由统一terminal claim处理；不能继续依赖 `irq_entry` 作为job释放/slot detach的所有权判断。0004解决的是共享IRQ有效性与入口标记顺序，不解决完整job生命周期。

**更正后状态：** 第30.3节关于该问题“必须由A2b修复”的结论作废；0004已验证应用成功（当前CI run #124的patch apply及A2a前置检查已通过）。

## 33. Run #126 实际A2a合成源码快照审计

本节基于GitHub Actions Run #126（commit `18a170b0da691f9f40793c54a83ff701050ef0c3`）artifact中的 `a2a-synthesized-runtime-source.txt`，不是基于upstream猜测。快照由0001–0006和A2a转换脚本生成，artifact内同时包含目标内核构建日志、真实config、Module.symvers和 `rknpu.ko`。本节为静态源码审计，不代表A2b已实现。

### 33.1 快照身份与构建证据

- `job.c` SHA256：`80f7e04408b95d78aa3e8fbe5f21d2d080062a339c6571af5b54625d2bf4183b`
- `reset.c` SHA256：`84b10886b63d4c43a58ef5ae339b132d00f8cdbc2be50b45a34bc8864c5cf39b`
- `drv.c` SHA256：`77b2b1d3f62fbb5e7d73aa3e9563576921792a4ec569cb2a75d3a0679da703ab`
- `gem.c` SHA256：`df6665c4ce9da4b16380107fe6ba8ceef65e28cf2131c63233c7ba064c2c9545`
- Run #126成功生成 `rknpu.ko`，并完成NB 6.1.194真实配置内核构建及strict modpost。该结果验证当前基线可构建，不验证运行时生命周期正确性。



A2a快照上传步骤拆分后的复验：GitHub Actions Run #130（ID `49749100894`，源码/构建提交 `d29400d1bfdd3a0f3614bb17dd9c24655b51f66a`）已于2026-12-16成功完成。真实NB配置内核release精确匹配`6.1.194-legacy-rockchip64`；RKNPU模块strict modpost成功，artifact ID `16977837258`（`rknpu-nb-6.1.194-real-config-modpost`）。`rknpu.ko` vermagic为`6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`，SHA256 `43ef2d914dd2ce961c8dba7b49627cb7509de1d5d75f61c1fd7deaf76478cf92`。该结果验证A2a合成源码在目标NB配置下可构建及strict modpost，不验证任何运行时行为，也不包含A2b补丁。

### 33.2 job对象引用与释放出口的实际状态

快照确认：
- `struct rknpu_job`没有`kref`、terminal state、publication/dispatch/work ref或release_work；只有`cleanup_work`和`schedule_done`。
- `rknpu_job_alloc()`为job及私有args一次分配，保留原有task GEM get；初始化schedule completion、计数和cleanup_work，但没有初始化对象引用计数。
- `rknpu_job_free()`直接执行task GEM put、fence put和kfree；`rknpu_job_cleanup_work()`等待schedule_done后直接调用cleanup/free。
- `rknpu_job_next()`在irq_lock内queue→active slot并增加dispatch_inflight；锁外commit，结束后减少dispatch_inflight，但没有job dispatch ref。
- 因此之前定义的submitter/publication/dispatch/cleanup/release引用仍是待实现设计，不是现有代码能力。

### 33.3 实际终结与计数路径

- `rknpu_job_done()`在PC段计数未到最后时，锁外直接继续提交下一段；最后一段先在irq_lock下清active slot并扣task_num，随后在锁外递减interrupt_count。最后一个core才执行IOMMU put、设置DONE/ret、signal fence、异步cleanup handoff和waiter wake。terminal state与slot detach目前不是一个原子动作。
- `rknpu_job_abort()`入口无条件IOMMU put，随后按`!irq_entry`条件清slot/扣task_num，最后直接cleanup/free。它与IRQ完成没有统一terminal claim。
- `rknpu_job_timeout_clean()`先在irq_lock外读取active slot和job时间戳；调用soft reset后才锁内摘除active/queue；active job和每个queued job都直接安排cleanup_work，没有区分同步/异步submitter，也没有统一扣减queued task_num。
- `rknpu_job_wait()`在`last_task == NULL`分支会从todo_list unlink job，但没有扣减task_num；普通wait超时返回后由同步submitter进入abort。 需要精确区分queued-only与active timeout：当`last_task == NULL`时，`rknpu_job_wait()`从todo_list摘除job后返回`-EINVAL`，并不会返回`-ETIMEDOUT`；因此该路径不会按当前`rknpu_job_abort()`的timeout条件触发soft reset。实际缺陷是queue unlink未扣减`task_num`，而随后abort仍会无条件`iommu_domain_put()`并直接free。A2b应让该queue摘除与terminal claim、task_num扣减及IOMMU held标记one-shot claim在同一个irq_lock协议中完成，再由submitter在锁外释放相应资源；不触发硬件reset。不能以`last_task`是否非NULL或`rknpu_job_wait()`返回值单独判定job是否active：wait超时时`last_task == NULL`分支会返回`-EINVAL`，即使job已从queue移入active slot但PC commit尚未发布last_task也是如此。只有在`irq_lock`下确认job仍queued，才能执行queued-only轻量摘除；若确认active，则必须等待该job的dispatch结果，成功启动后走active recovery，普通commit错误则轻量终结。若job正从queue转入active，位置判定和detach必须由同一irq_lock协议串行化，并由dispatch_inflight/synchronize_irq屏障保护提交过程。
- `rknpu_submit()`的多个早退和完成出口直接调用`rknpu_job_free/cleanup/abort`，尚无submitter ref与publication ref分离。

### 33.4 IRQ与recovery实际状态

- IRQ handler在irq_lock下读取status；零status返回IRQ_NONE；recovery state非READY时清中断并返回；有效status才设置`irq_entry`并进入job_done。0004的invalid-status早期标记问题确实已在快照中修复。
- `rknpu_recovery_begin()`获取reset_lock，发布FREEZING及soft_reseting，等待dispatch_inflight和schedule_inflight归零，再synchronize_irq并转RESETTING。FREEZING期间IRQ不完成job，由recovery owner在reset成功后统一处理其active/queued终结。
- `rknpu_soft_reset()`仍使用mutex_trylock；当recovery_begin已持有reset_lock时调用它会返回0但不执行reset。reset assert/deassert失败分支自行unlock，也不适合直接作为locked主体复用；IOMMU attach错误被忽略。
- 所以A2b仍需拆出不获取/释放reset_lock的locked reset主体，由recovery owner调用，并将attach失败传播给recovery结果。 另一个必须同时修正的状态机问题：当前`rknpu_recovery_begin()`只接受READY，而`rknpu_recovery_finish(false)`会留下REQUIRED；若下一次begin仍拒绝REQUIRED，则reset失败后没有可重入的recovery owner来安全重试。A2b应允许READY和REQUIRED进入FREEZING（其他并发状态仍拒绝），保持`soft_reseting=true`直到某次reset及detach成功后finish(true)。普通`rknpu_soft_reset()`即使单独成功，也不能擅自把REQUIRED发布为READY，因为它没有完成job quarantine的终结与资源交接。

### 33.5 正常remove与GEM final put的真实顺序

快照中的`rknpu_remove()`最先cancel并销毁`power_off_wq`，之后才检查活动job/queue并释放IOMMU domains；DRM remove更靠后。job最终释放task GEM时，`rknpu_gem_free_object()`会调用`rknpu_power_get()`及`rknpu_power_put_delay()`，后者可能向`power_off_wq`排入延迟关机工作。因此job-owned GEM final put必须先于销毁该workqueue，并且必须先于IOMMU domain teardown。A2b的正常remove收敛点应等待job对象finalizer及其release_work排空，再cancel/destroy power_off_wq，随后按原设备资源顺序继续拆除；不据此扩展为通用DRM open-file跨remove支持。

### 33.6 A2b实现顺序（以快照为准）

1. 先加入job terminal state与kref/release_work基础，确保同步submitter、已发布job、dispatch和cleanup worker各自有明确引用；所有final GEM/fence释放只能在可睡眠上下文执行。
2. 将queue/slot detach、task_num扣减、terminal claim和`iommu_ref_held` one-shot夺取集中到irq_lock保护的单核helper；domain put、fence signal、waiter wake及work handoff在锁外执行。
3. 将IRQ PC continuation授权与terminal判定纳入同一串行化契约；recovery freeze不能在已授权continuation仍执行时释放其job引用。
4. 将timeout recovery成功后的active/queued job逐个终结；同步job只设置错误并wake submitter，ASYNC job才转交cleanup_work。reset失败则保留硬件可能仍引用的publication/IOMMU资源，不执行可能UAF的free。
5. 统一submit早退、schedule未入队、同步wait/abort和NONBLOCK copyback后的submitter put。
6. 使用0008已提取的locked reset主体，由A2b唯一recovery owner调用；正常remove在停止新提交后等待job finalizer排空，再拆power workqueue与IOMMU资源。

**范围保持不变：** 只修RK3566正常单核submit/dispatch/IRQ/wait/recovery/cleanup/remove必经路径；不引入通用DRM open-file延迟销毁、全ioctl gate或多核架构重写。

### 33.7 首次dispatch失败与PC continuation的终结边界

进一步按upstream完整函数体核对后，需把两类提交路径分开：

- `rknpu_job_subcore_commit()`先切换PC slave mode，再检查`RKNPU_JOB_PC`；非PC任务会设置`job->ret = -EINVAL`并返回。首次dispatch由`rknpu_job_schedule()`在`rknpu_job_next()`返回后读取`job->ret`，因此该错误会回到submitter。此时job已经从todo_list移到active slot并持有IOMMU引用，但不是硬件运行超时。A2b应通过普通terminal claim、active slot detach、task_num扣减及one-shot IOMMU put收尾；不触发soft reset。
- 正常PC continuation发生在IRQ handler调用`rknpu_job_done()`后，由同一个IRQ上下文再次调用`rknpu_job_subcore_commit()`。recovery_begin先发布FREEZING，再执行`synchronize_irq()`；因此当前IRQ中的continuation会在该屏障返回前完成。active-slot publication reference必须持续覆盖整个IRQ handler，不能在FREEZING刚发布时提前释放。
- continuation提交函数返回值目前未被`rknpu_job_done()`检查，但目标RK3566正常PC路径在首段提交成功后继续使用同一任务对象和PC参数。A2b不应把此处扩展成通用提交引擎重写；只需保证若该必经调用返回错误，不能丢失job的terminal/error通知。该错误分支是否可达仍需通过目标接口约束确认。

### 33.8 wait观察到last_task为空时的queue→dispatch竞态

仅凭`last_task == NULL`不能证明job仍在todo_list。RK3566单核下，另一个job的IRQ完成路径会在IRQ上下文调用`rknpu_job_next()`；它可以在同步wait超时附近把该job从queue移入active slot，然后在锁外执行`rknpu_job_subcore_commit_pc()`。该函数在PC寄存器准备过程中才写入`job->last_task`，当前wait在锁外读取该指针。

因此存在以下真实竞态：
1. waiter的`wait_event_timeout()`到期后，在锁外读取`last_task == NULL`；
2. job此时可能仍在todo_list，也可能已由`rknpu_job_next()`移入active slot并正在锁外执行PC commit；
3. NULL分支扫描queue时若找到job，会unlink但不扣`task_num`；若没找到则仍返回`-EINVAL`，submitter进入普通abort；旧abort等待固定100ms后可能清active slot并free job，但该job可能已经启动硬件，而ret不是`-ETIMEDOUT`，故不会执行reset。

A2b必须把“是否仍queued / 是否已active / commit是否仍inflight”作为一个同步决策：
- 在`irq_lock`下检查queue node与active slot，不能用`last_task == NULL`代替位置判断。
- 若仍queued，在同一临界区terminal-claim、unlink并扣task_num；锁外one-shot put IOMMU并结束，不reset。
- 若已active且dispatch仍inflight，不能先清slot或释放publication；等待该job的dispatch提交路径退出，再重新检查提交结果和硬件启动状态。
- 若确认commit已成功启动硬件，即使wait最初读到NULL，也必须走active timeout recovery；若commit以普通错误返回且硬件未启动，则走轻量终结。
- job从queue移入active slot时，在同一`irq_lock`临界区发布per-job `DISPATCHING`状态，并取得dispatch-local kref；wait超时后若发现active+DISPATCHING，等待该job专属dispatch completion（commit在锁外执行，不能在irq_lock内等待），随后重新在锁内判定。`rknpu_job_subcore_commit_pc()`应在真正启动PC前准备并发布task指针/中断掩码，启动后由`rknpu_job_next()`在锁内发布`DISPATCHED`或`DISPATCH_FAILED`，完成dispatch completion并唤醒waiter。若commit成功且任务仍未完成，已超时wait进入active recovery；若commit返回普通错误且确认未启动硬件，则轻量终结。不能仅把last_task赋值挪到启动寄存器前就声称解决竞态；必须有明确的per-job dispatch状态和完成通知。dispatch-local kref覆盖commit锁外执行，active publication ref覆盖可能并发的IRQ handler。

这不是一般性的queued timeout reset问题，而是wait观察与queue→active dispatch之间的窄竞态；不要把所有queued timeout都升级为硬件reset。

### 33.9 remove计数的最小初始化与准入要求

upstream probe已初始化`irq_lock`、`reset_lock`、`domain_lock`及各core的todo_list/job_done_wq，但没有job对象计数或remove waitqueue。若A2b采用device级job计数，必须在probe与任何DRM/misc入口注册前初始化计数和waitqueue。

准入与计数需在同一个`irq_lock`协议下闭合：job分配完成后、获得submitter初始引用前，检查device是否已进入removing；允许时增加job计数。remove在同一锁下发布removing，之后不允许新job被计入；此前已计入的job必须通过最终release callback递减并唤醒remove waiter。这样计数覆盖同步submitter、队列/active publication、cleanup及延迟release_work的整个job对象生命期，而不是只统计正在硬件执行的job。

此计数不能单独解决“已经进入ioctl但尚未执行job alloc”的通用DRM open-file并发remove问题；该问题不在本次范围内，不能声称此计数提供完整open-file生命周期保证。remove入口仍须先按DRM/misc现有注册契约停止新入口，再发布removing并排空已计数job。

### 33.12 A2a timeout-clean存在单位错误及错误计时起点

实际A2a合成的`rknpu_job_timeout_clean()`使用`ktime_us_delta(ktime_get(), job->timestamp) < job->args->timeout`。但`rknpu_job_wait()`把同一ABI timeout传给`msecs_to_jiffies(args->timeout)`，并在硬件提交时间比较中使用`args->timeout * 1000`。因此timeout字段单位是毫秒，而timeout_clean左侧是微秒、右侧却直接使用毫秒数，导致NONBLOCK提交触发的active-job检查可能提前约1000倍触发复位（例如timeout=1000时按约1ms而不是1000ms比较）。

此外，`job->timestamp`在job alloc时设置，包含排队等待时间；wait对硬件运行超时使用的是`hw_commit_time`。timeout-clean应使用同一硬件提交计时起点，并按毫秒→微秒一致比较，且必须在irq_lock下安全读取对应时间戳/状态。

A2b必须修正为`ktime_us_delta(now, job->hw_commit_time) < (int64_t)timeout_ms * 1000`一类一致单位比较；同时先确认slot仍指向该job且已成功dispatch，不能把尚未启动的dispatching job按硬件运行超时处理。该修正只改变NONBLOCK提交前的超时判定，不改ABI timeout单位。

### 33.15 已开始的最小代码实现：REQUIRED recovery retry gate

已将`patches/rknpu/0005-add-recovery-freeze-primitives.patch`中的`rknpu_recovery_begin()`状态准入改为允许`READY`和`REQUIRED`进入`FREEZING`；`FREEZING`与`RESETTING`仍拒绝并发owner。这样reset失败后设备保持quarantine，但后续可由新owner重试，而不会永久卡在无法再次begin的状态。该改动不把普通soft_reset成功直接视为READY，也没有接入现有abort/timeout-clean路径。

实现提交：`ce459ef637f3f7cfcad7c226a2e87990022590ce`；CI断言提交：`a7f23322675291783f4c54e03b139bc4c264dfbd`。对应NB 6.1.194 workflow Run #132（ID `49753866698`）正在排队，Run #131（ID `49753799696`）正在执行。该项目前仅是recovery基础设施的安全准入修正，尚不能宣称A2b terminal ownership已实现。

### 33.14 abort/timeout-clean不能把soft_reset的“未执行”当作成功

A2a合成的`rknpu_job_abort()`和`rknpu_job_timeout_clean()`都直接调用`rknpu_soft_reset()`，随后不检查硬件是否真的完成reset就继续摘除job并释放/安排释放对象。固定wrapper存在两个返回0但没有执行reset的分支：`bypass_soft_reset`为true时直接返回0；`mutex_trylock(reset_lock)`失败时也直接返回0。若另一个recovery owner正在持有reset_lock，或reset被配置为bypass，调用者仍可能把硬件当作已停止，继续清slot、释放IOMMU ref和GEM对象，造成硬件仍访问已释放任务内存。

A2b所有需要停止active硬件的路径必须统一使用`recovery_begin()`取得唯一owner，再调用持锁的`rknpu_soft_reset_locked()`；只有reset assert/deassert和IOMMU detach/attach都成功后，才允许active job terminal detach及资源释放。bypass模式在recovery路径必须作为明确失败（不能返回伪成功），reset失败则保留active publication/IOMMU/GEM资源并进入REQUIRED，可由下一次recovery owner重试。queued-only job不需要reset，应独立轻量终结。

### 33.13 AUTO core mask在timeout-clean前尚未归一化

目标头文件明确`RKNPU_CORE_AUTO_MASK == 0x00`。A2a `rknpu_submit()`在NONBLOCK分支先调用`rknpu_job_timeout_clean(rknpu_dev, job->args->core_mask)`，之后才进入`rknpu_job_schedule()`把AUTO改为`RKNPU_CORE0_MASK`。timeout-clean循环通过`if (!(core_mask & rknpu_core_mask(i))) continue;`过滤core；AUTO=0会跳过所有core，因此AUTO模式的NONBLOCK提交完全不执行旧active job检查。

RK3566目标路径应在timeout-clean前先把AUTO规范化为CORE0（并同步use_core_num/run_count/interrupt_count），或把归一化集中到公共helper供timeout-clean和schedule共同调用；不能只在schedule内部转换。避免对其他core mask路径做不必要改写。

### 33.11 remove入口的实际DRM/misc边界

固定upstream `rknpu_remove()`把`rknpu_drm_remove()`和`misc_deregister()`放在大量硬件资源释放之后；而`rknpu_drm_remove()`内部调用的是`drm_dev_unregister()`，不是`drm_dev_unplug()`。因此原顺序既没有在拆资源前停止新的DRM/misc入口，也不能把普通unregister误认为等待已进入的ioctl callback完成。

A2b的最小正常remove顺序应先停止新的RKNPU submit入口，再发布device removing状态并排空已经计入的submit/job工作；job_count只覆盖已进入job准入点的对象，不自动覆盖尚未进入准入点的ioctl callback。若目标DRM core采用`drm_dev_unplug()`，其同步屏障只覆盖显式使用`drm_dev_enter()/exit()`的临界区；固定`drm_ioctl_kernel()`的unplug检查本身不是覆盖整个driver callback的锁。因此不能声称DRM unplug本身排空所有已进入或即将进入的submit callback。

本项目不扩展为通用DRM open-file跨platform-remove生命周期支持。A2b必须明确正常remove的受支持前提：不允许在仍有旧DRM/misc file descriptor继续发起ioctl的情况下强制解绑设备；如果需要支持该场景，就超出当前最小terminal-ownership修复范围，必须另立设备对象/入口生命周期设计。常规无活跃ioctl的remove路径仍需在资源释放前注销入口、发布removing、排空已接纳job及release_work，再销毁power_off_wq和IOMMU domains。

### 33.10 FENCE_OUT错误终结必须signal fence

已核实目标模块的 `Kbuild` 明确加入 `-DCONFIG_ROCKCHIP_RKNPU_FENCE`，因此fence代码不是未启用的可选分支，而是当前NB 6.1.194候选模块的实际编译路径。

固定源码 `rknpu_fence_alloc()` 为job创建初始引用；`rknpu_fence_get_fd()` 通过`sync_file_create()`把fence引用交给用户fd。正常 `rknpu_job_done()` 会signal fence，但以下失败出口没有signal：
- FENCE_OUT创建完成后，schedule因recovery非READY/IOMMU切换失败而未入队，A2a submit的`!queued`分支直接free job；
- 首次dispatch提交失败后进入abort；
- active job timeout/recovery abort；
- timeout-clean drain出的异步job。

job释放自己的fence引用并不会替sync_file持有者signal fence；用户态持有的sync_file可能永久等待。A2b唯一terminal owner必须对错误终结执行`dma_fence_set_error(fence, negative_errno)`后`dma_fence_signal(fence)`，正常完成继续只signal成功；signal只能发生一次，且必须在irq_lock外执行。尚未发布/入队的schedule失败也要经过同一个one-shot fence terminal helper，而不能直接free。

目标候选Kbuild的fence宏定义是已验证事实；以上失败出口缺少signal由固定源码静态确认。尚未进行运行时sync_file错误传播测试。 此外，`rknpu_fence_get_fd()`在`fd_install()`时已把新fd安装进调用进程；若随后schedule/dispatch失败，submit ioctl返回负值，DRM/misc ioctl wrapper不会copyback输出字段，用户态拿不到该fd，但内核也没有关闭它，形成fd泄漏。必须按目标DRM ioctl实际copyback语义处理：固定NB 6.1.194的`drm_ioctl()`在驱动callback返回后无条件执行`copy_to_user()`，即使callback返回负错误码。因此A2a `rknpu_job_schedule()`已将private args copyback给DRM kdata时，错误返回并不意味着用户态拿不到FENCE_OUT fd；此前“错误返回必然不copyback、因此fd必然泄漏”的判断不成立，不能照此增加`close_fd()`。A2b应避免先`fd_install()`再尝试按数字fd回收（同进程其他线程可能关闭并复用该fd）。最小稳妥做法是把当前`rknpu_fence_get_fd()`拆为prepare/publish：prepare阶段创建sync_file、调用`get_unused_fd_flags()`保留fd槽位，并把`struct file *`与保留fd存入job；job最终submit结果确定后，成功才`fd_install()`并把fd写入ABI输出，失败则`put_unused_fd()`并`fput()`未安装的file，输出设为-1。必须检查prepare阶段的负返回值，不能忽略失败后继续当作有效FENCE_OUT。仍存在DRM core最终`copy_to_user()`自身失败时fd已安装但用户态收不到fd的窗口；驱动callback没有copyback后回调，本项目不为此引入通用DRM ioctl重构，应明确保留为边界限制。

## 34. Run #144：locked reset primitive 目标配置构建验证

GitHub Actions Run #144（ID `49768925525`，head `efcbc1e37b4ab2048e65c246037e9c4332f5fc7d`）已于2026-12-16成功完成。全部步骤均成功，包括：

- 固定upstream RKNPU候选版本及0001–0005、0008补丁应用检查；
- A2a private args/schedule转换、生命周期敏感路径清点及合成源码导出；
- NB 6.1.194固定内核源码检出、MHI/NSS兼容补丁应用、Panther X2真实配置内核构建；
- 可复用内核构建树验证；
- RKNPU模块编译、strict modpost及vermagic检查；
- 构建证据artifact上传。

构建环境验证的内核release为 `6.1.194-legacy-rockchip64`。artifact `rknpu-nb-6.1.194-real-config-modpost` ID `16987707536`，SHA256 `d74c5235f229b2ce60861b76b0a26a1db78acd937b71837a6a9a6009a45ac840`。A2a源码快照artifact ID `16984674090`，SHA256 `9f9ccf37012c4afcba2809ef790144770b372bed4f21e61cdb41ca4d5afeeea3`。

**缓存状态：** 本次cache restore成功，但检出内核源码及完整内核构建步骤也实际执行成功（不是cache-hit跳过分支）；因此这是首次成功完成并具备保存缓存条件的构建。post-job cache保存步骤成功。尚未有后续同key运行证明cache-hit，故“缓存已保存”可确认，“缓存已命中”仍待验证。

**结论边界：** 0008的目标API兼容性、补丁应用及模块构建已验证；没有运行时reset验证。A2b terminal ownership、timeout/IRQ竞争、错误fence终结、remove排空仍未实现，不能把本次构建通过等同于驱动行为修复。

### 34.1 Run #145：内核缓存命中及完整A2a源文件留档

为验证缓存复用并便于直接制作A2b补丁，CI增加了独立artifact `rknpu-a2a-exact-driver-sources`，保存A2a变换后的 `rknpu_job.c`、`rknpu_reset.c`、`rknpu_drv.c`、`rknpu_gem.c`、`rknpu_fence.c`及相关头文件。

Run #145（ID `49779021547`，commit `20dec14e53c9d3480e0ae57f2da9de1eee8835e4`）已成功完成：
- kernel cache restore成功；
- 内核源码检出、MHI/NSS补丁应用、完整内核编译均明确为 `skipped`；
- 缓存构建树验证成功；
- RKNPU模块strict modpost与vermagic检查成功；
- 两个source/build evidence artifacts均上传成功；
- post-job cache步骤成功。

完整源文件artifact ID `16988107827`，SHA256 `864efbd5811ea8f8ab25ee7a7993fff023a6eeb434d21509c5c61acee8a33cda`。模块构建artifact ID `16987613850`，SHA256 `1847859a00860822d2848e5b8d180692ecd2cd676f8fda3a628fab24419119bd`。

**缓存结论：** Run #144首次成功构建并保存缓存；Run #145已实证命中同一缓存键，跳过完整内核构建，只编译RKNPU模块。后续A2b迭代可复用该构建树，大幅缩短反馈周期。



## 35. A2b 0009–0012 冻结与最终构建记录

日期：2026-12-17  
目标：Panther X2 / RK3566 / 单 NPU core / 单 IRQ / 单 queue / 单 active slot

### 最终候选与CI结果

A2b最小terminal ownership候选由patch 0009、0010、0011、0012组成，现冻结，不再追加非必要补丁：

- 最终分支：`work/rknpu-a2b-combined-ci-20261217`
- 最终候选提交：`ac5f6e77aafd00ed32fea6b1c6cb483e7c7affe5`
- GitHub Actions Run ID：`49952757747`（成功）
- 构建证据artifact ID：`17070891296`
- 最终精确驱动源码artifact ID：`17070111744`
- 模块：`rknpu.ko`
- 模块SHA256：`f9cd9f51dc2fb9cb91d10bbadd6fed82c0dbf893a346607114408bcc95ea8079`
- vermagic：`6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`
- modinfo version：`0.9.8`；srcversion：`012A7FE2A38D711509A7968`

CI已完成A2b补丁应用、静态生命周期断言、精确源码导出及RKNPU模块编译；strict modpost通过，没有未解析符号警告/错误。构建日志确认复用了NB 6.1.194内核构建缓存，完整内核构建跳过，仅编译RKNPU模块。

### 最终源码复核

对CI导出的最终源码和模块进行了第二轮定点复核，覆盖同步waiter与recovery唤醒、DONE发布/等待、probe_ready发布及DRM ioctl准入、IRQ临时job引用、统一detach/accounting/IOMMU one-shot、abort与timeout终结权、queued-only timeout、recovery失败quarantine及异步cleanup引用关系。未发现足以支持追加补丁的新增确定性缺陷。

当前实际构建模块走DRM GEM路径；misc/DMA_HEAP路径不作为本次实机验收范围。RK3566目标仍按单core、单IRQ、单queue、单active slot验证，不引入多核/多IRQ测试设计。

### 验证边界

**已验证：**
- 候选补丁在CI固定NB 6.1.194构建环境中成功应用并编译。
- strict modpost及模块vermagic检查通过。
- 最终源码二次定点复核未发现新增确定性阻塞项。

**未验证：**
- Panther X2实机加载及运行；
- 单次/连续推理、同步等待与异步fence运行时行为；
- 任务完成后的软复位状态恢复及再次提交；
- active timeout、queued-only timeout的真实运行行为；
- IOMMU引用释放、异常恢复及quarantine运行时行为。

本次没有在Panther X2上安装/加载候选模块、卸载现有模块、刷写TF/eMMC、修改系统配置或执行推理。CI通过不等于实机运行正确。

### 集中实机验证计划（仅计划，未执行）

执行前先核对当前运行内核release、架构、设备树及现有RKNPU模块来源；确认候选模块vermagic完全匹配。获授权后才备份现有模块与相关配置，准备可实际执行的回滚路径，再替换/加载候选模块。

按低风险顺序一次性验收：
1. **环境匹配与模块识别**：记录内核release、模块路径/版本/hash、NPU设备节点及驱动日志。任一版本不匹配或出现probe错误即停止，不继续推理。
2. **首次单次推理**：使用已知可运行的最小模型/既有测试入口，记录返回值、耗时、IRQ及内核日志；失败即停止。
3. **紧接着第二次推理**：不重启、不重新加载模块，连续执行相同任务，重点确认第一次任务完成后状态已恢复、第二次可正常完成。这是关键验收项。
4. **同步任务与异步fence**：分别验证同步提交返回及异步FENCE_OUT可正常等待；错误路径必须能收到错误终结，不得永久等待。
5. **正常完成后的恢复与再次提交**：任务完成后观察reset/recovery状态及IOMMU状态，再提交同一任务，确认没有残留冻结状态。
6. **timeout分支**：先只验证可控的queued-only timeout，不应触发硬件reset；active timeout仅在有可控、可恢复的测试条件时安排，不人为制造不可控硬件hang。
7. **recovery失败/quarantine**：只有存在安全、可控的故障注入和恢复手段时才验证；否则明确记录为未验证，不在常用设备上强行制造故障。

每一步保存dmesg、驱动状态、测试返回值及必要的计数/日志。出现oops、hung task、IOMMU异常、设备状态无法恢复、重复IRQ/超时或数据完整性风险，立即停止后续步骤并按回滚方案恢复。任何模块替换、加载、卸载、reset、推理或设备配置操作均须另获用户明确授权；本清单本身不构成执行授权。
