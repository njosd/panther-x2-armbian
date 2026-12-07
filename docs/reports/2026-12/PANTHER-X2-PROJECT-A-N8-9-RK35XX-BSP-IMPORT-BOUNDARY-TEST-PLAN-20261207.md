# Panther X2 Project A：N8-9 RK35xx BSP 首次导入前后版本实机对照计划

- 建立日期：2026-12-07
- 阶段：N8-9
- 状态：**PLANNED / VERSION PAIR IDENTIFIED; BUILD INPUT FREEZE PENDING**
- 前置：N8-8 补充审查（黄金版本继承状态与 general-kernel / RK35xx-BSP 分界）
- 目标设备：Panther X2 / RK3566
- 目标交付：两个独立、可校验、Etcher 可烧录的 TF 测试镜像；随后在 Panther X2 上进行受控对照。

## 1. 任务动机

已知 6.1.116（由 6.1.65 多次升级得到）网络正常，而 6.1.174-rk35xx 网络故障。两者跨越 Ophub general kernel 与 RK35xx BSP 产品线。为避免仅凭源码静态差异推断根因，新增一个边界对照：寻找 2025 年 RK35xx BSP 首次导入事件，并选择该事件前、后相邻的两个不同版本进行实机测试。

本阶段不是重跑 N8-7，也不是继续扩大探针。首先验证两个内核版本在相同 Panther X2 板级环境下的基础网络行为，并保存完整启动日志和网络结果，供与 6.1.65 / 6.1.116 黄金证据及 6.1.174 / 6.12.81 故障证据逐项比较。

## 2. 版本选择门（当前唯一阻塞项）

**不得猜测版本号。** 必须先在用户所指的上游源码仓库中找到：
1. 2025 年 RK35xx BSP 首次导入的准确 commit、日期和父提交；
2. 该导入提交所对应的首个可构建/可发布版本；
3. 导入前最近一个可构建/可发布的不同版本；
4. 两版本是否确属同一 BSP 分支/构建体系，是否有可复用的 Panther X2 DTS、配置和打包方式。

只有上游 Git 历史能证明导入边界时，才能锁定版本。若“首次导入”实际指 Armbian/Ophub 对 RK35xx BSP 的首次集成，而非 Rockchip BSP 源码自身的首次导入，必须按该集成仓库/提交重新定义边界，不能混用两种含义。

版本锁定记录至少包括：
- 上游仓库 URL、branch/tag、完整 commit SHA、commit date；
- 导入前版本与导入后版本的 kernel release；
- 两者配置来源、补丁栈、Panther X2 DTS 来源；
- 两个版本各自的源码与二进制来源可信度；
- 可构建性与镜像来源。

## 3. 构建/交付原则

版本确认后，分别生成两个 Etcher 可烧录包，禁止把两个内核叠加到一个镜像中。每个包必须独立包含并记录：
- 完整 raw image 或 gzip 压缩 raw image；
- Panther X2 专用 DTB；
- 对应内核 Image、模块与配置；
- 启动脚本/U-Boot 组合及其来源；
- manifest、完整 SHA-256 校验和；
- source commit、build run、artifact ID、workflow revision；
- 明确的镜像容量、分区表、启动分区与默认启动参数。

优先复用仓库已验证的 SU08G TF 测试介质布局和现有打包/验证逻辑；但不得未经检查就复用 6.18.63 专用 kernel、DTB、U-Boot 或 initramfs。不得写入 eMMC，不修改 Panther X2 常驻系统。

两次构建应尽量使用同一工具链、同一 rootfs/initramfs、同一 U-Boot/SPL、同一测试脚本和相同启动参数；若两个 BSP 版本无法共用其中任一组件，必须记录差异并说明比较局限。Panther X2 DTB 采用各版本实际兼容的、来源可追溯的板级 DTB；如要固定 DTB 做单变量比较，必须先证明两版本的 DTB binding/clock/reset/regulator ABI 兼容，不能盲目跨版本复用 DTB。

**构建策略：** 版本和输入冻结后，每个版本只构建一次；失败时从失败步骤恢复或复用既有成功 artifact，不做无意义全量重建。最终交付必须是 Etcher 可烧录包，而不是只交付 Image 或源码 patch。

## 4. 实机测试设计

