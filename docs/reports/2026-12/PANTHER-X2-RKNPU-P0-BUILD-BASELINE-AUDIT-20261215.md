# Panther X2 RKNPU P0 构建基线静态审计

- 日期：2026-12-15
- 阶段：P0 — 固定并复核可重复构建基线
- 审计范围：GitHub 仓库源码、兼容补丁、构建脚本、既有 GitHub Actions 记录
- 操作性质：只读静态审计；未触碰 Panther X2 实机，未启动新构建，未安装/修改驱动
- 结论：**PARTIAL PASS / BLOCKED**。源码与两条成功 CI 的主要版本身份可追溯，但兼容补丁的唯一来源和构建流程尚未统一，暂不能把 P0 标记为完成。

## 1. 已固定的源码身份

| 项目 | 已核实值 | 证据 |
|---|---|---|
| RKNPU 上游仓库 | `w568w/rknpu-module` | CI workflow |
| RKNPU 上游 commit | `a8792fe6b633f90cf2c6808267cac327537ab4cf` | 两条 CI 均显式 checkout 并校验 |
| NB Linux 源码 | `unifreq/linux-6.1.y` | CI workflow |
| NB Linux commit | `617de09a01778f2dd32faab2a3dc2630bded7eeb` | 两条 CI / 构建 manifest |
| 目标 kernel release | `6.1.194-legacy-rockchip64` | workflow、vermagic |
| Panther kernel config | `config/panther-x2-6.1.194.config` | Git blob SHA `77e7792716233ba7719477a2a7a789e21404380f` |
| 配置关键项 | DRM=y、DRM_GEM_SHMEM_HELPER=m、IOMMU_SUPPORT=y、ROCKCHIP_IOMMU=y、PM_DEVFREQ=y、PM_OPP=y、MODVERSIONS 未启用 | config 文件静态读取 |

## 2. 仓库中的现有兼容层

以下文件当前存在：

1. `patches/rknpu/0001-disable-devfreq-for-nb-6.1.patch`（Git blob SHA `4d11152b2667fae070df427d0810718acbcbe9fd`）
   - 从 Kbuild 中移除 `src/rknpu_devfreq.o` 并定义 `RKNPU_NO_DEVFREQ`。
   - 这是当前已验证构建策略的一部分；P0 不改变它。
2. `patches/rknpu/0002-fix-linux-6.1-hrtimer-platform-remove.patch`（Git blob SHA `257b01aa6cd4d6e630e12cf9795b33c2ba7dce5e`）
   - 将 `hrtimer_setup()` 改为 6.1 可用的 `hrtimer_init()` + function 指针赋值。
   - 将 platform remove 回调改为 int 并返回 0。
3. `patches/rknpu/0003-fix-linux-6.1-module-import-ns-token.patch`（Git blob SHA `2d151624eb117c8062159af526ec7547f33d870c`）
   - 将 `MODULE_IMPORT_NS("DMA_BUF")` 改为 `MODULE_IMPORT_NS(DMA_BUF)`。
4. `scripts/rknpu/apply-nb-6.1-gem-compat.py`（Git blob SHA `6f0dd096d95461fc844bb7df0f15164c5305ddaf`）
   - 对 `src/rknpu_gem.c` 执行 5 项精确计数替换：pfn_t include、版本化 VMA flag helper、两处 VMA flag 调用替换、`vmf_insert_mixed()` 的 pfn_t 转换。
   - 每项要求原始文本恰好出现一次，否则脚本退出且不写文件。

## 3. 已有成功 CI 证据（不是本次重新运行）

### 3.1 复用既有 NB headers 并打包

- Workflow run：`49214553767`
- Job：`151401824581`，结论 SUCCESS
- Repo commit：`b61011b566228233ef7fa6318c7059286338f9e8`
- NB kernel source：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- RKNPU source：`a8792fe6b633f90cf2c6808267cac327537ab4cf`
- NB headers package SHA256：`d3554e333d5a0cf6f1b586149f81174b333bd91b6b3bd1bcadc037f8d7b9c861`
- RKNPU Debian package：`panther-x2-rknpu_0.9.8+nb6.1.194-1_arm64.deb`
- Debian package SHA256：`934fb25eb7c7fabfe882609122bc8bcdad77ecc337e2052fa680ba2d36d60ed7`
- 构建日志确认模块编译、modpost、vermagic 检查和 DEB payload 检查均通过；日志明确说明未在 Panther X2 安装。
- Artifact zip digest：`ee3dbbea61636e0f7da052add04c4d362df13e2af4ef18f0c829d0e923c58c6a`。

