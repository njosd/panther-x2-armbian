# Panther X2 统一 CI 与验证标准

状态：项目标准（自本文件合并/提交后适用）
适用范围：`panther-x2-armbian` 系统平台仓库、`rknpu-module` 驱动仓库，以及两者之间的构建与集成验证。

## 1. 目标与基本原则

本标准规定 Panther X2 后续源码变更、驱动适配、平台集成和正式构建所使用的统一验证方法。目标是让 PR 验证结果能够逐步复用到 NB/NC 构建及最终 Debian 软件包交付，避免为不同阶段维护互不一致的平行构建体系。

必须遵守以下原则：

1. **优先采用 Armbian 官方构建机制。** 内核、内核头文件和 Debian 内核包应由选定版本的 Armbian Build Framework 负责；板级差异通过受支持的配置、补丁和 Extension Hooks 集成。
2. **使用真实目标内核构建环境。** 外部模块必须针对精确匹配的内核源码、配置、工具链及 `Module.symvers` 使用 Kbuild 编译。不得用不匹配的发行版 headers 或其他内核版本的成功结果替代。
3. **单一实现、分层验证。** PR、NB、NC 尽可能复用同一份驱动源码、Panther X2 DTS/DTBO 和 Extension 实现；验证层级可以按任务选择，不复制出第二套长期维护的打包实现。
4. **验证结论不得越级。** 静态检查、模块编译、平台集成、Debian 包生成和实机运行是不同证据，任何一层通过都不能自动代表更高层通过。
5. **按变更范围执行最小必要验证。** 不重复输入未变化且已有可复核证据的测试；不为无关内核/API 组合修改代码以追求无意义的 CI 全绿。
6. **可复现、可追溯。** 每项成功或失败结果都必须能够关联到精确源码、构建输入和日志。
7. **遵守设备操作授权边界。** CI 和仓库工作不代表获得实机安装、刷写、修改配置或启动服务的授权。任何实机操作仍须另行明确授权。

## 2. 四层验证模型

### L1 — 源码与静态审查

检查内容按变更范围选择：

- 补丁是否针对声明的内核基线，是否重复应用或遗漏必要迁移；
- API、资源获取/释放、错误回滚、锁和引用计数路径；
- DTS/DTBO 节点、phandle、资源地址及依赖关系；
- 构建脚本、Extension Hook 的输入输出及失败处理；
- 变更是否超出当前任务范围。

输出：审查结论、发现的问题及处理状态。静态审查不得标记为运行时验证。

### L2 — 目标内核驱动编译

使用目标内核对应的构建产物和 Kbuild 环境编译外部模块。

最低要求：

- 精确锁定 kernel source commit、目标配置及 kernel release；
- 使用与该内核匹配的 headers/build tree、`.config`、`Module.symvers`；
- 锁定驱动仓库 commit；
- 使用目标构建体系所要求的架构、交叉编译器及必要编译参数；
- 执行模块编译和 modpost；
- 检查模块架构、ELF 类型、vermagic 和必要符号信息；
- 保存完整构建日志及可供复核的模块产物。

允许复用由 Armbian 构建产生且尚未过期、来源可验证的内核构建产物。复用前必须确认其内核源码身份、配置、release、架构及 Kbuild 文件足以支持本次模块构建；仅有一个 headers 文件名或 artifact 名称不构成充分证据。

不得将其他内核分支（例如 edge 内核）上的失败，误判为目标 6.1.y 构建失败；也不得将其他版本上的成功视为目标版本成功。

### L3 — Panther X2 平台集成

通过 Panther X2 的 Armbian 构建配置和 Extension 机制验证平台集成，按变更范围覆盖：

- Base DTS/DTB；
- 有序 DTBO 编译、叠加及结果结构检查；
- NPU 模块与平台资源配置的对应关系；
- IOMMU、时钟、电源、OPP/Devfreq 等本项目实际纳入的板级配置；
- Extension Hook 与 Armbian 构建生命周期的集成；
- 相关产物版本、依赖和缓存身份的一致性。

对未变更的 overlay 或平台组件，可以引用已有的精确版本验证证据，不要求每次无差别重测；但必须确认本次构建确实使用了相同输入和顺序。

L3 通过表示构建集成和静态结构检查通过，不表示设备上的 IOMMU、频率调节或 NPU 推理已经正常工作。

### L4 — Armbian 原生软件包与交付验证

在需要验证正式软件包或发布候选时执行：

- 由 Armbian 原生构建和打包生命周期生成内核及相关 Debian 包；
- Panther 专属 NPU 包通过项目 Extension/Hook 接入，不另行维护与正式构建脱节的手工打包流程；
- 检查包名、版本、架构、依赖关系、文件清单、模块/DTBO 内容及安装脚本；
- 检查安装、升级、卸载及失败回滚逻辑；适用时在隔离的 CI 环境中执行生命周期测试；
- 保存 Debian 包、校验和、构建日志及 provenance/audit 报告。

L4 的完整生命周期验收只在变更涉及打包/安装行为或正式交付候选时作为必需门槛。**它不是所有驱动源码 PR 的默认合并前置条件。** PR 是否需要 L4，应由变更内容和仓库明确的保护规则决定，不得把未来 NC 交付工作提前强加给当前仅涉及驱动源码的 PR。

## 3. NB、NC 与 L1–L4 的对应关系

NB 与 NC 是职责不同的构建目标，不是同一条 workflow 的两个别名：

- **NB：基础软件包基线。** 完成 Linux 6.1.y 的 Armbian 原生 Kernel / Headers / DTB / Modules 构建和 Debian 打包验证，导出可复用构建身份、ABI 材料和 provenance。NB 不承担 RKNPU 驱动集成。
- **NC：NPU 集成与交付。** 在 NB 已验证能力和精确构建材料基础上集成 RKNPU 驱动、平台 DTS/DTBO，并通过 Armbian 原生机制完成包生成和整体/分包交付。

