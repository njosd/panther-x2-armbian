# Panther X2 项目 A：分阶段实施计划（B0—B7）

- 日期：2026-11-21
- 从属文档：[项目 A 总路线图](PANTHER-X2-PROJECT-A-MASTER-ROADMAP-20261121.md)
- 当前状态：B1 干净 RAM 构建流程已写入仓库，尚未运行 CI；eMMC pre-Linux 安全门未通过，未获准写卡或实机启动

## 执行纪律

**总原则：步子小一点，风险可控。单次试验只改变一个变量，结果必须可归因。**

1. 每次开始先回读总路线图、本计划和相关阶段最新报告。
2. 复用仓库已有证据和 artifact；不得重复已完成测试。
3. 每个子步骤只设一个目标和一个待验证变量；B1—B3 固定 JP-TvBox U-Boot proper，并尽量固定 Kernel、DTB、initramfs、BusyBox 与工具版本。
4. B1 第一份基线不预置任何网络工具、网络协议栈、Ethernet 驱动、存储驱动、USB 驱动、模块或固件；Linux 只从 RAM initramfs 运行。
5. 每次试验前写明目标、固定条件、唯一变量、预期结果和停止条件；试验后记录命令、退出码、操作前后状态、日志和原始结果。
6. 按启动/设备识别、接口/link、ARP、静态 IPv4/路由、ICMP、TCP、UDP 分层推进；上一层失败即停止，不叠加变量、不越级测试。
7. 失败先界定故障层级并分析现有证据；不得同时更换内核、DTB、驱动、工具和网络配置来碰运气。
8. 若一次试验改变多个变量，或无法区分各变量影响，该次结果不得作为可靠根因证据；先恢复已知基线，再拆分试验。
9. 顺序为静态审计 → CI 构建 → artifact 审查 → 安全门 → 明确授权写卡 → 实机验证。
10. CI 成功不等于实机启动成功；实机启动成功不等于网络验收成功。
6. 未经明确授权，不安装软件、不修改系统/内核/驱动/网络服务，不写 TF/eMMC，不启动实验固件。
7. eMMC pre-Linux 写入安全门未通过，禁止进入写卡与上电启动。
8. 项目 A 不开展网卡故障根因调查；仅执行本计划定义的基础网络功能验收。

### 项目 B 成果复用与禁止重复实验

- 开始每个子步骤前，除回读项目 A 文档外，还必须检索项目 B 归档中的相关报告、实验记录、源码审计、原始日志和产物摘要。
- 项目 B 已完成且证据充分的实验直接引用其结果，不得在项目 A 中重复执行；记录原报告路径、实验条件、结论等级和适用范围。
- 继承结论时保持原证据等级：已验证、静态审计确认、待验证、推测/候选不得混淆。
- 若认为必须补测，先写明旧实验为何不能回答当前问题、环境变化或证据缺口，以及本次补测的最小范围；未经项目 A 既定授权不得执行。
- 项目 B 继续封存。读取和使用其成果不构成恢复项目 B；不得主动扩展其专项排障任务。

## B0 — 基线与安全前置审计

### B0.1 冻结启动资产基线
- 回读 JP-TvBox U-Boot 归档清单与 SHA-256。
- 回读 Panther X2 原版 U-Boot 归档清单与 SHA-256。
- 回读 2026-11-17/18 UART 启动日志，确认实际执行的 SPL/proper 组合。
- 核对 Kernel、DTB、initrd/uInitrd、boot script 已有 artifact 与历史摘要。
- 形成 B0 manifest，不重复下载已归档且哈希已确认的固件。

验收：每项资产注明来源、版本、介质、SHA-256 和证据等级；明确区分 eMMC 前级 SPL 与 TF JP proper。

### B0.2 JP proper 测试基线论证
- 将 JP-TvBox proper 固定为 B1—B3 测试入口。
- 明确它是测试基线而非最终 U-Boot 选型，也不是完整 JP SPL+proper 组合。
- B1—B3 不升级/替换 JP proper；启动失败先审查 Linux 侧资产和参数，不自动换另一套 U-Boot。
- 长期 U-Boot 比较留至 B5。

验收：总路线与实施计划的启动链表述一致，不把 JP IDB/SPL 说成当前 eMMC 正在执行的 SPL。

### B0.3 Kernel 与 Panther X2 DTB 复核
- 目标系列固定为 Linux 6.18.y，不以 6.12 或 6.1 作为项目 A 构建目标。
- Ophub 6.18.64 预编译包只作历史对照；实际 config 含网络栈和 built-in GMAC/MDIO/PHY 驱动，明确不合格，不得作为 B1 输入。
- B1 不使用任何 Ophub 预编译 Image/DTB。首轮源码候选锁定为 ophub/linux-6.18.y commit aee4e352a15d636cbc484f56819c6e59474dfd9f（Makefile 确认为 6.18.63）。
- CI 从该精确 commit 自建 Kernel；以冻结的 RK35xx 基础配置 + B1 网络隔离 fragment 生成最终 `.config`。冻结 B1 artifact 实际包含 BLOCK/MMC/USB host/USB storage 与 MODULES 支持（均为 y），但不启用网络栈/网卡、无线/蓝牙；最终 rootfs 使用 RAM initramfs，`/init` 不挂载/写入持久化文件系统。
- 该 6.18.63 源码在 CONFIG_NET=n 下暴露 kobject_uevent stub 对网络 skb 释放函数的链接依赖；B1 使用 scripts/panther-x2-b1/patches/0001-kobject-uevent-config-net-n.patch，将无网络 stub 改为拒绝非空 skb、对空指针直接返回。alloc_uevent_skb 本身仅在 CONFIG_NET 下存在，因此无网络构建不应接收有效 skb。补丁不启用网络栈，不修改任何网卡驱动；必须纳入构建输入哈希和审计。
- clean-test DTB 从同一 commit 的 Panther X2 DTS 派生；保留原始 DTS，不覆盖上游文件。必须核验 Panther X2/RK3566 model/compatible、UART2 stdout-path、GMAC/MDIO/PHY 与 SDIO/Wi-Fi 的禁用状态；保留 TF/eMMC、USB host/PHY0、UART1/UART2，移除 Bluetooth 子节点及 Wi-Fi/BT 板级节点。
- 有线千兆 Ethernet Kconfig 依赖审查只为 B2 服务：网络基础协议、MAC/GMAC、MDIO/PHY/PCS 及共享总线/中断/DMA/时钟/复位依赖。B1 中全部隔离。
- Wi-Fi/无线网络、蓝牙及其控制器/驱动/固件/协议/用户空间组件永久排除，不开展 Kconfig 依赖研究、不构建、不测试、不作为后续引入项；USB/PCIe 外接网络适配器同样排除。
- 该 commit 仅为首轮可复现构建候选；CI 配置、编译、DTB 与 artifact 审查通过前，不视为已锁定可用内核。

验收：固定源码 commit、交叉工具链、最终 .config、Kernel Image、从同一源码构建的 clean-test DTB、initramfs 和 BusyBox 的哈希；记录 DTB model/compatible、禁用节点和未验证边界。

