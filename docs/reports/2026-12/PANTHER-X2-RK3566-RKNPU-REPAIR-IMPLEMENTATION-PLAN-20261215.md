# Panther X2 RK3566 RKNPU 故障修复实施计划

- 日期：2026-12-15
- 目标设备：Panther X2 / RK3566
- 当前测试系统：Armbian Ubuntu 24.04 arm64，Linux 6.1.194-legacy-rockchip64（SU08G TF）
- 当前驱动：RKNPU 0.9.8
- Runtime：RKNN Runtime/API 2.3.2
- 上游驱动快照：`w568w/rknpu-module`，commit `a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 文档状态：实施计划；A1 patch 0004 已通过 strict apply/kernel/module/modpost（run 49513911309）；A2/A3 联合恢复与生命周期设计已细化，代码补丁尚未制作
- 最高原则：逐项实施、逐项验证、逐项记录；不在当前实机上试错

## 1. 目标与边界

针对 RK3566 单核 RKNPU 在任务 timeout、IRQ 异常分支、abort 清理和 soft reset 后可能遗留软件状态的问题，形成一套可审查、可重复构建、可回退的驱动修复补丁包。

本计划的目标不是证明历史故障一定由某一条路径造成，而是修复已由固定源码确认的生命周期缺陷，并通过离线静态检查、构建和隔离环境测试逐层验收。

### 不在本轮范围

- 不重新调查已归档的 Project B / 6.12.81 GMAC/PHY 网络问题。
- 不修改 Project A 的 6.18 内核 bring-up 路线。
- 不恢复当前 NB 6.1 构建中有意禁用的 devfreq。
- 不在本轮顺带修改 NPU 时钟、SCMI、供电域、DTB、IOMMU 地址宽度或内核配置；除非后续证据表明它们是修复的必要依赖，并先单独评审。
- 不在实机上制造 timeout、强制 reset、卸载/重载模块或替换当前模块。
- 不把正常推理成功、Context 重建成功或出现 reset 日志当作 timeout 恢复已通过。

## 2. 当前基线与证据

### 2.1 已验证

1. 当前实机模块身份闭环：
   - 模块路径：`/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu/rknpu.ko`
   - 版本：`0.9.8`
   - SHA256：`3c6b8b749e4cf34f01d25f8cd2ebc2af863109314b1265d3e3974d0430d45f09`
   - 对应 CI 构建 workflow run `49214553767`，job `151401824581`，源码 commit 为上述固定快照；构建兼容修改和 Debian 包哈希见源码审查报告。
2. RK3566 配置为单 IRQ / 单 core：
   - `num_irqs=1`
   - `core_mask=0x1`
   - 仅注册 core0 的 NPU IRQ handler
   - `state_init=NULL`
3. 驱动通过 `IRQF_SHARED` 注册 NPU IRQ；实机 IRQ 30 同时列出 IOMMU 与 NPU。
4. IRQ handler 在验证中断状态前设置 `job->irq_entry[0]=true)；invalid-status 分支清中断后返回，没有恢复该标志，也不调用正常 job completion。
5. 同步 timeout 的 abort 仅在 `irq_entry[0]==false) 时清除当前 job slot；但无论是否清除 slot，后续仍会释放 job 对象。
6. NONBLOCK 路径的 `rknpu_job_timeout_clean()` 具有额外清理逻辑；历史 `flags=0x5) 是 `RKNPU_JOB_PC | RKNPU_JOB_PINGPONG`，不含 NONBLOCK，因此历史路径走同步 wait/abort。
7. `rknpu_soft_reset()` 不清理 job slot、todo-list、task count 或 job 的 irq_entry 状态。
8. reset mutex trylock 失败会直接返回 0；assert/deassert 错误路径未恢复 `soft_reseting=false`；Linux 6.1 的 iommu_detach_device() 返回 void（无返回值可检查），iommu_attach_device() 返回 int 但当前未检查；恢复时须检查 attach 错误并核验 domain 状态。
9. 12-15 两次独立运行共 4/4 轮同 Context 推理成功；另一次 B1 Context destroy→re-init 两轮均成功。测试使用 DRM NULL shim，且没有触发 timeout/reset 路径。

### 2.2 尚未证明 / 必须保留的证据边界

- 历史失败时是否真的发生过 IOMMU 侧共享 IRQ 误入 NPU handler，未知。
- 历史失败时是否打印过 `invalid irq status`，原始 /tmp 日志不可恢复，未知。
- 因而“共享 IRQ 误入→irq_entry 被置位→abort 跳过 slot 清理→释放 job”是源码与 IRQ 拓扑支持的可达风险路径，不是已证实的历史故障根因。
- 正常推理成功不覆盖 timeout、invalid IRQ、abort 或 reset 失败路径。
- 无 shim 的 RKNN Runtime DRM 初始化行为未验证；本修复计划不把该 Runtime ABI 问题混入 RKNPU timeout 补丁。
- IOMMU 页表 root 物理地址范围、DRM warning 因果关系、MMIO region warning 因果关系仍未确认。

## 3. 修复总原则

