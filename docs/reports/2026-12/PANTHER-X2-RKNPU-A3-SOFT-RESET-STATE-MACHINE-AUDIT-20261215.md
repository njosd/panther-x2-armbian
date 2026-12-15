# RKNPU A3：soft reset 状态机与失败回滚审计

- 日期：2026-12-15
- 目标源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 主要文件：`src/rknpu_reset.c`、`src/rknpu_drv.c`、`src/rknpu_job.c`、`src/rknpu_iommu.c`
- 目标设备：Panther X2 / RK3566（单 NPU core、单 IRQ）
- 当前状态：**A3 源码审计完成；reset/freeze 接口设计中；尚未制作 A3 patch**
- 约束：仅仓库静态研究，不操作实机、不加载模块、不执行 reset。

## 1. 当前 reset 控制流

`rknpu_soft_reset()` 现有顺序：

1. `bypass_soft_reset` 为真时直接返回 0。
2. `mutex_trylock(reset_lock)` 失败时直接返回 0。
3. 设置 `soft_reseting = true`。
4. 固定 sleep 100ms。
5. 唤醒各 core 的 `job_done_wq`。
6. 依次 assert 所有 reset controls，再 deassert。
7. 任一 reset 操作失败时返回错误，但不清 `soft_reseting`。
8. 通过 `iommu_get_domain_for_dev()` 取得当前 domain，detach/attach 一次；两个 API 返回值均被忽略。
9. 无论 IOMMU detach/attach 是否成功，都清除 `soft_reseting`。
10. 仅当 `config->state_init != NULL` 时执行状态初始化回调；RK3566 配置的 callback 为 NULL。

## 2. 已确认的问题

### A3-F1：返回 0 不等于 reset 已执行成功

- bypass 分支直接返回 0，没有停止硬件，也没有建立调度冻结。
- reset_lock trylock 失败也直接返回 0；调用方无法区分“另一个 reset 正在进行”与“本次 reset 未执行”。
- `rknpu_job_abort()` 忽略 reset 返回值，随后继续释放 job。
- 因此现有返回值语义不能作为 A2 判断 job/DMA 安全回收的依据。

### A3-F2：reset 失败后状态不完整

assert/deassert 任一失败时，函数直接返回，`soft_reseting` 保持 true。这是 fail-closed 的一部分，但：
- 没有显式记录设备处于 RESET_FAILED / RECOVERY_REQUIRED；
- 没有记录失败发生在 assert 还是 deassert 阶段；
- 没有统一阻止后续 submit 在入口处继续排队（当前只在 `rknpu_job_next()` 检查 soft_reseting）；
- abort 调用方忽略错误并继续清理对象，缺少明确的错误传播协议。

### A3-F3：IOMMU detach/attach 结果被忽略

Linux 6.1 API 中 `iommu_detach_device()` 返回 void，不存在可检查的返回值；`iommu_attach_device()` 返回 int，但当前驱动没有检查。即使 attach 失败，代码仍清除 `soft_reseting` 并允许调度继续。

可能状态包括：
- reset 已完成，IOMMU 仍未重新 attach；
- detach 本身失败，随后 attach 的结果也无法证明设备 domain 状态；
- 设备当前 domain 与驱动记录的 `iommu_domain_id` / `iommu_domains[]` 状态不一致。

这使“reset 函数返回 0”不能证明 DMA/IOMMU 已恢复。

### A3-F4：reset 没有建立前置调度冻结协议

当前 `soft_reseting=true` 在获取 reset_lock 后才设置，且 abort 在清理 job slot 前并未预先 freeze。更重要的是，现有 submit 入口不检查 reset 状态，`rknpu_job_schedule()` 仍可能获取 domain 并把 job 放入队列；只有 `rknpu_job_next()` 会检查 soft_reseting。

因此 reset 期间新任务仍可能进入 todo_list，reset 成功后旧队列可能继续调度；reset 失败时则可能留下长期排队任务。冻结必须在 submit/schedule 入口与 job_next 两处建立，并通过同一状态/锁协议避免 check-then-queue race。

