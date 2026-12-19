# Panther X2 项目 C：实施架构与执行计划

更新日期：2026-12-13  
状态：**历史架构文档（2026-12-19 标记）。** NB #44 已 CLOSED；NC 已建立独立 Armbian 原生 Workflow、scripts/tests 命名空间，当前回归通过但完整 6.1.195 构建尚未完成。

本文保留 2026-12-13 时点的架构设计和历史讨论，不再是当前执行权威。若与 `docs/00-project/EXECUTION-CONTROL-PLAN.md` 或 `docs/architecture/PANTHER-X2-NB-NC-REPOSITORY-BOUNDARY-MIGRATION-20261219.md` 冲突，以这两份当前文档为准。尤其不得将本文旧有的“NC 在 NB 已验证产物之上构建”解释为 NC 依赖 NB Artifact。

## 1. 总体架构决策

采用“**NB 原生基础软件包构建验证 + NC 集成 RKNPU 并通过 Armbian 原生机制打包 + RGA 使用内核原生驱动**”的分层方式。

- **NB 是独立基础软件包构建与验证目标。** 使用固定 Armbian 构建框架、Panther X2 板级配置和原生 Kernel / Headers / DTB / Modules Debian 打包机制建立可复用基线；NB 不负责 RKNPU 集成。
- **RGA 随 NB 内核模块提供。** 使用目标 Linux 内核树已有的 Rockchip RGA V4L2 mem2mem 驱动（`CONFIG_VIDEO_ROCKCHIP_RGA=m`），不引入另一套厂商 RGA 源码，不为 RGA 单独增加未经验证的设备树 Overlay。最终需核实模块确实编译、进入 Armbian 模块 Debian 包并能在目标系统识别；编译成功不等于设备 probe 或图像处理已验证。
- **NC 集成 RKNPU。** NC 在 NB 已验证的基础构建能力上集成 RKNPU 驱动、平台 DTS/DTBO，并通过 Armbian 原生打包机制生成 NPU Debian 包；按 L1–L4 分段验证并支持整体或分包交付。NPU 包必须绑定精确 Kernel ABI 身份，不负责未经授权替换内核、U-Boot 或活动启动配置。
- **RKNN Runtime 与工具链分层。** RKNPU kernel driver、RKNN Runtime、模型/转换工具是不同组件，分别审计和管理。驱动模块能加载不代表 Runtime 可用，更不代表 Immich 能调用 NPU。

该架构旨在让 NB 在验证后安装到 eMMC 长期运行；后续 RKNPU 驱动调试主要通过安装/卸载/替换驱动包完成，避免每轮驱动修改都重新烧录系统。设备端安装和加载仍须遵守项目操作授权约束。

## 2. 构建流程边界

### 2.1 NB 基础软件包构建基线

- 保持 `.github/workflows/build-panther-x2-nb.yml` 作为现有 NB 基础构建实现；它不是 NC 正式入口。
- 保持 Armbian 原生 `./compile.sh build` 生命周期，不另建平行的系统/内核构建器。
- NB 原有板级配置、rootfs、打包、校验、manifest、缓存和 Etcher artifact 机制不作无关改动。
- RGA 只在 NB 内核配置准备阶段启用内核树已有模块，并验证它进入最终内核模块包。
- 不把 RKNPU 实验代码、实验性 DTS Overlay 或 Runtime 混入基础镜像。

### 2.2 RKNPU 独立驱动包流程

独立流程是**驱动模块构建与 Debian 打包流程**，不是第二套内核构建流程，也不是另一个系统镜像流程。

输入应来自对应 NB 构建身份的可复现内核构建材料：
- 精确 Linux 源码仓库、commit 和 kernel release；
- 最终解析后的 `.config`；
- 对应构建生成的 `Module.symvers`；
- 必要时匹配的内核构建目录/headers、工具链和编译参数；
- 固定版本的 RKNPU 源码、兼容补丁及许可证信息。

输出为独立 Debian 包及构建审计资料。包的元数据/安装脚本应检查目标架构、目标 kernel release、模块 `vermagic`，并在适用时检查符号版本/CRC 与内核 ABI。不能只凭“同为 6.1”或相同主版本号认定兼容。

