# Panther X2 NB / NC Repository Boundary Migration Ledger

状态：ACTIVE（迁移工作文件；执行权威性仍以 `docs/00-project/EXECUTION-CONTROL-PLAN.md` 为准）  
日期：2026-12-19  
适用分支：`refactor/npu-system-boundary-20261219`  
基线：`1a5dda44e80c2d063fa9194745e5252124205cff`（PR #21 head）

## 1. 不可变职责约定

- **NB 保留为独立流程**：负责 Panther X2 Linux 6.1.y 基础系统的 Armbian 原生构建与基础软件包验收。NB #44 / 6.1.194 已 CLOSED；其 workflow、NB 专属脚本、NB 专属测试和历史证据必须保留。
- **NC 保留为独立流程**：从自身固定的 Kernel / Framework / NPU 输入开始，独立执行 Armbian 原生构建、NPU 集成、Debian packaging、RootFS 和 TF 镜像交付。NC 不调用 NB workflow，不把 NB Artifact 当作固定父产物。
- **NPU 技术仓库**（`njosd/rknpu-module`）维护驱动、驱动补丁、Kbuild、模块验证、通用 DT overlay 构建/合并工具，以及 Runtime 获取/许可/安装工具。
- **系统仓库**维护 Panther X2 板级 DTS、Armbian 系统集成、NB/NC workflow、系统包注册、RootFS、镜像、provenance 和系统级验收。
- 公共脚本只能放入明确的 common 命名空间；不得通过 NC 调用 NB 目录，亦不得通过 NB 调用 NC 目录。

本文件不得改变上述约定。若与执行控制计划冲突，以执行控制计划为准。

## 2. 本次分支基线的静态盘点

### Workflow

- NB workflow：`.github/workflows/build-panther-x2-nb.yml`
- NC workflow：`.github/workflows/build-panther-x2-npu-armbian-native.yml`
- 两个 workflow 均存在，必须分别保留。
- NC workflow 已切换至 `scripts/panther-x2-nc/` 和 `tests/panther-x2-nc/`，并由边界回归测试禁止跨入 NB 命名空间。
- NB workflow 的 NPU inputs、NPU extension staging、NPU fail-closed guard 和 NPU 相关验收步骤已移除；NB 仍保留独立的基础系统 workflow、resolver、依赖安装、eth0 extension、构建和 Artifact 上传。NB preparation 不再读取、替换或管理任何 NPU 变量；共享 board config 自身默认 NPU disabled，只有 NC preparation 才会按显式输入启用 NPU extension。

### Scripts

- `scripts/panther-x2-nb/` 当前仅保留 NB 基础构建准备、源码解析、依赖安装、构建材料导出和 eth0 extension；NB #44 后续 NPU 实验脚本已归档。
- `scripts/panther-x2-npu/` 已不再保留活动实现，旧候选脚本及 README 已移入 `docs/archive/2026-12/nb44-followup-implementation/`，活动目录只留归档说明。
- 当前两套目录中已确认的完全相同文件至少包括：
  - `armbian/panther-x2-eth0.sh`
  - `install-build-dependencies.sh`
  - `npu-package/control`
- 同名但不同内容的脚本包括：
  - `armbian/build-npu-package.sh`
  - `armbian/panther-x2-npu.sh`
  - `prepare-armbian-build.sh`
  - `prepare-npu-extension.sh`
  - `resolve-kernel-source.sh`
- **禁止按目录名或文件创建时间直接覆盖/删除这些分叉版本。** 必须结合当前 workflow 实际调用、文件差异、Git 历史、回归测试和固定输入判断权威实现。

### Tests

- `tests/panther-x2-nb/` 当前只保留 NB resolver 测试；NB/NC 原本完全相同的 APT mirror fallback 测试已抽取为 `tests/common/test-apt-mirror-fallback.sh`，由两套 workflow 共用；NPU extension、cache、package callback、RootFS 实验测试已移入历史归档。
- NC workflow 直接调用其中部分测试，造成测试归属混淆。
- 测试按被测组件/流程归属拆分为 NB 专属、NC 专属或 common；不能仅按当前父目录名称决定归属。common 测试只覆盖 NB/NC 行为完全一致的组件，不承载任一流程的 Kernel pin 或 exclusion policy。
- 测试迁移必须同步修正 fixture、脚本路径、workflow 调用和 push path filters。

### NPU repository

- `njosd/rknpu-module` 当前分支以驱动源码、Kbuild、兼容头文件、Panther X2 专属 overlay DTS 和开发审计文档为主。
- 本次只做边界审计，不在未确认来源、许可证和 ARM64 二进制身份前加入 RKNN Runtime 二进制。
- Panther X2 专属资源 overlay 不得被误标为通用 RK3566 驱动配置；其系统权威归属需与系统仓库板级 DTS 方案统一。

## 3. 目标命名空间

目标结构（实际落位以逐文件调用链审查为准）：