### A3-F5：固定 sleep 不是硬件/IRQ quiescence

`msleep(100)` 不等价于：
- 停止新的 job submit；
- 等待所有已运行 IRQ handler 退出；
- 等待 NPU 硬件停止 DMA；
- 等待所有 subcore slot / todo_list 引用解除。

IRQ quiescence 由 A2 设计负责；硬件停止必须由 reset 操作成功状态证明，而不是靠延迟推断。

### A3-F6：reset 后软件调度状态没有统一重建

RK3566 的 `state_init` callback 为 NULL。reset 函数本身没有重建：
- `subcore_datas[i].job`
- `subcore_datas[i].task_num`
- `todo_list`
- `job->irq_entry[]` / completion bookkeeping

这些状态必须由 A2 job-detach helper 在 reset 前后明确管理，不能简单在 reset.c 里清空所有队列，否则可能释放仍被 waiter/IRQ 持有的 job。

### A3-F7：reset control 获取错误未在 probe 中传播

`rknpu_reset_get(rknpu_dev)` 的返回值在 probe 中没有检查。若 reset controls 获取失败或只获取到部分 controls，后续 reset 可能以不完整资源集合执行。应检查返回值并按设备配置确定是否允许无 reset controls 运行；不能默默忽略。

## 3. 建议的 reset/freeze 状态机

状态由统一的设备状态字段表达，并在 `irq_lock` 或专用状态锁保护下转换：

- `READY`：允许 submit 和调度。
- `FREEZING`：拒绝新 submit；job_next 不取新队列项；等待正在进行的提交/commit 路径退出。
- `RESETTING`：所有相关 IRQ handler 已 quiesce，执行 reset controls。
- `RESTORING_IOMMU`：检查 detach/attach 结果并确认驱动记录与实际 domain 一致。
- `READY`：只有硬件 reset 与 IOMMU 恢复均成功，才恢复调度。
- `RECOVERY_REQUIRED`：任何 reset / IOMMU 恢复步骤失败，保持冻结并向 submit/waiter 返回明确错误；不自动解冻。

状态转换必须有一个串行化入口（建议 mutex），不能只依靠 `mutex_trylock` 后静默返回。

## 4. 候选 API 设计（未提交）

建议把当前无结果语义的 `rknpu_soft_reset()` 改造成可检查的恢复流程，概念上拆成：

1. `rknpu_device_freeze()`：在设备状态锁下从 READY 转 FREEZING；后续 submit 返回 `-EBUSY` 或 `-EIO`，job_next 不启动新 job。
2. 等待正在进行的 schedule/commit 临界工作退出；不在 spinlock 内等待。
3. A2 完成目标 job detach，并对已注册 NPU IRQ 执行 `synchronize_irq()`。
4. `rknpu_hw_reset()`：执行 assert/deassert，逐个检查结果。失败则保持 RECOVERY_REQUIRED。
5. `rknpu_iommu_restore()`：detach API 本身无返回值；检查 attach 的 int 返回值，并在 detach/attach 后核验可观察到的 domain 状态；若 attach 失败，尝试恢复原 domain；恢复仍失败则保持 RECOVERY_REQUIRED。
6. 清理/核对软件队列与 slot 状态，由 A2 helper 负责 job 所有权，不在 reset.c 中盲目清空队列。
7. 所有步骤成功后由唯一位置转回 READY 并唤醒等待者。

函数必须返回真实结果；不能把 bypass、锁竞争或部分执行映射成成功。

## 5. A2/A3 接口约束

- A3 提供 freeze/reset/restore 的明确成功与失败结果。
- A2 在 timeout 时先 claim ABORTING，随后请求设备 freeze；freeze 生效后 detach job 并同步 IRQ。
- A2 只有在 reset/restore 成功，或能够证明该 job 从未提交硬件且无 DMA/IRQ 引用时，才释放 domain ref 和 job。
- 若 reset/restore 失败，设备保持 RECOVERY_REQUIRED；job 的资源释放策略必须保证不再被硬件访问，不能因调用方忽略错误而无条件 free。
- A2 不可单独实现一个绕过 A3 的“清 slot → sleep → free”。

