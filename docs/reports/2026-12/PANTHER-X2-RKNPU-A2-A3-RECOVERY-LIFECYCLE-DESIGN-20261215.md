# Panther X2 RK3566 RKNPU Recovery 与任务生命周期设计（单核收敛版）

- 日期：2026-12-15
- 唯一目标硬件：Panther X2 / RK3566，单 NPU core
- 固定驱动源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标内核：`6.1.194-legacy-rockchip64`
- 目标配置：`num_irqs=1`、`core_mask=0x1`
- 本文取代此前多核/peer-core恢复设计；只保留 RK3566 单核必要的并发和故障恢复保护。
- 本文为源码审计与设计基线，不代表补丁已实现或运行时已验证；不在 Panther X2 实机加载模块、推理、timeout、reset 或修改系统。

## 1. 硬件与实现边界

项目 C 只对 RK3566 负责：

- 一个 NPU core。
- 一个 NPU IRQ。
- 一个 todo queue。
- 一个 active slot。
- 单核 PC 分段任务可在同一 core 上续交，但不涉及多核调度。

不实现其他 SoC 兼容层、多核队列、peer-core、多个 active job 收集去重、per-core accounting mask 或跨核部分完成恢复。

## 2. 固定源码已确认的问题

1. schedule 成功获取 IOMMU domain ref 后才入队；失败路径仍可能进入旧 abort。
2. 旧 abort 无条件执行 domain put，可能释放未取得的引用。
3. 正常完成与 timeout abort 没有统一 terminal ownership，存在重复 put/重复清理竞态。
4. schedule 获取 IOMMU ref 后、入队前没有再次检查 recovery/freeze 状态。
5. `rknpu_job_next()` 从 queue 取出 job、设置 active slot 后，在锁外提交硬件；freeze 必须覆盖这个窗口。
6. IRQ handler 取得 slot job 指针后会解锁再读状态/完成任务，timeout 可能在此期间终结 job。
7. IRQ completion 可能在同一单核 job 的 PC 分段任务之间续交下一段；这段 MMIO 提交也必须被 IRQ quiescence 覆盖。
8. 原同步 job 参数指针可能在 ioctl 返回后失效；A2a 已将同步与 NONBLOCK args 私有化。
9. wait 的 queued-job 退出路径原先可能 unlink queue node 却未同步 accounting；必须使用统一 detach 规则。
10. A2a 已增加 schedule READY 检查、schedule_inflight 与 IOMMU ref 登记，但旧 abort/completion/timeout cleanup 仍未全部接入安全协议。

## 3. 最小状态与锁

### Device

保留一个由 `irq_lock` 保护的 recovery state：

- `READY`：允许提交和调度。
- `FREEZING`：拒绝新任务及新 dispatch，等待已经开始的 schedule/dispatch 退出。
- `RESETTING`：schedule/dispatch 已 drain，NPU IRQ 已同步，正在复位和恢复。
- `RECOVERY_REQUIRED`：恢复失败，保持冻结，不再接收任务。

使用现有 recovery mutex 串行化进程上下文的恢复事务。除非源码实现确实需要独立恢复子阶段，不再增加更多设备状态。

### Job

只保留单核必要状态：

- `ALLOCATED`
- `QUEUED`
- `DISPATCHING`
- `ACTIVE`
- `COMPLETED`
- `ABORTING`
- `QUARANTINED`
- `RETIRED`

`irq_lock` 保护状态转换、唯一 queue/slot 指针、单一 accounting 标记及 `iommu_ref_held`。完成和 abort 必须在同一锁协议下竞争唯一终结权。

## 4. Schedule 与 dispatch 冻结边界

A2a 已有的 schedule admission/inflight 设计继续保留：

1. schedule 在 `irq_lock` 下确认 READY 并增加 `schedule_inflight`。
2. 锁外执行 IOMMU get。
3. get 成功后再次在锁内检查 READY；只有通过才登记 `iommu_ref_held`、入队并记账。
4. 若期间进入 FREEZING，由 schedule 释放自己刚取得的 ref，不入队。
5. 所有出口减少 `schedule_inflight`。

dispatch 只需覆盖单一 active slot：

1. `job_next()` 在锁内检查 READY、从唯一 queue 取出 job、转移 queue/slot 所有权并增加 `dispatch_inflight`。
2. 锁外提交硬件。
3. 所有出口减少 `dispatch_inflight`。
4. FREEZING 后不再允许新 dequeue；recovery 等待两个 inflight 计数归零。

queue 引用转为 active-slot 引用必须在同一个 `irq_lock` 临界区完成，不能出现无引用窗口。

## 5. IRQ 与单核 PC continuation

- 记录成功注册的唯一 NPU IRQ number。
- 共享 IRQ handler 先判断是否确有 NPU pending status；无关中断返回 `IRQ_NONE`。
- READY 之外，handler 不得取得新的 job 指针、完成 job 或续交 PC task；按硬件要求清理/确认 NPU 中断状态后退出。
- 正常路径在锁内取得 active job 的 IRQ-local 引用。
- 解锁检查硬件状态后，在调用 completion 或续交下一段 PC task 前重新确认 job 仍允许执行。
- handler 所有出口释放 IRQ-local 引用。
- recovery 发布 FREEZING 并等待 schedule/dispatch drain 后，对已注册 IRQ 执行 `synchronize_irq()`。

`synchronize_irq()` 用于保证已进入的 handler（包括 IRQ 内 PC continuation）退出；recovery state gate 防止共享 IRQ 在冻结期间重新开始有效 job 操作。job 引用计数只保护内存，不替代硬件停止或 IRQ quiescence。