```text
.github/workflows/
  build-panther-x2-nb.yml
  build-panther-x2-npu-armbian-native.yml

scripts/
  common/
    armbian/                 # 仅放经确认的 NB/NC 共用能力
  panther-x2-nb/             # NB 专属流程实现
  panther-x2-nc/             # NC 系统构建与集成实现

tests/
  common/                    # 仅放可复用测试辅助
  panther-x2-nb/             # NB 专属回归
  panther-x2-nc/             # NC 专属回归

docs/
  00-project/                # 权威执行计划与仓库协作约定
  architecture/              # 当前架构、接口与实现状态
  reports/                   # 带日期的审计/验证证据
```

NPU 驱动技术实现和通用 NPU 工具留在 `rknpu-module`；系统仓库 NC 仅消费固定 pin 并执行 Panther X2 / Armbian 集成。

## 4. 逐文件归属决策规则

每个脚本/测试必须有且仅有一个归属标签：

1. **NB-only**：仅 NB workflow 使用，且语义属于基础系统构建。
2. **NC-only**：仅 NC workflow 使用，或实现 NPU / NC 专属系统集成。
3. **common**：NB 与 NC 都需要，行为和接口可保持一致；抽取后由双方通过稳定路径调用。
4. **历史/未引用**：无活动调用者；先保留并标注历史/待归档，完成引用扫描和证据审查后再决定是否移动或删除。

文件相同不自动意味着应共享；文件不同不自动意味着应保留两份。共享必须有明确接口、输入/输出契约和共同回归测试。

## 5. 必须保持的 NC 交付不变量

- Kernel 版本目标固定为 6.1.195；Kernel、Framework、NPU driver pin 必须保持精确。
- `CONFIG_ZONE_DMA32=y` 必须在 NC 最终配置中显式启用并验收。
- NPU IOMMU 必须进入最终默认启动 DTB；仅生成 DTBO 不构成完成。
- Kernel、Headers、Module.symvers、DTB、模块、NPU DEB、RootFS、最终镜像的 provenance/hash/ABI 关系不得丢失。
- PR #21 已有 DMA32、RootFS、provenance、缓存恢复和 NPU package 能力必须完整保留。
- NC L2 验证不得无故重跑 S1–S4 Kernel 构建；只有输入变化或产物证据失效时才使相应阶段及下游失效。
- Runtime 与内核驱动分开管理；许可未核实前不把 Runtime 二进制打入公开仓库或公共 Artifact。
- 不启动完整 NC 构建，直到目录迁移、静态检查和回归测试通过。
- 不刷写 SU08G 或 eMMC；CI 镜像产出不代表获得设备写入授权。

## 6. 迁移顺序与验收门

1. 完整扫描 NB/NC workflow、所有脚本、测试、文档和 Git 历史调用关系。
2. 为重复/分叉文件建立逐文件映射，确定权威版本；尤其审查 NC 当前调用的 NPU package builder 是否包含 PR #21 的最新修复。
3. 先迁移 NC-only 实现到 `scripts/panther-x2-nc/`，并将 NC tests 放入 `tests/panther-x2-nc/`；NC workflow 不再引用 NB 目录。
4. 将真正共享且接口稳定的脚本抽取至 `scripts/common/`；同步更新 NB/NC workflow 和 tests。
5. 将 NB workflow 恢复为 NB 基础构建职责；保留 NB 自身 resolver、配置、构建材料导出、Artifact 和验收路径。
6. 更新文档与 README；历史文档保留原始证据，但标注历史状态，避免旧的 NB→NC 依赖叙述继续作为当前架构。
7. 对 workflow 引用、路径、shell 语法、脚本单测、测试归属、push filters、授权门禁和 PR #21 既有功能执行静态/回归检查。
8. 上述检查通过后，才启动 NC 完整 Armbian 构建并交付 6.1.195 TF 镜像。

## 7. 变更纪律

- 仅在本次已创建的重构分支上提交；不新建重复分支。
- 每个迁移批次使用独立、可审查提交；优先保留 Git rename 追踪。
- 不删除任何有活动调用者的文件；删除历史副本前必须证明零引用且有替代路径。
- 不改变授权门禁来绕过安全限制；如需允许重构分支触发验证，应通过精确分支 allowlist 和相同的输入校验实现。
- 不运行完整构建作为目录迁移的试错工具；先运行最小静态/回归检查。
- 不合并 PR #21、不合并本重构分支、不修改设备。


## 8. NB #44 历史流程与失败尝试的归档原则（2026-12-19 补充）

用户已明确：NB #44 后续出现的多次失败尝试，不是供 NC 迁入或继承的构建路径；相关失败尝试可以归档并标记为 deprecated。

执行时必须区分以下对象：

