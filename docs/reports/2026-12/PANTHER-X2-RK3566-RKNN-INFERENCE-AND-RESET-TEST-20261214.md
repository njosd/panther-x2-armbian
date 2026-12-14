# Panther X2 RK3566：RKNN Runtime 实机初始化、推理提交与复位观察（2026-12-14）

## 1. 测试目的与边界

本记录补充并修正同日较早的 Runtime preflight 报告。测试对象为 Panther X2 / RK3566，运行 Armbian Linux `6.1.194-legacy-rockchip64`，使用 8 GB TF 测试系统（SU08G）。测试目录：`/opt/panther-npu-test`。

本报告只记录用户当天提供的实机测试结果及可确认结论；不代表修改驱动、DTB、内核、电源或时钟配置。eMMC 不在本轮测试范围内。

## 2. 测试文件与准备状态

用户提供的准备阶段记录：

| 文件/项目 | 结果 |
|---|---|
| Runtime | `librknnrt.so`，7,726,232 bytes |
| Runtime SHA-256 | `d31fc19c85b85f6091b2bd0f6af9d962d5264a4e410bfb536402ec92bac738e8` |
| Header | `rknn_api.h`，35,707 bytes |
| Header SHA-256 | `c48e11a6f41b451a5fd1e4ad774ea60252d3d94f78bee9b21ea3d21b21deba9a` |
| Model | `mobilenet_v1.rknn`，4,470,313 bytes |
| Model SHA-256 | `92b36515616fc568ddc573f07a345cf28441efe0d24ecc9b98051fe8bcfad980` |
| ELF | AArch64 |
| Dependency check | `ldd` 未发现缺失依赖 |
| Test program | 编译成功 |

准备阶段 NPU 空闲快照：load 0%、freq 594,000,000 Hz、volt 900,000、power off。

## 3. 当天测试过程与观察

### 3.1 早期调用探针：SIGSEGV

第一次简单调用测试报告进程以 SIGSEGV（exit 139）结束，`inference.log` 为空；测试前后 NPU 均保持空闲快照（load 0%、freq 594 MHz、volt 900000、power off）。

随后 DRM version ioctl 的调试输出显示：

- DRM VERSION：version 0.9.8，name `rknpu`，description `RKNPU driver`。
- WARN 调用栈落在 `drm_copy_field → drm_version → ioctl`。

另一次加入地址映射信息的 SIGSEGV 探针记录：

- signal：SIGSEGV 11
- fault address：`0x0`
- PC：`0xffffbb382f88`
- LR：`0xffffbb37d464`
- libc mapping base：`0xffffbb2e0000`
- PC offset：`0x92f88`，符号解析为 `timer_settime`
- LR offset：`0x8d464`，符号解析为 `sem_clockwait`
- 对 PC 附近反汇编观察到：`add x0,x24,#0x6f0; str x26,[x0,#32]`

这些早期 SIGSEGV 发生在后续受控测试之前。它们说明早期探针程序崩溃，不能据此认定 NPU 已经开始或完成推理。

### 3.2 Runtime 初始化与输入准备：成功

后续测试在 `/opt/panther-npu-test` 使用 RKNN Runtime 2.3.2，内核驱动版本 0.9.8。用户提供的实机输出摘要：

| 步骤 | 结果 | 状态 |
|---|---|---|
| Model size | 4,470,313 bytes | 已验证 |
| `rknn_init()` | 返回 0 | 成功 |
| Input | `1x224x224x3`，TYPE=2 | 已设置 |
| `rknn_inputs_set()` | 返回 0 | 成功 |
| `rknn_run()` | 返回 -1，failed submit | 失败 |

该次运行进程退出码为 1。运行期间 NPU 状态为 power=on、load=99%。这与早期 SIGSEGV 探针不同：这一次已经通过 Runtime 初始化和输入设置，并进入任务提交/执行阶段。

### 3.3 任务超时与复位后的状态

同次失败运行的日志摘要：

- 任务等待/超时约 6 秒。
- IRQ status = 0。
- IRQ raw status = 0。
- 随后执行 soft reset，日志中的 reset number 为 2。
- 复位后观察到 power=off、load=0%、reset=on。
- IRQ 计数为 1。
- 频率读数约 594 MHz / 600 MHz（对应不同 clock 读数，不应混为同一个时钟对象）。

**注意：** 这些数据证明 Runtime 已初始化、输入已设置、任务提交失败并经历超时/复位；不能单凭 `rknn_run()=-1` 断言硬件完成了一次推理。IRQ status/raw status 均为 0 是该次超时现场的观测值，不等于正常完成中断。

## 4. 关于“第一次推理成功”的证据状态

用户在当天后续讨论中明确表示，第一次曾经完成正常推理，并据此要求重点检查任务完成后的清理、软复位及下一次任务恢复。

但当前可检索到的原始测试输出中，尚未找到能够独立确认那次成功推理的完整 `rknn_run()=0`、输出读取或模型结果记录。因此本报告将其保留为**用户报告的历史现象，原始成功日志待补齐**；不把它与本次 `rknn_run()=-1` 的失败测试合并，也不把它写成已由现存日志证实的事实。

## 5. 当前流程判定

| 流程环节 | 当前证据 | 判定 |
|---|---|---|
| Runtime 文件准备 | AArch64、依赖检查通过、文件哈希已记录 | 已验证 |
| DRM 驱动接口查询 | 返回 RKNPU 0.9.8 信息；早期探针有 WARN 栈 | 部分验证 |
| `rknn_init()` | 返回 0（Runtime 2.3.2） | 已验证 |
| 输入设置 | `rknn_inputs_set()=0` | 已验证 |
| `rknn_run()` 任务提交/执行 | 返回 -1，failed submit | 失败 |
| NPU 运行状态 | 运行期间 power on、load 99% | 已观察 |
| 中断完成 | 超时现场 IRQ status/raw status 均为 0 | 未证明完成 |
| 超时后复位 | soft reset number=2；复位后 power off、load 0%、reset on | 已观察，复位完整性仍需按流程核对 |
| 再次提交 | 本记录没有可确认的成功重试结果 | 未验证 |
| 首次成功推理历史 | 用户报告曾成功；可检索原始成功输出缺失 | 待补原始证据 |

## 6. 对后续分析的约束

后续分析应顺着实际执行流程，不把未走到的异常分支扩展成当前根因：

1. 以本次已证实的路径为起点：`rknn_init()=0` → `rknn_inputs_set()=0` → `rknn_run()=-1` → failed submit / 约 6 秒超时 → IRQ status/raw status=0 → soft reset。
2. 先确认 `rknn_run()` 对应的 ioctl/提交入口、返回码映射和驱动日志之间的对应关系。
3. 再沿该次实际任务的提交、硬件启动、IRQ、超时和复位顺序核对状态传递。
4. 只有当实际流程触及某个清理/并发分支时，才深入分析该分支；静态代码中的潜在竞态不得直接写成本次故障事实。
5. 暂不据此更换驱动、启用 devfreq、切换时钟源、修改 DTB/IOMMU 或安装其他软件。

## 7. 与既有文档的关系

- 本报告是 2026-12-14 Runtime preflight 的后续实机结果补充。
- 早期 preflight 中“Runtime 未安装、实际推理尚未执行”的描述只代表当时检查时点；不能覆盖本报告记录的后续安装/测试结果。
- 驱动加载、devfreq 构建边界及电源/时钟静态审计仍以各自专项报告为准。
