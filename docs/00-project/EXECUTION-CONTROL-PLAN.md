# Panther X2 构建与 RKNPU 项目执行控制计划

状态：ACTIVE  
更新日期：2026-12-18  
当前优先目标：**完成 RKNPU 驱动 PR #3 的 L2 CI 验证，然后完成 PR #3 合并。**  
后续目标：复用同一套 Armbian 共用构建流水线完成整体打包，再进入经单独授权的 Panther X2 实机验证。

## 1. 不可偏离的总目标

建立一套基于固定版本 Armbian Build Framework 的 Panther X2 共用构建体系。内核、驱动、平台 DTS/DTBO 与 NPU 软件包使用同一套实现和输入管理；通过明确的阶段截断点，支持源码准备、补丁、内核构建、外部模块、软件包和系统镜像等不同阶段的独立验证及跨 Job 交接。

当前不是重新研究 Armbian 的阶段。已有研究优先作为实施依据，只有当前任务遇到具体阻塞时才补充研究。

## 2. 固定优先级

1. **P5 — RKNPU PR #3 L2 CI：第一优先级。**
   针对 `njosd/rknpu-module` PR #3 当前 HEAD，使用固定的 Panther Linux 6.1.194 构建输入完成外部模块编译及 modpost 验证。
2. **P6 — PR #3 合并准备与合并：第二优先级。**
   L2 通过后，完成 PR #3 当前 HEAD 的 L1 审查及适用的 L3 证据核对，确认保护条件满足后，将 PR 标记为 Ready 并合并。不得把尚未完成的未来 L4 或实机验证擅自增加为该驱动源码 PR 的合并门槛；以 PR 自身声明的适用门槛和统一 CI 标准为准。
3. **P7 — 共用 Armbian 流水线整体打包：后续。**
   PR 合并后，更新平台仓库的生产驱动 pin（使用合并后的最终 commit），再沿共用流水线完成 Kernel、Headers、RKNPU 模块、NPU 软件包及系统打包验收。
4. **P8 — Panther X2 实机验证：最后。**
   仅在整体打包产物和验证计划准备完成后，另行取得用户对具体设备操作的明确授权，再执行实机验证。

任何工作不得跳过上述优先级。P7/P8 的研究或准备不得阻塞当前 P5/P6，除非发现直接影响当前阶段正确性的具体问题。

## 3. 共用构建流水线（长期技术架构）

共用流水线的阶段概念如下；各阶段通过受控截断点输出可验证产物，不为每个阶段复制一套独立构建实现：

1. 固定 Armbian Framework、Kernel 源码与工具链身份。
2. 配置准备及 Panther 输入准备。
3. Panther patches / DTS 选择与应用。
4. Kernel 配置、Kernel 编译。
5. Kernel / Headers / Module.symvers 等产物及 provenance。
6. RKNPU 外部模块编译。
7. NPU Debian 软件包集成。
8. Armbian 原生系统镜像打包。
9. 单独授权的实机验证。

已完成的源码 S1/S2 跨 Job 验证、Hook 生命周期静态审查、Patch 输入闭包和 Artifact Hash 研究均作为既有成果复用。不得为了“重新确认”而重复执行没有输入变化的测试。

## 4. 当前 P5 状态

### 固定 L2 目标输入（以本次运行前再次核对为准）

- Driver repository：`https://github.com/njosd/rknpu-module.git`
- Driver PR：`#3`
- 已记录 PR HEAD：`c8209d42f7d35ffda13980ac871acce70d01db3c`
- Kernel repository：`https://github.com/unifreq/linux-6.1.y.git`
- Kernel commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Kernel release：`6.1.194-legacy-rockchip64`
- Armbian Framework：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Headers 来源 NB run：`49060568694`
- Headers artifact：`panther-x2-nb-6.1.194-kernel_default-jp_tvbox-debs`
- Headers DEB SHA256：`d3554e333d5a0cf6f1b586149f81174b333bd91b6b3bd1bcadc037f8d7b9c861`
- L2 workflow：`.github/workflows/test-rknpu-pr3-l2-6.1.194.yml`（`workflow_dispatch` only）
- 当前 Headers artifact ID：`16656840085`，未过期，GitHub 显示到期时间 `2027-01-12T04:31:22Z`。
- L2 说明：`docs/00-project/PR3-L2-6.1.194-VALIDATION.md`