1. **NB #44 成功结项证据**：保留为历史验收记录（成功 Run、镜像 SHA256、对应实机记录及可追溯 Artifact 元数据）。它只证明当时 6.1.194 基础系统验收，不是 NC 的父 Artifact、输入、前置步骤或可复用构建依赖。
2. **NB #44 后续失败尝试**：从当前执行主线中移出，归入历史归档，标注 FAILED / SUPERSEDED / DEPRECATED（按每次尝试的实际结论分别标记）；不迁入 NC，不作为 NC 成功证据，不触发自动重跑，也不要求 NC 兼容其临时产物。
3. **NB 独立流程定义和历史入口**：NB 与 NC 的职责边界仍须在文档中保留。NB 已 CLOSED，不意味着应把其历史失败尝试继续维护为活跃开发路径；是否保留 NB workflow 文件作为可追溯的历史入口，应在审查触发器、引用和复用情况后决定。不得把归档失败尝试误解为删除 NB/NC 分工约定。
4. **NC 独立构建**：NC 从自身固定的 Kernel、Framework、NPU source 和板级输入开始，使用 NC 专属脚本与测试。不得依赖 NB #44 成功或失败 Artifact ID、Run ID、临时目录、缓存键、配置快照或未验证的构建副产物。

归档要求：
- 保留 Run ID、提交 SHA、失败阶段、失败原因、相关日志/Artifact 标识和最终处置结论，便于审计；过期 Artifact 无法下载时记录其过期状态，不得伪称仍可复现。
- 将已失效的 workflow dispatch 入口、临时分支、一次性脚本和失败产物从当前 README/主路线中移除或标记 deprecated；在确认零活动调用后再处理文件，不直接删除 Git 历史。
- 对失败尝试中的有效技术发现，可以提炼成独立、可验证的测试或文档；不得把失败尝试的整套脚本/产物原样搬入 NC。
- 不将 NB #44 的 6.1.194 内核配置、Headers、Module.symvers 或 NPU 模块构建结果当作 6.1.195 NC 的 ABI 证据。

这条补充优先于本文件第 2、5、6 节中任何可能让 NB #44 后续失败尝试继续被当作活动路径或 NC 复用来源的表述；但不改变权威执行控制计划中 NB 与 NC 的基本职责定义。


## 9. NB Workflow #44 后续 Actions 历史盘点（只读核查，2026-12-19）

### 9.1 已确认的基准 Run

- NB workflow Run **#44**：Run ID `49060568694`，2026-12-13，结论 SUCCESS，head commit `be87f88492eb06b6b86da23c0fd22c542b9144b8`。
- 这是已确认的 NB 6.1.194 基础构建成功基线；镜像 SHA256、Artifact、实机验收记录以既有 NB #44 证据文档为准。
- NB #44 成功基线不等于其后同名 Workflow 的运行都属于有效 NB 交付，也不意味着这些后续尝试可迁入 NC。

### 9.2 #44 之后同名 NB Workflow 的代表性运行

| Run | Run ID | 日期（UTC） | 分支 | 结论 | 处置 |
|---:|---|---|---|---|---|
| #63 | `50218042355` | 2026-12-18 | `validation/rknpu-pr3-native-6.1.194-20261218` | failure | 归档 |
| #64 | `50219600252` | 2026-12-18 | 同上 | failure | 归档 |
| #65 | `50220519219` | 2026-12-18 | 同上 | failure | 归档 |
| #66–#68 | `50220542397` / `50220597445` / `50220622636` | 2026-12-18 | 同上 | cancelled | 归档 |
| #69 | `50220640860` | 2026-12-18 | 同上 | failure | 归档 |
| #70 | `50240087541` | 2026-12-18 | `main` | success | 仅留历史记录，不作为 NC 输入 |
| #71 | `50247265933` | 2026-12-18 | `main` | success | 仅留历史记录，不作为 NC 输入 |
| #72–#73 | `50247480609` / `50247764484` | 2026-12-18 | `main` | cancelled | 归档 |
| #74 | `50247836697` | 2026-12-18 | `main` | success | 仅留历史记录，不作为 NC 输入 |
| #75 | `50253244161` | 2026-12-18 | `validation/rknpu-pr3-native-6.1.194-20261218` | cancelled | 归档 |
| #76 | `50267123554` | 2026-12-18 | `main` | failure | 归档 |
| #77 | `50267130124` | 2026-12-18 | `main` | cancelled | 归档 |
| #78 | `50267137027` | 2026-12-18 | `main` | success | 仅留历史记录，不作为 NC 输入 |
| #83 | `50468415025` | 2026-12-19 | `fix/npu-rootfs-install-provenance` | failure | 归档；不得作为 NC 构建实现或产物来源 |

此外，#44 后存在其他失败/取消尝试；上表列出可从当前 Actions 查询结果直接确认的代表性运行，不宣称穷尽全部 Run。成功结论只代表各自运行成功，不代表它们是 NC 已验收输入。

### 9.3 归档范围与保留边界

