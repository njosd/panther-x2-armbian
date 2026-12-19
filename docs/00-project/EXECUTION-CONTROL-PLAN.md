# Panther X2 NB / NC 构建与分段验证执行控制计划

状态：ACTIVE  
更新日期：2026-12-19  
权威性：本文件是 NB / NC 工作分工、执行顺序和后续实施的唯一执行主线。其他计划、报告和 README 必须与本文件一致；冲突时以本文件为准。

## 1. 项目目标与职责边界

### NB — Linux 6.1.y 基础软件包构建基线（CLOSED）

NB 已完成其限定目标：使用 Armbian 原生流程构建和打包 Panther X2 Linux 6.1.194 基础软件包，并完成 TF 启动、写入 eMMC、拔除 TF 后独立启动及基础系统/有线网络实机验收。

结项依据：
- Actions Run `49060568694`，Job `150911372149`；Etcher Artifact `16656182204`，Audit Artifact `16656685525`，DEB Artifact `16656840085`。
- Framework `3f3849bf50bfadff94d0d488eb968bdaf970dc72`；Kernel `617de09a01778f2dd32faab2a3dc2630bded7eeb`；release `6.1.194-legacy-rockchip64`。
- 镜像 SHA256：`37ad5ed4d24784a01678193fee3072b20e612a5e60f3a94fb1310810e7fa742a`。
- 实机记录：`docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md`。

NB #44 是已验证的历史能力与证据样本，不是 NC 的永久父 Artifact，不是 NC 的前置执行步骤。NC 不要求用户先运行 NB，也不继承 NB 的 Kernel 版本、源码快照、Artifact ID 或构建产物。除非出现明确的新输入变更或可复核的新失败证据，不重开 NB、不重复其构建和实机验收。

### NC — 独立、长期演进的 Armbian 原生构建与 NPU 集成交付

NC 从本次指定的 Kernel / Armbian Framework 源码输入开始，独立完成源码解析、Armbian 原生补丁生命周期、配置、Kernel 构建、NPU 集成、Debian packaging、RootFS / 最终镜像构建和 TF 可烧录交付。

NC 的目标不是复制 NB Workflow，也不是把 NB 产物当作固定基础。NB 仅提供历史验证证据和可借鉴的实现经验。NC 自身必须能从指定源码身份建立完整、可追溯的构建结果。

NC 需要管理：
- Kernel、Framework、板级配置、补丁、Extension、工具链和构建参数的精确身份。
- RKNPU 驱动、平台 DTS/DTBO、IOMMU/资源配置、NPU Debian 包之间的一致性。
- RKNN Runtime 作为独立用户态组件的版本、来源、架构、依赖、兼容性及许可；不得与 RKNPU 内核驱动混为一谈。
- Kernel、Headers、Module.symvers、DTB、模块、NPU 包和最终镜像之间的 provenance、Hash 与依赖关系。
- 安全的缓存、跨 Run / Runner 产物持久化、恢复、失效和最终交付。

**最高设计原则：安全、正确、可重复构建和最终镜像可用性优先；在此前提成立后，尽可能保存、校验和复用产物。不得为了阶段独立、缓存命中率或减少编译时间，强行拆开 Armbian 原生流程。**

## 2. NC 原生构建与验证模型

S1–S4 是 Kernel 构建相关的逻辑研究维度；L1–L4 是 NPU 输入、ABI、平台集成和软件包验收维度；R1–R4 是 RootFS、包集成、镜像生成和发布维度。三组维度不是 S1→S4→L1→L4→R1→R4 的固定串行 Job 清单，也不预设每个编号都对应独立 Workflow Job、Artifact 或可截断点。

阶段名称用于组织依赖、证据和状态。**真正的执行边界必须由固定版本 Armbian Framework 的原生能力、生命周期依赖和实测结果决定。** 若多个逻辑阶段只能在同一原生生命周期中安全完成，就必须保持在同一个 Job / 构建上下文中。

### 2.1 Kernel 逻辑维度 S1–S4

| 维度 | 研究职责 | 当前判断 |
|---|---|---|
| S1 — Source | 固定 Framework、Kernel repo/ref/commit；验证 Git 对象闭包、源码输入和来源身份 | 已有真实源码快照及跨 Runner 恢复研究证据；可复用已验证证据，不因此规定今后每次都必须单独运行 S1 Job |
| S2 — Patch | 按 Armbian 原生顺序处理 extra sources、clean 语义和补丁生命周期；记录补丁后源码身份 | 离线 fail-closed 契约仍是当前唯一具体执行项；完整原生 patch-only 离线执行和导出尚未验证 |
| S3 — Configure | 建立工具链、架构参数、最终 Kernel 配置及配置身份 | 逻辑研究维度；是否可独立恢复取决于 Framework 初始化、Extension 聚合及源码上下文 |
| S4 — Native Build & Package | 在 Armbian 原生生命周期内完成 Kernel build/install、Kernel DEB packaging，并导出可证明匹配的 ABI / provenance 材料 | 固定 Framework 静态审查已确认 build/install/package 连续依赖；NC 实际构建和 ABI 导出尚未运行 |

S1–S4 之间只有在以下条件全部满足时才允许形成跨 Job 复用边界：
1. Framework 原生流程存在可重复建立的入口或稳定的生命周期边界；
2. 阶段输入、输出和隐藏依赖均可明确枚举；
3. 产物完整性、来源、Hash、工具链、ABI 和配置身份可验证；
4. 恢复后能重建必要的 Armbian 全局变量、Extension Hook 和工作上下文；
5. 不会跳过原生必要步骤，也不会把临时目录或 Runner 残留误当作正式产物。

任一条件不成立，就在同一次原生生命周期内完成相关工作，不跨 Job 拆分。

### 2.2 NPU 逻辑维度 L1–L4

- **L1 — Inputs & Static Review：** 固定 RKNPU 源码 pin、补丁、DTS/DTBO、Extension、包控制文件、Runtime 来源及 Hash；区分生产 pin 与 PR 候选。
- **L2 — Kernel Module：** 在目标 Kernel 的真实构建上下文中构建模块，执行 modpost、ELF、架构、vermagic 和 ABI 检查。是否可在独立 Job 使用 Headers DEB，必须先证明该 DEB 所含材料足够且与本次构建严格匹配；不得预设必须另建 Build Context Artifact。
- **L3 — Platform Integration：** 验证 Panther DTS/DTBO 顺序、资源关系、IOMMU、时钟、电源、OPP/Devfreq 及 Extension 集成。
- **L4 — Native Package：** 通过 Armbian 原生打包和 Artifact 映射机制生成、检查 NPU Debian 包及其依赖关系；Runtime 作为独立用户态组件管理。

L1–L4 是验收维度，不是四个必须独立调度的 Job。若 L2 的模块编译自然依赖 S4 的同次 Kernel worktree / Module.symvers，则应优先在原生生命周期可用的 Hook 中完成；只有确认存在完整、稳定且可校验的恢复材料，才允许跨 Job。

### 2.3 RootFS / Image 逻辑维度 R1–R4

- **R1 — RootFS Artifact：** 使用 Armbian 原生 RootFS Artifact 和缓存机制。
- **R2 — Package Integration：** 将 Kernel、U-Boot、BSP、NPU 等已验证软件包纳入 Armbian 原生镜像包映射和安装流程。
- **R3 — Native Image Build：** 保留原生 chroot 定制、分区、启动文件、最终 initramfs、U-Boot 写入和镜像生成。
- **R4 — Release：** 对原生生成的镜像执行压缩、校验和、Manifest、版本与 TF 烧录交付组织。

R1 可以使用 Armbian 原生 RootFS Artifact 缓存边界；R2–R4 的实际边界仍需依赖关系审查。最终镜像必须由 Armbian 原生 Image Build 生成，禁止用自制脚本拼装 RootFS、boot 分区和镜像来替代原生流程。

## 3. Armbian 原生复用能力清单（固定 Framework）

