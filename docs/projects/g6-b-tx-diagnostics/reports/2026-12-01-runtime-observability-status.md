# G6-B 运行时 TX 观察与 tracefs/debugfs 准备状态（2026-12-01）

## 1. 本轮目标

在不发送新帧、不改变接口状态、不挂载文件系统的前提下，检查 G6-B RAM-only 环境是否已经提供 tracefs、debugfs 和 STMMAC debugfs 观察入口，并将 G6-B 从一次性单帧测试扩展为独立的 TX 诊断工作流。

## 2. 只读检查结果

目标机执行：

```sh
cat /proc/mounts
ls /sys/kernel/tracing
ls /sys/kernel/debug
ls /sys/kernel/debug/tracing
ls /sys/kernel/debug/stmmaceth/eth0
```

### 已观察到

- `/proc/mounts` 仅显示 rootfs、proc、sysfs：
  - `rootfs / rootfs rw,size=1874456k,nr_inodes=468614 0 0`
  - `proc /proc proc rw,relatime 0 0`
  - `sysfs /sys sysfs rw,relatime 0 0`
- `/sys/kernel/tracing` 目录列表为空（无可见 tracefs 内容）。
- `/sys/kernel/debug` 目录列表为空（无可见 debugfs 内容）。
- `/sys/kernel/debug/tracing` 不存在。
- `/sys/kernel/debug/stmmaceth/eth0` 不存在。

### 结论边界

当前只能得出 **tracefs/debugfs 未挂载或当前不可见**。这不能证明内核未编译 tracing/debugfs，也不能证明 STMMAC debugfs 功能不可用。没有执行 mount、接口 down/up、trace event 注册、kprobe 注册或任何控制文件写入。

## 3. 与本轮之前目标机证据合并

以下内容来自本轮此前的 G6-B 实机运行记录；不在本轮重复测试：

### 已验证

- G6-B RAM-only initramfs 成功启动，Linux 6.18.63+，Panther X2，4 CPU，4 GiB RAM。
- `eth0` 由 `rk_gmac-dwmac fe010000.ethernet` 驱动，RTL8211F PHY attach 成功。
- 执行 `ip link set dev eth0 up` 后，内核报告 RGMII、1Gbps/Full、flow control rx/tx；carrier=1、operstate=up。
- `/bin/g6b-tx-once --check-only` 在目标机成功创建 AF_PACKET/SOCK_RAW socket 并完成接口 ioctl；输出 ifindex=2、flags=0x1043、MAC=b2:e3:de:b4:80:25，且明确 `sendto_calls=0; packet_transmitted=0`。
- iMac en0（与 Panther 接在同一 LAN switch）对 EtherType 0x88b5 的抓包，以及之后按 Panther 源 MAC 过滤的抓包，均未观察到测试帧。
- 已授权并执行三次单帧发送；不再将此前授权视为持续授权。后续发送必须重新取得明确授权。
- 在前两次发送之后读取到的统计值为 tx_packets=2、tx_bytes=120、tx_errors=0、tx_dropped=0；第三次发送之后没有重新读取该组统计，因此不得推断第三帧计数。
- 接收侧统计曾显示 rx_packets=981、rx_bytes=71569、rx_dropped=981、rx_errors=0、rx_crc_errors=0。该数据不用于判断本轮 TX 成败。

### 证据含义

- AF_PACKET check-only 通过证明目标机的 socket/ioctl 前置路径可用，不证明真实 TX。
- TX 计数增长和 sendto 成功（若成功返回）不证明帧已经从 PHY 引脚发出或到达交换机。
- iMac 抓包未见帧，说明该抓包点没有观察到目标帧；在没有交换机镜像口/线路测量前，不能据此直接定位为 MAC、PHY、磁性器件、线缆或交换机端口故障。

## 4. 精确内核构建的 tracing 能力静态证据

本轮已检查与 G6-B 实机所用内核 lineage 对应的 G5-A1 完整构建证据 artifact（不是从通用内核推测）。构建清单标识：

- kernel_version=6.18.63
- kernel_source_commit=aee4e352a15d636cbc484f56819c6e59474dfd9f
- patch_series=A1,B,A2,A3
- G5-A1 driver config：STMMAC + Rockchip + MDIO + PHY enabled
- runtime GMAC activation：disabled；复用冻结的 G4-P1 DTB