| 工作类型 | 默认验证要求 | 说明 |
|---|---|---|
| NB 基础软件包构建 | 适用的 L1 + Kernel/Headers/DTB/Modules 构建与 Debian 包验收 | 建立可复用基础构建基线；不要求 NPU 验证。 |
| NC-L1 | L1 | 审查驱动源码、补丁、DTS/DTBO、Extension、包输入及 Hash。 |
| NC-L2 | L2 | 使用 NB 对应构建身份的精确 Kbuild / ABI 材料编译 RKNPU 模块并执行 modpost。 |
| NC-L3 | L3 | 验证 Panther X2 平台资源、DTBO 顺序/组合及 Extension 集成。 |
| NC-L4 | L4 | 使用 Armbian 原生机制生成 Debian 包，检查包内容、依赖、生命周期及交付组织。 |
| 实机验收 | 对应软件层完成后另行执行 | 独立阶段，必须取得用户对具体设备操作的明确授权。 |

L1–L4 是同一套 NC 构建实现中的分段关卡，不是四套独立 Workflow。每阶段输出必须带输入/输出 Hash 和构建身份；后阶段复用前阶段成果。输入未变化且证据可复核时不得重复执行；输入变化时只使受影响阶段及其下游失效。NB 的基础构建实现可以被 NC 复用，但 NB workflow 本身不是 NC 的正式入口。

## 4. Armbian 官方流程优先级

优先使用所选 Armbian Build Framework 版本正式支持的：

- 构建配置与用户配置入口；
- 内核源码/配置/补丁机制；
- Extension 及其生命周期 Hooks；
- 内核 headers、模块构建和原生 Debian 包生成流程。

项目自定义脚本只承担 Panther X2 特有的准备、校验或 Extension 集成工作。不得复制 Armbian 的完整内核包生命周期来形成长期平行实现。

如官方接口无法满足某项需求：

1. 先核对当前固定的 Armbian Framework 版本及其真实 Hook 调用链；
2. 说明缺失能力和最小适配点；
3. 将自定义部分限制在 Panther X2 所需范围；
4. 记录为何不能直接使用官方机制，以及后续移除/回归官方机制的条件。

官方文档入口（具体接口以项目锁定的 Framework commit 为准）：

- [Armbian Build Framework](https://docs.armbian.com/Developer-Guide_Build-Preparation/)
- [Armbian Extensions](https://docs.armbian.com/Developer-Guide_Extensions/)
- [Armbian Build Framework 源码](https://github.com/armbian/build)

## 5. 构建身份与证据记录

每次 L2 及以上的 CI 验证至少记录以下适用字段：

| 字段 | 记录要求 |
|---|---|
| Repository / workflow | 仓库、工作流文件、run ID、job ID |
| Armbian Framework | 精确 commit；非 Armbian 构建时注明原因 |
| Kernel source | 仓库及精确 commit |
| Kernel config | 配置文件来源及 SHA256 |
| Kernel build identity | kernel release、架构、headers/build artifact 标识 |
| Module source | 驱动仓库及精确 commit |
| Toolchain | 编译器版本、交叉编译目标及关键构建参数 |
| Platform description | Base DTB/overlay 的版本、顺序和 SHA256 |
| Build outputs | 模块/DTBO/包的文件名、大小和 SHA256 |
| Result | 每个验证层单独标记通过/失败/跳过及原因 |
| Evidence | 日志、报告和 artifact 的可访问位置 |

缓存键必须覆盖所有会影响产物正确性的输入身份。源码 commit、内核配置、工具链或 overlay 内容/顺序变化时，不得错误复用旧缓存。不得仅因 artifact 名称相同就认定其内容相同。

## 6. 结果状态用语

所有报告统一使用以下状态：

- **已验证（Verified）**：有本次精确输入对应的可复核测试结果。
- **静态审查确认（Static review）**：源码或配置检查支持该结论，未证明运行时行为。
- **待验证（Pending）**：尚无足够证据。
- **未执行（Not run）**：本次验证范围未包含该项目。
- **不适用（N/A）**：有明确理由说明该检查不适用。
- **失败（Failed）**：本次对应检查实际失败；必须记录失败阶段和原因，不能把不适用内核分支的失败混入目标基线结果。

不得使用“整体通过”等模糊结论掩盖某一层尚未验证的事实。

## 7. 当前 PR 的适用范围

本标准不追溯要求当前驱动 PR 补齐全部 L1–L4 工作。当前 PR #3 合并准备按其实际变更范围执行：

1. 完成当前 PR HEAD 的 L1 审查；
2. 补齐当前 PR HEAD 针对项目目标 Linux 6.1.y 基线的 L2 编译证据；
3. 仅在当前 PR 变更涉及且缺少精确证据时补充必要的 L3 检查；
4. 不把完整 L4 正式包生命周期、NC 发布构建或 Panther X2 实机验证扩展为当前源码 PR 的默认合并前置条件。

当前具体内核版本、驱动 commit 和 PR 状态应以各仓库实时记录为准，不在本标准中固化易过期的 SHA 或 CI run ID。

## 8. 变更与例外

本标准是后续 Panther X2 验证流程的统一依据。新增工作流、验证脚本或交付流程应引用本标准，不得自行降低相应层级的证据要求。

任何例外必须在对应 PR/构建报告中说明：
- 例外原因；
- 未执行的验证层；
- 对结论的限制；
- 后续补验条件（如有）。

本标准不授权设备部署、刷写、安装软件、修改内核/驱动/网络配置或执行其他实机操作。
