# Panther X2 RK3566 RKNPU Job Lifetime 与 Cleanup 设计（单核收敛版）

- 日期：2026-12-15
- 唯一目标硬件：Panther X2 / RK3566，单 NPU core
- 固定驱动源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标内核：`6.1.194-legacy-rockchip64`
- 目标配置：`num_irqs=1`、`core_mask=0x1`
- 本文取代此前本文件中的多核引用模型与 B1–B5 过度拆分方案；保留已确认的源码缺陷和 A2a 事实。
- 本文是实现设计，不代表运行时验证；不在 Panther X2 实机加载模块、推理、复位或修改系统。

## 1. RK3566 的硬件边界

项目 C 只保证 RK3566。实现按一个 NPU core、一个 NPU IRQ、一个 todo queue、一个 active slot 设计。不实现多核/peer-core兼容层，不保留 per-core mask、多个 active job 收集去重或跨 core accounting。

PC 分段任务仍可能在同一个 core 上连续提交多个 task；这属于单核任务执行流程，不是多核支持，必须正确处理。

## 2. 固定源码已确认的问题

1. 原始同步 job 的 `job->args` 指向 submit 调用方结构；A2a 已改为同步和 NONBLOCK 都使用 job 私有 args 副本，并显式回写 ABI 输出字段。
2. `rknpu_job_done()` 在完成时释放 IOMMU domain ref、标记完成并唤醒 waiter；NONBLOCK 会安排 cleanup work。
3. `rknpu_job_cleanup_work()` 最终直接清理并释放 job。
4. `rknpu_job_timeout_clean()` 会对 todo queue 中的 job 安排 cleanup work，原实现没有区分同步和 NONBLOCK。
5. 同步 waiter 在返回前仍会读取 job 字段，submit 路径也可能继续执行 abort/cleanup。因此 timeout worker 提前释放同步 job 会造成真实 UAF 风险。
6. A2a 的 `schedule_done` 只保护 schedule 阶段，不保护同步 waiter 的整个生命周期。
7. 原 abort 对 IOMMU ref 无条件 put，且 reset 结果/资源释放顺序不安全；必须由统一终结权协议取代。

## 3. 只保留必要的所有权模型

必须区分“任务资源由谁终结”与“job 内存何时释放”，但不为此建立复杂的通用对象框架。

### 3.1 Job 资源终结权

在现有 `irq_lock` 保护下，为每个 job 保留一个明确生命周期状态和一个 `iommu_ref_held` 标记：

- `ALLOCATED`：已分配，尚未入队。
- `QUEUED`：在唯一 todo queue 中。
- `DISPATCHING`：已从 queue 取出，正在锁外提交硬件。
- `ACTIVE`：占据唯一 active slot，硬件任务执行中（包括单核 PC 分段续交阶段）。
- `COMPLETED`：IRQ 路径已唯一认领正常完成。
- `ABORTING`：timeout/error 路径已唯一认领终结。
- `QUARANTINED`：reset/IOMMU 恢复失败，仍可能被硬件访问，资源不得释放。
- `RETIRED`：任务资源已安全清理。

状态只在必要的临界区内变更。完成和 abort 必须竞争同一个状态转换；只有赢得转换的一方可以清理 slot/accounting、释放 IOMMU ref、唤醒对应完成路径或安排异步清理。

单核只需一个 accounting 标记（或等价状态）：入队时计数一次，完成/abort detach 时仅在仍记账时扣减一次。不得引入 per-core mask。

### 3.2 Job 内存引用

仅保留能对应实际并发持有者的引用，不建立可扩展到多核的引用体系：

| 持有者 | 获取/转移 | 释放 |
|---|---|---|
| submitter owner | job 分配时初始引用 | 同步 submit 完成 wait/copyback/abort 后；NONBLOCK 完成 ioctl handoff 后 |
| queue/active publication | 入队时取得一个引用；queue 转 active slot 时在同一 `irq_lock` 内转移，不重复增加 | 从 queue/slot detach 后释放 |
| IRQ local | IRQ 在锁内取得 active job 指针时增加 | handler 所有访问结束时 |
| dispatch local | dequeue 后锁外 commit 期间持有 | commit 路径结束时 |
| timeout/recovery local | timeout 在锁内取得 job 并准备锁外处理时持有 | recovery 不再访问该 job 时 |
| cleanup work | one-shot 安排 work 前取得 | worker 结束时 |
| quarantine | reset 失败时把现有持有引用转交 quarantine，或明确增加一个持久引用 | 只有后续确认硬件停止并完成清理后 |