固定审查版本：`armbian/build` commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`。以下为源码静态审查结论，不代表 NC 已完成实际构建验证。

### 3.1 可直接借用的原生 Artifact / Cache 机制

| 原生能力 | 源码位置 | 已确认能力 | 对 NC 的使用原则 |
|---|---|---|---|
| Artifact 身份与版本 | `lib/functions/artifacts/artifacts-obtain.sh`、各 Artifact adapter | 计算 Artifact 版本和版本原因，生成本地文件及 OCI 坐标 | 优先沿用，不另造平行缓存系统 |
| 本地 / 远程缓存 | `lib/functions/artifacts/artifacts-obtain.sh` | 检查本地、远程缓存；命中后恢复；未命中才调用原生 build function | 复用前必须确认输入身份完整且 Artifact 内容可校验 |
| Kernel Artifact | `lib/functions/artifacts/artifact-kernel.sh` | `deb-tar` 形式保存由 package map 登记的 DEB 集合；版本身份覆盖源码 commit、驱动补丁、Kernel patches、配置、配置 Hook、关键构建变量、相关 Framework Bash 文件及指定 Extension Hook | 可直接复用匹配的 Kernel DEB 集合；不得把它误称为完整 Kbuild worktree / Build Context |
| RootFS Artifact | `lib/functions/artifacts/artifact-rootfs.sh`、`lib/functions/rootfs/create-cache.sh` | `tar.zst` RootFS Artifact；由配置、包集合及相关输入计算 cache identity；可恢复到镜像构建工作区 | 优先使用原生 RootFS 缓存，不另建重复 RootFS 快照流程 |
| U-Boot Artifact | `lib/functions/artifacts/artifact-uboot.sh` | `deb` Artifact；identity 覆盖 BOOTSOURCE/BOOTBRANCH 的解析 commit、补丁目录 Hash、相关 Extension Hook、ATF/Crust 配置及多项影响打包的变量、Framework U-Boot Bash 源码 Hash；package map 输出 `linux-u-boot-${BOARD}-${BRANCH}` | 可复用匹配的 U-Boot DEB；NC 必须固定 BOOTSOURCE/BOOTBRANCH，并核实外部 blob 是否通过 `UBOOT_HASH_EXTRA` 等输入纳入身份；不可只看 BOARD/BRANCH |
| Firmware / 其他 Artifact | 对应原生 Artifact adapter | 各自定义版本身份、包映射和缓存边界 | 逐项审查后借用；不推定所有 Artifact 输入覆盖范围相同 |
| Image Build | `lib/functions/main/rootfs-image.sh`、`lib/functions/image/rootfs-to-image.sh` | 原生安装包、chroot 定制、分区、initramfs、U-Boot 写入、镜像生成、fingerprint、压缩及输出 | 最终镜像必须保留完整原生流程；失败时恢复上游 Artifact 后重跑必要的原生 Image Build |

注意事项：
- Kernel Artifact 的版本字符串并不自动证明所有外部 NPU 输入都已被覆盖。新增 NPU 输入必须进入适当的 Artifact 版本组成；若无法证明输入参与身份计算，不得复用旧缓存。
- Armbian 的 Artifact 命中逻辑依赖计算出的 Artifact identity 和缓存文件。NC 还应对恢复后的关键文件、DEB 清单、SHA-256、Manifest 和 ABI 关系做自身验收；不能把“缓存命中”直接等同“产物正确”。
- RootFS Artifact 版本包含按月变化的版本部分；其语义是 Armbian 原生 RootFS 缓存，不应误当作 NC 所有输入都已按内容寻址的通用不可变 Artifact。

### 3.2 Kernel Build / Package 的原生连续边界

固定 Framework 静态审查文件：
- `lib/functions/compilation/kernel.sh`
- `lib/functions/compilation/kernel-make.sh`
- `lib/functions/compilation/kernel-config.sh`
- `lib/functions/compilation/kernel-debs.sh`
- `lib/functions/artifacts/artifact-kernel.sh`

已确认：
1. Kernel Artifact 先计算版本身份和 package map，再进入 `compile_kernel()`。
2. 正常流程依次执行源码准备、extra sources、clean 语义、原生 patch、toolchain、Kernel config，再进入 build/package。
3. `kernel_prepare_build_and_package()` 创建临时安装目录，连续执行 `kernel_build()` 和 `kernel_package()`，之后清理临时安装目录。
4. `kernel_build()` 执行构建目标及 install、modules_install、headers_install、启用时的 dtbs_install。
5. `kernel_package()` 随后调用 `prepare_kernel_packaging_debs()` 生成 Image、DTB、Headers、libc-dev 等包。
6. Headers 包回调从本次 Kernel worktree 收集 `.config`、`Module.symvers`、Makefile/Kconfig、include、scripts、部分 arch-specific Kbuild 文件及 tools 材料；并在包 postinst 中重新生成 scripts、scripts/mod 和 resolve_btfids 等构建辅助工具。
7. Headers 包含 `Module.symvers`，但它不是完整 Kbuild worktree：打包过程会清理 tools、没有把整个内核对象树作为 headers 内容交付；某些生成状态通过 `.armbian-build.tar.gz` sidecar 保存并在 postinst 恢复。它不能被描述为完整 Kernel Build Context。
8. 标准外部模块构建所需的主要头文件/Kbuild 材料已由 Headers DEB 提供。历史 Run `50075500590` 已使用 NB #44 / 6.1.194 的 Headers/Kbuild 材料成功构建旧 RKNPU pin `8be8d4ad3885b0480a5aae4619392fff89230698`，完成模块链接、modpost、modinfo、ELF 和 vermagic 检查；该证据证明“复用既有内核材料构建外部模块”路线可行，但不证明当前生产 pin 已通过，也不等于只解包 Headers DEB 后无需任何 Kbuild 准备。
9. 当前生产 pin `30c0facabe8a7bd44dfa821bdc9b034c53b8483a` 的根 Makefile 和 Kbuild 与旧 pin 的 Git blob 完全相同（Makefile `7e07d57e9a260eadb3bce376e9cbb82528382a8d`；Kbuild `24b62ccf697abc1e17df35482f695d6c7c278fa4`），但 `src/rknpu_drv.c` 和 `src/rknpu_iommu.c` 已变化；当前 pin 的模块编译尚未验证，不能将旧 Run 结果迁移为当前 pin 的 L2 PASS。
10. 仓库已有 `scripts/panther-x2-nb/export-kernel-build-inputs.sh`，可从 NB Headers DEB 提取 `.config`、`Module.symvers`、generated headers 和 modpost 文件并输出 manifest；但它硬限制 6.1.y，且没有完整导出 ARCH / CROSS_COMPILE / compiler identity 等通用 NC 构建上下文。可借鉴或抽取其校验逻辑，不应直接将其当成已具备通用 NC 能力的工具。
11. `artifact_kernel_extra_packages` 可向 Kernel Artifact package map 登记额外 DEB；对应包必须在 Kernel packaging 生命周期内生成，并确保其全部输入参与 Artifact version identity。

因此：
- 当前没有证据支持把 `kernel_build/install` 和 `kernel_package` 直接拆成两个跨 Runner Job，只传 Kernel worktree 就继续打包。
- 对 NC 默认的“同次 Armbian Kernel Artifact 集成 NPU”路径，优先使用现有 `pre_package_kernel_headers` Hook：它在 Headers package callback 内运行，能够访问本次 `kernel_work_dir`、`.config`、`Module.symvers` 和当前 headers staging context。当前 Panther NPU extension 正是通过该 Hook 调用构建/打包脚本，并以 `KDIR=${kernel_work_dir}` 使用同一 Kbuild worktree。
- 该 Hook 只有在 `KERNEL_HAS_WORKING_HEADERS=yes` 且 Headers callback 实际执行时才会触发；NPU opt-in 路径必须 fail-closed 检查这一条件。若不满足，不能静默跳过 NPU 包。
- 在这一原生生命周期内集成时，**不需要为了 NPU 模块额外创建跨 Runner Build Context Artifact**；直接消费本次构建上下文最安全，也避免重复准备 Kbuild 树。
- 只有将 NPU 模块构建明确设计为独立跨 Runner Job 时，才需要验证 Headers DEB/导出材料能否完整满足当前 RKNPU pin；如果不足，再评估最小 Build Context。它仍不是预设必须新增的 Artifact。
- 不得仅凭 Kernel 版本号、release 字符串或单个 `Module.symvers` 文件判断 ABI 兼容。

### 3.3 Extension 初始化与恢复边界

固定 Framework 静态审查文件：
- `lib/functions/general/extensions.sh`
- `lib/functions/configuration/main-config.sh`
- `lib/functions/main/config-prepare.sh`
- `lib/functions/cli/cli-artifact.sh`

已确认：
1. Extension 不是通过恢复某个 Runner 环境变量或复制动态生成函数来恢复的。每次 CLI/build 运行都会从 Framework、Board/Family 配置和 userpatches 输入重新建立配置上下文。
2. `enable_extension()` 从 `USERPATCHES_PATH/extensions` 或 Framework `extensions` 定位并 source 扩展脚本；它记录新增函数及扩展来源，并禁止在 Extension Manager 初始化后再添加新 Extension。
3. `initialize_extension_manager()` 根据已加载函数名中的 `__` hook 命名约定，重新排序、生成 hook wrapper 和 source-dump 函数；生成文件位于 `EXTENSION_MANAGER_TMP_DIR`，该目录含本次 build UUID，并在清理时删除。
4. `call_extension_method()` 依赖已初始化的 Extension Manager；Hook 的执行顺序由实现函数命名/排序规则决定。Hook 聚合结果是由本次加载的 Extension 源码、配置和启用顺序重建出来的，不是一个可安全跨 Runner 搬运的独立状态文件。
5. Kernel / U-Boot Artifact identity 会对指定的 Extension Hook 源码做 Hash；这并不意味着所有 Extension 输入、所有 Hook 产生的副作用和所有环境依赖都自动进入身份。NC 必须审查自身 Extension 使用的 Hook 是否被原生 identity 覆盖；缺失时应通过最小的原生扩展点补齐身份，不能假定 Framework 已自动处理。
6. 因此跨 Runner 恢复时，应恢复精确的 Framework、Board/Family 配置和 userpatches/Extension 源码身份，然后重新运行原生 CLI 初始化和 Extension Manager；不得保存并恢复临时 wrapper 函数、UUID 临时目录或 Runner 内存状态来代替初始化。

**执行边界结论：** Extension 初始化和配置聚合应在每个 Armbian 原生 CLI 生命周期内重新执行。NC 可以持久化输入源码及其 Hash/Manifest，但不能把聚合后的运行时函数表当作可独立复用的 Artifact。

### 3.4 NPU 包接入原生流程的原则

原生 `artifact_kernel_version_parts`、`artifact_kernel_extra_packages`、`pre_package_kernel_headers`、`create_kernel_deb()` / package callback 已构成当前 Panther NPU 集成的最小候选接入链：
1. `artifact_kernel_version_parts` 在缓存查找前把 NPU 输入摘要加入 Kernel Artifact version identity；
2. `artifact_kernel_extra_packages` 把 NPU package ID 登记进 Kernel Artifact package map；
3. `pre_package_kernel_headers` 在本次 Kernel packaging 生命周期内构建模块、DTBO 并调用原生 `create_kernel_deb()`；
4. Armbian 随后按 Artifact package map 汇总和保存对应 DEB。

当前仓库已有该 Extension 实现，但完整 hook 在固定 Framework 下的端到端运行、当前 RKNPU pin 的模块编译、真实 Kernel Artifact cache hit/miss 仍未通过正式 NC 验证。历史 package callback harness 只证明 callback / DEB 结构路径，不等于完整 Extension hook 或正式 NC Artifact 已通过。

#### 3.4.1 当前 NPU Artifact identity 覆盖情况

对当前代码 `scripts/panther-x2-nb/armbian/panther-x2-npu.sh` 的静态审查：

已显式进入 NPU 独立版本摘要 `N` 的输入：
- Armbian Framework commit；
- RKNPU 精确源码 commit；
- 三个 overlay 的路径、Git blob ID 和应用顺序；
- Extension 文件、NPU build script、Debian control 文件的 SHA-256；
- ARCH、ARCHITECTURE、BOOT_FDT_FILE；
- MAINTAINER / MAINTAINERMAIL；
- GCC/Clang 的版本标识；
- make、cpp、dtc 版本，以及 fdtoverlay/fdtget 可执行文件路径。

Kernel Artifact 自身的原生版本身份另行覆盖 Kernel source commit、patch/config 相关输入和 Armbian 内建的 headers hook 源码等。因此 NPU digest 不必重复复制全部 Kernel identity，但两者必须在同一个 Artifact Manifest 中关联。

当前仍有的身份完整性缺口：
1. NPU digest 当前只取 SHA-256 前 16 个十六进制字符（64 bit）；应在完整 Manifest / provenance 中保存完整 256-bit digest，短字段只用于 Armbian 版本标签。
2. fdtoverlay、fdtget 当前只记录可执行文件路径，没有记录工具版本；git、modinfo 和实际链接/二进制工具链的版本身份也没有形成完整清单。
3. `NPU-BUILD-PROVENANCE.txt` 记录 make/cpp/dtc 版本，但没有记录完整 NPU input digest、所有输入文件 SHA-256 和全部 host tool identities。
4. Base DTB 的实际 SHA-256 在包 provenance 中记录，但它没有作为单独字段加入 NPU digest；当前依赖 Kernel Artifact identity 间接覆盖其来源。NC 必须验证板级 DTS/DTB 的所有修改均进入 Kernel Artifact identity；若存在绕过 Kernel patch/source identity 的修改路径，必须把最终 Base DTB hash 纳入缓存身份，不能只记录在包内。
5. Runtime 不进入当前驱动包，也尚无独立 Runtime Artifact identity；NPU 仓库已实现用户主动阅读/接受许可后的本地下载、校验、安装/卸载/状态工具（未执行），因此驱动与 Runtime 分离的获取入口已具备，但运行时兼容性/设备验收仍待完成。

结论：当前摘要已覆盖主要源码和打包输入，但**不能标记为完整、封闭的 NPU build environment identity**。在解除生产 guard 前，必须补齐工具链/host tools 版本清单、完整 digest provenance，并证明 Base DTB 的来源身份不会绕过 Kernel Artifact cache key。任何未覆盖输入变化时均不得复用旧缓存。

#### 3.4.2 NPU DEB 从 Artifact 到最终镜像的安装闭环

固定 Framework `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 静态审查结果：

