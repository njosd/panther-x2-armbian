# G6-B N2 收尾：RAM-only trace 控制、采集与清理设计（2026-12-01）

- 状态：N2 静态设计完成；N3 仍为 HOLD，等待单独授权
- 范围：仅离线设计与仓库文档；未访问 Panther、未构建/烧录、未挂载 tracefs/debugfs、未注册事件/探针、未发送数据帧
- 目标：一次性准备最小 trace 控制/采集工具，避免多轮镜像改动；不把设计完成误认为设备操作授权

## 1. 设计结论

采用一个 RAM-only shell 控制脚本，按明确子命令分阶段执行，不提供自动化的一键全流程：

| 子命令 | 对应阶段 | 允许动作 | 当前授权状态 |
|---|---|---|---|
| 无参数 / help | 默认 | 仅显示帮助 | 不需要额外授权 |
| status | N2/N3 | 只读显示挂载、tracing_on、脚本状态 | 不需要额外授权；只在目标机实际运行时才有信息 |
| mount | N3 | 创建专属挂载点（若不存在）并临时挂载 tracefs | HOLD，需单独授权 |
| inspect | N3 | 只读读取 available_events、选定事件 format、符号/探针可见性 | HOLD，需单独授权 mount 后执行 |
| register | N4 | 设置过滤器并逐项注册本项目静态事件及动态探针 | HOLD，需单独授权 |
| start | N7 | 清空本轮 trace buffer、保存起始 stats、启用选定事件/全局 tracing、写 BEGIN marker | HOLD，需 N7 授权 |
| stop | N7 | 写 END marker、停止 tracing、关闭本项目启用的事件 | HOLD，需 N7 授权 |
| capture | N7 | 保存 trace 与采集后 per-CPU stats 到 /tmp | HOLD，需 N7 授权 |
| cleanup | 对应阶段退出 | 仅撤销本脚本实际创建/启用的资源 | 每阶段结束时明确执行；不得清理外部资源 |

脚本不设置默认 mount、不设置默认 register、不自动 start、不调用 sender。实际单帧发送仍由独立的 `panther-abcd-tx` 命令完成，并且必须在 iMac tcpdump 已运行且用户对当次单帧明确授权后执行。

## 2. 状态隔离与前置检查

脚本状态只写入 RAM 的 `/tmp/g6b-trace-state/`；trace、stats 和日志也只写入 `/tmp`。不得挂载持久分区，不得写块设备。

### 2.1 挂载所有权

- mount 前只读解析 `/proc/mounts`，确认 `/sys/kernel/tracing` 当前没有任何挂载。
- 若目标已挂载（无论类型是否为 tracefs），直接停止；不接管、不卸载、不覆盖。
- 若目录不存在，才创建并记录 `mountpoint_owned=1`；若目录原本存在，记录 `mountpoint_owned=0`。
- 仅在 `mount -t tracefs tracefs /sys/kernel/tracing` 成功后记录 `tracefs_mount_owned=1`。
- cleanup 只有在本脚本持有 mount 所有权、tracing 已停止、事件和探针已撤销后，才执行 umount；只有本脚本创建的空目录才 rmdir。
- mount 失败时保留原有目录，不尝试卸载或删除任何非本脚本资源。

### 2.2 防止接管已有 tracing 会话

在 register/start 前检查：
- `tracing_on` 必须为 `0`。
- 所有现有 trace event 的 `enable` 文件必须为 `0`；发现任一非零即停止，不通过“先关掉它”来抢占 tracing。
- 本项目目标事件必须未启用，filter 必须处于默认无过滤器状态（预期读取为 `none`）；否则停止，不覆盖原 filter。
- 本项目动态 probe group/name 必须不存在；发现重名即停止，不删除、不复用。
- 检查只读，不为通过检查而更改任何现有状态。

由于 tracefs 的 `tracing_on` 是全局控制，不能只检查本项目事件；必须确认没有其他已启用事件会被意外带入本轮采集。若目标内核运行时目录结构与预期不符，停止并归档实际输出，不猜路径。

