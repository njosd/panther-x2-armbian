# Panther X2 Project-A G6-B：AF_PACKET 运行前置检查模式（2026-12-01）

## 1. 背景

上一版 G6-B 程序在 Panther X2 实机执行时，因尝试创建 `AF_INET/SOCK_DGRAM` 控制 socket 而报 `Address family not supported by protocol`。失败发生在 `SIOCGIFINDEX` 之前，未执行 `sendto()`，未发送测试帧。

随后将 ioctl 控制路径改为复用 `AF_PACKET/SOCK_RAW` socket。为避免再次直接进入真实 TX，本轮新增独立 `--check-only` 模式。

## 2. 本轮代码修正

源码：`scripts/panther-x2-g6-b-tx-once/g6b-tx-once.c`

提交：
- `56dc0d262c058cde2c609df6c1749e1c796420cb`：加入 check-only 路径初稿；
- `499a7a7ce3c2545347006dbccbfd62eae8fe73fd`：保存接口 flags，避免后续 ioctl 覆写 ifreq 内容；
- `16b787f5182d18b6a365df1c2e71ed5c77500a96`：修正 check-only 输出换行；
- `e34ce4dfb898d04a7e7c0162f15ea0c2a61155ba`：CI 增加 check-only 源码与零发送声明门。

### `--check-only` 的行为

1. 创建 `AF_PACKET/SOCK_RAW` socket，协议为 EtherType 0x88b5；
2. 通过同一 socket 执行 `SIOCGIFINDEX`；
3. 通过同一 socket 执行 `SIOCGIFFLAGS`，保存 flags 到独立变量，并要求 IFF_UP 与 IFF_RUNNING；
4. 通过同一 socket 执行 `SIOCGIFHWADDR`；
5. 输出接口名、ifindex、flags、MAC；
6. 关闭 socket 并返回；在帧构造代码和唯一 `sendto()` 调用之前退出。

成功输出包含 `sendto_calls=0; packet_transmitted=0`。此模式不打开/关闭接口，不设置 IP，不修改路由或服务，不挂载持久文件系统，不写块设备。

普通无参数模式仍保留单次发送路径；源码中唯一的 `sendto()` 调用点保留，且无重试。

## 3. 构建验收

Initramfs workflow：
- Run：`46560810426`
- 结果：SUCCESS
- 源码/Workflow revision：`e34ce4dfb898d04a7e7c0162f15ea0c2a61155ba`
- Artifact：`panther-x2-g6-b-initramfs-ip-PREPARE-ONLY`
- Artifact ID：`15445956504`
- ZIP digest：`sha256:07706937edc2e71e4f3c23ed25e5c9240aff8876c97f3e3fcef115ae8bcc2ee7`
- `uInitrd` SHA256：`edb6cdd1c29061b91380d08d395f34b38c02fb2882faf3d1a3b268e39e98e0b7`
- `initramfs.cpio.gz` SHA256：`9106efca51709993bf9a45032283e0887561d54edd45251097b9111deb0693ae`
- `g6b-tx-once` SHA256：`59d1449bbd9d871c6d55ab5be2b40089da2e96a3841fbd6e7c9eb436f0009d7e`

CI 完成静态 AArch64 编译、ELF 检查、QEMU `--self-test`、initramfs 组装与解包比对及 SHA256 检查。CI 对 `--check-only` 路径做源码级门控与清单声明检查。

**限制：** QEMU self-test 不执行 AF_PACKET 系统调用；CI 没有在目标内核上运行 `--check-only`。因此上述结果只证明源码构建、打包和静态结构检查通过，不证明 Panther X2 上 AF_PACKET socket/ioctl 实际成功。

## 4. Etcher 镜像打包

重新打包 workflow：
- Run：`46561175643`
- 当前状态：运行中（本记录创建时）
- 输入：冻结 G6-A SU08G Etcher 镜像 + 本轮 G6-B Initramfs artifact。
- 目标：只替换 uInitrd 和更新 TEST-INFO；内核 Image、DTB、boot.scr、boot.cmd、GPT、U-Boot proper 保持不变。
- 未对任何物理 TF/eMMC 介质执行写入。

最终 Etcher artifact 与 SHA256 必须在 workflow SUCCESS 后另行补录；此时不得将此前旧版 G6-B 镜像误当作本轮新镜像。

## 5. 实机安全验证顺序

1. 先审阅最终 Etcher artifact、manifest、镜像 SHA256 和不变文件核验结果。
2. 若用户单独授权，仅写入 SU08G 测试卡；SN64G 与 eMMC 不动。
3. 启动后先检查 eth0、ifindex、operstate、carrier、MAC 和链路速率。
4. 在 iMac tcpdump 尚未启动前，不执行任何发送程序。
5. 先运行 `/bin/g6b-tx-once --check-only`。预期它只创建 AF_PACKET socket 并完成三个 ioctl，明确输出零 sendto。
6. 若 check-only 失败，停止；不得运行无参数发送模式，不得反复尝试或临时改配置。先根据 errno 定位。
7. 只有 check-only 完整通过、iMac 抓包已就绪，并在当时重新取得用户明确授权后，才可考虑运行无参数模式一次。
8. 单帧发送仍不等同 TX-PASS；必须由对端捕获并核对完整帧内容。