驱动包至少应有：
- 明确的包名、版本、架构、源代码 commit、补丁版本和目标 kernel release；
- `rknpu.ko` 及确实需要的配置文件；
- 安装前兼容性检查；不匹配时拒绝安装，不覆盖或替换系统内核；
- 可审计的安装、卸载、升级和回退行为；
- 构建日志、模块元数据、SHA-256 和来源清单。

默认不在安装时自动改写 U-Boot、基础 DTB、时钟/电压/OPP/IOMMU 配置，也不默认强制加载模块。是否需要额外设备树配置、udev 规则或自动加载，应由源码审计和设备验证证据决定，逐项单独批准。

### 2.3 可复用性与系统升级

可跨系统版本复用的是驱动源码、兼容补丁、打包规则、CI 脚本和测试；已编译的 `.ko/.deb` **不保证**跨内核版本复用。

当 NB 内核升级时：
1. 记录新的源码 commit、kernel release、配置和 ABI 输入；
2. 重新检查 RKNPU 源码的内核 API 兼容性；
3. 使用新内核对应的构建材料重新生成驱动包；
4. 完成模块元数据/符号兼容性检查后，再安排独立安装验证。

未来若内核构建流程能够稳定导出匹配的 headers/build tree、`.config`、`Module.symvers` 和 provenance，可直接供 RKNPU 包流程消费；不应为此复制或重建一套完整内核编译系统。

## 3. RGA 当前实施要求

- 使用 Linux 内核树内置路径：`drivers/media/platform/rockchip/rga/`。
- 配置符号为 `CONFIG_VIDEO_ROCKCHIP_RGA`，目标为模块 `m`。
- 验证前置依赖和 `olddefconfig` 解析结果，防止配置被依赖关系静默关闭。
- 构建后确认生成唯一的 `rockchip-rga.ko`，并检查 `modinfo`、`vermagic`。
- 检查 Armbian 最终模块 Debian 包中包含该模块及其依赖索引。
- 在 Panther X2 上的 probe、设备节点、V4L2 能力和实际图像处理仍属于后续实机验证；未验证前不得称为“RGA 已可用”。

RGA 不是 RKNPU 的一部分。RGA 配置不应依赖 RKNPU overlay 或 RKNPU 模块是否构建成功。

## 4. RKNPU 当前审计与风险边界

已有独立实验记录显示：w568w/rknpu-module 的 0.9.8 候选源码面向 Linux 6.18+，直接用于 NB Linux 6.1.194 时出现内核 API 不兼容编译错误。因此不能把“版本号 0.9.8”视为对 6.1.194 的兼容证明，也不能只关闭 `-Werror` 规避问题。

后续应先比较 Rockchip 官方 0.9.8 驱动包与现有移植版本，核对源码/API、适用 BSP/内核、构建方式和许可证，再决定兼容适配来源。任何 API 适配都需按 6.1 语义正确处理，不能仅做机械替换。

设备树中的 NPU 时钟映射、regulator、OPP、电压/频率、IOMMU/DMA 安全性及热管理仍需单独审计。驱动编译成功、模块加载成功、设备 probe 成功、RKNN Runtime 执行成功是不同验收层级。

## 5. 阶段计划与验收门

### C-ACCEL-1：NB RGA 集成验证
1. 保持 NB 原生 workflow。
2. 在 NB 配置准备阶段启用内核原生 RGA 模块。
3. 运行 NB CI，检查配置断言、模块编译、模块包内容、完整镜像和校验文件。
4. 只有 CI 产物检查通过，才把该 NB 镜像标记为“含 RGA 模块的候选基础镜像”。
5. 后续实机只读确认驱动绑定和设备能力；实际图像处理另设测试，不与构建成功混为一谈。

### C-ACCEL-2：RKNPU 源码审计
1. 获取并核验官方 Rockchip RKNPU 0.9.8 源码包。
2. 与 w568w 0.9.8 port 做源码和 API 差异审计。
3. 确定对 NB 6.1.194 的适配基础、必要补丁和许可证边界。
4. 审计 NPU DTS、时钟、regulator、OPP、IOMMU 及 DMA 依赖。
5. 在源码兼容性有明确结论前，不进入设备安装或运行测试。

