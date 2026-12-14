# Panther X2 SCMI Clock 被动追踪记录

日期：2026-12-14

## 1. 目的与边界

在 Panther X2（192.168.9.6）运行中的 NB 6.1.194 系统上，使用 tracefs 对自然发生的 SCMI Clock 通信进行短时被动观察，以判断 Linux 是否实际向当前 BL31 发送 NPU 时钟请求。

本次没有主动调用 SCMI API，没有执行 NPU 测试，没有加载 RKNPU 模块，没有修改 DTB、时钟、电压、电源域或设备配置。

## 2. 追踪前状态

追踪前只读检查确认：

- `current_tracer=nop`
- `tracing_on=1`
- 本次涉及的 SCMI 与 clk tracepoint 全部为 disabled
- 相关 event filter 均为 none
- 原 trace buffer 为 0 条记录

因此本次没有覆盖已存在的 trace 记录，也没有接管其他已启用的 SCMI/clk 事件。

## 3. 协议 ID 勘误

此前曾把启动日志中的 `prot_id:16` 解释为 SCMI Clock Protocol，这是错误的。

- SCMI BASE protocol：`0x10`（十进制 16）
- SCMI CLOCK protocol：`0x14`（十进制 20）

本次追踪正确使用 `protocol_id == 20` 过滤 SCMI 事件。

## 4. 本次观测配置

临时启用：

- SCMI：`scmi_msg_dump`、`scmi_xfer_begin`、`scmi_xfer_end`、`scmi_rx_done`、`scmi_xfer_response_wait`、`scmi_fc_call`
- Clock：`clk_set_rate`、`clk_set_rate_complete`、`clk_enable`、`clk_enable_complete`、`clk_disable`、`clk_disable_complete`

SCMI 事件过滤为 `protocol_id == 20`；Clock 事件过滤为 `name == "clk_scmi_npu"`。观察窗口 60 秒。

脚本结束时关闭本次启用的事件并清除临时过滤器；输出显示 `Temporary event settings restored.`

## 5. 运行时观察结果

60 秒窗口内捕获 80 条事件。可见 SCMI Clock 消息：

- `msg_id=0x05`：CLOCK_RATE_SET
- `msg_id=0x06`：CLOCK_RATE_GET
- 所有可见请求的 clock ID 字段均为 `0`（负载开头 `00000000`）
- 对应传输结束状态均为 `s=0`
- 未观察到 `msg_id=0x07`（CLOCK_CONFIG_SET）
- 未观察到 clock ID 2 的 RATE_SET / RATE_GET 请求
- 由于 clk 事件过滤仅匹配 `clk_scmi_npu`，本次没有捕获到 NPU 时钟框架事件

代表性序列：

- seq `01BB`：CLOCK_RATE_SET，clock ID 0，响应状态 0
- seq `01BC`：CLOCK_RATE_GET，clock ID 0，响应频率负载，响应状态 0

后续序列 `01BD` 至 `01CA` 同样表现为对 clock ID 0 的 RATE_SET / RATE_GET，状态成功。

## 6. 结论及其边界

### 已验证

1. 当前 Linux 能通过 SCMI CLOCK protocol 与活动 BL31 完成 RATE_SET 和 RATE_GET 请求/响应。
2. 本次捕获到的请求针对 clock ID 0，且 SCMI 返回状态为成功（0）。
3. 60 秒自然运行窗口内，没有捕获到 NPU 时钟请求（包括候选 ID 2），也没有捕获到 CLOCK_CONFIG_SET。
4. 这与此前 `clk_scmi_npu` 的 prepare/enable count 为 0、consumer 为 deviceless 的状态一致。

### 尚未验证

1. 当前活动 BL31 的 clock ID 到固件时钟名称的完整映射表。
2. 当前 BL31 中 NPU SCMI clock ID 2 的 set_rate/get_rate/set_status callback 注册关系。
3. Linux 是否能够成功对 NPU ID 2 执行 RATE_SET、RATE_GET 或 CONFIG_SET。
4. NPU bus de-idle、电源域上电、NPU 寄存器访问及实际推理能力。

公开 Rockchip RK3568 SCMI 参考代码曾使用 NPU clock ID 2，但这不是当前活动 Panther BL31 的精确源码证明。当前活动 BL31 的静态反汇编已找到疑似 NPU PVTPLL/CRU CLKSEL_CON7 rate-set 机器码路径，但尚未把它与 SCMI clock descriptor 的 ID 2 callback 指针闭环。

## 7. 下一步建议

优先做离线、只读的 Linux SCMI clock provider 源码/设备树映射核查，确认 Linux 侧时钟 ID 与名称的建立方式，并与活动 BL31 的静态反汇编证据交叉核对。

不要为了制造观测事件而主动发送 CLOCK_RATE_SET 或 CLOCK_CONFIG_SET；不要加载 RKNPU 模块、应用 overlay 或修改时钟/电压/电源状态。只有在 Linux 侧映射与固件 callback 证据进一步闭环后，才重新评估是否需要独立 TF 环境中的受控实机验证。