1. NPU extension 的 `artifact_kernel_extra_packages` 把 artifact ID `panther-x2-npu` 和包名登记到 Kernel Artifact package map。
2. `main_default_build_packages()` 将 Artifact package map 转入 `image_artifacts_packages`、`image_artifacts_debs_reversioned` 等镜像构建映射。
3. 这一步只表示 DEB 可被 Artifact 保存、恢复和寻址，**不表示它自动安装进 RootFS**。
4. 固定版本 `lib/functions/rootfs/distro-agnostic.sh` 的 Kernel 安装段明确安装 `linux-image`、`linux-dtb`，以及按配置选择的 `linux-headers`；不会遍历并安装所有 Kernel Artifact 附加包。
5. `post_install_kernel_debs` Hook 在上述 Kernel 包安装后、BSP 包安装前执行。Panther NPU extension 已实现该 Hook，并在 opt-in 时 fail-closed 检查 Artifact DEB 映射后调用 Armbian 原生 `install_artifact_deb_chroot`。

因此，NC 的 NPU DEB 路径已实现“Kernel Artifact 生成/登记 → post_install_kernel_debs → Armbian 原生 RootFS 安装”。当前 CI RootFS 回归覆盖该 Hook 的 opt-in/opt-out、缺失包 fail-closed、原生 installer call chain 和安装状态；仍需完整 Armbian build 实证最终镜像内安装结果。

