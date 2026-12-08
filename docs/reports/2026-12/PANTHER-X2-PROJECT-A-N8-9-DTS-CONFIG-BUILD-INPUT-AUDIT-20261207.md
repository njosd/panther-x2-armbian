# N8-9：6.1.134 / 6.1.99 DTS、配置与构建输入静态审计

- 日期：2026-12-07
- 阶段：N8-9 前置静态审计
- 状态：**STATIC AUDIT ADVANCED / TOOLCHAIN ASSET IDENTIFIED; DTS, INITRAMFS AND WORKFLOW FREEZE REMAIN**
- 目标：为 BSP 首次导入前后的 A/B 内核建立可复现构建输入；本报告不代表已构建或已实机验证。
- 操作范围：公开 GitHub 源码与仓库文档只读审计；未触发 Actions 构建，未修改设备、TF 或 eMMC。

## 1. 候选版本与固定源码

| 样本 | 内核 | 仓库 / commit | 时间 |
|---|---|---|---|
| A：BSP 导入前最近通用线快照 | 6.1.134 | `unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d` | 2025-04-11 03:49:10Z |
| B：BSP 首次导入快照 | 6.1.99 | `unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8` | 2025-04-11 16:24:46Z |

B 是完整源码树的 root commit（无父提交），不是不完整增量补丁。该 commit message 指向 Armbian `linux-rockchip` 的 `rk-6.1-rkr5` 分支及上游提交 `28320e8543bb19e21d3cfbf0421c700f17da5b58`。6.1.99 的 Makefile 版本字段已直接核对。

A/B 是同日不同源码产品线快照，不是连续版本号，也不构成单变量代码回归实验。

## 2. 配置模板：同一历史快照

两份配置均来自 `ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`（2025-04-01 13:34:39Z），早于两个源码快照。

| 样本 | 配置路径 | 配置标注内核 | Blob SHA |
|---|---|---:|---|
| A | `kernel-config/release/general/config-6.1` | 6.1.132 | `bfa1f06a8bfc2f680df59366b348ccdb43fcf356` |
| B | `kernel-config/release/rk35xx/config-6.1` | 6.1.99 | `eb7a286fb28d786feb3bc051450f2800dec13856` |

两份配置还都启用 initramfs 启动所需的 `CONFIG_BLK_DEV_INITRD=y`、`CONFIG_RD_GZIP=y`、`CONFIG_DEVTMPFS=y`、`CONFIG_DEVTMPFS_MOUNT=y`、`CONFIG_PROC_FS=y`、`CONFIG_SYSFS=y`、`CONFIG_TMPFS=y`、`CONFIG_EXT4_FS=y`、`CONFIG_MMC_BLOCK=y`。

两份配置均启用：
- `CONFIG_STMMAC_ETH=y`
- `CONFIG_STMMAC_PLATFORM=y`
- `CONFIG_DWMAC_ROCKCHIP=y`
- `CONFIG_PHYLINK=y`
- `CONFIG_PHYLIB=y`
- `CONFIG_REALTEK_PHY=y`
- `CONFIG_MODULES=y`
- Rockchip MMC/TF 支持；USB 等非网络外设配置不作为本次比较条件。

A 配置模板标注 6.1.132，比 A 源码 6.1.134 早两个 patchlevel；B 配置与 B 源码 6.1.99 对应。USB 等无关外设的 built-in/module 差异不纳入验收，不为此调整配置。

两份配置的 `CONFIG_CC_VERSION_TEXT` 完全一致，均记录：
`aarch64-none-linux-gnu-gcc (Arm GNU Toolchain 14.2.Rel1 (Build arm-14.52)) 14.2.1 20241119`。
因此首选 A/B 共用 Arm GNU Toolchain 14.2.Rel1，而不是分别使用 runner 的系统 GCC。

官方 x86_64 host / AArch64 Linux target tarball：
- URL：`https://developer.arm.com/-/media/Files/downloads/gnu/14.2.rel1/binrel/arm-gnu-toolchain-14.2.rel1-x86_64-aarch64-none-linux-gnu.tar.xz`
- GitHub Release：`ophub/kernel` tag `toolchain`；asset size `152,227,388` bytes；GitHub API asset digest `sha256:47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`。
- 该 digest 同时与 Buildroot 2026-03 工具链更新提交所引用的 Arm 官方 `.sha256asc` checksum 一致（https://lists.buildroot.org/pipermail/buildroot/2026-March/798558.html）。
- 本轮已核对 Release API 的 asset metadata，但未下载 tarball；正式构建仍须下载后独立计算 SHA-256，并运行 `aarch64-none-linux-gnu-gcc --version`、`ld --version` 核验。

其他配置差异需原样保留并写入 manifest：
- B 启用 `CONFIG_MODVERSIONS=y`，A 未启用；
- A/B 的 USB 模块配置差异属于非目标外设，不纳入本轮验收；
- 两份配置均 `CONFIG_LOCALVERSION=""`，构建时应显式指定不同的 `LOCALVERSION`（例如 `-n8-9-a` / `-n8-9-b`），避免 modules install 路径/版本标识混淆；
- A/B 的 kernel release、最终 `.config` SHA、Image/DTB SHA 和构建 manifest 必须分别记录。

**重要陷阱：** B 源码自带的 `rockchip_linux_defconfig` 未显式启用 `CONFIG_REALTEK_PHY`，不能直接作为最终测试配置。B 应使用上述 RK35xx 配置模板。A/B 均须在各自源码树运行 `make olddefconfig`，保存归一化后的最终 `.config` 并重新核验关键选项；模板原文不等于最终配置。

## 3. Panther X2 DTS 兼容性

### 3.1 A：通用 6.1.134

- Panther DTS：`arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`
- DTS blob：`5d0ce802558c20ee5d142197a4cb24313bd8277d`
- Rockchip DTS Makefile 已包含 `rk3566-panther-x2.dtb`。

### 3.2 B：BSP 6.1.99