1. **单一状态所有权**：明确 job slot、task count、todo-list、irq_entry 与 job 对象分别由谁、在什么锁下修改。
2. **一次性终结**：一个 job 只能进入一次终结/释放路径；IRQ completion、timeout abort、reset recovery 不得重复释放或留下悬空引用。
3. **先阻止错误状态，再做恢复**：IRQ handler 不得因无关共享 IRQ 将当前 job 标记为已进入有效 completion；timeout 清理不得以一个未验证的 IRQ 标志跳过必要清理。
4. **硬件复位与软件恢复分离**：reset 函数必须明确报告硬件 reset、IOMMU reattach、软件状态重建各自结果；不得以日志或无条件 0 返回伪装成功。
5. **错误路径闭合**：所有失败出口恢复锁、状态标志、引用计数和等待队列；失败时设备进入明确的不可调度/需重新初始化状态，而不是半恢复状态。
6. **兼容 RK3566 实际配置**：本轮按单 core / 单 IRQ 实现和验收，不引入 RK3588 多核假设；同时避免写死成无法安全扩展的接口。
7. **不扩大修复范围**：先处理 A1，再 A2，再 A3，再 A4；每项独立提交、独立构建检查。发现前项必须改变后项设计时，暂停并更新计划。

## 4. 分项修复工作包

### A1 — IRQ handler 有效性判定与 irq_entry 生命周期

**问题：** `rknpu_irq_handler()` 在确认 IRQ status 属于当前 NPU job 之前设置 `irq_entry[core_index]=true`；invalid-status 分支没有清除此标志。

**修复目标：**
- 只有确认 status 与当前 job 的有效中断掩码匹配后，才允许将当前 job 标记为进入有效 IRQ completion 路径。
- 对共享 IRQ 的无关中断，应返回正确的 IRQ handled 状态，并保持当前 job 的状态、计数和引用不变。
- 对有效中断，确保状态标记、锁保护和 job 生命周期之间不存在竞态窗口。

**主要审查位置：**
- `src/rknpu_job.c:rknpu_irq_handler()`
- `src/rknpu_drv.c:rknpu_register_irq()`
- job 状态结构及 IRQ 锁的定义/使用点

**实施前必须回答：**
1. status 读取、清除和有效性判断的硬件顺序要求是什么？
2. 判断期间 job 指针如何保持有效？是否必须在 `irq_lock` 下读取/标记？
3. 共享 IRQ 返回 `IRQ_NONE` 与设备中断清除之间如何避免误清其他设备状态？
4. 有效 IRQ 与 timeout 同时发生时，谁赢得 job 终结权？

**验收：**
- 静态检查：无效/无关 IRQ 不修改当前 job 的 `irq_entry`、job slot 和 task count。
- 静态检查：有效 IRQ 的状态迁移在锁保护下完整且只有一次。
- 构建：目标 NB 6.1.194 环境模块编译成功；`git diff --check` 通过。
- 可用的隔离测试：模拟/注入无关共享 IRQ 不得误完成任务；有效 IRQ 仍可完成任务。
- 未完成隔离测试前，不得标记 A1 完成。

**状态：** PATCH APPLY PASS / STRICT BUILD PASS（run 49513911309；artifact digest 见 A1/A2-A3 联合设计报告）。尚未完成隔离运行时与实机 IRQ 行为验证。

### A2 — 同步 timeout abort 的 job slot / task count / job 生命周期清理

**问题：** 同步 `rknpu_job_abort()` 在 `irq_entry[i]==true` 时跳过 job slot 清理，但仍可能释放 job；同步路径没有 NONBLOCK 专用清理函数的跨 core 兜底处理。

**修复目标：**
- timeout abort 必须与 IRQ completion 竞争同一套 job 终结协议。
- 在释放 job 前，确保所有可见 job slot、队列节点、task count 和异步引用均已解除或安全转移。
- 不允许用单一 `irq_entry` 布尔值作为跳过清理的充分条件。
- 清理动作必须幂等；重复 abort / IRQ race 不会 double free、重复扣减 task count 或遗留 dangling pointer。

**主要审查位置：**
- `src/rknpu_job.c:rknpu_job_abort()`
- `src/rknpu_job.c:rknpu_job_timeout_clean()`
- `src/rknpu_job.c:rknpu_job_done()`
- job 分配、提交、队列推进和释放函数

**实施前必须回答：**
1. job 对象是否需要 refcount / completion ownership / 明确状态枚举？
2. 哪个锁串行化 IRQ completion 与 timeout abort 的终结权？
3. `todo_list`、`subcore_data->job` 和 `task_num` 是否必须在同一临界区一致更新？
4. abort 过程中若硬件仍可能访问 job 所引用的 DMA/IOMMU 映射，何时才允许释放？
5. 现有 NONBLOCK 清理能否抽取为共享 helper，避免两套清理语义漂移？

**验收：**
- 静态状态表覆盖正常完成、timeout、无效 IRQ 后 timeout、IRQ/timeout 并发、重复 abort。
- 每条路径均证明 job 仅释放一次、slot 清空、task count 精确归零/递减、队列无悬挂节点。
- 构建及静态检查通过。
- 隔离测试覆盖 timeout 与 IRQ race；不得在当前常驻实机上制造故障。
- 未通过生命周期审查前，不得进入实机模块替换。

**状态：** SOURCE AUDIT COMPLETE — DESIGN IN PROGRESS；已确认 core index 遍历错误、todo_list/task_num 清理不完整、IOMMU domain ref acquire/release 不配对风险、100ms sleep 不能代替 IRQ quiescence；详见 A2 审计报告。尚未制作 patch。

### A3 — soft reset 的硬件结果、软件状态与失败回滚