该 Hook 已写入 NC extension，RootFS regression 已执行其测试桩验证。完整镜像仍需证明：
- NPU opt-in 时 NPU DEB 必须存在且安装失败即终止；
- NPU opt-out 时不登记、不安装 NPU DEB，基础镜像路径保持不变；
- 安装包版本与 Kernel Artifact version / `linux-image` 精确依赖一致；
- 最终 RootFS 的 dpkg status 和包文件清单中确实存在 NPU 包；
- Kernel Artifact cache hit 与 miss 两条路径均能提供相同身份的 NPU DEB。

#### 3.4.3 RKNN Runtime 独立交付

- `librknnrt.so` 是用户态 Runtime，不属于 `rknpu.ko` 驱动包；现有 NPU DEB 测试明确排除 `librknnrt.so` 和 `rknn_server`。
- Runtime 应使用独立版本、独立 Artifact / package identity 和独立 provenance，不能让 Runtime 更新无故触发 Kernel/NPU driver 重编。
- Runtime v2.5.0 的官方来源、tag/commit、ARM64 文件 Git blob SHA1/size 和 LICENSE 已完成静态核验；用户同意后本地获取/安装工具已实现但未执行。与当前 driver pin 的运行时兼容性仍 UNVERIFIED；model-backed C API 初始化/query/destroy smoke-test 工具已实现但未执行，下载后的本地 SHA256 和设备推理验证仍待完成。
- 在来源和许可闭环前，不得把 SDK 二进制提交到公共仓库或公共 CI Artifact，也不得把设备首次启动在线下载作为唯一交付路径。
- `rknn_server` 不作为 ARM64 本机正常推理的默认服务依赖；Immich 默认 ML service 也不会因安装 Runtime 自动使用 NPU，后端适配属于后续独立工作。

设计时还必须同时解决：
- NPU 驱动、补丁、DTBO、包脚本、Runtime（若作为独立包）及其依赖输入身份；
- NPU 包版本如何进入 Kernel Artifact 或独立 Artifact 的版本身份；
- package map 如何把包正式交给 Armbian 镜像包安装流程；
- 镜像内实际安装的包版本如何与 Artifact manifest 对应；
- 分包交付和整体 bundle 如何保持内部包身份、依赖和 Hash 不变。

不能只把 NPU DEB 上传成一个孤立 Artifact，却没有接入镜像的 package mapping；也不能只在 Hook 中生成 DEB，却未让对应输入改变 Artifact version。

### 3.5 RootFS 与最终 Image 的边界

- RootFS Artifact 可独立命中、下载和恢复。
- 镜像构建在恢复 RootFS 后继续安装 Kernel/U-Boot 等包，执行发行版和板级定制、用户 Hook、APT 清理等操作。
- Image 阶段还会处理分区、根文件系统与 boot 文件复制、最终 initramfs、U-Boot 写入、卸载、镜像文件生成、post-build Hook、fingerprint、压缩及输出。
- 最终 Image 失败时，若 Kernel/U-Boot/RootFS/NPU Artifact 身份及完整性均通过，可复用这些上游产物并重跑原生 Image Build；不应因此重编未变化的 Kernel。
- 不能把 RootFS tarball 直接改名或拼装为 TF 镜像。

## 4. NC 缓存、产物与失败恢复契约

### 4.1 产物分级

每个持久化产物都必须记录：
- Producer Workflow / Run / Job / Attempt；
- Framework commit、Kernel repo/ref/commit、相关源代码与补丁身份；
- 目标板、架构、配置、工具链和相关环境身份；
- 父 Artifact / 输入清单及 Hash；
- 输出文件清单、大小、SHA-256；
- ABI / package / runtime 依赖关系（适用时）；
- 验证报告、日志索引、Manifest schema/version；
- 产物是否允许跨 Runner 恢复，以及恢复后必须执行的校验。

产物分为：
1. **Armbian 原生 Artifact：** 优先使用 Framework 自身的版本、缓存、打包和恢复机制。
2. **原生生命周期内临时材料：** 只在同一次构建上下文内消费，不冒充可跨 Job Artifact。
3. **经证明需要的 NC 附加 Artifact：** 仅在原生机制无法满足、且材料完整性和恢复行为可验证时新增。
4. **最终交付 Artifact：** 原生镜像及其校验、Manifest、软件包索引和 TF 烧录包。

### 4.2 允许复用的必要条件

只有同时满足以下条件才允许复用：
- 来源可信，Producer 与输入身份可追溯；
- 所有影响正确性的输入均进入 identity / manifest；
- 产物 Hash、文件清单和格式完整性校验通过；
- Framework / Kernel / ABI / 架构 / 工具链 / 配置兼容；
- 恢复后的上下文满足消费者的真实需求；
- 没有缺失、过期、部分上传或无法解释的状态。

任何身份不确定、Manifest 缺失、Hash 不匹配、ABI 不匹配、工具链未知或输入闭包不完整，均 fail-closed：拒绝复用，按 Armbian 原生流程重建受影响产物。

### 4.3 失败恢复原则

- 优先复用已验证且输入未变化的上游 Artifact。
- 只在安全边界内缩小重跑范围；不承诺任何失败都只重跑一个小阶段。
- 原生连续生命周期中的失败，按其真实生命周期重跑；不得为了局部恢复而跳过原生必要初始化、Hook、package mapping 或清理逻辑。
- RootFS / Image 失败时，尽量恢复已验证的 Kernel、U-Boot、NPU 和 RootFS Artifact，再执行所需原生下游流程。
- 失败阶段不得覆盖、污染或静默改写已验证的上游 Artifact。
- Artifact 失效规则按依赖关系和身份变化计算，不得无差别清空所有缓存。

## 5. 唯一 NC Workflow 与实施路线

### 5.1 正式入口

NC 唯一正式入口规划为 `.github/workflows/build-panther-x2-nc.yml`。当前尚无该正式入口已存在并完成验收的证据。

该入口统一负责：
- 解析本次请求的目标 Kernel / Framework / Board / NPU 输入；
- 建立可审计的构建身份和依赖图；
- 调用 Armbian 原生 Artifact / CLI / Image Build 机制；
- 在原生边界允许时恢复已验证 Artifact；
- 决定是否可以安全跳过已完成工作；
- 记录 Manifest、Hash、验证结果和失败边界；
- 生成最终 TF 可烧录镜像和交付索引。

唯一入口不意味着所有操作必须放在同一个 Job；也不意味着每个逻辑维度必须拆成 Job。Job 划分只由原生生命周期边界、Runner 资源和可验证的 Artifact 契约决定。不得建立多个平行的正式 NC Workflow 互相串联。

### 5.2 实施顺序

1. **完成原生复用能力清单：** 继续逐项核实 Artifact identity、缓存校验、Kernel / RootFS / U-Boot 产物内容、Headers/Modules/DTB/Module.symvers 可用材料、Extension 生命周期和镜像包映射。
2. **落实当前 S2 离线契约：** 在 `OFFLINE_WORK=yes` 下验证完整 Armbian CLI / patch-only 路径；固定 Makefile version 输入；验证 S1 bare-tree marker、精确 commit 和对象闭包；缺失时 STOP；验证原生 patch commits、补丁后快照和跨 Runner 恢复。
3. **确认 NPU 集成点：** 证明 Headers DEB 是否足够；确认模块构建放在原生生命周期内还是可安全跨 Job；核实 NPU DEB 与 Runtime 包的 Artifact identity 和 image package mapping。
4. **确认 RootFS / Image 路线：** 沿用原生 RootFS Artifact 和最终 Image Build；确定包集合变化如何使镜像下游失效。
5. **形成唯一 Workflow 设计：** 只有前述依赖和边界清楚后，才确定 Job、Artifact、恢复点、缓存键和失效规则。
6. **实施与验证：** 按用户授权逐项修改；先静态检查和小范围验证，再执行真实构建。最终镜像必须来自 Armbian 原生 Image Build。