B 的首次导入快照没有 Panther X2 板级 DTS，也没有对应 Makefile DTB 项。SoC/pinctrl 依赖文件存在：
- `rk356x.dtsi`
- `rk3566.dtsi`
- `rk3568-pinctrl.dtsi`
- `rockchip-pinconf.dtsi`

继续检查 include 闭包：
- Panther DTS 直接 include `rk3566.dtsi`；
- `rk3566.dtsi` include `rk356x.dtsi`；
- `rk356x.dtsi` include `rk3568-dram-default-timing.dtsi` 与 `rk3568-pinctrl.dtsi`；
- `rk3568-pinctrl.dtsi` include `rockchip-pinconf.dtsi`；
- Panther DTS 与 SoC DTSI 引用的 11 个 dt-bindings headers 均在 B 源码树中存在。
本轮未发现上述 include 路径缺文件。此项仍是静态文件存在性检查，未运行 dtc。

将 A 的 Panther DTS 与 B 上述定义进行 phandle 标签静态核对，83 个不同的 `&label` 引用中，82 个可解析；唯一未解析标签是非目标 USB `usb_host0_xhci`。GMAC1、MDIO1、RGMII/MDIO pinctrl、PHY reset GPIO、电源、MMC/TF 和 UART 标签均存在。此结论只表示标签解析层面，不代表时钟、复位、电源时序或运行行为已经验证。

### 3.3 非目标外设处理：不做 USB 适配

N8-9 只比较板载有线 GMAC/RTL8211F 网络路径，并要求内核从 SU08G TF 启动、读取 3E_DATA。USB Host、DWC3、EHCI/OHCI、USB2 PHY 的功能与 provider/clock 风险全部排除在本轮范围之外，不进行节点映射、不修复、不验收，也不作为构建阻塞项。

B 的 Panther DTS 适配只删除通用 DTS 中唯一无法在 BSP 源码解析的 `&usb_host0_xhci` 板级 override，使板级 DTS 可编译；不尝试将其映射到 BSP `usbdrd30`/`usbdrd_dwc3`。其余非网络外设保持源 DTS 状态，不投入分析时间。该删除不表示 USB 功能已验证或被产品设计正式禁用。

### 3.5 GMAC 与其余板级范围

B 的 SoC 树中存在 Panther DTS 所需的 GMAC1、MDIO1 和相关 RGMII/MDIO pinctrl 标签。静态核对未发现这些标签缺失。此处尚未验证 B 的 GMAC 时钟、reset、GRF、PHY supply 与运行时 binding；不得将 phandle 可解析表述为网络兼容性已验证。

两样本共同测试范围收敛为：板载 GMAC1/RGMII/RTL8211F、SU08G TF/MMC、UART2 console。eMMC 仅沿用现有 SPL 启动前置条件，不写入；USB、Wi-Fi、蓝牙及其他非网络外设不适配、不验收。

## 4. 构建流程与 patch stack

静态审查 Ophub 编译脚本确认，实际输入不只是 kernel Git commit，还包括：
- Ophub 编译脚本及固定 commit；
- config 仓库 commit/blob；
- 自动 patch 目录及 patch 顺序；
- toolchain/container/action 版本；
- DTS patch 与 DTB Makefile 改动；
- Image/DTB 打包、U-Boot/SPL、rootfs/initramfs 和 bootargs。

官方构建 workflow 使用动态依赖（例如 source branch HEAD、配置仓库 main、Actions main），不可直接照搬为可追溯 N8-9 构建。官方脚本默认 `auto_patch=false`；目标构建仍需固定脚本版本、patch 输入及配置，不能只凭默认值推断全部输入。

N8-9 自有 workflow 必须固定两个源码 SHA、配置 blob/仓库 commit、GCC/toolchain 精确版本、脚本/Actions SHA、DTS patch、U-Boot/SPL、rootfs/initramfs、打包脚本和 bootargs。当前尚未完成全部输入 manifest。

## 5. A/B 网络驱动关键路径静态对照

对 A/B 固定源码中 RK GMAC glue、STMMAC core、DWMAC4 core 和 Realtek PHY 驱动做函数级比较。以下只描述源码差异，不代表实机执行路径已被观测。

### 5.1 文件级来源

| 文件 | A general blob | B BSP blob | 完全相同 |
|---|---|---|---|
| `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c` | `514f1ac0dea2d49cd4f581a48db2b02160187d0a` | `a0d227a6fec2cc49f5d31bcc3d37d478efde0f59` | 否，B 明显扩展 |
| `stmmac_main.c` | `f3cffb050cd1568853fc3ed31dc7dae34e032bbd` | `0671017f170691ceefb30a4e641d3175fcabc58f` | 否 |
| `dwmac4_core.c` | `c75868f3ceae1073ed5f0afcff7dcd1dafa27f1f` | `c3efee65c100c7aa3c6867a69e4012edf1a58ce2` | 文件不同，但核心函数下述相同 |
| `dwmac4_dma.c` | `d99fa028c6468ef988482c80dc5a941283e530f9` | 同一 SHA | **是** |
| `drivers/net/phy/realtek.c` | `3d29f78108e746b7a2f99772dabb8374fd78f278` | `6582d331e72db3af44ed336bf8bd9083f2543f4d` | 否 |

### 5.2 RK3568 GMAC glue：存在真实的时钟路径差异

对 Panther 使用的 `rk3568_set_to_rgmii()`、`rk3568_set_gmac_speed()`、`rk_gmac_clk_init()`、`gmac_clk_enable()`、`rk_gmac_powerup()` 和 `rk_gmac_probe()` 进行逐函数核对：

1. **时钟获取策略不同。**
   - A 用 `devm_clk_bulk_get_optional()` 获取 SoC clock list，并检查错误；另外单独获取 `stmmaceth`，缺失时返回错误。
   - B 分别调用 `devm_clk_get()`，多数失败只打印错误而不使 probe 失败；其后 enable 阶段跳过 `IS_ERR()` 的 clock，但没有检查 `clk_prepare_enable()` 返回值。
