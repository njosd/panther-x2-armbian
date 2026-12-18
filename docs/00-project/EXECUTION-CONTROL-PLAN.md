# Panther X2 NB / NC 构建与分段验证执行控制计划

状态：ACTIVE  
更新日期：2026-12-18  
权威性：本文件是 NB / NC 工作分工、阶段顺序和本项目后续实施的唯一执行主线。其他计划、报告和 README 必须与本文件一致；冲突时以本文件为准。

## 1. 项目目标与职责边界

### NB — Linux 6.1.y 基础软件包原生构建与验证

NB 的唯一目标是完成 Panther X2 的 Linux 6.1.y 基础软件包 Armbian 原生构建与打包验证。

范围：
- 固定 Armbian Build Framework、Linux 6.1.y 源码及构建工具身份。
- 应用 Panther X2 基础配置、DTS 和必要平台补丁。
- 使用 Armbian 原生 Kernel 构建、Headers / Modules 构建及 Debian 软件包打包机制。
- 验证 Kernel Image、Headers、DTB、内核模块及其 Debian 软件包。
- 输出可复用的构建身份、ABI 材料、provenance、校验和及验证证据。

NB 不负责 RKNPU 驱动集成，不承担 NC 最终交付职责。现有 `.github/workflows/build-panther-x2-nb.yml` 和 `scripts/panther-x2-nb/` 是 NB 当前实现及后续可复用的基础能力；不能因此把 NB 定义成 NC 的内部阶段或正式用户入口。

### NC — 基础软件包 + NPU 驱动集成与交付

NC 在 NB 已验证的基础软件包构建能力之上，完成 NPU 驱动集成和正式交付：
- 复用 NB 已验证的 Armbian 构建环境、板级配置、源码解析、补丁管理和基础软件包构建能力。
- 在同一套固定 Armbian 构建体系内集成 RKNPU 驱动、平台 DTS/DTBO 和必要补丁。
- 使用与目标 Kernel 完全匹配的源码、最终配置、Module.symvers、Headers、工具链和 ABI 身份构建 RKNPU 模块。
- 通过 Armbian 原生打包机制生成基础软件包和 NPU Debian 包；支持整体交付或分包交付。
- 维护 Kernel、Headers、Module.symvers、RKNPU 模块、DTBO、NPU 包之间一致且可追溯的构建身份。
- RKNN Runtime 是独立用户态组件，单独管理版本、来源、兼容性和许可，不与 RKNPU 内核驱动混为一谈。

NC 不另起一套内核或系统打包体系，也不要求先由用户独立运行 NB 再运行 NC。NB 与 NC 是职责不同的构建目标：NB 建立基础软件包基线，NC 消费并扩展这套已验证能力。

## 2. NC 内部 S1–S4 原生构建流水线

**S1–S4 是 NC 正式构建主链路内部的底层阶段，必须由 NC 唯一正式入口编排；L1–L4 则是 NC 功能验收关卡。两组阶段属于不同维度，不可互相替代，也不得拆成两套独立 Workflow。**

S1–S4 按固定 Armbian Framework 的真实 `compile_kernel()` 生命周期划分。当前依据已明确前三个阶段的边界；S4 的阶段名/精确停止点在此前讨论和当前仓库中没有找到明确的既定定义，因此以下将其记录为**按原生生命周期归纳的实施边界**，不得误称为此前已单独确认的命名：

| 阶段 | NC 内部职责 | Armbian 原生生命周期 / 产物边界 | 当前证据状态 |
|---|---|---|---|
| **S1 — Source Prepare** | 固定 Framework、Kernel repo/commit；准备源码 Git 元数据和精确源码工作树；生成可跨 Job 恢复的源码快照 | `kernel_prepare_git`；输出精确源码身份、完整目标 commit 对象及可验证快照 | **VERIFIED**：真实 Panther 6.1.194 源码 S1，Run #50240498282 |
| **S2 — Patch Prepare** | 从 S1 快照恢复；按 Armbian 原生顺序注入 extra sources、执行清理语义、应用 Panther/NC patch stack；导出补丁后源码快照 | `kernel_copy_extra_sources` → `kernel_maybe_clean` → `kernel_main_patching`；输出补丁后源码树及 patch/input manifest | **PENDING**：真实源码 Hook 和 patch apply 尚未运行 |
| **S3 — Toolchain & Config** | 从 S2 补丁后快照恢复；确定工具链、架构/编译参数，执行 Armbian 内核配置；导出最终 `.config` 和配置身份 | `kernel_determine_toolchain`、`kernel_config`；输出工具链身份、最终配置及其 Hash | **PENDING**：尚无 NC S3 实际阶段产物验收 |
| **S4 — Native Kernel Build & ABI Export** | 从 S3 已验证输入恢复，在同一 Armbian 构建树内执行原生内核/DTB/模块构建和基础内核包产出；导出与该次构建严格对应的 ABI/平台材料，供 NC-L2/L3/L4 消费 | 以固定 Framework 的 `compile_kernel()` 原生编译与打包生命周期为边界；输出 kernel release、Image、DTB、模块/Headers、最终 `.config`、`Module.symvers`、工具链及 provenance。具体 hook 停止点和打包回调顺序须在实现前按固定 Framework 源码逐项锁定 | **STATIC_REVIEWED / NOT_RUN**：固定 Framework 的连续 build/install/package 生命周期已静态核实；NC S4 实际实现、Hook 执行、ABI 导出及跨 Job Artifact 尚未验证 |