### B0.4 eMMC pre-Linux 写入安全审计
- 确认当前实际 eMMC IDB/SPL 身份，不用 JP IDB 哈希替代。
- 尽可能追溯实际 SPL/proper 源码 commit、defconfig、最终 .config。
- 审查 SPL A/B、MMC fallback、Vendor Storage、环境保存、升级/recovery 等自动写路径。
- 核对 GPT、misc、Vendor Storage LBA 7168–7679、boot0/boot1/RPMB 等可能写入目标。
- 回读已完成 EXT_CSD/WP 查询记录；信息不完整时只设计只读补查。
- 芯片级 power-on write protect 必须先证明支持能力、WP group、覆盖范围和复位保持语义；设置本身是硬件配置写操作，须另行授权，严禁永久写保护。
- 不得清除 eMMC IDB、改写 boot area、短接或拆焊试错。

验收：形成正常启动、TF 读取失败、proper/FIT 校验失败、MMC 初始化失败/回退等路径的写入目标矩阵。无法证明 eMMC 不写入且没有可靠隔离保护时，安全门不通过。

### B0.5 实验介质确认
- 8GB SU08G：CID `035344535530384780b16ad9b700c15f`，sectors 15,523,840；每次写入前重新核对身份。
- 64GB SD64G 对照卡：冻结，不写入、不格式化。
- eMMC DF4032：冻结，不写入。
- 每次写卡前重新确认 CID、型号、容量、设备节点、分区及挂载状态，不依赖历史 mmcblk 编号。

验收：目标介质唯一且卸载；B0.4 通过；用户明确授权本次具体写入。

## B1 — 最小 RAM Linux 启动

### B1.1 组件清单

B1 构建一个以 RAM initramfs 为 root 的最小启动底座。网络栈/网卡、Wi-Fi/蓝牙隔离；冻结 artifact 保留 RK35xx 基础配置中的 BLOCK/MMC/USB host/USB storage 驱动，以及 Panther X2 的 TF/eMMC、USB host/PHY0 节点。存储支持存在不等于挂载持久化文件系统；`/init` 不挂载/写入持久化存储。

必须包含：
- 固定版本 ARM64 Kernel；
- 与 Kernel 匹配的 Panther X2 DTB；
- 与当前启动方式兼容的 gzip legacy initramfs/uInitrd；
- 静态 BusyBox；
- 简洁、可审计的 `/init`；
- UART console/earlycon；
- 必要 procfs、sysfs、devtmpfs、tmpfs；
- Linux B1 最终 `.config` 包含 `CONFIG_BLOCK=y`、`CONFIG_MMC=y`、`CONFIG_USB=y`、`CONFIG_MODULES=y`；DTB 保留 TF/eMMC 与 USB host/PHY0，禁用 SDIO。U-Boot 启动前从 TF 读取 Image/uInitrd/DTB；Linux 启动后可以枚举已启用的 MMC/USB 设备，但 root 仍是 RAM initramfs，`/init` 不挂载/写入持久化文件系统。
- Kernel 从源码以独立 allnoconfig + 最小 fragment 构建；网络栈及 Ethernet MAC/GMAC、MDIO、PHY/PCS 驱动必须未编入内核，而不只是模块未加载。
- B1 clean-test DTB 必须禁用 GMAC/MDIO/PHY 与 SDIO/Wi-Fi；保留 TF/eMMC、USB host/PHY0、UART1/UART2 和必要 SoC 时钟/pinctrl；删除 Wi-Fi/蓝牙相关板级节点与 GPIO/power-sequence 描述，并移除 UART1 下 Bluetooth 子节点。
- 网络工具（ip、ARP/ICMP、TCP/UDP）仅在网络子系统及对应设备驱动按序通过验证后逐项加入，不得为了减少重建次数预置到第一份干净基线。

不包含：
- 任何网络用户空间工具、DHCP/DNS/SSH；
- Wi-Fi/无线网络、蓝牙及其驱动/固件/协议；
- USB 外接网卡驱动、Wi-Fi/蓝牙驱动/固件/协议；不把 USB host、MMC/eMMC/SD、块设备支持列为禁用项，它们属于冻结 B1 基线。
- ethtool、NetworkManager、systemd、udev；
- Docker、存储管理、NPU/RKNN、Immich、包管理器和无关服务。

### B1.2 `/init` 行为
- 作为 PID 1，输出启动标识、Kernel/DTB/构建版本。
- 挂载必要虚拟文件系统；devtmpfs 失败即停止。
- 输出 CPU、内存、设备树 model、Kernel command line 和挂载表；确认 `/` 为 initramfs/RAM，且没有 MMC、block、USB 或网络设备被枚举。
- 只挂载 procfs、sysfs；devtmpfs 由内核自动挂载。不得挂载任何 TF/eMMC 文件系统，不自动挂载，不写持久化日志。
- B1 不编译、不调用 `blockro`：Linux 根文件系统完全在 RAM，内核也不包含 MMC/block 驱动。该设计不替代 eMMC SPL/BootROM/U-Boot 的 pre-Linux 写入安全门。
- 提供交互 ash shell；异常时打印原因并停留在诊断状态，不自动重启循环。
- B1 干净基线不得加载或 probe 网络设备/驱动；不得配置接口地址、添加路由、触发 ARP/ICMP/TCP/UDP 测试或启动监听服务。
- 必须从启动日志、Kernel config、模块清单、sysfs/设备树状态等证据确认网络专用组件未进入初始基线；若发现未计划的网络驱动或设备被 probe，B1 干净基线验收失败。

### B1.3 构建输入与复现
- 固定 Kernel/DTB/BusyBox/交叉工具链版本和哈希。
- BusyBox 选择正式稳定版；核验 Kconfig、静态链接、实际 applet 清单和许可证。
- CI 从锁定的 Linux 源码 commit 构建 Kernel Image 和 clean-test DTB；从固定 BusyBox 1.37.0 源码构建静态 ash，并按 applet 白名单生成 initramfs。
- CI 只输出 Kernel、DTB、uInitrd、initramfs、boot.scr、JP proper 参考文件、manifest 和审计证据；不制作 raw/hybrid 磁盘镜像，不写 TF/eMMC。
- 保存 manifest、下载校验、构建日志、ELF 架构/静态依赖、initramfs 文件清单、权限和 SHA-256。
- 对 workflow YAML、shell、init 脚本执行静态语法检查。

### B1.4 静态验收
- Kernel 为 ARM64 Linux Image；最终 .config 中网络栈、Ethernet 驱动、无线/蓝牙、USB、MMC/block 和 MODULES 均未启用，且无 `.ko`。
- DTB 的 model/compatible 对应 Panther X2/RK3566；GMAC/MDIO/PHY 与 SDIO/Wi-Fi 节点禁用；TF/eMMC、USB host/PHY0、UART1/UART2 保持冻结 B1 基线状态，Bluetooth 子节点移除，UART2 为 console。Linux root 为 RAM initramfs；`/init` 不挂载/写入持久化文件系统。
- `/init` 存在且可执行。
- BusyBox 为 ARM64 静态 ELF；`/init` 所需 `ash/sh/cat/dmesg/mkdir/mount/tail/uname` 全部存在；网络 applet 不存在，实际 applet 清单不超过最小白名单范围。
- initramfs 可解包，目录/权限正确，压缩格式与启动脚本兼容。
- boot script 对 Kernel、DTB、uInitrd 加载逐项检查。
- 输入和产物摘要齐全。

