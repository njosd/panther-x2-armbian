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

## 3. PR、NB、NC 的统一使用方式

| 工作类型 | 默认验证要求 | 说明 |
|---|---|---|
| 驱动源码 PR | L1 + 目标内核 L2 | 仅当 PR 改动影响平台集成时增加相关 L3；仅当改动涉及包生命周期时增加相关 L4。 |
| Panther 平台/DTS/Extension PR | L1 + 受影响的 L2/L3 | 驱动源码未变且已有精确 L2 证据时可引用，不重复编译。 |
| NB 集成构建 | L1 + 适用的 L2/L3 | 作为日常集成验证，记录使用的源码和平台基线。 |
| NC 正式构建/发布候选 | L1 + L2 + L3 + L4 | 使用与已验证版本一致的源码、Extension 和平台输入；执行正式包及交付审计。 |
| 实机验收 | 在相应软件层通过后另行执行 | 作为独立验证阶段，必须取得用户对具体设备操作的明确授权。 |

NB/NC 是项目构建工作流名称，不应各自维护不同的驱动实现或不同的 NPU 打包逻辑。若构建目的不同，可以使用不同参数和验收门槛，但底层 Extension、模块构建入口和包生成机制应保持一致。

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


## 9. RKNPU 的 Armbian 官方 Extension / Kbuild 生命周期标准