**问题：** `rknpu_soft_reset()` 可能在未执行 reset 时返回 0；reset assert/deassert 失败后 `soft_reseting` 可能保持 true；IOMMU detach/attach 错误被忽略；reset 不清理软件 job 状态。

**修复目标：**
- 区分“跳过 reset”“reset mutex 忙”“硬件 assert/deassert 失败”“IOMMU detach/attach 失败”“软件状态恢复失败”。
- 每个失败出口都必须释放锁并恢复或明确冻结状态；不能让调用者把未执行的 reset 当成功。
- 只有确认硬件处于安全状态、旧 job 已终结、IOMMU 状态可用后，才允许恢复调度。
- reset 不应在没有完成 A2 的 job 生命周期清理设计前自行粗暴清空指针；必须与 A2 共用同一状态所有权协议。
- RK3566 `state_init=NULL` 的含义需要单独判断，不擅自补入未经硬件依据的寄存器重初始化序列。

**主要审查位置：**
- `src/rknpu_reset.c:rknpu_soft_reset()`
- reset controls 获取/释放路径
- `soft_reseting` 所有读写点
- IOMMU domain detach/attach 与错误回滚路径
- 调用 reset 的 abort / suspend / remove 等路径

**实施前必须回答：**
1. reset mutex 忙时应等待、返回明确错误，还是排队执行？如何避免死锁？
2. assert 成功但 deassert 失败时，设备应进入何种隔离状态？
3. IOMMU detach 成功而 attach 失败时，如何阻止 DMA 和新 job？
4. 软件 job 清理由 A2 完成还是 reset recovery 完成？必须只有一个所有者。
5. reset 失败后用户态 ioctl / Runtime 应收到何种稳定错误？

**验收：**
- 对每个 reset 失败点建立故障注入矩阵。
- 每个出口验证 mutex、`soft_reseting`、IOMMU attach 状态和调度门控。
- 日志分别报告请求、实际执行、硬件结果、IOMMU 结果与恢复结果。
- 构建和静态检查通过；隔离环境验证各失败出口。
- 未通过故障回滚审查前，不得在当前实机执行 reset 测试。

**状态：** NOT STARTED

### A4 — 同步 / NONBLOCK timeout 清理统一与跨路径一致性

**问题：** 同步 abort 与 NONBLOCK timeout clean 的清理能力和语义不同，存在一条路径清理不完整、另一条路径清理更全面的维护风险。

**修复目标：**
- 在 A2 明确 job 终结协议后，抽取共用的安全清理原语。
- 同步和 NONBLOCK 路径只保留必要的策略差异，不重复实现 job slot、todo-list、task count、引用和 DMA/IOMMU 生命周期清理。
- 明确调用者上下文（IRQ/worker/process）、可睡眠约束和锁顺序；不能从 hard IRQ 调用可能睡眠的清理。
- 避免对正在运行的硬件任务过早释放 DMA/IOMMU 资源。

**主要审查位置：**
- `src/rknpu_job.c:rknpu_job_timeout_clean()`
- `src/rknpu_job.c:rknpu_job_abort()`
- `rknpu_job_done()` 与调度/队列推进路径

**实施前必须回答：**
1. 共用 helper 的调用上下文是否允许睡眠？
2. hard IRQ 仅记录/标记，实际清理是否应统一延后到 worker/process context？
3. 两种提交模式在返回值、等待语义和资源持有上有哪些真实差异？
4. 如何保证 reset recovery 与 timeout cleanup 不重复释放资源？

**验收：**
- 同步与 NONBLOCK 两套状态迁移表逐项对照。
- 共享清理原语有明确调用上下文、锁顺序和资源释放条件。
- 构建、静态检查及隔离路径测试通过。
- 完成后复核 A1–A3 没有因抽取 helper 引入新的竞态。

**状态：** NOT STARTED

## 5. 推荐实施顺序与阶段门禁

| 阶段 | 内容 | 进入下一阶段的条件 |
|---|---|---|
| P0 | 固定并复核可重复构建基线 | 唯一补丁应用来源、源码/config/toolchain/patch stack 可追溯，统一 CI 干净构建与产物哈希闭环 |
| A1 | IRQ 有效性判定与 irq_entry 生命周期修复 | 状态迁移与共享 IRQ 语义审查通过，目标配置编译通过 |
| A2 | 同步 timeout abort / job 生命周期修复 | job 终结权、slot、队列、task count、引用和 DMA/IOMMU 生命周期闭合 |
| A3 | soft reset 与失败回滚修复 | reset/IOMMU/调度门控各失败出口有明确安全结果并通过隔离验证 |
| A4 | 同步 / NONBLOCK timeout 清理统一 | 双路径共用清理原语，调用上下文、锁顺序和资源释放条件一致 |
| P5 | 完整补丁栈复核 | 干净源码可按唯一顺序应用，diff/check/build 全通过 |
| P6 | 隔离环境验证 | 不依赖当前常驻实机，覆盖正常/timeout/IRQ/reset 错误路径 |
| P7 | 形成发布候选补丁包 | 补丁、构建产物、测试报告、哈希、回退说明齐全 |
| P8 | 是否在 Panther X2 实机验证 | 另行取得明确授权并评估维护窗口、备份和恢复条件 |
| P9 | 全流程验证与压力测试 | 在 A1–A4、P5、P6 完成后执行；长时间、异常恢复、压力和系统共存测试通过后，才评为正式稳定版候选 |

任何阶段失败都先停在当前阶段修正，不跳过门禁，不把“编译成功”当作运行时正确。