## 6. 验证要求

- 静态状态转换矩阵：正常 reset、bypass、reset_lock 并发、assert 失败、deassert 失败、IOMMU detach 失败、attach 失败、恢复原 domain 失败。
- 并发矩阵：submit 与 freeze 同时发生、job_next 与 freeze 同时发生、IRQ 与 timeout 同时发生、多个 reset 请求同时发生。
- 对每个失败路径证明：不会错误返回 READY；不会新启动 job；不会释放仍可能被 DMA/IRQ 使用的 job；等待者能得到明确错误。
- strict build / modpost；不得在本阶段对 Panther X2 实机执行 reset。

## 7. 当前结论

A3 不能只在原函数中补充几个错误码。核心问题是 reset 没有统一设备状态机，返回值不能证明恢复完成，而且 IOMMU 恢复失败仍会解冻。A3 应先建立 fail-closed 的 freeze/reset/restore 接口，再由 A2 接入 job 生命周期清理。

**状态：A3 SOURCE AUDIT COMPLETE — DESIGN IN PROGRESS；未制作 patch，未进行实机测试。**


## 8. 并发边界补充：freeze 必须覆盖“已取出队列、尚未提交硬件”的窗口

仅在 `rknpu_job_next()` 开头检查 `soft_reseting` 不足以形成 freeze：

1. `rknpu_job_next()` 先检查 `soft_reseting`。
2. 随后在 `irq_lock` 下从 todo_list 取出 job、设置 `subcore_data->job`。
3. 解锁后才执行 `rknpu_job_commit()`。
4. freeze 若发生在步骤 2 与 3 之间，仍可能在 reset 期间向硬件提交新 job。

建议在同一个 `irq_lock` 临界区内完成状态检查、从队列取 job、增加 dispatch-inflight 计数；提交硬件后再递减计数并唤醒 recovery waiter。freeze 在锁内切换状态后等待 dispatch-inflight 归零，才能证明不存在已取队列但尚未完成提交的执行路径。

此外，`rknpu_job_schedule()` 在 IOMMU get 成功后才进入 irq_lock 并入队。必须在入队临界区再次检查 READY；若 freeze 已先发生，则拒绝入队并配对释放本 job 已取得的 domain ref。仅在 `rknpu_submit()` 开头检查状态会有 check-then-queue race。

## 9. 建议 API 与锁职责进一步明确

建议以 recovery mutex 串行化完整恢复事务，并由状态锁（可沿用 `irq_lock`）保护设备状态：

- `rknpu_recovery_begin()`：获取 recovery mutex；在 irq_lock 下 READY → FREEZING；拒绝新 submit/queue；等待 dispatch-inflight 归零；对保存的所有 NPU IRQ 执行 `synchronize_irq()`；进入 RESETTING。成功后 recovery mutex 保持由当前调用者持有。
- `rknpu_recovery_reset()`：在调用者持有 recovery mutex 且设备冻结时执行 reset controls 与 IOMMU restore；返回真实错误。
- `rknpu_recovery_finish(success)`：成功时仅在 A2/A4 已完成 job detach/queue accounting/resource cleanup 后转 READY 并唤醒调度；失败时转 RECOVERY_REQUIRED，保持 soft_reseting/freeze；最后释放 recovery mutex。

此 API 使 A2 timeout abort 与 A4 NONBLOCK cleanup 都能复用相同的 recovery transaction；避免 `rknpu_soft_reset()` 自行恢复 READY 过早。

### reset failure 下的资源策略

如果 assert/deassert 或 IOMMU restore 失败，不能仅仅返回错误后继续 `kfree(job)`。必须证明硬件已停止 DMA 后才释放 task buffer/GEM ref 和 job。若 reset 无法确认停止，候选策略是将相关 job/resource 放入 quarantine（保持引用且设备进入 RECOVERY_REQUIRED），等待显式恢复或重启；不能为避免内存泄漏而冒险释放可能仍被硬件访问的内存。