### 3.2 固定源码 + Panther config 的完整 kernel build / strict modpost

- Workflow run：`49270160649`
- Job：`151586048636`，结论 SUCCESS
- Repo commit：`9bea49f5b32cdc046d87c26221626845d5c2767c`
- 重新 checkout 并校验同一 NB kernel commit 与 RKNPU commit。
- 使用仓库中的 `config/panther-x2-6.1.194.config`，执行 `make olddefconfig`，校验 kernelrelease 为 `6.1.194-legacy-rockchip64)，构建 Image/modules，再编译 RKNPU 并检查 unresolved modpost warnings 和 vermagic。
- 日志确认模块 `rknpu.ko` 生成且 vermagic 为 `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`。
- 此 workflow 上传的是构建日志、配置、Module.symvers 和 ko；**它没有执行 Debian 打包步骤**。
- Artifact zip digest：`3dd237ba4562d1467b5a15272ac8ba54a96ce63a093d476ffc644bc74ac5d5ef`。

## 4. P0 发现的基线不一致

### B0-1：DMA_BUF namespace 修改有两个实现来源

- 仓库中存在独立 patch 0003。
- 上述两条成功 workflow 都只顺序应用 patch 0001、0002，然后使用内嵌 Python 对 `rknpu_drv.c` 执行 namespace token 替换；没有应用 patch 0003。
- 因而当前成功 CI 证明的是“0001 + 0002 + workflow 内嵌替换 + GEM 脚本”的组合，而不是仓库目录中三个 patch 按顺序组成的 patch stack。
- 风险：未来维护者可能误以为 patch 0003 已被 CI 覆盖，或在 workflow 与 patch 之间发生重复/漂移。
- 建议的统一方向：在后续单独整理中选定一个唯一来源（优先采用独立 patch 0003），让两条 workflow 使用同一套应用顺序；完成前不得声称 patch series 已完全复现。

### B0-2：两条成功 workflow 验证目标不同

- Run 49214553767 使用既有 NB headers artifact，构建外部模块并打包 DEB。
- Run 49270160649 从精确 kernel source + Panther config 构建 kernel，再编译外部模块并执行 strict modpost。
- 两者互补，但没有形成同一输入、同一构建入口、同一产物输出的端到端重建流程。
- 不能把两条成功记录合并描述成同一流水线重复构建成功。

### B0-3：构建环境尚未完全锁定

- workflow 使用 `ubuntu-24.04`、在线 apt 安装依赖、`gcc-14-aarch64-linux-gnu`，没有锁定 runner 镜像 digest 或 apt 包的精确版本。
- 内核源码和 RKNPU 源码 commit 已固定；工具链/构建容器环境还不是严格不可变输入。
- Artifact retention 为 30 天；需将正式基线产物和 manifest 持久归档到仓库 release 或长期受控存储，不能依赖短期 Actions artifact 作为唯一长期证据。

## 5. P0 结论与解除阻塞条件

**已通过的部分：**
- RKNPU 上游源码 commit、NB kernel commit、目标 kernel release 和 Panther config 可追溯。
- 三个兼容 patch 和 5 项 GEM 脚本修改内容已核对。
- 已有两次不同构建路线的成功 CI，且成功日志和 artifact digest 可查。
- 既有模块身份与历史 CI 产物对应关系已记录在实施计划的历史证据中。

**尚未通过的部分：**
1. 明确并统一 DMA_BUF namespace 修改的唯一来源，消除 patch 0003 与 workflow 内嵌代码的双轨。
2. 明确“正式基线构建”到底采用既有 NB headers 构建/打包，还是完整源码+config 构建/打包；若保留两条路线，必须明确主路线与交叉验证路线。
3. 锁定工具链/依赖版本，并生成完整 build manifest（源码 commits、config SHA256、patch stack、脚本 SHA256、编译器版本、构建命令、模块与 DEB SHA256）。
4. 以统一后的干净流程完成一次新的 CI 构建，并核对产物身份；这属于后续仓库 CI 验证，不涉及实机。

**P0 状态：** `IN PROGRESS — BLOCKED ON BUILD PIPELINE NORMALIZATION`

**下一项允许工作：** 仅在仓库中统一补丁应用来源和构建流程，完成静态复核后再决定是否触发 CI。当前不进入 A1，不操作实机，不安装、不替换驱动。


## 6. P0 增量进展：当前主验证 workflow 改用独立 patch 0003

- 日期：2026-12-15
- 修改文件：`.github/workflows/test-rknpu-nb-6.1.194.yml`
- workflow commit：`f2e46fca976eb9a1bae0dc5a4b20ecc6c535a363`
- 新 workflow blob SHA：`99f9713e84865311f0baf57a2e3596e889d1a755`
- 静态回读确认：当前 workflow 依次执行 patch 0001、0002、0003 的 `git apply --check` 和 `git apply`；原内嵌 Python namespace 替换代码已删除；保留 GEM 兼容脚本及 `git diff --check`。
- workflow 中的 grep 断言检查新 token 存在，并拒绝遗留的旧 quoted token。
- 这一步仅修改 GitHub Actions workflow，没有触发新 CI，没有更改驱动源文件，也没有操作实机。
- 历史 run `49214553767` 对应的旧 workflow commit 仍使用内嵌替换；该记录作为历史成功构建证据保留，不回写历史提交。当前主验证 workflow 已统一为独立 patch 0003，但尚未通过新的 CI run 验证补丁应用和构建结果。

**状态更新：** B0-1 的当前主 workflow 静态规范化已完成；其 CI 验证待执行。P0 仍因主构建流程/打包流程尚未统一、工具链依赖尚未锁定而处于 `IN PROGRESS — BLOCKED`。


## 7. P0 增量进展：patch 0003 修正及 CI 验证

- 第一次尝试将 workflow 改为应用独立 patch 0003 后，run `49510109527` 在 patch application 阶段失败；原因是原补丁为零上下文 hunk，无法由默认 `git apply` 稳定应用。
- 第二次加入上下文时，run `49510368318` 仍在 patch application 阶段失败；复核固定上游源码后发现上下文缩进必须逐字匹配。
- 已将 patch 0003 修正为带完整上下文的 hunk，commit `6260fdd1a355607cd61ff682dd8e1bdf3a39afdd`，blob SHA `d46cf80bfcedf0d9701dc7d4c95dba30b460207a`。
- 新 CI run：`49510408061`，head commit `6260fdd1a355607cd61ff682dd8e1bdf3a39afdd`。截至本记录更新时，job 已通过步骤 3（固定 RKNPU 源码及 0001/0002/0003 + GEM 兼容补丁应用），依赖安装通过，正在 checkout 精确 NB kernel source；完整 kernel build、RKNPU build 和 modpost 尚未完成。
- 这两次失败记录保留为审计轨迹，不删除、不覆盖。失败发生在编译前，不影响实机。

**当前判断：** patch 0003 的应用问题已在最新 CI 中通过前置步骤验证；P0 仍未完成。需要等待 run `49510408061` 完成，并继续处理构建/打包主流程与工具链可复现性。


## 8. 当时的 NC 架构约束（2026-12-15，已被 2026-12-18 执行计划取代）

本节记录 2026-12-15 的阶段性架构决策，不再作为当前 NB / NC 职责定义。当前权威分工见 [执行控制计划](../../00-project/EXECUTION-CONTROL-PLAN.md)：NB 独立验证基础软件包；NC 在 NB 已验证能力之上集成 NPU。

因此，本报告中的独立 RKNPU workflow（包括 run `49510408061`）只能作为驱动源码补丁应用、模块编译、modpost 和构建问题定位的隔离审计工具。即使该 workflow 最终成功，也不等于 NC 生产构建集成通过，更不等于正式系统镜像/驱动包交付通过。

### P0 最终必须闭合的 NC 证据链

1. 固定 Armbian Build Framework commit、Panther board config、kernel source commit、Armbian patch/userpatches 集成清单。
2. 在 NC 一次原生 `./compile.sh build` 生命周期中构建 kernel、headers 和系统镜像；不得另起第二套内核/镜像构建。
3. 从同一次构建导出最终 kernel release、`.config`、`Module.symvers`、headers、编译器/工具链版本和 build manifest。
4. 将 RKNPU 修复 patch series 应用于固定驱动源码，在该次构建导出的 ABI 材料上编译模块、严格 modpost 并生成 Debian 包。
5. 由 NC 按 `include_npu_support` 与 `npu_delivery_mode` 控制交付：关闭 NPU 时保持基础镜像行为；开启时分离交付基础镜像和 NPU 包，或将二者放入同一下载包但保持内部产物独立。
6. 对同一 NC 构建产物完成 TF 卡独立验收，再按单独授权完成 eMMC 交付验收；不得因目标介质不同而分叉打包流程。

### 工作流角色重新分类

| 当前 workflow | 正确角色 | 是否为最终 NC 生产入口 |
|---|---|---|
| `build-panther-x2-nb.yml` | 已验证的 Armbian-native 基础构建实现，供 NC 复用/整合 | 否（当前是 NB workflow；NC 单一入口尚待实现） |
| `test-rknpu-nb-6.1.194.yml` | RKNPU 源码/模块独立编译审计 | 否 |
| `package-panther-x2-npu-tf-image.yml` | 历史 TF 测试镜像封装/验证 | 否 |
| 目标 NC workflow | 单一正式入口，内部执行 Armbian 原生构建并按需构建 RKNPU 包 | **是，尚待实现** |

**P0 状态修订：** 独立 RKNPU workflow 的补丁应用和编译证据是必要的局部验证，但 P0 不能只以该 workflow 通过作为完成条件。NC 正式入口、Armbian 原生构建 ABI 导出/消费和 NPU Debian 包集成，必须进入 P0 的集成基线门禁。


## 9. NC 同次 Armbian 构建 ABI 导出链静态核查（2026-12-15）

审计对象：
- `.github/workflows/build-panther-x2-nb.yml`
- `scripts/panther-x2-nb/export-kernel-build-inputs.sh`
- `scripts/panther-x2-nb/prepare-armbian-build.sh`
- 仓库对 `export-kernel-build-inputs.sh`、`KERNEL-BUILD-INPUTS-MANIFEST` 的引用情况

### 9.1 已确认事实

1. NB workflow 固定 Armbian framework commit 为 `3f3849bf50bfadff94d0d488eb968bdaf970dc72`，复制 Panther board config，执行准备脚本，然后由 Armbian 原生 `./compile.sh build` 生成系统镜像和 Debian 包。
2. workflow 已包含 `include_npu_support` 与 `npu_delivery_mode` 输入；当 NPU 开启时，在 Armbian 构建开始前由 guard 明确 fail-closed。其提示说明当前尚未集成同次构建 ABI 输入，且独立 RKNPU 审计会自行构建固定内核。
3. `scripts/panther-x2-nb/export-kernel-build-inputs.sh` 已存在。它从 Armbian `output/debs` 中要求恰好一个 `linux-headers*.deb`，解包后检查 headers 目录中的 `.config`、`Module.symvers`、`include/config/auto.conf`、`include/generated/autoconf.h` 和 modpost 构建脚本；随后导出 headers DEB、config、Module.symvers 与 manifest。
4. 该导出脚本当前只接受 `6.1.x` 版本格式；这是现有 NB 脚本约束，不应直接视为未来 NC 内核版本范围已经确定。
5. 当前 NB workflow 的完整步骤中没有调用 `export-kernel-build-inputs.sh`；仓库代码搜索也未发现其他调用点。该脚本目前属于未接入的工具，不是已运行的构建阶段。
6. 导出脚本的 manifest 记录源码 commit、Armbian commit、headers package/config/Module.symvers 哈希，但当前未记录实际编译器版本或完整工具链包版本。
7. 当前没有 NC workflow 将该导出目录交给 RKNPU 模块/DEB 构建步骤；因此尚无“同一次 Armbian build → 导出 ABI → RKNPU 消费 → DEB 交付”的集成证据。

### 9.2 当前判定

- Armbian 原生系统镜像构建路径：**已存在于 NB，作为 NC 内部基础能力可复用**。
- 同次构建 ABI 导出脚本：**已存在，静态逻辑具备初步输入检查**。
- ABI 导出步骤接入 Armbian 构建生命周期：**未实现**。
- RKNPU 包消费同次构建 ABI：**未实现**。
- NC 单一正式入口：**未实现**。

因此，NC 集成链目前仍为 **NOT INTEGRATED**。不能因导出脚本已存在、或独立 workflow 可以自行构建内核并编译模块，就宣称 P0 的 NC 集成门禁已通过。

### 9.3 下一项工作边界

下一步继续只做静态审计：确认 Armbian 原生构建实际产出的 headers DEB 与其目录布局，核对其中的 kernel release、最终 config、Module.symvers 和 headers 是否确属本次 `compile.sh build`；并检查 RKNPU DEB 现有打包脚本能否直接消费导出目录。完成该接口核对后，再设计 NC 内部步骤顺序。此阶段不新建 NC workflow、不触发新的完整 Armbian 构建、不操作实机。


## 10. 历史 TF 镜像封装与 RKNPU 包构建职责核查（2026-12-15）

核查文件：`.github/workflows/package-panther-x2-npu-tf-image.yml`。

1. 该 workflow 不编译内核、不编译 RKNPU 模块，也不生成 RKNPU Debian 包；它从既有 Actions run 下载 NB #44 基础镜像与 headers、从另一个 run 下载已合并 NPU DTB、再从 RKNPU 独立构建 run 下载既有 DEB。
2. workflow 将 NB #44 的基础镜像与 headers 固定到 run `49060568694`，DTB 固定到 run `49191292280`，RKNPU DEB 固定到 run `49214553767`。它通过 SHA256、kernel config、Module.symvers 和 vermagic 检查这些跨 run 产物的身份一致性；这是一套有价值的历史 artifact 核验，但不是单次 NC 构建的产物链。
3. 它会解压基础镜像、挂载分区、修改镜像内的 Panther DTB，并把 DEB 暂存到 TF 系统 rootfs；该流程是专用 TF 测试镜像封装，不是 Armbian 原生 `compile.sh build` 的镜像生成路径。
4. 当前仓库未发现独立的 RKNPU Debian 包构建脚本；已知包构建逻辑位于历史 workflow/其引用的既有构建步骤中，尚未整理成可供 NC 同次构建调用的模块包构建单元。
5. 因此该 workflow 应继续保留为历史验证/证据，不应迁移成 NC 的最终打包器，也不应把其跨 run artifact 拼装称为 NC 同次构建 ABI 集成。

**补充判定：** 现有历史 TF 封装能证明指定的 NB #44 镜像、headers、DTB 与 RKNPU DEB 曾被严格校验后组合；不能证明 NC 已能在一次原生 Armbian build 中产出并交付这组一致产物。


## 11. RKNPU Debian 包构建单元还原（2026-12-15）

本节根据历史成功 run `49214553767` / job `151401824581` 的完整构建日志还原，不是新运行。

### 11.1 已验证的打包输入与过程

历史构建从 NB #44 headers artifact 解包得到：

- headers DEB：`linux-headers-legacy-rockchip64_26.11.0-trunk_arm64__6.1.194-...`
- headers tree：`/usr/src/linux-headers-6.1.194-legacy-rockchip64`
- 精确 kernel release：`6.1.194-legacy-rockchip64`
- 同一 headers tree 中的 `.config` 与 `Module.symvers` 被用于构建 manifest。
- 构建命令以 kernel source tree 为 Kbuild source、headers tree 为 `O=` 输出目录，`M=` 指向 RKNPU module source；没有重新构建 NB kernel。

历史 DEB 的 payload 与控制信息：

- Package：`panther-x2-rknpu`
- Version：`0.9.8+nb6.1.194-1`
- Architecture：`arm64`
- Module：`/lib/modules/<kernel-release>/updates/rknpu/rknpu.ko`
- Build provenance：`/usr/share/doc/panther-x2-rknpu/BUILD-MANIFEST.txt`
- Module hash：`/usr/share/doc/panther-x2-rknpu/rknpu.ko.sha256`
- Dependency：历史包使用 `linux-image-legacy-rockchip64 (= 26.11.0-trunk), kmod`。
- `preinst` 检查目标 kernel module directory 存在；`postinst` 执行 `depmod -a <kernel-release>`；`postrm` 在 remove/purge 时尽力执行 depmod。
- 使用 `dpkg-deb --build --root-owner-group` 生成 DEB，再检查 control metadata、payload 路径和 manifest。

历史 DEB SHA256：`934fb25eb7c7fabfe882609122bc8bcdad77ecc337e2052fa680ba2d36d60ed7`。这证明旧打包逻辑曾成功生成并验证该包；不能将旧 package version、kernel dependency 或文件名直接硬编码到 NC。

### 11.2 NC 应复用的最小包构建接口

建议将历史 workflow 内联步骤提取为独立脚本（尚未实现）：

- 输入：RKNPU source directory、same-build kernel source/build tree、导出的 kernel release、kernel Debian package name/version、RKNPU package version、output directory、build manifest。
- 前置检查：ABI manifest 与 headers tree 的 release/config/Module.symvers 哈希一致；补丁序列已按固定顺序应用；模块编译和 strict modpost 成功；vermagic 首字段与实际 kernel release 完全一致。
- 打包：仅安装 `rknpu.ko`、provenance manifest、module SHA256、GPL license；control 文件中的 Depends 必须从本次 Armbian 实际生成的 kernel image package metadata 获取，不得假设包名/版本永远不变。
- 验收：`dpkg-deb -f` 检查 Package/Version/Architecture/Depends；解包检查唯一模块路径、manifest、hash；对 DEB 本身生成 SHA256。
- 不负责：修改 DTB、挂载/重写系统镜像、安装或加载驱动、触碰实机。历史 TF image packager 继续仅作旧证据。

### 11.3 静态接口审计结论

- 同次 Armbian headers DEB 的历史目录结构、Kbuild source + `O=` headers tree 的模块编译方式、DEB payload 和 maintainer scripts：**已由历史成功日志确认**。
- 当前 `export-kernel-build-inputs.sh`：仍未被 NB/NC workflow 调用；需在 NC 的同一 Armbian build job 完成后调用。
- 独立 DEB 构建脚本：**尚不存在，需从历史步骤提取并参数化**。
- NC 生产链：仍未集成，也没有新的 NC end-to-end build evidence。

**P0 静态接口研究阶段判定：** 已足以确定 NC 内部最小步骤顺序和脚本边界，可以停止继续扩展打包框架研究，转入 A1–A4 驱动修复补丁工作。P0 的“生产构建集成通过”仍保持未完成，后续在 NC 实现及隔离构建验证时关闭；不得把静态研究完成等同于 P0 全部通过。

**后续最小 NC 顺序：** Armbian 原生 `./compile.sh build` → 从同次 `output/debs` 导出 ABI 与 manifest → 对固定 RKNPU source 应用 patch series → 使用该次 build 的 kernel source + headers build tree 编译/strict modpost → 生成 DEB → 验证 DEB 与 base image 的 kernel package/release 对应 → 按 separate/bundle 输出。基础镜像和 NPU 关闭路径不应受影响。


## 12. P0 状态口径更新（2026-12-15）

本节更新第 5、9 节中“下一步仅继续打包静态审计”的旧计划口径；历史审计发现仍保留。

- Armbian headers DEB 目录结构、同次 Kbuild source + O= headers tree 模块编译方式、DEB payload/control/maintainer scripts 已从历史 run 49214553767 完整日志还原。
- NC 内部构建步骤边界、ABI 输入输出与独立 RKNPU DEB builder 的接口已足以确定；**P0 静态接口研究阶段完成**。
- P0 生产集成仍未完成：NC workflow 尚未实现；ABI 导出脚本尚未接入同次 Armbian build；DEB builder 尚未从历史 workflow 提取；工具链依赖未完全锁定。
- 独立编译 run 49510408061 截至本节记录时仍在运行；A1 patch 0004 已加入独立编译 workflow，run 49513600030 等待前一 run 释放并发组。
- 因此工作重心从“继续扩大打包框架静态研究”切换为“A1–A4 修复补丁研究与制作”。NC 生产集成作为 P0 的后续关闭条件保留，不要求先完成完整 NC workflow 才能制作/验证驱动补丁。

**状态口径：** P0 STATIC INTERFACE AUDIT = COMPLETE；P0 NC PRODUCTION INTEGRATION = NOT IMPLEMENTED。
