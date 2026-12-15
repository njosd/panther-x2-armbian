# Panther X2 RK3566：RKNPU 任务超时与 soft reset 源码路径审查（2026-12-15）

## 1. 审查范围

本次只读审查固定的 RKNPU 外置模块源码快照：

- Repository：`w568w/rknpu-module`
- Commit：`a8792fe6b633f90cf2c6808267cac327537ab4cf`
- Driver version：项目实机报告记录为 `0.9.8`
- `src/rknpu_drv.c` Git blob：`81593d703e2aa54b9200adb2b3181c2cc556ca87`
- `src/rknpu_job.c` Git blob：`7da841c6dbecd29f8d97a91ab6a8b00673844231`
- `src/rknpu_reset.c` Git blob：`65142368c9fd838b979c19057bda0242a4fd1dad`
- `src/rknpu_drv.c:rknpu_register_irq()` 使用 `IRQF_SHARED` 注册 NPU IRQ。
- `src/rknpu_iommu.c` Git blob：`3da836cff7e5d2d21c499a61391482dc334f5a68`

这是该项目此前采用的 0.9.8 源码快照。第 2 节已通过 CI 构建日志、Debian 包哈希及实机模块哈希闭环确认实机模块来源；以下 job/reset 控制流可映射到实机模块。`rknpu_drv.c` 中仍需考虑构建时记录的 NB 6.1 兼容修改。

没有在设备上运行命令、没有加载/卸载模块、没有写寄存器或执行 reset，也没有修改系统。

## 2. 实机加载模块身份核对（2026-12-15）

用户在 Panther X2 当前运行系统执行只读 `modinfo` 与 SHA256 检查：

- Module path：`/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu/rknpu.ko`
- `version=0.9.8`
- `srcversion=C2AFBB4F27E79FFF3335C28`
- `vermagic=6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`
- SHA256：`3c6b8b749e4cf34f01d25f8cd2ebc2af863109314b1265d3e3974d0430d45f09`

### 身份判断：构建来源已闭环

进一步回溯仓库历史构建记录，已找到与实机模块哈希完全对应的构建链：

- 2026-12-14 模块构建 workflow run：`49214553767`，job `151401824581`，成功完成。
- job 日志明确记录 checkout 到 RKNPU 源码 commit：`a8792fe6b633f90cf2c6808267cac327537ab4cf`。
- 构建前应用两项仓库补丁：
  - `patches/rknpu/0001-disable-devfreq-for-nb-6.1.patch`
  - `patches/rknpu/0002-fix-linux-6.1-hrtimer-platform-remove.patch`
- 同一构建步骤还执行 `MODULE_IMPORT_NS("DMA_BUF")` → `MODULE_IMPORT_NS(DMA_BUF)` 的 Linux 6.1 兼容修改，以及 `scripts/rknpu/apply-nb-6.1-gem-compat.py` 中 5 项 GEM/VMA 兼容替换。
- workflow 构建 Debian 包 `panther-x2-rknpu_0.9.8+nb6.1.194-1_arm64.deb`，SHA256：`934fb25eb7c7fabfe882609122bc8bcdad77ecc337e2052fa680ba2d36d60ed7`。
- 2026-12-14 实机报告记录该包内 `rknpu.ko` SHA256：`3c6b8b749e4cf34f01d25f8cd2ebc2af863109314b1265d3e3974d0430d45f09`。
- 2026-12-15 用户现场重新计算的当前模块 SHA256 与该值完全一致。
- 后续 TF image packaging workflow run `49214978535` 下载并校验了同一 Debian 包 SHA256；实机安装记录也指向该包。

因此，**实机当前模块已确认来自固定源码 commit 加上述构建兼容修改的构建产物**。`rknpu_job.c` 与 `rknpu_reset.c` 的超时、abort、IRQ 和 reset 控制流审查可映射到实机模块；`rknpu_drv.c` 同时需考虑上述局部兼容修改。 `srcversion=C2AFBB4F27E79FFF3335C28` 作为额外二进制指纹保存，不将其误当作 Git commit SHA。
## 3. 历史失败日志与参数含义