停止条件：来源/哈希不明、Kernel/DTB 不匹配、initramfs 格式不兼容或脚本不 fail-closed，不得写卡。

### B1.5 实机启动（安全门及授权后）
1. 重新识别 SU08G CID/name/sectors，确认不是 eMMC 或 64GB 对照卡；
2. 确认 TF 分区卸载；
3. 写入经审查的测试启动介质；
4. 复核写入后关键文件/区域；
5. UART 完整采集 SPL 到 Linux shell 日志；
6. 不执行 eMMC 写入命令，不挂载持久化 rootfs。

B1 通过标准：Linux 执行 `/init` 并进入 UART ash shell；Panther X2/RK3566 model、CPU、内存和 UART2 正常；Kernel/DTB/initramfs 与 BusyBox 均为本轮锁定资产；没有 MMC/block、USB、网络或无线/蓝牙设备 probe；未挂载持久化文件系统；无 panic、解包错误或重启循环。实机启动仍须先通过 B0.4 eMMC pre-Linux 安全门并取得本次授权。


### B1.6 组件级分批验收与故障隔离门

本节是 B1 到 B2 的强制放行规则，也是项目 A 总目标的核心执行机制。先证明干净启动基线稳定，再逐项加入网络组件，观察哪个组件/最小依赖闭包的加入首次改变系统行为。任何未经验证的网络变量不得预先混入基线。

**总规则：B1 干净基线先排除网络功能变量；此后仅允许为板载有线千兆 Ethernet 逐项引入必要组件，禁止预置或批量启用。Wi-Fi/无线网络、蓝牙及其所有相关组件永久排除，不属于任何阶段的候选。每个有线组件逐项验证、逐项归档；前一项通过后才允许进入下一项。任何一项失败，立即停在该组件边界，不得继续叠加。**

验收分为三个证据层级，不能互相替代：
- **构建/静态检查**：确认文件格式、架构、配置、依赖、入口和哈希正确；不能据此声称目标硬件运行正常。
- **组件独立功能检查**：在固定环境下单独检查组件自身行为；不能把构建成功当作功能通过。
- **目标硬件实机检查**：记录 Panther X2 上的实际启动、运行状态和原始日志；只有此层证据才能支持对应硬件行为“已验证”。

按以下顺序逐项放行：

1. **Kernel 与 Panther X2 DTB**
   - 静态阶段分别核对 Kernel 架构/配置/哈希，以及 DTB 的 model、compatible、结构和哈希；再核对二者匹配关系。
   - 实机阶段以固定启动链加载这一对资产，观察 Kernel 是否启动、是否识别 CPU/内存/UART/设备树及必要设备。
   - Kernel 与 DTB 在启动时作为匹配组合运行；不得在同一轮同时更换 Kernel 和 DTB。若需替换其中一个，另立试验并固定另一个。
   - 未通过：停止，不进入 initramfs 用户空间功能验收。

2. **最小 initramfs**
   - 静态核对归档格式、压缩方式、目录结构、/init 路径与权限、必要设备节点/挂载点。
   - 实机确认 Kernel 能解包并切换到该 initramfs，执行 /init；确认系统从 RAM 运行，不依赖 TF/eMMC 文件系统作为根文件系统，不挂载持久化 rootfs。
   - 未通过：停止，不进入 BusyBox 功能验收。

3. **静态 BusyBox**
   - 静态核对 ELF 架构、静态链接属性、动态依赖情况、配置和实际 applet 清单；逐一核对 /init 调用的 applet。
   - 实机在 RAM initramfs 中单独验证 ash 交互及本阶段必需的基础命令（例如 mkdir、mount、cat、grep、dmesg）；命令清单以实际构建配置为准。
   - 未通过：停止，不进入网络工具验收。

4. **网络子系统与设备驱动的分层引入（先驱动依赖、后用户空间工具）**
   - 干净基线验收后，先对网络协议栈、MAC/GMAC、MDIO、PHY/PCS 及其必要共享依赖建立独立变更集；每次只加入一个最小依赖闭包。GMAC/STMMAC/DWMAC 只能作为单独受控变量重新引入，不得随候选内核默认配置进入基线。
   - 每次引入前后比较最终 .config、模块/内建状态、DTB、设备 probe 日志、sysfs 设备状态及启动日志；明确本轮只改变了哪一项。
   - 若组件引入后出现异常，立即停止，不继续加入工具或其他驱动；保留失败版本与日志，回退到最近已验证基线。项目 A 记录“引入该组件后行为发生变化”的证据，不自动扩展为项目 B 的根因专项调查。
   - 未通过：停止当前组件引入，不进入下一网络组件或任何网络收发测试。

5. **ip 工具**
   - 在网络子系统及目标设备驱动已分别通过后，才单独加入 ip；静态核对二进制架构、链接依赖、版本/来源和所需功能。
   - 其功能验收放在 B2：先只读检查接口/link，再按 B2.2 顺序分别验证接口启用、静态地址、路由等。每个动作独立记录；不得一次性配置接口、地址和路由。
   - 未通过：停止 B2 当前子项，不进行 ARP、ICMP、TCP 或 UDP 测试。

每一项均使用同一份已锁定的基线资产，除本项明确允许的唯一变量外，不更换版本、不改变启动链、不引入其他新组件。记录至少包括：组件名称与版本/哈希、静态检查结果、实机命令与退出码、操作前后状态、UART/kernel 日志、必要时的两端收发证据、判定等级和停止/放行结论。

**放行条件：**本组件所有规定检查通过、证据完整且可归因，才允许进入下一项。若失败，先定位在构建、装载、初始化还是组件运行边界；不得用增加工具、替换多个组件或继续跑完整网络测试来绕过失败。组件级通过只代表该组件及其规定范围通过，不自动代表整个最小系统或网络功能通过。


## B2 — Panther X2 板载有线千兆网口分层连通性

前置：B1 通过；测试端点、LAN 参数和安全边界已确认。B2 每次只执行下面一个验证子项；前一项通过并归档后，才进入下一项。

### B2.1 工具范围
只加入接口/link 查询、接口启用、静态 IPv4/掩码、路由、邻居表/ARP、ICMP ping 所需最少命令。先验证 BusyBox `ip`/`ping`，缺功能再加入必要上游工具。不得将 DHCP、DNS、SSH、NetworkManager 或完整 iproute2 作为默认依赖。

### B2.2 单项试验顺序
1. 只读读取接口名、MAC 传递结果、link/carrier；
2. 单独启用接口，确认状态变化；
3. 单独配置经确认且不与现网冲突的临时静态 IPv4；
4. 单独检查内核自动生成的直连路由；如需手动添加路由，作为独立试验；
5. 单独检查 ARP/邻居解析；
6. 单独 ping 同网段测试主机；
7. 单独 ping 网关；
8. 需要时以已知 IP 测外部路由，不依赖 DNS，作为独立子项；
9. 确认所有配置只存在于 RAM，重启不持久化。