## 6. 每一项的标准交付记录

每完成一个工作项，必须在仓库增加或更新对应记录，至少包含：

- 工作项编号与标题；
- 基线 commit、源文件 blob、当前 patch stack；
- 修改文件、函数和关键代码差异；
- 修复前后状态机/调用顺序；
- 锁、引用计数、job slot、task count、队列与 DMA/IOMMU 生命周期说明；
- 正常路径与每条错误出口；
- `git diff --check`、静态审查、构建日志和测试结果；
- 未覆盖项目与残余风险；
- patch 文件名、SHA256、适用内核/配置；
- 本项状态：NOT STARTED / IN DESIGN / IMPLEMENTED / STATIC PASS / BUILD PASS / ISOLATED TEST PASS / BLOCKED。

只有达到该项预先定义的验收条件，才更新为完成状态。

## 7. 最终补丁包结构（目标）

最终发布候选包建议采用独立目录，不覆盖现有已验证的 NB 6.1 兼容补丁：

```text
patches/rknpu/repair-202612/
  0001-rknpu-fix-shared-irq-validation.patch
  0002-rknpu-fix-sync-timeout-job-lifecycle.patch
  0003-rknpu-fix-soft-reset-state-recovery.patch
  0004-rknpu-unify-timeout-cleanup.patch
  series
  README.md
  SHA256SUMS
  build/
    config-and-toolchain.md
  tests/
    static-review.md
    timeout-irq-race-matrix.md
    reset-failure-matrix.md
    isolated-validation.md
  release/
    CHANGELOG.md
    rollback.md
```

以上是目标结构，不代表文件已经创建或补丁已经存在。实际 patch 名称可在实现后按真实修改调整。

## 8. 与现有构建兼容层的关系

当前模块构建还依赖以下既有适配，不应与本轮修复混淆或意外删除：

- `patches/rknpu/0001-disable-devfreq-for-nb-6.1.patch`
- `patches/rknpu/0002-fix-linux-6.1-hrtimer-platform-remove.patch`
- `MODULE_IMPORT_NS("DMA_BUF")` 的 NB 6.1 兼容修改
- `scripts/rknpu/apply-nb-6.1-gem-compat.py` 的 5 项 GEM/VMA 兼容替换

每次构建都要记录完整 patch stack、上游 commit、内核配置、工具链和产物哈希。新修复补丁应独立编号、独立审查，并验证与既有兼容修改的应用顺序。

## 10. P9 — 全流程验证与压力测试（最终质量门禁）

**执行时机：** 仅在 A1–A4 全部完成、完整补丁栈复核通过、隔离环境验证通过后启动。此阶段不得提前在当前常驻实机上制造故障或进行压力测试。

### 测试范围

1. **驱动基础验证：** 模块加载、platform binding、DRM render node、IOMMU、时钟和供电状态。
2. **RKNN 功能验证：** 模型初始化、输入输出、连续推理、Context destroy/re-init。
3. **异常路径验证：** timeout、共享 IRQ 无效状态、job abort、soft reset、各类失败回滚。
4. **长时间稳定性：** 长时间连续推理、反复初始化/销毁、资源释放与重新分配。
5. **压力测试：** 高负载连续任务、任务交替、内存与 IOMMU 映射资源压力；逐步增加负载，不一次性施加未经评估的极限压力。
6. **恢复能力：** 异常后恢复推理、进程重启；设备重启恢复仅在必要且取得单独授权后进行。
7. **系统共存：** NPU 工作期间观察 CPU、内存、存储、网络和其他常驻服务，确认不会破坏家庭照片中心的基础服务目标。
8. **回归测试：** 重复执行关键用例，确认修复未引入新问题。

### 验收要求

- 无 kernel panic、Oops、UAF、可确认的内存泄漏或不可恢复的任务卡死。
- job slot、task count、todo-list、IRQ 状态和 IOMMU 映射在任务完成/失败后保持一致，无残留引用。
- timeout / reset 失败路径符合设计：能够安全恢复，或明确进入阻止新任务提交的故障状态；不得假报恢复成功。
- 长时间运行与重复测试结果可复现，日志无未解释的错误增长。
- 测试报告记录环境、内核/模块版本、patch stack、模型与输入、负载参数、运行时长、结果、日志和产物 SHA256。
- 发现新问题时停止扩大压力，建立独立问题记录；不得将未知问题标成通过。

### 两类验收不可互相替代

- **修复验收：** 证明 A1–A4 已知缺陷的对应路径按设计工作。
- **稳定性验收：** 通过长时间、重复、压力和系统共存测试，尽可能发现未知问题。

A1–A4 完成不等于项目完成；P9 通过后，才可将补丁栈评为正式稳定版候选。若实机测试仍有阻塞问题，必须记录并修复后重新执行受影响的回归用例。

### 安全与授权边界

- P9 首先在隔离测试环境执行；当前 Panther X2 常驻设备保持不动。
- 在实机进行压力测试前，单独确认测试窗口、服务影响、数据保护、监控与恢复方案，并取得用户明确授权。
- 不默认重启设备、不默认卸载/替换驱动、不默认触发 timeout 或硬件 reset。

## 9. 当前状态与下一项

