# Panther X2 RK3566：RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）

## 1. 测试目的与边界

本报告更新 2026-12-14 的 RKNN Runtime 实机状态。目标是验证重启后的首次推理、同一 Context 连续推理，以及独立进程再次运行时的表现；同时记录 IOMMU trace、共享 IRQ、时钟和内核告警。

- 设备：Panther X2 / RK3566
- 系统：Armbian Ubuntu 24.04 arm64，Linux `6.1.194-legacy-rockchip64`
- RKNPU 驱动：`0.9.8`
- RKNN Runtime/API：`2.3.2`
- 测试模型：MobileNet V1，`mobilenet_v1.rknn`，4,470,313 bytes
- 测试目录：`/opt/panther-npu-test/evidence-kit`
- 测试入口：`bash ./collect_once.sh`
- 本轮仅运行既有测试程序和采集脚本；未安装软件、未修改内核/驱动/DTB/IOMMU/电源/时钟配置，未写 eMMC。

## 2. 测试程序的兼容性处理

该测试程序并非完全未经处理的原始探针，包含两项已知兼容性修正：

1. **DRM `.date` NULL 兼容 shim**：当前 DRM version ioctl 的 `.date` 字段未设置，用户态查询路径会遇到 `strdup(NULL)`。进程级 shim 将 NULL 转换为字符串 `"unknown"`。两次成功测试中均观察到 shim 对 `__strdup(NULL)` 的拦截日志。
2. **输入 tensor 类型修正**：测试模型要求 INT8 输入；测试副本使用 `RKNN_TENSOR_INT8`，NHWC，维度 `1x224x224x3`，数据大小 150,528 bytes。此前原始测试代码使用 UINT8，与模型要求不符。

测试结构是在**同一个 RKNN Context** 中连续执行两轮 `inputs_set → rknn_run → outputs_get → outputs_release`，第二轮没有 destroy/re-init Context。

目前没有证据表明程序通过关闭 IOMMU、强制 NPU 时钟/电源、主动软复位或其它硬件绕过手段取得成功。这些兼容性处理证明测试调用路径可运行，但不能解释此前 NPU 超时/复位故障的根因。

## 3. 2026-12-15 实机结果

### 3.1 重启后的第一次采集

运行目录：`run-20261215-074720`

- `rknn_init()=0`，耗时约 166.063 ms。
- 第一轮 `rknn_run()=0`，耗时约 7.967 ms。
- 第二轮 `rknn_run()=0`，耗时约 5.717 ms。
- 两轮 `outputs_get()`、`outputs_release()` 均成功，输出大小 2,002 bytes。
- 最终进程退出码 0，`BOTH_ROUNDS_SUCCESS`。
- 两轮处于同一进程、同一 Context。

### 3.2 同一启动周期内第二次独立采集

运行目录：`run-20261215-075600`，进程 PID 1839。

- `rknn_init()=0`，耗时约 16.564 ms。
- 第一轮 `rknn_run()=0`，耗时约 5.854 ms。
- 第二轮 `rknn_run()=0`，耗时约 5.771 ms。
- 两轮输入设置、输出获取和释放均成功；输出大小 2,002 bytes。
- `rknn_destroy()=0`，耗时约 4.723 ms。
- 最终进程退出码 0，`BOTH_ROUNDS_SUCCESS`。

**汇总：同一次重启后的两个独立程序运行，共 4/4 轮推理成功。** 这直接反证“每次运行的第二轮必然失败”这一确定性表述，但样本量有限，不能证明故障已修复，也不能排除间歇性或状态相关故障。

## 4. IOMMU trace 观察

### 4.1 第二次运行（PID 1839）

- 本次可见的 `iommu:map` 事件集中在第一轮标记之前。
- 可见的 `iommu:unmap` 也集中在第一轮标记之前。
- 时间标记：
  - AFTER_ROUND_1：564.985269
  - BEFORE_ROUND_2_RUN：565.079814
  - AFTER_ROUND_2_RUN_RETURNED：565.169515
  - BOTH_ROUNDS_COMPLETED：565.264400
- 在上述第二轮执行区间内，提供的 trace 片段没有显示新的 map/unmap 事件。

这与“Runtime 在初始化/首轮阶段建立映射，后续复用已有映射”的解释相容，但**尚不能据此证明具体映射生命周期或解释第二轮成功机制**。采集缓冲区为累计内容，且尚未独立证明 trace 无丢失，因此不得把“片段未显示”写成“系统没有发生”。

### 4.2 地址边界