- **保留** NB #44 成功 Run、原始验收文档、镜像哈希、对应 Artifact 元数据和实机验收证据。
- **归档** #44 后续 NB workflow 中失败/取消的试错 Runs、临时验证分支运行、一次性失败日志 Artifact；保留 Run ID、head SHA、结论和日志/Artifact 标识。
- **隔离** #44 之后成功但不属于已确认 NB #44 交付基线的运行。它们只作为独立历史记录，不自动提升为 NB 正式发布，也不作为 NC 的依赖或 ABI 证据。
- **NC 不继承** 上述运行的 Artifact、缓存、Kernel config、Headers、Module.symvers、NPU DEB、overlay 产物、临时目录和工作流实现。
- 对已过期或不可下载的 Artifact，只记录元数据和过期状态；不得声称可以恢复。
- 归档不等于删除 Git 历史或立即删除 Workflow 文件。Workflow 文件、触发器、路径过滤和脚本调用的最终处置，应在 NC 完成独立迁移、零引用核验和回归测试后确定。

### 9.4 迁移实施决策

1. 将 NB #44 定义为封存的历史基础构建基线，不再作为活跃开发流水线。
2. 将 #44 后续失败/取消的 NB build 尝试标记为历史归档，不为它们修复兼容性，不迁移其专属临时脚本。
3. 对后续成功运行只保留审计记录；除非有独立、明确的有效技术产物并经 ABI / provenance 复核，否则不复用。
4. NC 专属实现从 PR #21 当前代码和 NPU 仓库固定 pin 独立整理；公共脚本从内容与调用契约识别，不从 NB 历史失败尝试抽取。


## 10. 第一批 NC 命名空间迁移（2026-12-19）

### 已完成的代码迁移

已在本分支新增 `scripts/panther-x2-nc/` 和 `tests/panther-x2-nc/`，并将 NC Workflow 及其辅助 Workflow 的调用路径切换到 NC 命名空间。

迁移来源不是 NB #44 的失败 Run Artifact，也不是后续失败尝试的缓存或构建产物；来源是 **PR #21 当前分支中 NC Workflow 实际调用的源文件版本**。此前这些 NC 实现虽然放在 `scripts/panther-x2-nb/` / `tests/panther-x2-nb/` 目录，但其内容已承担 NC 功能，属于目录归属错误。本次按内容与调用者迁移，并保留原路径供 NB 历史流程审查，暂不删除。

脚本迁移映射：

| 原路径 | NC 新路径 | 处理 |
|---|---|---|
| `scripts/panther-x2-nb/prepare-armbian-build.sh` | `scripts/panther-x2-nc/prepare-armbian-build.sh` | 已复制并修正内部路径 |
| `scripts/panther-x2-nb/prepare-npu-extension.sh` | `scripts/panther-x2-nc/prepare-npu-extension.sh` | 已复制并修正内部路径 |
| `scripts/panther-x2-nb/resolve-kernel-source.sh` | `scripts/panther-x2-nc/resolve-kernel-source.sh` | 已复制并修正内部路径 |
| `scripts/panther-x2-nb/install-build-dependencies.sh` | `scripts/common/install-build-dependencies.sh` | 两份内容完全相同，已抽取为 common；NB/NC 都调用同一实现 |
| `scripts/panther-x2-nb/armbian/panther-x2-eth0.sh` | `scripts/common/armbian/panther-x2-eth0.sh` | 两份内容完全相同，已抽取为 Panther X2 common Armbian extension |
| `scripts/panther-x2-nb/armbian/panther-x2-npu.sh` | `scripts/panther-x2-nc/armbian/panther-x2-npu.sh` | 已复制 |
| `scripts/panther-x2-nb/armbian/build-npu-package.sh` | `scripts/panther-x2-nc/armbian/build-npu-package.sh` | 已复制当前 PR #21 版本，保留持久化输入身份和 Framework commit 解析修复 |
| `scripts/panther-x2-nb/npu-package/control` | `scripts/panther-x2-nc/npu-package/control` | 已复制 |

测试迁移：NC resolver、NPU extension、artifact cache/recovery、RootFS framework/install hook 等测试位于 `tests/panther-x2-nc/`；NB 专属 resolver 测试位于 `tests/panther-x2-nb/`；行为完全相同的 APT mirror fallback 测试统一位于 `tests/common/`，由 NB/NC 两套测试 workflow 调用。

### Workflow 路径切换

以下 Workflow 已切换到 NC 专属脚本/测试路径：

- `.github/workflows/build-panther-x2-npu-armbian-native.yml`
- `.github/workflows/preflight-panther-x2-npu-armbian.yml`
- `.github/workflows/test-panther-x2-nc-npu-rootfs.yml`
- `.github/workflows/test-panther-x2-npu-native-staging.yml`

并新增 `tests/panther-x2-nc/test-repository-boundary.sh`，要求 NC Workflow、NC scripts 和 NC tests 不再引用 `scripts/panther-x2-nb/`、`tests/panther-x2-nb/` 或旧的 `scripts/panther-x2-npu/` 命名空间。该检查已接入 NC build、RootFS regression 和 native staging static workflow。

### 尚未完成 / 不得误报为通过

