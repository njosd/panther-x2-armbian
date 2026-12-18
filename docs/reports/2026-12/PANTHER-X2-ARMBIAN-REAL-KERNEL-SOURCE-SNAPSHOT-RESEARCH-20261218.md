# Panther X2 Armbian 真实内核源码快照研究（2026-12-18）

更新日期：2026-12-18  
状态：**合成仓库 S1/S2 已验证；真实 Panther 6.1.194 源码 S1/S2 workflow 已建立，等待 Actions 实际运行。**  
范围：仅 GitHub Actions 临时 Runner；不修改 Panther 实机、生产 NB workflow、内核配置、DTS、驱动或网络服务。

## 1. 目标与边界

本研究验证 NPU L2 后续跨 Job 构建所需的源码传输机制：在一个 Runner 中准备精确内核源码并导出 Git 元数据，在另一个独立 Runner 中恢复，再通过固定版本 Armbian 原生 Git/worktree 接口检出同一 commit。

本阶段只验证**补丁前源码树**。不执行 `kernel_copy_extra_sources`、`kernel_maybe_clean`、`kernel_main_patching`、内核配置、Kbuild、模块编译或 Debian 打包。

## 2. 固定输入身份

| 项目 | 固定值 |
|---|---|
| Panther NB 基线 | NB #44 / Linux 6.1.194 |
| Kernel source | `https://github.com/unifreq/linux-6.1.y.git` |
| Source branch | `main` |
| Source commit | `617de09a01778f2dd32faab2a3dc2630bded7eeb` |
| Kernel Makefile version | `6.1.194` |
| Panther DTS | `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts` |
| Panther DTS blob | `5d0ce802558c20ee5d142197a4cb24313bd8277d` |
| Armbian Framework | `3f3849bf50bfadff94d0d488eb968bdaf970dc72` |

以上 commit/version/DTS blob 已通过 GitHub 源码对象核对；NB #44 的项目基线也固定记录了同一 kernel commit。

## 3. 已完成：合成 Git 仓库跨 Job S1/S2