- 总计划：APPROVED FOR REPOSITORY TRACKING
- 代码修复：A1 候选补丁已制作，等待隔离 CI；A2–A4 尚未开始
- A1：PATCH APPLY PASS / KERNEL BUILD PASS / MODULE + MODPOST PASS（run 49513911309）
- A2：SOURCE AUDIT COMPLETE — JOINT A2/A3 DESIGN REFINED；尚未制作 patch
- A3：SOURCE AUDIT COMPLETE — JOINT DESIGN REFINED；尚未制作 patch
- A4：NOT STARTED
- 当前实机模块：保持不动
- 最终质量门禁：**P9 — 全流程验证与压力测试**，仅在 A1–A4 与隔离验证完成后执行。
- P0：**STATIC INTERFACE AUDIT COMPLETE / NC INTEGRATION NOT IMPLEMENTED**。独立 RKNPU 构建审计仍在进行；正式 NC 同次 Armbian build → ABI export → RKNPU DEB 消费链尚未实现。
  - 静态审计报告：[P0 构建基线静态审计](PANTHER-X2-RKNPU-P0-BUILD-BASELINE-AUDIT-20261215.md)。
  - 已确认源码 commit、NB kernel commit、目标 kernel release、Panther config 和既有两条成功 CI 证据。
  - 进展：当前主验证 workflow 已改为按顺序应用独立 patch 0001/0002/0003，移除内嵌 DMA_BUF 替换；前两次 CI 在 patch 应用阶段失败后，已修正 patch 0003 的上下文。最新 run 49510408061 已通过补丁应用步骤，正在进行后续构建。历史打包 workflow 作为旧构建记录保留。
  - 剩余阻塞点：NC 生产 workflow 尚未实现；ABI 导出/消费和 DEB builder 尚未接入同次 Armbian build；工具链依赖未完全锁定。独立 run 49510408061 已完成 strict kernel + module/modpost success，A1 patch 0004 的 run 49513600030 排队等待并发组释放。
  - P0 静态接口研究已完成；A1 候选补丁已制作并接入隔离 CI。baseline run 49510408061 已完成 strict kernel + module/modpost 成功；A1 run 49513911309 已完成 patch apply、kernel build、module compile 与 strict modpost success。A2 源码审计已完成并形成报告，继续收敛修复设计；当前仅做仓库补丁和隔离 CI，不操作实机。

P0 静态接口研究已足以确定 NC 打包边界，A1–A4 补丁研究/制作现按计划启动；NC 生产集成仍保留为后续 P0 关闭条件。每次只推进一个工作项，并在该项完成后更新本计划与主题 README。


## 11. NC 正式构建入口约束（2026-12-15 补充）

本修复计划的 P0 及后续发布门禁必须服从 NC 目标架构：

1. **当前权威分工（2026-12-18）：** NB 是独立的 Linux 6.1.y 基础软件包原生构建与验证目标；NC 在 NB 已验证能力之上集成 RKNPU。NC 复用 NB 的构建能力，但 NB 不是 NC 内部阶段。
2. **系统构建只走标准 Armbian 生命周期。** Panther X2 board config、kernel/DTS patches、rootfs、kernel packages、image、manifest 和 checksums 由固定版本 Armbian Build Framework 原生流程统一生成。禁止为最终产品另建独立 kernel/image 打包链。
3. **RKNPU 驱动修复以固定 patch series 交付。** 外部模块在 NC 同次 Armbian kernel build 产出的精确 headers、最终 `.config`、`Module.symvers` 和 kernel release 上编译、modpost 并打成 Debian 包；不得依赖另一条独立 kernel rebuild 作为正式 ABI 来源。
4. **独立 RKNPU CI 的定位降为验证工具。** 当前 `test-rknpu-nb-6.1.194.yml` 可用于源码补丁应用、编译和静态检查，但其独立 kernel rebuild 不是 NC 最终构建路径，也不能单独关闭 NC 集成验收。
5. **TF 与 eMMC 是同一交付体系的两种部署/验收目标。** NC 产物需先支持 TF 独立验证，再按授权用于 eMMC 最终交付；不建立不同打包链，不默认运行 `armbian-install` 或写入 eMMC。
6. **NC 交付开关沿用已确认规格。** `include_npu_support=false` 时保持基础镜像行为；开启时按 `npu_delivery_mode=separate|bundle` 交付基础镜像与独立 NPU Debian 包（整合包只是下载封装，不合并产物）。

### 对 P0 的直接影响

P0 不再以“独立 NB 派生模块 CI 成功”作为最终完成条件。P0 分成两类证据：
- **源码/补丁验证：** 固定 RKNPU 源码、patch series、GEM 兼容脚本、静态检查和隔离编译证据。
- **NC 集成基线：** 固定 Armbian framework、NB#44 对应的 kernel source/config/headers/Module.symvers 产物身份，设计同次构建导出与消费闭环；确认 RKNPU 包构建步骤能够插入 NC，而不另起内核构建。

P0 只有在源码/补丁验证通过，且 NC 集成设计与精确 ABI 材料路径可追溯后才可关闭。正式 NPU 包与镜像端到端交付验收仍须在 NC workflow 实现后执行。当前 run `49510408061` 属于独立编译审计，不是 NC 集成验收。


## 12. A2 同步 timeout 生命周期审计进展（2026-12-15）