## 3. 事件和探针注册事务

注册阶段使用固定且唯一的 G6-B group/name。每个写操作都单独检查返回状态：

1. 再次确认 tracing_on=0、目标事件 enable=0、filter 为 none、probe 名称不存在。
2. 为静态事件逐个写入已经核验的 filter；只有写入成功才将该 filter 记入本脚本 ledger。
3. 动态 kprobe/kretprobe 按已审定顺序逐个注册；每条注册命令成功后立即把准确的 group/event 名追加到 ledger。
4. 任一 filter 或 probe 注册失败，立即停止后续注册；按 ledger 逆序撤销本次已成功创建的 probe，并只清除本次成功设置的 filter。
5. 回滚时若某一撤销动作失败，保留 ledger 并报告 CLEANUP INCOMPLETE；不继续假装清理成功，也不删除未知对象。
6. 不注册未列入最终探针清单的额外事件，不启用 function_graph/function tracer。

动态探针删除必须按精确 group/event 名执行（例如 kprobe_events 的 `-:g6b/event_name` 形式），禁止使用宽泛通配符或清空整个 kprobe_events 文件。任何 probe 名称或语法与目标运行时不符，都停止在 N4，不临时猜语法。

## 4. start / stop / capture 顺序

### start（N7）

- 要求 mount、inspect、register 均已成功，且状态 ledger 完整。
- 再次确认 tracing_on=0、全局 event enable 无外部活动、目标事件已注册且仍处于 disabled。
- 先把每 CPU stats 基线保存到 `/tmp/g6b-trace-stats-before.txt`。
- 只清空本轮 trace buffer；不修改 buffer_size_kb，不扩大 buffer。
- 只启用 ledger 中登记的目标事件，然后开启 tracing。
- tracing 开启后立即写入唯一 BEGIN marker。marker 写入失败则立即停止 tracing、关闭本项目事件并报告失败，不发送帧。
- start 命令不调用 sender；用户必须在 start 成功后，确认 iMac 抓包已就绪，再单独授权并手动执行唯一单帧发送。

### stop（N7）

- 先写 END marker，再将 tracing_on 置为 0。
- 关闭本脚本本轮启用的目标事件。
- 若 marker 或停止写入失败，仍尽最大努力停止本脚本启动的 tracing，并报告状态不确定；不执行发送重试。

### capture（N7）

- 只允许在 tracing_on=0 后运行。
- 以非消费方式读取 `trace` 到 `/tmp/g6b-trace.txt`；不使用 trace_pipe。
- 保存采集后每 CPU stats 到 `/tmp/g6b-trace-stats-after.txt`。
- 比较前后 `overrun`、`commit overrun`、`dropped events`；任何 CPU 的相关值增加，整轮标记 TRACE INCOMPLETE，缺失事件不得作为数据流断点。
- 原始输出经 UART 传到 iMac 保存并在 iMac 侧计算哈希；Panther 侧不增加 sha256sum、tee、awk、grep、Python、ssh/scp/nc。
- 不在 capture 阶段自动卸载 tracefs 或删除 probe，先确保输出保存，再显式 cleanup。

## 5. cleanup 的幂等性与失败边界

cleanup 逐项读取 ledger，只撤销本脚本明确创建/启用的对象：

1. 若 ledger 表明本脚本启动 tracing 且 tracing 仍开启，写 END/cleanup marker（若可用）并关闭 tracing。
2. 只关闭本脚本 ledger 中记录为已启用的目标事件。
3. 只对本脚本成功设置过的 filter 写清除值（目标内核文档核验的清除语义为写入 `0`）；从未改过的 filter 不触碰。
4. 按注册逆序，仅删除本脚本 ledger 中成功注册的 probe。
5. 逐项确认目标事件 disabled、probe 不再存在；失败则保留 ledger 并报告 CLEANUP INCOMPLETE。
6. 只有上述状态确认安全后，才卸载本脚本挂载的 tracefs。
7. 只有本脚本创建且当前为空的挂载目录才 rmdir。
8. 保留 `/tmp/g6b-trace.txt`、stats 和诊断日志供 UART 导出；不为“清洁目录”删除证据。