Actions Run [#50239003257](https://github.com/njosd/panther-x2-armbian/actions/runs/50239003257) 已成功完成：

- S1 Full 与 Shallow 两种合成仓库均通过 Armbian 原生 `kernel_prepare_git()` checkout。
- `.git` 元数据归档成功并上传。
- S2 在独立 Runner 下载并恢复快照。
- 原生 `git_oras_tree_prepare_from_gitball()` 识别恢复后的完成标记。
- 原生 `kernel_prepare_git()` 从本地对象库检出精确 commit。
- Full/Shallow 状态及快照 SHA-256 均保持一致。

**证据等级：已验证（合成仓库 Git 机制）。** 该结果不能替代真实 Panther kernel 仓库验证。

## 4. 真实源码采用 NB resolver 的实际克隆形态

固定 NB resolver `scripts/panther-x2-nb/resolve-kernel-source.sh` 使用：

- `git clone --filter=blob:none --no-checkout --single-branch --branch main`
- 随后 `git fetch --filter=blob:none origin main`
- 不使用 `--depth`，因此这是**完整 commit 历史 + `blob:none` partial clone**，不是 shallow clone。

本轮真实源码实验按此形态准备缓存，并将 Armbian 原生 `kernel_prepare_git()` 所需的初始本地分支 `master` 指向固定 Panther commit。这样测试的是 NB 实际 resolver 的源码缓存形态，不把它误称为 Armbian ORAS Full/Shallow gitball。

GitHub API 报告该源码仓库大小约 354,434 KB；采用 `blob:none` 是为了避免在克隆阶段无差别下载全部历史 blob。目标 commit checkout 后，会单独枚举该 commit 的完整递归文件树并检查所有 blob 对象确实存在，防止只保存 commit/tree 元数据却遗漏目标源码文件。

## 5. 新增真实源码验证 Workflow

- Workflow：`.github/workflows/validate-panther-real-kernel-source-snapshot.yml`
- Script：`scripts/research/validate-panther-real-kernel-snapshot.sh`
- 入口：手动 `workflow_dispatch`
- Runner：两个独立 `ubuntu-24.04` Job
- Framework：固定 commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Artifact：只传输 `.git` 元数据 tar、manifest 和 S2 结果；保留 3 天
- 不使用 Docker，不调用生产 `compile.sh build`，不执行 sudo 或设备操作。

### S1：真实源码准备与快照导出

1. 按 NB resolver 的 `blob:none`、完整历史方式克隆固定源码仓库。
2. 验证 `617de09a...` 存在且属于 `main` 历史。
3. 验证 Makefile 为 `6.1.194`，Panther DTS blob 与固定值一致。
4. 调用固定 Armbian `kernel_prepare_git()`。
5. 验证 `checked_out_revision` 和工作树 HEAD 都精确等于 `617de09a...`。
6. 验证工作树 clean、无暂存差异，并检查目标 commit 的全部文件 blob 已在本地对象库中。
7. 删除临时 linked worktree，保留源码缓存 `.git`，导出确定性 tar 和 SHA-256。

### S2：独立 Runner 恢复与无网络 checkout

1. 下载 S1 Artifact，在全新工作目录恢复 `.git`。
2. 验证归档 SHA-256、Framework/source identity、partial-clone 元数据和完成标记。
3. 在检查对象前将 promisor remote 改为不存在的本地 URL，避免缺失 blob 时访问外网。
4. 调用固定 Armbian `git_oras_tree_prepare_from_gitball()`，要求识别现有缓存标记，不得尝试 ORAS 下载。
5. 调用固定 Armbian `kernel_prepare_git()`，要求从本地对象库 checkout 精确 commit；`improved_git_fetch()` 和 ORAS 下载入口均 fail-closed。
6. 验证工作树 clean、目标 DTS blob/全部目标文件 blob、历史状态和 worktree 注册关系。

## 6. 关键实现约束

- **不使用 `OFFLINE_WORK=yes`。** 固定 Framework 的 `fetch_from_repo()` 在该模式下会跳过与 `GIT_EXPECTED_SHA1` 对应的精确 commit 解析/比较；它不等于“离线且精确 checkout”。S2 使用正常 expected-SHA 路径，并要求 commit 已存在于本地对象库。
- S2 同时将 promisor remote 和 `KERNELSOURCE` 指向不存在的本地 URL；若缺少目标 blob 或 commit，测试应失败，而不是从网络补齐。
- `.git/armbian-bare-tree-done` 是 Armbian gitball 缓存识别标记。真实源码实验使用其原生路径，但不会触发实际 ORAS 下载。
- `kernel_prepare_bare_repo_decide_shallow_or_full()` 本轮不执行：它依赖 runner 存储/空间决策和 ORAS 配置；NB resolver 的 `blob:none` 缓存形态与 Armbian ORAS Full/Shallow gitball 是不同层次，不能混为同一测试。

## 7. 尚未验证与下一阶段

| 项目 | 当前状态 |
|---|---|
| 合成 Git Full/Shallow S1/S2 | 已验证，Run #50239003257 |
| 真实 Panther 6.1.194 源码 S1 | Workflow 已建立，待运行 |
| 真实源码跨 Runner S2 | Workflow 已建立，待运行 |
| `kernel_copy_extra_sources` 实际 Hook | 未验证 |
| `kernel_maybe_clean` 实际清理语义 | 未在真实源码流程中验证 |
| `kernel_main_patching` / Panther patch stack | 未验证 |
| 补丁后源码快照 | 未验证 |
| 最终 `.config` / `Module.symvers` / headers 快照 | 未验证 |
| L2 module / DTBO / Debian package | 未在本研究中执行 |

真实源码 S1/S2 通过后，下一阶段才按 `compile_kernel()` 的原生顺序验证 S2 patch 前置步骤：`kernel_copy_extra_sources` → `kernel_maybe_clean` → `kernel_main_patching`。应先核实每个 Hook 的输入/副作用，再导出补丁后快照；不能把 `PATCH_ONLY=yes` 当作自动生成可移植快照的机制。

## 8. 安全边界

- 只操作 GitHub Actions 临时 Runner 和仓库研究脚本/文档。
- 不修改 Panther 192.168.9.6，不写 eMMC/TF，不安装/加载驱动，不应用 NPU Overlay。
- 不修改 `.github/workflows/build-panther-x2-nb.yml`、NB #44 生产输入或当前生产 kernel pin。
- 不重复已经通过的合成 Git Full/Shallow 测试。
- 当前结论只覆盖源码 Git 元数据快照和原生 checkout，不代表真实 Armbian kernel build 或 NPU 模块 ABI 已验证。
