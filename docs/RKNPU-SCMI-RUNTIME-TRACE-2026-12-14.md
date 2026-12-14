# Panther X2 SCMI Clock 被动追踪记录

日期：2026-12-14

## 1. 目的与边界

在 Panther X2（192.168.9.6）运行中的 NB 6.1.194 系统上，使用 tracefs 对 SCMI Clock 通信进行被动观察，确认 Linux 时钟名称与活动 BL31 的 clock ID 映射。

没有加载 RKNPU 模块，没有执行 NPU 推理，没有修改 DTB、时钟频率、电压、电源域或设备配置。最后一次读取通过 Linux 已注册的 debugfs 时钟只读属性触发 CLOCK_RATE_GET；没有发送 RATE_SET 或 CONFIG_SET。

## 2. 追踪前状态与协议 ID

追踪前确认 `current_tracer=nop`、`tracing_on=1`，相关 SCMI/clk 事件全部关闭、过滤器为 none、trace buffer 为空。

协议 ID 勘误：

- SCMI BASE protocol：`0x10`（十进制 16）
- SCMI CLOCK protocol：`0x14`（十进制 20）

因此 SCMI Clock 事件使用 `protocol_id == 20` 过滤。

## 3. 首轮 60 秒自然运行观测

临时启用 SCMI 消息/传输事件和 clk 事件，观察 60 秒。结束时关闭本次启用的事件并清除过滤器，脚本报告 `Temporary event settings restored.`

捕获到 CLOCK_RATE_SET（`msg_id=0x05`）和 CLOCK_RATE_GET（`msg_id=0x06`），请求的 clock ID 均为 0，传输返回状态为 0；未观察到 CLOCK_CONFIG_SET（`msg_id=0x07`）。由于 clk 事件只过滤 `clk_scmi_npu`，当时没有捕获到 NPU clk 事件。

NB 6.1.194 的 `drivers/firmware/arm_scmi/clock.c` 定义 RATE_SET 负载顺序为 `flags | clock_id | rate_low | rate_high`，RATE_GET 请求负载为单个 clock_id。因此 RATE_SET 负载前两个 32 位字段为 0，第二字段才是 clock ID；首轮自然流量确实是 ID 0。

## 4. Linux SCMI clock ID 与名称机制

固定内核源码：

- Repository：`unifreq/linux-6.1.y`
- Commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- `drivers/firmware/arm_scmi/clock.c`
- `drivers/clk/clk-scmi.c`

SCMI clock provider 按固件时钟枚举索引调用 CLOCK_ATTRIBUTES；固件返回时钟名称。clock provider 将索引赋给 `sclk->id`，注册时钟名称取自固件返回的 `sclk->info->name`。因此，Linux 的 `clk_scmi_npu` 是固件 CLOCK_ATTRIBUTES 提供的名称，而其 SCMI ID 是对应枚举索引。

## 5. 定向只读查询：已确认 clk_scmi_npu = ID 2

随后对 `/sys/kernel/debug/clk/clk_scmi_npu/clk_rate` 执行了一次只读 `cat`，同时临时启用 SCMI Clock 的 `scmi_msg_dump`、`scmi_xfer_begin`、`scmi_xfer_end`，过滤 `protocol_id == 20`。

命令返回：

```
594000000
```

同一时刻捕获到：

```
scmi_xfer_begin: pt=14 msg_id=06 seq=0213
scmi_msg_dump: pt=14 t=CMND msg_id=06 seq=0213 s=0 pyld=02000000
scmi_msg_dump: pt=14 t=RESP msg_id=06 seq=0213 s=0 pyld=80b8672300000000
scmi_xfer_end: pt=14 msg_id=06 seq=0213 s=0
```

解码：

- `pt=14` 为十六进制协议 ID 0x14，即 SCMI CLOCK。
- `msg_id=06` 为 CLOCK_RATE_GET。
- 请求负载 `02000000` 是小端 clock ID 2。
- 响应负载前 8 字节 `80b8672300000000` 是小端 64 位频率值 594,000,000 Hz。
- `scmi_xfer_end s=0` 表示 SCMI 请求成功。

这条请求由执行 `cat` 的 `cat-9891` 进程触发，时间、请求负载和 sysfs/debugfs 返回值相互对应。

**结论：已在当前活动 Panther BL31 上运行时确认 Linux 时钟 `clk_scmi_npu` 对应 SCMI CLOCK ID 2；固件对 ID 2 的 RATE_GET 返回成功，频率为 594 MHz。**

这同时确认了 Linux 侧名称、Linux provider 时钟对象 ID、活动固件 CLOCK_RATE_GET 三者的映射闭环。此前公开 Rockchip 参考代码中的 NPU ID 2 线索，现在已有本机运行时证据，不再只是推测。

## 6. 当前验证边界

### 已验证

1. 当前 Linux 与活动 BL31 的 SCMI CLOCK 通信正常；CLOCK_RATE_GET 对 ID 2 返回状态 0。
2. `clk_scmi_npu` 对应 clock ID 2。
3. 当前固件对 ID 2 报告的频率为 594 MHz。
4. 首轮自然流量中 ID 0 的 RATE_SET / RATE_GET 请求均成功。
5. 本次没有执行 NPU 时钟设置、时钟启停、模块加载或推理。

### 尚未验证

1. 活动 BL31 对 NPU ID 2 的 CLOCK_RATE_SET 是否成功，以及是否确实改变 NPU PVTPLL/CRU 时钟。
2. 活动 BL31 对 NPU ID 2 的 CLOCK_CONFIG_SET（启用/禁用）是否成功。
3. Linux NPU genpd / bus de-idle、电源域上电和 NPU 寄存器访问是否可用。
4. RKNPU 驱动加载、DMA/IOMMU、RKNN runtime ABI、实际推理和稳定性。
5. 当前 594 MHz 是固件报告的时钟速率；本次 RATE_GET 不是独立频率计测量，也不证明 NPU 正在执行任务。

当前活动 BL31 的静态反汇编已确认存在直接配置 NPU PVTPLL 与 CRU CLKSEL_CON7 的机器码路径，但其 SCMI descriptor callback 注册关系仍未闭环。

## 7. 下一步建议

继续优先做离线静态核对：追踪活动 BL31 中 clock ID 2 对应的 CLOCK_RATE_SET/CLOCK_CONFIG_SET callback 注册关系，并与已确认的 NPU rate-set 机器码路径对应。

不要为了制造事件而主动发送 NPU CLOCK_RATE_SET 或 CLOCK_CONFIG_SET；不要加载 RKNPU 模块、应用 overlay 或修改时钟/电压/电源状态。若后续确需验证写操作，必须另行制定独立 TF、可恢复、明确授权的受控测试方案。