本节规定 Panther X2 Linux 6.1.194 RKNPU 的统一构建入口。接口依据固定的 Armbian Build Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`。不得用滚动分支同名文件替代固定版本源码证据。

### 9.1 官方接入点与实际构建树

- Panther 当前已实现的官方 Extension 接入点是 `pre_package_kernel_headers__panther_x2_npu`。固定 Framework 的 Extension hook 调度会在 headers package 构建阶段调用该 hook。
- 该阶段可直接访问 Armbian 本次构建的 `${kernel_work_dir}`、`.config`、`Module.symvers`、`${ARCHITECTURE}`、`${KERNEL_COMPILER}` 和目标 `${kernel_version_family}`。
- Armbian headers package 本身由该真实 kernel worktree 生成。外部模块构建应直接使用这个 worktree 的 Kbuild 接口，不得把 headers Debian 包解压目录误当成可重新运行完整 `modules_prepare` 的源码树。
- 固定 Framework 的 `create_kernel_deb` 是 Panther 附加 NPU Debian 包应复用的官方打包入口；不得另建一套平行 Debian 打包系统。
- Armbian 的 DKMS Extension 示例（如 `r8125-dkms.sh`）证明 DKMS 是 Framework 支持的可选模块交付机制，但不是本项目必须强制采用的唯一方式。Panther 当前已有同次 kernel worktree + Kbuild + `create_kernel_deb` 集成，优先延续该路径，避免引入不必要的第二套模块构建机制。

以上为固定 Framework 源码和 Panther 现有 Extension 的静态审查结论；不是当前 PR #3 HEAD 的 L2 通过证明。

### 9.2 L2：Armbian 原生 Extension 中的 build-only

L2 必须由固定 Armbian Framework 的原生构建流程触发，并在 `pre_package_kernel_headers` Extension hook 内使用本次 `${kernel_work_dir}` 构建。正式 L2 不使用独立 runner 下载 headers 后重新执行 `modules_prepare` 的旁路。

L2 build-only 的边界：

1. 锁定 RKNPU 驱动精确 commit、Armbian Framework commit、kernel source commit、目标 kernel release、配置、架构及工具链。
2. 在 Extension hook 中获取固定 RKNPU 源码，并校验源码 commit 和三个 overlay DTS blob identity。
3. 使用 `make ARCH=... KDIR="${kernel_work_dir}" CROSS_COMPILE=...`（按 Armbian GCC/Clang 选择对应参数）构建外部模块；模块编译和 modpost 必须使用同次 kernel worktree 的 ABI 输入。
4. 在同一构建入口构建三层 DTBO，并对本次目标 Panther X2 base DTB 按 Base Resource -> IOMMU -> OPP/Devfreq 顺序执行结构验证。
5. 检查 `.ko`、ELF 架构、模块版本、vermagic、必要符号及构建退出状态。
6. 导出 `.ko`、三层 DTBO、合并验证 DTB、完整日志、输入 SHA256、工具链身份及 manifest。
7. **L2 build-only 不执行 `dkms install`，不执行 `dpkg -i`，不安装模块到 rootfs，也不修改启动配置或应用 DTBO。** L2 可以生成临时测试包以验证包回调，但临时包测试不等于正式交付。

L2 的正式验收入口应调用实际 Armbian Extension hook，而不是单独复制一份模块构建逻辑。允许用已有、来源可验证的 Armbian kernel build artifact 做针对性复验，但必须证明其 `.config`、`Module.symvers`、kernel release、架构和 Kbuild 文件与目标构建完全匹配。

### 9.3 L3：平台结构集成

- L3 复用同一个 Extension 构建入口和同一组锁定源码。
- 三层 DTBO 的构建顺序固定为 Base Resource -> IOMMU -> OPP/Devfreq。
- 必须对目标 base DTB 应用全部三层，检查 NPU/IOMMU 节点状态、compatible、IOMMU phandle、OPP phandle、OPP 频率/电压表、禁用的 1 GHz OPP、初始 600 MHz clock rate、供电及 QoS 属性。
- L3 只证明构建和设备树结构一致，不证明 Panther X2 实机 NPU、IOMMU、Devfreq 或推理运行正常。

### 9.4 L4：正式 Debian 包交付

- L4 复用 L2/L3 已构建并验证的模块和 DTBO，不再另行编译出不同输入的产物。
- 使用 Armbian `create_kernel_deb` 和 Extension package callback 生成 Panther NPU Debian package。
- 检查包名、版本、架构、精确 kernel package dependency、模块路径、DTBO 文件顺序、provenance、maintainer scripts。
- 在隔离 CI root 中执行真实 dpkg install/remove 和 depmod 索引验证。
- 包安装不得自动应用 overlay、替换活动 DTB、修改 boot config 或自动加载模块，除非未来另有明确批准的部署设计。
- DKMS 只有在未来明确选择 DKMS 交付方式时才需要纳入 L4；不能把 DKMS 安装作为当前 Panther package 设计的隐含要求。

### 9.5 证据导出

成功路径必须由 Extension/测试脚本主动将产物复制到宿主侧可保留目录，再由 GitHub Actions 上传 artifact。失败诊断 helper 不能替代成功产物导出。

至少保留：
- RKNPU `.ko`、三层 DTBO、合并验证 DTB；
- 完整 build/modpost/overlay validation log；
- driver commit、Framework commit、kernel source commit、kernel release；
- `.config`、`Module.symvers` SHA256；
- 架构、编译器及关键 host tools 版本；
- 模块 ELF 架构、version、vermagic；
- 所有产物 SHA256 和总 manifest；
- 如执行 L4，再保存 Debian package、control metadata、payload list、install/remove/depmod 结果。

产物导出路径和清理时机必须由实际 Actions run 验证，不得仅凭静态推测宣称已验证。

### 9.6 旧独立 workflow 的处置

`.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` 是独立 runner 解压 headers Debian package 后再次执行 `modules_prepare` 的历史路径。它遇到缺失的 `arch/arm64/tools/gen-cpucaps.awk` 构建依赖；这说明该解压目录不能被当成完整 kernel source worktree 重新运行完整准备步骤，不代表 Armbian 原生 kernel worktree 缺文件。

因此：
- 该 workflow 不再作为正式 L2 验收入口；保留文件、日志和报告作为历史证据，不删除、不再沿这条旁路重复修补。
- 正式 L2 使用 Panther 现有 Armbian Extension 的同次 `kernel_work_dir` + Kbuild build-only。
- 旧 workflow 文件暂时保留，待新官方路径对当前 PR #3 HEAD 通过后再归档/禁用。
- 旧 SHA 或不同分支的成功编译只能证明对应输入，不得替代当前 PR #3 HEAD 的目标 L2 结果。

### 9.7 当前验证状态

| 项目 | 状态 |
|---|---|
| 固定 Framework 的 Extension hook 与 `kernel_work_dir` 可用性 | 静态审查确认 |
| Panther 现有 Extension 通过 Kbuild 使用同次 kernel worktree | 静态审查确认；当前 PR #3 HEAD 待验证 |
| RKNPU 当前 PR #3 HEAD 的目标 6.1.194 L2 | Actions run [50218042355](https://github.com/njosd/panther-x2-armbian/actions/runs/50218042355) 运行中；结果待定 |
| 三层 DTBO 对 NB #44 base DTB 的旧 SHA 验证 | 已有历史证据；不能替代当前 HEAD 的 L2/L3 |
| 完整 Extension hook 对当前 PR #3 HEAD 的构建 | 同一 native Armbian run 50218042355 运行中；结果待定 |
| Debian NPU 包构建 | 同一 native Armbian run 50218042355 运行中；结果待定 |
| Debian 包隔离 dpkg install/remove | 旧 SHA 有历史测试；当前 HEAD 待验证 |
| Panther X2 实机运行 | 未执行，须另行授权 |

在当前 PR #3 HEAD 的目标 L2 通过前，不得更新生产 driver pin、标记 PR Ready 或合并；也不得将旧 SHA 的包测试写成当前 HEAD 已通过。