在用户确认测试 TF 卡和启动方式后，逐个镜像测试，不同时启动或并行改变变量。每个版本记录：
1. SPL/U-Boot 版本、启动来源与加载的 Panther X2 DTB；
2. Linux kernel release、命令行、启动完整 UART 日志；
3. eth0 是否出现、MAC/PHY driver binding、PHY ID、carrier、speed/duplex；
4. DHCPv4 是否成功、默认路由、网关可达性、外网 IPv4、DNS；
5. 最小双向 TCP/UDP 测试（仅在链路和基础 IP 正常后执行）；
6. dmesg 中 GMAC/STMMAC/MDIO/PHY/clock/reset 相关 warning/error；
7. 设备端与 hEX/iMac 对端的同步记录。

先做只读启动和基础网络观测；除非测试计划明确需要且用户另行确认，不写 PHY/MDIO/GRF/CRU/PMUCRU/PMIC 寄存器，不切换 EEE，不更改系统网络配置。测试期间不访问或写入 eMMC。

## 5. 对照变量与停止条件

- 两版本使用同一台 Panther X2、同一网线、同一交换机端口、同一供电方式、同一 TF 卡（若容量和镜像布局允许），测试顺序与重启条件记录清楚。
- 保留每个版本原始启动日志；上传仓库前脱敏 MAC、序列号、内核地址、路径和其他设备标识。
- 若某版本无法启动，先记录启动边界，不进入网络探针。
- 若 eth0 不出现或 PHY 未绑定，不运行 TX 探针。
- 若两版本结果相同，不能据此宣称首次 BSP 导入无影响；还需结合提交差异、配置和实际运行组件。
- 若结果不同，先定位两版本唯一可确认的代码/配置差异，不立即扩大探针或写寄存器。

## 6. 当前状态与授权边界

- 已授权：定位版本边界、整理构建方案、制作两份 Etcher 可烧录包以供实机测试。
- 尚未执行：版本锁定、内核构建、镜像打包、物理 TF 写入、Panther X2 实机启动。
- 不会触碰 eMMC，不会修改现有常驻系统，不会重复 N8-7/N8-5 已完成的实验。
- **用户已明确版本边界定义：** 以仓库 Git 历史中 RK35xx BSP 内核首次导入的历史提交为分界，测试导入前一个可构建的旧版本，以及导入提交后的新版本。不再把“首次导入”的含义作为待确认项。若导入提交的直接父提交并非完整可构建内核树，则选择同一上游项目/分支中导入前最近的可构建版本，并记录与导入提交之间的提交距离及差异，不能把空仓库/不完整父树当作测试版本。


## 7. 2026-12-07 静态输入审计更新

专项报告：[N8-9 DTS、配置与构建输入静态审计](PANTHER-X2-PROJECT-A-N8-9-DTS-CONFIG-BUILD-INPUT-AUDIT-20261207.md)。

### 7.1 候选源码已识别

- A：6.1.134，`unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d`，2025-04-11 03:49:10Z。
- B：6.1.99，`unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8`，2025-04-11 16:24:46Z，首次完整 BSP 源码导入 root commit。

该版本对已从 Git 历史中识别的首次 BSP 导入边界有效。A/B 不是连续版本号，属于通用内核与 BSP 两条源码线的对照。

### 7.2 配置输入已找到

两份配置均固定在 `ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`（2025-04-01）：
- A general `config-6.1`：6.1.132，blob `bfa1f06a8bfc2f680df59366b348ccdb43fcf356`。
- B rk35xx `config-6.1`：6.1.99，blob `eb7a286fb28d786feb3bc051450f2800dec13856`。

两者均启用 STMMAC、Rockchip DWMAC、PHYLINK、PHYLIB、RTL8211F PHY 驱动；不允许 B 直接退回未显式启用 REALTEK_PHY 的 `rockchip_linux_defconfig`。

### 7.3 DTS 适配结论（12-07 后续证据更新）

A 自带 Panther DTS 和 DTB Makefile 项。B 缺少 Panther DTS/Makefile 项；SoC/pinctrl 依赖的静态 phandle 检查中，83 个引用有 82 个可解析，唯一未解析标签是 `usb_host0_xhci`。B 的 GMAC1、MDIO、RGMII pinctrl 等标签均存在。Panther DTS→rk3566.dtsi→rk356x.dtsi→rk3568-pinctrl.dtsi/rockchip-pinconf.dtsi 的 include 闭包以及 11 个 dt-bindings headers 均已静态确认存在，尚未运行 dtc。