2. **时钟启用/稳定等待不同。**
   - A 用 `clk_bulk_prepare_enable()`，检查返回值；PHY clock enable 也检查错误；随后等待 `mdelay(5)`。
   - B 分项 enable 多路 MAC/PHY/XPCS clocks，未检查各次 enable 的返回值；执行 Rockchip CSU disable，并只等待 `usleep_range(100, 200)`。
   - 这不是单纯代码风格差异：错误传播与 enable 后等待窗口均发生改变，是 B 样本应重点观察的初始化差异。
3. **RGMII GRF 写入顺序不同。**
   - A 先向 GMAC CON0 写 TX/RX delay value，再向 CON1 写 RGMII interface select 与 delay enable。
   - B 先向 CON1 写 interface select/delay enable，再向 CON0 写 delay value；B 通过 `DELAY_ENABLE/DELAY_VALUE` 宏处理 -1 sentinel。
   - Panther DTS 使用 `phy-mode = "rgmii"` 且提供非负 `tx_delay=0x30`、`rx_delay=0x10`，因此两套宏在最终 enable/value 语义上对应同一组 delay，但写入顺序不同。是否会产生可观察的启动瞬态，静态代码不能证明。
4. `rk_gmac_powerup()` 在 B 中增加 ops null checks，并调整 RGMII-ID 类接口的 -1 sentinel 语义；Panther 使用 plain RGMII，不走 ID 模式。B 的 probe 还设置 `sph_disable`、集成 PHY power callback、CSU init 和 loopback sysfs；其中集成 PHY power callback不应直接套用到 Panther 外接 RTL8211F。

**静态判断：** 首次 BSP 导入时已存在的高价值差异是 clock get/enable 错误处理、5ms 对 100–200µs 的等待差异，以及 GRF RGMII delay 写入顺序。它们是候选解释，不是已证实根因。

### 5.3 STMMAC TX 数据路径：提交与 tail-pointer 代码相同

函数级比较结果：
- `stmmac_xmit()`：A/B 函数体完全相同。
- `stmmac_flush_tx_descriptors()`：A/B 函数体完全相同；均执行 `wmb()`，按 descriptor size 计算 `dma_tx_phy + cur_tx * desc_size`，再调用 `stmmac_set_tx_tail_ptr()`。
- `stmmac_mac_link_up()`、`stmmac_open()`：A/B 完全相同。
- `dwmac4_core_init()`、`dwmac4_debug()`、`dwmac4_irq_status()`、`dwmac4_setup()`：A/B 完全相同；`dwmac4_dma.c` 文件 SHA 也相同。
- `stmmac_tx_clean()`：B 删除了 A 的 `pending_packets` 参数和 pending 标志设置，改为在仍有待清 descriptor 时调用 `stmmac_tx_timer_arm()`。这是 completion/reclaim 后续调度差异，不改变 `stmmac_xmit()` 的 descriptor 提交主体。
- `stmmac_init_phy()`：B 增加 integrated PHY power callback 调用；Panther 是外接 RTL8211F，不属于 integrated PHY 场景。

因此 A/B 的基础 TX descriptor 构造、OWN handoff、wmb 与 tail-pointer 地址计算没有发现函数体差异。若 B 实机出现 TX 差异，优先把观测点放在平台初始化/clock/GRF 路径与 completion scheduling，而不是先假定 descriptor 提交算法已被重写。

### 5.4 RTL8211F 驱动：核心路径基本相同

- `rtl821x_probe()`：完全相同，包括读取并缓存 PHYCR1 ALDPS 位、PHYCR2 CLKOUT 位。
- `rtl821x_resume()`：完全相同。
- `rtl8211_config_aneg()`：完全相同。
- `rtl8211f_config_init()`：A 比 B 多出可选 `realtek,led-data` 写 LED 寄存器的代码；Panther DTS 没有该属性，因此该差异不会进入 Panther 的该分支。PHYCR1、RGMII delay、PHYCR2 cache restore 与 soft reset 代码相同。

这再次不支持把 RTL8211F 主体算法差异当成 A/B 的首要变量。

### 5.5 与本次实机对照的关系

A/B 对照不是单变量源代码回归：源码树、kernel patchlevel、BSP 产品线和配置模板均不同。实机测试若 A/B 结果不同，应结合本节列出的静态差异和启动日志缩小原因；若结果相同，也不能据此证明所有 clock/GRF 差异都无影响。不得只凭代码差异宣称根因。

## 6. Etcher 镜像布局与现有启动链 artifact 审计

本轮读取现有 GitHub Actions artifact，而非仅依据 workflow 文本推断：