每个子项开始前记录基线；若失败，停止在该子项，不继续执行后续步骤。不得在同一轮中同时改接口状态、地址、路由和测试端点。

所有地址参数以执行前读取的当前 LAN 配置为准，不在计划中预设固定地址。

### B2.3 通过标准
接口/link 可观测；静态地址/路由正确；ARP 解析成功；同网段主机和网关双向 ICMP 连通；外部路由子项（如执行）以 IP 目标成功；多轮可重复并记录丢包/时延/计数；无持久化写入。

停止条件：接口/link 不存在或静态配置失败时，只收集最小必要状态并停止本阶段，不擅自升级内核/U-Boot或转入驱动根因排障。

## B3 — 板载有线千兆网口分项 TCP/UDP 验证

前置：B2 通过。TCP 与 UDP 是两个独立试验，不得在同一轮同时引入或修改两种协议测试条件。

### B3.1 工具选择
- 先评估 BusyBox nc 的 TCP/UDP 模式；
- 不足时选上游轻量工具，最后才考虑独立小程序；
- ethtool 只用于只读状态查询；
- tcpdump 不进入 initramfs，需要监听时由 iMac/局域网另一主机承担；
- 不默认引入完整 iproute2。

### B3.2 步骤
1. 固定测试主机、端口、协议、接口和静态地址；
2. 先单独进行 TCP 建连与简短双向数据交换，完成归档后停止；
3. 在保持其他条件不变的独立试验中，再进行 UDP 单播双向收发；
4. 仅在确有需求时另立试验做限定范围 UDP 广播，明确目的地址、端口、payload、次数，由外部同二层主机记录；
5. 按需读取只读接口状态，但不得与协议变量变更捆绑；
6. 保存命令、双方日志、时间戳、包数和结果。

### B3.3 通过标准
TCP 双向数据交换成功；UDP 单播双向收发成功；如执行广播子项须有外部接收证据；多轮可复现；工具依赖可追溯。单个协议成功不外推为全部网络功能通过。

## B4 — 板载有线网络相关基础用户空间按需扩展

只有 B1—B3 通过且存在明确需求时逐项评估 DHCP client、DNS resolver、SSH、日志/设备管理、网络管理服务等。一次只增加一个组件或依赖组，记录来源、版本、资源占用、验证和回退方法。

## B5 — 长期 U-Boot 与启动架构评估

### B5.1 候选
Panther X2/Ophub 原版、JP-TvBox、Rockchip 官方 RK3566 DDR/SPL/BL31、NixOS/mainline Panther X2 配方及其他有实机证据的候选。

### B5.2 审计顺序
源码与配置锁定 → DDR/双 CS/rank 匹配 → SPL pinctrl/MMC/TF/eMMC 时序 → proper/FDT handoff → 启动介质来源 → Vendor 数据只读与传递 → 更新/回滚/救援/掉电恢复 → 形成受控实机 A/B 方案。

### B5.3 决策原则
不以单次启动为唯一标准；综合板级匹配、可复现构建、维护性、升级恢复和 eMMC 数据安全。JP proper 保持已知测试基线，直到新候选完成证据闭环。

## B6 — 正式用户空间与上游体系融合

根据 B1—B5 结果选择 Debian/Ubuntu 或 Ophub/Armbian 基础用户空间；从 RAM 验证环境逐步迁移，不直接膨胀 B1。硬件部分优先明确适配 RK3566/Panther X2 的代码，通用用户空间使用上游。正式 eMMC 安装需另行制定分区、启动、更新、备份、恢复和数据保护方案。

## B7 — 长期运行能力与其他项目衔接

基础系统稳定后再分别评估存储、温控/功耗、NPU/RKNN、Docker、Immich、家庭照片备份、恢复与迁移。它们不是 B1—B3 的组件，不得提前塞入最小验证系统。

## 当前任务状态

