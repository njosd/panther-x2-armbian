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

### 3.3 USB3 节点：找到 Panther X2 USB2-only 的专项旁证

此前逐节点核对已经确认：A 的 `usb_host0_xhci` 位于 `0xfcc00000`，B 将该地址节点拆成 OTG0 `usbdrd_dwc3`；B 另有 OTG1 `usbhost_dwc3` 位于 `0xfd000000`。不能按地址/名称将它们互相替换。

进一步检索仓库既有资料，找到 2026-07-15 的 Panther X2 RK3566 BSP 构建实录（2026-07-17 更新）：作者明确记录“Panther X2 没有 USB3.0 口，唯一 USB 为 2.0”，并在从通用 DTS 移植到 Rockchip BSP 时删除 `&usb_host0_xhci { dr_mode = "host"; status = "okay"; };`。来源：https://lxnchan.cn/rockchip-mpp-kernel.html（§4 编译步骤第 4 项）。该文章使用同型号 Panther X2，并报告其 BSP 6.1.118 系统启动及 MPP 测试；但 USB 端口速率仍是第三方实测/记录，不是 Panther X2 原理图或本项目用户对接口速率的直接确认。

证据边界：本项目既有 `BOOT-DEPENDENCY-AUDIT.md §14.1` 记录用户确认机身只有一个外露 USB 接口，但当时接口速率仍标为未知。因此当前可将“USB2-only、删除继承的 USB3 xHCI 板级启用片段”作为有较强旁证的适配方向，不能把它升级为原理图级已验证事实。无论如何，不应将该节点映射到 BSP OTG0/OTG1 来假造 USB3 Host 能力。

**处理方向：** A/B 的 Panther DTS 均应评估移除继承的 `usb_host0_xhci` host override；B 不增加 `usbdrd_dwc3` 或 `usbhost_dwc3` 的启用。保留 USB2 EHCI/OHCI 和 USB2 PHY 路径，但其 provider 对应关系还需单独审计（见下节）。

### 3.4 USB2 PHY 对应关系：历史基线与共同风险

A 的 Panther DTS 启用 `usb_host0_ehci`、`usb_host0_ohci`、`usb2phy0`、`usb2phy0_host` 和 `usb2phy0_otg`。但 A/B 共同的 SoC 基础 DTSI 中，`usb_host0_ehci` 与 `usb_host0_ohci` 的 `phys` 指向 `u2phy1_otg`，clocks 也引用 `usb2phy1`；Panther 板级 DTS 没有显式启用 `usb2phy1` / `u2phy1_otg`。同一引用关系也存在于 6.1.65 黄金源码快照 `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`，不是 6.1.99 BSP 新引入的差异。

原始 Panther DTS 历史进一步确认：
- `afaa1a194f812e30a9faedd88d6c09e7a49d909a`（2023-07-07）首次添加 Panther X2 DTS；
- `80101d21c55ec1c87a00a52a0c3e137a37ac7a80`（2023-07-11，父提交 `bee0b2d744dac879fb8fce0d1be01b73205cfaf0`）提交说明为“Modify usb mode to host”，明确新增/启用 `usb_host0_xhci`、`usb_host0_ohci`、`usb_host0_ehci`，并启用 `usb2phy0`、`usb2phy0_host`、`usb2phy0_otg`。
- 该历史提交证明原始板级 DTS 的配置意图，但没有证明 PHY provider 与 PCB 走线的真实对应，也没有证明 USB2 host 实机功能。

因此，EHCI/OHCI 与 PHY provider 的表面不一致是跨 6.1.65、6.1.134、6.1.99 的共同历史风险，不是本次 general→BSP 分界的单独变量。N8-9 不应为修复 USB 而只改动 B，污染网络 A/B 对照；两样本应尽可能继承同一 USB2 配置，并将 provider/实机 USB 枚举作为独立未验证项记录。只有在必要时才另立 USB 专项，不在本轮擅自更改 PHY phandle。

这不等于已证明 EHCI/OHCI 在实机必然 probe 失败。最终 DTB 构建仍应检查合并后的 `phys`、`clocks`、`status`；实机 USB Host 功能目前未验证。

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

## 5. 当前结论

### 已确认（静态）
1. A/B 源码候选及 commit 已识别。
2. 两份匹配时期的配置模板已找到，均启用 STMMAC、Rockchip DWMAC 和 RTL8211F PHY 驱动。
3. B 的 SoC/pinctrl 标签可解析 Panther DTS 83 个 phandle 中的 82 个；唯一未解析项是 USB3 `usb_host0_xhci`。同型号第三方 BSP 构建实录称 Panther X2 只有 USB2.0，并删除该继承的 xHCI override；这是强旁证，但尚非原理图级确认。
4. A/B 的 USB2 EHCI/OHCI 节点 `phys`/clock 指向 `usb2phy1`，而 Panther 板级 overlay 启用 `usb2phy0`/`u2phy0_*`；该关系也存在于 6.1.65 黄金源码，是跨版本共同历史风险，不应只修改 B 来污染网络 A/B 对照。
5. B 不应使用缺少显式 RTL8211F PHY 配置的原始 `rockchip_linux_defconfig`。

### 未验证 / 阻塞
- 第三方 USB2-only 硬件说明的原理图级确认；
- USB2 EHCI/OHCI 与 PHY provider 的实际硬件映射/运行可用性；
- B Panther DTS patch（移除未解析 xHCI overlay）和 dtc/DTB 编译；
- A/B `olddefconfig` 归一化结果；
- 完整 patch stack、toolchain、workflow、U-Boot/SPL、rootfs/initramfs 的固定输入；
- Image/modules/DTB 构建和 Etcher raw image 打包；
- 实机启动与网络结果。

### 下一步
1. 只读整理原始 Panther DTS USB host 变更、6.1.65 黄金树与 A/B SoC DTSI 的共通关系；将 USB2 provider 风险留作共同未验证项，不在本轮单边修补。
2. 冻结 A/B patch stack、toolchain、workflow、启动链及 rootfs 输入。
3. 在任何构建前生成完整 manifest，并定义配置归一化核验项。
4. 输入冻结后，按授权每个版本只构建一次 Etcher raw image；失败从失败步骤恢复。

当前未构建、未写 TF、未访问 Panther 实机、未触碰 eMMC 或 SN64G；SU08G 仍为指定测试介质。
