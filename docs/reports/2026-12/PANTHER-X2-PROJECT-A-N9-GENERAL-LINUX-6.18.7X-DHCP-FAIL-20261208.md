# N9 追加实机证据：传统 Linux 6.18.7X 网口链路与 DHCP 失败（2026-12-08）

- 归属：Project A / N9；作为 N9-P0 证据账本的独立新样本，不并入 N8-5/N8-7 的 6.18.63 单帧 trace，也不并入 N8-9 的 6.1.134/6.1.99 A/B 样本。
- 设备：Panther X2 / RK3566；当前测试介质为 SU08G TF。
- 测试对象：用户称为传统/通用 Linux 6.18+ 的 6.18.7X 网络测试包。
- 样本身份限制：本轮对话没有取得 `uname -a`、内核源码 commit、构建 Run、Artifact 名称及 SHA-256；因此“6.18.7X”是当前测试包标签，不将其擅自等同于已冻结的 6.18.67 源码计划，也不声称已完成包体身份/打包正确性审计。
- 操作边界：本轮仅启动 eth0、只读挂载 SU08G TF 的 EXT4 根分区并检查工具、执行一次有限重试 DHCP。EXT4 挂载参数为 `ro,noload`；eMMC 未操作；没有安装软件、改写配置或执行额外 TX 探针。

## 1. eth0 启动与物理链路状态

用户执行：
```sh
ip link set dev eth0 up
ip link show dev eth0
```

实机日志：
```text
rk_gmac-dwmac fe010000.ethernet eth0: Register MEM_TYPE_PAGE_POOL RxQ-0
rk_gmac-dwmac fe010000.ethernet eth0: PHY [stmmac-0:00] driver [RTL8211F Gigabit Ethernet] (irq=POLL)
dwmac4: Master AXI performs any burst length
rk_gmac-dwmac fe010000.ethernet eth0: configuring for phy/rgmii link mode
4: eth0: <NO-CARRIER,BROADCAST,MULTICAST,UP>
rk_gmac-dwmac fe010000.ethernet eth0: Link is Up - 1Gbps/Full - flow control rx/tx
```

判定：
- **实机已验证**：eth0 能被置为 UP；Rockchip GMAC 驱动完成初始化；RTL8211F PHY 成功绑定；配置为 RGMII；随后链路建立为 1Gbps/Full，RX/TX flow control。
- 初次 `ip link show` 时的 `NO-CARRIER` 是链路协商完成前的瞬时状态；随后内核明确报告 Link is Up。
- **未验证**：链路建立不等于 MAC 已成功向 RGMII/PHY 发出有效帧，也不等于对端收到数据。

## 2. DHCP 工具与执行方式

只读挂载 SU08G TF 根分区：
```text
/dev/mmcblk1p2 -> /mnt/rootfs
EXT4 mounted ro without journal (mount option: ro,noload)
```

工具检查：
- `/mnt/rootfs/sbin/dhclient` 存在，大小 2,718,104 bytes；`/usr/sbin/dhclient` 指向同一客户端文件。
- `/mnt/rootfs/sbin/dhclient-script` 存在，大小 14,550 bytes。
- `/mnt/rootfs/etc/dhcp/dhclient.conf` 存在。
- `/mnt/rootfs/bin/ip` 存在，大小 746,760 bytes。
- 未找到 `udhcpc`；未找到 `/usr/bin/busybox`。
- 动态加载器及 ARM64 libc/resolv 库路径已在前一轮静态检查中确认可供 dhclient 启动。

本次使用 ISC DHCP Client 4.4.3-P1，通过 TF 根分区动态加载器启动；加入 `-1` 限制为单轮尝试，`-d` 保持前台输出，租约/PID 文件分别指向 `/dev/null`，使用 TF 内的真实 `dhclient-script`，没有使用此前错误的 `/bin/true` 脚本路径。

## 3. DHCP 实机结果

输出摘要：
```text
Internet Systems Consortium DHCP Client 4.4.3-P1
Listening on LPF/eth0/96:f6:a1:e0:46:88
Sending on   LPF/eth0/96:f6:a1:e0:46:88
Sending on   Socket/fallback
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 6
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 12
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 10
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 12
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 15
DHCPDISCOVER on eth0 to 255.255.255.255 port 67 interval 6
No DHCPOFFERS received.
Unable to obtain a lease on first try. Exiting.
```