- 报告：[A2 同步 timeout 与 job 生命周期审计](PANTHER-X2-RKNPU-A2-SYNC-TIMEOUT-LIFECYCLE-AUDIT-20261215.md)
- 固定审计源码：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`。
- 已确认的源码问题包括：
  1. `rknpu_job_wait()` 用 `use_core_num` 当作 core index 上界，core1/core2-only 及部分多核 mask 会漏 unlink todo_list。
  2. queued job 从 wait 路径移除时没有同步扣减 task_num；abort 本身也没有统一解除所有 core 的 queue/slot 所有权。
  3. IOMMU domain get 失败后 abort 仍无条件 put；completion 与 timeout abort 并发也可能重复 put。
  4. 固定 `msleep(100)` 不能证明 IRQ handler 已退出或不会继续访问 job；IRQ number 当前没有保存在 rknpu_device。
  5. free 前没有一个统一不变量保证所有 slot/list 引用均已解除。
- A2 修复方向：明确 job 终结状态/唯一 owner、所有 core 按 mask 原子 detach、task_num 精确记账、domain ref 一次性释放、保存 IRQ number 并在进程上下文建立 IRQ quiescence。
- 当前判定：**A2 SOURCE AUDIT COMPLETE — DESIGN IN PROGRESS；未制作 A2 patch，未进行实机测试。**
- A1 CI：run 49510408061 仍 in_progress；run 49513600030 与 49513911309 仍排队，尚无 A1 patch apply/build 结论。


## 13. A2 目标硬件适用性与 A2/A3 依赖更新（2026-12-15）

- Panther X2 RK3566 目标配置为 `num_irqs=1`、`core_mask=0x1`，因此通用多核代码中的 core1/core2-only 队列遍历错误不是本机当前 timeout 的直接触发点；保留为通用缺陷，不作为本机修复的主因。
- 本机 A2 优先处理 IOMMU ref 获取失败后仍 put、completion/timeout 竞争、abort 窗口中的新任务调度、IRQ handler 持有 job 指针及最终释放前的 quiescence。
- 进一步确认 abort 清 slot 后、soft_reset gate 生效前，IRQ handler 的空 slot 分支仍可能调用 `rknpu_job_next()` 启动下一个 queued job。A2 必须与 A3 的全设备调度冻结接口配合。
- A2 不应在未确认 reset 结果的情况下独立提交“清理后直接 free”补丁。先完成 A3 freeze/reset/failure rollback 接口设计，再把 A2 abort 与其接合。
- 详细修订见 [A2 审计报告](PANTHER-X2-RKNPU-A2-SYNC-TIMEOUT-LIFECYCLE-AUDIT-20261215.md)。


## 14. A3 soft reset 状态机审计进展（2026-12-15）

- 报告：[A3 soft reset 状态机与失败回滚审计](PANTHER-X2-RKNPU-A3-SOFT-RESET-STATE-MACHINE-AUDIT-20261215.md)
- 已确认：bypass 和 reset_lock trylock 失败均可能返回 0 而不代表本次 reset 完成；assert/deassert 失败会保留 soft_reseting=true 但没有显式 RECOVERY_REQUIRED 状态；IOMMU detach/attach 返回值未检查且无条件解冻；submit/schedule 入口没有统一 freeze；probe 忽略 rknpu_reset_get() 返回值。
- A3 方向：READY → FREEZING → RESETTING → RESTORING_IOMMU → READY；任一失败转 RECOVERY_REQUIRED，禁止自动解冻。
- A2 必须依赖 A3 freeze/reset/restore 接口；A2 不再单独假设 soft_reset 一定成功。
- 当前：A3 SOURCE AUDIT COMPLETE — DESIGN IN PROGRESS；未制作 patch、未做实机测试。


## 15. A3 并发冻结接口收敛（2026-12-15）

- freeze 不能只在 `rknpu_job_next()` 函数入口读取状态；必须在 irq_lock 内将 READY 检查与队列取出/slot 设置原子化，并统计 dispatch-inflight，避免 freeze 与“已取出队列、尚未提交硬件”竞争。
- `rknpu_job_schedule()` 在 IOMMU get 后入队时必须再次检查 READY，防止 submit 入口检查与实际入队之间的竞态；拒绝入队时需释放该 job 已取得的 domain ref。
- recovery 事务拟拆为 begin/reset/finish：begin 建立 FREEZING、等待 dispatch-inflight、同步 NPU IRQ；reset 执行硬件和 IOMMU 恢复；finish 仅在 A2/A4 完成对象与队列清理后恢复 READY，失败则保持 RECOVERY_REQUIRED。
- reset 失败时若不能证明 DMA 已停止，不得释放 job/task buffer；需 quarantine 并 fail-closed。
- 详细设计见 [A3 审计报告](PANTHER-X2-RKNPU-A3-SOFT-RESET-STATE-MACHINE-AUDIT-20261215.md)。


## 16. A2/A3 补丁依赖顺序进一步确认（2026-12-15）

当前 `rknpu_job_abort()` 的实际顺序是：无条件 domain_put → sleep 100ms → 条件清 slot → 调用 soft_reset（忽略返回值）→ 无条件 cleanup/free。因此 A3 单独改 reset.c 仍不能保证资源安全；reset 失败时旧 abort 仍会释放 job。

补丁应形成一个连续契约：
- A3a：设备 recovery state、freeze gate、dispatch-inflight、IRQ number 记录和 begin/reset/finish 接口。
- A2：terminal owner、domain ref 一次性所有权、queue/slot/task_num 原子 detach、IRQ quiescence、成功 reset 后释放 job；失败时保留资源。
- A3b：真实 reset/IOMMU 错误传播和 RECOVERY_REQUIRED fail-closed。
- A4：NONBLOCK cleanup 复用相同事务。

A3a/A2/A3b 必须在旧 abort 无条件 free 路径被替换后作为可测试的连续变更集审查，不单独宣称 A3 reset 已修复 timeout 生命周期。


## 17. A1 strict build 结果与 A2/A3 联合设计细化（2026-12-15）

- A1 run `49513911309` 已完成，job `152441361901` 结论 success；patch apply、目标 NB kernel build、RKNPU module compile、strict modpost 和 artifact upload 全部完成。
- A1 artifact：`16868479637`，名称 `rknpu-nb-6.1.194-real-config-modpost`，SHA256 digest：`b555dcdc622afb3fbd7e0b3c9415991c56a1db8e1ccb24616d0312f9b394301c`。
- Baseline run `49510408061` 同样完成 success，目标 kernel build 与 strict module/modpost 成功。
- A1 当前只达到应用与编译门禁；没有 IRQ 故障注入/隔离运行时证据，不代表历史 timeout/reset 问题已解决。
- 新增联合设计报告：[A2/A3 恢复与任务生命周期设计](PANTHER-X2-RKNPU-A2-A3-RECOVERY-LIFECYCLE-DESIGN-20261215.md)。本轮重新对照固定源码，补充确认同步 job args 生命周期、schedule 获取 domain ref 后二次 gate、job_done 分段提交并发、per-core accounting 和 quarantine 资源持有问题。
- 当前结论：A3a/A2/A3b 必须按连续依赖实现；尚未提交任何 A2/A3 代码补丁。下一步进入函数级实现设计与 patch 编写，先不做设备测试。


### IOMMU API 返回值语义校正（2026-12-15）

Linux 6.1 中 `iommu_detach_device()` 返回 `void`，没有返回值可检查；`iommu_attach_device()` 返回 `int`，当前驱动未检查其结果。A3b 的验收应检查 attach 错误并核验可观察到的 domain 状态；不能将 detach 作为可检查返回码的操作描述。


## 18. 真实 NB #44 内核源码快照 S1/S2 门禁通过（2026-12-18）

- 研究报告：[真实 Panther 内核源码快照 S1/S2 验收](PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)。
- Actions Run [#50240498282](https://github.com/njosd/panther-x2-armbian/actions/runs/50240498282)：workflow_dispatch / main，整体 success。
- S1 Job `154951697598`：真实 `unifreq/linux-6.1.y` commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`，Linux `6.1.194`，完整历史 + `blob:none`，79,130 个目标文件 blob；快照 Artifact `17200858421` 上传成功。
- S2 Job `154952167683`：独立 Runner 下载 S1 快照，下载 digest 与上传 digest 一致；`REAL_SOURCE_S2_PASS`，验证清单 Artifact `17201588247` 上传成功。
- S1/S2 两阶段均 PASS；无需重复合成 Git 测试或真实源码快照测试。
- 该结果只关闭真实源码跨 Job 快照与原生 checkout 门禁，不代表 patch apply、kernel build、RKNPU module/modpost 或 NC 同次构建 ABI 链通过。
- **下一项：** 以固定源码身份为基线，逐项审查真实补丁前置 Hook：`kernel_copy_extra_sources` → `kernel_maybe_clean` → `kernel_main_patching`。确认每一步输入、输出、副作用、清理范围和 patch 顺序后，再建立补丁后快照机制。
- 继续遵守 P0/NC 原则：独立 RKNPU CI 是验证工具；正式交付仍须在同次 Armbian kernel build 中导出并消费精确 `.config`、headers、`Module.symvers` 和 kernel release。当前不启动内核编译、不操作 Panther 实机。