- [x] 统一名称为项目 A；
- [x] 固定 JP proper 为 B1—B3 测试基线；
- [x] 区分 eMMC SPL 与 JP proper 的混合链；
- [x] 明确从头构建、上游优先、版本锁定；
- [x] 明确 B1/B2/B3 分层边界；
- [x] B0.3 已锁定首轮源码候选 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`（6.18.63），并新增干净内核/BusyBox配置、DTB隔离脚本与独立 B1 workflow；
- [ ] 静态审查新 workflow、Kconfig fragment、DTB 派生脚本与 initramfs；
- [ ] 运行 B1 clean RAM workflow；
- [ ] 审查 B1 artifact 中的最终 config、Image、DTB、BusyBox applet 清单、initramfs 和哈希；
- [ ] B0.4 完成 eMMC pre-Linux 写入安全门；
- [ ] 安全门通过且获本次授权后，写入 SU08G 并完成实机启动；
- [ ] B1 通过后执行 B2；
- [ ] B2 通过后执行 B3；
- [ ] B3 通过后进入 B5。

## 每次状态更新记录

| 字段 | 内容 |
|---|---|
| 日期 | YYYY-MM-DD |
| 阶段/子步骤 | Bx.y |
| 目标 | 本次唯一验证目标 |
| 输入 | 文件、版本、commit、哈希、设备身份 |
| 操作 | 实际执行的审计/命令 |
| 结果 | 原始输出摘要 |
| 证据 | 仓库路径、日志、artifact、SHA-256 |
| 结论等级 | 已验证 / 静态审计确认 / 待验证 / 推测 |
| 安全影响 | 是否写介质/修改配置 |
| 下一步 | 唯一最合理后续任务 |


## 单次试验记录模板与放行规则（2026-11-21 修订）

每次试验必须先建立记录，字段至少包括：

| 字段 | 必填内容 |
|---|---|
| 试验编号 | 唯一编号 |
| 唯一目标 | 本次只回答的一个问题 |
| 固定基线 | Kernel/DTB/initramfs/BusyBox/工具版本及哈希、启动链、硬件与介质身份 |
| 唯一变量 | 本次唯一允许改变的项目；若为只读观察，明确写“无配置变量” |
| 操作前状态 | 接口、地址、路由、设备状态、日志等相关基线 |
| 操作与结果 | 完整命令、时间、退出码、两端结果及 UART/kernel 日志 |
| 判定 | 通过/失败/无法判断及证据等级 |
| 停止条件 | 是否触发；失败时明确停止，不叠加下一项 |
| 下一步 | 只提出一个最有价值的后续验证 |

若发现多变量同时变化、试验端点不稳定、证据缺失或结果无法归因，本轮标记为“不可用于根因判定”，先恢复已知基线，不得据此扩大组件或修改驱动。任何破坏性操作、系统配置变更、Actions 触发、TF 写入和设备启动仍遵守各自的单独授权要求。

## B1/B2 边界辅助测试：U-Boot 独立网络能力审计与 DHCP 验证（2026-11-22）

**定位：** 本项是 B1 完成后、Linux B2 有线网口组件逐项引入前的可选辅助证据，不属于 B1 干净基线，不改变 B1 的验收标准，也不替代 Linux 分层验证。目的在于确认现有 U-Boot 是否提供独立的 Ethernet/DHCP 能力，为后续判断增加一条不同于 Linux 的对照证据链。

### A. 静态能力审计（先做，不接触设备）

1. 先检查仓库归档的 Ophub U-Boot 源码、defconfig、最终配置、构建日志及二进制信息；确认审计对象的准确版本、来源和 SHA-256。
2. 核对是否启用 U-Boot 命令行网络能力，包括 `dhcp` 命令、网络命令框架及相关配置（例如 `CONFIG_CMD_DHCP`、`CONFIG_NET`，以该版本实际 Kconfig 为准）。
3. 核对 Panther X2 对应的 Ethernet MAC 驱动、PHY/MDIO 支持、设备树节点及初始化路径是否编入该 U-Boot；区分“命令存在”与“板级网卡驱动可用”。
4. 记录静态审计结论为“支持 / 不支持 / 证据不足”，附配置片段、源码位置、构建产物和哈希。不得仅凭 U-Boot 帮助文本或其他板型配置推断 Panther X2 可用。

### B. 实机 DHCP 辅助验证（静态审计通过后另行安排）

1. 只有在 B1 干净 RAM Linux 已通过、B0.4 eMMC pre-Linux 写入安全门已通过，并完成本次具体实机操作授权后，才安排实测；不得为本测试提前写 TF、修改 eMMC 或改变当前启动链。
2. 首先确认实际启动的 U-Boot 身份、版本、来源、配置和 SHA-256。项目 B1—B3 的 JP-TvBox U-Boot proper 固定基线不得被悄然替换；若实测必须使用 Ophub U-Boot，应将其作为独立启动链对照试验，单独说明介质、SPL/proper 组合和唯一变化，并先审查其 pre-Linux eMMC 写入风险。
3. 若 U-Boot 提供 `dhcp` 且 Panther X2 网卡驱动已正确初始化，记录执行前网卡状态、接口/MAC、链路提示、DHCP 命令完整输出、分配地址/掩码/网关/DNS（若有）、服务器响应及 UART 原始日志。不得将 DHCP 成功扩大解释为 Linux 驱动已验证。
4. 若没有 `dhcp` 命令，结果记为“该 U-Boot 构建不具备此测试入口”，不得据此判断硬件好坏；不临时加入命令、不重编 U-Boot，除非另有明确批准。
5. 若命令存在但失败，先区分网卡初始化失败、链路未建立、收发失败和 DHCP 服务/配置问题；只采集最小必要日志，不连续更换 U-Boot、DTB、网线、端口或网络参数。

### C. 结果解释与证据边界

| 观察结果 | 可以支持的结论 | 不可直接推出的结论 |
|---|---|---|
| U-Boot DHCP 成功 | 该 U-Boot 版本在本次条件下完成网卡初始化，并通过 PHY/链路、MAC 收发及 DHCP 交互取得租约；为硬件路径基本可用提供强对照证据 | 不能证明 Linux DTB/驱动必然是唯一故障点；不能证明所有速率、双向流量或长期稳定性 |
| 网卡可初始化/链路可见，但 DHCP 失败 | 至少部分初始化或链路路径工作；需区分收发与 DHCP 环节 | 不能直接判定 MAC/PHY 硬件损坏 |
| U-Boot 网卡初始化失败或无链路 | 当前 U-Boot 路径未能建立可用链路 | 不能直接判定硬件、PHY 供电或时钟故障；也可能是 U-Boot 驱动、板级配置、设备树、时钟/复位/pinctrl 或供电初始化 |
| 缺少网络命令或驱动 | 当前 U-Boot 构建不适合作为该项测试环境 | 不能作为硬件故障证据 |

**放行与停止：** 静态审计通过仅允许提出一次独立实机测试计划，不自动授权启动或写卡。实测成功后，将其作为 U-Boot 对照证据归档，再按既定 B2 顺序验证 Linux；实测失败或不可执行时，不阻塞 B1 结项，也不改变 Linux 分层验证顺序。项目 A 只记录边界证据，不据此恢复项目 B 的 GMAC/MDIO/PHY 根因调查。



## 2026-11-22 决策修订：U-Boot 有线网络基准提前

**本节覆盖此前“B1 完成后再做 U-Boot DHCP 辅助验证”的顺序。** 用户明确指出历史版本已经证明 Linux 可以启动，当前最关键的未知项是 U-Boot 能否独立打通板载有线千兆网口。因此当前优先完成 U-Boot 网络基准，再继续 B1；B1 仍保留为无网络 RAM-only 隔离基线，但不再阻挡本轮网络实测。

新顺序：
1. 当前已运行 U-Boot：只读识别 Ethernet/MDIO/PHY、确认 link，再安全执行 DHCP、网关及外部 IP ping。
2. B1：无网络、无 Ethernet 驱动、无存储驱动的 RAM-only Linux。
3. B2：以 U-Boot 结果为对照，逐项引入板载 Ethernet 所需 Linux 网络栈、MAC/GMAC、MDIO/PHY 及最小依赖闭包。
4. B3：基础 IP 连通后分开验证 TCP/UDP 双向通信。

用户已明确授权在当前 U-Boot 会话中执行板载有线网口初始化、DHCP 和基本连通性测试。授权不包括重启、替换 SPL/U-Boot、启动其他镜像、写 TF/eMMC、持久化环境修改、PHY 寄存器写入或恢复 GMAC 根因排障。当前禁止 save/saveenv/fatwrite/tftpflash/tftpput/download/fastboot/rockusb/ums、任何存储写入，以及 boot/bootd/bootcmd/source/booti/reset。必要 setenv 只能是 RAM 临时变量，绝不保存。

DHCP help 显示 DHCP/TFTP 组合命令，未给出显式 DHCP-only 参数。必须先审计本构建 autoload 行为，确认 autoload=no 能阻止 TFTP 下载后才执行 DHCP；确认前不运行 DHCP，不猜测 bootfile。本轮不重启，不重新触发 BootROM/SPL；未来任何重启、写卡仍受 B0.4 安全门和逐次授权约束。

现场已确认：
- help dhcp：命令存在，描述为 DHCP/TFTP boot；语法 dhcp [loadAddress] [[hostIPaddr:]bootfilename]。
- help mii：只读 device/info/read/dump 可用；write/modify 禁止。
- help mdio：只读 list/read/rx 可用；write/wx 禁止。
- mdio list 实际输出 ethernet@fe010000:，证明该以太网控制器对应的 MDIO bus 已注册；不证明 PHY 已识别、link 已建立或 DHCP 成功。
- 完整 help 清单包含 ping；尚未执行 ping。

下一步严格一次一条命令：mii device → 识别 PHY 地址/型号 → 只读确认 link → 审计 autoload/DHCP 实现 → DHCP → LAN 网关 ping → 已知外部 IP ping。失败即停在当前层，不同时更换线缆、端口、固件或网络参数。

完整现场记录见 PANTHER-X2-UBOOT-NETWORK-BASELINE-20261122.md。


## 2026-11-27 环境切换原则修订：B1 RAM 基线不是最终运行环境

用户确认项目 A 第一轮总目标不变：在 Panther X2 实机上运行最小网络组件的 Linux 6.18，通过分层验证最终打通板载 GMAC1 的真实 TX 数据流。后续所有阶段不得把 B1 纯净 RAM 系统当成项目 A 的最终网络运行环境。

### 三种环境必须区分

1. **B1-clean（已完成启动基线）**：6.18.63 + Panther X2 DTB + 纯净 RAM initramfs；网络协议栈、GMAC、MDIO、PHY 均隔离。只用于确认启动链、内核、DTB、initramfs 和基础 shell，不再承担后续网络功能验收。
2. **G2-B build-only（构建隔离环境）**：仅验证新增 MFD 配置、依赖闭包、编译链接与产物；RK809 节点保持 disabled，不作为硬件运行环境，不以 QEMU 结果代替 Panther X2 实测。
3. **Project-A 6.18 minimal runtime（项目 A 正式实验运行环境）**：G2-B 通过后，在首次 G2-PROBE 前建立。固定 6.18.63 kernel、匹配 Panther X2 DTB、最小 RAM initramfs/BusyBox 用户空间、固定 JP-TvBox U-Boot proper；之后按门逐项引入所需驱动和用户态工具。此环境运行于 Panther X2 实机，是真实硬件验证环境。首轮不要求 eMMC 持久化 rootfs，也不提前引入完整 Armbian/systemd/NetworkManager/DHCP/DNS。

### 切换时点与执行要求

- B1-clean 通过后不再将 B1 作为后续网络测试镜像；B1 仅保留为可回退的纯净启动基线。
- G2-B build-only 完成后、G2-PROBE 之前，冻结 Project-A 6.18 minimal runtime 的资产清单、最终 `.config`、Image、DTB、initramfs、BusyBox、bootargs、源码 commit、工具链和 SHA-256；准备独立实验介质/镜像，保留 B1 回退资产。
- 从 G2-PROBE 开始，所有需要硬件功能证据的阶段都在 Panther X2 实机的 Project-A 6.18 minimal runtime 中进行；不得用 QEMU 或 B1-clean 的结果代替。
- G2/G3/G4 是 provider/PMIC/IO-domain 等前置组件激活门；GMAC/MDIO/PHY 恢复后才具备真实 TX 的硬件前提。**第一轮真实 TX 测试在 R7/G6 对应门完成后立即进行**，采用预先冻结的 AF_PACKET 专用发送程序和独立对端抓包；不等到 ARP/IP/TCP/UDP。
- 若某个硬件阶段必须重启，继续使用同一套 Project-A runtime 资产，仅修改本阶段允许的唯一配置变量；每轮记录实际启动的 Image/DTB/initramfs 哈希，避免“以为启动的是新镜像”。
- 只有 TX-PASS 后才扩展 RX、ARP、IPv4、ICMP、TCP/UDP；首轮 TX-PASS 前不为方便而引入完整发行版用户空间。

### 存储与安全边界

Project-A minimal runtime 首轮优先采用 RAM initramfs，以避免将 eMMC/TF 存储驱动、持久化挂载和文件系统行为混入 TX 验证变量。启动资产可由已固定的 U-Boot 从专用 SU08G TF 读取；不得写 eMMC，不触碰冻结的 64GB 对照卡。任何 TF 写入/实机启动仍按逐次授权规则执行。RAM 根文件系统不等于 B1-clean：两者内核版本可相同，但网络配置、驱动集合、用户空间和阶段用途不同。

**核心判断：项目 A 的“真实运行环境”指真实 Panther X2 上运行的项目 A 专用 6.18.63 最小系统，不等于必须先安装完整发行版或持久化 rootfs。**

## 2026-11-27 G2 runtime 资产准备进度

G2-B 已通过（run `45924949130`）。现已新增 PREPARE-ONLY runtime packaging workflow：
`.github/workflows/package-panther-x2-g2-runtime.yml`

固定输入：
- G2-B Image / config / DTB：artifact `15167050233`，run `45924949130`；
- B1 static BusyBox / JP-TvBox U-Boot proper：artifact `14890817693`，run `45328201244`；
- Image SHA256：`c8ad5e8c6d4f7b095374abd66e2fc44379e83954c3991b453c3d7c8da3b7edf7`；
- DTB SHA256：`f6d83d86231b50c903abdf158893b6caa1e8c2aab931c9bf2dbb1b6ca36576dc`；
- BusyBox SHA256：`2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`；
- JP-TvBox U-Boot proper SHA256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`。