脚本不依赖 `rm`、`sed`、`awk`、`grep` 或 `tee`。状态文件通过 shell 重定向更新/截断；ledger 仅记录精确资源名。各阶段显式检查命令结果，不依赖 `set -e` 的隐式退出语义。跨子命令的状态保存在 RAM ledger；单个命令内部发生部分失败时，先回滚本命令已成功的动作，再返回失败。

不使用一个覆盖整个生命周期的 EXIT trap 自动清理：start 成功后 tracing 必须跨越 sender 独立运行，不能因 start 子进程退出就自动停止。每个变更子命令应有局部失败回滚；跨阶段资源由显式 cleanup 管理。

## 6. BusyBox 与一次性 PREPARE-ONLY 工具清单

| 项目 | 决策 | 理由 |
|---|---|---|
| ash/sh、cat、echo、ls、mkdir、mount、printf、test、ip 等现有 applets | 保留 | 已有最小环境足够完成控制、读写文本和接口只读检查 |
| `umount` | 增加 | 完成脚本自有 tracefs mount 的安全卸载 |
| `rmdir` | 增加 | 只删除脚本自建且为空的挂载点目录 |
| `panther-abcd-tx` | 复用既有 G0.5 源码/构建流程，作为独立静态 AArch64 binary 加入 | 已具备 run_id、sequence、digest、完整 frame hex、单次 sendto 与 QEMU self-test；不重造 sender |
| RAM-only trace 控制/采集/清理脚本 | 加入 | 集中控制阶段边界、ledger、采集和回滚 |
| trace-cmd、perf、bpftrace、ethtool、Python、ssh/scp/nc、awk/grep/tee/sha256sum/date | 不加入 | 当前观测设计不需要；iMac 负责保存、哈希和 pcap 解析 |
| Kernel Image、DTB、boot.scr、boot.cmd、U-Boot、GPT | 不改 | 本轮只涉及用户态工具包准备，不改变启动链和内核 |

当前 initramfs 不含 umount/rmdir；其余脚本能力由现有 ash 和 applets 支持。新增 applets 和 sender 只进入一次 PREPARE-ONLY 包；本轮尚未构建该包，也未授权烧录。仅 SU08G 可作为未来测试介质。

## 7. 尚未验证与明确限制

- 脚本控制流程和回滚策略已完成静态设计；脚本本身尚未实现、shellcheck/QEMU 测试或目标机运行。
- N3 尚未验证 tracefs 实际是否可挂载、运行时事件 format 与符号是否可见。
- N4 尚未验证运行时 filter/probe 注册和输出；静态 ABI/源码核验不能代替注册验证。
- tracefs 全局 tracing 状态、event enable 遍历和 mount ownership 检查必须在 N3/N4 依据实际运行时路径确认；路径不符即停止。
- 该脚本不能证明 TXD/TXC 电气波形或帧到达交换机；只有 iMac pcap 对同一 run_id/sequence/hash 的匹配才是当前定义的外部 TX PASS。
- N7 的实际单帧发送没有授权；历史三次授权已耗尽。

## 8. N2 结论与下一节点

N2 的离线设计出口条件已满足：A–G 观测字段、最小静态事件、四个定点动态探针、ARM64 参数 ABI、过滤语法、buffer 丢失判据、Project B 复用清单、一次性工具包边界及 RAM-only 控制/采集/清理事务设计均已形成可复核记录。

**N2：COMPLETE（静态设计完成，不代表运行时验证完成）。**

**N3：HOLD。** 下一步只能先提交独立的 N3 操作单，明确临时挂载 tracefs 的目标、只读检查项、退出清理和风险，再等待用户对 N3 的明确授权。N2 完成不构成 N3/N4/N7、镜像构建/烧录或发送帧的授权。