- NC 命名空间迁移、NB NPU 职责剥离和 NB #44 后续实现归档已完成；相关 GitHub Actions 静态与 RootFS 回归已执行并通过。
- Shell/YAML 解析、NC 边界、extension staging、RootFS installer、cache/recovery、DEB reversioning、Artifact obtain orchestration、Framework hook 顺序和默认 DTB helper 回归均已通过。
- NB 目录仅保留基础系统流程；旧 NPU 文件保留原始 Git 历史并另存于 `docs/archive/2026-12/nb44-followup-implementation/`，活动路径已移除。
- 旧 `scripts/panther-x2-npu/` 代码已归档，不再作为活动候选。NC 使用独立的 `scripts/panther-x2-nc/` 实现。
- NB workflow 已剥离 NPU 职责；NPU 只由 NC 独立 workflow 承担。
- NC 完整构建仍受原有授权门禁限制；本次未触发完整构建，未生成镜像，未操作设备。


## 11. 历史 Workflow 归档与第一轮 CI 验收（2026-12-19）

### NB #44 后续旧 Workflow 已归档

以下旧入口已从活动 `.github/workflows/` 移出，原始 YAML 保存在 `docs/archive/2026-12/nb44-followup-workflows/`：

- `package-panther-x2-npu-tf-image.yml`：旧 6.1.194 拼接式 NPU TF 镜像流程，依赖下载 NB #44 base image 和独立 Artifact；不是 NC 独立 Armbian 原生构建。
- `test-rknpu-nb-6.1.194.yml`：旧 NB 6.1.194 real-config / modpost 验证。
- `test-rknpu-pr3-l2-6.1.194.yml`：绑定 NB #44 6.1.194 Headers Artifact 与旧 driver commit 的 L2 验证，不构成 NC 6.1.195 ABI 证据。
- `validate-panther-x2-npu-6.1.195-kernel-module-only.yml`：指向已被取代分支的默认分支注册 stub。

归档索引：`docs/archive/2026-12/nb44-followup-workflows/README.md`。

相关历史配置、补丁和脚本（例如 `config/panther-x2-6.1.194.config`、`patches/rknpu/`、`scripts/rknpu/`）仍被历史审计报告引用，暂时保留作为证据，不迁入 NC，也不作为 NC 构建输入。删除或搬迁这些材料前必须完成全仓库引用扫描；当前只归档了活动 Workflow 入口。

### NC 第一轮迁移验证

- NC native staging static validation：Run `50480737195`，commit `611098ef4350a537c475881578ed668916b89d19`，SUCCESS。
  - NB/NC 变更边界检查通过。
  - NC shell syntax 检查通过。
  - NC repository boundary 检查通过。
  - NPU extension staging / identity 检查通过。
  - Workflow YAML 解析通过。
- NC RootFS install regression：Run `50480789940`，commit `6b4d7ed7bfeaf86f29862a21c1d85f3867450bc4`，SUCCESS。
  - NC repository boundary 检查通过。
  - Shell syntax 通过。
  - NPU extension staging、RootFS install hook、Armbian installer call chain 通过。
  - Kernel Artifact cache recovery、cache identity persistence、DEB reversion、artifact obtain orchestration、kernel version preparation 均通过。
  - workflow safety check 确认该测试流程不启动完整构建、不触碰硬件。

前序 CI 失败 Run（`50480565790`、`50480674638`、`50480695306`、`50480733518`）暴露了旧路径残留、边界测试自匹配和过时 overlay 断言；已修正后由上述最新 Run 验证通过。它们仅作为迁移过程记录，不作为交付成功证据。

### NPU 默认 DTB 集成：代码已实现，等待真实构建验收

当前 NC package builder 的静态实现会：
- 对精确 Kernel build 的 base DTB 按 Base Resource → IOMMU → OPP 顺序应用三个 DTBO 并验证 merged DTB；
- 将三个 DTBO 和 merged DTB 放入 NPU DEB 的 `/usr/lib/panther-x2-npu/`；
- 明确说明安装该 DEB 不会替换活动 DTB，也不会修改启动配置。

因此，**当前已验证 Stage A/Stage B 的静态集成与 RootFS 回归，但尚未通过完整 Armbian build 证明最终 linux-dtb DEB 和 TF 镜像实际包含该默认 DTB**。Stage A 已在 `pre_package_kernel_image` hook 编译/合并/验证 overlays 并替换 `INSTALL_DTBS_PATH/BOOT_FDT_FILE`；Stage B 在 `pre_package_kernel_headers` 复用 Stage A manifest/DTBO/merged DTB，只构建模块和 NPU DEB。不得在 package callback 中嵌套完整 builder、重复编译或二次叠加 overlay。

### 当前交付状态

