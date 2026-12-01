# G6-B N3：Tracefs 准入与临时挂载操作单（未执行 / HOLD）

- 日期：2026-12-01
- 状态：**Etcher PREPARE-ONLY ARTIFACT READY — WAITING FOR SU08G WRITE AND N3 MOUNT AUTHORIZATION**
- 目标：只验证运行时 tracefs 可挂载、可读取、可正常卸载
- 物理介质边界：仅 SU08G；SN64G/eMMC 禁止触碰

## 1. 当前已知条件

- G6-B RAM-only Linux 6.18.63 运行环境曾成功启动；运行时目录 `/sys/kernel/tracing` 存在但当时为空，tracefs 未挂载。
- G6-B 精确内核配置包含 `CONFIG_TRACEPOINTS`、`CONFIG_KPROBES`、`CONFIG_KRETPROBES`、`CONFIG_KPROBE_EVENTS`、`CONFIG_EVENT_TRACING`、`CONFIG_TRACING`。
- PREPARE-ONLY initramfs 工具包已在 Actions run 46612114431 构建成功，包含 trace controller 与 BusyBox `umount`/`rmdir` applets；但该 artifact 不是 Etcher 镜像，未烧录 SU08G。
- 当前已烧录的旧 G6-B 镜像不包含新增 trace controller 和 `umount`/`rmdir` applets。**不得使用旧镜像进入 N3**。
- 新 N3 专用 Etcher PREPARE-ONLY 工件已成功生成：Actions [run 46630546461](https://github.com/njosd/panther-x2-armbian/actions/runs/46630546461)，artifact `panther-x2-g6-b-SU08G-Etcher-image-PREPARE-ONLY`，ID `15478507555`，ZIP SHA256 `a715fdd60e3ddecd5fdef03f468aad2f56eb604c209ed3e908b366ce7d7dd5c1`，大小 16,238,985 bytes，过期日 2026-12-31。
- 封装验证确认：GPT、U-Boot、G6-A 基线 `Image`/DTB/`boot.scr`/`boot.cmd` 保持不变；只替换 `uInitrd` 并更新 `TEST-INFO.txt`。新 `uInitrd` SHA256 `52cb891051717eacadcfbee27e75ee141ce3514afc88c47dc5c12f4469865890`。
- 该 Etcher 工件沿用 G6-A 基线内核，不包含 D1 新增 MAC-loopback 内核补丁；**只用于 N3 tracefs 准入，不用于 L1 MAC loopback**。D1 Image 仍须另行制作独立启动工件。
- 工件已生成但未写入任何物理介质；SU08G 尚未写入，Panther 尚未启动新工件。

## 2. 本节点严格范围

允许范围（仅在当次授权后）：
1. 读取 `/proc/mounts` 与 `/sys/kernel/tracing` 当前目录状态。
2. 若 tracefs 未挂载，临时挂载到现有 `/sys/kernel/tracing`。
3. 只读 `available_events`、net/DMA/skb 事件目录与 format 文件。
4. 卸载本次创建的 tracefs mount，并确认 mount table 恢复。

本节点不包含：
- 不挂载 debugfs（除非后续独立证明确需且另行授权）；
- 不写 `tracing_on`、`set_event`、`current_tracer`、`kprobe_events`、`trace_marker`；
- 不启用事件、不注册/注销探针；
- 不接口 down/up，不改地址、路由、服务；
- 不发包，不运行 MAC/PHY 环回；
- 不写持久存储，不触碰 SN64G/eMMC。

## 3. 进入条件

全部满足才可开始：
1. 为 PREPARE-ONLY initramfs 生成单独 Etcher 镜像；此动作目前尚未执行。
2. 用户明确授权将该镜像写入 SU08G；写卡前再次核对设备身份、容量和目标介质。
3. 由 SU08G 启动后确认仍为预期 G6-B RAM-only 环境、Linux 6.18.63、eth0/PHY 状态与基线一致。
4. 确认 tracefs 未被其他组件挂载；若已挂载，停止并只读检查，不覆盖。
5. 用户对本轮 tracefs 临时挂载、仅读范围和卸载动作明确授权。

## 4. 授权后的建议命令顺序（本文件仅记录，不代表授权）

先只读检查：

```sh
cat /proc/mounts
ls -la /sys/kernel/tracing
```

若确认 `/sys/kernel/tracing` 未挂载且 mountpoint 可用，才执行：

```sh
mount -t tracefs tracefs /sys/kernel/tracing
cat /proc/mounts
cat /sys/kernel/tracing/available_events
ls /sys/kernel/tracing/events/net
ls /sys/kernel/tracing/events/dma
ls /sys/kernel/tracing/events/skb
```

读取必要 format 文件后，按实际存在的事件目录记录，不假定所有事件均可用。整个过程中不写任何 tracing 控制文件。

完成后只卸载本轮创建的挂载：

```sh
umount /sys/kernel/tracing
cat /proc/mounts
ls -la /sys/kernel/tracing
```

卸载失败或 mount table 未恢复时立即停止，不尝试其他卸载方式，不继续 N4。

## 5. 结果记录模板

- 设备/启动工件 SHA256：
- SU08G 身份确认：
- Kernel release / build-id：
- 初始 mount table：
- tracefs mount 命令与返回值：
- 实际 available_events：
- 实际读取的 event format：
- 卸载返回值：
- 最终 mount table：
- 异常与未完成清理：
- 本轮是否发生任何接口状态变化/发包：必须为否

## 6. 当前结论

本操作单已准备，N3 专用 Etcher PREPARE-ONLY 工件也已构建并完成云端校验，但**没有执行任何 Panther 操作**。SU08G 尚未写入新工件，tracefs/debugfs 均未挂载，事件与 kprobe 均未注册。N3 继续 HOLD：下一步需要用户明确授权写入 SU08G；启动后，tracefs 临时挂载/读取/卸载仍须另行当次授权。