2026-12-14 失败记录包含：

- `rknn_init()=0`
- `rknn_inputs_set()=0`
- `rknn_run()=-1` / failed submit
- 等待约 6.2 秒后超时
- `failed to wait job` 的参数日志中 `flags=0x5`、`task counter=0`
- timeout 诊断中 core IRQ status 与 raw status 均为 0，required mask 为 `0x300`
- 随后出现 `soft reset, num: 2`

在固定源码 `src/include/rknpu_ioctl.h` 中：

- `RKNPU_JOB_PC = 1 << 0`
- `RKNPU_JOB_NONBLOCK = 1 << 1`
- `RKNPU_JOB_PINGPONG = 1 << 2`

因此参数 `flags=0x5` 对应 `RKNPU_JOB_PC | RKNPU_JOB_PINGPONG`，不是 NONBLOCK。按该源码，任务走同步等待分支：`rknpu_job_schedule()` → `rknpu_job_wait()`；等待失败后进入 `rknpu_job_abort()`。

`task counter=0` 与 IRQ status/raw status=0 是超时快照，说明当时没有读到所需的任务计数/完成状态；它们本身不能区分任务未真正启动、硬件停滞、状态寄存器异常或中断路径异常。

## 4. 固定源码中的超时与中止流程

### 4.1 提交与等待

`rknpu_job_subcore_commit_pc()` 依次准备任务命令地址、数据量、IRQ mask，清中断状态，写入 PC task control 和 DMA base address，随后对 PC op enable 做一次置 1/清 0 操作。

同步路径随后在 `rknpu_job_wait()` 中等待：

`job_done_wq` 的唤醒条件为 `RKNPU_JOB_DONE` 或 `soft_reseting`。超时后读取 PC task status 的 task counter 并输出 `failed to wait job`。

### 4.2 超时后的 abort

`rknpu_job_abort()` 的顺序为：

1. `rknpu_iommu_domain_put()`；
2. sleep 100 ms；
3. 在 `irq_lock` 下检查各 subcore 的当前 job；
4. 仅当 `subcore_data->job == job` 且 `job->irq_entry[i] == false` 时，清除当前 job 指针并扣减 task count；
5. 若 `job->ret == -ETIMEDOUT`，读取 IRQ status/raw status/task counter 并调用 `rknpu_soft_reset()`；
6. 清理并释放 job 对象。

### 4.3 IRQ 异常分支的条件性风险

`rknpu_irq_handler()` 在读取并验证 IRQ status **之前**就将 `job->irq_entry[core_index]` 设为 true。

如果 handler 进入后发现 `rknpu_fuzz_status(status) != job->int_mask[core_index]`，它只记录 `invalid irq status`、清中断并返回，不调用 `rknpu_job_done()`。

这种情况下，后续 `rknpu_job_abort()` 因 `irq_entry=true` 不会清除 `subcore_data->job` 指针，却仍会在末尾释放 job 对象。按静态控制流，这存在留下悬空 job 指针的风险。

进一步核对 `src/rknpu_drv.c:rknpu_register_irq()`，该驱动通过 `devm_request_irq(..., IRQF_SHARED, ...)` 注册 NPU IRQ。结合 Panther 实机已观察到 IRQ line 30 同时列出 `fde4b000.iommu` 与 `fde40000.npu`，如果共享线由 IOMMU 侧事件触发，NPU handler 也可能被调用；当 NPU 当前任务仍挂在 `subcore_data->job` 时，handler 会先设置 `irq_entry=true`，再读到 NPU status=0 并走 `invalid irq status` 返回分支。随后 timeout abort 就可能不清除该 job 指针。这使“共享 IRQ 误入 NPU handler → invalid status → timeout cleanup 保留 job 指针”的路径成为值得优先核实的具体假设。

