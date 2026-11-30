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
- 最新源码下载修正提交：`07419dd5d60d6d6e3ff238102dc5e21399a644c9`。下载步骤改为三个有 SHA256 校验的固定版本镜像源顺序回退，失败即停止。
- 对前一修正 revision `d69bdaf3ef7822653eec964dafa2ce01e10de159`，Actions run `46447219616`（run #5）已 PASS，artifact `15392926090` 已生成。GitHub artifact SHA-256：`81692f89ad70f7dfd995812eb1f62d27faec121fad0365deacfdf5f85e3eb7dc`；ZIP 大小 1,544,556 bytes。
- 已下载并独立审计 run #5 artifact：ZIP 完整性通过；ZIP digest 与 GitHub artifact digest 一致；7 个内部 SHA256SUMS 条目全部通过。BusyBox ELF 为 AArch64 静态二进制（1,056,824 bytes）；13 个 applet 仅含 ash/cat/dmesg/echo/ip/ls/mkdir/mount/printf/sh/tail/test/uname；`ip-link-smoke.txt` 来自 CI 中 QEMU 对 `ip link` 的只读执行。配置启用 `CONFIG_IP=y`、`CONFIG_FEATURE_IP_LINK=y`，地址/路由/隧道/rule/neigh 及 DHCP/ARP/ping 等其他网络 applet 均未启用。
- initramfs cpio.gz 为 507,399 bytes（SHA256 `d525281b8b32ccc56dd75266fcbbac1eb9ef2e81659bb452a58db4e08cbd2883`）；uInitrd 为 507,463 bytes（SHA256 `2886603214de2b97428b832a0d7dd11ff7044919b377e63050dfb1e3f0fdb81c`）。独立检查 gzip、newc CPIO 条目及 `/dev/console`、`/dev/null` 节点通过；uImage magic、header CRC、data CRC 均通过，uImage payload 与 cpio.gz 完全一致。
- 重要边界：run #5 使用单一 Slackware 镜像 URL，但下载文件 SHA256 匹配锁定值；最新多镜像 fallback workflow revision `07419dd5...` 的 run #6 `46447330546` 已通过源码获取步骤，目前正在 BusyBox 构建阶段，尚未产出自己的 artifact。run #5 工件用于 PREPARE-ONLY 审计，不代表最新 workflow revision 已全程通过。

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

## 6. Run #5 PREPARE-ONLY artifact 独立审计

