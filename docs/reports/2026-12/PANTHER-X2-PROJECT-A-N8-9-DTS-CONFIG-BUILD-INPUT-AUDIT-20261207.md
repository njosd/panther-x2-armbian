# N8-9：6.1.134 / 6.1.99 DTS、配置与构建输入静态审计

- 日期：2026-12-07
- 阶段：N8-9 前置静态审计
- 状态：**STATIC AUDIT PASSED WITH A SMALL BSP DTS ADAPTATION; DTB/KERNEL BUILD NOT YET RUN**
- 目标：在不构建、不访问 Panther X2 的前提下，确认两个候选源码树的板级 DTS、内核配置和构建输入能否冻结。
- 操作范围：公开 GitHub 源码与仓库文档只读审计；未触发 Actions 构建，未修改设备、TF 或 eMMC。

## 1. 候选版本与固定源码

| 样本 | 内核 | 仓库 / commit | 时间 |
|---|---|---|---|
| A：BSP 导入前最近通用线快照 | 6.1.134 | `unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d` | 2025-04-11 03:49:10Z |
| B：BSP 首次导入快照 | 6.1.99 | `unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8` | 2025-04-11 16:24:46Z |

B 是完整源码树的 root commit（无父提交），不是不完整增量补丁。该 commit message 明确说明源码来自 Armbian `linux-rockchip` 的 `rk-6.1-rkr5` 分支，原始来源 commit 为 `28320e8543bb19e21d3cfbf0421c700f17da5b58`。6.1.99 的 Makefile 版本字段已直接核对。

这两个样本不是连续版本号；它们比较的是 BSP 首次导入事件前后的两条源码产品线，不构成单变量代码回归实验。

## 2. 配置模板：找到同一历史快照，且网络主链完整

选择 `ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`（2025-04-01 13:34:39Z）作为两份配置模板的共同来源。该快照早于两个内核源码提交。

| 样本 | 配置路径 | 配置文件标注内核 | Blob SHA |
|---|---|---:|---|
| A | `kernel-config/release/general/config-6.1` | 6.1.132 | `bfa1f06a8bfc2f680df59366b348ccdb43fcf356` |
| B | `kernel-config/release/rk35xx/config-6.1` | 6.1.99 | `eb7a286fb28d786feb3bc051450f2800dec13856` |

A 配置比目标源码 6.1.134 早两个 patchlevel；B 配置与目标源码版本 6.1.99 完全一致。两份配置均包含并启用：

- `CONFIG_STMMAC_ETH=y`
- `CONFIG_STMMAC_PLATFORM=y`
- `CONFIG_DWMAC_ROCKCHIP=y`
- `CONFIG_PHYLINK=y`
- `CONFIG_PHYLIB=y`
- `CONFIG_REALTEK_PHY=y`
- `CONFIG_MODULES=y`
- Rockchip MMC、USB XHCI、EHCI、OHCI、DWC3 dual-role 和 RK356x USB2 PHY 支持。

细节差异：A 的 OHCI/平台 OHCI 是模块（`=m`），B 为内建（`=y`）；A/B 均有模块安装流程，最终镜像必须保留对应 modules。DWC3 使用 dual-role 配置，`CONFIG_USB_DWC3_DUAL_ROLE=y`，因此板级 `dr_mode="host"` 有对应内核配置支撑。

**重要陷阱：** B 源码树自带的 `arch/arm64/configs/rockchip_linux_defconfig` 虽启用 `CONFIG_STMMAC_ETH=y`，但没有显式启用 `CONFIG_REALTEK_PHY`。因此不能直接把该 defconfig 当作最终测试配置。N8-9 应使用上述与 BSP 系列匹配的 `rk35xx/config-6.1` 模板，并在实际构建前运行 `make olddefconfig`，保存归一化后的最终 `.config`，核验网络关键项仍为预期值。

## 3. Panther X2 DTS 兼容性

### 3.1 A：通用 6.1.134

- Panther DTS 存在：`arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`
- DTS blob：`5d0ce802558c20ee5d142197a4cb24313bd8277d`
- Rockchip DTS Makefile 已有 `rk3566-panther-x2.dtb` 条目。

A 可直接使用该版本自带的 Panther DTS，再应用两样本共同的 N8-9 测试范围调整（Wi-Fi/BT 排除，GMAC1 保持启用）。

### 3.2 B：BSP 6.1.99

B 的首次导入快照没有 Panther X2 板级 DTS，也没有对应 Makefile DTB 条目；但 SoC 级依赖文件齐全：

- `rk356x.dtsi`：blob `c7494528a36ba80a638f166550a635b89826b6a7`
- `rk3566.dtsi`：blob `4e2a2fb1daaad8c3f92754220323ee4762ab70be`
- `rk3568-pinctrl.dtsi`：blob `a78bdf986a252d95d887b30868a694ffde47e97c`
- `rockchip-pinconf.dtsi`：blob `72d644575cf9371f194ee9b14ef0f214c645ccd6`

将 A 的 Panther DTS 与 B 的上述 SoC/pinctrl 定义做 phandle 静态核对，83 个引用中仅有一个标签无法直接解析：`usb_host0_xhci`。其余 82 个标签均可在 B 的 SoC/pinctrl 树或板级文件中找到，包括 GMAC1、MDIO1、六组 RGMII/MDIO pinctrl、PHY reset GPIO、电源、MMC、UART、I²C、EHCI/OHCI 和 USB2 PHY。