S1/S2 已有证据必须按原输入和报告复用，不重跑相同测试。NC 不继承 NB #44 的 Kernel 产物作为永久父 Artifact。195 仅作为历史方法研究样本；不得把其 Kernel、源码快照或 Artifact 设为 NC 输入。196 不安排专门打包。

## 6. 当前状态与唯一执行任务

### 已完成 / 可引用

- NB #44 / Linux 6.1.194 基础软件包、TF/eMMC 启动和基础网络验收：CLOSED / VERIFIED。
- 固定 Framework commit：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- Armbian Kernel / RootFS Artifact、Kernel packaging、RootFS restore 和最终 Image Build 的相关源码：STATIC_REVIEWED。
- 真实 Kernel 源码 S1 / 对象闭包和部分跨 Runner 恢复研究：按已有报告复用，不重跑相同输入。
- NPU 生产源码 pin：`30c0facabe8a7bd44dfa821bdc9b034c53b8483a`（PR #3 已合并；不再把旧 PR HEAD 作为候选 pin）。
- 三层 overlay blob 身份：Base Resource `5c5183de4ae88cb1e85d28485c31ad977d4fe9e2`；IOMMU `19d553813b6c10b4020373ef26d5d19b180f4dcf`；OPP/Devfreq `94d53ff6e229d92257d06f64233d1b58a4567b5f`。
- NB #44 / Linux 6.1.194 的模块、三层 DTBO/base DTB 组合和 NPU package callback harness 有历史证据，但不等于 NC 原生全流程或最终交付通过。

### 未完成 / 不得宣称通过

- S2 在 `OFFLINE_WORK=yes` 下的完整 CLI / patch-only 离线行为、patch commits 导出、补丁后快照及跨 Runner 恢复。
- S3/S4 的 NC 实际原生构建和产物验收。
- NPU 模块与目标 NC Kernel ABI 的正式验证。
- NPU DEB 已接入 Artifact package map 和 `post_install_kernel_debs` 原生 RootFS 安装 Hook；CI 回归已通过，但完整 Armbian 镜像内实际安装仍待全量构建验证。
- NPU Artifact identity 的完整工具链/host-tools provenance、完整 SHA-256 digest 和 Base DTB cache-key 覆盖证明仍待补齐。
- RKNN Runtime 的正式打包、依赖、许可和兼容性验收。
- RootFS / 最终镜像 NC 完整构建及 TF 交付验证。

### 当前执行任务：NC 6.1.195 完整原生构建与镜像验收

固定生产输入：
- Kernel version：`6.1.195`
- Kernel source commit：`13199b9faf2472900137cfd7384a8ad4c26c1293`
- Armbian Framework commit：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- NPU driver source commit：`30c0facabe8a7bd44dfa821bdc9b034c53b8483a`
- Panther X2 board DTS：`config/armbian/dts/panther-x2/`，SHA256 在 NC extension 中固定校验。

本阶段已完成：
1. NB / NC workflow、scripts、tests 命名空间分离；NB NPU 输入和集成步骤已剥离。
2. NB #44 后续失败/取消 NPU 尝试已归档，不作为 NC 输入。
3. NC Stage A `pre_package_kernel_image` / Stage B `pre_package_kernel_headers` 已实现；Stage A 在 DTBO 构建前清理一次模块/overlay 旧产物；Stage B 不调用任何 clean target，直接使用已验证的同次 Kernel tree 编译模块，避免删除 Stage A DTBO；静态回归断言 Stage B 不清理、不重编译/合并 overlays。
4. NPU DEB 已通过原生 `post_install_kernel_debs` 接入 RootFS。
5. 最新回归：NC native staging static validation Run `50489893126`、NC RootFS regression Run `50489897906`、NB base-system boundary regression Run `50489897904` 均 SUCCESS，head `db74d957e03934672e39d31944a3d2815d06ef0f`。覆盖系统仓库 DTS 目录传入 NPU Makefile 的显式断言、Stage A clean-before-DTBO 顺序、Stage B 不调用 clean、默认 DTB helper、RootFS/cache/provenance 和 NB NPU-free 边界。

仍需完成：
1. Draft PR #22（系统仓库）和 Draft PR #4（NPU 仓库）已建立，尚未合并。
2. 经手动 workflow_dispatch 启动 NC 完整 Armbian 6.1.195 build；不允许自动触发。
3. 验证 RKNPU module ELF/architecture/vermagic/modpost/ABI 与同次 Kernel build 精确匹配。
4. 验证 Stage A merged DTB 确实进入 linux-image/linux-dtb DEB 的默认 DTB 路径。
5. 验证 NPU DEB 进入最终 RootFS，dpkg status、module.dep、包版本和 provenance 一致。
6. 输出完整 TF 可烧录 `.img` / `.img.xz`、SHA256、DEB set 和 build manifest；仅 CI 生成 Artifact，不刷写 TF/eMMC。

RKNN Runtime v2.5.0 官方 LICENSE 已审查：必须由用户先阅读/接受，且未明确授权第三方再分发原始未修改 Runtime 二进制。本次 full build 不得将 Runtime 二进制塞入 NPU DEB 或公共 Artifact。NPU 仓库已记录官方 tag/commit、ARM64 文件路径、Git blob SHA1/size，并实现用户主动接受许可后的本地下载/安装/状态/卸载工具（尚未执行）；model-backed C API 初始化/query/destroy smoke-test 工具也已实现但未执行。下载后的本地 SHA256 固定值、设备端 driver/Runtime 兼容性和模型推理验证仍待完成。

S2 的 6.1.194 离线恢复研究仍保留为独立历史研究维度，不再是阻塞本次 NC 6.1.195 完整构建的唯一任务。不得为此重跑 NB #44 或使用其 Headers/Module.symvers。

## 7. 执行纪律

- 每轮先读取本文件和当前阶段记录，优先复用已有可复核证据。
- 不重复输入未变化且已有可复核结果的测试。
- 不擅自触发 Actions、运行编译、合并 PR 或执行实机操作；需要执行时先确认当前授权范围。
- 仓库修改应限于本轮明确目标；修改后逐文件回读并核对 commit、blob SHA 和实际内容。
- 不把静态审查写成实际验证，不把缓存命中写成产物正确，不把历史 Harness 结果写成正式全流程通过。
- 新发现的问题先归类记录，不自动变成新主线。
- 阶段拆分、跨 Runner 恢复和额外 Artifact 都必须有原生生命周期与安全性证据；不得以缩短时间为理由降低正确性要求。
- 每轮结束汇报：当前阶段、本轮完成、验证状态、仓库提交 SHA 与回读结果、阻塞、唯一下一步。

## 8. 状态术语

- **VERIFIED**：有精确输入对应的可复核实际结果。
- **STATIC_REVIEWED**：源码或配置静态审查确认，不代表实际构建或运行。
- **FAILED**：实际验证失败，标明失败阶段及原因。
- **PENDING**：尚待执行或补充证据。
- **NOT_RUN**：本轮或本阶段未执行。
- **N/A**：不适用并说明理由。

不得用“整体通过”掩盖任何未通过或未执行的阶段。


## 7. 2026-12-19 仓库迁移与历史归档补充

本节补充当前仓库目录和历史运行处置，不改变前述 NB / NC 职责与执行原则。

### NB #44 后续尝试