新 runtime 使用 RAM initramfs 和 B1 已验证的静态 BusyBox，不安装持久化 rootfs。其 init 仅输出系统/DTB/接口状态并进入 shell；不配置网络、不发送报文。安全基线继续将 RK809、GMAC1、MDIO、RTL8211F 节点设为 disabled。U-Boot load addresses 与 bootargs 沿用已验证组合。

本次只完成脚本与 workflow 的仓库准备，workflow 尚未运行，因此没有 runtime image 或新的 runtime artifact。下一步只运行该 PREPARE-ONLY workflow 并审查产物；不写 SU08G、不碰 SN64G/eMMC、不启动 Panther X2。G2-PROBE 仍须先完成独立副作用审查和明确授权。

**纠错（2026-11-27，按冻结 artifact 回溯）：** B1 实际构建产物并非关闭存储/USB。B1 build workflow（run `45309219886`）明确验收 `CONFIG_BLOCK=y`、`CONFIG_MMC=y`、`CONFIG_USB=y`、`CONFIG_MODULES=y`；实际 B1/R1 DTB 保留 TF/eMMC、USB host/PHY0、UART1/UART2，禁用 SDIO/Wi-Fi、GMAC1/MDIO/PHY/RTL8211F，移除 Bluetooth 子节点。G2 继承 R1 DTB，仅将 RK809 节点保持 disabled。RAM-only 的含义是 Linux root 为 initramfs、`/init` 不挂载或写入持久化文件系统，不是关闭 MMC/USB 驱动或相关板级节点。当前默认分支 B1 fragment、DTB 生成脚本和 B1 workflow 后续发生了与冻结 artifact 不一致的改动；在重新审计并恢复一致性前，不得用当前源码重新生成/覆盖冻结 B1 artifact。

## 2026-11-29 Patch A/B 设计状态同步

本日新增静态审计报告：[Patch A/B 错误路径交叉审计](./PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md)。交叉审计将资源获取顺序、失败清理、GRF 事务提交边界、suspend/resume 幂等性及 PM 引用所有权统一到一套状态模型：GRF prepare 成功后保持 pending，只有完整 powerup 成功才 commit；后续失败回滚本轮快照；清理失败保留仍持有资源的状态并继续清理其他独立资源；STMMAC core 与 Rockchip glue 的 PM 引用不得交叉释放。

