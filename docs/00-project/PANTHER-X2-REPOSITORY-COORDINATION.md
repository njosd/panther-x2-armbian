# Panther X2 主项目：仓库与工作方向协同说明

更新时间：2026-12-18

## 1. 统一项目归属

Panther X2 是一个统一主项目。系统平台与 NPU 驱动适配是同一目标下的两个技术工作方向，不是两个互不相关的产品或独立项目。

最终目标是在同一台 Panther X2（RK3566）设备、同一套受控系统基线上，完成系统启动与运行、NPU 驱动、RKNN 推理及长期运行能力的组合验收。

## 2. 两个工作方向的固定名称

### Panther X2 系统平台

- 主仓库：[`njosd/panther-x2-armbian`](https://github.com/njosd/panther-x2-armbian)
- 职责：Armbian 系统构建、内核来源与版本、DTS、Bootloader/启动链、基础系统、网络、存储及系统级 CI。
- 这里维护 Panther X2 的系统基线、总体路线、硬件证据和最终验收记录。

### Panther X2 NPU 驱动适配

- 驱动仓库：[`njosd/rknpu-module`](https://github.com/njosd/rknpu-module)
- 上游参考仓库：[`w568w/rknpu-module`](https://github.com/w568w/rknpu-module)（只读参考，不向上游直接写入）。
- 职责：RKNPU out-of-tree 模块源码适配、Linux 内核 API 兼容、IOMMU/Job/复位路径、驱动构建 CI 和驱动级验证。
- 驱动仓库中的改动必须记录适用的内核基线；驱动编译通过不等于 Panther X2 实机功能通过。

## 3. 名称使用规则

本文中的“系统平台”和“NPU 驱动适配”是两个工作方向的正式名称。

它们不替代或重命名仓库中历史归档使用的旧项目编号、阶段编号或报告名称。历史目录和报告为保持证据可追溯性，不因本次命名调整而批量改名。

日常讨论和新文档不得再用“项目 A / 项目 B”指代上述两个工作方向，避免与历史归档中的同名编号混淆。

## 4. 跨仓库协作规则

1. **系统平台仓库是总协调入口**：总体状态、系统基线、跨仓库依赖和最终实机验收结论在此维护。
2. **驱动仓库是驱动源码工作区**：驱动实现、补丁、驱动 CI 和驱动专属审查记录在此维护。
3. **不复制权威资料**：另一仓库只保留职责说明和指向链接；详细实现及日志以其所属仓库为准。
4. **变更必须关联基线**：驱动补丁记录目标内核版本/源码基线；系统内核变化时，重新评估驱动兼容性，不默认兼容。
5. **状态分层记录**：源码审查、补丁应用、CI 编译、模块加载、NPU 推理、复位恢复和长期稳定性分别记录，不以某一层通过替代其他层。
6. **跨仓库变更保持最小化**：只修改与当前问题直接相关的文件；不为了文档统一而批量重命名历史资料。

## 5. 当前 NPU 驱动适配状态（2026-12-18）

当前驱动仓库的三个堆叠 PR 已完成关系收敛，现只保留一个权威候选 PR：

- **PR #1：已关闭（superseded）**。A3b IOMMU fail-closed / soft-reset / domain-reference 保护提交已完整包含在 PR #3 的祖先历史中。
- **PR #2：已关闭（superseded）**。Panther legacy driver fixes migration（hrtimer/remove、DMA-BUF namespace、shared IRQ、GEM compatibility）已完整包含在 PR #3 的祖先历史中。
- **PR #3：唯一保留的综合候选，Draft / Open / 未合并**。已将 base 从 PR #2 的分支调整为 `main`，head 为 `work/rknpu-a2b-a3-minimal-recovery-20261217`，head SHA `faa9d47198ca50170caea711e2f353ecc8ae69a8`。

关系核对证据（GitHub compare）：
- PR #1 head `1a5f5f096d0a4d5a5c5cdfed774c7f130126789f` 是 PR #3 的祖先；PR #3 相对该点增加 94 个提交，无分叉。
- PR #2 head `3419553ca18188461dee9f4253729324d978d6e8` 是 PR #3 的祖先；PR #3 相对该点增加 73 个提交，无分叉。
- PR #3 已重定向到 `main`。当前比较为 104 commits ahead / 3 behind；落后的 main 提交是此前核实过的 README-only 更新。GitHub 当前报告 mergeable=true。
- PR #1、#2 关闭时均附有 superseded 说明；提交历史没有删除。不要重新打开或分别合并这两个 PR。

PR #3 综合范围：
1. A3b IOMMU fail-closed、软复位与 domain reference 保护；
2. Panther legacy driver API/IRQ/GEM 兼容迁移；
3. 单核 timeout、reset、IRQ、job 生命周期恢复；
4. Panther X2 base-resource、默认启用 IOMMU、OPP/Devfreq 三层 DTBO 及有序构建验证。

构建证据：
- Panther NB #44 / Linux 6.1.194 驱动构建与 DTBO 验证：run `50075500590`，job `154381964080`。
- 已验证模块编译/链接/modpost、模块元数据、AArch64 ELF，以及三层 DTBO 编译、叠加和结构断言。
- 精确测试源码为 `8be8d4ad3885b0480a5aae4619392fff89230698`；PR #3 head 后续提交中有文档更新。该证据仍只覆盖 6.1.194 编译与静态结构，不是实机运行验证。

**PR #3 的合并门槛不包含实机验证。** 所有 RKNPU 驱动功能目前均尚未进行 Panther X2 实机验证；正式包正是后续实机验收的输入，因此不得以“尚未实机验证”为由阻止源码整合或正式打包。当前正确顺序为：完成 PR #3 综合源码审查与必要修正 → 完成驱动/平台 CI 和正式 Debian 包验收 → 在源码与包审查通过且无已知阻断问题后，将 PR 转为 Ready for review 并合并 → 核对合并后的 main 源码身份并更新 Panther 包 pin → 生成最终目标内核基线的正式包 → 经用户明确授权后开展实机验证。实机验证项目包括模块加载与 NPU probe、IOMMU/DMA、OPP/Devfreq/SCMI、RKNN inference、timeout recovery 和 reset。当前 6.1.194 证据仅为历史编译基线；最终交付仍须达到 6.1.195 或更高。

当前 PR 入口：[rknpu-module PR #3](https://github.com/njosd/rknpu-module/pull/3)。PR #1、#2 仅作为已关闭的历史记录保留。

## 6. 统一验收原则

最终验收必须回到 Panther X2 实机，并记录准确的内核源码/版本、DTS、驱动 commit、模块构建结果、Runtime 版本和测试结果。至少区分：

- 已验证：有可复核的构建日志或实机证据。
- 静态审查确认：源码/配置检查支持，但未经过运行时验证。
- 待验证：尚无足够证据。
- 推测：用于指导调查，不作为结论。

未经明确授权，不安装软件、不修改实机系统配置、内核、驱动或网络服务；不影响现有服务和正在进行的存储测试。


## 7. RKNPU driver-source mainline integration — consolidated PR #3 (2026-12-18)

The driver repository has been reorganized. PR #1 and PR #2 are **closed as superseded**; their commits remain ancestors of the sole retained consolidated candidate, PR #3. Neither #1 nor #2 should be reopened or merged separately.

| Item | Current state | Required next action |
|---|---|---|
| PR #1 — A3b IOMMU fail-closed / soft-reset recovery | Closed, not merged; head 1a5f5f096d0a4d5a5c5cdfed774c7f130126789f is an ancestor of PR #3 | Historical/superseded only. |
| PR #2 — Panther legacy driver fixes migration | Closed, not merged; head 3419553ca18188461dee9f4253729324d978d6e8 is an ancestor of PR #3 | Historical/superseded only. |
| PR #3 — consolidated candidate | Open, Draft, base main, head faa9d47198ca50170caea711e2f353ecc8ae69a8; mergeable at last check | Complete consolidated source review, resolve findings, run applicable CI and package acceptance; then Ready/review/merge. |
| NB 6.1.194 module build | Passed in Panther run 49985799206; later consolidated build/DTBO evidence in run 50075500590 | Historical compile/structural evidence only; do not repeat identical tests without changed inputs. |
| Panther NPU package source pin | 8be8d4ad3885b0480a5aae4619392fff89230698 | After PR #3 merge, compare against final driver main and update the pin only after source identity and package inputs are validated. |

Migration inventory: 0002 hrtimer/remove, 0003 DMA-BUF namespace, 0004 shared-IRQ validation and GEM compatibility are migrated into driver source; Panther copies remain provenance-only. 0001 devfreq-disable is not migrated because rknpu_devfreq.o compiled without it; devfreq runtime remains unverified. Keep board DTS, platform clock/power/IOMMU descriptions and kernel-side support in the Panther repository.

**Correct merge/validation order:** consolidated source review → required CI and formal Debian package acceptance → merge PR #3 when source review and CI/package gates pass → verify final driver main identity and reconcile the Panther package pin → build the final package against the selected delivery kernel (6.1.195 or later) → only after explicit user authorization, perform Panther X2 hardware validation. The lack of hardware validation is expected at this stage and is **not** a pre-merge or pre-package blocker. No device access, installation, overlay application, firmware write, SCMI RATE_SET or deployment is authorized by this repository work.

## 8. Kernel security release floor — CVE-2026-145930 (2026-12-18)

The newly disclosed Dirty Wrap kTLS privilege-escalation vulnerability (CVE-2026-145930) is fixed upstream in these stable releases:

- Linux 6.1.y: **6.1.195 or later**.

Linux 6.18.y: **6.18.68 or later** (historical reference only; 6.18 is not an active Panther X2 route).

Release decision:
- If Panther X2's final delivered kernel remains on 6.1, upgrading the current 6.1.194 baseline to at least 6.1.195 is mandatory before release.
- Linux 6.18 is currently excluded from the Panther X2 build and delivery plan because prior tests did not establish working network connectivity on this machine. Reopen only through a separately approved investigation.
- Current 6.1.194 compile/build evidence remains valid for that exact historical baseline, but must not be relabelled as evidence for 6.1.195.
- This is a release security floor, not authorization to change the current working branch or Panther device now.

Before release, pin the exact stable source, rebase Panther patches, rebuild kernel/DTBs and RKNPU against the exact matching headers/config/Module.symvers, then validate the selected boot and NPU gates. Any physical-device validation requires separate explicit authorization. Do not use disabling kTLS as the final product solution.


## 9. Active Panther X2 kernel line decision — 2026-12-18

The active system-platform and NPU integration route is restricted to **Linux 6.1.y**. Prior Panther X2 testing did not establish working network connectivity on Linux 6.18, so 6.18 is not an active candidate for builds, driver migration, package validation, or delivery. The successful 6.1.194 evidence remains the current historical compile baseline; final delivery must move to 6.1.195 or a later 6.1.y stable release to meet the security floor. This decision does not authorize a kernel upgrade or any physical-device operation. Do not repeat 6.18 network troubleshooting unless the user explicitly reopens that work.