A 的 `usb_host0_xhci` 与 B 的 `usbdrd_dwc3` 同位于 `0xfcc00000`。B 的 `rk3566.dtsi` 将 `usbdrd_dwc3` 连接到 `u2phy0_otg`、`usb2phy0`，并限制 `maximum-speed="high-speed"`。因此 B 的最小等价适配方向为同时启用 `usbdrd30` 父节点与 `usbdrd_dwc3` 子节点，设置 `dr_mode="host"`；不启用 OTG1 `usbhost_dwc3`。同型号第三方 BSP 构建实录称 Panther X2 无 USB3.0 外露接口、唯一 USB 为 USB2.0，但其删除 xHCI override 的做法不能直接证明应禁用 USB Host；本项目保留 USB2 host 意图，以 RK3566 BSP high-speed 节点作为候选等价实现。尚未运行 dtc 或实机 USB 枚举。

另发现 USB2 EHCI/OHCI provider 风险：Panther DTS 启用 `usb_host0_ehci`、`usb_host0_ohci`、`usb2phy0`/`u2phy0_*`；但 A/B 基础 SoC DTSI 中 host0 EHCI/OHCI 的 `phys` 与 clocks 指向 `usb2phy1`/`u2phy1_otg`。同一引用关系也存在于 6.1.65 黄金源码；该风险是跨版本共同历史状态，不应只修改 B 来污染网络 A/B 对照。原始 Panther DTS 2023-07-11 的 host-mode 修改明确启用了上述 host0 EHCI/OHCI 和 usb2phy0 节点，但未证明 EHCI/OHCI PHY 与 PCB 走线对应。尚未证明实机 probe 失败；DTB 合并后需记录 provider status/phys/clocks，EHCI/OHCI 运行可用性仍未验证。

两个样本仍需统一 Wi-Fi/BT 排除测试范围；GMAC1、eMMC、TF/SD、USB Host/PHY、UART2 console 保持目标状态。B DTS 需将原 `usb_host0_xhci` 映射到 `usbdrd30` + `usbdrd_dwc3` 并加入 DTB Makefile；EHCI/OHCI 的共享 provider 风险不在本轮单边修补。该最小 DTS 仍须 dtc 编译验证后才可冻结。

### 7.4 构建状态与停止条件

- 已完成：源码候选、配置模板、关键 DTS phandle 和构建脚本默认补丁行为的静态审计。
- 未完成：B 的 `usbdrd30`/`usbdrd_dwc3` 最小等价 DTS patch 与 DTB 编译、最终 toolchain/action/build script SHA 冻结、`make olddefconfig` 归一化结果、完整 Image/modules/DTB 构建。
- 仍不构建、不刷卡、不操作 Panther X2；输入冻结后每个版本只完整构建一次，失败从失败步骤恢复。
- 实机介质仍为 SU08G TF；不写 eMMC。
- 详见 [N8-9 DTS、配置与构建输入静态审计](PANTHER-X2-PROJECT-A-N8-9-DTS-CONFIG-BUILD-INPUT-AUDIT-20261207.md)。


### 7.5 A/B 网络驱动关键路径静态差异（12-07）

专项报告 §5 已增加 A/B 固定源码的函数级比较：
- A/B 的 `stmmac_xmit()`、`stmmac_flush_tx_descriptors()`、DWMAC4 core init/debug/IRQ/setup 函数相同；基础 descriptor submit、OWN handoff、wmb 与 tail-pointer 计算未发现函数体差异。
- B 的 `dwmac-rk.c` clock init/enable 与 A 不同：A 使用 bulk clock get/enable 并检查错误、等待 5ms；B 分项获取/enable，多个错误只记录或忽略，等待 100–200µs，并增加 CSU 操作。
- B 的 RK3568 RGMII GRF 写入顺序为先 enable 再写 delay value；A 为先写 value 再 enable。Panther plain RGMII 的最终 delay 语义对应相同值，但顺序不同。
- RTL8211F `rtl821x_probe()`、resume、aneg 核心路径相同；`rtl8211f_config_init()` 的差异仅为 A 的可选 LED data 配置，Panther DTS 不含该属性。
- B 的 `stmmac_tx_clean()` completion pending scheduling 有差异；`stmmac_init_phy()` 新增 integrated PHY power callback，Panther 外接 RTL8211F 不走该 integrated-PHY 路径。