- NB #44（Run `49060568694`）是已结项的 Linux 6.1.194 基础系统成功基线。
- #44 后续失败/取消的 NB build、6.1.194 RKNPU L2 和 TF 拼接式 NPU 镜像实验，不是 NC 的输入或父流程；相关 Workflow 已移入 `docs/archive/2026-12/nb44-followup-workflows/`，不再作为活动入口。
- NB #44 成功证据继续保留；#44 后续 NB build #45–83、NB NPU RootFS #1–57、NB 6.1.194 RKNPU L2 #1–188、PR3 L2 #1–2、旧 TF image #1–16 等相关 run 的历史盘点保留在 `docs/archive/2026-12/nb44-followup-workflows/NB-44-FOLLOWUP-RUN-INVENTORY.md`。NB build #45–83 的逐次 Run ID、commit、结论、失败阶段和 Artifact 元数据另见 `docs/archive/2026-12/nb44-followup-implementation/NB-44-FOLLOWUP-RUN-LEDGER-20261219.md`。不得把这些失败尝试或成功的历史产物迁入 NC，也不得为兼容它们而增加 NC 依赖。
- NB #44 之后个别成功的历史 Run 只保留审计记录，不自动提升为新的 NB 基线或 NC ABI 证据。

### 当前 NB / NC 目录与验证状态

- NC 系统集成脚本：`scripts/panther-x2-nc/`。
- NC 回归测试：`tests/panther-x2-nc/`。
- NC 正式 Armbian 构建入口：`.github/workflows/build-panther-x2-npu-armbian-native.yml`。
- NC 辅助验证入口：`.github/workflows/preflight-panther-x2-npu-armbian.yml`、`.github/workflows/test-panther-x2-npu-native-staging.yml`、`.github/workflows/test-panther-x2-nc-npu-rootfs.yml`。
- NB 独立基础构建入口保留为 `.github/workflows/build-panther-x2-nb.yml`；NB 专属回归入口为 `.github/workflows/test-panther-x2-nb-boundary.yml`。
- 两流程明确共享的稳定 helper 只位于 `scripts/common/`；Kernel resolver 因 NB/NC exclusion policy 不同而保持分离。
- NC 不得调用 `scripts/panther-x2-nb/`、`tests/panther-x2-nb/` 或旧 `scripts/panther-x2-npu/` 路径。
- 最新 NC native staging static validation Run `50489893126`、RootFS regression Run `50489897906`、NB base-system boundary regression Run `50489897904` 均通过，head `db74d957e03934672e39d31944a3d2815d06ef0f`；覆盖目录边界、shell/YAML、6.1.195 resolver、独立 NC exclusion policy、common helper/test 引用、系统 DTS SHA256 staging、显式 DTS_DIR 传递、Armbian hook 顺序、Stage A clean-before-DTBO、Stage B no-clean、cache identity 和 RootFS 回归。上述结果不等于完整 NC Kernel build 或最终 TF image 已通过。
- NC 的 6.1.195 固定输入仍以本文件前述定义和当前 workflow pin 为准。NC 不继承 NB #44 的 Kernel、Headers、Module.symvers、Artifact、缓存或配置快照。

### Panther X2 DTS 所有权与默认 DTB

- 三个 Panther X2 专属 NPU overlay 已复制到系统仓库 `config/armbian/dts/panther-x2/` 并记录 SHA256；NC extension staging 系统仓库 DTS，NC package builder 通过外部 `DTS_DIR` 编译/验证。NPU 仓库 Draft PR #4 提供向后兼容的 `DTS_DIR ?= $(CURDIR)/dts` 接口；旧 `dts/` 文件暂时保留，等完整 NC build/provenance 验证后再归档。
- 系统仓库已成为板级 DTS source of truth；NPU 仓库旧 DTS 只作为兼容副本，完整构建和 provenance 通过前不得删除。
- NC 已实现 Stage A `pre_package_kernel_image` hook：在 linux-image/linux-dtb 打包前复用本次构建 base DTB，编译/合并/验证三个系统仓库 overlay，并原子替换 `BOOT_FDT_FILE`；Stage B `pre_package_kernel_headers` 复用 manifest/DTBO/merged DTB，只构建模块和 NPU DEB。静态与 RootFS 回归已通过，但完整 Armbian build 尚未执行，最终 linux-dtb DEB/TF 镜像内容仍待实证。NPU DEB postinst 本身不修改 /boot 或启动配置。
- Stage A/B hook 已按 Armbian 原生生命周期实现；仍必须通过完整 NC build 验证最终 linux-dtb DEB 和 TF 镜像实际使用该 merged DTB。完整构建证据通过前，不得宣称实机默认启动 NPU IOMMU 已验证。

### RKNN Runtime

- RKNPU kernel driver 与 RKNN Runtime 必须分开管理。
- NPU 仓库已实现 Runtime v2.5.0 用户同意后本地下载/校验/安装/卸载/状态工具，但尚未执行；不打包或公开分发 Runtime 二进制。model-backed C API 初始化/query/destroy smoke-test 工具已实现但尚未执行；driver/Runtime 兼容性和设备推理验证仍待完成。


## 9. 2026-12-19 NC 跨 Run 原生 Artifact 恢复实施记录

状态：IMPLEMENTED；静态验证与真实 GitHub Artifact 合成 ZIP round-trip 已 VERIFIED；真实历史 NC Run 跨 Run 恢复及 Armbian Kernel Artifact cache hit 仍 NOT_VERIFIED。

本轮仅修改 NC workflow，不触发构建：

- Armbian Framework 固定 commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的 Kernel Artifact 类型为 `deb-tar`；原生缓存文件位于 `PACKAGES_HASHED_STORAGE`，固定框架将其定义为 `${DEST}/packages-hashed`。仅缓存 `armbian-build/cache` 并不足以证明 Kernel Artifact 本体已跨 Runner 持久化。
- NC Actions cache 现同时覆盖 `armbian-build/cache` 与 `armbian-build/output/packages-hashed`。完整输入身份绑定 Kernel version/source commit/config SHA256、DTS blob、Framework commit、DTS/U-Boot 选择、NPU source pin，以及构建入口 Workflow、全部 NC scripts、全部 common scripts、Armbian board config 和内核版本排除策略文件的内容 Hash；构建入口或公共构建逻辑变化会使旧缓存身份失效。
- 失败恢复 Artifact 现包含 `armbian-build/output/packages-hashed/`，并在 staging 阶段生成该目录的 SHA256 清单；同时保存完整 `BUILD-IDENTITY.txt`。
- Workflow Dispatch 新增可选 `reuse_run_id`。填写后从指定历史 Run 下载恢复 Artifact，严格比较 Kernel version/source commit、Framework、DTS、U-Boot、NPU source 和 NC 输入 bundle SHA256；校验 packages-hashed 全部文件 SHA256 后，才恢复到本次 Armbian `output/packages-hashed`。身份或校验不匹配时 fail-closed。
- 独立 Kernel / NPU DEB Artifact 仍分开上传；计数输出已去除 `wc -l` 空格填充，上传条件同时拒绝空输出，避免无包时误上传空 Artifact。

本轮提交（同一 NC 分支）：
- `f6c5a8a90b591a75bfd9fc9a215acb175eb841f3` — staging 计数与缓存输入键修正。
- `26fb80280db4c6553f1abfce3f593e5d392de077` — 持久化 Armbian 原生 `packages-hashed` 目录。
- `6c9c8119e81d88e6d2544073ad1363b756c4c78b` — 增加按身份和 SHA256 校验的跨 Run 恢复入口。
- `82aed0434f95d9de5a2b7bbe7852b78451a56b94`、`96b02920adfb4b6ef2606fc77d29c87caffeb7c7` — 修正恢复清单路径和换行格式。

