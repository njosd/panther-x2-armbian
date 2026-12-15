# Panther X2 RKNPU A2b/A4 Job Lifetime 与 Cleanup Ownership 设计

- 日期：2026-12-15
- 固定源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标：NB `6.1.194-legacy-rockchip64`，RK3566，`num_irqs=1`、`core_mask=0x1`
- 基线分支：`work/rknpu-a3a-recovery-primitives-20261215`
- 本文性质：源码审计后的实现设计；**不是补丁，也不是运行时验证结果**
- 设备边界：不在 Panther X2 加载/替换模块，不触发推理、timeout、reset、重启或服务变更。

## 1. 本轮固定源码复核得到的直接事实

已重新读取固定 upstream commit 的 `src/rknpu_job.c`、`src/include/rknpu_job.h`：

1. `rknpu_job_alloc()` 仅为 NONBLOCK job 分配尾随 args 副本并初始化 `cleanup_work`；同步 job 的 `job->args` 指向 submit 调用方结构。
2. `rknpu_job_done()` 最后一个 core 完成时，先释放 IOMMU domain ref、设置 DONE、signal fence；ASYNC job 会 `schedule_work(cleanup_work)`，同步 job 则唤醒 waiter。
3. `rknpu_job_cleanup_work()` 直接调用 `rknpu_job_cleanup()`，后者直接 `rknpu_job_free()`，没有等待 submit waiter 或其他 job 指针使用者。
4. `rknpu_job_timeout_clean()` 不仅处理当前 core 的 active slot：reset 后还会遍历该 core 的 todo_list，并对取出的每个 job 无条件 `schedule_work(&job->cleanup_work)`。它没有按 `RKNPU_JOB_ASYNC` 区分同步/异步 job。
5. 因此同步 job 可能仍在 `rknpu_job_wait()` 或 submit 错误处理路径中访问 `job` 时，被 timeout-clean 安排的 cleanup work 直接释放。这是源码可达的生命周期冲突，不依赖多核配置。
6. `rknpu_job_wait()` 在返回前仍读取 `job->last_task`、`job->args`、`job->flags`、`job->int_status` 等；同步 submit 随后还会读取 `job->ret` 并调用 cleanup/abort。因此“已从 queue/slot detach”并不等于“submitter 不再访问 job”。
7. `schedule_done` 只建立 schedule 函数完成前的屏障，不能替代同步 waiter 的生命周期保护，也不能阻止 timeout-clean 在 waiter 退出前释放 job。

## 2. 必须分开的两个所有权层次

后续补丁不得把以下两个概念混成一个状态：

### 2.1 Terminal/resource ownership

决定谁有权完成以下一次性操作：

- 将 job 从 QUEUED/ACTIVE 转为 COMPLETED/ABORTING；
- 解除 queue/slot/accounting；
- 释放该 job 持有的 IOMMU domain ref；
- 在硬件停止无法证明时将 job/device 放入 quarantine；
- 决定何时允许释放 GEM object、fence 等任务资源。

此层由 `irq_lock` 下的 job lifecycle 状态及 per-core accounting/ownership 协议控制。只有唯一 terminal owner 可以执行资源终结。

### 2.2 Object memory lifetime

决定 job 结构体何时可以真正 `kfree()`。

即使 job 已经 ABORTING/COMPLETED 并从所有 queue/slot detach，也仍可能被以下执行者引用：

- 同步 submitter / waiter；
- 正在执行的 IRQ handler；
- `rknpu_job_next()` 取出 job 后、尚未完成 commit 的 dispatch 路径；
- NONBLOCK cleanup work；
- timeout-clean / recovery 流程本身。

因此必须采用独立的引用/生命周期屏障。**terminal claim 不等于对象可以 free；queue/slot detach 也不等于对象可以 free。**

## 3. 推荐的对象引用模型

建议在 `struct rknpu_job` 增加 `kref`（或等价的受审查引用计数），并明确每一种可跨越 `irq_lock` 临界区的引用来源。

