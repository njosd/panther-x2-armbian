# N6 — iMac 对端抓包夹具准备完成报告

- 日期：2026-12-01
- 项目：Panther X2 G6-B TX Diagnostics
- 分支：project-g6-b-tx-diagnostics
- 结果：N6 COMPLETE（捕获接口与二层拓扑前置条件已确认；尚未启动抓包）

## 1. iMac 只读检查结果

用户在 iMac 执行 `networksetup -listallhardwareports`、`ifconfig -a`、`command -v tcpdump` 和 `tcpdump --version`，结果如下：

| 项目 | 已观察结果 |
|---|---|
| 首选捕获接口 | `en0`（Hardware Port: Ethernet） |
| en0 MAC | `9c:5c:8e:bb:bf:b9` |
| en0 flags | `UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST` |
| en0 链路 | `1000baseT <full-duplex,flow-control,energy-efficient-ethernet>` |
| en0 status | `active` |
| en0 IPv4 | `192.168.9.50/24` |
| 备用接口 | `en1`，status inactive，不用于本轮 |
| tcpdump | `/usr/sbin/tcpdump` |
| tcpdump 版本 | `4.99.1`，Apple build 148；libpcap 1.10.1 |

## 2. 拓扑确认

用户明确确认：Panther X2 与 iMac 接在同一台二层交换机；该交换机没有 VLAN 功能。

结合 N5 已冻结的 sender 规格（单帧 Ethernet-II broadcast，EtherType `0x88b5`），iMac `en0` 是合理的独立对端观察点。普通二层交换机应将广播帧泛洪到同一广播域的活动端口，因此不存在已知 VLAN 分隔条件。

此结论是基于用户提供的拓扑和接口状态作出的抓包可见性前置判断，不等于已实际观察到 Panther 帧；交换机端口状态、线缆路径和真实帧到达仍由后续 pcap 验证。

## 3. N6 出口判定

- 捕获接口唯一确定为 `en0`，不再猜测或轮询接口。
- 捕获接口 MAC、活动状态、千兆链路和 tcpdump 可用性均已确认。
- 同一二层交换机、无 VLAN 的拓扑已由用户确认。
- N6 前置条件满足，状态 COMPLETE。

## 4. 明确未执行事项

- 未启动 tcpdump。
- 未创建 pcap 文件。
- 未向 Panther 发送数据包。
- 未启用 trace event、注册 kprobe 或挂载 tracefs。
- 未修改 iMac 或 Panther 网络配置。
- N7 单帧发送及 trace 收集仍需独立、明确的当次授权；N4/N5/N6 均不构成发送授权。

## 5. N7 准备建议（不构成授权）

下一步可准备 N7 单帧操作单，固定：
1. iMac 捕获接口 `en0`、过滤器 `ether proto 0x88b5` 和一个全新的 pcap 输出路径；
2. 本轮唯一且从未使用过的 8 位十六进制 run_id，sequence 固定为 1；
3. Panther 端发送器实际参数、当前接口/MAC/link 只读预检；
4. trace event/probe 启用、采集、关闭和清理的明确范围；
5. 先启动 iMac 抓包，再进行唯一一次发送，完成后停止抓包并离线校验 pcap。

在用户明确授权 N7 前，不启动 tcpdump、不执行发送器、不挂载 tracefs、不启用事件或探针。