### 固定 Armbian Framework 的 S4 生命周期核实（commit 3f3849bf50bfadff94d0d488eb968bdaf970dc72）

本轮已只读核查该固定 Framework 的以下源码：
- lib/functions/compilation/kernel.sh
- lib/functions/compilation/kernel-make.sh
- lib/functions/compilation/kernel-config.sh
- lib/functions/compilation/kernel-debs.sh
- lib/functions/artifacts/artifact-kernel.sh

核实到的关键执行顺序：

1. artifact_kernel_prepare_version() 先计算内核 artifact 身份、输入摘要和包映射；随后 artifact_kernel_build_from_sources() 调用 compile_kernel()。因此 NPU 外部输入必须在 artifact version 阶段进入版本组成，不能等到 package hook 才计算。
2. compile_kernel() 顺序为：准备 bare Git/ORAS 源 → kernel_prepare_git → kernel_copy_extra_sources → kernel_maybe_clean → kernel_main_patching →（PATCH_ONLY / CREATE_PATCHES 可提前返回）→ kernel_determine_toolchain → kernel_config →（DTS_VALIDATE / kernel-config CLI 可提前返回）→ kernel_prepare_build_and_package。
3. 正常构建时，kernel_prepare_build_and_package() 创建临时 kernel_dest_install_dir，调用 kernel_build()，随后紧接调用 kernel_package()，最后才 done_with_temp_dir() 清理临时安装目录。
4. kernel_build() 在同一 kernel worktree 中执行构建目标（默认 all 加 Image 类型），再执行安装目标（install、modules_install、headers_install，以及启用时 dtbs_install）。这是内核/DTB/模块/Headers 安装材料产生的实际边界。
5. kernel_package() 随后调用 prepare_kernel_packaging_debs()。基础 Image、DTB、Headers、libc-dev 包均在这里生成；Headers callback 从实际 kernel worktree 复制 .config，并将 Module.symvers、include、scripts 等文件纳入 headers 包。pre_package_kernel_headers 在 headers 暂存目录已建立后调用，可用于同次构建的附加包生成/处理。
6. artifact_kernel_extra_packages 在 artifact package map 构建时登记额外包名；其文档要求对应包必须在 kernel packaging 期间通过 create_kernel_deb() 生成，并且其输入必须改变 artifact version。

#### S4 的正确实现边界与限制