| 引用来源 | 取得时机 | 释放时机 | 保护目的 |
|---|---|---|---|
| Submitter owner | job allocation 成功时取得初始引用 | 同步 submit 完成 copyback、wait/abort 后；或 NONBLOCK 提交完成 ownership handoff 后 | 保证 ioctl 调用线程访问 job 时对象存在 |
| 每个 queue node | job 链入某 core todo_list 时 | node 被 dequeue 或统一 detach 时 | 保证链表节点所嵌入的 job 在链表发布期间存在 |
| 每个 active slot | job 被放入 `subcore_data->job` 时；queue 引用可在同一锁内转移 | completion/abort 清除对应 slot 时 | 保证 slot 发布期间 job 存在 |
| IRQ local ref | IRQ handler 在 `irq_lock` 下读取 slot 指针时，成功 `kref_get_unless_zero()` 后 | handler 不再访问 job 的所有路径退出前 | 覆盖 handler 解锁后校验 status、job_done/continuation 的访问窗口 |
| Dispatch local ref | `rknpu_job_next()` 在锁内 dequeue/设置 slot 时 | commit 完成且不再访问 job 后 | 覆盖锁外 MMIO commit；dispatch_inflight 仍用于 freeze drain |
| Timeout-clean local ref | timeout-clean 在 `irq_lock` 下读取 active slot / queue job 并准备在锁外处理时取得 | 该 job 的 timeout-clean/recovery 处理不再访问它后 | 防止 detach 后 timeout-clean 自身继续使用已释放对象 |
| Cleanup-work ref | 通过 one-shot cleanup 调度 helper 先取得引用，再成功排入 work；若排队失败则立即 put | cleanup worker 完成后 | 防止 work_struct 所属 job 在 worker 执行前被释放 |
| Quarantine ref | job 进入 QUARANTINED 时取得或转移已有 owner ref | 只有后续有证据证明硬件停止且完成恢复/销毁流程时释放 | reset 失败时保留 job、GEM/fence/IOMMU 等潜在 DMA 资源 |

实现时可以合并同一执行者的等价引用，但不能省略“谁持有、何时释放”的可审计记录。queue→slot 的转移必须在同一 `irq_lock` 临界区内完成，不能出现短暂无引用窗口。

### IRQ handler 的关键协议

1. 在 `irq_lock` 下确认 recovery state 为 READY、读取匹配的 slot job，并取得 IRQ local ref。
2. 解锁后读取/验证硬件 status。
3. 调用 completion 前，在 `irq_lock` 下重新验证 job lifecycle 仍允许该 IRQ completion/continuation。
4. 若已 ABORTING/QUARANTINED，不能更新 job、递减 IOMMU ref、signal fence 或唤醒正常完成路径；只完成硬件 IRQ 清理。
5. 所有 handler 出口都释放 IRQ local ref。
6. abort 在同一锁下发布 ABORTING 并 detach slot 后，之后进入的共享 IRQ handler不能再从 slot 获得该 job；已取得 local ref 的 handler则由引用计数保护对象，由 freeze + `synchronize_irq()` 完成硬件/handler quiescence。

引用计数只保护内存，不证明硬件已停止 DMA；不能用 `kref` 替代 recovery freeze、IRQ quiescence 或 reset。

## 4. 同步与 NONBLOCK 的 cleanup 责任必须分流

### 4.1 同步 job