这些是静态候选，不是根因结论。实机 A/B 若有差异，需结合启动日志和已冻结输入判断；不得仅凭代码差异直接宣称根因。该比较不改变版本选择，也不授权额外探针或写寄存器。


### 7.6 Etcher raw image / mixed boot chain 已审计（12-07）

读取并检查现有 G6-A SU08G artifact（run 46822082317 / artifact 15575948214）：
- raw image SHA-256：`a1ba94a822a104719c40009873c192ee1f8fa9227c61de224c98b2e51a31179e`；
- gzip SHA-256：`5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb`；
- TF LBA 16384 的 JP-TvBox `u-boot.itb` SHA-256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`，从 raw image 实际提取后与 artifact 独立文件逐字节相同；
- TF LBA64–16383 无 idbloader 数据；该镜像沿用既有混合链：eMMC LBA64 的现有 SPL → TF LBA16384 的 JP-TvBox U-Boot proper → TF 第一分区 kernel/initramfs/DTB。

N8-9 镜像必须沿用相同 SPL 前置条件与相同 U-Boot proper，不写 eMMC；manifest 明确写出该 Etcher image 依赖当前 eMMC SPL，不宣称任意设备独立启动。

可复用现有 G6-A raw image 的 8GB 容量、GPT/分区布局和工具数据分区作为包装参考；不得复用其 6.18.63 Image、G5-A2 DTB、旧 G6-A uInitrd 或 BL-01 自动启动脚本。已审阅 BusyBox 1.37.0 静态二进制及 applet 清单；其缺少 DHCP/ping/DNS applet，但 initramfs 会 chroot 进入 3E_DATA ARM64 工具环境，因此这些客户端应安装在 3E_DATA，而非 BusyBox。N8-9 复用该 BusyBox binary，重建一个调用 `enter-3e.sh --interactive` 的 uInitrd；该 initramfs 不自动拉起 eth0、不改 EEE、不配置 IP、不发包。3E_DATA Dockerfile 在 Debian snapshot 20261201T000000Z 下补入 isc-dhcp-client、iputils-ping、bind9-dnsutils。

现有 3E workflow 不是 N8-9 kernel build workflow，且 action tags/runner apt 依赖未完全不可变固定。N8-9 应建立专用 workflow，固定 actions SHA、container/toolchain、apt snapshot、kernel/config/patch/build manifest；A/B kernel、DTB、modules、initramfs 和 Etcher raw image 均单独标识并校验 SHA256。


### 7.7 交叉编译器候选已从配置元数据收敛（12-07）

A/B 两份 2025-04-01 配置模板的 `CONFIG_CC_VERSION_TEXT` 完全相同：
`aarch64-none-linux-gnu-gcc (Arm GNU Toolchain 14.2.Rel1 (Build arm-14.52)) 14.2.1 20241119`。

N8-9 首选 A/B 共用 Arm GNU Toolchain 14.2.Rel1；`ophub/kernel` GitHub Release tag `toolchain` 已提供匹配的 x86_64 host asset，size 152,227,388 bytes，GitHub API asset digest 为 `sha256:47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`，并与 Buildroot recipe 引用的 Arm 官方 sidecar SHA 一致。本轮未下载 tarball，构建前仍需独立计算 SHA256 和核验 compiler/binutils 版本。尚未冻结 container/host OS、dtc、make、binutils、bison/flex/openssl 等 host build dependencies。A/B 配置差异（B 的 MODVERSIONS、OHCI built-in vs A module）保留，kernel LOCALVERSION 分别标记，modules/install manifests 分开。


### 7.8 3E_DATA 工具箱与交互 initramfs（12-07 更新）

只读审阅分支 `project-a-3e-bl-2-n8-5-2` 的 `3e/Dockerfile`（blob `f1da14420b36720a5ca64c0304fcb8fcf4e4d128`）：基于 Debian Bookworm snapshot `20261201T000000Z`，已有 `iproute2`、`ethtool`、`tcpdump`、`trace-cmd`、`strace`、`iperf3`、`kmod`、`python3` 等；缺 DHCP client、ping、DNS 查询工具。N8-9 工具箱需补入 `isc-dhcp-client`、`iputils-ping`、`bind9-dnsutils`，固定 package inventory；工具箱只构建一次供 A/B 共用。

已审阅 G6-A BusyBox 1.37.0 静态 binary，其 applets 包含 ash/cat/dmesg/echo/ip/ls/mkdir/mount/printf/sh/sleep/tail/test/uname。initramfs 通过动态 loader + chroot 进入 3E_DATA ARM64 工具环境，因此 DHCP/ping/DNS 客户端放在 3E_DATA，不需要塞入 BusyBox applet 集。

G6-A 旧 uInitrd 的 `/init` 固定调用 `enter-3e.sh --baseline`，对应旧 BL-01 自动行为，不能直接复用。当前 3E 分支已有 BL-02 read-only baseline 和 `enter-3e.sh --interactive` 模式。N8-9 复用 BusyBox binary，重建一个调用 `enter-3e.sh --interactive` 的 uInitrd：识别 SU08G、挂载 3E_DATA、bind mount proc/sys/dev 后进入 shell；不自动拉起 eth0、不改 EEE、不配置 IP、不发包。之后用户按测试步骤手动运行 DHCP、ping、tcpdump、iperf3 等。

A/B 均有 `CONFIG_MODULES=y`，但 A 的 OHCI/平台 OHCI 为模块、B 为内建。保留配置差异；两套 `modules_install` 分别放入同一个 3E_DATA 的 `/lib/modules/<kernel-release>` 目录，由 kmod 按当前 `uname -r` 选择。最终检查 vermagic、depmod 索引和网络关键驱动 built-in 状态。

### 7.9 当前新增停止条件

- GCC 14.2.1 工具链尚未实际下载/执行版本核验。
- 3E_DATA 尚未补入 DHCP/ping/DNS 包；`--interactive` uInitrd 尚未构建。
- B DTS 需将 `usb_host0_xhci` 映射到 `usbdrd30`/`usbdrd_dwc3` 并加入 DTB Makefile；EHCI/OHCI provider 风险作为 A/B 共通未验证项保留，不单独修改 B。
- workflow/action SHA、host/container/build dependencies 仍需冻结。
- 已新增源代码准备脚本 `scripts/panther-x2-n8-9/prepare-bsp-dts.py`、交互 initramfs `initramfs/init`、N8-9 3E_DATA Dockerfile 与脚本、准备说明 README；DTS 脚本尚未运行，Dockerfile/uInitrd 尚未构建。
- `initramfs/init` 已通过 host POSIX `sh -n` 语法检查；ARM64 BusyBox binary 无法在 x86_64 host 原生执行，尚未做 QEMU/runtime 验证。
- 上述输入完成审阅前不触发 kernel build 或 Etcher packaging；输入冻结后每个内核只完整构建一次，失败从失败步骤恢复。


### 7.10 Actions SHA 与 workflow 结构候选（12-07）

已从 tag ref 解析出可 pin 的 Actions commit：
- checkout v6：`d23441a48e516b6c34aea4fa41551a30e30af803`
- cache v5：`caa296126883cff596d87d8935842f9db880ef25`
- download-artifact v6：`018cc2cf5baa6db3ef3c5f8a56943fffe632ef53`
- upload-artifact v6：`b7c566a772e6b6bfb58ed0dc250532a479d7789f`
- setup-qemu-action v3：`c7c53464625b32c7a7e944ae62b3e17d2b600130`
- setup-buildx-action v3：`8d2750c68a42422c14e847fe6c8ac0403b4cbd6f`

Ophub 官方 RK35xx workflow 使用动态 source branch HEAD、host dependency URL、`ophub/amlogic-s9xxx-armbian@main` 和 upload action `@main`，不能直接用作 N8-9 可复现 workflow。N8-9 应自建一个专用 workflow，直接 checkout A/B 完整 source SHA，取固定 config blob，显式 `make olddefconfig`，不调用动态 @main kernel build action。

建议单 workflow 内 A/B 顺序构建：A 完成即上传 immutable artifact；B 失败只重跑 B；共用 3E_DATA 工具箱与 N8-9 initramfs 各构建一次；A/B 各自 packaging。cache key 至少包含 source/config/toolchain/patch/workflow SHA。上述 action SHA 目前只完成解析，尚未创建或运行 workflow；container/host image、apt/build dependencies、dtc 等仍待固定。