**阶段结论：** Patch A1/A2/A3 与 Patch B 的设计规格已形成；仍需在正式编码前逐行复核 regulator_disable、runtime-PM put/enable 错误语义及锁/并发边界。SWITCH_REG1/vcc_3v3 共享供电仍是首次 GMAC probe 硬阻断。未修改源码、未构建、未访问设备、未写 TF/eMMC，GMAC/MDIO/PHY 保持禁用。


### 2026-11-29 API 计数语义复核修订

对固定 6.18.63 源码继续核对后，修正 Patch A 的两条清理规则：

- `pm_runtime_put_sync()` 即使返回负值，usage counter 也已递减；调用后清除本次 ownership，不得再次 put。负值只记录 idle/runtime-suspend 错误。
- `regulator_disable()` 负返回不总能证明 consumer 引用仍在：若 regulator 本体关闭失败，consumer count 尚未递减；若失败发生在后续上游 supply disable，则 consumer count 可能已经递减。不得仅凭错误返回盲目二次 disable。Panther vcc_3v3 的 SWITCH_REG1→always-on vcc3v3_sys 供电关系需按固定拓扑处理，未知状态进入 fault/stop。

详细分支与证据见 [Patch A/B 错误路径交叉审计报告](./PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md) 第 10 节。该修订仍是静态源码结论；没有错误注入或硬件验证。


### 2026-11-29 STMMAC suspend/resume 锁边界补充

进一步核对 STMMAC core 后确认：其 `priv->lock` 在调用 Rockchip glue suspend callback 前已释放；resume 则先调用 glue resume，之后才恢复 pinctrl/PHY/MAC/DMA。因此 Patch A 不能依赖 STMMAC 的 netdev mutex 保护 glue 资源状态，需在 `rk_priv_data` 中设计独立状态转换 mutex。suspend callback 失败时，STMMAC 本层没有直接恢复此前已停止的 DMA/MAC/pinctrl 状态；该场景的完整 PM core 回滚语义仍待专项只读核对。详见 Patch A/B 错误路径交叉审计报告第 11 节。


### 2026-11-29 PM abort 与 RK809 sleep-state 新结论

固定 6.18.63 的 device PM core 确认：设备 system-suspend callback 返回错误时，该设备不会被标记为 is_suspended，后续 PM core resume 会跳过它；只会回滚此前已成功挂起的其他设备。STMMAC 在调用 Rockchip glue suspend 前已 detach netdev、停止 DMA、关闭 MAC/切换 pinctrl sleep（非 WoL），而 glue callback 错误直接向上返回且 STMMAC 本层没有恢复这些状态。因此 Patch A 不能“部分 powerdown 后返回错误并等待 PM core 自动恢复”，必须由驱动显式回滚，或设计为安全的非失败 suspend 路径。

另确认 Panther RK809 SWITCH_REG1 的 `regulator-off-in-suspend` 由 RK817 switch ops 的 `set_suspend_disable` 实现，写 PMIC sleep-enable bit；这与 regulator consumer enable_count/use_count 无关。eMMC SDHCI 与 GMAC 均引用 vcc_3v3 provider，但具体时刻 eMMC 是否持有 enable reference、物理负载走线仍未知。不得将 PMIC sleep policy 当作 consumer disable 或硬件供电实测。

详见专项报告第 12 节。SWITCH_REG1 共享供电阻断不变。


### 2026-11-29 regulator class PM callback 排序边界

进一步确认 regulator class 使用普通 `.suspend/.resume` PM callback；RK809 SWITCH_REG1 sleep-disable policy 在 regulator class suspend callback 中配置，RK817 SWITCH ops 没有独立 resume callback。该配置属于 PMIC sleep-state 策略，实际 rail 切断/恢复时点由 PMIC/system 电源时序决定。当前尚未证明 regulator class provider 与 GMAC/eMMC consumer 的 DPM callback 先后顺序，不能仅凭 supply phandle 推断。详见专项报告第 13 节。


### 2026-11-29 regulator consumer device-link flag 核验

Regulator core 的 `_regulator_get_common()` 为 consumer→regulator provider 建立的 device link 仅带 `DL_FLAG_STATELESS`，没有 `DL_FLAG_PM_RUNTIME`。因此不能将 regulator supply handle/device link 当作 consumer 在 system suspend 中必定先于 regulator class provider suspend 的证据；具体 DPM 排序仍 UNKNOWN。详见专项报告第 14 节。


### 2026-11-29 Panther vcc_3v3 disable 与 WoL 路径细化

进一步按固定 6.18.63 的 regulator core、RK809 regulator ops、Panther DTS 和 dwmac-rk.c 收敛：当前 DTS 下 vcc_3v3 没有 always-on、load、coupling 或 regulator-system-load 配置；其上游 vcc3v3_sys 为 always-on fixed regulator。regulator_disable 的主要 provider-disable 失败发生在 consumer enable_count/use_count 递减前；在当前静态拓扑假设下，负返回可暂按“consumer 引用仍持有”处理，但这只是有条件的静态推导，不是 runtime 计数实测，且需防范动态 load/notifier 或未来 DTS 改动。

WoL 路径保持 PHY supply、clocks、Glue PM reference；非 WoL 路径才 powerdown。当前 dwmac-rk.c 的 powerdown 为 void、忽略 PM put/clock-disable 结果，resume 也忽略 powerup 错误。Patch A 必须显式区分 WoL-retained 与 non-WoL-off 状态；非 WoL 部分失败不能假设 PM core 自动恢复，必须设计本地恢复事务或经过证明的安全完成策略。

详见专项报告第 15 节。未进行运行时 regulator 注入或硬件验证。


### 2026-11-29 STMMAC runtime-PM / Rockchip clocks 交错时序

固定 6.18.63 的 stmmac_platform.c、dwmac-rk.c 与 runtime.c 后，补全非 WoL system suspend/resume 调用链：Rockchip glue 的 pm_runtime_put_sync() 在 usage count 归零时触发 STMMAC runtime suspend，关闭 plat_dat->stmmac_clk/pclk；随后 glue 关闭 PHY supply 与 RK bulk clocks。noirq force_suspend 对已 runtime-suspended 设备不重复 suspend；noirq force_resume 对已 suspended 且无需 force-resume 的设备不主动 runtime-resume。普通 resume 先由 Glue 重新打开 RK clocks/PHY supply，再通过 pm_runtime_get_sync() 触发 STMMAC runtime resume 恢复 platform bus clocks，最后 STMMAC 恢复 MAC/DMA。

两组 clocks ownership 不可混为一谈。runtime resume 失败时 pm_runtime_get_sync() 仍增加 usage count，需 put_noidle 配平，并 unwind 已取得的 PHY supply/RK clocks。若 suspend 中 regulator disable 失败，虽然 consumer ref 按 Panther 静态拓扑仍持有，但 PM ref 与 platform bus clocks 可能已释放；完整恢复必须跨 STMMAC core 与 Rockchip glue 两层，当前仍为 Patch A suspend 实现阻断项。详见专项报告第 16 节。


### 2026-11-29 STMMAC core-side suspend rollback 候选设计