- allocation 时的 submitter owner 引用一直保留到 ioctl submit 路径结束。
- `rknpu_job_timeout_clean()` 不得对同步 job 调用 `schedule_work(cleanup_work)`。
- 若 timeout-clean/recovery 终结了同步 job：成功完成 detach/recovery 后设置明确的终结结果并唤醒 waiter；由同步 submitter 在返回路径执行一次性任务资源 cleanup，然后释放 submitter 引用。
- 若 waiter 先观察到 COMPLETED，不能再启动 abort/reset；若 recovery 已认领 ABORTING，waiter 只消费结果，不重复释放 IOMMU ref 或执行第二次 cleanup。
- 若 reset 失败：job 转入 QUARANTINED；waiter 可以收到失败并退出，但 quarantine 必须持有独立引用及所有潜在硬件资源，submitter 释放自己的引用不能导致 job free。
- waiter 退出前，任何 cleanup worker 都不得释放同步 job 的参数副本、GEM ref、fence 或 job 内存。

### 4.2 NONBLOCK job

- submitter 在 ioctl 返回前完成 ABI copyback；之后不得再保留调用者 args 指针。
- job 完成/abort 的唯一 terminal owner 决定何时允许 async cleanup。
- 在 `schedule_work()` 前先取得 cleanup-work 引用；worker 只在 terminal owner 已确认资源可安全回收后执行 cleanup，再释放 work 引用。
- `schedule_done` 仍有价值：保证 worker 不会在 schedule 尚在访问 job/尚未完成 copyback 时运行；但它只保护 schedule 阶段，不代替 cleanup-work 引用，也不代替 terminal ownership。
- 若 cleanup work 已经 pending/running，不能再次无条件排队并把同一个引用重复 put；需明确 work 状态/一次性调度 helper。

## 5. timeout-clean 的目标行为

当前 timeout-clean 的“发现过期 active job → soft reset → 清 slot/list → 对 active 和 queued job 一律 schedule cleanup_work”流程不能保留。

重构后应由统一 recovery/terminal-owner 接口执行：

1. 在锁内识别超时触发 job，并原子决定其为 QUEUED、DISPATCHING、ACTIVE、COMPLETED 或已由其他路径终结。
2. QUEUED-only job：在锁内成功 unlink 所有相关 queue node、扣减 accounting 并认领 ABORTING；确认它从未占 active slot 且不在 dispatch 中后，只释放自己的 IOMMU ref。同步 job 唤醒 waiter；异步 job交给 cleanup worker。
3. ACTIVE/DISPATCHING job：不能直接执行旧 cleanup。进入 device-wide recovery：FREEZING、等待 schedule/dispatch drain、`synchronize_irq()`、收集并去重全部 active jobs、detach/accounting、执行可检查结果的 reset/IOMMU restore。
4. reset 成功：统一终结所有受影响 active jobs，逐个释放已 claim 的 IOMMU refs；同步 job唤醒各自 waiter，异步 job安排 cleanup worker。
5. reset 失败：所有可能受影响 active jobs 进入 QUARANTINED；保留 job refs、GEM refs、fence 和 IOMMU refs，设备保持 RECOVERY_REQUIRED。不能只保留触发 timeout 的 job。
6. timeout-clean 处理 peer queue 中的同步 job时，不能代替其 waiter free 对象；必须按同步/异步责任分流。

本节定义目标语义，不表示当前 A3a 已具备这些行为。

## 6. 与 A2b 的依赖关系及实现顺序

A2b 与 A4 不能作为互不相关的两个后置补丁。建议按以下依赖顺序实施：

1. **B1：Job state + ref primitives**  
   增加 lifecycle enum、kref、引用辅助函数及可审查的引用来源；初始化和最终 release 只处理对象内存，不提前释放仍归 terminal owner 管理的资源。
2. **B2：Published pointer ownership**  
   为 queue/slot 建立引用取得/转移/释放协议；IRQ handler 在锁内取得 local ref；job_next/dispatch 路径取得 local ref；统一 detach 返回待释放引用数量，所有 put 放在锁外。
3. **B3：Terminal claim + accounting**  
   completion/abort 唯一认领；统一 queue/slot detach；per-core accounting bit；IOMMU ref one-shot claim。多段 PC continuation 需要 IRQ-local ref 和 lifecycle recheck。