## 19. Armbian Hook 1 审查：`kernel_copy_extra_sources`（2026-12-18）

- 固定 Framework：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- Panther 当前启用的 eth0/NPU extensions 均未定义 `kernel_copy_extra_sources__*`；Rockchip64 family 也未定义该 Hook。Extension manager 对未实现 Hook 不执行任何动作，因此当前 Panther 路径为 no-op。
- 调用顺序位于 `kernel_prepare_git` 之后、`kernel_maybe_clean` 与 `kernel_main_patching` 之前。
- `kernel_maybe_clean` 在 CLEAN_LEVEL 含 `make-kernel` 时执行 `git clean -xfdq`；`kernel_main_patching_python` 随后始终将工作树 reset 回基线 revision 并删除 untracked files。早期 copy hook 中的 tracked 修改/普通 untracked 文件无法作为后续 patch/config/build 的可靠持久输入；ignored 文件也会被 make-kernel clean 删除。
- **状态：SOURCE AUDIT PASS / ACTUAL HOOK EXECUTION NOT RUN。** 当前无需实现该 Hook；NPU/DTB 修改继续通过固定 patch 或明确的 post-patching extension 阶段处理。
- 研究报告：`PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md` §10。
- 下一项：静态审查 `kernel_maybe_clean` 的 CLEAN_LEVEL 取值来源、清理范围及对源码/快照的影响；在确认前不执行清理命令。


## 20. Armbian Hook 2：kernel_maybe_clean（2026-12-18）

