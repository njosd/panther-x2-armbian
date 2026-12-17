# Panther X2 RK3566 RKNPU A3b：reset / IOMMU 恢复失败路径最小实施设计

- 日期：2026-12-17
- 分支基线：`work/rknpu-a2b-combined-ci-20261217`
- 目标驱动：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 目标：Panther X2 / RK3566，单 NPU core、单 IRQ，Linux NB 6.1.194
- 前置：A2b 候选 `ac5f6e77aafd00ed32fea6b1c6cb483e7c7affe5`；A3a recovery/freeze primitives patch 0005
- 性质：源码级实施设计；不是代码补丁、CI 结果或实机验证。

## 1. 本轮结论

A3b 的范围只限于把**现有 recovery transaction 中的硬件 reset 与 IOMMU restore 变成真实、可传播、失败即保持冻结的操作**。不重写 A2b job ownership，不重新设计 A3a freeze，不更改原硬件 reset 顺序，不引入新调度框架。

目前固定 upstream 的 `rknpu_soft_reset()` 有三个确定问题：
1. bypass 或 reset mutex trylock 失败时返回 0，调用者无法知道 reset 根本没有执行。
2. reset assert/deassert 的结果虽有聚合，但 IOMMU detach/attach 的结果完全忽略；attach 失败仍清除 `soft_reseting`。
3. IOMMU enabled 却拿不到当前 domain 时，代码仍继续并最终报告成功。

另外，`rknpu_reset_get()` 的返回值在 probe 中未检查；部分 reset control 获取失败可能留下不完整控制集合。A3b 需要把这项作为 reset 前置资源检查，不得允许一个不完整 reset 集合被当成成功执行。

## 2. 已有基础与边界

### A3a 已提供
- `recovery_state`：READY / FREEZING / RESETTING / RECOVERY_REQUIRED。
- `rknpu_recovery_begin()`：持有 `reset_lock`，发布 FREEZING、等待 dispatch_inflight、同步已登记 NPU IRQ，进入 RESETTING。
- `rknpu_recovery_finish(success)`：统一设置 READY 或 RECOVERY_REQUIRED，并维护 `soft_reseting`。
- 单 IRQ number 登记及 job_next recovery gate。

A3a 目前仍未接入旧 timeout abort。A2b 已建立 job terminal ownership、引用和 quarantine 方案；A3b 不得越过 A2b 的 ABORTING / QUARANTINED 所有权协议直接清理 job。

### 本轮不做
- 不重复添加 recovery state、dispatch_inflight、IRQ number 或第二把 recovery mutex。
- 不改正常 job 提交寄存器序列、PC task continuation、IRQ status 规则。
- 不实现通用多核恢复；目标只覆盖 RK3566 单 core/单 IRQ。
- 不把 `iommu_detach_device()` 描述成有返回码：Linux 6.1 原型返回 `void`。
- 不在本轮实机触发 reset、timeout、推理或 IOMMU 操作。

## 3. 最小正式调用契约

A3b 只提供一个由 A2b 唯一 abort owner 调用的恢复步骤：

1. A2b 先赢得 LIVE → ABORTING terminal claim，并持有 job/local/quarantine 所需引用。
2. 调用 `rknpu_recovery_begin()`。成功返回表示设备已 FREEZING、schedule/dispatch drain 完成且 NPU IRQ 已 synchronize；recovery mutex 由当前调用者持有。
3. A2b 在冻结状态下按其已定义协议 detach 目标 job/queue/slot/accounting；不能由 reset.c 清空队列或释放 job。
4. 调用 A3b reset/restore helper。helper 必须返回真实错误，成功仅表示硬件 reset 与 IOMMU domain 恢复均完成。
5. A2b 根据结果完成 job 终结：
   - 成功：释放可安全释放的 IOMMU job ref 和 publication/quarantine ref，完成错误通知/worker handoff。
   - 失败：job 转 QUARANTINED，保留可能仍被 DMA 使用的 GEM/task buffer、IOMMU ref 与 quarantine 引用。
