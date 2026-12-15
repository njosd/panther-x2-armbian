# Panther X2 RKNPU A3a 单核源码与补丁链审计

日期：2026-12-15  
目标：RK3566 / 单 NPU core / 单 IRQ / 单 queue / 单 active slot  
固定源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`  
目标构建：NB `6.1.194-legacy-rockchip64`，DRM GEM 配置

## 本轮范围

只读回溯固定 upstream、当前分支 patch 0005/0006、以及 GitHub Actions 构建流程。未修改源码、patch 或设备；未运行 CI；未在 Panther X2 实机执行任何操作。

## 已验证的单核执行事实

1. `rknpu_job_next()` 在 `irq_lock` 下从唯一 todo_list 摘除 job 并发布到唯一 active slot，随后解锁并在锁外调用 `rknpu_job_commit()`。因此 slot/queue 引用不能覆盖锁外 commit 的整个生命周期；timeout/recovery 可能在锁外 commit 期间摘除 slot，dispatch 必须有独立 local ref。
2. RK3566 PC 分段续交由 IRQ 路径中的 `rknpu_job_done()` 调用 `rknpu_job_subcore_commit()` 完成。它仍属于单 core 的同一 active job 生命周期，不代表多核并发。freeze 后的 `synchronize_irq()` 必须等待当前 IRQ handler 内的续交路径完全退出。
3. `rknpu_job_done()` 的最终完成路径在 `irq_lock` 下清 active slot，随后在锁外更新 job 完成状态、释放 IOMMU 引用、signal fence、唤醒 waiter/安排异步 cleanup，并调用 `rknpu_job_next()`。最终终结必须与 abort/recovery 争夺唯一 terminal ownership，不能依靠单纯的 slot detach。
4. IRQ handler 在 `irq_lock` 下读取 active slot 指针，解锁后继续读取/写入 job 并调用完成路径。当前 upstream 没有 IRQ-local 对象引用；A3a freeze/synchronize_irq 解决的是 freeze 期间阻止/排空 IRQ，不等同于完整 job memory lifetime 保护。
5. `rknpu_job_timeout_clean()` 当前在锁外读取 active slot 指针及时间戳；随后 reset，再在锁内摘除 active/queue 节点，最后安排 cleanup work。锁外裸指针读取与后续工作需要 timeout-local 引用；queued job 也需在锁内取得引用后才能解锁使用。
6. `rknpu_job_wait()` 在等待返回后仍读取 `last_task`、`int_status`、`flags`、`hw_elapse_time` 等字段；同步 submit 之后还读取 `job->ret` 并执行 cleanup/abort。因此 timeout-clean 不能把同步 job 直接交给 cleanup worker 并提前 free。
7. `rknpu_job_done()` 对 PC 分段任务可能在 IRQ 内再次提交 task。该路径在当前 IRQ handler 返回前结束；单 IRQ 的 `synchronize_irq(npu_irq)` 是 recovery drain 的必要边界，但仍需 IRQ-local ref 保护正常运行期间可能发生的 detach/abort 竞争。

## A3a patch 0005 的单核化清理点

初始审计发现的项目自定义多 IRQ 跟踪已在 2026-12-15 后续提交中清理：

- 设备状态现为单一 `npu_irq`、单一 `npu_irq_registered`。
- recovery begin 仅执行一次 `synchronize_irq(npu_irq)`。
- recovery finish 仅唤醒 `subcore_datas[0].job_done_wq`。
- 未使用的 `RKNPU_RECOVERY_RESTORING_IOMMU` 已删除。
- `rknpu_job_next()` 同时保留 legacy `soft_reseting` gate 与 recovery state gate，避免尚未接入新 recovery API 的旧 reset 路径在 reset 期间重新 dispatch。

这些是 patch 内容层面的修改；完整 patch apply 和 CI 仍待实际运行结果确认。

保留 upstream 原生 `RKNPU_MAX_CORES`、`subcore_datas[]` 等通用结构；本次只移除项目新增且 RK3566 不需要的多 IRQ 管理抽象，不做全树重构。

## Patch / CI 输入链核查

- 当前 workflow：`.github/workflows/test-rknpu-nb-6.1.194.yml`
- 固定源码 checkout 后依次 apply patch 0001–0005；之后单独检查并 apply 0006，再运行 A2a source transformations。
- workflow 对 0005 的静态断言目前直接要求 `synchronize_irq(rknpu_dev->irq_nums[i])` 与 `irq_registered[i] = true`。单核化 patch 后必须同步改为单 IRQ 断言，否则 CI 会因旧断言失败。
- 0006 的 schedule/header 仍通过独立 Python transformation 完成部分 A2a 修改；这与 0005 的 patch 内容不是同一生成路径。
- 当前仓库没有发现 0005 的源文件模板生成器；因此修改 0005 应以完整 patch 内容为版本化输入，规范重生成/核对 hunk，并同步更新 workflow 断言。不能只改 workflow 断言而保留多 IRQ patch 代码。
- workflow 还会应用 0007；后续全链验证必须覆盖 0001–0007 和 A2a transformations，不能只对 0005 做孤立 apply 验证。

## 当前状态

### 已验证
- 固定 upstream 的 job dispatch、IRQ、PC continuation、completion、timeout-clean、sync wait/submit 路径已完成只读核对。
- 当前 0005 的多 IRQ 项目扩展与 workflow 中依赖这些扩展的静态断言均已定位。
- 当前 workflow 的 patch 顺序及 A2a transformation 位置已定位。

### 未验证
- 单 IRQ patch 改写后的完整 patch stack apply。
- 单核化后 A3a freeze/drain 与 IRQ handler 的静态检查。
- 引用计数完整实现及其编译结果。
- runtime reset / IOMMU restore / timeout recovery 行为。

### 明确不做
- 不在实机加载模块、运行推理、复位或重启。
- 不恢复多核/多 SoC 通用支持。
- 不把 CI 编译通过等同于运行时生命周期安全。
- 当前只承诺 DRM GEM 路径；DMA_HEAP 继续排除，直到取得完整 mem object 创建/销毁实现。

## 下一步

1. 取得 patch 0001–0007 全序列 apply/static validation 的实际运行结果，优先排除 0005/0006/0007 与 A2a transformation 的上下文冲突。
2. 全序列验证通过后，再完成 B2 生命周期实现：所有 queue/slot、IRQ、dispatch、timeout、cleanup-work、submitter 指针发布点一次性配齐引用获取、转移和释放；终结资源所有权与对象内存生命周期分离。


## 2026-12-15 后续实施记录：0005 单 IRQ 化

本轮已实际修改 patch 0005 和 CI workflow，并同步调整 patch 0006 的上下文：

- `struct rknpu_device` 的项目新增 IRQ 跟踪从 `irq_nums[] / irq_registered[]` 收敛为 `npu_irq / npu_irq_registered`。
- recovery begin 只对已登记的 `npu_irq` 调用一次 `synchronize_irq()`。
- recovery finish 只唤醒 `subcore_datas[0].job_done_wq`。
- 删除未使用的 `RKNPU_RECOVERY_RESTORING_IOMMU`。
- workflow 对 patch 0005 使用 `git apply --recount --check` / `git apply --recount`，并增加单 IRQ字段、单次同步、core 0 waiter 及旧多 IRQ状态不存在的断言。
- patch 0006 的设备头文件与 recovery wait 上下文已同步改为单 IRQ字段及单次同步调用，避免 A2a patch 仍依赖旧数组。

相关提交：
- `453fd4067f99234929d7f02fd663cd033a0ff2d2` — patch 0005 单 IRQ化。
- `d91758529169669a517d22711dcd1c9ac27e8e04` — workflow 单 IRQ静态断言。
- `182e6c412ace432d636395245c88409bfb2c3346` — patch 0005 diff summary 修正。
- `ddde3f104520fdbe0a387531fe41c2b8645254ea` — patch 0006 上下文同步。

### 验证状态更新

已完成静态内容复核：patch 0005 的新增行不再包含 IRQ 数组或 RESTORING 状态；recovery begin/finish 已是单 IRQ语义；patch 0006 上下文已对齐。

尚未完成真实 patch apply 验证。当前执行环境无法解析 GitHub 主机名，且按上述 workflow commit 查询未返回对应 Actions run。因此不能把 patch 0001–0007 全序列 apply 或 CI 构建标记为通过。workflow 已具备后续验证断言；在拿到实际运行结果前，patch 链兼容性仍标记为未验证。

下一步应优先取得 workflow 对 0001–0007 全序列的实际 apply 结果；若 0006/0007 或 A2a transformation 暴露上下文问题，先修补链，不进入 B2 kref 行为实现。


补充审计：单核化时发现 `rknpu_job_next()` 若只检查 recovery_state，会绕过 legacy `rknpu_soft_reset()` 使用的 `soft_reseting` 门闩。已将两者并列保留，并在 workflow 加入静态断言。对应提交：`bd1f1899320704f827bf2fb83b14249f5965f407`（patch）及 `75257db9c7f29bbbabbf707394a749c94fbf208e`（workflow）。


## A2a schedule transformation 单核化

进一步审计发现，A2a 的 `apply-a2a-schedule.py` 仍然在新增 schedule 事务中保留了多核 core selector 与 `config->num_irqs` 循环。已将生成后的 RK3566 schedule 事务收敛为：

- AUTO core mask 固定解析为 `RKNPU_CORE0_MASK`。
- 唯一队列为 `subcore_datas[0].todo_list`，唯一 queue node 为 `job->head[0]`。
- 仅更新 core 0 的 task accounting。
- 仅调用 `rknpu_job_next(rknpu_dev, 0)`。
- 删除生成结果中不再使用的 `rknpu_schedule_core_index()` 静态 helper。
- 保留 schedule_inflight admission、IOMMU get 后第二次 READY 检查、one-shot `iommu_ref_held` 及 copyback/completion 语义。

同步在 workflow 的 A2a validation 增加 core 0 queue/dispatch 断言，并检查旧 core selector 不再残留。

提交：
- `19ee55821a4d0040794940d58f078435959e6308` — A2a schedule transformation 单核化。
- `4c441d997eebdeb14c2b7c907889d655150a30d8` — workflow 单核 schedule assertions。

该提交已触发 GitHub Actions：Run #119 / ID `49562108520`，当前查询状态为 pending，尚无 job 结果。故单核 transformation 的实际运行、全序列 patch apply 仍未标记通过。