- 基础包：run `46822082317`，artifact ID `15575948214`，名称 `panther-x2-project-a-3e-SU08G-PREPARE-ONLY`。
- 原始 TF 镜像 SHA-256：`a1ba94a822a104719c40009873c192ee1f8fa9227c61de224c98b2e51a31179e`。
- 压缩镜像 SHA-256：`5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb`。
- 独立 JP-TvBox `u-boot.itb` SHA-256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`，大小 1,464,832 bytes。
- 从压缩 raw image 实际提取 LBA 16384、2861 sectors 后，与 artifact 内独立 `JP-TvBox-u-boot.itb` 逐字节相同，SHA-256 一致。
- TF LBA 64–16383（8 MiB 前的 SPL 区域）经 raw image 解压抽取后全零，**TF image 不包含 idbloader/SPL**。这与既有启动链设计一致，并非镜像缺件。

既有 P1 启动链报告确认的当前混合启动方式：
1. eMMC user-area LBA 64：既有 P1 备份审计记录的 Panther X2/E25 SPL 参考 SHA-256 `990afd3e1a96094a1b6ef0b32ea55cb9cb2d6de53bd7e368d6c77fea4eddd91e`；N8-9 本轮不读取 eMMC、不复核当前设备 SPL 身份，也不改写该 SPL。
2. TF LBA 16384：JP-TvBox U-Boot proper，使用上面已回读验证的 SHA。
3. TF 第一分区：boot.scr、kernel Image、uInitrd、Panther X2 DTB。

因此 N8-9 Etcher 镜像明确采用**依赖当前设备现有 eMMC SPL 的混合启动布局**，不是可在没有该 SPL 的任意设备上独立启动的完整 bootloader image。上述 SPL SHA 仅为历史备份审计参考，不能据此声称本轮已核对当前 eMMC。A/B 使用同一 eMMC SPL 前置条件、同一 TF LBA16384 U-Boot proper、同一 GPT/分区布局；不向 eMMC 写入任何内容。

现有 G6-A 基础镜像可复用的仅限：
- 8GB SU08G raw image 容量和 GPT/分区布局（PANTHER_BOOT 从 LBA 32768 开始，512 MiB ext4；其余为数据分区）；
- 已回读确认的 TF LBA16384 JP-TvBox U-Boot proper；
- Bookworm snapshot `20261201T000000Z` 的工具数据分区作为 packaging/tool rootfs 候选。

不可直接复用的内容：
- G6-A kernel Image（6.18.63）及 G5-A2 DTB；
- G6-A 的 `uInitrd`。其 BusyBox 1.37.0 是静态编译，但 applet 清单只有 ash、ip、sleep、test 等；manifest 明确 `busybox_other_network_applets=excluded`、`dhcp_ip_configuration=not_performed`，没有 `udhcpc`/ping/nc 等网络测试 applet。
- 旧的 3E BL-01 init 脚本和 EEE 自动处理行为；N8-9 需要独立、明确的 DHCP/双向网络测试启动脚本，不能把 3E baseline 当作网络验证 initramfs。

现有 workflow 的 `actions/checkout@v6`、`download-artifact@v6`、`upload-artifact@v6` 以及 runner apt 依赖并非全部以不可变 SHA/快照固定；它是 3E package workflow，不是 N8-9 kernel build workflow。N8-9 需新建专用、可复现的 build/package workflow，并固定 actions SHA、container/toolchain、apt snapshot、源代码/配置/patch manifest。可复用既有 raw-image layout 和已验证 U-Boot proper，但不得直接复用 6.18.63 的 kernel/initramfs/DTB。

## 7. 当前结论

### 已确认（静态）
1. A/B 源码候选及 commit 已识别。
2. 两份匹配时期的配置模板已找到，均启用 STMMAC、Rockchip DWMAC 和 RTL8211F PHY 驱动。
3. B 的 SoC/pinctrl 标签可解析 Panther DTS 83 个 phandle 中的 82 个；唯一未解析项是非目标 USB `usb_host0_xhci`。B 适配时直接删除该 USB override，不做 USB 控制器映射。
4. EHCI/OHCI/USB PHY 细节不在 N8-9 目标范围，不作修补或运行验收。
5. B 不应使用缺少显式 RTL8211F PHY 配置的原始 `rockchip_linux_defconfig`。

### 未验证 / 阻塞
- DWC3 host 父子节点映射的 dtc/DTB 编译与合并后属性核验；
- 非目标外设状态不纳入 N8-9 验收；
- A/B `olddefconfig` 归一化结果；
- 完整 patch stack、toolchain、workflow、U-Boot/SPL、rootfs/initramfs 的固定输入；
- Image 与 Panther DTB 构建和 Etcher raw image 打包；
- 实机启动与网络结果。

### 下一步
1. B DTS 仅删除无法解析的非目标 USB xHCI override，加入 Panther DTB Makefile 项；不做其他外设适配。
2. 冻结 A/B patch stack、toolchain、workflow、启动链及 rootfs 输入。
3. 在任何构建前生成完整 manifest，并定义配置归一化核验项。
4. 输入冻结后，按授权每个版本只构建一次 Etcher raw image；失败从失败步骤恢复。

当前未构建、未写 TF、未访问 Panther 实机、未触碰 eMMC 或 SN64G；SU08G 仍为指定测试介质。


## 8. Toolchain 与 3E_DATA 离线工具输入补充（2026-12-07）

### 8.1 GCC 14.2.1 官方交叉编译器资产已取得 SHA

A/B 两份配置模板的 `CONFIG_CC_VERSION_TEXT` 完全一致，记录 Arm GNU Toolchain 14.2.Rel1 / GCC 14.2.1，GNU assembler/linker 2.43.1。

Ophub kernel `toolchain` Release 提供匹配的 x86_64 host / AArch64 target 交叉编译器：
- Asset：`arm-gnu-toolchain-14.2.rel1-x86_64-aarch64-none-linux-gnu.tar.xz`
- Size：152,227,388 bytes
- SHA-256：`47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`
- Release：[ophub/kernel toolchain](https://github.com/ophub/kernel/releases/tag/toolchain)

因此 A/B 可以使用同一 GCC 14.2.1 工具链。**当前只核对 GitHub Release asset digest，尚未下载、解包或执行 compiler --version**；后续构建前必须在 CI 中重新校验下载文件 SHA 和 compiler/binutils 版本。Host OS/container、dtc、make、bison/flex、OpenSSL、pahole 等 build dependencies 仍需固定。

### 8.2 3E_DATA 工具箱已有基础，补入网络客户端即可

在分支 `project-a-3e-bl-2-n8-5-2` 审阅：
- `3e/Dockerfile` blob：`f1da14420b36720a5ca64c0304fcb8fcf4e4d128`。
- Debian Bookworm snapshot：`20261201T000000Z`。
- 已安装 `iproute2`、`ethtool`、`tcpdump`、`trace-cmd`、`strace`、`iperf3`、`dtc`、`kmod`、`python3` 等。
- 当前 Dockerfile 未安装 DHCP client、ping 或 DNS 查询工具。

N8-9 专用 3E_DATA rootfs 应在同一固定 snapshot 下补入 `isc-dhcp-client`、`iputils-ping` 和 `bind9-dnsutils`。现有 `iperf3` 足以承担 TCP/UDP 双向传输，`tcpdump` 用于报文证据，`iproute2` 与 `ethtool` 用于接口、路由、PHY/link/EEE 状态。该 ARM64 工具箱只构建一次，A/B 共用；不在 Panther 上联网安装软件。

### 8.3 initramfs 可复用 BusyBox 二进制，但必须重建交互启动包装

已审阅现有 G6-A initramfs artifact：
- BusyBox 1.37.0 静态二进制 SHA-256：`539a33a01536709eb038c69e97705c7089f5cf68b16da6c7bbe94e6ce39b1851`；
- applets：ash、cat、dmesg、echo、ip、ls、mkdir、mount、printf、sh、sleep、tail、test、uname；
- 它不含 udhcpc/ping/DNS applets，但 initramfs 通过动态 loader + chroot 进入 3E_DATA ARM64 工具环境，因此网络客户端不必放在 BusyBox initramfs 内。

不能直接复用 G6-A artifact 的旧 `uInitrd`：其 `/init` 固定调用 `enter-3e.sh --baseline`，manifest 标注 BL-01 会拉起 eth0 并在必要时调整 EEE。当前分支 `project-a-3e-bl-2-n8-5-2` 已有 BL-02 read-only `boot-baseline.sh`，且 `enter-3e.sh` 支持 `--interactive`。N8-9 应基于同一 BusyBox 二进制和当前脚本重建一个小型 uInitrd，启动时识别 SU08G、挂载 3E_DATA、bind mount proc/sys/dev 后执行 `enter-3e.sh --interactive`，不自动拉起 eth0、不修改 EEE、不配置 IP、不发包。进入交互 shell 后，由用户按测试计划手动执行 DHCP、ping、tcpdump、iperf3 等命令。

A/B 共用这一个交互 initramfs 和同一 3E_DATA 工具箱；只分别构建 kernel Image 与 Panther DTB。历史配置中 GMAC/STMMAC、Rockchip DWMAC、PHYLINK/PHYLIB、RTL8211F、MMC/DW Rockchip 均为 `=y`，所需驱动直接编入内核，不需要 `make modules`、`modules_install`、kmod 或模块目录。保留历史配置差异（包括 B 的 MODVERSIONS），不为无关外设改配置。构建验收核对最终 `.config` 关键选项、kernel release、Image/DTB 生成和 SHA。

本节不改变当前状态：工具链尚未下载验证，3E_DATA 尚未增加网络包，交互 uInitrd 尚未构建；没有触发 Actions、没有写 TF、没有访问 Panther 实机或写 eMMC。


## 9. Official workflow 与 Actions 依赖 pin 审计（2026-12-07）

### 9.1 Ophub 官方 RK35xx workflow 的可复用信息与限制

审阅 `ophub/kernel@2031189e54e85793b281c07bbf538f4e28aaf704` 的 `.github/workflows/compile-rockchip-rk35xx-kernel.yml`：
- runner：`ubuntu-26.04-arm`；
- toolchain input 支持 `gcc-14.2`；
- config 默认路径：`kernel-config/release/rk35xx`；
- 但 source hash 通过 GitHub API 读取指定仓库 `refs/heads/main`；
- host dependencies 从 `https://ophub.org/ubuntu2604-build-armbian-depends` 动态下载；
- 编译使用 `ophub/amlogic-s9xxx-armbian@main`；
- release upload 使用 `ophub/upload-to-releases@main`；
- 默认 `kernel_auto=true`。