## 6. Timeout 分类

### QUEUED

若锁内确认 job 仍在唯一 todo queue、未进入 active slot、也未处于 dispatch：

- 唯一认领 ABORTING。
- 从 queue unlink，单一 accounting 只扣减一次。
- 释放该 job 自己持有的 IOMMU ref。
- 同步 job 唤醒 waiter，由 submitter 收尾；NONBLOCK job 安排受引用保护的 cleanup。
- 不因未执行的 queued job 单独 reset NPU。

### ACTIVE / DISPATCHING

- 进入统一 recovery transaction。
- 冻结 schedule/dispatch 并等待 inflight 归零。
- 同步 IRQ。
- 在锁内重新确认 completion/abort 的胜负，detach 唯一 active slot 和相关 queue/accounting。
- 执行硬件 reset 并检查结果。
- 恢复 IOMMU；Linux 6.1 `iommu_detach_device()` 返回 void，`iommu_attach_device()` 返回 int，必须检查 attach 错误。
- 只有能证明硬件停止且 IOMMU 状态正确后，才释放 IOMMU ref 和任务资源。
- 成功后恢复 READY；失败则保持 RECOVERY_REQUIRED 并 quarantine 任务资源。

若 IRQ 已先在锁内认领 COMPLETED，timeout 路径不得再 reset、put 或 cleanup。

## 7. Job 引用与 cleanup 的最小要求

对象内存引用只覆盖实际可能并发持有 job 指针的路径：

- submitter owner。
- queue/active slot publication（同一引用在锁内转移）。
- IRQ local。
- dispatch local。
- timeout/recovery local。
- NONBLOCK cleanup-work local。
- reset 失败时转交给 quarantine 的持有引用。

若现有 owner 已覆盖某路径，不重复增加引用。所有引用的获取点必须在对象仍受保护的锁内；不能对锁外读到的裸指针补做 get。

同步 job 由 submitter 在 wait/abort/copyback 完成后清理；timeout-clean 不得安排 worker 提前释放同步 job。NONBLOCK worker 只有在 terminal owner 确认资源可安全释放、且 worker 自身持有引用时才清理。

## 8. Reset 与 IOMMU 错误处理

- 不允许把 reset-control 缺失、reset bypass、assert/deassert 失败或恢复失败伪装成成功。
- reset 成功不等于 IOMMU 已恢复；attach 错误必须传播。
- Linux 6.1 detach API 返回 void，不得声称检查了 detach 返回值；应检查 attach 结果及可观察的 domain 状态。无法证明恢复正确则 fail closed。
- reset 失败时，job、GEM object、fence、IOMMU ref 等仍可能被硬件访问的资源必须保留。
- remove/unbind/module unload 与 quarantine 的关系仍需在实现前确认；不能通过无条件 free 来掩盖问题。

## 9. 范围外事项

- 多核/peer-core/跨核队列与 accounting。
- 其他 RK SoC 的兼容性。
- DMA_HEAP 的通用对象生命周期框架。固定源码快照缺少完整 mem object 创建/销毁实现，第一轮只对 NB 6.1.194 DRM GEM 配置作安全承诺。
- 为未来硬件预留的通用抽象或未被 RK3566 实际路径使用的状态。

## 10. 实施顺序与已有成果

1. **A2a（已有）**：私有 args、ABI 输出回写、schedule 返回错误、READY 二次检查、schedule_inflight、IOMMU ref 登记。CI run `49540836286` 已通过目标真实配置 kernel/module/strict modpost。它不是完整 timeout 修复。
2. **A3a（已有基础补丁）**：recovery state/mutex/waitqueue、dispatch-inflight、IRQ 号记录、begin/finish 基础接口、job_next/IRQ gate。它不接入旧 abort，不能单独视为安全 recovery。
3. **下一项：单核 terminal ownership 与引用配对**：完成/abort 唯一认领、单 queue/slot detach、accounting one-shot、IRQ/dispatch/timeout/submitter/work 引用，以及同步/NONBLOCK cleanup 分流。
4. **随后：单核 reset 与 quarantine**：将旧 abort 替换为 freeze → drain → synchronize IRQ → reset → IOMMU restore → finish/quarantine 的单一路径。
5. 新代码变更后才运行目标配置 CI；不重复 A2a 已通过的构建，不在实机执行。

## 11. 验收矩阵

仅验证 RK3566 单核：

1. 正常同步 IRQ 完成。
2. queued timeout。
3. active timeout/reset 成功。
4. reset/IOMMU restore 失败并进入 RECOVERY_REQUIRED。
5. NONBLOCK 正常完成与 cleanup。
6. NONBLOCK timeout cleanup。
7. IRQ 已取得 job 指针后与 abort 并发。
8. IRQ PC continuation 与 recovery freeze 并发。
9. waiter、timeout 与 cleanup work 竞争时不重复 put/free。
10. 目标 NB 6.1.194 kernel/module/strict modpost。

静态检查和 CI 构建不等于运行时或实机验证。

## 12. 当前结论

- A2a 的参数私有化/schedule 基础已构建通过。
- A3a 只有 freeze 基础，尚未与安全 abort/reset 接通。
- terminal ownership、完整引用配对、同步/NONBLOCK timeout cleanup、reset 错误传播与 quarantine 尚未实现。
- 本文已排除多核与超出 RK3566 能力的设计。
- 实机模块、系统配置和服务均未修改。