- S4 是一个原生连续阶段：Kernel Build/Install + Kernel Debian Packaging + ABI/Provenance Export。它不能只把 make 成功当作完成；必须包含同一次构建的基础包生成和所需 ABI 材料校验。
- 固定 Framework 没有在 kernel_build() 与 kernel_package() 之间提供现成的、可跨 Job 截断并自动保留 kernel_dest_install_dir 的阶段接口。临时安装目录会在打包后清理。因此 NC 不得把 build/install 和 package 拆成两个独立 Job，却只传 kernel worktree；若要跨 Job 分割，必须先设计并验证对临时安装树、打包输入及 provenance 的完整持久化契约。
- 当前更稳妥的 NC 设计是：S4 在单个构建 Job 内连续完成原生 build/install/package；在受控的 Armbian hook / package callback 中导出附加 ABI manifest，并在阶段结束前验证/归档必要文件。跨 Job 复用以 S4 最终 Artifact 为边界，而不是复用 Runner 临时目录。
- S4 最终至少应验证并导出：kernel release/version、Framework commit、Kernel commit、最终 .config、Module.symvers、Headers 包（或等价完整构建头文件材料）、Image、DTB、模块包、工具链身份、Armbian artifact version、各包 SHA-256 和 Stage Manifest。对外提供的 Module.symvers 必须来自本次 kernel worktree，且与 headers / release 一致。
- Headers package callback 的 pre_package_kernel_headers 发生在 headers 暂存目录准备期间，适合构建/登记依赖同次内核构建树的 NPU 附加包；但它本身不替代 artifact 输入哈希，也不代表 NPU 包已经通过完整生命周期验收。
- PATCH_ONLY、CREATE_PATCHES、DTS_VALIDATE、kernel-config 是 Framework 自身的提前返回模式，不应直接等同 NC 的 S1–S4 阶段 API。NC 阶段截断必须由自己的编排/产物契约实现，并保持与 Armbian 生命周期兼容。
- 状态：STATIC_REVIEWED。 本轮仅完成固定 Framework 源码审查；没有运行 NC S4、没有构建内核/DEB，也没有验证 hook 实际执行或 Artifact 导出。

### S1–S4 的阶段契约

- 每阶段均有独立的输入身份、父阶段产物 ID、输出 Hash、Artifact ID、Producer Run/Attempt、日志和 Stage Manifest。
- S2/S3/S4 必须从对应的前一阶段不可变快照恢复；不得依赖 Runner 残留工作目录。
- 真实 S1/S2 已通过的源码快照不得因 NC 编排而重跑；后续只补做 S2 的 patch 后快照，以及 S3/S4 尚缺的实际阶段。
- 阶段可独立执行/截断；只有输入 Hash、Framework/Kernel commit、工具链和产物校验均匹配时才允许复用。
- 输入变化只使受影响阶段及其下游失效；失败阶段不得污染或覆盖已验证的上游快照。
- 不得通过调用完整 `compile_kernel()` 后提前忽略结果来伪装 S1/S2/S3 的阶段执行；每个停止点必须对应真实生命周期边界和真实产物。
- S4 的内核/DTB/基础包必须来自同一次 Armbian 原生构建；RKNPU 模块和 NPU Debian 包不得使用另一轮同版本内核、外部 headers 或不匹配的 `Module.symvers`。

**关系说明：** S1–S4 负责把输入变成可复用、身份完整的原生构建产物；NC-L1–L4 负责验证 NPU 输入、模块 ABI、Panther 平台集成和 NPU 包交付。L1 可审查 S1/S2 的输入身份，L2 消费 S4 ABI 材料，L3 消费 S2/S4 的源码与 DTB 材料，L4 消费 S4 基础产物及 L2/L3 已验收的 NPU 产物。它们不是 S1→L1、S2→L2 的一一映射。

## 2. L1–L4 分段验证模型

L1–L4 是 NC 构建流程中的验证关卡，不是四套独立 Workflow，也不是每一层都重新执行完整构建。核心目的是阶段产物可复用、失败后从受影响阶段恢复，避免重复源码准备、内核编译和打包。

- **L1 — 源码与静态审查：** 锁定并审查驱动源码、补丁、DTS/DTBO、构建脚本、输入清单及依赖关系。
- **L2 — 目标内核驱动编译：** 使用目标 Kernel 精确匹配的构建树、配置、Module.symvers、Headers 和工具链，完成 RKNPU 外部模块编译及 modpost，并核对 ELF、架构、vermagic。
- **L3 — Panther X2 平台集成：** 在同一构建身份下验证 Panther DTS/DTBO、有序叠加、资源关系、IOMMU、时钟、电源、OPP/Devfreq 和 Extension 接入。
- **L4 — Armbian 原生软件包与交付：** 使用 Armbian 原生打包机制生成并检查 Kernel / Headers / Modules / NPU Debian 包，验证依赖、文件清单、安装脚本及适用的升级/卸载/回退行为，并完成 separate / bundle 交付组织。

各阶段必须保存：
- 精确输入身份及输入 Hash；
- 可复用的阶段输出及输出 Hash；
- Framework / Kernel / Driver commit、配置、工具链和 ABI 身份；
- 日志、验证报告和产物索引；
- 阶段状态及失败边界。

### 阶段复用与失效规则