4. **B4：Recovery + quarantine**  
   active abort 接入 freeze、dispatch/schedule drain、IRQ quiescence、device-wide reset、IOMMU restore 检查及失败 quarantine。
5. **B5：Waiter/async cleanup handoff**  
   同步 submitter 保留引用直到 waiter/submit 路径结束；timeout-clean 不再异步 free 同步 job；NONBLOCK cleanup worker 取得独立引用并只处理已安全终结的 job。

每一阶段都要保证中间补丁不会让旧 abort 继续对 active job 执行无条件 free。若阶段性代码尚不能证明安全，应保留资源/关闭该错误路径，而不是调用旧 cleanup 兜底。

## 7. 验收矩阵

至少加入固定源码静态断言及目标配置构建检查：

| 场景 | 必须证明 |
|---|---|
| 同步 job 正常 IRQ 完成 | IRQ terminal claim 唯一；waiter 引用存活到 submit 返回；不触发 async cleanup |
| 同步 job queued timeout | 从全部 queue detach；waiter 被唤醒；timeout-clean 不安排 worker free |
| 同步 job active timeout | device-wide freeze/reset；reset 成功后 waiter 清理；reset 失败进入 quarantine |
| NONBLOCK 正常完成 | cleanup worker 取得独立引用；schedule copyback 前不能释放 |
| NONBLOCK queued/active timeout | 只有 terminal owner 安全终结后才安排 worker |
| IRQ 已取得 job 指针后 abort | IRQ local ref 保证内存存活；lifecycle recheck 阻止 abort 后 completion |
| IRQ 与 waiter 同时终结 | 仅一个 terminal owner；仅一个 IOMMU ref release |
| cleanup work pending 时其他路径结束 | 引用计数不下溢、不重复 cleanup、不提前 free |
| reset 失败 | 所有可能被硬件访问的对象均 quarantine，设备不恢复 READY |
| 多核部分 active / peer queue | 全部 slot/list/accounting 精确配对；受 reset 影响对象完整收集 |

验证只限 patch apply、静态断言、`git diff --check`、NB 6.1.194 目标 kernel/module/strict modpost。不得把这些结果表述为运行时验证。

## 8. 当前结论

- **已确认源码缺陷**：timeout-clean 会对同步和异步 queue jobs 都安排 cleanup_work；cleanup worker 直接 free；同步 waiter 没有引用屏障。
- **已确认边界**：A2a 的 `schedule_done` 仅保护 schedule 阶段，不解决 waiter 生命周期。
- **设计建议**：以 job kref（或等价对象引用协议）保护内存生命周期，并将 terminal/resource ownership 与最终 kfree 分离；同步 job 由 submitter 清理，NONBLOCK job 由取得独立引用的 cleanup worker 清理。
- **尚未实现**：上述引用协议、timeout-clean 分流、terminal ownership、统一 detach、active recovery 和 quarantine。
- **实机状态**：无设备操作；无模块替换或系统配置修改。

在 B1–B5 完成并通过隔离 CI 前，当前分支仍是研究/构建候选，不可部署。

## 6.1 B1 引用来源的逐点源码映射（2026-12-15 追加审计）

固定源码的 struct rknpu_job 没有现成引用计数成员。引用必须按“已发布指针”逐个配对，而不是每个job只持有一个笼统的queue引用。