因此该 workflow 证明 Ophub 正式使用 GCC 14.2 和 RK35xx config，但**不能原样作为 N8-9 的可复现构建流程**：源码、build action、host dependency 脚本和上传 action 都有动态引用。

审阅 `ophub/amlogic-s9xxx-armbian@eb99c3c6f8f6780e280d5e90ed03c932725164cc` 的 `action.yml` / compile script：提供 `kernel_config`、`kernel_toolchain`、`kernel_patch`、`auto_patch` 等输入；默认 `auto_patch=false`。但它仍按 repo branch clone，不能仅靠固定 action commit 来锁定目标 kernel source SHA。N8-9 应采用自有 workflow：显式 clone 后 checkout 完整 commit SHA，复制固定 config blob，执行 `make olddefconfig`，再构建 Image 和 Panther DTB；不调用动态 `@main` action。

### 9.2 已解析的 GitHub Actions 固定 commit 候选

以下为 2026-12-07 从各自 tag ref 解析出的 commit SHA；新 workflow 应直接使用 `uses: owner/repo@<SHA>`，而不是 tag：

| Action | Tag | Commit SHA |
|---|---|---|
| actions/checkout | v6 | `d23441a48e516b6c34aea4fa41551a30e30af803` |
| actions/cache | v5 | `caa296126883cff596d87d8935842f9db880ef25` |
| actions/download-artifact | v6 | `018cc2cf5baa6db3ef3c5f8a56943fffe632ef53` |
| actions/upload-artifact | v6 | `b7c566a772e6b6bfb58ed0dc250532a479d7789f` |
| docker/setup-qemu-action | v3 | `c7c53464625b32c7a7e944ae62b3e17d2b600130` |
| docker/setup-buildx-action | v3 | `8d2750c68a42422c14e847fe6c8ac0403b4cbd6f` |

这些 SHA 已解析，但尚未写入 N8-9 workflow 或运行验证。Host/container image digest、apt package snapshot/版本、dtc 和 build dependencies 仍需固定。

### 9.3 单 workflow、顺序构建与恢复策略

为避免重复触发多个相似 Actions：
- N8-9 使用一个专用 `workflow_dispatch` workflow；
- A/B kernel build 串行执行，不并行争用 runner；
- A 构建完成立即上传不可变 artifact；B 失败时只重跑 B job，不重新构建 A；
- 3E_DATA 工具箱和 N8-9 initramfs 各构建一次，作为 A/B 共用 immutable artifacts；
- A/B packaging 分别消费固定 kernel artifact，独立生成 Etcher raw/gzip 和 SHA manifest；
- object cache key 至少包含 source SHA、config blob SHA、toolchain SHA、patch SHA、workflow SHA；cache miss 才全量编译，失败优先恢复同一 key 的对象树。

