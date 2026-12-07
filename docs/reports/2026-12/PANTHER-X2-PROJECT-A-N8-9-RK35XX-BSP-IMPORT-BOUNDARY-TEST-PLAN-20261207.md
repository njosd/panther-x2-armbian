# Panther X2 Project A：N8-9 RK35xx BSP 首次导入前后版本实机对照计划

- 建立日期：2026-12-07
- 阶段：N8-9
- 状态：**PLANNED / VERSION BOUNDARY NOT YET PINNED**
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
- **待澄清的关键语义：** “2025 年首次导入”指哪个仓库/项目中的首次导入。若用户指的是 Ophub/Armbian RK35xx BSP 集成提交，按该集成事件选相邻版本；若指 Rockchip BSP 源码首次进入上游内核树，则需按对应 kernel upstream commit 选版本。