### bypass 与并发 reset 语义

- `bypass_soft_reset` 不应被报告为 reset 成功；在需要 abort recovery 的场景应返回明确的 unsupported/error，并保持 fail-closed。
- recovery mutex 应采用可等待的串行化，不再用 trylock 失败后返回 0 的语义。
- 第二个 recovery 请求获取 mutex 后，必须检查状态；若已是 RECOVERY_REQUIRED，不得把旧失败误判为成功。


## 10. 与当前 abort 实现的调用顺序复核（2026-12-15）

进一步对照 `rknpu_job_abort()` 后，确认 A3 不能作为“只改 reset.c”的独立补丁安全落地：

当前 abort 顺序是：
1. 无条件 `rknpu_iommu_domain_put()`；
2. `msleep(100)`；
3. 在 irq_lock 下，仅当 slot 仍指向该 job 且 `irq_entry[i]` 为 false 时清 slot / task_num；
4. 对 timeout 调用 `rknpu_soft_reset()`，忽略其返回值；
5. 无条件 `rknpu_job_cleanup(job)`。

这意味着即使 A3 将 reset 改成 RECOVERY_REQUIRED 并正确返回错误，旧 abort 仍会忽略错误并释放 job。若硬件 DMA 尚未被可靠停止，仍存在释放活动 task buffer/job 的风险。

因此 A3/A2 应以一个可审查的依赖序列实现，而不是让 A3 单独上线：
- A3a：加入设备 recovery 状态、冻结/恢复接口、调度入口 gate、dispatch-inflight 计数及 IRQ number 记录；但不把旧 abort 的错误释放路径误认为已修复。
- A2：在 timeout 路径先 claim ABORTING，冻结调度，原子 detach queue/slot/accounting，等待 IRQ quiescence，再请求硬件 reset；成功后释放 IOMMU ref 和 job。
- A3b：完成 reset controls / IOMMU detach-attach 错误传播，reset 失败保持 RECOVERY_REQUIRED；A2 在失败时 quarantine 仍可能被 DMA 引用的 job/resources，不做无条件 free。
- A4：让 NONBLOCK timeout cleanup 复用相同的 recovery transaction，消除第二套生命周期语义。

### 10.1 dispatch-inflight 的具体覆盖范围

`rknpu_job_next()` 当前先在 irq_lock 外检查 `soft_reseting`，再锁内取队列项、设置 active slot，解锁后才执行 `rknpu_job_commit()`。freeze 若发生在取队列项与 commit 之间，任务仍可能提交到硬件。

修复必须：
- 在同一 irq_lock 临界区检查设备为 READY、从 todo_list 取 job、设置 active slot，并增加 dispatch-inflight；
- commit 完成后递减 dispatch-inflight 并唤醒 recovery waiter；
- freeze 在同一锁下切换状态，之后等待 dispatch-inflight 归零；
- schedule 在 IOMMU get 后、入队前再次在同一锁下检查 READY；若拒绝入队，必须由明确的 job/domain 引用所有权逻辑配对释放，不可沿用当前无条件 abort put。

### 10.2 当前结论

A3 的状态机设计已足够明确，但安全实现必须与 A2 abort 资源所有权一并验证。暂不提交一个会让旧 abort 忽略 reset 错误并继续 free 的 A3-only patch。下一步是把 recovery begin/reset/finish 接口与 A2 terminal ownership 形成同一调用契约，再制作补丁。


## 11. Linux 6.1 IOMMU API 返回值语义校正（2026-12-15）

Linux 6.1 IOMMU API 复核修正（2026-12-15）：`iommu_detach_device()` 的原型为 `void`，不存在可检查的返回值；`iommu_attach_device()` 返回 `int`，当前驱动确实忽略了 attach 错误。实现时不能写成“检查 detach 返回值”，而应在 detach/attach 后检查可观察到的当前 domain/attach 状态，并传播 attach 失败；如果 API 无法充分证明 detach 状态，则必须保持 RECOVERY_REQUIRED，不能据此解冻。