这只是建议的 workflow 结构，尚未创建或触发 workflow。最终 workflow 必须在触发前由 manifest 完整列出所有 SHA 和容器/host 依赖版本。


## 9. Ethernet/TF-only build freeze review — 2026-12-07

This section supersedes earlier preparation-status statements in sections 4, 7 and 8 where those statements predate the N8-9 build scripts and workflow now present in the repository.

### 9.1 Correct TF controller dependency

The Panther X2 board DTS maps `mmc0 = &sdhci`; the TF controller is the Rockchip DesignWare Mobile Storage Host Controller (DWCMSHC), not the legacy `dw_mmc` host. Both pinned historical config templates contain:

- `CONFIG_MMC_SDHCI=y`
- `CONFIG_MMC_SDHCI_PLTFM=y`
- `CONFIG_MMC_SDHCI_OF_DWCMSHC=y`

The build gate now explicitly requires all three options after `olddefconfig`. The previous check for `CONFIG_MMC_DW_ROCKCHIP=y` was not a sufficient TF-controller check and has been removed from the mandatory list. This is a source/configuration verification; actual Linux TF enumeration still awaits the SU08G boot test.

### 9.2 Existing N8-9 workflow and scripts verified

The dedicated workflow already exists at `.github/workflows/build-panther-x2-n8-9-ethernet-ab.yml`; the earlier statement that it had not yet been created is superseded. It has three ordered stages:

1. Static syntax gate.
2. One shared interactive initramfs + ARM64 3E_DATA build, using the frozen G6-A base image and BusyBox artifacts.
3. A 6.1.134 build and Etcher artifact upload, followed only on A success by the 6.1.99 BSP build and Etcher artifact upload.

All referenced GitHub Actions use full commit SHAs. A and B are separate jobs; the workflow includes per-sample cache save/restore to support retrying failed work. **The workflow has not been dispatched.**

### 9.3 Existing input artifact availability

GitHub Actions API confirms both required source artifacts still exist and are not expired as of this review:

- Base SU08G image: run `46822082317`, artifact `15575948214`, created 2026-12-02, expires 2027-01-01; GitHub digest `2f896a7dc5d593ce656936ff1aaa73ff9ee2e47d73913f9eab0f2e8f32e8067c`.
- G6-A initramfs/BusyBox: run `46819463117`, artifact `15575316065`, created 2026-12-02, expires 2027-01-01; GitHub digest `2f9213bce7fd42179acdca45801aa64f0f11f829d7d954301a5c5302f571133b`.

The workflow verifies the downloaded base image gzip SHA, embedded U-Boot proper SHA, BusyBox binary SHA, ARM64 ELF identity and static linkage. The artifact ZIP digests above are recorded GitHub metadata; the workflow does not independently re-hash the downloaded ZIP container.

### 9.4 Minimal path review

- `initramfs/init` identifies the TF by MMC product name `SU08G`, then mounts only partition 2 (`3E_DATA`) and enters the interactive ARM64 environment. It does not mount eMMC or configure the network.
- `3e/enter-3e.sh` bind-mounts `/dev`, `/proc`, `/sys` into the TF data rootfs and enters its ARM64 shell through the dynamic loader/chroot.
- `build-kernel.sh` builds only `Image` and the Panther X2 DTB. Required GMAC/PHY and TF controller drivers are built in; no modules are packaged.
- `pack-image.sh` modifies only a loop-mounted copy of the frozen raw-image file, verifies the final GMAC and SDHCI DTB properties, checks both ext4 filesystems, and verifies the embedded TF U-Boot proper. It has no physical block-device target and records `emmc_write=none`.

### 9.5 Remaining pre-dispatch checks

The source/config/action inputs are sufficiently identified for a first controlled build, but two small checks remain before dispatch:

1. Run the workflow's existing static syntax gate against the current HEAD (the gate is part of the workflow and has not yet run).
2. Confirm the build environment can access loop devices and mount filesystems under the GitHub hosted runner's privileged Docker container; this is a CI packaging prerequisite, not a Panther hardware test.

The Debian package source is pinned to snapshot `20261201T000000Z`; the Arm cross-toolchain is SHA-pinned and checked during image build. The `debian:bookworm-slim` base tag and `ubuntu-24.04` hosted runner are not immutable image digests, so full bit-for-bit host-environment reproducibility is not claimed.

No workflow run, kernel build, TF write, device access or eMMC write occurred during this review.

## 10. Build-preflight closure checks — 2026-12-07

The three final source-level preflight items have now been added to the N8-9 build definitions. These are guardrails only; they do not constitute a kernel build or hardware validation.

### 10.1 Immutable Debian base image

Both scripts/panther-x2-n8-9/Dockerfile (ARM64 tools rootfs) and scripts/panther-x2-n8-9/buildenv/Dockerfile (AMD64 kernel build environment) now use:

debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e

This is the OCI multi-platform image-index digest published for the Docker Official Image debian:bookworm-slim; the index includes linux/amd64 and linux/arm64 variants. The digest is immutable, while the human-readable tag is retained for clarity. Source: https://github.com/docker-library/repo-info/blob/master/repos/debian/remote/bookworm-slim.md

The N8-9 static gate now checks that both Dockerfiles retain this exact DEBIAN_BASE value. The Debian APT snapshot and Arm toolchain SHA checks remain unchanged.

### 10.2 Historical A/B Kconfig assertions

Immediately after each source tree's make olddefconfig, build-kernel.sh now asserts:

- A / general 6.1.134: CONFIG_STMMAC_SELFTESTS=y.
- B / RK35xx BSP 6.1.99: CONFIG_STMMAC_FULL=y, CONFIG_STMMAC_ETHTOOL=y, and CONFIG_DWMAC_ROCKCHIP_TOOL=y; CONFIG_STMMAC_SELFTESTS must remain unset.