| 源码位置/行为 | 指针发布或跨锁使用 | 必须的引用动作 | 审计结论 |
|---|---|---|---|
| rknpu_job_alloc() | 分配后由 submit 路径持有 | 初始化 1 个 submitter owner ref | 现有路径隐含持有，但没有显式计数 |
| rknpu_job_schedule() | 同一 job 可分别链入多个 core todo_list | 每个成功链入的 head[i] 取得一个 queue ref | 多核job有多个独立list node，不能只get一次 |
| rknpu_job_next() | irq_lock下从该core list删除node并发布到subcore_data->job | queue ref在同一临界区转移为slot ref；锁外commit另取dispatch-local ref | 同一多核job可在一个core active、另一个core仍queued |
| rknpu_job_done() | 清除一个core slot，之后仍继续访问job并可能调用job_next() | 清slot时转出slot ref；IRQ local ref保证handler/job_done后续访问有效 | slot ref不能承担整个IRQ handler生命周期 |
| rknpu_irq_handler() | 从slot读指针后解锁，再读寄存器、访问job、调用completion | 锁内取得IRQ local ref；每个出口put；completion前重新检查lifecycle | 现有代码无local ref；invalid-status出口也必须释放 |
| rknpu_job_timeout_clean() active分支 | 当前源码无锁读取subcore_data->job，再读timestamp/args并调用reset | 必须先锁内取指针并取得timeout-local ref | 现有读法本身可与completion/abort并发 |
| rknpu_job_timeout_clean() queue drain | 锁内取job并unlink多个core node，解锁后调用schedule_work() | detach时保留timeout-local ref；work成功排队后再独立取得work ref | 当前锁外job访问无引用保护 |
| rknpu_job_cleanup_work() | workqueue持有job指针 | one-shot排队前取得work ref，worker末尾put | 当前worker直接free |
| rknpu_job_abort() / submit返回路径 | submit线程仍在读写job | submitter owner ref保持到所有copyback、wait/abort和错误返回完成 | timeout worker不能替代submitter释放 |

### B1/B2 的实施边界修正

- 只增加kref字段、初始化和put helper，不构成可独立验收的生命周期修复。若queue/slot/IRQ/dispatch/timeout-clean仍未配对引用，UAF风险仍在。
- B1可以先做纯准备性结构补丁（不改变任何free/cleanup行为），但只能标记为编译准备，不得声称提高运行时安全性。
- 第一个真正启用引用计数的行为补丁，必须一次性配齐submitter、每个queue node、slot转移、IRQ local、dispatch local、timeout-clean local及cleanup-work ref。不能把部分引用配对的中间提交视为可运行安全状态。
- queue→slot转移必须在irq_lock内完成。slot detach和queue unlink在锁内决定所有权转移；kref_put放在锁外执行。
- kref release callback只负责最终释放job对象内存并检查资源清理状态。GEM object/fence等资源由terminal owner在可睡眠cleanup上下文释放，不能依赖最后一个引用恰好在hard IRQ上下文触发完整析构。
- IRQ local ref和dispatch local ref独立于slot ref；slot被其他路径detach并put后，当前IRQ/dispatch仍可能继续访问job。
- timeout-clean对active slot必须改为锁内读取+get；queue node必须锁内摘取并保留本地引用。不能在锁外对已读到的裸指针调用kref_get_unless_zero()。

### DMA_HEAP 与 GEM 的边界

固定源码的rknpu_job_alloc()/rknpu_job_free()仅在CONFIG_ROCKCHIP_RKNPU_DRM_GEM分支对task_obj调用rknpu_gem_object_get/put。CONFIG_ROCKCHIP_RKNPU_DMA_HEAP分支在这里没有对应的对象引用获取/释放；PC commit会把task_obj_addr转成rknpu_mem_object *并解引用kv_addr。因此：
- 当前NB GEM配置构建通过不能证明DMA_HEAP task object lifetime安全；
- 在确认DMA_HEAP ioctl、mem object分配/销毁、用户映射及并发提交的完整所有权前，不得把GEM get/put模型套用到DMA_HEAP；
- DMA_HEAP需单独建立task object引用/锁定契约及对应构建配置检查，暂不纳入第一轮GEM目标补丁的安全结论。

## 9. 本轮 B1 源码映射结论