### C-ACCEL-3：独立 RKNPU Debian 包生成
1. 设计独立 workflow/脚本，只负责驱动模块构建、检查和 Debian 打包。
2. 优先消费 NB 同一内核构建产生的精确配置、符号表和 provenance；禁止使用仅版本号相同但 ABI 未知的构建目录。
3. 输出独立 `.deb`、SHA-256、来源清单、构建日志和安装/卸载说明。
4. 增加包兼容性拒绝测试、重复构建/来源可追溯检查及卸载回退检查。
5. 驱动包不自动安装进 NB 镜像，不修改 NB 的基础系统安装内容。

### C-ACCEL-4：设备端分层验证（需另行授权）
1. 在确认目标设备、当前内核和回退路径后，单独授权安装驱动包。
2. 依次验证模块加载/卸载、设备 probe、设备节点、运行日志和稳定性。
3. 再单独验证 RKNN Runtime 与模型执行。
4. 最后评估 Immich 具体任务是否能使用该 NPU；不预设人脸识别、机器学习或转码路径必然受益。

## 6. 维护、升级与回退原则

- NB 基础系统与 RKNPU 驱动包独立版本化、独立发布、独立回退。
- 驱动包不得依赖安装时联网编译；目标设备原则上只执行已构建好的包安装。
- 驱动包必须绑定目标内核 ABI；内核升级后旧包应被判定为不兼容，除非经过明确验证。
- 不将驱动卸载等同于系统回滚；保留可重新安装的旧版包和校验值。
- 不自动卸载/停止 Docker、Immich、数据库或其他服务；设备端测试应评估模块使用者和影响范围。
- eMMC 上的 NB 基础系统一旦验收稳定，后续 RKNPU 调试以软件包迭代为主，不反复烧录系统；若涉及内核、DTB、bootloader 或分区变化，则仍需独立评估系统级升级风险。

## 7. 项目安全约束

- 当前工作仍按项目 C 的研究/能力验证授权执行。仓库源码审计和 CI 构建不等于授权设备端安装、加载模块或修改系统。
- 未经明确授权，不在 Panther X2 上安装/卸载软件、不加载/卸载驱动、不修改内核/DTS/U-Boot/网络服务、不写 eMMC/TF。
- 不影响现有 eMMC 系统、服务和存储测试；破坏性操作先确认设备和影响范围。
- 不重复已经完成的测试；优先复核现有 Actions、构建日志、artifact 和源代码证据。
- 所有结论标记为已验证、静态审计、待验证或推测。
- 不把构建成功写成硬件功能通过，也不把模块存在写成应用加速通过。

## 8. 当前状态快照（2026-12-13）

- **NB 基础系统：** NB #42 / Linux 6.1.194 已在 eMMC 启动成功，是现有稳定基线。
- **RGA：** NB 准备脚本已加入内核原生 RGA 模块配置和解析断言；该改动的 CI 构建、最终模块包包含情况及镜像验收仍待确认。不能据此宣称 RGA 已构建通过。
- **RKNPU：** 仍为独立源码审计与包流程设计阶段；此前独立编译尝试在 w568w 0.9.8 对 Linux 6.1.194 的 API 兼容处失败，未产出可安装驱动包。
- **设备端：** 未授权进行 RKNPU 安装/加载测试；不修改现有 eMMC 系统。
- **CI 注意事项：** RGA 脚本改动已触发 NB #43/#44 构建活动；后续应以最终完成的最新 run 和实际 artifact 检查为准，不将排队/运行状态视为成功。NB workflow 的 push path filter 仅包含 workflow、配置、NB 脚本和测试目录，本文档更新本身不触发 NB 构建。

## 9. 相关资料

- 项目主路线：[projects/project-c/README.md](../../projects/project-c/README.md)
- NB workflow：`.github/workflows/build-panther-x2-nb.yml`
- NB 配置准备脚本：`scripts/panther-x2-nb/prepare-armbian-build.sh`
- RKNPU/RGA 独立实验 workflow（历史审计用，不代表 NB 正式主线）：`.github/workflows/build-panther-x2-accel-6.1.194.yml`
- 既有 RKNPU/RGA 审计报告：`docs/reports/2026-12/PANTHER-X2-RKNPU-RGA-6.1.194-AUDIT-20261213.md`
