# Panther X2 Project A — N8-01 EEE ON/OFF 实机对照结果

**日期：** 2026-12-02  
**测试对象：** Panther X2 / RK3566，Linux 6.18.63+，`eth0`（`fe010000.ethernet`）  
**测试介质/环境：** 已启动的 Project A 3E 增量工具包；iMac 通过 `en0` 抓取 EtherType `0x88b5`  
**状态：** 实机对照完成；结果已恢复 EEE ON。  
**范围：** 只记录 N8-01，不代表 N8-02/N8-03/N8-04 已执行。

## 1. 目的与判据

比较 EEE 开启和关闭时，Panther 通过 `panther-abcd-tx` 发送的单个 64-byte 广播测试帧是否能在 iMac `en0` 上被捕获。

本测试的边界：
- Panther sender 的 `sendto()` 返回 64，只证明帧已提交给内核发送接口，不证明线路送达。
- iMac 抓包出现对应帧，才证明该帧到达了该抓包点。
- 本测试不单独定位帧消失的具体硬件/软件环节。
- 不把本结果解释为 PHY、磁性器件、网线或硬件本体故障结论。

## 2. 测试条件与执行记录

### EEE ON 组

前置状态：
- `ethtool --show-eee eth0`: `EEE status: enabled - active`
- Tx LPI: 1,000,000 us
- Supported/advertised/partner EEE modes: 100baseT/Full、1000baseT/Full
- Link: 1000Mb/s, Full Duplex, auto-negotiation on
- `Link detected: yes`，carrier=1

iMac 抓包：
- Interface: `en0`
- Filter: `ether proto 0x88b5`
- Capture label/file: `N8EEEON01` / `N8EEEON01.pcap`

Panther sender：
- RUN_ID: `e0010002`
- Sequence: 1
- Source MAC: `12:a7:2e:37:97:ce`
- Destination MAC: `ff:ff:ff:ff:ff:ff`
- EtherType: `0x88b5`
- Payload length: 32 bytes
- Frame length: 64 bytes
- Payload digest: `50d61236167b6e06130c5d4acbf7c910bf90ffe119312f8a843ffe72dc0f4a50`
- `sendto_rc=64`, `sendto_errno=0`
- `boundary_A=PASS`
- `wire_delivery=NOT_VERIFIED`

iMac capture result:
- packets captured: 0
- packets received by filter: 1379
- packets dropped by kernel: 0
- PCAP size: 24 bytes (global header only)
- Reading the PCAP with `tcpdump -nn -e -r` showed no packets.

### EEE OFF 组

切换：
- Executed `ethtool --set-eee eth0 eee off`.
- During renegotiation kernel logged Link Down, followed by Link Up at 1Gbps/Full.
- Stable pre-send check: EEE `disabled`; 1000Mb/s, Full Duplex; Link detected=yes; carrier=1.
- Partner EEE modes after disabling were reported as `Not reported`; this is recorded as an observation, not interpreted as evidence that the partner lacks EEE support.

iMac 抓包：
- Interface: `en0`
- Filter: `ether proto 0x88b5`
- Capture label/file: `N8EEEOFF01` / `N8EEEOFF01.pcap`

Panther sender:
- RUN_ID: `e0010001`
- Sequence: 1
- Source MAC: `12:a7:2e:37:97:ce`
- Destination MAC: `ff:ff:ff:ff:ff:ff`
- EtherType: `0x88b5`
- Payload length: 32 bytes
- Frame length: 64 bytes
- Payload digest: `46890dbff9c0a7085a7b0dbefaa9e42a2af91c07a0dc46564588a35b6682bd6f`
- `sendto_rc=64`, `sendto_errno=0`
- `boundary_A=PASS`
- `wire_delivery=NOT_VERIFIED`

iMac capture result:
- packets captured: 0
- packets received by filter: 2167
- packets dropped by kernel: 0
- PCAP size: 24 bytes (global header only)
- Reading the PCAP with `tcpdump -nn -e -r` showed no packets.

## 3. 对照汇总

| 项目 | EEE ON | EEE OFF |
|---|---:|---:|
| Sender RUN_ID | `e0010002` | `e0010001` |
| Sender frame length | 64 bytes | 64 bytes |
| sendto return | 64 | 64 |
| sendto errno | 0 | 0 |
| boundary_A | PASS | PASS |
| iMac packets captured | **0** | **0** |
| packets received by filter | 1379 | 2167 |
| packets dropped by kernel | 0 | 0 |
| PCAP file size | 24 bytes | 24 bytes |

## 4. 结论（证据边界）

**实机已验证：**
1. 两种 EEE 状态下，sender 均成功将 64-byte 测试帧提交给内核发送接口。
2. 两次 iMac 抓包均未捕获 EtherType `0x88b5` 目标帧；两份 PCAP 均为 24-byte 空抓包文件。
3. EEE OFF 期间链路发生一次 Down/Up 重协商；随后确认链路为 1Gbps/Full、carrier=1。
4. 测试结束后已执行 `ethtool --set-eee eth0 eee on`。最终复核为：
   - EEE: `enabled - active`
   - Tx LPI: 1,000,000 us
   - partner advertised EEE modes: 100baseT/Full、1000baseT/Full
   - Speed: 1000Mb/s
   - Duplex: Full
   - Link detected: yes
   - carrier=1

**当前可支持的判断：**
- 在本次测试条件下，关闭 EEE 没有使目标帧恢复为 iMac 可见。
- 本次 ON/OFF 对照没有显示 EEE 开关对该现象具有决定性影响；EEE 不是当前证据支持的优先解释。

**尚未证明：**
- 不能据此确定帧具体在哪个发送/传输环节消失。
- 不能把 `sendto()` 成功等同于 MAC 实际发出、PHY 实际发送或线路送达。
- 不能据此宣布 MAC、PHY、RGMII、磁性器件、线缆或对端端口中的任何单一部件已被排除或确诊。
- iMac 抓包统计中的 “packets received by filter” 是过滤器接收统计，不代表捕获到目标帧；实际 captured 为 0，且 kernel drops 为 0。

## 5. 后续安排

- N8-01 标记为 **完成**，不重复 ON/OFF 测试。
- 不因本结果重开 Project B 已冻结的 GMAC 调查，也不重复 N7 descriptor/completion 路径测试。
- 下一项按既定计划进入 **N8-02 DWMAC4 MAC internal loopback 的源码/寄存器风险审查**。审查完成前不执行 loopback，不进行危险寄存器写入。
- N8-03 PHY loopback、N8-04 narrow read-only TE check 均保持未执行状态。
- 本文只归档结果；没有对设备持久配置、驱动、内核或网络服务作任何修改。EEE 在测试结束时已恢复为 ON/active。

## 6. 原始证据保留说明

本报告依据本轮 Panther 终端输出及 iMac tcpdump 终端输出整理。两份原始 PCAP 位于测试 iMac：
- `~/Desktop/N8-01-CAPTURES/N8EEEON01.pcap`
- `~/Desktop/N8-01-CAPTURES/N8EEEOFF01.pcap`

两份文件均为 24 bytes，均无捕获数据包。PCAP 原件未由本次仓库提交操作上传或改动。
