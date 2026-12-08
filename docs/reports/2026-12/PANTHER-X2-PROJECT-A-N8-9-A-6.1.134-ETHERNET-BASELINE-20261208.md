# Panther X2 Project A：N8-9 A / Linux 6.1.134 实机网络基线（脱敏）

- 记录日期：2026-12-08（依据本次会话/上传记录；设备 date 命令返回 1970-01-01，设备时钟不可信）
- 样本：N8-9 A
- 板卡：Panther X2 / RK3566
- 内核：Linux 6.1.134-n8-9-a+
- 测试介质：SU08G TF；3E_DATA Debian 12 Bookworm
- 结论：**基础有线网络 PASS**（PHY 千兆链路、DHCPv4、网关 ICMP）
- 证据：用户提供的实机终端输出；非 CI 模拟。

## 1. 脱敏规则

- MAC 仅保留前三个字节，后三个字节替换为 xx:xx:xx。
- 家庭 LAN IPv4 的第三个八位组替换为 x；保留地址角色和主机位。
- IPv6 全局前缀及接口标识遮蔽，仅保留 SLAAC 成功这一事实。
- 保留内核/SoC/GMAC 寄存器地址、驱动名、PHY 型号、设备树 compatible、配置值和计数器，因为这些是跨版本对照所需技术数据。
- 不记录家庭设备名称、序列号、账号或其他无关身份信息。

## 2. 测试过程与原始结果

### 2.1 从 initramfs 进入 Debian 3E

A 镜像启动 Linux 6.1.134 后，最初停留在 RAM initramfs fallback shell。原始 /init 使用 ext4 挂载参数 rw,noatime，内核明确输出：

    ext4: Unknown parameter 'noatime'

因此自动挂载失败。没有重新烧录 TF；在当前启动会话手动执行：

    mkdir -p /mnt/3e
    mount -t ext4 -o rw /dev/mmcblk1p2 /mnt/3e

内核确认 ext4 挂载成功，/proc/mounts 显示 /dev/mmcblk1p2 挂载到 /mnt/3e，rw,relatime。当前运行时枚举：mmcblk0 = eMMC DF4032，mmcblk1 = SU08G TF。未对 eMMC 或 SN64G 执行写入。

随后执行：

    /mnt/3e/3e/enter-3e.sh /mnt/3e --interactive

脚本找到 ARM64 loader /lib/ld-linux-aarch64.so.1，成功进入 Debian 12 Bookworm 的 root shell。Bash 的 “no job control” 仅表示当前 UART shell 不具备作业控制终端，不影响进入 Debian。

### 2.2 系统与工具

    PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
    Linux (none) 6.1.134-n8-9-a+ #1 SMP 2025-04-11 03:49:10 UTC aarch64 GNU/Linux

已找到工具：/usr/sbin/ip、/usr/sbin/dhclient、/usr/sbin/ethtool、/usr/bin/ping、/usr/bin/tcpdump。udhcpc 未找到；本次实际使用 ISC dhclient 成功完成 DHCP。

### 2.3 GMAC、PHY 与链路

执行 ip link set eth0 up 后，内核输出：

    rk_gmac-dwmac fe010000.ethernet eth0: Register MEM_TYPE_PAGE_POOL RxQ-0
    rk_gmac-dwmac fe010000.ethernet eth0: PHY [stmmac-0:00] driver [RTL8211F Gigabit Ethernet] (irq=POLL)
    rk_gmac-dwmac fe010000.ethernet eth0: configuring for phy/rgmii link mode
    rk_gmac-dwmac fe010000.ethernet eth0: Link is Up - 1Gbps/Full - flow control rx/tx
    IPv6: ADDRCONF(NETDEV_CHANGE): eth0: link becomes ready

实测参数：
- eth0：UP, LOWER_UP；operstate=up；carrier=1
- MAC：2e:aa:f0:xx:xx:xx（脱敏）
- PHY：RTL8211F；MDIO 地址 0；PHY driver 为 RTL8211F Gigabit Ethernet；irq=POLL
- Speed：1000Mb/s；Duplex：Full；Auto-negotiation：on
- PHY/RGMII：configuring for phy/rgmii link mode
- ethtool -a：Autonegotiate=on；RX/TX configured=off；RX/TX negotiated=on

ethtool -i：
- driver=st_gmac
- version=6.1.134-n8-9-a+
- supports-statistics=yes
- supports-test=yes
- supports-register-dump=yes
- bus-info 未提供

设备路径：/sys/devices/platform/fe010000.ethernet
uevent：
    DRIVER=rk_gmac-dwmac
    OF_NAME=ethernet
    OF_FULLNAME=/ethernet@fe010000
    OF_COMPATIBLE_0=rockchip,rk3568-gmac
    OF_COMPATIBLE_1=snps,dwmac-4.20a
    OF_ALIAS_0=ethernet0

板级设备树身份：
- model=Panther X2
- compatible=panther,x2；rockchip,rk3566
- GMAC 节点 status=okay

注意：虽然板卡 SoC 为 RK3566，运行时 GMAC compatible 实际读到 rockchip,rk3568-gmac 与 snps,dwmac-4.20a；这里保留实测值，不对其合理性作推断。

启动日志硬件能力：
    User ID: 0x30, Synopsys ID: 0x51
    DWMAC4/5
    DMA HW capability register supported
    RX Checksum Offload Engine supported
    TX Checksum insertion supported
    Wake-Up On Lan supported
    TSO supported
    Enable RX Mitigation via HW Watchdog Timer
    Enabled RFS Flow TC (entries=10)
    TSO feature enabled
    Using 32/32 bits DMA host/device width

内核命令行：
    console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init

### 2.4 Offload、Ring、Coalesce

