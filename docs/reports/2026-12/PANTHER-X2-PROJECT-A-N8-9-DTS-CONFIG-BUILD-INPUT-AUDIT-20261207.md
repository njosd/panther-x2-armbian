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
- Rockchip MMC、USB XHCI/EHCI/OHCI、DWC3 dual-role 与 RK356x USB2 PHY 支持。

A 配置模板标注 6.1.132，比 A 源码 6.1.134 早两个 patchlevel；B 配置与 B 源码 6.1.99 对应。A 的 OHCI/平台 OHCI 为模块（`=m`），B 为内建（`=y`），最终镜像必须保留对应模块/依赖。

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
- A 的 OHCI / platform OHCI 为模块，B 为内建；
- 两份配置均 `CONFIG_LOCALVERSION=""`，构建时应显式指定不同的 `LOCALVERSION`（例如 `-n8-9-a` / `-n8-9-b`），避免 modules install 路径/版本标识混淆；
- A/B 的 kernel release、最终 `.config` SHA、`Module.symvers`、modules manifest 必须分别记录。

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

将 A 的 Panther DTS 与 B 上述定义进行 phandle 标签静态核对，83 个不同的 `&label` 引用中，82 个可解析；唯一未解析标签是 `usb_host0_xhci`。GMAC1、MDIO1、RGMII/MDIO pinctrl、PHY reset GPIO、电源、MMC、UART、I²C、EHCI/OHCI 与 USB2 PHY 标签均存在。此结论只表示标签解析层面，不代表时钟、复位、电源时序或运行行为已经验证。

### 3.3 USB3/USB2 DWC3 节点：已找到可追溯的 BSP 等价节点

A 的通用 `rk356x.dtsi` 定义 `usb_host0_xhci`：
- compatible 为 `rockchip,rk3568-dwc3`, `snps,dwc3`；
- MMIO 地址 `0xfcc00000`；
- Panther 板级 overlay 设置 `dr_mode = "host"`、`status = "okay"`；
- Panther 同时启用 `usb2phy0`、`usb2phy0_host` 和 `usb2phy0_otg`。

B 将同一个控制器拆成父/子节点：
- `usbdrd30` 父节点，包含 USB3OTG0 clocks/reset，默认 `status = "disabled"`；
- `usbdrd_dwc3` 子节点，MMIO 地址同为 `0xfcc00000`，默认 `dr_mode = "otg"`、`status = "disabled"`；
- B 的 `rk3566.dtsi` 明确给 `usbdrd_dwc3` 增加 `phys = <&u2phy0_otg>`、`phy-names = "usb2-phy"`、`extcon = <&usb2phy0>`、`maximum-speed = "high-speed"`。这使 RK3566 BSP 的该 DWC3 实例只声明 USB2 high-speed 能力。

这与 Panther 板级原有 `usb_host0_xhci` 的 MMIO 地址、host mode 和 USB2PHY0 host/OTG 使能关系相吻合。因此 B 的等价适配方向已可具体化为：
```dts
&usbdrd30 {
        status = "okay";
};

&usbdrd_dwc3 {
        dr_mode = "host";
        status = "okay";
};
```
保留原有 `usb2phy0`、`usb2phy0_host`、`usb2phy0_otg` 节点。**不启用** B 的 OTG1 `usbhost30/usbhost_dwc3`（地址 `0xfd000000`，使用 `u2phy0_host` + `combphy1_usq`，是不同的控制器/PHY 路径）。

2026-07-15 的同型号 Panther X2 BSP 构建实录（7-17 更新）称设备没有 USB3.0 外露接口、唯一 USB 为 USB2.0，并删除通用 DTS 的 `usb_host0_xhci` override。来源：https://lxnchan.cn/rockchip-mpp-kernel.html（§4 编译步骤第 4 项）。这条实录支持“不要假设板上有 SuperSpeed 端口”，但其删除节点的选择不等于 USB Host 功能不需要 DWC3；本项目应以 RK3566 BSP 的 USB2 high-speed 等价节点保留原板级 host 意图，而不是照搬删除操作。该第三方记录不是原理图或本项目实机枚举证明。

### 3.4 USB2 EHCI/OHCI 的独立 provider 风险

A 的 Panther DTS 还启用 `usb_host0_ehci`、`usb_host0_ohci`、`usb2phy0`、`usb2phy0_host` 和 `usb2phy0_otg`。但 A/B 共同的 SoC 基础 DTSI 中，host0 EHCI/OHCI 的 `phys` 指向 `u2phy1_otg`，clocks 也引用 `usb2phy1`；Panther overlay 没有显式启用 `usb2phy1` / `u2phy1_otg`。同一引用关系也存在于 6.1.65 黄金源码快照 `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`，不是 6.1.99 BSP 新引入的差异。

原始 Panther DTS 历史：
- `afaa1a194f812e30a9faedd88d6c09e7a49d909a`（2023-07-07）首次添加 Panther X2 DTS；
- `80101d21c55ec1c87a00a52a0c3e137a37ac7a80`（2023-07-11，父提交 `bee0b2d744dac879fb8fce0d1be01b73205cfaf0`）提交说明为“Modify usb mode to host”，启用 `usb_host0_xhci`、`usb_host0_ohci`、`usb_host0_ehci` 及 `usb2phy0` / `u2phy0_*`。
- 这证明板级 DTS 的 host 意图，但不能证明 EHCI/OHCI 的 PHY provider 与 PCB 走线真实对应。