- 已确认：多核job的每个head[i]节点和每个active slot都需要分别计入所有权；queue→slot是锁内引用转移。
- 已确认：job_next锁外commit和IRQ handler锁外status/completion都需要local ref，slot ref不能替代。
- 已确认：timeout-clean当前对active slot的读取在锁外；queue drain虽在锁内摘链，但解锁后仍使用job指针，均需要local ref协议。
- 已确认：kref最后一个put可能来自IRQ路径；最终release不能直接承担GEM/fence资源清理，资源清理与对象内存释放必须分层。
- 已确认：DMA_HEAP路径没有与GEM相同的task object get/put，需独立审计。
- 未做：没有新增驱动代码或CI；没有设备操作。下一步补齐DMA_HEAP对象生命周期调用链，再形成完整B1准备补丁与B2引用配对补丁边界。
### DMA_HEAP 调用链补充核查

- rknpu_mem_object定义仅含kv_addr、dma_buf/attachment、sg_table、owner及session list node，没有kref/refcount。
- DMA_HEAP的rknpu_release()在文件关闭时把session list摘下，然后逐项vunmap、unmap_attachment、detach、dma_buf_put并kfree(entry)。源码中没有显示job与session entry之间的引用/锁定关系。
- rknpu_ioctl()把RKNPU_SUBMIT传给rknpu_submit_ioctl()，而submit的task_obj_addr最终被PC commit当作rknpu_mem_object指针解引用；但submit job分配/释放路径没有对该mem object取得引用。
- 固定commit的递归文件树只有rknpu_mem.h声明rknpu_mem_create_ioctl()/destroy_ioctl()/sync_ioctl()，没有独立rknpu_mem.c实现文件；当前可见源码不足以还原这些函数的创建/销毁与session list同步语义。因此DMA_HEAP生命周期不是“已证实无引用”，而是“固定快照缺少实现定义，无法证明”。
- DMA_HEAP若后续纳入，必须先补齐这些函数的实际实现来源/构建输入，再审查submit与file release、MEM_DESTROY并发时如何阻止entry被释放。仅给rknpu_mem_object增加kref也不够，必须让每个job在解引用kv_addr前持有对应对象引用。
## 10. RK3566 目标范围收敛：单 NPU 核

根据 Panther X2 的目标 SoC RK3566，本适配仅面向 RK3566，不承担 RK3588 等多 NPU core 平台的通用适配责任。后续设计、补丁和验收均以单 NPU core 为前提：

- 固定目标配置：`num_irqs = 1`、`core_mask = 0x1`；只验证 core 0 的 queue、active slot、IRQ 与 reset 生命周期。
- 不再设计或实现多 core job 的跨 core queue/slot 引用计数、多个 active slot 收集去重、部分 core active 的回收策略，也不把多 core 场景列入验收矩阵。
- 单核下 queue→slot 仍然是一个必要的所有权转移：job 从唯一 todo_list 摘除并放入唯一 active slot。它必须在 `irq_lock` 临界区内原子完成，不能因为只有一个核而省略。
- 单核下仍保留必要的短期引用：submitter owner、queue/slot持有的单一发布引用、dispatch-local、IRQ-local、timeout-clean-local、cleanup-work引用。它们分别保护不同执行上下文，不能合并成一个引用。
- terminal ownership、object memory lifetime、IOMMU ref one-shot、reset成功/失败与quarantine仍然适用；这些是并发执行者与硬件状态问题，不是多核专属问题。
- 源码结构仍可能保留 `RKNPU_MAX_CORES` 数组和通用循环；RK3566补丁应通过目标配置约束（`num_irqs=1`、`core_mask=0x1`）确保仅访问core 0，不必为其他SoC设计额外抽象。
- 本文前文提到的“每个core node/slot”“peer queue”“部分多核active”等内容，对RK3566实现不适用；统一按唯一queue node和唯一active slot理解。若未来扩展到其他SoC，另立设计，不纳入本适配。

### RK3566 单核验收范围

只保留：同步正常IRQ完成、同步queued timeout、同步active timeout、NONBLOCK完成/timeout、IRQ已取指针后abort/recovery、IRQ与waiter并发终结、cleanup work pending时其他路径结束、reset失败并quarantine。多核/peer-core测试明确排除。