ethtool -k 关键值：
- rx-checksumming=on；tx-checksumming=on
- scatter-gather=on
- tcp-segmentation-offload=on
- generic-segmentation-offload=on
- generic-receive-offload=on
- tx-udp-segmentation=on
- hw-tc-offload=on
- highdma=on [fixed]
- large-receive-offload=off [fixed]
- receive-hashing=off [fixed]
- 其余功能项按原始采集输出保留；本次未修改任何 offload。

ethtool -g：
- RX maximum=1024，current=512
- TX maximum=1024，current=512

ethtool -c：
- rx-usecs=327；rx-frames=0
- tx-usecs=5000；tx-frames=25
- Adaptive RX/TX=n/a

### 2.5 驱动统计、中断

ethtool -S 采集时的关键累计值：
- mmc_tx_octetcount_gb=1322；mmc_tx_framecount_gb=9
- mmc_tx_underflow_error=0；mmc_tx_carrier_error=0
- mmc_rx_framecount_gb=390；mmc_rx_octetcount_gb=30760
- mmc_rx_crc_error=0；mmc_rx_align_error=0；mmc_rx_fifo_overflow=0
- mmc_rx_watchdog_error=0
- tx_pkt_n=9；rx_pkt_n=390
- normal_irq_n=389；rx_normal_irq_n=389
- napi_poll=2347；tx_clean=1958
- fatal_bus_error_irq=0；rx_buf_unav_irq=0
- rx_process_stopped_irq=0；tx_process_stopped_irq=0
- rx_gmac_overflow=0；rx_missed_cntr=0
- q0_tx_pkt_n=9；q0_rx_pkt_n=390

以上为采集时累计值，不是固定负载性能指标；会受 DHCP、IPv6 邻居发现及内核后台流量影响。

/proc/interrupts：
    65: 1956 0 0 0 GICv3 64 Level eth0
    66:    0 0 0 0 GICv3 61 Level eth0

### 2.6 DHCPv4、地址与路由

执行 dhclient -v -1 eth0，收到完整交互：

    DHCPDISCOVER on eth0 to 255.255.255.255 port 67
    DHCPOFFER of 192.168.x.122 from 192.168.x.1
    DHCPREQUEST for 192.168.x.122 on eth0 to 255.255.255.255 port 67
    DHCPACK of 192.168.x.122 from 192.168.x.1
    bound to 192.168.x.122 -- renewal in 845 seconds.

脱敏后的状态：
- IPv4：192.168.x.122/24
- 默认路由：default via 192.168.x.1 dev eth0
- IPv6：SLAAC 获得 global dynamic 地址；全局前缀和接口标识已遮蔽。
- MAC：2e:aa:f0:xx:xx:xx

### 2.7 RX/TX 与网关 ICMP

DHCP 后 ip -s link：
- RX：6744 bytes / 83 packets
- TX：1286 bytes / 9 packets
- RX/TX errors、dropped、carrier、collisions：均为 0

后续包含网关 Ping 的 ip -s -s link 累计值：
- RX：29200 bytes / 390 packets
- TX：1286 bytes / 9 packets
- RX length/crc/frame/fifo/overrun errors：均为 0
- TX aborted/fifo/window/heartbeat errors：均为 0；transns=1

网关 Ping：
    5 packets transmitted, 5 received, 0% packet loss
    rtt min/avg/max/mdev = 0.559/0.705/1.129/0.215 ms

## 3. 结论

### 已验证
1. A 镜像可启动 Linux 6.1.134。
2. 当前会话手动挂载 SU08G 的 3E_DATA ext4 成功。
3. enter-3e.sh 成功进入 Debian 12 ARM64 用户空间。
4. eth0 可启用，GMAC 驱动和 RTL8211F PHY 成功绑定。
5. PHY 协商成功，链路为 1000Mbps Full Duplex。
6. DHCP Discover/Offer/Request/ACK 全流程成功，获得 IPv4 和默认路由。
7. RX/TX 均有数据，所采集错误计数为 0。
8. 网关 ICMP 5/5 成功，0% 丢包。

### 已发现的 initramfs 问题（与网络结论分开）
原始 /init 的 ext4 参数 noatime 被当前 ext4 实现拒绝，导致进入 initramfs fallback shell。手动去掉 noatime 后挂载成功。这是挂载参数兼容问题，不是 GMAC/PHY 故障。

### 尚未验证
- 外网 IPv4 连通性、DNS 解析。
- TCP/UDP 端到端传输及持续吞吐。
- 长时间稳定性、断链重连、DHCP renew。
- 固定负载下错误计数变化。
- IRQ affinity 与预期性。
- 运行 DTB 完整 GMAC/MDIO/PHY 属性与构建输入的一致性。
- B 版 6.1.99 和其他内核版本。

因此 A 版可标记为“基础有线网络功能 PASS”，不能扩展表述为外网、DNS、TCP/UDP 或长期稳定性全部通过。

## 4. 最小补测建议

按优先级：
1. 只读保存 /proc/config.gz 中 STMMAC、DWMAC、Rockchip GMAC、PHYLIB、RTL8211F 相关配置。
2. 只读保存运行 DTB 的 GMAC 关键属性：phy-mode、phy-handle、clock、clock-names、reset、delay、pinctrl、interrupts、MDIO/PHY reg。
3. 做一次网关之外的 IPv4 连通性和 DNS 查询（确认目标可用后）。
4. 若外网/DNS 正常，再做最小 TCP/UDP 双向测试；暂不做大流量压力测试。
5. 记录测试前后 /proc/interrupts 与 ethtool -S 的差值，而非只看单次累计值。

补测沿用当前 A 会话，不重新烧录，不操作 eMMC/SN64G，不修改网卡参数。