**证据边界：** 目前 2026-12-14 失败摘要只保留 timeout 时读到的 status/raw status=0，没有确认同一任务是否实际打印过 `invalid irq status`，也没有证明当时 IRQ 由 IOMMU 侧触发。因此这仍是有源码与共享 IRQ 拓扑支持的条件性风险，不是已确认的实机根因。

**补充核对：** Linux 对共享 IRQ 会调用该 IRQ line 上注册的各个 handler；本驱动在 6.1.194 构建分支同样以 `IRQF_SHARED` 注册。Panther 实机 IRQ 30 同时列出 IOMMU 与 NPU。因此，如果 IOMMU 侧事件使 IRQ 30 触发，而 NPU 当前有活动 job，NPU handler 会进入上述逻辑。该拓扑和注册方式支持这条路径的可达性，但不能证明历史故障时确实发生过 IOMMU IRQ。

### 4.3.1 RK3566 配置缩小了问题范围

固定源码中的 `rk356x_rknpu_config` 明确设置：

- `num_irqs = ARRAY_SIZE(rknpu_irqs) = 1`；
- `core_mask = 0x1`；
- 仅注册 `npu_irq` 对应的 core0 handler；
- `state_init = NULL)。

因此 Panther X2 的 RK3566 不是 RK3588 那种多 NPU core IRQ 场景。本次风险集中在单一 core0 的 `subcore_data->job` 与 `irq_entry[0]`，不需要引入多核 job 同步才能成立。

### 4.4 同步超时路径为何会留下该风险

- 历史 `flags=0x5` 是 `RKNPU_JOB_PC | RKNPU_JOB_PINGPONG`，不含 `RKNPU_JOB_NONBLOCK`，所以走同步提交/等待/abort 分支。
- `rknpu_job_timeout_clean()` 中会跨所有 core 清除 job slot 和 todo-list 的保护逻辑，只在 NONBLOCK 分支被调用；本次同步失败路径不会经过它。
- 同步路径的 `rknpu_job_abort()` 只在 `irq_entry[i] == false` 时清除对应 `subcore_data->job`，没有跨 core 的兜底清理。
- `job` 由 `kzalloc` 分配，故 `irq_entry[]` 初始为 false；在该源码中，IRQ handler 将其置 true，而 invalid-status 分支没有将其恢复为 false。
- 如果该标志被共享 IRQ 的无关事件置 true，timeout abort 会跳过 slot 清理，却继续释放 job。task count 也不会在该条件下扣减。

因此，`flags=0x5` 与该风险路径相符；但历史摘要没有 invalid-status 日志，仍不能证明触发。



## 5. soft reset 实现审查

固定源码 `src/rknpu_reset.c:rknpu_soft_reset()` 的流程：

1. 若 `bypass_soft_reset` 为真，直接跳过 reset 并返回 0。
2. 使用 `mutex_trylock(reset_lock)`；若获取失败，直接返回 0，不等待、不执行 reset。
3. 设置 `soft_reseting=true`，sleep 100 ms，并唤醒各 subcore 的等待队列。
4. 逐项 assert reset controls，延迟 10 µs，再逐项 deassert，延迟 10 µs。
5. 若 assert/deassert 汇总返回错误，记录错误、解锁并返回；此错误分支没有将 `soft_reseting` 恢复为 false。
6. 若 IOMMU enabled，获取当前 domain，执行 `iommu_detach_device()` 与 `iommu_attach_device()`；两个返回值都未检查。
7. 将 `soft_reseting=false`。
8. 若配置提供 `state_init` callback，则调用该 callback。
9. 解锁并返回 0。

对 RK356x 配置，`rk356x_rknpu_config.state_init = NULL`。因此该配置在 reset 后不会执行额外的芯片特定 state_init callback。

### 5.1 reset 不负责清理软件 job 状态

在 `rknpu_soft_reset()` 中，reset 成功路径执行硬件 reset control 和 IOMMU detach/attach，但没有清理：

- `subcore_data->job`；
- 各 core 的 `todo_list`；
- `subcore_data->task_num`；
- 当前 job 的 `irq_entry[]`。

所以即使硬件 reset assert/deassert 成功，也不能自动修复 abort 已遗留的悬空 job slot。若 reset assert/deassert 失败，代码还会在 `soft_reseting=true` 时直接返回；后续 `rknpu_job_next()` 会持续因该标志而拒绝派发任务。另一个分支是 reset mutex trylock 失败时返回 0，但没有执行 reset。

这说明“日志出现 soft reset”与“硬件复位成功、IOMMU 重新连接、软件队列恢复”是四个不同层次，不能合并成一个成功结论。

### 5.2 已确认的静态弱点

| 静态行为 | 影响 | 当前证据 |
|---|---|---|
| reset mutex trylock 失败即返回 0 | 调用者可能收到“成功”但实际没有执行 reset | 源码已确认；实机是否发生未知 |
| assert/deassert 失败分支未清 `soft_reseting` | 后续 `rknpu_job_next()` 会因该标志保持 true 而拒绝调度新任务 | 源码已确认；实机是否发生未知 |
| IOMMU detach/attach 返回值未检查 | reset 函数仍可能报告成功，但 IOMMU 重新连接失败未被上报 | 源码已确认；实机是否发生未知 |
| RK356x `state_init=NULL` | reset 后没有额外 SoC-specific driver state re-init | 源码已确认；硬件是否需要额外初始化未知 |

日志中的 `soft reset, num: 2` 是进入 reset 流程后、执行 assert/deassert 前打印的 reset-control 数量。该行本身不能证明 assert/deassert 成功，更不能证明 IOMMU detach/attach 成功或 reset 后 NPU 已可重新运行。

## 6. 与 2026-12-15 成功实验的关系

12-15 两组成功证据分别验证：

- 同一 Context 连续推理；
- C1 正常销毁后，C2 在同一进程重新初始化并推理。

这两组实验都没有触发 timeout/soft reset 分支。它们证明正常任务完成后的 Runtime/Context 生命周期可以工作，但没有覆盖本报告中的 timeout cleanup、IRQ invalid-status 或 soft-reset 错误路径。

因此，成功实验不能证明 soft reset 已修复；历史 timeout 也不能简单归因于 Context destroy/re-init。

## 7. 当前证据状态与后续安排

用户确认 2026-12-14 原始日志是在 `/tmp` 下执行，设备检索 `/opt/panther-npu-test` 与 `/tmp/panther-npu-evidence` 无残留结果。原始失败日志视为不可恢复，不再要求重复检索。

当前结论：

1. 实机模块来源已闭环，源码 job/reset 路径可映射到当前模块。
2. 共享 IRQ → NPU handler 误入 → `irq_entry=true` → invalid-status return → timeout abort 跳过 job slot 清理 → 释放 job，是源码中可达的条件性 UAF/调度阻塞风险。
3. reset 路径不清理软件 job slot / todo-list / task count；硬件 reset 本身无法保证修复该软件状态。
4. 历史 `flags=0x5` 走同步 abort 路径，不会调用 NONBLOCK 专用的 `rknpu_job_timeout_clean()` 跨 core 清理逻辑。
5. 历史是否实际触发该分支仍未知；不得把源码可达性写成已证实根因。

不为补齐历史日志而复现故障。本阶段不运行推理、不主动触发 reset、不卸载/重载模块、不改 IOMMU、时钟、电源、DTB 或内核。后续若研究驱动修复，先形成最小补丁设计和静态验证，不直接在实机试错。

本阶段不提出新的 NPU 推理测试。后续任何可能触发任务超时的实验都必须有明确假设、停止条件，并另行取得用户授权。
