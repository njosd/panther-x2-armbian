# N8-9：6.1.134 / 6.1.99 DTS、配置与构建输入静态审计

- 日期：2026-12-07
- 阶段：N8-9 前置静态审计
- 状态：**STATIC AUDIT PARTIAL / USB3 DTS MAPPING BLOCKS INPUT FREEZE**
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

将 A 的 Panther DTS 与 B 上述定义进行 phandle 标签静态核对，83 个不同的 `&label` 引用中，82 个可解析；唯一未解析标签是 `usb_host0_xhci`。GMAC1、MDIO1、RGMII/MDIO pinctrl、PHY reset GPIO、电源、MMC、UART、I²C、EHCI/OHCI 与 USB2 PHY 标签均存在。此结论只表示标签解析层面，不代表时钟、复位、电源时序或运行行为已经验证。

### 3.3 USB3 节点：发现结构差异，不能直接映射

进一步逐节点核对后，必须修正早先的初步判断：**不能把 `usb_host0_xhci` 直接映射为 `usbdrd_dwc3` 并据此冻结 DTS patch。**

- 通用 A 的 `usb_host0_xhci` 位于 `0xfcc00000`，板级 DTS 将其设置为 `dr_mode = "host"`。
- BSP B 的 `usbdrd30/usbdrd_dwc3` 也位于 `0xfcc00000`，但该子节点默认 `dr_mode = "otg"`，父节点默认 disabled，且其 PHY/属性结构与通用节点不同。
- BSP B 另有 `usbhost30/usbhost_dwc3`，位于 `0xfd000000`，明确为 host 模式，使用 `u2phy0_host` 与 `combphy1_usq`。

因此地址相同不能证明其对应 Panther 的同一物理端口；节点名含 host 也不能代替原理图/板级连接证据。当前缺少 Panther USB3 物理端口到 USB3 controller、USB2 PHY、Combo-PHY 的可靠映射，不能选择 OTG0 或 OTG1 作为替代节点。

**处理决定：** 暂不编写/冻结 USB3 映射 patch。先从仓库已有 Panther 原始 DTS、设备树来源及硬件资料核实物理连接；若资料仍不足，保留该差异并缩小测试镜像的 USB3 声明范围须经用户确认，不能自行改变用户要求保留的 USB Host 功能。USB2 EHCI/OHCI 与 USB2 PHY 标签虽可解析，也不能据此推断 USB3 Host 已兼容。

### 3.4 GMAC 与其余板级范围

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

## 5. 当前结论

### 已确认（静态）
1. A/B 源码候选及 commit 已识别。
2. 两份匹配时期的配置模板已找到，均启用 STMMAC、Rockchip DWMAC 和 RTL8211F PHY 驱动。
3. B 的 SoC/pinctrl 标签可解析 Panther DTS 83 个 phandle 中的 82 个；唯一未解析项是 USB3 `usb_host0_xhci`。
4. BSP USB3 拆分为 OTG0/OTG1 两套不同控制器/PHY 结构；目前没有证据支持直接映射。
5. B 不应使用缺少显式 RTL8211F PHY 配置的原始 `rockchip_linux_defconfig`。

### 未验证 / 阻塞
- Panther USB3 物理端口与 BSP controller/PHY 对应关系；
- B Panther DTS patch 和 dtc/DTB 编译；
- A/B `olddefconfig` 归一化结果；
- 完整 patch stack、toolchain、workflow、U-Boot/SPL、rootfs/initramfs 的固定输入；
- Image/modules/DTB 构建和 Etcher raw image 打包；
- 实机启动与网络结果。

### 下一步
1. 继续只读核对仓库中 Panther USB3 硬件连接/原始设备树证据，不触碰实机寄存器或设备配置。
2. 冻结 A/B patch stack、toolchain、workflow、启动链及 rootfs 输入。
3. 在任何构建前生成完整 manifest，并定义配置归一化核验项。
4. 输入冻结后，按授权每个版本只构建一次 Etcher raw image；失败从失败步骤恢复。

当前未构建、未写 TF、未访问 Panther 实机、未触碰 eMMC 或 SN64G；SU08G 仍为指定测试介质。