- 固定 Framework 3f3849bf50bfadff94d0d488eb968bdaf970dc72 的实现：仅当 CLEAN_LEVEL 包含 make-kernel 时，在 ${SRC}/cache/sources/${LINUXSOURCEDIR} 执行 git clean -xfdq。
- 命令只清理 kernel worktree 中的 untracked/ignored 文件和目录，不重置 tracked 修改；worktree 外的 SRC/output、git bundle cache 和独立源码快照 Artifact 不在其直接作用范围内。
- NB workflow 未显式设置/传入 CLEAN_LEVEL；当前没有足够证据确定 Framework 最终默认值或 NB/NC runner 的实际值。实际值及分支执行状态均 NOT VERIFIED，不得猜测。
- 后续 kernel_main_patching 另有 reset/clean，因此 Hook 1 的早期 tracked/untracked 复制内容仍不能作为持久输入。
- **状态：SOURCE AUDIT PASS / ACTUAL CLEAN NOT RUN / NB-NC VALUE NOT VERIFIED。** 未运行清理命令、未编译内核、未操作实机。
- 研究报告：PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md §11。
- 下一项：审查 kernel_main_patching 的完整实现与 patch 顺序。


## 21. Armbian Hook 3：kernel_main_patching（2026-12-18）

- 固定 Framework 调用顺序：kernel_drivers_create_patches → kernel_extra_create_patches → kernel_main_patching_python → PATCH_ONLY/CREATE_PATCHES 分支。
- Python patcher 显式接收 GIT_WORK_DIR、BASE_GIT_REVISION=本次 kernel_prepare_git 得到的 kernel_git_revision、BRANCH_FOR_PATCHES、KERNELPATCHDIR、USERPATCHES_PATH；APPLY_PATCHES=yes。
- patch preparation 先 reset tracked 内容到 BASE_GIT_REVISION，再重建 kernel-${LINUXFAMILY}-${KERNEL_MAJOR_MINOR} 分支并 reset；随后删除 repo.untracked_files（不含 ignored），最后才应用补丁。前置 make-kernel git clean 若命中，另会清理 ignored 文件。
- NB 的 KERNELPATCHDIR=panther-x2-generic-6.1；prepare-armbian-build.sh 在 Armbian userpatches/kernel/panther-x2-generic-6.1 生成 vendor pcie_mhi 补丁，DTS A 选项另生成 DTS patch。config/kernel 下保存独立 kernel config。项目根目录 patches/kernel 下的补丁不由 NB 脚本自动复制，当前不属于该 patch stack。
- Python patch 顺序：driver EXTRA_PATCH_FILES_FIRST → common series → 普通文件名排序；core 优先级低于 userpatches，同名普通 patch 由 userpatches 覆盖 core。NB 调用未传 BOARD，因此 board_<name> 子目录不参与。
- **状态：SOURCE AUDIT PASS / ACTUAL PATCH APPLY NOT RUN / PATCH HASH NOT VERIFIED。** 未执行补丁应用、内核编译或实机操作。
- 研究报告：PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md §12。
- 下一步：完成 patch-input closure 清单，逐项核对配置、补丁、NPU extension/overlay 及 artifact hash 纳入关系；清单审阅后再决定是否执行仅 patching 验证。


## 22. Patch-input closure 与 Kernel Artifact Hash 核对（2026-12-18）

- NB kernel source commit 由内建 S 段覆盖；用户 Kernel config 由 C 段覆盖；Armbian config hook 修改由 H 段覆盖。
- Panther vendor pcie_mhi patch 与可选 DTS A patch 由 KERNELPATCHDIR 对应 core + userpatches 目录的 P 段覆盖。当前 NB 生成位置为 userpatches/kernel/panther-x2-generic-6.1。
- Framework kernel build Bash 源码由 B 段覆盖；artifact config dump 记录 LINUXFAMILY、LINUXCONFIG、BRANCH、KERNEL_MAJOR_MINOR、KERNELSOURCE、KERNELBRANCH、KERNELPATCHDIR、ARCH、EXTRAWIFI 等。
- NPU 自定义 N 段显式 hash extension 脚本、build-npu-package.sh、control、RKNPU source commit、三个 overlay path/blob、overlay order、ARCH/ARCHITECTURE/BOOT_FDT_FILE、compiler 和 make/cpp/dtc/fdtoverlay/fdtget 工具身份。它弥补 artifact_kernel_version_parts hook 不在通用 hash_hooks 列表中的缺口。
- NPU package build 使用同一次 kernel_work_dir，并记录 .config、Module.symvers、base DTB、merged DTB、DTBO 和 module 的校验信息。产物 hash 属于构建后 provenance，不应误称全部进入构建前 cache key。
- 注意：N 段目前只把 BOOT_FDT_FILE 文件名纳入 digest，不直接 hash 最终 base DTB 字节。当前默认 DTS 由 kernel source commit 锚定，DTS A 由 P 段锚定；未来若引入外部 DTB 或 patch stack 外的 DTB 修改，必须把最终 base DTB SHA256 纳入 N 段。
- 当前 NB workflow 的 INCLUDE_NPU_SUPPORT=true 会在 Armbian build 前由 guard exit 2；NPU extension/hash/package 路径尚未真实执行。
- **状态：普通 NB kernel input closure SOURCE AUDIT PASS；NPU hash implementation SOURCE AUDIT PASS / ACTUAL RUN NOT VERIFIED；artifact version/cache behavior NOT VERIFIED。** 未编译、未 patch apply、未操作实机。
- 研究报告：PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md §13。
- 下一步：制作正式构建前总验收清单，列出 guard 解除条件、DTB hash 约束、patch-only 验收证据及明确的用户批准点。