These expectations were checked against the exact pinned config source commit ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18 (A blob bfa1f06a8bfc2f680df59366b348ccdb43fcf356; B blob eb7a286fb28d786feb3bc051450f2800dec13856). No attempt is made to make A and B configurations look alike; their historical distinction is explicitly preserved.

### 10.3 Final packaged-DTB PHY relationship assertions

After decompiling the final packaged DTB and checking existing GMAC/RGMII/TX/RX-delay properties, pack-image.sh now uses fdtget to assert:

- GMAC1 child MDIO node is compatible = snps,dwmac-mdio and status = okay;
- its ethernet-phy@0 child is Clause 22 compatible and enabled;
- PHY reg is exactly address 0;
- GMAC1 phy-handle equals the PHY node's compiled phandle, proving the reference resolves to that exact MDIO child.

The existing SDHCI TF assertions remain unchanged. This checks the actual packaged DTB structure; it does not prove electrical link or successful packet transfer.

### 10.4 Current status and remaining gate

- [x] Both Docker base images digest-pinned; static workflow check added.
- [x] A/B post-olddefconfig Kconfig assertions added and checked against the pinned source templates.
- [x] Final DTB MDIO/PHY node, address and phandle relationship assertions added.
- [ ] Execute the workflow's static syntax gate against the resulting HEAD.
The hosted-runner loop-device/filesystem-mount behavior remains an execution-time packaging check inside the existing privileged packaging job; it is not an additional Kconfig or DTS preflight item and does not expand the three-item closure scope.

No A or B kernel build has been started by these changes. No Etcher image has been produced, no TF/eMMC/device operation has occurred, and no hardware result is claimed.


## 11. Build-environment package-source mismatch — 2026-12-07

### 11.1 Observed failure

GitHub Actions run `47823153503`, job `146642622002`, passed the artifact download and ARM64 diagnostic-rootfs steps, then failed while building the pinned AMD64 kernel build environment. APT reported:

```
perl : Depends: perl-base (= 5.36.0-7+deb12u3)
       but 5.36.0-7+deb12u4 is to be installed
E: Unable to correct problems, you have held broken packages.
```

This was a container package dependency failure. No shared-input artifact, kernel Image, DTB or Etcher image was produced by this failed run.

### 11.2 Root cause established from package metadata

The pinned Docker Official Image index resolves to a Bookworm slim image built on 2026-11-23. Its published local package inventory records `perl-base=5.36.0-7+deb12u4`.

The buildenv Dockerfile previously configured only the Debian main archive snapshot `20261201T000000Z`. Bookworm main provides `perl=5.36.0-7+deb12u3`, whose package metadata requires the exact same `perl-base` version. The `deb12u4` Perl security update was accepted into `bookworm-security` on 2026-10-05. Therefore the failure is explained by mixing a base image already containing the security-updated `perl-base` with an APT source list that omitted the matching security archive.

Sources:
- Docker Official Image package inventory and build metadata: https://github.com/docker-library/repo-info/blob/master/repos/debian/local/bookworm-slim.md
- Debian Bookworm `perl` dependency metadata: https://packages.debian.org/bookworm/perl
- Debian security update acceptance: https://tracker.debian.org/news/1807314/accepted-perl-5360-7deb12u4-source-into-oldstable-security/

### 11.3 Minimal Dockerfile correction

Commit `23c2149ab5d1f9140ba26da85a8f53f4efefd53c` updates only `scripts/panther-x2-n8-9/buildenv/Dockerfile`:
- retain the pinned `20261201T000000Z` Debian main snapshot;
- add the matching `debian-security` snapshot at the same timestamp, suite `bookworm-security`;
- explicitly request `perl=5.36.0-7+deb12u4`, matching the base image's installed `perl-base`.

This preserves the pinned base image and snapshot date, includes the security archive required for a coherent Perl package set, and does not remove Perl from the kernel build environment.

### 11.4 Validation status

- [x] Failure message captured from the actual Actions job.
- [x] Package-version mismatch explained by published Debian/Docker package metadata.
- [x] Minimal Dockerfile correction committed.
- [ ] Static syntax gate rerun against commit `23c2149`.
- [ ] AMD64 buildenv Docker image successfully built and Perl runtime checked.
- [ ] Shared input preparation and A/B builds remain unstarted.

The correction is source-reviewed but not yet container-build-verified. Do not mark the build environment as fixed until the AMD64 Docker build succeeds. No Panther X2 device, TF card or eMMC was accessed or modified.


## 12. CI build-environment smoke and packaging preflight follow-up — 2026-12-07

### 12.1 AMD64 build environment runtime validation

GitHub Actions run `47825908255`, job `146652149690`, completed successfully on commit `bd92078321170798282cbfc1b0b25d2135e047c6`.

The run's dependency static syntax gate passed, and the dedicated AMD64 build-environment smoke job verified:

- The pinned Debian Bookworm AMD64 buildenv image builds successfully.
- `perl` and `perl-base` both resolve to `5.36.0-7+deb12u4`; the earlier main/security archive version mismatch is closed.
- The Arm GNU Toolchain 14.2.Rel1 archive passes its SHA-256 check and is installed.
- The container can execute `aarch64-none-linux-gnu-gcc 14.2.1` and GNU ld `2.43.1` using the image's configured PATH.
- The smoke container uses non-login `bash -c`, avoiding login-shell PATH replacement.

This establishes successful Docker image construction and compiler execution inside a running container. It does not establish kernel compilation, DTB compilation, loop-device packaging, Etcher image generation, or hardware operation.

### 12.2 Packaging script source-review correction

A subsequent read-through of `scripts/panther-x2-n8-9/pack-image.sh` found that the final-DTB PHY-handle check passed an unset `$GMAC` variable to `fdtget`. The intended node path is the Panther X2 GMAC1 node `/ethernet@fe010000`.

Corrected in commit `8f772c2f4d8f810c83493e6112b013a401852423` by explicitly setting:

```bash
GMAC="/ethernet@fe010000"
```

This is a source-level defect correction only. The packaging script has not yet been executed against a generated kernel payload or image.

### 12.3 Remaining controlled preflight

Before dispatching the A kernel build, one CI-only packaging prerequisite remains: verify that a privileged container on the hosted runner can create/attach a loop device, partition a disposable image file, format and mount its filesystems, perform a read/write check, unmount, and detach the loop device. This check must use only a temporary file and must not access physical block devices.

No A/B kernel build has started. No DTB has been compiled by N8-9, no Etcher image has been generated, and no TF/eMMC/device operation has occurred.


### 12.4 Privileged loop-device packaging preflight passed

GitHub Actions run `47827814537`, job `146658796959`, completed successfully on commit `aa418324462f0826bdcffa2ecb0f8abc04871762`.

The test used a disposable 64 MiB image file inside the privileged AMD64 buildenv container. It created a GPT partition, attached the image through a loop device, created the partition device node from the kernel sysfs major/minor entry, formatted ext4, mounted it, performed a file write/read check, unmounted, ran read-only `e2fsck`, and detached the loop device. No host physical block device was selected or modified.

The first two iterations exposed test-harness issues rather than storage capability failures: the first referenced the wrong locally built image tag; the second assumed a udev daemon would create partition nodes inside the container. The workflow now uses the image tag produced by that job and explicitly creates the loop partition node from `/sys/block/<loop>/<partition>/dev`.

The production `pack-image.sh` now applies the same sysfs-backed partition-node handling for both its writable packaging pass and read-only filesystem verification pass. This avoids relying on an in-container udev daemon. The script's GMAC DTB node path is also explicitly set to `/ethernet@fe010000` (commit `8f772c2f4d8f810c83493e6112b013a401852423`); the loop partition-node handling was added in commits `650f5f38ea886920a4353241f2f82446e556697f` and `59bca2cc88b8ede9bd1382c61739144da6771de4`.

### 12.5 Build-container PATH preservation

A source review found that the shared preparation and A/B build commands still invoked the container with `bash -lc`. As the earlier smoke-test failure demonstrated, a login shell can replace the Dockerfile's PATH and hide the pinned cross-toolchain. All three build-container invocations now use `bash -c` (commit `86dc62e54c05a6d0ba68c2ad3fac7498fb0fc477`). The latest workflow run's static gate and buildenv/toolchain/loop smoke checks all pass after this correction.

### 12.6 Pre-dispatch status

- [x] Current workflow shell/Python syntax gate: passed in run `47828182639`.
- [x] AMD64 buildenv Docker construction, Perl coherence, compiler and linker execution: passed in run `47828182639`.
- [x] Privileged loop attach, partition discovery, ext4 format/mount/read-write/unmount/fsck/detach: passed in run `47828182639`.
- [x] Packaging script has explicit GMAC node path and loop partition-node handling.
- [x] Shared preparation and A/B container commands preserve the pinned toolchain PATH by using non-login shells.
- [ ] A/B kernel source preparation, `olddefconfig`, Kconfig assertions, Image/DTB compilation, and Etcher image packaging remain unexecuted.

The latest preflight run intentionally skipped `prepare-common`, Build A, and Build B. No kernel build or Etcher image has started; no physical TF, eMMC, SN64G, or Panther X2 device operation has occurred.


## 13. Runtime discovery: N8-9 3E interactive environment was not entered — 2026-12-08

### 13.1 Hardware observation

During A / Linux 6.1.134 Ethernet validation, the user observed the prompt `(panther-x2-n8-9) #` and the following runtime environment:

- BusyBox applets: `ash cat dmesg echo ip ls mkdir mount printf sh sleep tail test uname`.
- `/usr/bin` does not exist.
- `/bin/udhcpc` and `/sbin/udhcpc` do not exist.
- The expected DHCP client is not part of the minimal initramfs BusyBox; the design instead installs `isc-dhcp-client` in the ARM64 Debian 3E_DATA rootfs and enters that rootfs through `3e/enter-3e.sh`.
- Therefore the observation is consistent with /init falling back to its RAM initramfs shell before the 3E chroot is entered. It does not establish that the packaged 3E_DATA rootfs lacks DHCP tools.

### 13.2 Source defect found and corrected

The 3E entry helper previously used GNU-style `mount --bind` for /dev, /proc and /sys. The only mount applet available in the observed initramfs is BusyBox mount. The portable BusyBox form is `mount -o bind`.

Corrected in commit `de3b88612ab89f8feeeeb2e407f1b09c35f2c2b2`:
- Replace `mount --bind "$src" "$dst"` with `mount -o bind "$src" "$dst"`.
- Preserve the same three bind mounts and the existing read-only kernel/device scope.

Added a build-time guard in commit `c61b5e43f959494841cf1455f91514c5afa71189`:
- Require the N8-9 entry helper to contain `mount -o bind`.
- Reject `mount --bind` before producing the shared A/B common payload.

The N8-9 static syntax gate passed on run `47963943356`. The runtime entry fix is not yet hardware-verified; the next A/B image build must confirm that the common initramfs enters the ARM64 3E_DATA shell and exposes `dhclient`, `ping`, `dig`, `ethtool`, `tcpdump`, and `iperf3`.

### 13.3 Rebuild policy and status

The dedicated workflow was adjusted in commit `36b11a4332325b679aaee6c1f27535dfe0df3adf` so a source push starts the shared-payload build followed by A and then B. The shared ARM64 Debian rootfs is built once and embedded identically into both Etcher images; A and B differ only in their kernel/DTB build payloads and their preserved historical configs.

- A's previously observed 1Gbps/Full RTL8211F link result remains valid for the prior A artifact.
- Do not use the prior A/B artifacts for the next DHCP comparison because their common 3E entry helper contains the defect described above.
- No additional device operation is requested until both corrected Etcher artifacts are ready.
- The pending corrected build run is `47964107544`; no new hardware test or TF/eMMC write has occurred.