6. 最后恰好调用一次 `rknpu_recovery_finish(success)`：
   - success=true 仅在硬件 reset、IOMMU restore、A2b 必要 detach/accounting/resource transition 全部成功后允许。
   - 任一步失败必须 success=false，设备保持 RECOVERY_REQUIRED 与冻结状态。

**关键边界：** reset helper 不得自行调用 `recovery_finish(true)`；它不知道 A2b 的 job detach/quarantine 是否已完成。不能在 A2b abort owner尚未安全收尾时恢复 READY。

## 4. reset controls：最小修复

### 4.1 probe 阶段检查资源获取

- 检查 `rknpu_reset_get()` 返回值。
- 正常非 FPGA 平台：任何 reset control 获取失败都应让 probe 失败，避免设备在 reset 能力不完整时注册为可用设备。
- 需核实合法的 reset 数量是否至少为 1；若 DT 明确允许无 reset 的配置，必须有设备配置/平台证据及独立策略，不能把 `num_srsts == 0` 静默视为 reset 成功。
- FPGA 条件编译路径保持原有语义，不扩大修改。

### 4.2 assert/deassert 执行

- 保留原 reset controls 顺序和原有 10µs 间隔，不添加猜测的寄存器写入或额外延迟。
- 检查每个 assert/deassert 返回值；保留第一个真实错误码用于上报，不能用位或运算合并 errno。
- 发生失败后不得报告 reset 成功；调用方必须进入 RECOVERY_REQUIRED。
- 不自行假定 assert 失败意味着硬件已停止，也不自行假定 deassert 失败后硬件可安全使用。
- 原 `state_init` 仅在硬件 reset 与后续恢复全部成功后按既有配置调用；RK3566 callback 当前为 NULL，不新增伪初始化逻辑。

## 5. IOMMU restore：最小正式修复

只处理当前 RKNPU device 所绑定的 domain，不重写多 domain switch 机制。

1. 若 `iommu_en == false`，按当前驱动配置跳过 domain detach/attach。
2. 若 `iommu_en == true`，必须通过 `iommu_get_domain_for_dev(dev)` 取得非 NULL 当前 domain；NULL 视为恢复失败。
3. 在当前 Linux 6.1 API 下调用 `iommu_detach_device(domain, dev)`；该函数返回 void，不能检查所谓 detach errno。
4. 调用 `iommu_attach_device(domain, dev)` 并检查其 int 返回值。
5. attach 返回成功后，再通过 `iommu_get_domain_for_dev(dev)` 检查当前 domain 与预期 domain 指针一致；不一致视为失败。
6. attach 失败或 domain 无法确认时，不清除 `soft_reseting`，不允许恢复 READY；返回错误并保持 RECOVERY_REQUIRED。
7. 不尝试未经证明的“换一个 domain”“重建 IOVA cookie”或重复 detach/attach 循环。若需要恢复到原 domain 的第二次 attach 尝试，必须先证明目标内核 IOMMU core 在第一次 attach 失败后的设备状态和 API 前置条件；否则最安全策略是 fail-closed 并保留资源。

### 重要限制
- `iommu_get_domain_for_dev()` 的指针比较只用于确认当前设备关联的 domain，不代表页表内容或所有 DMA 映射已正确；A3b 不得把它夸大为完整 IOMMU 硬件自检。
- job 的 `iommu_domain_refcount` 是驱动任务所有权计数，不等同 IOMMU core domain attach 状态；两者不能混为一谈。
- detach/attach 的设备 DMA quiescence 前置条件由 recovery freeze、dispatch drain、IRQ synchronize 与 A2b terminal owner共同建立；单独调用 IOMMU API 不构成安全停止 DMA 的证明。

## 6. bypass 与并发语义

