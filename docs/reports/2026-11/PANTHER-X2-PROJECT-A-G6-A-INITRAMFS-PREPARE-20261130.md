# Panther X2 Project-A G6-A：最小 RAM initramfs 控制工具准备记录

- 日期：2026-11-30
- 当前分支：`project-a-g6-a-initramfs-ip-tool`
- 当前分支 HEAD（本记录写入前）：`ad7bac0169a250560bca5c145a8056f0bb98b5d0`
- 基础提交：G5-A2 closeout `a2dbb98fc23e6f4d3dcd917e2d72c420273dfec3`
- 本记录目的：为 G6-A interface-open 阶段提供一个包含最小 `ip link` 控制能力的 RAM initramfs；不执行硬件启动或网卡操作。

## 1. 原因与已验证现状

当前 G5-A2 运行环境的 BusyBox `--list` 只有：

`ash cat dmesg echo ls mkdir mount printf sh tail test uname`

其中没有 `ip`、`ifconfig`、`route`、`ethtool`。设备上没有 `/usr/bin`、`/usr/sbin`，`/sbin` 为空。当前 G6-A 因缺少接口管理工具而不能安全执行 interface open；这不是网卡驱动故障证据。

G5-A2 运行时基线：`eth0` 为 DOWN（`operstate=down`、`flags=0x1002`）；`vcc_3v3` enabled、`num_users=2`；eMMC DF4032，`61071360` sectors；`/proc/mounts` 仅 rootfs RAM、proc、sysfs。此处只记录基线，不推断 regulator consumer 身份。

## 2. 本次仓库改动

新增：

- `.github/workflows/build-panther-x2-g6-a-initramfs.yml`
- `scripts/panther-x2-g6-a-initramfs/busybox.config.fragment`
- `scripts/panther-x2-g6-a-initramfs/init`

设计边界：

- 静态 ARM64 BusyBox 1.37.0，源码归档 SHA256 固定为 `3311dff32e746499f4df0d5df04d7eb396382d7e108bb9250e7b519b837043a4`。
- 启用 BusyBox `ip` 和 `FEATURE_IP_LINK`，仅用于接口 link 层操作。
- 禁用 `ifconfig`、`route`、`arp`、`ping`、`nc`、`netstat`、`telnet`、`wget`、`udhcpc`、`udhcpd`、`nslookup` 及 IP address/route/tunnel/rule/neigh 功能。
- `/init` 只挂载 procfs/sysfs、显示设备信息和执行只读 `ip link` 列表，然后进入交互 shell；不自动执行 `ip link set eth0 up`，不配置地址、不发送测试帧。
- 只生成 initramfs cpio.gz、U-Boot uInitrd、BusyBox 和验证清单；不创建 TF 磁盘镜像。
- Kernel Image、G5-A2 DTB、驱动、U-Boot、boot script 均不重建或修改。
- workflow 在 CI runner 内执行，不访问 Panther 设备、不写任何物理介质。

## 3. 构建验证进度

- Actions run `46438544406`（run #1）中，静态 ARM64 BusyBox 构建成功；QEMU 验证 `ip` applet 存在。后续 initramfs 包装步骤因 runner 未安装 `mkimage`（`u-boot-tools`）而失败，未上传 artifact。
- 已修正 workflow：安装 `u-boot-tools`；修正 `ip link` smoke test，不依赖输出中必须包含字面单词 link；解包 cpio 时以 sudo 恢复 `/dev/console` 和 `/dev/null` 设备节点。
- Actions run `46438938381`（run #4）已结束为 failure：BusyBox.net TCP/443 连接超时（curl exit 28），停在源码获取阶段；没有编译、initramfs 打包或 artifact。run #2 同样在源码获取阶段失败；run #3 已取消。
- 已核实 Slackware mirror list 对 `busybox-1.37.0.tar.bz2` 公布的 SHA-256 与锁定值一致，并列出 SlackBuilds、kernel.org、Purdue 等镜像。来源说明见 [Slackware mirror list](https://mirrors.slackware.com/slackware/slackware-current/source/a/mkinitrd/busybox-1.37.0.tar.bz2.mirrorlist)。
- 最新 workflow 文件 blob SHA：`59893c20a5d8a5786d6ab8d973d68ab27020c5a7`。
- 最新修正提交：`07419dd5d60d6d6e3ff238102dc5e21399a644c9`。下载步骤改为三个有 SHA256 校验的固定版本镜像源顺序回退，失败即停止。该 revision 尚未有新的 CI 运行结果；artifact 尚未产生。

## 4. G6-A 当前准入状态

**状态：PREPARE-ONLY 构建准备已提交；工件构建/审计未完成；硬件 G6-A 尚未执行。**

工件构建成功后，还必须核对：

1. BusyBox 为 AArch64 静态二进制；
2. `ip` 与 link 子命令存在，其他不需要的网络 applet 不存在；
3. initramfs 结构、设备节点、init 脚本和 uInitrd 格式正确；
4. SHA256SUMS 全部通过；
5. 与 G5-A2 固定 Image、DTB、boot scripts、U-Boot 来源边界不混淆。

工件即使构建成功，也只是 PREPARE-ONLY，不能直接推定可启动。需要先独立审计，再另行确认是否启动该 RAM initramfs。启动后重新采集只读基线，之后才执行已授权的 G6-A interface open。

## 5. 明确未执行事项

- 未刷写 SU08G、SN64G 或 eMMC；
- 未修改设备上的文件、内核、DTB、驱动、寄存器或服务；
- 未启动新 initramfs；
- 未执行 `eth0 UP`、PHY config_init/attach、DMA 初始化；
- 未发送 TX/RX 帧，未配置 DHCP/IP，未进入 G6-B/ABCD。

G6-B 单帧 ABCD 和 G7 原计划保持独立授权门；原 G0–G10 阶段编号与顺序不变。