- 当前展示的 map 事件中，物理地址 `paddr` 均低于 4 GiB。
- 个别 IOVA 范围达到 `0xfffff000..0x100000000`。IOVA 不是物理地址，不能据此推断物理地址越过 4 GiB。
- **IOMMU 页表 root 的物理地址仍未测得**。现有数据不能验证“页表根地址高于 4 GiB”假设。

### 4.3 IOMMU fault

用户提供的 trace 片段没有展示对应运行区间的 `io_page_fault` 事件；受限于采集范围和 trace 缓冲区语义，不能将其提升为“全程无 IOMMU fault”的结论。

## 5. IRQ、时钟与内存快照

### 5.1 IRQ

共享 IRQ line 30 对应 `fde4b000.iommu, fde40000.npu`。

- 第一次运行：T0=0，T1=2，T2a=2，T2b=2，T3=2。
- 第二次运行：T0=2，T1=4，T2a=4，T2b=4，T3=4。

计数在第一轮后增加、第二轮后未增加，但该 IRQ 为 IOMMU/NPU 共享中断。不能把计数增量直接等同于 NPU job 完成数，也不能因第二轮计数未增加就推断第二轮没有执行；第二轮 `rknn_run()` 已明确返回成功。

### 5.2 时钟和内存

- 推理后采样中可见 NPU 相关时钟 prepare/enable count 非零，并持续到 T3。
- T3 时测试 Context 尚未销毁，因此不能将非零引用计数认定为资源泄漏。
- CMA Free 快照保持约 255,984 kB；内存可用量有轻微变化。
- 这些快照不构成故障根因证据。

## 6. DRM warning 与 NULL shim

采集日志中出现的内核告警来自第一次运行进程 PID 1644，时间约 44.991408，调用栈为：

`drm_copy_field → drm_version → drm_ioctl_kernel → drm_ioctl`

第二次采集的多个快照重复包含同一条既有 dmesg 记录，并非每个快照都新产生一次告警。第二次运行 PID 1839 没有显示新的同类内核告警；其用户态 shim 仍拦截到两次 `__strdup(NULL)`。

该告警与 DRM version ioctl 的 `.date` 字段未设置现象一致。shim 解决了用户态 NULL 字符串处理问题；目前没有证据证明 DRM warning 是 NPU 任务超时/复位的原因。

## 7. 当前证据判定

| 项目 | 状态 |
|---|---|
| RKNPU 0.9.8 驱动加载与绑定 | 已验证（历史记录） |
| RKNN Runtime 2.3.2 初始化 | 已验证 |
| INT8 NHWC 输入设置 | 已验证 |
| 单轮真实模型推理 | 已验证 |
| 同一 Context 连续两轮推理 | 已验证，两次独立运行均成功 |
| 同一启动周期内两次独立进程运行 | 已验证，两次均成功 |
| “第二轮必然失败” | 已被本轮 4/4 成功结果反证 |
| 长时间/高频/冷启动稳定性 | 未验证 |
| 历史超时/soft reset 根因 | 未确定 |
| 超时后的 NPU 软复位完整性与恢复 | 未验证 |
| IOMMU 页表 root 物理地址 | 未测量 |
| IOMMU fault 全程不存在 | 未证明 |
| DRM warning 与 NPU timeout 的因果关系 | 未证明 |
| 测试程序修正与历史失败程序的完整源码差异 | 待静态比较 |

## 8. 后续工作顺序

1. **优先做静态源码差异审查**：逐项比较原始 `npu_repeat.c`、修正版 `npu_repeat.fixed.c`、历史失败探针，重点检查 tensor 类型/属性、输入缓冲区、Context 生命周期、输出获取/释放、内存分配与同步方式，以及 shim 的作用边界。
2. 目前仓库未保存上述证据套件源码的完整内容；需要从设备只读导出源码或 diff 后，才能完成逐行比较。不要凭文件名或摘要猜测代码差异。
3. 在源码差异审查前，不重复相同的推理测试，不切换驱动，不调整 IOMMU、时钟、电源或 DTB。
4. 如后续需要验证稳定性，应先提出能区分具体假设、且有明确停止条件的测试；不得在已知失败/超时状态下反复提交任务。任何重启仍须单独获得用户授权。

## 9. 本次采集边界

本报告基于用户提供的两次采集日志、trace 和快照摘要整理。未直接登录设备读取文件；未独立重新计算设备文件哈希；未执行源码 diff。因此程序源码层面的完整差异仍待证据补齐。