固定 6.18.63 的 stmmac_main.c 证实 platform suspend callback 在 STMMAC 已 detach netdev、停止 queues/DMA、处理 EEE/SerDes、关闭 MAC/切换 pinctrl（非 WoL）、挂起 phylink 并停止 MMSV verification timer 后才调用。当前 callback 错误直接返回，没有 core-side rollback。候选设计是抽取共享 core-resume body：platform suspend 失败时先调用 platform resume/recover，再复用同一 core-resume body；interface-down 只恢复 Glue，WoL 必须保留 PHY/Glue resources 并清 PMT；rollback 失败则保持 detached/fault，不能伪装成功。现有 resume 不是逐位恢复：会重置 queues/descriptors、重做 hw setup，且 timer/EEE/MMSV 是否重新启动需额外验证。详见专项报告第 17 节。该设计尚未实现或验证。


### 2026-11-29 Timer/phylink 恢复闭环审计

第 18 节新增结论：TX queue hrtimer 在 resume 的 stmmac_init_coalesce() 中重新 hrtimer_setup；EEE software timer 使用 timer_delete_sync，可重新 arm，但依赖 EEE negotiation/TX cleanup，不能无条件重启；FPE MMSV 的 ethtool_mmsv_stop() 使用 timer_shutdown_sync，而 link-up/set_mm 后续仍尝试 mod_timer，timer core 明确 shutdown 后 mod_timer 被忽略，形成固定源码生命周期冲突，需区分可恢复 pause 与最终 shutdown。phylink suspend/prepare_resume/resume 均要求 RTNL，WoL 与 non-WoL 分支不同。Panther 是否启用 FPE/MMSV 分支尚未实机确认。Patch A/B 总规格暂不冻结。


### 2026-11-29 MMSV timer 结论纠正

复核 net/ethtool/mm.c 后撤回“FPE MMSV timer shutdown 后不可恢复”的判断：ethtool_mmsv_verify_timer_arm() 每次 arm 前先 timer_setup() 再 mod_timer()；link-up 与 set_mm 在 stop 后通过 apply 调用该 helper，具备显式重新初始化路径。因此此前将其列为固定源码生命周期缺陷不成立。仍需审计 stop/state-update/rearm 在不同调用上下文中的并发序列化，不能仅凭 MMSV spinlock 认定整个事务原子。详见专项报告第 18.3 节修订。

### 2026-11-29 MMSV 跨入口串行化与 Panther FPE 适用性

固定 6.18.63 的 ethtool netlink/ioctl 与 phylink 调用链显示：ethtool set_mm 由 RTNL + netdev ops lock 保护；phylink resolve worker 使用 phydev_mutex/state_mutex，不由上述 RTNL 自动串行化。MMSV spinlock 只保护状态字段/事件，不覆盖 stop -> update -> timer_setup -> rearm 全事务。候选方案是在 task-context transition mutex 下串行化 set_mm、link-state handler、stop/shutdown 与 arm；timer callback/IRQ event 不得获取该 mutex，且需审计锁顺序与所有调用上下文。

Panther DTS 没有 FPE enable 属性。STMMAC FPE 实际支持取决于 DMA feature fpesel、匹配 MAC entry 的 fpe_reg 和 MAC ops 的 map-preemption callback 三者。GMAC 目前必须保持 disabled，故 Panther 实际 capability 未验证；不能为此提前 probe。首次授权 probe 后应只读记录 capability。MMSV timer 已确认可通过 timer_setup 重新初始化，先前“永久不可恢复”的判断已撤回。详见专项审计报告第 18.3、19 节。
### 2026-11-29 MMSV 并发交错与锁方案

固定源码静态推演发现：phylink resolve worker 持有 phylink mutex 调用 STMMAC link callback；ethtool set_mm 走 RTNL + netdev ops lock；MMSV transition API 在各自调用 timer_shutdown_sync 后才单独取得 spinlock 更新状态/arm timer。两种入口没有共同外层锁，因此可构造 link-down shutdown、set_mm 重新 setup+arm、link-down 随后更新状态但不再次 shutdown 的交错。timer callback 的状态判断可能限制后果，但不替代正确的 transition ordering。

phylink_stop() 的 run_resolve_and_disable 在首次 disable 时 flush_work，故 ndo_stop/non-WoL suspend 的 resolve worker 会先排空，再调用 MMSV stop；WoL 则使用专门 disable bit 保留链路。该边界不解决运行态 ethtool set_mm 与 phylink callback 的交错。

建议 state_lock transition mutex 覆盖 link_state_handle、set_mm、stop 的完整 stop -> update -> optional timer_setup/rearm；timer callback/IRQ event handler 只取 spinlock，不得取 mutex；不得持有 spinlock 调用 timer_shutdown_sync；锁序限定为外层 phylink/RTNL/netdev_ops -> transition mutex -> MMSV spinlock。该方案仍需完整 lockdep/调用者审计，尚未实机复现。详见专项报告第 20 节。
### 2026-11-29 MMSV transition 锁依赖审计收敛

固定源码确认 timer callback 与 IRQ event handler 只获取 MMSV spinlock，不反向获取 task-context transition mutex；STMMAC MMSV ops 的 MMIO/irq_ctrl_lock 嵌套方向未发现反向进入 MMSV 锁的路径。phylink resolve 持有 phylink mutex 后进入 MMSV callback；ethtool set 持有 RTNL/netdev_ops lock 后进入 MMSV transition。候选锁序只允许外层锁 -> transition mutex -> MMSV spinlock，transition mutex 内禁止反向获取外层锁。phylink_stop 的 flush_work 必须在获取 transition mutex 前完成。suspend detach 后 ethnl_ops_begin 检查 netif_device_present 并拒绝 set_mm。实现必须提供内部 __stop_locked() 与公开加锁 stop()，避免 set_mm/link_state handler 持 mutex 后递归调用公开 stop 导致自锁。仍待 legacy ioctl detach 检查、全调用者和 lockdep/KCSAN 验证。详见专项报告第 21 节。
### 2026-11-29 Patch A/B 初始化失败矩阵完成

专项报告第 22 节按固定 6.18.63 源码整理了 rk_gmac_powerup、STMMAC probe、PM runtime、remove、suspend/resume 的失败路径矩阵。重点明确四类 PM 引用必须独立配平：Rockchip glue ref、STMMAC probe ref、netdev open ref、remove 临时 ref。pm_runtime_get_sync 即使返回错误仍增加 usage_count，失败时必须 put_noidle；不得机械替换为 resume_and_get，因为 glue init 早于 STMMAC runtime-PM enable。

矩阵新增/重申的源码缺陷：rk_gmac_check_ops 未知 interface 分支最终仍返回 0；rk_gmac_resume 忽略 powerup 错误；rk_gmac_powerdown 无条件 put/disable；RK3568 RGMII callback 为 void 且忽略 regmap_write 返回值；STMMAC core PM get 后失败标签未释放自身 ref。A1/A2/A3 与 B 的唯一所有权和逆序 unwind 规则已明确。SWITCH_REG1 共享供电仍为首次 GMAC probe 硬阻断。详见专项报告第 22 节。