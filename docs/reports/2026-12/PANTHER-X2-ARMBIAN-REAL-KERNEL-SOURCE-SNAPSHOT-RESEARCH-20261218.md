# Panther X2 Armbian 真实内核源码快照研究（2026-12-18）

更新日期：2026-12-18  
状态：**真实 Panther 6.1.194 源码 S1/S2 均已通过独立 Runner Actions 验收（Run #50240498282）；进入补丁阶段前的验收门已关闭。**  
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
| 真实 Panther 6.1.194 源码 S1 | VERIFIED — Run #50240498282 |
| 真实源码跨 Runner S2 | VERIFIED — Run #50240498282 |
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


## 9. 真实源码 S1/S2 Actions 实际验收（2026-12-18）

**总结果：PASS。** GitHub Actions Run [#50240498282](https://github.com/njosd/panther-x2-armbian/actions/runs/50240498282) 在 `main` 分支由 `workflow_dispatch` 触发，run conclusion 为 `success`。本次运行对应仓库 HEAD `f345e3ee9e4356f05a36cfc80ca77a62183c220f`。

### S1 — 真实源码准备与快照导出：PASS

- Job：`154951697598`，所有步骤 success。
- 使用 NB #44 固定源码源 `https://github.com/unifreq/linux-6.1.y.git`。
- 真实源码 commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`；Makefile version：`6.1.194`。
- 克隆形态：完整历史（`shallow=false`）+ `partial_filter=blob:none`。
- 目标 commit 历史提交数：694；目标 commit 文件 blob 数：79,130。
- S1 日志明确输出 `REAL_SOURCE_S1_PASS`。
- 上传 Artifact：`panther-real-kernel-source-snapshot-s1`，ID `17200858421`，大小 264,448,910 bytes。
- Artifact ZIP SHA-256：`1f4cba837498c209c2170afef2ca38809f1e042758417d2486cea974bc8c07d1`。

### S2 — 独立 Runner 恢复与离线原生 checkout：PASS

- Job：`154952167683`，所有步骤 success。
- S2 使用独立 Runner（与 S1 不同云区域/执行环境），成功下载 S1 Artifact。
- 下载后 ZIP SHA-256 与 S1 上传摘要完全一致：`1f4cba837498c209c2170afef2ca38809f1e042758417d2486cea974bc8c07d1`。
- 固定 Armbian Framework commit：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- S2 日志明确输出 `REAL_SOURCE_S2_PASS`，恢复后源码 commit、版本、partial-clone 状态、79,130 个目标 blob 与 S1 一致。
- S2 上传验证清单 Artifact：`panther-real-kernel-source-snapshot-s2-validation`，ID `17201588247`，大小 342 bytes；ZIP SHA-256：`c7ebfb6db2686c0fcbeec1398dbb08681d028e6a73aa5b31a494d0a091686689`。

### 验收判定

| 验收项 | 结果 |
|---|---|
| 真实 NB #44 Panther 6.1.194 源码，而非合成仓库 | PASS |
| S1 完整历史 + blob:none 真实缓存形态 | PASS |
| 固定 commit / Makefile version / 目标文件 blob 完整性 | PASS |
| S1 快照 Artifact 上传 | PASS |
| 独立 Runner 下载与 ZIP digest 一致 | PASS |
| S2 无网络补齐前提下恢复并调用 Armbian 原生 checkout | PASS |
| S2 验证清单上传 | PASS |
| 内核编译 / patch stack 执行 | NOT RUN（符合本阶段边界） |

**阶段结论：真实源码 S1/S2 已通过。** 此结果关闭“真实源码跨 Job 快照与原生 checkout”门禁；它不代表补丁已应用、patch stack 已验证、内核已编译或 NPU 模块 ABI 已验收。当前无需重跑合成 Git 测试或本次 S1/S2。

### 下一步边界

进入补丁阶段前，先以本次固定的源码 commit `617de09a...`、NB #44 身份和 Framework commit 为输入，逐项审查并执行真实补丁前置 Hook 的可移植性与副作用：`kernel_copy_extra_sources` → `kernel_maybe_clean` → `kernel_main_patching`。每个 Hook 独立核对输入、输出、清理范围、patch 顺序及可重复性；通过后再设计补丁后源码快照。**本次 PASS 不授权启动 kernel build，也不授权实机操作。**


## 10. Hook 1 — `kernel_copy_extra_sources` 静态审查（2026-12-18）

**判定：当前 Panther 配置路径 NO-OP CONFIRMED（源码静态证据）；Hook 执行本身 NOT RUN。** 不需要为当前 NPU/DTB 方案增加此 Hook。

### 10.1 调用位置与时序

固定 Framework `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的 `lib/functions/compilation/kernel.sh` 中，`compile_kernel()` 顺序为：

1. `kernel_prepare_git` 完成源码 checkout；
2. `call_extension_method "kernel_copy_extra_sources"`；
3. `kernel_maybe_clean`；
4. `kernel_main_patching`；
5. PATCH_ONLY / CREATE_PATCHES 判断；
6. 后续才进入 toolchain/config/build/package。

Extension manager 的 `call_extension_method()` 仅在已经注册的同名 hook 函数存在时调用；没有实现时不执行任何复制动作。

### 10.2 Panther 当前实现核对

- Panther board config 只启用 `panther-x2-eth0`，以及 NPU opt-in 时的 `panther-x2-npu`。
- `panther-x2-eth0` 只实现 `post_post_debootstrap_tweaks__panther_x2_eth0`。
- `panther-x2-npu` 只实现 `artifact_kernel_version_parts__panther_x2_npu`、`artifact_kernel_extra_packages__panther_x2_npu`、`pre_package_kernel_headers__panther_x2_npu`。
- Panther 仓库当前无 `kernel_copy_extra_sources__*` 实现；固定 Framework 的 Rockchip64 family 配置也没有该 Hook 实现。
- 因此按当前 NB/NC Panther extension 集合，Hook 被调用时没有对应函数，行为是 no-op；不会复制额外源码，也不会改写 kernel tree。

### 10.3 关键副作用：该 Hook 不适合直接放入需要保留的源码

固定 Framework 的后续清理语义：

- `kernel_maybe_clean()`：当 `CLEAN_LEVEL` 包含 `make-kernel` 时，在 kernel worktree 执行 `git clean -xfdq`，会删除未跟踪和 ignored 文件。
- `kernel_main_patching_python()`：调用固定 `lib/tools/patching.py`；其 `prepare_clean_git_tree_for_patching()` 将 worktree reset 到 `BASE_GIT_REVISION`，重建 patch branch，并移除 untracked files。
- 所以在 `kernel_copy_extra_sources` 中复制的 tracked 文件修改会被 reset；普通 untracked 文件会被 patching clean 删除；ignored 文件也不能抵御前置的 `git clean -xfdq`（当该 CLEAN_LEVEL 生效时）。

结论：不能把该 Hook 当作“复制后即可供后续 patch/config/build 使用”的持久源码注入点。需要进入最终 kernel tree 的修改应由可追溯 patch/userpatches 管理，或放到 patching 之后、配置读取之前且具有明确 artifact hash 的适当 Hook；不能仅靠早期 copy hook。

### 10.4 验收状态

| 项目 | 状态 |
|---|---|
| 固定 Framework 调用顺序 | SOURCE AUDIT PASS |
| Extension manager 无实现时的行为 | SOURCE AUDIT PASS |
| Panther 当前启用 extension 的 Hook 清单 | SOURCE AUDIT PASS |
| 早期复制内容受后续 reset/clean 影响 | SOURCE AUDIT PASS |
| 在真实 Armbian build 中实际调用该 Hook | NOT RUN |
| 任何源码复制/内核编译 | NOT RUN |

**本项结论：** 当前 Panther 构建不需要实现或运行 `kernel_copy_extra_sources`；保留为 no-op 即可。该 Hook 不作为 NPU 驱动、DTS 或其他必须保留源码的注入路径。没有创建测试补丁，没有运行 kernel build，没有接触实机。

### 10.5 下一项

继续审查 `kernel_maybe_clean`：核实 `CLEAN_LEVEL` 的实际 NB/NC 取值来源、`git clean -xfdq` 的确切清理范围，以及其是否会破坏源码快照/补丁前后产物。未完成该项前不执行该清理命令。


## 11. Armbian Hook 2：kernel_maybe_clean 静态审查（2026-12-18）

### 11.1 固定 Framework 实现与触发条件

固定 Framework commit：3f3849bf50bfadff94d0d488eb968bdaf970dc72，文件 lib/functions/compilation/kernel.sh。

- 只有当运行时变量 CLEAN_LEVEL 的字符串匹配包含 make-kernel 时才执行清理；这是 Bash 模式匹配，不是无条件清理。
- 清理命令工作目录是当前 compile_kernel() 的 kernel worktree：${SRC}/cache/sources/${LINUXSOURCEDIR}。
- git clean -xfdq 删除该 worktree 内未跟踪文件/目录及 ignored 文件/目录（-x 包含 ignored，-d 包含目录，-f 强制，-q 静默）；它本身不重置 tracked 文件的已修改内容。
- 它不会以 SRC 根目录为清理目标，因此不会直接清理同级 SRC/output、SRC/cache/git-bundles 或其他 worktree 外部路径。若缓存/产物位于 kernel worktree 内且属于 untracked/ignored，则会被删除。

### 11.2 NB 构建工作流取值核对（NC 尚未实现，故无实际取值）

- 当前 NB 原生构建工作流 .github/workflows/build-panther-x2-nb.yml 固定 Armbian Framework commit，并在 ./compile.sh build 显式传入 BOARD/BRANCH/RELEASE 等参数；工作流顶层 env、该 compile 命令参数及准备步骤中未显式设置 CLEAN_LEVEL。
- 因而不能从 NB workflow YAML 直接得出运行时 CLEAN_LEVEL 的具体值。还需确认 Framework 配置聚合/CLI 默认值在该次 runner 上如何形成最终变量，或读取该次实际构建日志中 kernel_maybe_clean 的分支输出。
- 本轮没有取得可与当前固定 Framework + 当前 NB workflow 精确对应的 NB kernel build 日志，也没有确认 NC 是否运行同一完整 Armbian kernel compile 路径及其变量注入。因此 NB 实际 CLEAN_LEVEL 值：NOT VERIFIED；NC 构建入口尚未实现，NC 实际取值为 N/A（尚无可执行入口），不推断为 empty、none 或 make-kernel。

### 11.3 与 Hook 1、patching 的叠加影响

- 若 make-kernel 生效，Hook 1 后复制到 kernel worktree 的 untracked/ignored 文件会在此处被清除；tracked 修改不会被 git clean 清除。
- 随后的 kernel_main_patching 仍会执行独立 patch preparation：将 tracked worktree 状态 reset 到 BASE_GIT_REVISION，并清除 untracked 文件。因此 Hook 1 的 tracked 修改也不能依赖其跨越 patch preparation。
- 此清理不触及位于 kernel worktree 外的真实源码快照 Artifact 或 Armbian output/ 目录；但必须避免把需要保留的临时源码、生成文件或缓存放进 kernel worktree 的 ignored/untracked 区域。

### 11.4 验收状态与边界

| 项目 | 状态 |
|---|---|
| 固定 Framework 的条件判断与命令 | SOURCE AUDIT PASS |
| 清理 cwd 与 git clean 影响范围 | SOURCE AUDIT PASS |
| 与后续 patch preparation 的叠加关系 | SOURCE AUDIT PASS |
| NB workflow 是否显式传入 CLEAN_LEVEL | SOURCE AUDIT PASS：未发现显式传入 |
| NB runner 最终 CLEAN_LEVEL 值 | NOT VERIFIED |
| NC runner 最终 CLEAN_LEVEL 值 | N/A — NC 构建入口尚未实现 |
| 真实 NB 中该 Hook 的分支实际执行情况 | NOT RUN / NOT VERIFIED |
| 执行 git clean、源码清理或内核编译 | NOT RUN |

**结论：** kernel_maybe_clean 是一个有条件的 kernel-worktree 清理步骤，不是对整个 Armbian workspace 的全局清理。其真实 NB/NC 触发状态尚未证实。当前保持不执行任何清理；在获得实际 runner 日志或完整变量来源证据前，不把 CLEAN_LEVEL 记为任何具体值。

### 11.5 下一项

下一项审查 kernel_main_patching：固定 Python patching 实现、patch branch/base revision、patch 目录选择、reset/clean 的精确顺序及其对 Panther patch stack 的影响。继续不运行 patch apply、清理命令或内核编译。


## 12. Armbian Hook 3：kernel_main_patching 静态审查（2026-12-18）

### 12.1 固定 Framework 调用链

固定 Framework commit：3f3849bf50bfadff94d0d488eb968bdaf970dc72。

compile_kernel() 在 kernel_prepare_git 后记录 checked_out_revision 为 kernel_git_revision，随后经过 kernel_copy_extra_sources、kernel_maybe_clean，再调用 kernel_main_patching。kernel_main_patching 的顺序为：

1. kernel_drivers_create_patches：生成/准备驱动补丁及其 hash。
2. 调用 kernel_extra_create_patches extension hook：允许额外 stage 补丁；发生在 Python patching 之前。
3. kernel_main_patching_python：以显式 env -i 环境调用 lib/tools/patching.py。
4. PATCH_ONLY=yes 时返回；否则可继续 CREATE_PATCHES 交互流程。

Python 参数由 Framework 明确传入：GIT_WORK_DIR=kernel_work_dir、BASE_GIT_REVISION=kernel_git_revision、BRANCH_FOR_PATCHES=kernel-${LINUXFAMILY}-${KERNEL_MAJOR_MINOR}、PATCH_DIRS_TO_APPLY=KERNELPATCHDIR、USERPATCHES_PATH、APPLY_PATCHES=yes。故 patch base 不是任意默认分支，而是本次 kernel_prepare_git 实际 checkout 的精确源码 commit。

### 12.2 Reset / clean 的精确语义

patching.py 在 APPLY_PATCHES=yes 时打开 GIT_WORK_DIR，解析 BASE_GIT_REVISION，然后调用 prepare_clean_git_tree_for_patching()：

- 将 HEAD 临时指向 BASE_GIT_REVISION 并 reset index + working tree；tracked 修改全部回到该 commit。
- 强制创建/重建 branch kernel-${LINUXFAMILY}-${KERNEL_MAJOR_MINOR}，再 reset index + working tree。
- 遍历 repo.untracked_files 并逐个删除；该函数注释明确说明不删除 ignored 文件。
- 随后才对收集到的补丁执行 apply。

因此，Hook 1 的 tracked 修改会被 reset，untracked 文件会被删除；ignored 文件不会被该 Python 清理函数删除，但如果前置 kernel_maybe_clean 命中 make-kernel，仍可能已被 git clean -xfdq 删除。这个清理只作用于 GIT_WORK_DIR，不是整个 Armbian SRC。

### 12.3 NB 的补丁目录与来源已从工作流/准备脚本核对

当前 NB workflow 将项目 board config 复制到固定 Armbian checkout 的 config/boards/panther-x2.conf；prepare-armbian-build.sh 在 runner 上创建：

- ${ARMBIAN_DIR}/userpatches/config/kernel/panther-x2-generic-6.1.config
- ${ARMBIAN_DIR}/userpatches/kernel/panther-x2-generic-6.1/0001-disable-vendor-pcie-mhi.patch
- 当选择 DTS A 时，另生成 0001-panther-x2-dts-a-version.patch

Panther board config 的 post_family_config 将 KERNELPATCHDIR 设为 panther-x2-generic-6.1。Python patching 按 PATCH_DIRS_TO_APPLY 查找 core 与 userpatches 两类根目录；kernel patch 类型下分别对应 Armbian SRC/patch/kernel/... 和 SRC/userpatches/kernel/...。kernel 的 BOARD 参数在 Framework 调用中被注释未传，因此本次 patch directory 子层只包含 common，不选择 board_<name> 子目录。

固定 NB 当前准备脚本只在 userpatches 路径生成上述 Panther 补丁；项目仓库根目录的 patches/kernel/0001-pcie-mhi-make-qca-nss-integration-explicit.patch 并未由该 NB prepare 脚本复制到 userpatches，也不应误认为它会自动参与 NB patch stack。

### 12.4 补丁排序与覆盖规则

固定 patching.py 的收集/排序规则：

1. EXTRA_PATCH_FILES_FIRST（本次来自 kernel_drivers_create_patches）最先应用。
2. common 目录中的 series.conf 补丁按 patch root 顺序读取，放在普通补丁之前。
3. 普通补丁按文件名排序；core 根目录先于 user 根目录。同名普通补丁后出现的 userpatches 项覆盖 core 项；空的同名 user patch 可禁用低优先级 core patch。
4. 当前 NB 未给 Python patching 传 BOARD，因此 board 专属 patch 子目录不参与。

PATCHES_TO_GIT 默认为 no（除非 Framework 环境另行覆盖），所以正常 NB patch apply 不要求把每个补丁转成 Git commit；但补丁仍会实际应用到 worktree。实际执行结果必须以本次 patching log / patch summary 为准。

### 12.5 重要边界与风险

- kernel_main_patching_python 在应用补丁前无条件执行基线 reset/clean（因为 Framework 显式传 APPLY_PATCHES=yes），不是可选的“仅当工作树脏时才清理”。
- patching 的 reset 会丢弃源码 checkout 后、补丁阶段前对 tracked 文件所做的临时修改；untracked 文件也会删除。需要保留的改动必须进入 patch stack，或在该阶段之后通过受控 Hook 生成。
- ignored 文件在 Python helper 的 untracked 清理中保留，但不能据此依赖其长期存在：前置 make-kernel clean 可能移除它们；同时不应把 patch 输入藏在 ignored 工作树文件中。
- NB prepare 脚本在 Armbian userpatches 下生成补丁文件，位于 kernel worktree 之外，不会被该 worktree reset/clean 删除。这是当前 Panther 补丁进入 patch stack 的可追溯入口。
- 仍需在真实 NB build 的 patch log 中核对最终发现的补丁数、文件名、顺序、应用结果及最终 patch hash；本轮仅静态核对输入生成路径与 Framework 算法。

### 12.6 验收状态

| 项目 | 状态 |
|---|---|
| 固定 Framework 调用顺序与显式 Python 参数 | SOURCE AUDIT PASS |
| BASE_GIT_REVISION 来源 | SOURCE AUDIT PASS：本次 checkout 的 kernel_git_revision |
| reset / untracked / ignored 清理语义 | SOURCE AUDIT PASS |
| NB KERNELPATCHDIR 与 userpatches 生成路径 | SOURCE AUDIT PASS |
| patch root、common 子目录、排序/覆盖规则 | SOURCE AUDIT PASS |
| Panther 补丁实际应用结果与最终 patch hash | NOT RUN |
| NB/NC 实际 patch log 与补丁顺序 | NOT VERIFIED |
| 内核编译、实机操作 | NOT RUN |

**结论：** NB 当前明确把 Panther kernel patches 放在 Armbian SRC/userpatches/kernel/panther-x2-generic-6.1，由固定 Framework 的 kernel_main_patching_python 在精确 checkout commit 上 reset/clean 后统一应用。项目根目录 patches/kernel 下的文件不会自动加入该 NB patch stack。实际 patch apply 尚未执行，不能宣称补丁已通过。

### 12.7 下一步

前三个 pre-build hooks 的静态审查已完成。下一步先做一次 patch-input closure 清单：逐项核对 NB 当前生成的 config、vendor pcie_mhi patch、可选 DTS A patch、NPU extension/overlay 输入，以及哪些内容参与 artifact hash；清单审阅通过后再决定是否启动仅 patching 的真实 NB 验证。当前不启动内核编译。


## 13. Patch-input closure 与 Kernel Artifact Hash 静态核对（2026-12-18）

固定 Framework：3f3849bf50bfadff94d0d488eb968bdaf970dc72。核对文件：lib/functions/artifacts/artifact-kernel.sh、lib/functions/compilation/kernel-config.sh、lib/functions/compilation/kernel-patching.sh，以及当前 NB workflow、board config、准备脚本和 NPU extension/build 脚本。

### 13.1 NB 普通 Kernel 构建输入闭环

| 输入 | 实际来源 | Kernel Artifact Hash | 状态 |
|---|---|---|---|
| Kernel 源码 | KERNELSOURCE + KERNELBRANCH=commit:<resolved SHA>；Framework 获取实际 commit | 内建 S 段包含源码 commit 短 SHA | SOURCE AUDIT PASS |
| Kernel config | prepare-armbian-build.sh 生成 userpatches/config/kernel/panther-x2-generic-6.1.config；LINUXCONFIG 指向 panther-x2-generic-6.1 | 内建 C 段对实际选中的 config 文件计算 hash | SOURCE AUDIT PASS |
| Kernel config extension 修改 | Armbian kernel config hooks | 内建 H 段对 canonicalized config modifications 计算 hash | SOURCE AUDIT PASS |
| Panther vendor pcie_mhi patch | prepare-armbian-build.sh 生成 userpatches/kernel/panther-x2-generic-6.1/0001-disable-vendor-pcie-mhi.patch | 内建 P 段递归计算 KERNELPATCHDIR 对应 core + userpatches 目录文件 hash | SOURCE AUDIT PASS |
| DTS A patch（可选） | 同一 userpatches kernel patch 目录下生成 0001-panther-x2-dts-a-version.patch | 同一内建 P 段；默认 DTS 则由 kernel source commit 身份覆盖 | SOURCE AUDIT PASS |
| Armbian kernel build bash logic | 固定 Framework lib/functions/compilation/kernel*.sh 等 | 内建 B 段 | SOURCE AUDIT PASS |
| Kernel artifact variables | LINUXFAMILY、LINUXCONFIG、BRANCH、KERNEL_MAJOR_MINOR、KERNELSOURCE、KERNELBRANCH、KERNELPATCHDIR、ARCH、EXTRAWIFI 等 | artifact input config dump / version variables | SOURCE AUDIT PASS |

重要：artifact_kernel_config_dump 明确不把 BOARD 本身作为 kernel artifact 输入；当前 NB 的 Panther 差异必须通过源码 commit、LINUXCONFIG/config、KERNELPATCHDIR/patches、扩展 hash 或其他明确变量反映，不能只依赖 board config 文件发生变化。

### 13.2 NPU opt-in 输入闭环（代码路径静态核对）

NB workflow 当前在 INCLUDE_NPU_SUPPORT=true 时，先执行 Guard incomplete NPU package pipeline 并以 exit 2 结束。因此下表只证明实现和 hash 设计，不代表当前 NB 已经实际运行 NPU extension 或生成 NPU package。

| NPU 输入 | 实际来源 | Hash / 身份覆盖 | 状态 |
|---|---|---|---|
| NPU extension 本身 | userpatches/extensions/panther-x2-npu.sh | 自定义 N 段计算该文件 SHA256 | SOURCE AUDIT PASS |
| NPU build script | userpatches/panther-x2-npu/build-npu-package.sh | 自定义 N 段计算 SHA256 | SOURCE AUDIT PASS |
| Debian control template | userpatches/panther-x2-npu/control | 自定义 N 段计算 SHA256 | SOURCE AUDIT PASS |
| RKNPU module source | 固定 repo + 40 位 commit | N 段纳入 commit；build script checkout 后校验 HEAD | SOURCE AUDIT PASS |
| Base Resource / IOMMU / OPP overlay DTS | 同一 RKNPU commit 中三个路径 | N 段纳入路径和预期 Git blob SHA1；build script 再验证 blob | SOURCE AUDIT PASS |
| Overlay 顺序 | base-resource,iommu,opp-devfreq | N 段纳入顺序字符串 | SOURCE AUDIT PASS |
| 编译架构、Kernel ARCH、base DTB 文件名 | Armbian 变量 | N 段纳入 ARCH、ARCHITECTURE、BOOT_FDT_FILE | SOURCE AUDIT PASS |
| 编译器和 host tools | Armbian 选择的 compiler 与 make/cpp/dtc/fdtoverlay/fdtget | N 段纳入工具版本/身份字符串 | SOURCE AUDIT PASS |
| Kernel config / ABI | 同一 Kernel Artifact 的 C/H/S 身份；NPU package build 使用同一 kernel_work_dir、.config、Module.symvers | Kernel 基础 artifact 身份覆盖配置和源码；package 构建时校验并记录 config 与 Module.symvers SHA256 | SOURCE AUDIT PASS |
| 合并后的 DTB、DTBO、rknpu.ko | 同一构建阶段产物 | 由上游固定输入生成；产物 SHA256 写入 package provenance，不作为构建前输入 | SOURCE AUDIT PASS |

### 13.3 发现的 hash 边界与注意事项

1. 固定 Framework 的通用 hash_hooks 列表包含 pre_package_kernel_image、kernel_copy_extra_sources、pre_package_kernel_headers、kernel_extra_create_patches，但不包含 artifact_kernel_version_parts 本身。NPU extension 的自定义 artifact_kernel_version_parts hook 因此不能依赖“自身自动进入 hook hash”；当前实现通过独立 N 段显式 hash extension 文件、build script、control、源码 commit、overlay blob identities、工具和关键构建变量，弥补了这一点。
2. kernel patch hash 对 KERNELPATCHDIR 对应的 core 与 userpatches 目录计算文件 hash，因此生成的 patch 和目录中的 README 等文件都会影响 P 段。NB 的生成脚本和实际生成结果要同时纳入审查：脚本逻辑变更若导致输出变化，输出 hash 会变化；若逻辑变化但最终输入文件完全相同，则 Kernel patch 输入身份仍相同。
3. NPU 自定义 N 段包含 BOOT_FDT_FILE 文件名，但没有直接读取/哈希最终 base DTB 文件字节。当前默认 DTS 由 kernel source commit 锚定；DTS A 通过 userpatches patch 纳入 P 段，因此在当前两种受控来源下，base DTS 身份分别由 S/P 间接覆盖。若未来允许外部替换 DTB 或通过不进入 patch/source identity 的 Hook 修改 DTB，必须将最终 base DTB SHA256 显式加入 N 段。
4. NPU package provenance 会记录最终 base DTB、merged DTB、三份 DTBO、.config、Module.symvers 的 SHA256；这些是构建后审计证据，不等同于全部在构建前参与 cache key。
5. U-Boot binary asset 属于独立 U-Boot artifact 输入，通过 UBOOT_HASH_EXTRA 和二进制 Git blob 校验管理；不应把它混入 Kernel patch closure。
6. 当前 NB workflow 的 NPU true guard 在 Armbian build 前安全停止；所以 NPU extension 的实际加载、N 段落地、NPU package artifact cache behavior 均未被真实 runner 验证。

### 13.4 总体结论与验收状态

- NB 普通 kernel 的源码、config、vendor patch、可选 DTS A patch 均有固定 Framework 对应的 artifact identity 入口：SOURCE AUDIT PASS。
- NPU extension 的主要源码、脚本、control、RKNPU commit、三个 overlay blob、工具链身份均由自定义 N 段覆盖：SOURCE AUDIT PASS（代码静态核对）。
- 外部/未来 DTB 输入必须显式加入 N 段；当前受控 DTS 来源由 kernel commit 或 patch hash 间接覆盖。
- NPU true 路径当前被 workflow guard 阻止；真实 extension/hash/package 行为 NOT RUN。
- 实际 kernel artifact version 字符串、cache hit/miss 行为、patch hash、N 段值及 package 构建均 NOT VERIFIED。

**本轮没有执行 Armbian 构建、patch apply、NPU module 编译或实机操作。** 下一步应先整理正式构建前验收清单，尤其列出 NPU guard 的解除条件和 base DTB hash 未来约束；未经用户审阅不启动真实 patch-only 或 kernel build。

## 14. S2 实际补丁应用前验收门（STATIC_REVIEWED；未授权执行）

本节把第 13 节 patch-input closure 结果转成执行前检查门。它只定义未来 S2 patch lifecycle 的验收条件，不授权运行 Actions，也不解除生产 NPU guard。

### 14.1 目标与严格范围

- 目标：从已验证 S1 源码快照恢复，验证固定 Armbian 原生 `kernel_copy_extra_sources`、`kernel_maybe_clean`、`kernel_main_patching` 顺序及补丁后源码快照。
- 允许范围（需另行明确授权）：源码恢复、原生补丁准备/应用、patch summary、补丁后 worktree/manifest 导出。
- 禁止范围：内核配置、toolchain setup、Kbuild、Image/DTB/modules 编译、Headers/DEB 打包、NPU 模块编译、NPU package、设备操作。
- 直接复用真实 S1 Artifact ID `17200858421`，ZIP SHA256 `1f4cba837498c209c2170afef2ca38809f1e042758417d2486cea974bc8c07d1`；不得重跑 S1 或以重新 clone 替代恢复。

### 14.2 输入身份与闭包门

| 检查项 | 必须满足 |
|---|---|
| Framework | commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`，精确匹配且工作树干净 |
| Kernel | `unifreq/linux-6.1.y`，commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`，Makefile version `6.1.194` |
| Patch 目录 | `KERNELPATCHDIR=panther-x2-generic-6.1`；仅加载 manifest 声明的 common/core + userpatches 输入 |
| Panther 基础 patch | `0001-disable-vendor-pcie-mhi.patch` hash 固定；只移除目标 vendor pcie_mhi Makefile 注册；不得误带入仓库根目录 `patches/kernel/0001-pcie-mhi-make-qca-nss-integration-explicit.patch` |
| DTS | 固定 `kernel_default` 或 `a_version`；若为 A，核对 commit `c3c74d9402655c1e32aeed2276b937aa27cb067d` 与 blob `5d0ce802558c20ee5d142197a4cb24313bd8277d` |
| Config | 记录 `panther-x2-generic-6.1.config` SHA256；S2 仅登记输入，不运行 `kernel_config` / Kconfig |
| NPU 输入 | 登记 RKNPU pin `8be8d4ad3885b0480a5aae4619392fff89230698`、overlay 顺序 `base-resource,iommu,opp-devfreq` 和 blob identity；不得擅自把 overlay 当 kernel patch |

任一身份缺失、patch 清单出现未声明文件、或输入 Hash 不匹配，立即 STOP，不尝试自动修补或切换 patch 顺序。

### 14.3 Armbian 生命周期验收

1. 在干净 Runner 恢复 S1 Artifact，验证归档 digest、Kernel commit、Git object/metadata 与父 manifest 一致。
2. 记录 `CLEAN_LEVEL` 最终运行时值及来源；未取得证据前不得推定 `make-kernel` 命中或未命中。若命中，记录 worktree untracked/ignored 文件清理结果。
3. 确认当前 Panther extension 集合中的 `kernel_copy_extra_sources` 仍为 no-op，不把它当持久源码注入点。
4. 执行固定 Framework 的真实 `kernel_main_patching`；记录 patch collector 输出、patch roots、排序、覆盖/禁用规则和各 patch hash。
5. 验证 Python patcher 的 `BASE_GIT_REVISION` 精确为 `617de09a01778f2dd32faab2a3dc2630bded7eeb`；记录 reset/clean 后实际应用的 patch 列表、顺序、结果及错误。
6. 成功后导出补丁后源码快照，记录父 S1 Artifact ID、Framework/Kernel commit、patch input manifest、最终 tree hash、Git status、已应用 patch 清单和 Artifact SHA256。
7. 在独立 Runner 恢复补丁后快照，核对 payload digest、tree hash、patch manifest 和 Git 状态；不执行 S3/S4。

### 14.4 成功标准

只有输入身份与父 Artifact 校验通过、真实 Armbian patch lifecycle 顺序及 base revision 有日志证明、实际 patch 清单与闭包完全一致且全部应用成功、补丁后快照跨 Runner 可复核，并且没有执行配置/编译/打包/设备操作，S2 才能标记 VERIFIED。失败则标记 S2 FAILED 并保留日志/产物；不得污染 S1 或自动尝试其他 patch 顺序。

### 14.5 两个独立授权门

- S2 patch-only 验证只证明源码补丁应用和快照传输，不代表 NPU package pipeline 完整，也不解除生产 NPU guard。
- 生产 NPU opt-in 解除必须另行完成 NC 单一入口下 S1–S4、L1–L4、NPU Debian package、Artifact identity/cache、separate/bundle 交付验证并通过独立验收。当前 NB workflow 的 `INCLUDE_NPU_SUPPORT=true` fail-closed guard 保持不变。
- 当前 NB workflow 实际运行 `./compile.sh build`，会进入完整 Armbian build，不是 S2-only 入口。不得 dispatch 它来冒充 patch-only。S2 真实验证应等待 NC 正式入口具备受控阶段选择/截断；不得擅自新增长期独立 Workflow。
- N 段目前覆盖 `BOOT_FDT_FILE` 名称而非外部 DTB 字节。当前 DTS 由 Kernel commit 或 DTS patch hash 锚定；若未来允许外部 base DTB、运行时替换或未纳入源码/patch hash 的 Hook 修改，必须把最终 base DTB SHA256 纳入构建前 artifact identity。构建后 provenance hash 不能替代 cache key。

### 14.6 状态

- 输入闭包与 Framework 生命周期：STATIC_REVIEWED。
- S2 真实 patch apply：NOT_RUN；补丁后快照跨 Runner 恢复：NOT_RUN。
- NB NPU production guard：保持 fail-closed。
- 本节不授权 Actions、patch apply、内核编译或包构建；执行需用户明确授权。



## 15. NC 单一入口的 S2 受控执行设计（Framework 静态审查）

本节针对 NC 唯一正式入口的 S2 阶段，核实固定 Framework 是否已有可直接使用的原生 patch-only CLI。结论是：**有；优先使用 Armbian 的 `kernel-patches-to-git` 命令，而不是 `./compile.sh build`、`kernel-patch` 或自行复制一套 patcher。** 这是静态源码结论，尚未在 NC Runner 实际运行。

### 15.1 固定 Framework 原生 CLI 证据

固定 Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 核对：

- `lib/functions/cli/commands.sh` 将 `kernel-patches-to-git` 注册为 `patch_kernel` handler。
- `lib/functions/cli/cli-patch.sh` 的 `common_config_for_automated_patching()` 设置：
  - `PATCH_ONLY=yes`：补丁应用成功后停止；
  - `PATCHES_TO_GIT=yes`：将应用结果提交到本地 Git patch branch；
  - `GIT_ARCHEOLOGY=yes`、`FAST_ARCHEOLOGY=yes`：启用 Framework patch provenance/历史追溯。
- `cli_patch_kernel_run()` 完成配置初始化和源码 revision 解析后，调用 `prepare_host` 与 `compile_kernel`。
- 固定 `lib/functions/compilation/kernel.sh` 中 `compile_kernel()` 的顺序为：
  1. `kernel_prepare_bare_repo_decide_shallow_or_full`；
  2. `kernel_prepare_bare_repo_from_oras_gitball`；
  3. `kernel_prepare_git`；
  4. `kernel_copy_extra_sources`；
  5. `kernel_maybe_clean`；
  6. `kernel_main_patching`；
  7. 因 `PATCH_ONLY=yes` 立即 return。
- 因而该命令不会进入 `kernel_determine_toolchain`、`kernel_config`、`kernel_prepare_build_and_package`，不会执行 Kbuild、Headers/DEB 打包或镜像构建。
- `kernel-patches-to-git` 走 CLI patch handler，不走 kernel artifact packaging wrapper；无需伪造 `ARTIFACT_WILL_NOT_BUILD`，也不会把“patch-only 成功”包装成一个空 Kernel Artifact。

### 15.2 与其他命令的区别

| 命令/方式 | 固定 Framework 行为 | NC S2 判定 |
|---|---|---|
| `./compile.sh build` | 完整系统构建入口 | 禁止用于 S2-only |
| `./compile.sh kernel-patch` | Artifact CLI shortcut；设置 `CREATE_PATCHES=yes`，进入交互式 patch 创建分支 | 不用作自动化 patch-only |
| `./compile.sh kernel-patches-to-git` | 原生 CLI patch handler；设置 `PATCH_ONLY=yes` 和 `PATCHES_TO_GIT=yes`，执行原生 `compile_kernel()` 后停止 | **S2 首选候选** |
| 自行调用 Python `patching.py` | 绕过 Framework 外层 Hook/collector 时序 | 不作为正式实现 |
| 自定义复制/重写 patcher | 产生第二套 patch 语义 | 禁止 |

### 15.3 S1 Artifact 恢复到 Armbian 原生路径

固定 `lib/functions/compilation/kernel-git-oras.sh` 和 `lib/functions/general/git-oras-tree.sh` 证实：

- Armbian 完整 Kernel bare tree 位置为 `${SRC}/cache/git-bare/kernel`。
- 完整树完成标记为 `.git/armbian-bare-tree-done`。
- `kernel_prepare_bare_repo_decide_shallow_or_full()` 会优先识别该 full tree 和 marker。
- 随后的 `git_oras_tree_prepare_from_gitball()` 在 tree 与 marker 已存在时直接复用，不会下载 ORAS gitball。
- 因此 NC S2 可将已验证 S1 Artifact 的 `.git` 元数据快照恢复到该路径；执行前必须验证父 Artifact ID/digest、marker、精确 Kernel commit 和目标 commit 全部 blob。Runner 必须是干净环境，不能继承旧 worktree registry 或旧 kernel worktree。
- Armbian 随后通过原生 `kernel_prepare_git()` 创建/检出实际工作树。工作树路径应由固定 Framework/board 配置运行时解析并写入 manifest，不得仅凭研究 harness 中的示例路径硬编码。

### 15.4 本地 Git 提交与远端推送边界

`kernel-patches-to-git` 设置 `PATCHES_TO_GIT=yes`，所以 patcher 会在临时 Runner 的本地 Kernel Git 工作树/patch branch 中提交补丁结果。这是命令本身的语义，不是只留下未提交的 diff。

- S2 应把这些本地 patch commits、最终 HEAD、tree hash、原始 base revision、实际 patch 列表和 patch hash 纳入输出 manifest。
- 不得设置 `PUSH_TO_REPO` 或 `PUSH_TO_GITHUB`；运行前显式断言二者为空，避免触发远端推送。
- 父 S1 Artifact 不可修改；所有 patch commit 只存在于本次临时 Runner 和 S2 输出快照。
- 若未来 NC 需要保留“无 Git commit 的 patched worktree”语义，应另行验证原生 `compile_kernel()` 的受控调用方式；本轮不自定义覆盖 Framework patcher 参数。

### 15.5 S2 Job 的建议控制流程

1. NC 唯一入口接收 `target_stage=S2`，并要求显式父 S1 Run ID、Artifact ID 和预期 ZIP SHA-256；缺少任一值即 fail-closed。
2. 在干净 Runner 恢复 S1 Artifact 至 Armbian full Kernel bare-tree 路径；验证 manifest、digest、marker、Kernel commit、目标对象完整性。
3. 准备固定 Framework 和 Panther board/userpatches/extension 输入；核对所有 patch/config/DTS 选择和 Hash。NPU extension 输入身份必须登记，但不得把 RKNPU 三层 DTBO 当作 Kernel patch stack。
4. 显式记录 `CLEAN_LEVEL` 及来源；本次 S2 运行前须固定其值。当前 `kernel_copy_extra_sources` no-op 是已静态审查结论；如该 Hook 实现发生变化，必须重新审查其输入与清理顺序。
5. 预先断言 `PUSH_TO_REPO`、`PUSH_TO_GITHUB` 均为空；设置精确 Kernel source commit/branch、Framework commit 和其余 NB/NC 构建变量。
6. 调用固定 Framework 原生 `./compile.sh kernel-patches-to-git`；日志必须证实 `PATCH_ONLY=yes`、`PATCHES_TO_GIT=yes`、正确 base revision，以及实际 Hook/patch 顺序。
7. 验证没有进入 toolchain/config/build/package；导出补丁后 Git 元数据、worktree/tree、patch 清单、输入 Hash、父 S1 Artifact 引用和 Stage Manifest。
8. 上传独立 S2 Artifact；再由独立 Runner 恢复并核对 payload digest、HEAD/tree hash、patch manifest 和 Git 状态。

**离线约束仍是实现前必闭合项：** 已有真实 S1/S2 harness 证明目标 commit 和 79,130 个目标 blob 可在无网络补齐条件下恢复；但本轮没有实际运行完整 `kernel-patches-to-git` CLI，也未证明其 `obtain_kernel_git_info_and_makefile` 与后续所有 Git 调用在 NC Runner 上完全不触网。正式实现必须在运行前验证本地 source identity 可满足 CLI resolver，并对任何缺失对象/远端回退 fail-closed；不得把 S1/S2 harness 的离线证据扩大解释为 CLI 全链路离线已验证。

### 15.6 NC 单一入口与阶段复用模型

建议唯一正式入口为未来的 `.github/workflows/build-panther-x2-nc.yml`，当前仓库尚未实现。一个 workflow_dispatch 入口负责 S1–S4 和 L1–L4 的统一阶段路由；不为 S1、S2、S3、S4 或 L1–L4 分别建立长期平行 Workflow。

- `target_stage` 选择本次只执行的一个阶段：S1/S2/S3/S4/L1/L2/L3/L4。
- S2/S3/S4/L2/L3/L4 必须声明其所需父阶段 Artifact/Stage Manifest；不允许隐式依赖上一次 Runner 的工作目录。
- 选择 S2 时，只下载并校验 S1 Artifact，再执行本节定义的 patch-only 命令；S1 不重跑。
- S3 消费 S2 快照；S4 消费 S3 快照；L2 消费 S4 同次构建 ABI 材料；L3 消费 S2/S4 对应材料；L4 消费 S4 与已验收的 L2/L3 产物。
- 每阶段输出不可变 Artifact + Stage Manifest，至少包含阶段名、状态、Framework/Kernel/Driver identity、父 Artifact ID/digest、输入 Hash、输出 Hash、Producer Run/Job/Attempt、关键日志和验证结果。
- 输入身份完全一致且 Artifact digest 可复核才允许复用；输入变化只使依赖它的阶段及下游失效。失败阶段不得覆盖上游 Artifact。
- L1–L4 是验收关卡，不是 S1–S4 的同义阶段；单一入口只负责统一路由，不把两组阶段强行一一映射。

### 15.7 本节状态

- 固定 Framework 的 `kernel-patches-to-git` patch-only 生命周期：STATIC_REVIEWED。
- S1 Artifact 恢复到 Armbian full-tree 路径：原生路径/marker 语义 STATIC_REVIEWED；NC 真实入口未运行。
- NC S2 完整 CLI、离线 fail-closed、patch commit、Artifact 导出/跨 Runner 恢复：NOT_RUN。
- NC 单一入口与阶段路由：DESIGN_REVIEWED（本节方案），尚未实现。
- 未修改 Workflow/脚本，未触发 Actions，未执行构建或设备操作。


## 16. S2 Git 身份解析与网络回退闭包（固定 Framework 静态审查）

本节针对第 15 节遗留的离线问题，沿固定 Framework 的 CLI、Git identity resolver、bare-tree 恢复和 worktree checkout 路径继续追踪。结论：**S2 可以利用已有 S1 本地完整 Git 快照做到 Kernel Git 对象不联网回退，但不能仅凭 `KERNELBRANCH=commit:<sha>` 就宣称整个 CLI 离线。** 至少还要关闭 Makefile HTTP 查询，并强制 OFFLINE_WORK。

### 16.1 CLI 在源码恢复前先解析 Git identity

`cli_patch_kernel_run()` 的顺序是：

1. `common_config_for_automated_patching` 初始化配置；
2. 构造 `GIT_INFO_KERNEL=(KERNELSOURCE,KERNELBRANCH)`；
3. 调用 `obtain_kernel_git_info_and_makefile`；
4. 计算 push target；
5. `prepare_host`；
6. 调用 `compile_kernel`。

所以 identity resolver 在 bare-tree 恢复前执行，不能只依赖 `fetch_from_repo` 的离线设置。

固定 `lib/functions/general/git-ref2info.sh` 的行为：

- `KERNELBRANCH=commit:<40位 SHA>` 时，resolver 可直接将 ref 当作 SHA，不执行 `git ls-remote`。
- 若使用 branch/tag，默认会访问 remote；`OFFLINE_WORK=yes` 时仅 branch 可以从 `config/sources/git_sources.json` 精确匹配 source+branch 取得 pin，否则 fail-closed；tag 在该 offline guard 下不提供等价 pin fallback。
- `obtain_kernel_git_info_and_makefile` 默认还会请求 Makefile body，GitHub source 对应 `raw.githubusercontent.com/<repo>/<sha>/Makefile`，即使 ref 已是 commit 仍可能执行 HTTP curl。
- 设置 `KERNEL_SKIP_MAKEFILE_VERSION=yes` 才会跳过 Makefile body 获取，只保留 SHA identity；此时必须由 NC manifest 固定 Kernel version/major-minor（本项目当前目标为 6.1.194 / major-minor 6.1），不能再把 Framework 在线解析的 Makefile version 当作本次证据。

### 16.2 Worktree checkout 的本地对象路径

固定 `kernel_prepare_git()` 将：

- `GIT_FIXED_WORKDIR=LINUXSOURCEDIR`
- `GIT_EXPECTED_SHA1=KERNEL_GIT_SHA1`
- `GIT_BARE_REPO_FOR_WORKTREE=kernel_git_bare_tree`

传给 `fetch_from_repo()`。

固定 `lib/functions/general/git.sh` 证实：

- `OFFLINE_WORK=yes` 时跳过 remote hash 查询，不执行 `ls-remote`。
- 若精确目标 commit 已在本地对象库，直接选择该 commit，跳过 `git fetch`。
- 若目标 commit 不在本地对象库，则会进入 remote fetch 路径；在严格 S2 方案中必须在调用前执行 `git cat-file -e <expected>^{commit}`，失败即 STOP，不允许让 Framework 回退网络。
- checkout 后会执行 `git clean -q -d -f`（非 `-x`，不会清理 ignored 文件）；随后 S2 的 `kernel_maybe_clean` 和 Python patcher 的 reset/clean 仍按 Framework 原生顺序执行。

### 16.3 Bare-tree ORAS 恢复边界

固定 `git_oras_tree_prepare_from_gitball()` 只有在 tree 目录或 `.git/armbian-bare-tree-done` marker 缺失时才会删除旧 tree 并调用 ORAS 下载。

- S2 Runner 必须在调用 CLI 前将 S1 Artifact 恢复到 `${SRC}/cache/git-bare/kernel`，且 marker 必须存在。
- marker 存在仅证明曾完成解包，不证明当前 tree 内容与 S1 Artifact 一致；必须先验证 S1 ZIP digest，并对恢复后的 Git metadata / 目标 commit / 对象闭包执行校验。
- 若目录或 marker 不存在，Framework 会尝试 ORAS 网络下载；严格 S2 入口必须在 CLI 前检查两者，缺失即 STOP，不能依赖 Framework 自动补齐。
- 恢复的 bare tree 必须包括可用的 `.git/worktrees` 注册元数据；S1 快照应是没有残留 worktree registry 的干净 bare tree，或 S2 必须在独立的空 worktree 根目录创建 worktree，避免旧 registry 与新 Runner 路径冲突。

### 16.4 S2 离线 fail-closed 必须具备的前置条件

NC S2 入口在执行 CLI 前必须全部通过：

1. 精确固定 `KERNELSOURCE` 与 `KERNELBRANCH=commit:617de09a01778f2dd32faab2a3dc2630bded7eeb`；不接受 branch/tag/ref 自动解析。
2. 设置 `OFFLINE_WORK=yes`，防止 `fetch_from_repo` 查询 remote 或 fetch。
3. 设置 `KERNEL_SKIP_MAKEFILE_VERSION=yes`，防止 identity resolver 通过 curl 获取 Makefile；manifest 固定 `KERNEL_VERSION=6.1.194`、`KERNEL_MAJOR_MINOR=6.1`，并以 S1 已验证 commit/Makefile 证据为来源。
4. 恢复 S1 Artifact 后验证 `.git/armbian-bare-tree-done`、精确 commit 对象、全部目标 commit blobs，以及预期完整历史；任何对象缺失立即 STOP。
5. 在调用前确认 bare tree 和 worktree 均位于本次干净 Runner 的专属路径；不得继承上一次 Runner 工作目录。
6. 验证 CLI 运行时 `OFFLINE_WORK=yes`、`KERNEL_SKIP_MAKEFILE_VERSION=yes` 和 commit pin 确实进入 Framework 环境；日志/trace 中出现 `git ls-remote`、`git fetch`、Makefile curl 或 ORAS 下载即判定本次离线验收失败。
7. 若 Framework 仍因 `prepare_host`、Python/pip 准备或其他基础依赖而需要网络，这属于 Runner/host bootstrap 网络，不可混同为 Kernel source fallback；NC Runner 应预装/缓存这些工具，或在后续独立验证中明确记录允许的 bootstrap 网络范围。不得声称全机网络隔离已由本节证明。

### 16.5 Patch commit 与父 Artifact 隔离

- `PATCHES_TO_GIT=yes` 的本地 patch commits 发生在 Kernel worktree 对应的本地 Git 仓库；正常 worktree 模式下对象库由 bare tree 共享，因此 patch commits 可能写入本次 Runner 的 S1-derived bare tree 对象库和 patch branch 引用。
- 这不会改变父 S1 Artifact 文件，但会改变 S2 Runner 内存储的 bare-tree Git metadata。S2 导出必须从该运行态提取最终 Git refs/objects；不得把被修改的 bare tree 误称为原始 S1 内容。
- 绝不能把运行后的 bare tree 作为新的 S1 Artifact 覆盖上传；只能输出独立 S2 Artifact，并在 manifest 中引用父 S1 digest。
- `PUSH_TO_REPO` 与 `PUSH_TO_GITHUB` 必须在 Framework 配置完成后再次断言为空；CLI 的 `determine_git_push_details()` 只有在其中任一非空时才会执行最终 push，但 fail-closed 入口不应仅依赖“看起来没设置”。

### 16.6 修订后的 S2 判定

| 项目 | 当前结论 |
|---|---|
| commit ref 本身的 SHA identity 解析 | STATIC_REVIEWED：无需 Git remote |
| 默认 Makefile version 查询 | STATIC_REVIEWED：会 HTTP curl；需 `KERNEL_SKIP_MAKEFILE_VERSION=yes` |
| `fetch_from_repo` 本地 commit checkout | STATIC_REVIEWED：`OFFLINE_WORK=yes` 且对象存在时不 fetch |
| 缺失 commit 对象时自动网络回退 | STATIC_REVIEWED：存在；NC 必须预检并 fail-closed |
| ORAS bare-tree 缺失时下载 | STATIC_REVIEWED：存在；NC 必须预检并 fail-closed |
| 完整 CLI 离线运行（包括 host bootstrap） | NOT_RUN |
| S2 patch commits 与独立 Artifact 导出/跨 Runner 恢复 | NOT_RUN |

**重要修订：** 第 15 节“完整 CLI 离线 fail-closed”不得仅凭 S1 快照已离线恢复而视为已解决。S2 必须使用 commit ref + `OFFLINE_WORK=yes` + `KERNEL_SKIP_MAKEFILE_VERSION=yes`，并在调用前预检 bare tree marker 与 commit object；完整 CLI 实测仍是后续验证项。生产 NPU guard 保持 fail-closed。