边界与待验证事项：
1. 以上是 workflow 代码实施和固定 Framework 源码静态审查，不代表已实测 Actions cache hit、跨 Run 下载或 Armbian Kernel Artifact hit。
2. 之前的 Run `50490554608` 没有上传 `packages-hashed`，不能作为本次恢复入口的来源；必须选择本次新机制生成的后续 Run。
3. 已通过 Run `50498890688` 和 `50499558415` 的同 Run 合成 Artifact 上传/下载，确认 ZIP 路径布局、完整身份与 SHA256 清单校验及逐字节恢复；身份 mismatch、内容损坏、清单遗漏、符号链接和篡改清单的 fail-closed 由恢复回归覆盖。真实历史构建 Run 的跨 Run 恢复仍待验证。
4. 真正跳过 Kernel 编译的证据必须来自 Armbian 原生日志明确显示 Kernel Artifact local-cache hit / unpack；仅看到 GitHub Actions cache hit 或 DEB 已下载不够。
5. 完整 TF 镜像仍必须由 Armbian 原生 Image Build 生成。当前不启动完整构建，不将本轮状态标记为 VERIFIED。


### 9.1 Recovery validation hardening (2026-12-19)

追加 fail-closed helper `scripts/panther-x2-nc/restore-native-artifact-cache.sh`，Workflow 不再内嵌一段未独立测试的恢复 shell：

- 严格比较预期身份文件与 Artifact 身份文件。
- 拒绝缺失/空的 package cache、符号链接和特殊文件。
- 从下载的完整 `packages-hashed` 目录重新计算 SHA256 清单，与 Artifact 清单逐字节比较；同时验证文件内容和清单完整性，避免遗漏文件被静默带入。
- 只有所有检查通过后才复制到 Armbian 原生 `output/packages-hashed`。

新增 `tests/panther-x2-nc/test-native-artifact-cache-recovery.sh`，覆盖匹配身份成功、身份不匹配拒绝、内容损坏拒绝、清单遗漏文件拒绝、符号链接拒绝及篡改清单拒绝。

新增独立轻量 Workflow：`.github/workflows/test-panther-x2-nc-recovery.yml`，仅运行 Bash 语法和恢复回归，不调用 Armbian 编译、不执行 NB 构建。NC 主 Workflow 也纳入同一回归测试步骤。

本轮追加提交：
- `0a6d017f697c072ebcd63cb48bb69d5b73910c41` — 恢复 helper。
- `2db16055a2c54bc0e54ed1739852a71471d02783` — 初始恢复回归测试。
- `1e08348f18cacef0998c204afd70494579ab66b4` — NC Workflow 接入 helper 和测试。
- `98618d5b6ea51f36b8967d75630b1f9c4e1bdb35` — 独立轻量回归 Workflow。
- `67d32a394a5d40bd3eadc089acea92b1fe26d97d` — 完整文件清单校验和符号链接拒绝。
- `4f11fff4c2f31994a7b29c6dda2b5f8cc3697e26` — 补齐完整性与符号链接负向测试。

验证状态：代码已提交并完成远端文件复核；尚未取得轻量 GitHub Actions 回归 Run 结果，因此仍标记为 NOT_RUN，不能标记为测试通过。完整 NC 构建未启动。


### 9.2 Local regression execution (2026-12-19)

已在隔离临时目录中使用仓库 helper 和同一组测试场景执行恢复回归，结果 exit code 0：

- 正确身份 + 完整 SHA256 清单：恢复成功。
- Kernel 身份不匹配：拒绝，目标目录未写入。
- DEB 文件内容损坏：拒绝。
- 清单遗漏缓存文件：拒绝。
- 缓存目录包含符号链接：拒绝。
- 清单被篡改为路径穿越：拒绝。

这是本地 Bash 回归实测，不是 GitHub Actions Run。新增轻量 Workflow 目前等待 PR 环境自动触发；在取得 Actions 结果前，不把远端 CI 标记为 PASS。完整 Armbian 构建仍未启动。


### 9.3 Kernel configuration identity added (2026-12-19)

进一步收紧缓存身份：NC 的 `prepare-armbian-build.sh` 现在将实际生成的 `.config` SHA256 输出为 `kernel_config_sha256`；恢复身份同时记录并比较该 Hash 和实际选中的 DTS source blob。Actions cache key 也绑定这两个值。因此相同源码版本但配置或 DTS 内容不同的构建，不会错误命中同一个跨 Run 缓存键。


### 9.4 Writable per-run cache with identity-only fallback (2026-12-19)

修正 Actions Cache 的不可变 key 问题：若所有 Run 共用一个固定 key，第一次写入的部分缓存会阻止后续成功 Run 更新它。现在每个 Run 使用唯一 key（完整构建身份 + `github.run_id`），同时仅允许从完整身份完全相同的前缀恢复。该前缀包含 Kernel version/source/config hash、DTS blob、Armbian commit、DTS/U-Boot 选择、NPU source 和 NC 输入 bundle hash；不提供通用 fallback。每次 Run 都可保存更新后的完整或增量缓存，后续 Run 只从同一身份缓存恢复。


### 9.5 CI wiring and cache rotation correction (2026-12-19)

- 把恢复回归接入 PR base 分支已存在的 `.github/workflows/test-panther-x2-npu-native-staging.yml`。该既有静态验证工作流的 PR path filters 已覆盖 NC scripts/tests 和 NC 主 Workflow，因此不依赖新建 Workflow 已存在于 base 分支。
- 该静态验证现在会检查恢复 helper / 测试脚本 Bash 语法，执行恢复正反向测试，并解析相关 Workflow YAML。
- Actions Cache 改为每个 Run 唯一 key（完整身份 + Run ID），并设置仅含完整身份字段的精确 restore prefix。这样每个 Run 都能保存更新后的缓存；不会被第一个部分缓存占据固定 key，且没有跨身份 fallback。
- 新增的 `.github/workflows/test-panther-x2-nc-recovery.yml` 作为独立轻量入口保留；当前 PR base 尚无此文件，不能把它描述为已触发的 PR check。PR 实际回归入口是上面的既有静态验证工作流。
- 本地恢复回归已通过；截至本次检查，PR head `889b0765c69fcb1671dd55f5e6c5d98ad6596dfb` 没有返回对应 Actions Run 记录。远端 CI 状态仍为 NOT_OBSERVED，不宣称 PASS。


### 9.6 GitHub Actions regression results (2026-12-19)

PR #22 head `a97d24492f96c85831be2c85acf04fc1108da5ed` 的 NC 静态验证与恢复测试已实际运行：

- Run `50498456597` — **Panther X2 NC native pipeline static validation: SUCCESS**。包含 Bash syntax、NB/NC boundary、NC repository boundary、恢复回归、NPU staging 回归和相关 Workflow YAML 解析。
- Run `50498456593` — **Panther X2 NC NPU RootFS install regression tests: SUCCESS**。包含 pinned Armbian Framework installer call chain、完整 Kernel Artifact cache recovery、NPU 跨生命周期身份持久化、Kernel Artifact DEB reversioning / NPU RootFS handoff、`obtain_complete_artifact` cache orchestration、Kernel Artifact version preparation / NPU registration，以及禁止构建/触碰硬件的断言。
- 两个 Run 均未调用 Armbian 完整镜像构建；没有实机操作。

结论：NC 恢复脚本、原生 Artifact 缓存逻辑和 RootFS 安装交接的轻量回归已通过。**尚未验证** GitHub Actions 跨 Run 缓存实际命中、显式 `reuse_run_id` 从真实历史 Artifact 下载并恢复，以及 Armbian 日志显示实际 Kernel Artifact cache hit。下一步仍需有一个新 NC Run 产生首个带完整身份/清单的 recovery Artifact，之后才能对跨 Run 实际恢复作端到端验证。


### 9.7 Cache-key contract static assertions (2026-12-19)

在既有 NC static validation 中新增缓存身份断言：必须存在 per-Run key、identity-only `restore-keys`、Kernel config SHA256、DTS blob 和完整输入 bundle Hash。中间一次测试断言因 GitHub 表达式在 Runner 中展开方式不同而失败；已移除脆弱的字符串后缀比较，保留稳定的字段存在性检查。修复后 Run `50498803241` 全部 8 个步骤 SUCCESS，包含 cache-key contract、恢复回归和 YAML parse。此前 Run `50498570582`、`50498614708`、`50498731025` 是该断言迭代期间的失败实验，不作为最终验收依据。