queue 到 active slot 的所有权转移必须在同一个 `irq_lock` 临界区完成。任何锁外读取的 job 指针，都必须先在锁内取得相应引用。引用计数只保护内存，不代表硬件已停止 DMA。

若源码证明某类引用可由现有 owner 生命周期覆盖，可以合并，不为表格完整而额外增加 ref。所有 `kref_put()` 应放在不持有 spinlock 的安全位置；最终 release 只释放 job 结构体，不在 hard IRQ 中析构 GEM/fence 等资源。

## 4. 同步与 NONBLOCK 清理规则

### 同步 job

- submitter 引用一直保留到同步 ioctl 路径彻底结束。
- timeout-clean 不得为同步 job 安排会释放 job 的 cleanup work。
- timeout/recovery 若终结同步 job，应设置结果并唤醒 waiter；由 submitter 在返回路径完成一次性资源清理。
- 若 IRQ 已先完成，timeout 不得再 reset、put IOMMU ref 或重复清理。
- 若 reset 失败，job 转入 quarantine；waiter 可以返回错误，但 quarantine 必须独立保留 job 与硬件可能访问的资源。

### NONBLOCK job

- ioctl 返回前完成参数输出回写；不得保存调用方 args 指针。
- 只有资源终结已安全完成后，才允许 cleanup worker 清理任务资源。
- 安排 work 前先取得 work 引用；若 work 已 pending/running 或排队失败，必须避免重复 get/put。
- `schedule_done` 保留为 schedule/copyback 屏障，但不能代替 job 引用或 terminal ownership。

## 5. Timeout 与 Recovery：最小单核流程

### QUEUED timeout

若在 `irq_lock` 下确认 job 仍在唯一 todo queue、没有进入 active slot，且未处于 dispatch：

1. 唯一认领 `ABORTING`。
2. 从 queue unlink，并只扣减一次 accounting。
3. 认领并释放该 job 自己持有的 IOMMU ref。
4. 同步 job 唤醒 waiter；NONBLOCK job 安排受引用保护的 cleanup work。
5. 不因一个尚未运行的 queued job 单独 reset NPU。

### ACTIVE / DISPATCHING timeout

1. 在进程上下文串行化 recovery。
2. 在 `irq_lock` 下将设备从 READY 切到 FREEZING，阻止新 schedule/dequeue。
3. 等待 `schedule_inflight` 与 `dispatch_inflight` 归零。
4. 对已登记的 NPU IRQ 执行 `synchronize_irq()`；IRQ handler 在非 READY 状态不得继续取得/使用 job 指针或续交 task。
5. 在锁内重新确认 completion/abort 竞争结果，并 detach 唯一 active slot、queue/accounting。
6. 执行 reset，检查 reset control 错误；恢复 IOMMU 时检查 attach 返回值。Linux 6.1 `iommu_detach_device()` 返回 void，不存在可检查的 detach 返回值。
7. 只有能证明硬件已停止且 IOMMU 状态恢复后，才释放 job 的 IOMMU ref 和任务资源。
8. 成功后恢复 READY；任何关键步骤失败则保持 RECOVERY_REQUIRED，并 quarantine 相关 job/资源。

IRQ 与 timeout 可能并发。IRQ 取得 job 指针后必须有 local ref；调用 completion/PC continuation 前还要在锁内确认 job 仍允许执行。reset 前的 IRQ drain 不能被 kref 替代，kref 也不能被 IRQ drain 替代。

## 6. 必须排除的复杂设计

- 不做多核 active-job 集合、去重或 peer queue。
- 不做 per-core completion/accounting masks。
- 不做跨核部分完成/部分 active 恢复。
- 不为其他 Rockchip SoC 增加兼容抽象。
- 不引入通用任务图、复杂引用注册表或多层 cleanup 框架。
- 不为了 DMA_HEAP 增加未经源码证明的通用对象引用机制。

DMA_HEAP 固定源码快照缺少完整 mem object 创建/销毁实现，当前无法证明其 job object lifetime 安全。第一轮目标限定为已经通过真实配置构建的 DRM GEM 路径；DMA_HEAP 不纳入本轮安全承诺。以后若确认确有需求，再单独审计真实实现来源。

## 7. 精简验收矩阵

只验收 RK3566 单核实际路径：

1. 同步 job 正常 IRQ 完成，submitter 引用存活至返回。
2. 同步 queued timeout，不由 cleanup worker 提前释放。
3. 同步 active timeout，freeze/reset 成功后 waiter 正常收尾。
4. NONBLOCK 正常完成，cleanup work 引用与 schedule 屏障正确。
5. NONBLOCK queued/active timeout，只有安全终结后才 cleanup。
6. IRQ 已取得 job 指针后 timeout/abort，内存仍有效且不会错误完成。
7. IRQ 与 waiter 并发终结，只有一个 terminal owner、一次 IOMMU put。
8. cleanup work pending 时其他路径结束，不重复 cleanup、不提前 free。
9. reset 失败进入 RECOVERY_REQUIRED/quarantine，不释放可能仍被 DMA 访问的资源。