已有证据：
- S1/S2 真实 Kernel 源码跨 Runner 快照：**VERIFIED**。
- Headers provenance / package identity 的既有核验：**VERIFIED（针对记录的 NB artifact）**。
- L2 Workflow source/output-tree 修正：**已提交并静态回读**。
- 旧 L2 尝试：在 modules_prepare 阶段失败，外部模块编译未开始；不能算驱动编译失败。
- 修正后的 L2 workflow 新运行：**PENDING / NOT RUN**。当前会话的 GitHub connector 没有 workflow-dispatch 写入能力，因此需从 GitHub Actions 页面手动触发；不得把静态回读写成 CI 已运行。
- 当前 PR #3 L2 PASS：**NOT VERIFIED**。

注意：`8be8d4ad3885b0480a5aae4619392fff89230698` 是平台生产 Extension 当前 pin；`c8209d42f7d35ffda13980ac871acce70d01db3c` 是 PR #3 L2 候选 HEAD。两者角色不同，不得混用。

### P5 完成标准

- 运行前确认 PR #3 HEAD 未变化；若变化，先重新锁定候选 SHA 并更新 L2 输入。
- 确认 NB headers artifact 仍可下载且 provenance、SHA256、release、架构、`.config`、`Module.symvers` 均匹配；若过期，不得静默替换。
- 使用修正后的 Workflow：Kernel 源码树作为 `KSRC`，headers/build tree 作为 `O=$KDIR`。
- 外部模块编译及 modpost 成功。
- 检查模块 AArch64 ELF64、名称、vermagic。
- 保存完整日志、输入身份、配置与 Module.symvers hash、模块文件及 SHA256。
- 结果同步到验证文档和项目状态索引，并回读仓库提交。

如果失败，只修复失败阶段的具体原因；保持在 P5，不重新启动已通过且输入未变化的前置验证，不扩大到整体打包。

## 5. P6 — PR #3 合并门槛

目标 PR 是 **`njosd/rknpu-module` 的 PR #3**（不是 Panther 平台仓库中编号相同的其他 PR）。

合并前：
1. 当前 HEAD 的 L1 审查完成。
2. 当前 HEAD 的目标 Kernel 6.1.194 L2 通过。
3. PR 声明的三层 Panther X2 DTBO / Base DTB 相关 L3 证据完成核对；历史测试不能自动替代当前 HEAD 的证据。
4. 日志、产物、hash、provenance 和未执行项目均记录清楚。
5. PR 从 Draft 转为 Ready；确认最终合并策略并合并。
6. 记录最终 main commit SHA。

不得在合并前提前修改平台生产 pin。合并后单独提交平台仓库 pin 更新，并保留从 PR HEAD 到最终合并 commit 的可追溯关系。

## 6. P7/P8 后续边界

P7 整体打包将复用同一 Armbian Extension、补丁、DTS/DTBO 和软件包实现。重点包括 Kernel / Headers、三层 NPU overlay（base-resource → iommu → opp-devfreq）、IOMMU、OPP/devfreq、RKNPU 模块、RKNN Runtime 依赖、NPU 包保护门、Artifact Hash 与 provenance。当前保护门未解除前，不得声称完整 NPU 软件包流水线已通过。

P8 实机验证必须单独授权。CI 成功不构成刷写、安装、模块加载、overlay 应用或设备配置变更授权。

## 7. 执行纪律（每轮必须遵守）

每轮开始先读取本文件及当前阶段记录，并只回答/执行：
- 当前阶段与唯一当前任务；
- 已有且可复用的证据；
- 本轮必要操作；
- 明确完成标准。

执行规则：
- 只推进当前阶段；新发现的问题先归类记录，不擅自变成新主线。
- 不重复已有、输入未变化且可复核的测试。
- 不擅自增加前置条件或改变阶段顺序。
- 只读检查可在任务范围内执行；仓库修改应说明文件和目的，完成后回读；CI 运行、编译及实机操作遵守相应授权边界。
- 若必须改变计划，先说明原因、影响和最小替代方案，等待用户决定。
- 用户说“继续”表示继续当前阶段的下一项计划任务，不代表授权跳阶段或扩大范围。
- 每项有实质结果的工作及时同步仓库。

每轮结束固定汇报：
1. 当前阶段；
2. 本轮完成；
3. 验证状态（VERIFIED / STATIC_REVIEWED / FAILED / PENDING / NOT_RUN / N/A）；
4. 仓库提交 SHA 及回读结果；
5. 当前阻塞；
6. 唯一下一步。

## 8. 验证状态术语

- **VERIFIED**：有精确输入对应的可复核实际结果。
- **STATIC_REVIEWED**：仅静态审查确认，不代表实际执行。
- **FAILED**：实际验证失败，须注明失败阶段。
- **PENDING**：尚待执行或补充证据。
- **NOT_RUN**：本次未执行。
- **N/A**：明确不适用并说明理由。

不得以“整体通过”掩盖未通过或未执行的阶段。