### 9.8 Real GitHub Artifact ZIP round-trip (2026-12-19)

Run `50498890688` — NC native pipeline static validation: **SUCCESS**。新增合成 Kernel Artifact fixture，在真实 GitHub Actions 中依次执行 `upload-artifact@v4`、`download-artifact@v4`（显式传入 `run-id` 和 `GITHUB_TOKEN`），再调用正式恢复 helper。结果确认：

- Artifact ZIP 保留了 `armbian-build/output/packages-hashed/` 与 `nc-recovery/identity/` 的预期相对目录结构。
- 恢复 helper 在解包后的真实 Artifact 目录中通过完整身份与 SHA256 清单校验。
- 合成 DEB 成功恢复，逐字节比较一致。

这是 GitHub Artifact 的真实上传/下载/ZIP 布局 round-trip（同一 Run 的合成 fixture），不是历史完整构建 Run 的跨 Run 恢复，也不代表真实 Kernel Artifact cache hit。真实旧 Run 下载仍需等首个新的 NC 构建产出 recovery Artifact 后再验证。没有执行 Armbian 编译或触碰硬件。

### 9.9 Recovery input validation and build identity closure (2026-12-19)

本轮继续静态审查后修正两项缓存恢复边界：

- `reuse_run_id` 现在在 `actions/download-artifact@v4` 之前校验为正整数 Run ID（`^[1-9][0-9]*$`）；原先下载之后才校验的重复代码已移除。既有静态验证增加步骤顺序和校验表达式断言。
- `input_bundle_sha256` 扩大覆盖范围：`.github/workflows/build-panther-x2-npu-armbian-native.yml`、`scripts/panther-x2-nc/**`、`scripts/common/**`、`config/armbian/**` 和 `config/panther-x2-npu-excluded-kernel-versions.txt`。缓存 key、预期恢复身份和失败时暂存的 BUILD-IDENTITY 使用同一表达式；避免 Workflow 编译参数或公共构建脚本变化后错误复用旧身份缓存。
- 修正静态验证文件编辑时产生的重复尾部；最终文件保留单一 steps 列表，Workflow YAML parse 和 Artifact ZIP round-trip 均通过。

本轮相关提交：
- `f4fddd3782c055d6949dc6844d2e468613905b1a` — Run ID 下载前校验。
- `8267b248a107c5289b9091518fcd7e0e41b0eaec` — 修复静态验证文件重复尾部。
- `f7960130bf35449d7b45023680997938bc7ac43a` — 扩大构建输入身份闭包。
- `3b433d7d680fcddaf1c77e711d0ea691d2ba8bf7` — 增加输入身份覆盖断言。

验证：
- Run `50499558415` — NC native pipeline static validation：SUCCESS。
- Run `50499563576` — NC recovery regression：SUCCESS。
- Run `50499563494` — NC NPU RootFS regression：SUCCESS。
- Run `50499563507` — NB base-system boundary regression：SUCCESS。
- Run `50499629678` — 更新身份覆盖断言后的 NC native pipeline static validation：SUCCESS。
- Run `50499625495` — 输入身份闭包更新后的 NC NPU RootFS regression：SUCCESS。

上述均为静态/合成回归，没有启动 Armbian 完整构建，也没有触碰 Panther X2 实机。真实历史 NC Run Artifact 跨 Run 恢复、Actions Cache 命中和 Armbian 原生 Kernel Artifact cache hit 仍为 PENDING。


### 9.10 First real NC 6.1.195 build: package dependency and recovery upload defects (2026-12-19)

真实 NC Run `50500873434`（commit `6d5fa4203b7d5e52ad69d0587c1c7e96bc9e5552`）完成了 Kernel 和 NPU 模块/DEB 构建，但在 RootFS 安装 NPU DEB 阶段失败；没有生成可烧录镜像。

**已从真实日志和 DEB 控制字段确认的主失败原因：**
- Armbian 将 Kernel Artifact DEB 的 `Version` 重写为 `26.11.0-trunk`。
- NPU DEB 自身 `Version` 同样重写为 `26.11.0-trunk`，但 `Depends` 仍保留构建阶段的完整 Kernel Artifact hash 版本（`6.1.195-S1319-...-R448a`）。
- Armbian pinned reversion helper 只替换 `Version` 字段，不会自动重写 `Depends`。旧回归只检查包版本和 payload，漏掉依赖字段。
- RootFS 的 APT 因严格版本依赖不匹配而拒绝安装 NPU DEB（exit 100）。不是 Kernel/NPU 编译失败。

**恢复 Artifact 上传失败原因：**
- `actions/upload-artifact@v4` 遍历 `armbian-build/cache/` 时，在 root-owned `cache/aptcache/lists/noble-arm64/partial` 遇到 `EACCES`。
- 该临时 APT partial-download 缓存不是原生 Kernel package/source cache 的必要恢复内容，应从 recovery Artifact 排除；不能因此删除或放宽整个 cache 的身份/校验边界。

**本轮修复（PR #22）：**
- 在 NC NPU extension 注册 Armbian 原生 `artifact_debs_reversion_functions` 回调，仅对 `panther-x2-npu` DEB 将 `Depends` 精确同步到同一 Artifact 的 `linux-image` 包最终 re-versioned 版本；保留严格等版本依赖，不移除依赖、不使用宽松 ABI 匹配。
- 扩展 `test-npu-artifact-deb-reversion.sh`：fixture 注入原始 hash 版本依赖，调用 pinned Armbian 实际 reversion helper，并断言 NPU Depends 与最终 Kernel DEB Version 一致，且旧 hash 依赖不存在。
- recovery upload path 排除 `armbian-build/cache/aptcache/**`，保留其他 Armbian cache、packages-hashed、DEBs、images、manifest 和 NPU build inputs。

**Run #9 已确认的可复用产物（尚未视为可直接刷机）：**
- Kernel package Artifact `17317550122`，SHA256 `2fb10e5c212f4704dd0eb3fb39ac3a82217ca803a4f3503c339e2236d3461f93`。
- NPU package Artifact `17317001834`，SHA256 `ef27002adeb6f2963965ad2d8d2abaa42b4e44cf655fb45223ceb0815b1ba8ce`。
- 两者 BUILD-IDENTITY 完全一致：Kernel 6.1.195 / source `13199b9faf2472900137cfd7384a8ad4c26c1293` / Armbian `3f3849bf50bfadff94d0d488eb968bdaf970dc72` / kernel_default DTS / JP-TvBox U-Boot / NPU source `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`。
- 这些是编译和打包成功的独立 DEB 集，不是完整 TF 镜像；NPU DEB 在本次修复回归前仍存在 Depends 不匹配，不能直接作为已验证可安装包。
- Recovery state Artifact `panther-x2-nc-reusable-build-state-50500873434` 未能上传；因此本 Run 没有完成真实跨 Run recovery。

修复提交：
- `c5a7ad2586d3781adf0a014f44b02aba1baef305` — NPU Depends reversion callback。
- `a39a280ed90fb3921160e1f6547ada6eae428042` — DEB reversion regression assertions.
- `ad939c291922bed791422f763206ee94fda2d155` — recovery upload exclusion.
- `348ad6f313b8338125239c1bb805db7c959f0324` — YAML comment placement correction.

CI at the time of this update:
- Run `50507120402` — NC native pipeline static validation: SUCCESS (latest head `348ad6f...`).
- Run `50507125233` — NC recovery regression: SUCCESS (latest head `348ad6f...`).
- Run `50507120411` — NC NPU RootFS integration regression: running; final result pending.

No new full Armbian build was started after the fixes. Next gate: wait for the NPU DEB reversion test and all PR checks; only then decide whether to launch a second NC build using the reusable Kernel/NPU outputs and verify that the new recovery Artifact can be restored by a later Run. No Panther X2 hardware or storage was touched.