1. 后一阶段消费前一阶段已验证的产物，不重新构建未变化的输入。
2. 输入 Hash、构建身份和工具链均未变化且产物可复核时，允许复用已有阶段结果。
3. 某输入变化时，只使依赖该输入的阶段及其下游失效；不得无差别清空全部成果。
4. 每个阶段支持独立执行和受控截断；各阶段仍属于同一套 NC 构建实现，不拆成四套长期平行 Workflow。
5. 缓存键必须覆盖所有影响产物正确性的输入；缓存命中必须能证明产物与本次输入身份一致。
6. 任何阶段失败，只修复失败阶段及其受影响下游；不重复已通过且输入未变化的上游工作。

## 3. 当前阶段与执行顺序

### 阶段 NB — 基础软件包构建基线（CLOSED / VERIFIED）

NB 已结项，不再列为当前待办阶段。NB #44 / Linux 6.1.194 已完成 Armbian 原生构建与打包，并完成 TF 启动、写入 eMMC、拔除 TF 后独立从 eMMC 启动及基础系统/有线网络实机验收。该结果构成 NC 后续工作的已验证基础系统基线。

结项依据：
- Actions Run `49060568694`，Job `150911372149`；Etcher Artifact `16656182204`，Audit Artifact `16656685525`，DEB Artifact `16656840085`。
- Framework `3f3849bf50bfadff94d0d488eb968bdaf970dc72`；Kernel `617de09a01778f2dd32faab2a3dc2630bded7eeb`；release `6.1.194-legacy-rockchip64`。
- 镜像 SHA256：`37ad5ed4d24784a01678193fee3072b20e612a5e60f3a94fb1310810e7fa742a`。
- 已在 eMMC 独立启动，确认 Panther X2/RK3566、约 4 GiB RAM、ext4 根分区、eth0 IPv4/默认路由及网关连通；详细记录见 `docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md`。

NB 的结项不代表 NC 的 RKNPU 集成、NPU Debian 包、RKNN Runtime 或设备端推理已完成；这些属于 NC 或后续独立验证范围。除非出现明确的新输入变更或可复核的新失败证据，不重开 NB、不重复构建或实机基础验收。

### NC 内部构建流水线 S1–S4 与验收关卡 L1–L4 的执行关系

NC 正式入口必须先按所选阶段驱动 S1–S4 原生构建流水线，再由 L1–L4 对对应产物执行验收。S1/S2 已有真实源码 S1/S2 证据可复用；但 S2 的实际 patch apply、S3、S4 均未完成，因此当前不得把 NC-L1 简化为独立静态审查 Workflow，也不得跳过底层流水线设计。

在 NC 实现中，L1 输入审查应锁定 S1/S2 所消费的源码、补丁、DTS/DTBO、Extension、包控制文件、工具链和 Hash；L2 必须消费 S4 导出的同次构建 ABI 材料；L3 使用同次源码/DTB 构建身份；L4 使用同次 Armbian 原生基础产物并生成 NPU Debian 包。阶段选择、截断、Artifact 复用和失效规则由一个 NC 入口统一控制。

### 阶段 NC-L1 — NPU 集成输入审查

锁定 NC 使用的 RKNPU 源码 pin、补丁 series、三层 DTBO 输入及顺序、Extension、包控制文件、工具链和 hash 清单。区分平台生产 pin 与驱动 PR 候选 commit，不得混用。

### 阶段 NC-L2 — RKNPU 目标内核编译

消费 NB 对应构建身份的可复用 Kernel / Headers / Module.symvers 等材料，编译 RKNPU 模块并执行 modpost、ELF 和 vermagic 检查。不得仅凭相同 Kernel 版本号认定 ABI 匹配。

### 阶段 NC-L3 — Panther X2 平台集成

消费 L1/L2 已验证输入，验证平台 DTS/DTBO 顺序和结构、资源关系及 Extension 集成。对输入未变化且证据可复核的既有结果可引用，不重复编译。

### 阶段 NC-L4 — Armbian 原生包与交付

通过 Armbian 原生包机制生成匹配的 NPU Debian 包及基础包交付物；完成包内容、依赖、安装脚本和适用生命周期检查。支持：
- 分包：基础软件包/系统产物与 NPU 包分别发布；
- 整体：将已验证的独立产物封装为一个交付单元，内部仍保持可独立识别和维护。

整体封装不得重新构建内核、模块或 Debian 包。

### 阶段 H — 实机验收

仅在 NB / NC 所需软件层验证完成后制定单独实机计划。刷写、安装、模块加载、Overlay 应用、启动配置变更和服务变更均需另行明确授权。CI 成功不构成设备操作授权。

## 4. 当前实现与证据边界