## 6. 当前证据分级

**已验证：**
- G6-B AF_PACKET 程序已改为单 socket ioctl 路径；
- check-only 源码路径位于唯一 sendto() 之前；
- 静态 AArch64 编译、initramfs 构建、CI 静态检查通过；
- 当前 Initramfs artifact 已生成。

**未验证：**
- 新版程序在 Panther X2 运行时创建 AF_PACKET socket；
- AF_PACKET socket 对 SIOCGIFINDEX/SIOCGIFFLAGS/SIOCGIFHWADDR 三个 ioctl 的实机支持；
- check-only 实机执行结果；
- 真实 Ethernet TX 和对端收帧。

**明确未执行：**
- 本轮未访问 Panther X2；
- 未烧录 SU08G、SN64G 或 eMMC；
- 未打开 eth0；
- 未发送任何测试帧；
- 未修改内核、DTB、驱动或系统网络配置。

本轮目标是先消除可由非发送检查发现的运行时问题，不把 CI PASS 夸大为硬件 TX PASS。


## 7. 最终 Etcher 镜像打包验收（2026-12-01 补充）

Etcher 打包 workflow 已完成：
- Run：`46561175643`
- 结果：SUCCESS
- Artifact ID：`15444659672`
- Artifact 名称：`panther-x2-g6-b-SU08G-Etcher-image-PREPARE-ONLY`
- ZIP 大小：15,565,787 bytes
- ZIP SHA256：`09a4b41d327464ffb183e1d0df7909889b2e15ee5c124aa663b5c0ce64d8a67e`
- Gzip 镜像 SHA256：`ac4e1d53fd08b0806515654e8d10e9e20dcdb095978ca0c5c708f7d5fd6d8330`
- 解压 raw 镜像 SHA256：`99aed7bd6abc7a84e165acce10dc4d83f852451cea71126fea465a8ef2be7883`
- 镜像大小：7,948,206,080 bytes（SU08G）

打包日志与 artifact 清单已核对：
- G6-A 原始镜像输入 SHA256 校验通过；
- G6-B Initramfs artifact 内部 SHA256SUMS 校验通过；
- 镜像只替换 uInitrd 并更新 TEST-INFO；
- Image、boot.scr、boot.cmd、DTB 与原文件逐字节 cmp 通过；
- 原有分区文件清单一致；
- U-Boot proper raw LBA 16384 区域 SHA256 与 G6-A 基线一致；
- GPT 校验通过；只读 e2fsck 无错误；
- 压缩镜像 gzip -t、解压后 raw SHA256 对照通过；
- 最终 artifact 内 30 个文件的 SHA256SUMS 全部通过。

镜像分区布局：PANTHER_BOOT ext4，起始 LBA 32768，结束 LBA 15523806。目标是 SU08G；不应写入 SN64G 或 eMMC。

## 8. 对上次 AF_INET 故障的内核配置交叉确认

从最终 artifact 内的 `kernel.config` 直接核实：
- `CONFIG_NET=y`
- `CONFIG_PACKET=y`
- `# CONFIG_INET is not set`
- `CONFIG_NETDEVICES=y`
- `CONFIG_STMMAC_ETH=y`
- `CONFIG_STMMAC_PLATFORM=y`
- `CONFIG_DWMAC_ROCKCHIP=y`

这与实机错误完全吻合：旧程序请求 `AF_INET/SOCK_DGRAM`，但本镜像内核未启用 INET，因此返回 `Address family not supported by protocol`；AF_PACKET 则由 `CONFIG_PACKET=y` 提供内核配置支持。

这显著降低了新版 AF_PACKET socket 创建失败的配置层风险，但仍不是实机系统调用成功的证明。程序还需要 root 权限（initramfs shell 默认以 root 运行）和接口处于 UP/RUNNING；运行时 ioctl 也必须在实机验证。

另经完整源码审查，`--check-only` 分支在帧构造、`sockaddr_ll` 组装和唯一 `sendto()` 之前关闭 socket 并返回；该分支自身没有任何发送调用。唯一 `sendto()` 仅在普通无参数模式中执行一次。

## 9. 最终交付边界

镜像已完成 PREPARE-ONLY 构建与静态/结构校验，可以作为待烧录候选件；但这不代表用户已授权物理写卡。当前仍未烧录、未启动新版镜像、未打开 eth0、未运行 check-only、未发送测试帧。

建议执行顺序不变：先在用户明确授权后仅烧录 SU08G；启动后确认链路，再执行 `/bin/g6b-tx-once --check-only`。任何失败立即停止，不执行普通无参数模式。只有 check-only 成功、iMac tcpdump 就绪，并取得新的明确单帧发送授权后，才进入实际 TX。
