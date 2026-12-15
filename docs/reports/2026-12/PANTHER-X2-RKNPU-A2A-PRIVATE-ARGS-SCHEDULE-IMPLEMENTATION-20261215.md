# Panther X2 RKNPU A2a 私有参数与 schedule ownership 实施记录（2026-12-15）

## 范围

本记录对应固定源码 `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`，目标 NB 内核 `6.1.194-legacy-rockchip64`。仅处理 A2a：job submit 参数生命周期、同步 ABI 输出回写、schedule admission、IOMMU ref 获取/入队所有权，以及 recovery freeze 对 schedule 并发的 drain。

**不包含** A2b 的 completion-vs-abort 终结权、统一 queue/slot detach、task_num accounting、IRQ completion ownership、reset failure quarantine；也不接入旧 timeout abort。当前补丁不是可部署修复。

## 新增候选补丁

- 分支：`work/rknpu-a3a-recovery-primitives-20261215`
- Patch：`patches/rknpu/0006-private-submit-args-and-schedule-ownership.patch`
- Patch commit：`3f6fc94b69b7790a0a5b3830725b7cc447e1eda5`
- CI workflow 已加入 patch 0006 的 apply/static assertions，并对该补丁使用 `git apply --recount`，避免人工维护的 hunk 行数阻止验证。
- 最新候选 CI run：`49534543364`（截至记录时 pending）；较早 run `49533435141` 对应补丁的前一版，不能代替最新提交的验证。
- A3a run `49529088527` 此前已通过 0001–0005 apply/static checks，kernel build 第 7 步仍 in_progress；尚无模块/modpost结论。

## 变更内容

1. **所有 job 使用私有 args 快照。** 同步与 NONBLOCK job 均分配 `sizeof(job)+sizeof(struct rknpu_submit)`，`job->args` 指向尾部副本，`args_owner=true`。保留 GEM task object get/put 逻辑。NONBLOCK 初始化 cleanup work；同步 job 仍由 submit 调用路径同步清理。
2. **显式 ABI 输出回写。** 新增共同 helper，只回写 `task_counter`、`hw_elapse_time`、AUTO 解析后的 `core_mask` 和 `fence_fd`，不覆盖调用者输入字段。回写发生在 ioctl 返回前，包含 NONBLOCK fence fd 的即时返回；不会在异步工作完成后访问调用方参数。
3. **FENCE_IN 私有化。** 将 fence-in 对 `fence_fd=-1` 的内部更新改为写入 `job->args`，再由输出回写 helper 决定何时传回调用者。
4. **schedule 改为返回 int。** 进入时在 `irq_lock` 下检查 READY 并增加 `schedule_inflight`；IOMMU get 失败直接返回其错误，不进入旧 abort 的无条件 domain_put。
5. **IOMMU ref 所有权。** 仅当 get 成功且第二次 READY 检查通过、job 真正进入 todo_list 时设置 `iommu_ref_held=true`。若 freeze 在 get 与入队之间发生，则 schedule 自己 put 刚取得的 ref 并返回 `-EBUSY`。
6. **schedule drain。** 设备增加 `schedule_inflight/schedule_wait`；A3a recovery_begin 发布 FREEZING 后，除等待 dispatch-inflight 外还等待 schedule-inflight 归零。
7. **AUTO core 选择同步。** schedule 在 `irq_lock` 下读取 `task_num`，并在 dispatch 前保存 core_mask 局部副本，避免早期 IRQ cleanup 后再次解引用 job。
8. **NONBLOCK schedule 生命周期屏障。** 每个 job 初始化 `schedule_done`；异步 `cleanup_work` 先等待该 completion。schedule 在完成 ABI 输出回写、且不再访问 job 后才 `complete_all()`。schedule 另外返回 `queued` 状态，使调用方区分未入队错误（直接释放）与已入队 commit 错误（走 abort）。

## 仍未解决的边界

- `iommu_ref_held` 目前只是建立 ownership 记录；旧 completion/abort 仍使用原有直接 domain_put。A2b 必须把两条路径改为在唯一 terminal owner 下 claim-and-clear，不能将 0006 单独接到 timeout abort。
- schedule 成功后发生 commit 失败或 timeout，仍会走旧 abort；旧 abort 仍先无条件 put、调用旧 reset 并无条件 free。A2b/A3b 必须替换该生命周期。
- queued-only 与 active/dispatching timeout 的区分及 device-wide recovery 尚未实现。
- DMA_HEAP object 的 job lifetime 引用仍未证明；本轮仅以固定 NB GEM 配置作为构建目标，不能据此宣称 DMA_HEAP quarantine 安全。
- `rknpu_job_timeout_clean()` 会对队列中的 job 调用 `schedule_work(&job->cleanup_work)`，并不只筛选 NONBLOCK。当前因此将 cleanup_work 对所有 job 初始化，避免同步 job 的 work_struct 未初始化；但它仍可能在同步 submit waiter 使用 job 时释放该 job。这个 waiter/lifetime 冲突必须在 A4 中处理，不能视为已解决。
- CI run `49540565373`（基于前一版 cleanup_work 初始化）：patch apply、精确源码变换、静态断言通过，已进入目标内核构建；最新 patch commit `51dac58d` 对应 CI run `49540836286` pending，尚未取得最新版本的 build/modpost 结论。
- 0007 的独立 diff 已不再用于工作流；completion barrier 已合并进 `apply-a2a-schedule.py` 和 job-header 脚本，以固定源码锚点执行。

## 安全边界

本轮只写入独立工作分支并触发隔离 CI。没有操作 Panther X2，没有加载/替换模块，没有触发推理、timeout、reset、重启或存储/网络测试。不得合并 main，亦不得用于实机部署，直至 A2b/A3b/A4 与完整隔离验证完成并取得单独授权。