- Actions: [run #5](https://github.com/njosd/panther-x2-armbian/actions/runs/46447219616)
- Artifact: `panther-x2-g6-a-initramfs-ip-PREPARE-ONLY`（ID `15392926090`）
- Artifact ZIP SHA256: `81692f89ad70f7dfd995812eb1f62d27faec121fad0365deacfdf5f85e3eb7dc`
- 内部 SHA256SUMS 全部通过；BusyBox 为静态 AArch64 ELF；app list 共 13 项，包含 ip，未包含 ifconfig/route/arp/ping/udhcpc 等。
- uInitrd header/data CRC 均通过，payload 与 cpio.gz 完全一致；CPIO 包含可执行 /init、BusyBox symlinks、/dev/console 与 /dev/null。
- 此 artifact 仅证明工件准备质量；没有在 Panther X2 上启动，也没有修改设备或打开 eth0。

## 7. 最新 revision（多镜像回退）run #6 最终审计

- Actions: [run #6](https://github.com/njosd/panther-x2-armbian/actions/runs/46447330546)，commit `07419dd5d60d6d6e3ff238102dc5e21399a644c9`，结论 SUCCESS。
- Artifact ID `15391564369`，名称 `panther-x2-g6-a-initramfs-ip-PREPARE-ONLY`，ZIP 大小 1,544,540 bytes。
- GitHub artifact digest / 本地下载 ZIP SHA256 均为 `b9e3648006f2632c003032ea57b49940453b8bdd400302e955b6e03d803553d0`。
- ZIP 完整性通过，内部 7 项 SHA256SUMS 全部通过。
- BusyBox 静态 AArch64 ELF，大小 1,056,824 bytes；app list 13 项，唯一新增网络工具为 `ip`。配置启用 `CONFIG_IP=y`、`CONFIG_FEATURE_IP_LINK=y`，关闭地址/路由/tunnel/rule/neigh 以及 DHCP、ARP、ping、ifconfig、route 等 applets。
- CI 在 QEMU 下只读执行 `busybox ip link` 成功；输出是 CI runner 的接口清单，不是 Panther X2 设备状态，也没有通过该步骤发送测试帧。
- cpio.gz 507,396 bytes，SHA256 `dee2ef3642299fbb2b0d4010dbd5d7c34dab3274c1ffdc4ef474c7f7d36432a4`；uInitrd 507,460 bytes，SHA256 `0fc38cb4b64f18cae95a729dd0826b36fc20bb1949acfafef8f2993f1e5a7d6e`；BusyBox SHA256 `2651da08ba712724f9b57c1f9809b5ecd2bcd4ea7b2536013dcce1e188234950`。
- 独立验证：ZIP 解压完整；内部 hashes 全通过；BusyBox ELF 为 AArch64 且无动态解释器；gzip 完整；uImage magic、header CRC、data CRC 均通过，payload 与 cpio.gz 完全一致。
- PREPARE-ONLY 边界维持：没有生成 TF 磁盘镜像、没有写 SU08G/SN64G/eMMC、没有启动 Panther X2、没有执行 eth0 UP 或任何 TX/RX/DHCP 操作。

## 8. 当前准入结论

**G6-A initramfs PREPARE-ONLY 工件：PASS，且最新多镜像回退 revision 已通过 CI 和独立工件审计。G6-A 硬件 interface-open：尚未执行。** 下一步必须先确定如何将此 uInitrd 安全地用于 SU08G 测试启动；这需要独立评估启动介质/加载方式及影响范围，不能把 PREPARE-ONLY 构建成功等同于已授权刷写或启动。

## 9. G5-A2 启动链只读复核（下一阶段规划依据）

- G5-A2 打包 workflow 当前使用 G5-A2 6.18.63 Image、G5-A2 DTB、冻结 G4-P1 uInitrd、冻结 G4-P1 boot.scr/boot.cmd，以及 JP-TvBox U-Boot proper。Image/DTB/U-Boot 的既有来源和 SHA256 已在 G5-A2 closeout 中独立审计。
- boot.cmd 设置 `console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init`；从 `mmc 1:1` 加载 `/Image`、`/uInitrd`、`/dtb/rockchip/rk3566-panther-x2.dtb`，随后执行 `booti`。不保存 U-Boot 环境；加载/启动失败时停留，不自动 reset 或 fallback。
- 若后续获准生成 G6-A 完整 SU08G PREPARE-ONLY 镜像，最小变量方案是只把 uInitrd 替换为本轮已审计的 G6-A uInitrd；Image、DTB、U-Boot、boot.scr、boot.cmd 和 GPT/分区布局逐字节/参数复用 G5-A2 已审计值。不要为美化启动横幅而改脚本，以免引入额外变量。
- 该方案目前仅为只读推导，尚未生成 G6-A 完整磁盘镜像，也未写卡或启动。下一步需要用户单独授权是否生成该完整 PREPARE-ONLY 镜像；授权生成镜像不等于授权刷写或启动。

## 10. 用户授权：完整 G6-A SU08G PREPARE-ONLY 镜像

用户已明确授权生成完整的 G6-A PREPARE-ONLY SU08G 镜像。该授权仅覆盖 GitHub Actions runner 上的镜像组装、检查和工件发布，不覆盖实体 TF 写入、U-Boot 启动或 Panther X2 实机操作。

- 新 workflow：`.github/workflows/package-panther-x2-g6-a-tf-image.yml`。
- Workflow 创建提交：`e134dd8c5d854ec8afb0b7d0aa6fbe2963437e37`；修正 G5-A2 DTB artifact 名称的提交：`10b6d3e5d1872e3429348915c3ef631b4ba20e88`。
- 固定输入：G5-A2 DTB-only run `46395415951` / artifact `15364309957`；G5-A2 diagnostic Image run `46419429461` / artifact `15380120938`；G5-A1 DTB baseline run `46379061043`；G4-P1 U-Boot/boot scripts run `46274025751`；G6-A initramfs run `46447330546` / artifact `15391564369`。
- G6-A uInitrd SHA256 固定为 `0fc38cb4b64f18cae95a729dd0826b36fc20bb1949acfafef8f2993f1e5a7d6e`。Workflow 必须从 run #6 的 PREPARE-ONLY artifact 取件并验证其 SHA256SUMS 和该固定 uInitrd hash。
- 镜像几何复用已审计 SU08G：7,948,206,080 bytes，512-byte sectors，GPT PANTHER_BOOT ext4，start LBA 32768、end LBA 15523806；JP-TvBox U-Boot proper raw LBA 16384。
- Image、DTB、U-Boot proper、boot.scr、boot.cmd 与分区布局均按既有 G5-A2/G4-P1 工件原样复用；唯一启动载荷替换是 G6-A uInitrd。CI 必须验证各来源哈希、DTB 语义差异仍恰为 MDIO 与 PHY 两项 status disabled→okay、uInitrd hash、GPT/ext4、U-Boot LBA readback、文件 readback、压缩包可解压和最终清单哈希。
- 镜像中的 `/init` 只挂载 procfs/sysfs、输出只读信息并提供 shell；不会自动执行 `ip link set eth0 up`，不配置地址，不发送测试帧，不挂载持久数据分区或写 block device。
- G6-A 实机开接口前仍需先记录 eth0/regulator/eMMC/mount 基线；开接口后遇到 PHY attach/config_init、phylink、MAC/MTL/DMA reset/ring/IRQ 错误，尤其 DMA reset timeout/warning，立即停止，不重试。TX/RX、DHCP、ARP、IP 配置、G6-B 和 ABCD 单帧均不在本次范围。

**最终结果：** 修正后的 Actions run `46534055875`（commit `10b6d3e5d1872e3429348915c3ef631b4ba20e88`）SUCCESS，artifact ID `15434125053`，名称 `panther-x2-g6-a-SU08G-Etcher-image-PREPARE-ONLY`，大小 14,762,502 bytes。Artifact digest / 本地下载 ZIP SHA256：`9d7d9d4bfb342173a59638c8333d10c7d1258e95c138bcd266d799d8cb77adf0`。

下载后独立审计：ZIP 完整性 PASS；内部 SHA256SUMS 19 项全部 PASS；压缩镜像 gzip 完整；解压 raw image 为 7,948,206,080 bytes，SHA256 `1e719605e23e7283a2073a6c489f43720b89f550ed9c7a2d02762a83201e495c`，与包内 raw manifest 一致；压缩镜像 SHA256 `05493ba03c2d2b790eda55fe53f9e96080a03833a2d7d9f02f768004794a5335`；GPT 主/备 header 与 partition-entry CRC 均 PASS；分区几何 start LBA 32768 / end LBA 15523806；ext4 superblock magic `0xef53`、block size 4096 验证通过；U-Boot proper 从 raw LBA 16384 读回后与包内 `JP-TvBox-u-boot.itb` 逐字节一致（1,464,832 bytes，SHA256 `a1ae35a8…500dbfdce`）。DTB 文本差异文件显示仍严格只有 MDIO 与 PHY 两项 status disabled→okay。`TF-FILES-SHA256.txt` 所列 Image、DTB、uInitrd、boot.scr、boot.cmd 哈希与此前已审计源工件完全一致；uInitrd SHA256 `0fc38cb4…f1e5a7d6e`。

CI 内另完成 ext4 `e2fsck -fn`、只读 `ro,noload` 挂载、关键文件存在性及 Image/uInitrd/boot.scr/DTB 逐字节比较。当前独立审计容器缺少可用 loop device，故未在容器内独立挂载 ext4；这不影响已完成的 GPT/ext4 superblock 和 CI readback 证据，但明确记录为独立挂载未执行。首次 run `46534009292` 因初版 workflow 的 DTB artifact 名称误写而失败；修正 run 成功，不影响最终工件。

**准入结论：** G6-A 完整 SU08G PREPARE-ONLY 镜像构建与限定范围独立审计 PASS。尚未写 SU08G、未启动 Panther X2、未执行 interface open；实体介质写入/启动仍需单独授权。

## 11. G6-A 完整 SU08G PREPARE-ONLY 工件独立审计明细

- Actions run: `46534055875` (SUCCESS); commit: `10b6d3e5d1872e3429348915c3ef631b4ba20e88`.
- Artifact: `15434125053`; name: `panther-x2-g6-a-SU08G-Etcher-image-PREPARE-ONLY`; ZIP size: 14,762,502 bytes.
- Artifact ZIP SHA256: `9d7d9d4bfb342173a59638c8333d10c7d1258e95c138bcd266d799d8cb77adf0` (GitHub digest matches local download).
- Internal `SHA256SUMS`: 19 entries, all PASS.
- Compressed raw image: 48,623,480 bytes; SHA256 `05493ba03c2d2b790eda55fe53f9e96080a03833a2d7d9f02f768004794a5335`.
- Decompressed raw image: 7,948,206,080 bytes; SHA256 `1e719605e23e7283a2073a6c489f43720b89f550ed9c7a2d02762a83201e495c`.
- GPT primary/backup header CRC and partition-entry array CRC PASS; geometry remains 15,523,840 sectors, PANTHER_BOOT start 32768/end 15523806.
- ext4 superblock magic `0xef53`, block size 4096 PASS. CI `e2fsck -fn` and read-only `ro,noload` mount/file comparisons PASS. Independent local loop mount was unavailable; not claimed.
- JP-TvBox U-Boot proper raw LBA 16384 readback byte-compared against package input, PASS (1,464,832 bytes).
- DTB diff exactly two status transitions: MDIO and PHY `disabled -> okay`; no other DTB semantic delta.
- Kernel Image, DTB, uInitrd, boot.scr and boot.cmd hashes match the already-audited fixed inputs. uInitrd SHA256 `0fc38cb4b64f18cae95a729dd0826b36fc20bb1949acfafef8f2993f1e5a7d6e`.
- Manifest confirms `physical_media_writes=none`, `hardware_access=none`, `hardware_boot=not_performed`, `flash_authorization=not_granted`.
