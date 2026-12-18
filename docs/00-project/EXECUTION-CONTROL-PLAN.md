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

当前阶段：**NC-L1 — NPU 集成输入审查。**

NB #44 / Linux 6.1.194 基础软件包原生构建、打包和 eMMC 实机基础验收已结项（CLOSED / VERIFIED）。本计划不再安排 NB 只读审计、补验或重建；NB 既有构建身份与产物作为 NC 的基础基线直接复用。

当前唯一任务：按 NC-L1 范围审查并锁定 RKNPU 驱动源码 pin、补丁 series、DTS/DTBO 输入及顺序、Extension、包控制文件、工具链和 Hash。区分生产 pin 与 PR #3 候选 commit，不得混用。完成输入清单及依赖闭包后，才进入 NC-L2。不得把独立 PR #3 L2 Workflow 当作 NC-L2 主线。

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
