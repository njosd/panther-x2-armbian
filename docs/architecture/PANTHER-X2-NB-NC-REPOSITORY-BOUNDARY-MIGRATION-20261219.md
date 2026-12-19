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
- 当前 NC workflow 仍引用 `tests/panther-x2-nb/` 和 `scripts/panther-x2-nb/`。这是本次需要纠正的目录边界问题。
- 当前 NB workflow 仍声明 NPU 相关输入/变量，并执行 NPU extension preparation/test。此行为与 NB 不负责 NPU 集成的权威分工冲突，必须单独审查并拆除 NPU 职责；不能因此删除或停用 NB 基础构建流程。

### Scripts

- `scripts/panther-x2-nb/` 当前包含基础构建准备、源码解析、依赖安装、Kernel 构建材料导出，也混入 NPU extension 和 NPU package builder。
- `scripts/panther-x2-npu/` 存在一套历史 NC/NPU 实现副本，与 `panther-x2-nb` 中同名文件有内容分叉。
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

- 当前 `tests/panther-x2-nb/` 同时包含源码 resolver、APT 镜像回退、NPU extension、NPU artifact cache、package callback、RootFS 集成测试。
- NC workflow 直接调用其中部分测试，造成测试归属混淆。
- 应将测试按被测组件/流程归属拆分为 NB 专属、NC 专属或 common；不能仅按当前父目录名称决定归属。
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