DHCP 客户端在单轮尝试结束后正常退出，没有再次造成串口终端无法返回 shell 的问题。

另有脚本解释器错误：
```text
/mnt/rootfs/sbin/dhclient-script: line 167: syntax error: support for $((arith)) is disabled
```

解释与边界：
- 这是当前运行环境 `/bin/sh` 对 dhclient-script 所用算术扩展的兼容性问题，可能妨碍收到租约后的地址/路由配置。
- 该错误不能解释 DHCP 客户端没有收到 DHCPOFFER：客户端仍然进入 DHCPDISCOVER 重试流程，最终明确报告没有收到 Offer。
- `Listening/Sending on LPF` 与 `DHCPDISCOVER` 文本证明客户端进入了发送路径并尝试发送，不是物理线路实际发出或对端收到的独立证明。
- 本轮没有对端 pcap，也没有完成网关 ping、TCP/UDP；不能据此定位 TX、RX 或回程链路中的具体断点。

## 4. N9 证据账本登记

| 项目 | 结果 | 证据等级 |
|---|---|---|
| eth0 管理状态 UP | 成功 | 实机日志 |
| GMAC 驱动初始化 | 成功 | 实机内核日志 |
| RTL8211F PHY binding | 成功 | 实机内核日志 |
| RGMII 配置 | 成功 | 实机内核日志 |
| PHY link | 1Gbps/Full，RX/TX flow control | 实机内核日志 |
| DHCP 客户端启动 | 成功，ISC DHCP 4.4.3-P1 | 实机输出 |
| DHCPDISCOVER | 客户端重复记录发送尝试 | 实机输出；不等同物理发送证明 |
| DHCPOFFER | 未收到 | 实机输出 |
| DHCP lease / IPv4 / route | 未取得/未验证 | 实机输出 |
| dhclient-script | 因 shell 不支持算术扩展而报错 | 实机输出 |
| 网关及双向数据通信 | 未测试 | 未验证 |
| 6.18.7X 镜像打包正确性 | 本轮未核对构建 manifest、Artifact、SHA-256 和镜像内核身份 | 未验证 |

## 5. 阶段性结论

1. 对本次 Panther X2 / SU08G / 6.18.7X 测试包，GMAC 初始化、RTL8211F 识别、RGMII 配置及 1Gbps Full 链路建立均已通过；但 DHCP 未完成，未收到 DHCPOFFER。
2. **若该测试包的内核、DTB、initramfs/rootfs 与启动链确实按预期正确打包，则本次结果支持用户的阶段性判断：传统/通用 Linux 6.18+ 内核路线在 Panther X2 上仍未实现可用的基础网络通信。**
3. 但包体身份与打包正确性尚未由本记录中的 manifest/Artifact/SHA 证据确认；因此不能把“打包无误”写成已验证事实，也不能将一次 6.18.7X 样本推广为所有 6.18+ 内核的普遍结论。
4. 当前证据不能区分 DHCP Discover 未从物理端口发出、对端未收到、回程 Offer 未进入主机，或其他链路问题。PHY carrier 正常不能证明 TX/RX 数据面正常。
5. dhclient-script 的算术扩展错误是独立的用户空间兼容问题；它影响租约后的配置流程，但不是“没有收到 DHCPOFFER”的解释。
6. 不追加探针、不重复 DHCP、不开展新的设备采集。后续如需提高结论等级，应先只读核实这次实际运行镜像的 manifest、内核身份及 SHA-256，并与既有构建产物对应；不得先重建或刷写。

## 6. 与既有 N9 样本的隔离

- 本样本标记为 **N9-GENERAL-6.18.7X-DHCP-FAIL**。
- 不与 N8-5/N8-7 的 6.18.63 N85T/N87M 单帧 trace 拼接；那些 trace 的 GMAC 内部阶段观察不能证明本次 6.18.7X 测试包的执行状态。
- 不与 N8-9 A 6.1.134、B-native 6.1.99 统计快照混为同一次 A/B 测试。
- 不涉及 B1 RAM-only 环境，也不恢复已关闭的 Project B / 6.12 GMAC 调查。