- `bypass_soft_reset` 在 abort recovery 必经路径上不得返回成功。最小方案是返回明确错误（例如 `-EOPNOTSUPP`），让 A2b quarantine 并让设备进入 RECOVERY_REQUIRED。
- A3a 已用 recovery mutex 串行化恢复事务；不得再用 trylock 失败后返回 0。第二个请求应等待 mutex，然后检查 recovery state；若已 RECOVERY_REQUIRED，只能按明确允许的受控重试策略执行，不能将上次失败误报成功。
- 受控重试目前不属于本补丁：在没有设备级资源复核和 quarantine job 回收协议前，RECOVERY_REQUIRED 不自动恢复 READY。是否允许后续人工恢复，留作独立设计。
- 所有成功/失败出口都必须由唯一调用者配对一次 `recovery_finish()`；begin 失败时不得调用 finish。

## 7. 最小修改文件与函数

预计只触及：
- `src/rknpu_reset.c`：新增/调整一个 recovery reset helper；检查 reset controls、reset errno、IOMMU attach/domain。
- `src/rknpu_drv.c`：检查 `rknpu_reset_get()` probe 返回值。
- `src/include/rknpu_reset.h`：声明 helper（若现有接口无法表达结果才改）。
- 与 A2b 的调用点：只把 abort owner 接到 begin → reset helper → job result/quarantine → finish 的单一流程；不复制状态机。

若实现发现必须改动更多文件，应先说明对应运行必经路径及原因，再决定是否扩大范围。

## 8. 编译前静态验收清单

- [ ] bypass 不再返回成功。
- [ ] 不存在 reset mutex trylock 失败后假报成功。
- [ ] reset controls 获取失败在 probe 阶段传播。
- [ ] reset 数量为零不会静默报告硬件 reset 成功。
- [ ] assert/deassert 错误码真实传播；不使用 errno 位或合并。
- [ ] IOMMU enabled 且 domain NULL 时失败关闭。
- [ ] 检查 attach 返回值。
- [ ] attach 成功后核对当前 domain 指针。
- [ ] 任何 reset/IOMMU 失败均不清除 freeze，不进入 READY。
- [ ] reset helper 不负责清队列、不释放 job/GEM、不调用 finish(true)。
- [ ] A2b 唯一 abort owner在失败时保留 quarantine 资源。
- [ ] 所有 begin 成功出口恰好 finish 一次；begin 失败不 finish。
- [ ] RK3566 单核路径无多核抽象扩张，原硬件 reset 顺序保留。
- [ ] 目标 NB 6.1.194 strict module build + modpost 通过。

## 9. 仍需在写代码前确认的唯一关键点

**目标 NB 6.1.194 IOMMU core 对 `iommu_attach_device()` 失败后的设备/domain 状态。**

需要只读核对该内核的 `drivers/iommu/iommu.c` 中 attach/detach 实现和 `iommu_get_domain_for_dev()` 语义，确认：
- attach 失败时设备是否仍处于 detached 状态；
- `iommu_get_domain_for_dev()` 是否会返回 NULL、blocking/default domain 或其他 domain；
- 是否允许在失败后再次 attach 原 domain；
- attach 返回 0 与 current domain 指针是否足以证明设备已重新挂接。

在这项确认前，不实现“失败后自动二次 attach”逻辑，不猜测回滚路径。若 API 不能证明安全状态，保持 RECOVERY_REQUIRED 是正式解决方案的安全行为，不是测试绕过。

## 10. 状态

- **已确认（固定 upstream 源码）：** bypass/trylock 假成功、reset errno 处理不充分、IOMMU attach 返回值忽略、domain NULL 未处理、probe reset_get 返回值忽略。
- **已有基础：** A3a recovery/freeze primitives；A2b job terminal ownership 与 quarantine 候选。
- **未确认：** NB 6.1.194 IOMMU core attach 失败后的实际状态语义。
- **未实现：** A3b 行为补丁。
- **未验证：** CI、隔离运行时、Panther X2 实机。
- **明确禁止：** 当前设备上触发 reset、timeout、IOMMU detach/attach 或替换模块。
