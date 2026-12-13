# Panther X2 NB #44 / Linux 6.1.194 eMMC 实机验收（2026-12-13）

## 构建来源

- GitHub Actions Run：`49060568694`
- Job：`150911372149`
- Etcher Artifact ID：`16656182204`
- Audit Artifact ID：`16656685525`
- DEB Artifact ID：`16656840085`
- Etcher 镜像 SHA256：`37ad5ed4d24784a01678193fee3072b20e612a5e60f3a94fb1310810e7fa742a`
- Armbian framework：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel source：`unifreq/linux-6.1.y`
- Kernel commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Kernel release：`6.1.194-legacy-rockchip64`
- OS：Ubuntu Noble 24.04 / Armbian 26.11.0-trunk
- DTS：`kernel_default`，`rk3566-panther-x2.dts`
- U-Boot：`jp_tvbox`

## 实机验收结果

2026-12-13，NB #44 镜像已先在 TF 启动验收，随后写入 eMMC，并已在拔除 TF 后从 eMMC 成功启动。

- [已验证] `uname -a` 显示 Linux `6.1.194-legacy-rockchip64`，aarch64。
- [已验证] `/etc/armbian-release` 识别 BOARD=panther-x2、BOARD_NAME=Panther X2、BOARDFAMILY=rk35xx、BOOT_SOC=rk3566。
- [已验证] 根分区为 `/dev/mmcblk0p1`，ext4，约 29.1 GiB eMMC；当前根分区挂载读写。
- [已验证] 系统识别约 4 GiB RAM。
- [已验证] `eth0` UP，IPv4 `192.168.9.6/24`；默认路由为 `192.168.9.9`；到 `192.168.9.1` ping 3/3 成功。
- [已验证] RGA 模块 `rockchip_rga` 已加载，vermagic 与当前内核一致，V4L2 设备节点 `/dev/video0`、`/dev/video1`、`/dev/video2` 存在。
- [已验证] `systemctl --failed` 显示 0 个 failed units。
- [已验证] Docker 当前未安装/未运行。
- [已观察] USB HDD 为 TOSHIBA MQ01ABD050 500GB，分区 `/dev/sda1` 为 NTFS，未挂载。
- [已观察] 未检测到 TF 卡设备，符合拔卡后 eMMC 启动状态。
- [已观察] 日志过滤未见 MMC/I/O/EXT4 错误；有一条未找到 Panther Wi-Fi 固件的提示。Wi-Fi 不在当前目标范围。
- [待验证] RGA 实际图像运算与性能；NPU/RKNN 运行时能力；存储持续读写/耐久性；持续负载温度与长期稳定性。

## 结论

NB #44 / Linux 6.1.194 已成功安装并从 eMMC 启动，基础系统、根分区、网络及 RGA 模块加载验收通过。该基线可作为项目 C 当前常驻系统基线。不得重复整机重刷或重复基础启动/DHCP检查，除非出现新的明确证据或变更需求。

Docker、Sun-Panel、Immich 均尚未部署。此报告不代表应用部署或 RGA 实际运算已验证。
