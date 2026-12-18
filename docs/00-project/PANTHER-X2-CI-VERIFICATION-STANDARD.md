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


## 9. RKNPU 的 Armbian 官方 Extension / DKMS 生命周期标准

本节是当前 Panther X2 Linux 6.1.194 RKNPU 工作流的具体执行标准。接口依据固定的 Armbian Build Framework commit 3f3849bf50bfadff94d0d488eb968bdaf970dc72，不得用滚动分支的同名文件替代本次源码依据。

### 9.1 已由固定 Framework 源码确认的生命周期

- lib/functions/rootfs/distro-agnostic.sh 先安装 linux-image、linux-dtb，并在 INSTALL_HEADERS=yes 时安装 linux-headers；随后调用 post_install_kernel_debs，再安装 BSP。
- 该 Hook 的定义说明其运行时目标 rootfs 中的内核及 headers 已安装，且 BSP 尚未安装。Extension 在宿主侧执行；对目标 rootfs 的命令应通过 Framework 的 chroot_sdcard / 对应 helper 执行，宿主侧文件定位使用 ${SDCARD}。
- lib/functions/compilation/kernel-debs.sh 从实际 kernel_work_dir 生成 headers package；headers package 安装后会运行 /etc/kernel/header_postinst.d。DKMS 提供的 header hook 会在 headers 树配置完成后触发 DKMS build。
- 官方 extensions/r8125-dkms.sh 和 extensions/v4l2loopback-dkms.sh 证明 Armbian Extension 可以在 post_install_kernel_debs 中准备 DKMS、源码并在目标 rootfs 中执行 DKMS 命令。R8125 示例还使用 if_error_find_files_sdcard 收集失败日志。

上述内容是固定 Framework 源码静态审查结论；尚不等于 Panther RKNPU Extension 已经运行验证。

### 9.2 L2：官方流程中的 build-only

L2 必须由 Armbian 原生 compile.sh 构建触发，使用 Extension 生命周期，不再以“下载 headers Debian 包后在独立 runner 中重新执行 modules_prepare”作为正式验收路径。

L2 Extension 的目标动作：

1. 在配置阶段确保目标 headers 会被 Armbian 生成并安装（按固定 Framework 接口设置 INSTALL_HEADERS=yes，并检查目标内核确实有可用 headers）。
2. 在 post_install_kernel_debs 中将锁定 commit 的 RKNPU 源码放入目标 rootfs 的 /usr/src/rknpu-0.9.8。
3. 确保 DKMS 在目标 rootfs 可用；执行 dkms add -m rknpu -v 0.9.8。
4. 明确指定目标 kernel release 执行 dkms build -m rknpu -v 0.9.8 -k <target-kver>。
5. **L2 禁止执行 dkms install，也不得把模块安装到目标 rootfs 的模块目录。** dkms.conf 中的 AUTOINSTALL=yes 是正式 DKMS 生命周期配置，不代表 L2 可以越过 build-only 边界；Extension 必须显式控制本次只执行 add/build。
6. 验证 build 结果、模块文件、模块身份和 vermagic；导出构建日志、DKMS 状态、模块文件、输入身份和 SHA256 manifest。
7. 在 Extension 返回前，将需要保留的文件从目标 rootfs 复制到宿主侧独立证据目录；GitHub Actions 在后续步骤上传该目录为 artifact。

DKMS 官方配置变量 ${kernel_source_dir} 在当前目标 rootfs 中的实际取值、RKNPU 的实际 .ko 生成路径和日志路径，必须由首次官方 L2 执行记录确认。不得在未验证前把某个 DKMS 版本的内部目录结构写死为标准。可先通过 DKMS 输出、状态及对 /var/lib/dkms/rknpu/0.9.8 的定向文件清单确认实际路径，再将稳定路径固化到 Extension。

### 9.3 证据导出与失败诊断

- if_error_find_files_sdcard 是 Framework 失败诊断文件收集机制；它不能代替成功路径的 artifact 导出。
- 成功路径必须由 Extension 主动从 ${SDCARD} 导出产物到宿主侧证据目录。
- 上传内容至少包括：RKNPU .ko、完整 DKMS build log、DKMS status、dkms.conf、驱动 commit、Framework commit、kernel source commit、kernel release、headers/config/Module.symvers 身份（可取得时记录 SHA256）、模块架构/vermagic 检查结果及总 manifest。
- 失败路径应保留 DKMS 日志和 Extension 错误上下文；不得仅以“DKMS 命令返回非零”作为唯一诊断信息。
- 产物导出目录、清理时机和 Actions 上传路径须在首次 L2 实际运行中验证。当前只确认 Extension 可访问目标 rootfs 与宿主工作目录的设计路径，尚未证明 Panther 专用实现已完成。

### 9.4 L3 与 L4 的边界

- L3 使用同一 Armbian Extension 集成入口，验证 Panther Base DTB、RKNPU 相关 DTBO 的构建/顺序/结构，以及驱动与板级资源描述的对应关系。L3 不等同于实机 NPU 运行验证。
- L4 才验证正式模块安装、DKMS 安装/自动重建、Debian 包内容及安装/升级/卸载行为。L4 必须使用正式 Armbian 构建/打包生命周期，不得把 L2 build-only 结果冒充正式交付。
- L2 与 L4 可共用源码、dkms.conf 和 Extension 基础设施，但执行分支和验收结果必须分离。L2 不安装；L4 按正式交付设计执行安装与包生命周期检查。

### 9.5 当前旧路径处置

.github/workflows/test-rknpu-pr3-l2-6.1.194.yml 是独立 runner 从 headers Debian 包解压后再次执行 modules_prepare 的历史验证路径。该方法在当前 headers package 上遇到缺失的 arch/arm64/tools/gen-cpucaps.awk 构建依赖；这不证明 Armbian 完整 kernel worktree 缺文件，而是说明不能把裁剪后的 headers package 当作可重新执行完整准备步骤的源码构建树。

因此：
- 该独立 workflow 不再作为正式 L2 验收入口；保留文件、日志和旧报告作为历史证据，不删除、不再重复修补这条旁路。
- 正式 L2 迁移到 Armbian 原生构建 + Extension + DKMS build-only。
- 旧 workflow 文件目前仍保留在仓库中；本次标准文档变更不触发、也不修改其运行状态。是否最终归档或禁用，另在确认新官方 L2 通过后处理。
- 历史其他分支或不同 driver SHA 的成功编译，只能作为对应输入的历史证据，不能替代当前 PR #3 HEAD 的 L2 结果。

### 9.6 当前验证状态

| 项目 | 状态 |
|---|---|
| 固定 Framework 的 headers 生成及 postinst DKMS hook | 静态审查确认 |
| post_install_kernel_debs 调用顺序 | 静态审查确认 |
| Armbian 官方 DKMS Extension 范例 | 静态审查确认 |
| RKNPU dkms.conf 与 Kbuild 变量/目标对应 | 静态审查确认；实际 DKMS 变量展开待验证 |
| Panther RKNPU 官方 L2 Extension | 尚未实现/运行验证 |
| RKNPU DKMS 实际 build 路径、log 路径 | 待首次官方 L2 验证 |
| 成功产物导出与 Actions artifact 上传 | 设计已明确，尚未运行验证 |
| L3 Extension / DTBO 完整集成 | 按目标 PR 范围待验证 |
| L4 正式安装与 Debian 包生命周期 | 未实现/未验证 |

在官方 L2 实际通过之前，不得把“官方流程设计完成”写成“L2 已通过”，也不得更新生产驱动 pin、合并驱动 PR 或进行设备侧操作。