B 的等效 USB3 DWC3 控制器使用不同节点结构：父节点 `usbdrd30`，子节点 `usbdrd_dwc3`，寄存器基址仍为 `0xfcc00000`。因此最小适配方案是：
1. 在 B 的板级 DTS 中将原 `&usb_host0_xhci` host 配置映射到 `&usbdrd_dwc3`；
2. 显式启用父节点 `&usbdrd30`；
3. 保留 `dr_mode="host"`，并保留原板级 DTS 对 USB2 PHY host/OTG、EHCI/OHCI 的启用；
4. 将 Panther DTS 加入 B 的 Rockchip DTS Makefile。

这是源码结构映射，尚未由 dtc/内核 DTB 构建验证。最终一次构建必须确认父子节点、PHY phandle、USB host 功能和 DTB 生成全部通过。

### 3.3 后续 BSP Panther DTS 参考，不直接盲目复制

后续 `ophub/linux-6.1.y-rockchip@c2f148dece4b67ebd30aefad1bdd1990f41e5633` 已有 Panther DTS（blob `d517c99841cf9d724a61cd31acf9437acbb131e6`）。其 GMAC1 block 与通用 6.1.134 Panther DTS 在去除注释/空白后完全相同：assigned clocks/parents、RGMII、PHY supply、pinctrl、reset GPIO/delay、TX/RX delay 和 PHY handle 均一致。

但这份后续 BSP DTS 只启用 EHCI/OHCI 与 USB2 PHY，没有启用 USB3 DWC3 host。因此它可作为 BSP 标签兼容性参考，不应直接替代 N8-9 原始板级 DTS；否则会无意中改变 USB3 Host 测试范围。

### 3.4 N8-9 两样本共用的板级测试范围

为保持测试变量一致，两个样本均应使用相同测试范围：
- GMAC1/RGMII/RTL8211F：启用；
- eMMC、TF/SD、USB Host/USB PHY：保留；
- Wi-Fi SDIO host：禁用；
- UART1 Bluetooth child：移除/禁用；
- UART2 console：保留；
- Panther X2 原始 MMC aliases 不变，继续遵守已确认的 mmc0=TF、mmc1=eMMC、mmc2=SDIO 对应关系。

B 样本只额外需要 SoC 节点命名适配和 Panther DTB Makefile 条目；不得借机改 GMAC timing、PHY reset、RGMII delay 或 MAC/PHY 其他属性。

## 4. 构建流程与补丁栈

静态审查 Ophub kernel compile script 后确认：
- 默认 `auto_patch=false`；官方 RK35xx workflow 未覆盖该值，因此默认不应用额外 common/dedicated kernel patch queue。
- 脚本从选定的 `kernel-config/release/{flavor}/config-6.1` 复制完整配置模板到 `.config`，随后构建 Image/modules/dtbs。
- 官方 workflow/action 存在动态依赖：kernel source 默认追踪分支 HEAD，配置仓库取 `main`，编译 Action 使用 `@main`，上传 Action 也使用 `@main`。不能直接照搬作为 N8-9 的可追溯构建流程。

N8-9 自有 workflow 应固定：
1. 两个源码 commit SHA；
2. 两个 config blob / 所属 config repo commit；
3. GCC/toolchain 精确版本；
4. build scripts / Actions 的 commit SHA；
5. Panther DTS 适配 patch SHA；
6. U-Boot/SPL、rootfs/initramfs、打包脚本及 bootargs。

源代码本身包含完整 BSP vendor tree，不需要额外导入另一份 Rockchip patch queue。N8-9 唯一必要的内核树改动是 B 样本 Panther DTS/Makefile 适配，以及两样本共同的测试范围调整。

## 5. 当前判断与未完成项

### 已验证（静态）

- 6.1.134 与 6.1.99 候选源码树和版本字段已固定。
- 两份历史配置来自同一配置仓库提交，网络主链和必要存储/USB 配置存在。
- B 的 SoC/pinctrl 依赖可以解析 Panther DTS 的全部引用，除一个需要按 BSP USB 节点名映射的 DWC3 host 节点。
- GMAC1 板级配置在通用 DTS 与后续 BSP Panther DTS 中保持一致。
- 官方默认构建流程不自动应用额外 patch stack。

### 尚未验证

- B 适配后的 DTS 是否能在 6.1.99 源码树成功编译为 DTB。
- 两份配置在各自源码树运行 `make olddefconfig` 后，网络关键项是否完全保留。
- 两个 kernel Image、modules、DTB 是否均可完整构建。
- U-Boot/SPL、rootfs/initramfs、Etcher raw image 的共用性与最终打包可行性。
- 实机启动和网络结果。

## 6. 下一步

1. 将上述 DTS 映射形成最小、可审查的 B 专用 patch；同时定义 A/B 共用 Wi-Fi/BT 排除调整。
2. 审核工具链与最终配置归一化策略，冻结所有输入 SHA。
3. 输入冻结后每个版本只做一次完整构建，失败时从失败步骤恢复，不做无意义全量重建。
4. 每个样本最终交付独立 Etcher raw image、manifest、完整日志和 SHA-256。
5. 用户使用 SU08G TF 卡逐个实机测试；不写 eMMC、不修改常驻系统。