- NB 当前实现：`.github/workflows/build-panther-x2-nb.yml` 及 `scripts/panther-x2-nb/`。其定位为基础构建实现，不是 NC 正式入口。
- 固定 Armbian Framework：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- 已有真实 Kernel 源码 S1/S2 跨 Runner 验证、Armbian Hook 生命周期静态审查、Patch 输入闭包和 Artifact Hash 研究：按原报告复用，不重跑相同输入的研究。
- 已有 NB #44 / Linux 6.1.194 模块、三层 DTBO 和 base DTB 组合证据，以及 NPU package callback harness 证据；这些不等于 NC 正式 Armbian 全流程、最终 NPU deb 和交付闭环通过。
- NPU 生产源码 pin：`8be8d4ad3885b0480a5aae4619392fff89230698`。
- PR #3 候选 HEAD `c8209d42f7d35ffda13980ac871acce70d01db3c` 属于驱动 PR 审查候选，不得自动替代生产 pin。
- 现有独立 PR #3 L2 Workflow 及其运行记录仅为历史/辅助验证材料，不是 NC-L2 的最终生产实现，也不应成为当前唯一执行主线。
- NPU 开启路径当前仍有 fail-closed 保护；不得宣称 NC NPU-enabled Armbian 构建或完整交付已通过。
- RKNN Runtime、BL31/SCMI 固件和设备端推理能力分别管理；不得推断它们已随 NPU 驱动包交付或验证。

## 5. 当前唯一执行任务

当前阶段：**NC 内部 S1–S4 / L1–L4 统一流水线架构收敛（不触发构建）。**

NB #44 / Linux 6.1.194 基础软件包原生构建、打包和 eMMC 实机基础验收已结项（CLOSED / VERIFIED），不再安排 NB 审计、补验或重建。

当前唯一任务：依据研究报告第 16 节，落实 NC S2 的离线 fail-closed 前置契约。固定 Framework 的 CLI identity resolver 在 `KERNELBRANCH=commit:<sha>` 时可不查 Git remote，但默认仍会 HTTP 获取 Makefile；因此必须使用 `KERNEL_SKIP_MAKEFILE_VERSION=yes` 并在 manifest 固定 6.1.194/6.1。worktree checkout 必须设置 `OFFLINE_WORK=yes`，并在 CLI 前验证 S1 bare-tree marker、精确 commit 和对象闭包，缺失即 STOP，防止 Framework fetch/ORAS 网络回退。`kernel-patches-to-git` 仍是 S2 原生 patch-only 候选；完整 CLI（含 host bootstrap）离线行为、patch commits 导出及跨 Runner 恢复仍 NOT_RUN。S1 不重跑；NC 单一入口统一路由 S1–S4/L1–L4；不触发 Actions，生产 NPU guard 保持 fail-closed。

本轮文档统一涉及的权威文件包括：本执行计划、NC 输出模型、CI 验证标准、项目 C 架构、NPU 包状态、PR #3 辅助验证说明、仓库协同说明、项目 README/索引及历史实现快照。后续新文档必须引用本计划，不再复制一套优先级。

## 6. 执行纪律

- 每轮先读取本文件和当前阶段记录，只推进当前唯一任务。
- 不擅自增加前置条件、改变路线、跳阶段或扩大范围。
- 新发现的问题先归类记录，不自动变成新主线。
- 只读审查可在任务范围内执行；仓库修改前说明文件与目的，修改后逐文件回读。
- 不擅自触发 Actions、运行编译、合并 PR 或执行实机操作。
- 不重复输入未变化且已有可复核证据的测试。
- 有实质结果及时同步仓库；状态、证据、Hash 和提交记录保持一致。
- 任何计划调整先说明原因、影响和最小方案，等待用户决定。
- 用户说“继续”表示继续当前阶段下一项任务，不代表授权跳阶段或扩大范围。

每轮结束固定汇报：当前阶段、本轮完成、验证状态、仓库提交 SHA 与回读结果、阻塞、唯一下一步。

## 7. 状态术语

- **VERIFIED**：有精确输入对应的可复核实际结果。
- **STATIC_REVIEWED**：静态审查确认，不代表实际构建或运行。
- **FAILED**：实际验证失败，标明失败阶段及原因。
- **PENDING**：尚待执行或补充证据。
- **NOT_RUN**：本轮或本阶段未执行。
- **N/A**：不适用并说明理由。

不得用“整体通过”掩盖任何未通过或未执行的阶段。