验证范围为 patch apply、静态断言、`git diff --check`、目标 NB 6.1.194 kernel/module/strict modpost。以上不能替代隔离运行时验证或 Panther X2 实机验证。

## 8. 当前已知状态

- A2a patch `0006-private-submit-args-and-schedule-ownership.patch` 已存在；其真实配置 CI run `49540836286`（run #109）此前已确认 kernel/module/strict modpost 通过。
- A2a 只解决私有 args、schedule admission/inflight 和 IOMMU ref 登记；旧 abort、completion terminal ownership、timeout cleanup UAF 仍未修复。
- A3a patch `0005-add-recovery-freeze-primitives.patch` 只提供 recovery freeze 基础，不代表 reset/timeout 已安全。
- 本文尚未实现新的引用协议或 recovery 行为；没有设备操作。
- 当前固定目标仍为 RK3566 + DRM GEM + NB 6.1.194；不得把构建通过表述为运行时可靠。


## 9. A2b 前置审计补充：timeout_clean 的真实调用边界与同步 job 风险

对固定 upstream 的完整调用点及 A2a/0007 变更再次核对后，补充以下精确事实：

1. `rknpu_job_timeout_clean()` 不是定时器或独立后台清理线程；当前只在新 NONBLOCK submit 路径中、调用该新 job 的 `rknpu_job_schedule()` 之前执行。
2. 它先读取 core0 active slot 并按 job timestamp 判断是否超时；一旦触发，会执行 soft reset，随后摘除该 active job，并继续 drain core0 todo queue。
3. drain queue 时，原版逻辑对每个摘下的 job 都调用 `schedule_work(&job->cleanup_work)`，没有检查 `RKNPU_JOB_ASYNC`。因此被清理对象不一定是触发该次 NONBLOCK submit 的 job，也可能是由另一个线程提交、仍在同步 `rknpu_job_wait()` 中的 job。
4. A2a 将所有 job 的 args 改为私有副本，并初始化 cleanup work；0007 又让 cleanup worker 等待 `schedule_done`。但 `schedule_done` 只保护 schedule/copyback 阶段，不能保护同步 submitter 在 `rknpu_job_wait()`、读取 `last_task/ret/flags` 和返回清理阶段的访问。因此该同步 waiter UAF 风险仍然成立。
5. timeout_clean 对 active slot 的读取、timestamp/args 检查发生在 `irq_lock` 外；即使后续摘链使用了锁，也不能保证初始裸指针在锁外检查期间仍有效。该读取必须改为在锁内取得受保护的本地 job 引用，再在锁外检查/恢复。
6. timeout_clean 的 queue drain 是 reset 后清空旧队列的策略，不可简单删除同步 job 的 cleanup_work 调用而不设计其队列归属和 waiter 通知；否则同步 waiter 可能永久等待，或者遗留无主 queue entry。

### 9.1 最小改动方向（尚未实现）

- 保留现有 timeout_clean 入口和单核 reset/drain 框架，不另造一套后台超时子系统。
- 先在 `irq_lock` 内取得 active job 的安全引用并确认其 slot/状态；后续锁外处理期间持有该引用。
- 对从 queue/slot 摘下的每个 job，按 `RKNPU_JOB_ASYNC` 区分所有者：
  - NONBLOCK：在确认唯一终结权后安排 cleanup work，并为 work 保留独立 job 引用。
  - 同步 job：绝不由 cleanup work 释放；设置明确错误/完成状态并唤醒其 submitter，由 submitter owner 完成最终清理。
- 对触发 reset 的 active job，必须在 reset/recovery 完成前保留其资源；reset 失败时进入 quarantine，不能因为 job 是 NONBLOCK 就照常 free。
- 以上规则必须与 IRQ completion 的 terminal claim、`iommu_ref_held` one-shot put 及 queue/accounting detach 在同一状态协议内实现，不能只在 cleanup 分支加一个 if 就宣称修复。

**范围判断：** 这是原版 timeout cleanup 的具体生命周期缺陷，不需要重写正常 submit/wait/IRQ 机制。修复应集中在 timeout_clean、job terminal ownership 和必要的 job 引用点；正常完成路径尽量维持原有行为。

**状态：** 源码控制流已确认；最小修复方向已提出；尚未制作 A2b 行为补丁，也未运行新的 CI。