- NC 目录边界：第一批已迁移，静态/RootFS 回归通过。
- NB #44 后续旧 Workflow：4 个活动入口已归档。
- NB Workflow 文件：已移除 NPU 相关 inputs、staging、guard 和 NPU 交付字段；基础 NB build 入口仍保留。
- 旧 `scripts/panther-x2-npu/`：活动实现已归档，命名空间 README 明确禁止恢复调用。
- `scripts/panther-x2-nb/` 与 `tests/panther-x2-nb/`：只保留 NB base-system 实现和两项基础回归测试；NPU follow-up 内容已归档。
- NPU repository 重构分支：已完成 DTS source ownership 设计与 `DTS_DIR` 外部输入接口；尚待继续审查 LICENSE/Runtime 与通用工具边界。
- NC 完整 Armbian 构建、6.1.195 TF 镜像、默认启动 DTB 验证：均未执行/未完成。


## 12. 跨仓库 Panther X2 DTS 所有权迁移（计划，尚未实施）

NPU 仓库新建的 `docs/architecture/PANTHER-X2-RKNPU-REPOSITORY-BOUNDARY.md` 已明确：三个 Panther X2 overlay 是板级资源描述，不属于通用 RKNPU 驱动源代码。最终 DTS source of truth 应在系统仓库；NPU 仓库保留通用 DTBO 编译/合并/验证工具。

NC 已从系统仓库固定 DTS SHA256 输入，不再从 NPU 仓库下载板级 overlays。NPU 仓库旧 `dts/` 文件仍暂时保留，待完整构建验收后再归档。

已完成的协调迁移：

1. 在系统仓库新增 `config/armbian/dts/panther-x2/`，保存 Base Resource、IOMMU、OPP 三个板级 DTS 源文件，并记录源文件 SHA256、来源 commit 和审核状态。
2. NPU 仓库 Makefile 已采用 `DTS_DIR ?= $(CURDIR)/dts`，默认行为不变，允许 NC 传入系统仓库 staging 的板级 DTS 目录。
3. NC extension 已从系统仓库 staging 目录复制三个 DTS 文件到 Armbian userpatches 专用输入目录；把系统仓库 commit、文件 SHA256 和 overlay 顺序写入 NPU input identity manifest。
4. NC package builder 已使用 `DTS_DIR=$USERPATCHES_PATH/panther-x2-npu/dts` 编译，并校验系统仓库 DTS SHA256；不再用 NPU repo commit 的板级 DTS blob 作为身份。
5. 默认 DTB 替换已纳入 Armbian 原生 `pre_package_kernel_image` hook；NPU DEB builder 不重复编译或应用 overlay。
6. 更新 NC extension / package / RootFS / cache identity / provenance tests，确认 linux-dtb DEB 和最终镜像的默认 DTB 实际包含 IOMMU。
7. 完成静态与回归测试后，才将 NPU 仓库旧 `dts/` 内容标记 deprecated 或归档；保留 Git 历史，不在本次迁移前删文件。

当前状态：系统仓库已成为 Panther X2 板级 DTS source of truth，NC builder 已消费系统仓库 DTS；NPU repo 的旧 DTS 文件尚未删除/归档。默认 DTB 最终包内容仍须通过完整 Armbian build 实证。


## 13. 系统仓库接管 Panther X2 DTS 输入（第一阶段完成，2026-12-19）

### 已完成

1. 在系统仓库新增板级 DTS source of truth：
   - `config/armbian/dts/panther-x2/rk3566-rknpu-overlay.dts`
   - `config/armbian/dts/panther-x2/rk3566-rknpu-iommu-overlay.dts`
   - `config/armbian/dts/panther-x2/rk3566-rknpu-opp-overlay.dts`
2. 三个文件按 NPU source commit `30c0facabe8a7bd44dfa821bdc9b034c53b8483a` 原样复制，并在目录 README 记录来源 Git blob SHA-1 和文件 SHA-256。
3. NC extension `prepare-npu-extension.sh` 现在校验三个系统仓库 DTS 文件 SHA-256，将其复制到 Armbian userpatches 的专用目录，并记录 System repository commit、Armbian Framework commit 和 board DTS manifest。
4. NC NPU extension 将系统仓库 commit 和三个 DTS SHA-256 纳入 NPU Artifact identity manifest。
5. NC package builder 使用 `DTS_DIR=$USERPATCHES_PATH/panther-x2-npu/dts` 调用 NPU Makefile，使用系统仓库 DTS 构建三个 DTBO；不再使用 NPU 仓库 Git blob SHA-1 作为板级 DTS 身份。随后新增 Stage A `pre_package_kernel_image` hook 生成/验证 merged DTB，并原子替换 `INSTALL_DTBS_PATH/BOOT_FDT_FILE`；Stage B `pre_package_kernel_headers` 只复用 Stage A manifest/DTBO/merged DTB，构建模块和 NPU DEB。
6. NPU 仓库 Makefile 重构分支增加 `DTS_DIR ?= $(CURDIR)/dts`，保持默认行为并明确支持外部板级 DTS 输入。
7. NC tests 已更新：不再把 NB #44 的 6.1.194 package callback/full-extension harness 当作 NC 测试；这两个依赖历史 NB headers 的测试副本已从 NC 命名空间移除，原始历史版本仍保留在 NB 测试目录。Kernel source resolver 测试改为验证 NC 6.1.195 精确 pin。
8. NC 回归 Workflow 已增加 resolver、APT fallback、系统 DTS staging 和边界检查。