处理原则：B 只为 DWC3 主 host 控制器做上述父子节点映射；EHCI/OHCI 节点保持与 A 相同，不在 N8-9 单边修复其历史 provider 风险，以免污染网络 A/B 对照。最终 DTB 需核对合并后的 `status`、`phys`、`clocks`；EHCI/OHCI 实机 probe/USB 枚举仍未验证。

### 3.5 GMAC 与其余板级范围

B 的 SoC 树中存在 Panther DTS 所需的 GMAC1、MDIO1 和相关 RGMII/MDIO pinctrl 标签。静态核对未发现这些标签缺失。此处尚未验证 B 的 GMAC 时钟、reset、GRF、PHY supply 与运行时 binding；不得将 phandle 可解析表述为网络兼容性已验证。

两样本共同测试范围仍按计划：GMAC1/RGMII/RTL8211F、eMMC、TF/SD、USB Host/PHY、UART2 console 保留；Wi-Fi SDIO host 禁用，UART1 Bluetooth child 移除/禁用。任何因 BSP USB3 结构造成的范围变化必须在构建前明确记录。

## 4. 构建流程与 patch stack

静态审查 Ophub 编译脚本确认，实际输入不只是 kernel Git commit，还包括：
- Ophub 编译脚本及固定 commit；
- config 仓库 commit/blob；
- 自动 patch 目录及 patch 顺序；
- toolchain/container/action 版本；
- DTS patch 与 DTB Makefile 改动；
- Image/modules/DTB 打包、U-Boot/SPL、rootfs/initramfs 和 bootargs。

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
1. eMMC user-area LBA 64：现有 Panther X2/E25 SPL，SHA-256 `990afd3e1a96094a1b6ef0b32ea55cb9cb2d6de53bd7e368d6c77fea4eddd91e`；本项目不改写该 SPL。
2. TF LBA 16384：JP-TvBox U-Boot proper，使用上面已回读验证的 SHA。
3. TF 第一分区：boot.scr、kernel Image、uInitrd、Panther X2 DTB。

因此 N8-9 Etcher 镜像明确采用**依赖现有 eMMC SPL 的混合启动布局**，不是可在没有该 SPL 的任意设备上独立启动的完整 bootloader image。A/B 使用同一 eMMC SPL 前置条件、同一 TF LBA16384 U-Boot proper、同一 GPT/分区布局；不向 eMMC 写入任何内容。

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
3. B 的 SoC/pinctrl 标签可解析 Panther DTS 83 个 phandle 中的 82 个；唯一未解析项 `usb_host0_xhci` 已定位到 BSP 的同地址 `usbdrd_dwc3`，并找到 RK3566 专用 USB2 PHY0/high-speed override。B 适配方向为启用 `usbdrd30` 父节点及 `usbdrd_dwc3` 子节点、设 host mode；不启用 OTG1 `usbhost_dwc3`。
4. EHCI/OHCI 节点 `phys`/clock 指向 `usb2phy1`，而 Panther overlay 启用 `usb2phy0`/`u2phy0_*`；该关系也存在于 6.1.65 黄金源码，是跨版本共同历史风险，不在 N8-9 单边修补。
5. B 不应使用缺少显式 RTL8211F PHY 配置的原始 `rockchip_linux_defconfig`。

### 未验证 / 阻塞
- DWC3 host 父子节点映射的 dtc/DTB 编译与合并后属性核验；
- USB2 EHCI/OHCI 与 PHY provider 的实际硬件映射/运行可用性；
- A/B `olddefconfig` 归一化结果；
- 完整 patch stack、toolchain、workflow、U-Boot/SPL、rootfs/initramfs 的固定输入；
- Image/modules/DTB 构建和 Etcher raw image 打包；
- 实机启动与网络结果。

### 下一步
1. 按 `usbdrd30` + `usbdrd_dwc3` 的等价映射准备最小 B DTS patch；保留 EHCI/OHCI 共通配置并记录 provider 风险。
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

A/B 共用这一个交互 initramfs 和同一 3E_DATA 工具箱；只 kernel Image、DTB、modules 按版本分别构建。A/B 均启用 `CONFIG_MODULES=y`，但 A 的 OHCI/平台 OHCI 为模块，B 为内建。保留原配置差异；分别执行 `modules_install`，将两套模块安装到同一个 3E_DATA 的 `/lib/modules/<kernel-release>` 不同目录。3E_DATA 已包含 `kmod`，可按当前 `uname -r` 选择模块。构建验收需核对模块 vermagic、depmod 索引和网络关键驱动 built-in 状态。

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

审阅 `ophub/amlogic-s9xxx-armbian@eb99c3c6f8f6780e280d5e90ed03c932725164cc` 的 `action.yml` / compile script：提供 `kernel_config`、`kernel_toolchain`、`kernel_patch`、`auto_patch` 等输入；默认 `auto_patch=false`。但它仍按 repo branch clone，不能仅靠固定 action commit 来锁定目标 kernel source SHA。N8-9 应采用自有 workflow：显式 clone 后 checkout 完整 commit SHA，复制固定 config blob，执行 `make olddefconfig`，再构建 Image/modules/dtbs；不调用动态 `@main` action。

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