实际 `kernel.config` 可见：

- `CONFIG_IKCONFIG_PROC=y`
- `CONFIG_KALLSYMS=y`
- `CONFIG_PERF_EVENTS=y`
- `CONFIG_TRACEPOINTS=y`
- `CONFIG_KPROBES=y`
- `CONFIG_KRETPROBES=y`
- `CONFIG_DEBUG_FS=y`
- `CONFIG_EVENT_TRACING=y`
- `CONFIG_TRACING=y`
- `CONFIG_KPROBE_EVENTS=y`
- `CONFIG_FUNCTION_TRACER` 未启用
- `CONFIG_KALLSYMS_ALL` 未启用

实际符号表包含：

- `stmmac_xmit`
- `stmmac_tx_clean.constprop.0`
- `dwmac4_set_tx_owner`
- `dwmac4_wrback_get_tx_status`
- `dwmac4_dma_start_tx`
- `dwmac4_set_tx_tail_ptr`
- `stmmac_reset`
- `__tracepoint_net_dev_queue`
- `__tracepoint_net_dev_start_xmit`
- `__tracepoint_net_dev_xmit`
- `__tracepoint_dma_map_phys`
- `__tracepoint_dma_unmap_phys`
- `__tracepoint_kfree_skb`
- `__tracepoint_consume_skb`

同一 vmlinux 带 DWARF5 调试信息。使用该 vmlinux 的 DWARF 解析得到 `struct sk_buff.len` offset 104、`struct sk_buff.data` offset 192；`struct dma_desc` 为 16 bytes，des0/des1/des2/des3 offset 分别为 0/4/8/12。该证据说明后续可设计精确的 kprobe 参数/结构字段观测，但尚未在目标机注册探针。

**重要限制：** `CONFIG_FUNCTION_TRACER` 未启用，因此不能把 function tracer/function_graph 作为本内核的方案。优先使用已启用的静态 tracepoints 和 kprobe/kretprobe events。静态配置与符号存在不等于 tracefs 已挂载或目标机运行时注册成功。

## 5. 候选根因与当前状态

6.1.116 与 6.18.63 的 DWMAC4 reset 路径源码对照发现一个候选差异：6.1.116 在 reset 前等待 1500ms，并将 DMA reset 失败作为致命错误；6.18.63 没有该等待，reset 失败时 warning 后继续初始化。

当前 G6-B dmesg tail 未见 `Failed to reset the dma` 警告，但没有捕获 `stmmac_reset()` 的实际返回值。因此：
- reset 差异：**候选，未证实**；
- 不能因为 TX 对端未见帧就直接增加 delay、改变 reset 逻辑或回退黄金版本；
- 若后续需要捕获 reset 返回值，通常需在受控接口重新 open 时观测；这涉及接口状态转换，必须另行说明并取得明确授权。

## 6. 下一步顺序（不自动授权）

1. 先基于当前精确 vmlinux、System.map、kernel.config 和 DWARF，形成只读 tracepoint/kprobe 事件配置方案，明确每个点的字段、关联方式和预期输出。
2. 提交最小 runtime 操作计划：临时挂载 tracefs/debugfs、启用所需事件/注册 kprobe、读取 trace 输出、清理事件并卸载；列明每个写入 tracefs 的动作及风险。
3. 获得用户明确授权后，才执行临时挂载和 tracing 注册。不得把它称为“纯只读”，因为挂载和事件注册会改变运行时状态。
4. 先验证 tracing 能工作，不发送数据帧。
5. 之后若要重新执行同帧 A–G 跟踪，必须先启动 iMac tcpdump，再由用户明确授权一次单帧发送。
6. 如果软件链路证据到达 DMA completion/reclaim，但对端仍无帧，下一阶段应考虑交换机镜像口或示波器等外部物理层补证，而不是直接改驱动。

## 7. 当前项目状态

- G6-B 已从单帧 smoke test 扩展为独立 TX 诊断工作流。
- 当前分支：`project-g6-b-tx-diagnostics`。
- G6-B 的原始镜像、发送器和 CI 构建报告继续保留在原报告路径；本项目 README 作为入口。
- 当前工作停在 tracefs/debugfs runtime observability 准备阶段。
- 无新的帧发送授权；无接口 down/up 授权；无 tracefs/debugfs mount 或 kprobe/event 注册授权。