### 最新回归证据

- Native staging static validation：Run `50481667104`，head `8608704491581bd446ed7796ef64b7860a2a0fca`，SUCCESS。
- RootFS install regression：Run `50481667102`，head `8608704491581bd446ed7796ef64b7860a2a0fca`，SUCCESS。
- RootFS Run 覆盖 NC repository boundary、Shell syntax、6.1.195 resolver、APT mirror fallback、DTS SHA256 staging、extension identity、Armbian native installer call chain、Kernel Artifact cache recovery、cross-lifecycle identity persistence、DEB reversioning、artifact obtain orchestration、RootFS package handoff、Workflow safety 和 YAML parse。
- 早期失败 Run 是迁移期间的 guard/测试清单更新问题；最新两个 Run 的完整相关步骤均通过。

### 尚未完成

- NPU 仓库仍保留旧 `dts/` 三个 overlay 文件，尚未归档/删除；需等 NC 完整构建和 provenance 通过后再处理。
- Stage A/Stage B hook 代码已实现，静态测试确认 hook 顺序和默认 DTB 原子替换 helper；但还没有通过完整 Armbian build 实际执行 Stage A，也未检查最终 linux-dtb DEB 内容，因此默认启动 DTB 的最终集成仍未实证。
- 未运行 NC 完整 6.1.195 Kernel / NPU build，未生成最终 TF 镜像，未进行实机验证。
- NC 完整构建授权门禁仍保持 fail-closed，当前 refactor 分支尚未被加入生产构建 allowlist。


## 14. Armbian 默认 DTB 注入点的原生生命周期核验（静态确认，2026-12-19）

已直接检查固定 Armbian Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的 `lib/functions/compilation/kernel-debs.sh`（blob `8db7c137fa80754d038c81cc09998ab9b6ec2e52`）：

- `prepare_kernel_packaging_debs()` 先调用 `create_kernel_deb linux-image`，再调用 `create_kernel_deb linux-dtb`，最后才调用 `create_kernel_deb linux-headers`。
- `kernel_package_callback_linux_image()` 中的 `call_extension_method "pre_package_kernel_image"` 位于 linux-image 包复制 `INSTALL_DTBS_PATH` 到 `/usr/lib/linux-image-...` 之前。
- 因此该 hook 执行时，`tmp_kernel_install_dirs[INSTALL_DTBS_PATH]` 已有 Kbuild 安装的 DTB；修改这里的 `BOOT_FDT_FILE` 会同时影响后续 linux-image 的 DTB 副本和紧接着生成的 linux-dtb DEB。
- `pre_package_kernel_headers` hook 位于 linux-headers package callback 内，执行顺序晚于 linux-image 和 linux-dtb 包；它不能承担默认 DTB 替换职责。

据此，NC extension/builder 已按两个 Armbian 原生阶段实现（尚待完整构建实证）：

1. **Stage A — `pre_package_kernel_image`：** 只准备/编译板级 DTBO、按 Base Resource → IOMMU → OPP 顺序合并并验证，原子替换 `tmp_kernel_install_dirs[INSTALL_DTBS_PATH]/${BOOT_FDT_FILE}`，记录 base/merged/default DTB SHA256 和阶段 manifest。
2. **Stage B — `pre_package_kernel_headers`：** 只构建 RKNPU 模块并创建 NPU DEB；复用 Stage A 的 DTBO、merged DTB 和 manifest，禁止再次 clean staged DTS、重新编译 DTBO 或二次叠加。

该 hook 顺序是固定 Framework 源码的静态确认；extension hook 已实现。NPU Makefile 已新增 `clean-module` 作为独立模块清理接口，但 NC 不在 Stage B 调用它：Stage A 在生成 DTBO 前已执行完整 clean；Stage B 不再调用任何 clean target，避免误删 Stage A 输出。NC static staging regression 已加入断言：Stage A 负责 clean，Stage B 不得调用 `clean`/`clean-module`，不得重编译/合并 overlay。两者覆盖 hook 顺序、Stage A/Stage B 边界、默认 DTB helper、extension staging、RootFS installer、cache/recovery 与 provenance 静态检查。完整 Armbian build 尚未执行；仍需在真实构建中验证 Stage A 实际输入/输出、最终 linux-dtb DEB 内容和 TF 镜像默认 DTB。


## 15. NB / NC 公共 helper 收敛（2026-12-19）

逐文件内容对比确认以下两组文件在 NB / NC 原实现中完全相同，且输入/输出契约稳定，已抽取至明确的 common 命名空间：

| Common path | NB/NC 调用位置 | 说明 |
|---|---|---|
| `scripts/common/install-build-dependencies.sh` | NB/NC 的 `prepare-armbian-build.sh` | Ubuntu Noble 隔离 APT mirror 与 host dependency bootstrap；保留签名校验和 fail-closed 行为 |
| `scripts/common/armbian/panther-x2-eth0.sh` | NB/NC 的 `prepare-armbian-build.sh` | Panther X2 onboard Ethernet 的 Armbian final-rootfs systemd .link extension |

