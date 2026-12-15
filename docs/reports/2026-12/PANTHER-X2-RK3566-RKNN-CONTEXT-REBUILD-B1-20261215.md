# Panther X2 RK3566：RKNN Context 销毁与重建 B1 实机验证（2026-12-15）

## 1. 目的与测试边界

验证同一进程中，完成一次推理的 RKNN Context 在正常释放输出并成功执行 `rknn_destroy()` 后，能否重新执行 `rknn_init()` 并完成第二次推理。

- 设备：Panther X2 / RK3566
- 系统：Armbian Ubuntu 24.04 arm64，Linux `6.1.194-legacy-rockchip64`
- RKNPU driver：`0.9.8`
- RKNN Runtime/API：`2.3.2`
- 模型：MobileNet V1，`mobilenet_v1.rknn`，4,470,313 bytes
- 输入：INT8、NHWC、`1x224x224x3`，150,528 bytes
- 输出：1 个，大小 2,002 bytes
- 测试程序：`evidence-kit/npu_context_rebuild`
- 源码 SHA256：`ac0a297f262706fd40993fb08f2b973270317c595dddca852f69578096b4a041`
- 二进制 SHA256：`074f3e261d418f590c5f53cdd8b2cf5b027d2855722c4a4d25ee2a9c10dbafe7`
- 运行目录：`/opt/panther-npu-test/evidence-kit/run-context-rebuild-20261215-090009`

本次通过 `LD_PRELOAD=/opt/panther-npu-test/evidence-kit/libnull_strdup_shim.so` 启动，沿用此前成功推理所需的 DRM NULL `strdup` 兼容 shim。不是无 shim 原生 Runtime 对照测试。

没有重启设备，没有修改内核、驱动、DTB、IOMMU、电源或时钟配置，也没有安装软件。

## 2. 测试流程

同一进程、同一模型缓冲区和输入缓冲区，按顺序执行：

1. C1 `rknn_init`，查询 SDK、输入和输出属性。
2. C1 执行一次 `inputs_set → rknn_run → outputs_get → outputs_release`。
3. C1 执行 `rknn_destroy` 并确认返回成功。
4. 创建 C2：再次 `rknn_init`，重新查询属性。
5. C2 执行一次相同推理流程。
6. C2 执行 `rknn_destroy` 并确认返回成功。
7. 进程正常走到 `B1_ALL_SUCCESS` 与 `B1_PROCESS_EXIT` 标记。

每个 API 边界均有单调时钟标记。测试程序在失败路径会停止后续推理提交并等待显式释放；本次没有进入失败等待路径。

## 3. 实机结果

| 阶段 | 返回值 | 耗时 |
|---|---:|---:|
| C1 `rknn_init` | 0 | 22.712 ms |
| C1 `inputs_set` | 0 | 2.479 ms |
| C1 `rknn_run` | 0 | 5.824 ms |
| C1 `outputs_get` | 0 | 0.063 ms |
| C1 `outputs_release` | 0 | 0.001 ms |
| C1 `rknn_destroy` | 0 | 4.372 ms |
| C2 `rknn_init` | 0 | 14.038 ms |
| C2 `inputs_set` | 0 | 2.409 ms |
| C2 `rknn_run` | 0 | 5.787 ms |
| C2 `outputs_get` | 0 | 0.065 ms |
| C2 `outputs_release` | 0 | 0.001 ms |
| C2 `rknn_destroy` | 0 | 4.405 ms |

C1 和 C2 均报告相同 API/driver 版本、1 个输入和 1 个输出；输入属性均为 INT8 NHWC `1x224x224x3`，输出大小均为 2,002 bytes。

关键标记顺序：

```text
B1_C1_RUN_COMPLETE
B1_C1_DESTROY_BEGIN
B1_C1_DESTROY_OK
B1_C1_DESTROY_DONE
B1_C2_INIT_BEGIN
B1_C2_INIT_OK
B1_C2_RUN_OK
B1_C2_RUN_COMPLETE
B1_C2_DESTROY_OK
B1_C2_DESTROY_DONE
B1_ALL_SUCCESS
B1_PROCESS_EXIT
```

## 4. 内核日志差异检查

运行前后分别保存了 `dmesg.before` 和 `dmesg.after`。对差异新增行筛选以下关键词：

`rknpu|npu|iommu|drm|timeout|fault|BUG:|WARNING:|Call trace|reset`

筛选结果为空，即没有发现本次运行新增且匹配上述关键词的内核日志。该结论仅限于本次前后 dmesg 差异和所用关键词筛选范围，不代表对所有内核子系统或所有可能异常进行了全面审计。

运行目录还保存了每个阶段的 marker 文件、`program.log`、PID、运行前后 dmesg 快照。

## 5. 结论与证据边界

### 已验证

- 同一进程内，C1 完成一次真实模型推理、释放输出并成功销毁。
- C1 销毁后，C2 在同一进程中重新初始化成功。
- C2 完成一次真实模型推理、释放输出并成功销毁。
- 两个 Context 均完成完整 API 生命周期；本次没有触发失败等待路径。
- 本次运行新增 dmesg 差异中，没有匹配指定 NPU/IOMMU/DRM/timeout/fault/reset/BUG/WARNING 关键词的行。

### 尚未验证

- 多轮 Context 创建/销毁的长期或高频稳定性。
- 不使用 DRM NULL shim 时的行为。
- 本次成功是否解释或修复历史 NPU job timeout / soft reset。
- 超时后 NPU 驱动软复位是否能可靠恢复。
- Context 重建在不同启动周期、不同负载下的表现。

### 当前解释

本次结果说明，**Context 销毁与重新初始化本身并非必然失败**；此前故障不能简单归因于“Context 无法重建”。但单次 B1 成功不足以证明历史故障已修复，也不能确定历史 timeout 的根因。

结合 2026-12-15 同一 Context 连续推理 4/4 成功的独立记录，目前已有两类正向证据：

1. 同一 Context 内连续推理成功；
2. 同一进程内 destroy → re-init 新 Context 后再次推理成功。

两类结果均在 DRM NULL shim 注入条件下取得。当前应先整理和保存证据，不立即增加测试轮数、不更换驱动、不调整 IOMMU/电源/时钟配置。后续如需进一步测试，必须先明确要区分的假设、停止条件，并另行确认执行授权。