对应的 NB / NC 目录副本已删除，两个流程都通过 common 路径引用；各自 workflow path filters 已加入 common 路径，NC static regression 会检查 common/NB/NC shell syntax 和两流程调用边界。

Kernel source resolver 虽然原始代码高度相似，但 NB 与 NC 使用独立的排除版本策略文件（分别为 `config/panther-x2-nb-excluded-kernel-versions.txt` 与 `config/panther-x2-npu-excluded-kernel-versions.txt`），因此保留两个独立 resolver，禁止通过一个隐含 NB policy 的 common resolver 造成流程耦合。

NB preparation 不包含 NPU 变量或 NPU extension 操作；共享 board config 默认 `PANTHER_INCLUDE_NPU_SUPPORT="no"`，NC preparation 才根据自身显式 workflow input 将其切换为 `yes`。

最新 NC native staging static validation Run `50487951375` 和 RootFS regression Run `50487951370` 均通过，head `1cd200719035c4a7b0f4f22bce46cddf9e12a5c7`；覆盖 common helper 抽取、NC resolver 独立 exclusion policy、NC repository boundary、Armbian Stage A/B、RootFS package handoff 和静态/YAML 检查。NB base-system boundary regression Run `50487951389` 通过，覆盖 NB shell syntax、NB NPU-free workflow、NB resolver/APT tests 和 shared helper path。


## 16. 当前交付状态与 PR 入口（2026-12-19）

### 当前分支 / PR

- 系统仓库重构分支：`refactor/npu-system-boundary-20261219`；最新代码测试 head 为 `db74d957e03934672e39d31944a3d2815d06ef0f`，其后的提交仅更新文档和 Run ledger。
- 系统仓库 Draft PR #22：`refactor/npu-system-boundary-20261219` → `fix/npu-rootfs-install-provenance`（以 PR #21 当前 head 为 base，避免重复包含 PR #21 的变更）。
- NPU 仓库重构分支：`refactor/panther-npu-boundary-20261219`；最新代码测试 head 为 `245c173b5c7ae0ec43ead80781f34b65a4f1b426`，其后仅有文档更新。
- NPU 仓库 Draft PR #4：`refactor/panther-npu-boundary-20261219` → `main`。
- 两个 PR 均为 Draft / Open；均未合并。NPU PR #4 的 push/PR tooling validation Run `50489734755` SUCCESS，覆盖 Runtime installer/smoke-test 与 Makefile contracts；generic OrangePi 3B module smoke build 已改为 manual `workflow_dispatch` only，不再在 PR 事件中运行。早期 Run `50489375820` 的 Linux 7.3.8 兼容失败仅作为非目标环境历史记录，不构成 Panther X2 / 6.1.195 结论。

### 当前回归证据

| 流程 | Run ID | 结论 | Head |
|---|---:|---|---|
| NC native staging static validation | `50489893126` | SUCCESS | `db74d957e03934672e39d31944a3d2815d06ef0f` |
| NC RootFS regression | `50489897906` | SUCCESS | `db74d957e03934672e39d31944a3d2815d06ef0f` |
| NB base-system boundary regression | `50489897904` | SUCCESS | `db74d957e03934672e39d31944a3d2815d06ef0f` |

以上只证明静态、脚本和 RootFS 测试桩回归；不代表真实 Kernel/RKNPU build、最终 linux-dtb DEB、完整 RootFS image 或 TF 镜像已验收。NB #44 后续 NB build workflow #45–83 的完整 Run ID、commit、结论、失败阶段和 Artifact 元数据已记录于 `docs/archive/2026-12/nb44-followup-implementation/NB-44-FOLLOWUP-RUN-LEDGER-20261219.md`；这些运行不再作为活动执行路径或 NC 输入。

### 尚未完成 / 不得误报

- 未运行完整 NC Armbian 6.1.195 构建。
- 未实证当前生产 pin 的 RKNPU module ELF、modpost、vermagic 和 ABI。
- 未实证 Stage A 生成的默认 DTB 最终进入 linux-image/linux-dtb DEB 与 TF 镜像。
- 未生成 6.1.195 完整 TF flashable image Artifact。
- RKNN Runtime v2.5.0 许可审查和 ARM64 Git blob identity 已完成；用户同意后本地获取/安装工具和 model-backed C API 初始化/query/destroy smoke-test 工具均已实现但未执行；本地 SHA256 固定值、driver/Runtime 兼容性和设备推理仍待验证。Runtime 不进入当前 NPU DEB。
- 未刷写 SU08G、SN64G 或 eMMC，未修改 Panther X2 实机。

NC full build workflow 只允许在 `workflow_dispatch` 下，并对 PR #21 源分支和本次已审查的 refactor 分支做精确 branch allowlist；没有新增 push/PR 自动构建触发器。
