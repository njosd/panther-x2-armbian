# Panther X2 NC-L2：复用既有 Armbian 内核产物与流程纠偏（2026-12-18）

更新日期：2026-12-18  
状态：**已确认取消错误的完整内核构建 Run；已找到可复用的 NB #44 / 6.1.194 内核 Debian Artifact。NC 独立 L2 的参数自动继承与正式入口尚未完成。**  
范围：GitHub 仓库与 Actions 证据审查；不操作 Panther X2 实机，不修改生产内核 Pin，不合并 RKNPU PR #3。

## 1. 本次流程纠偏

Run [#50253244161](https://github.com/njosd/panther-x2-armbian/actions/runs/50253244161) 已由用户取消。最终 Job 状态为 `cancelled`：

- 前置回归测试、固定 Armbian Framework checkout、Kernel/DTS 输入解析、NPU Extension staging 和 PR #3 输入断言均通过。
- `Build Panther X2 with Armbian native pipeline` 步骤被取消。
- 后续 NPU 包验收、provenance、上传步骤均 skipped。
- 因此本 Run **没有产生 S4 Kernel/Headers/ABI Artifact，也没有 L2 PASS 证据**。

这次 Run 的设计错误在于：为了验证 L2，重新调用 `./compile.sh build`，把 L2 验证耦合到完整 NB/Armbian 构建。该路径会再次构建和打包内核，违背 NC 阶段复用目标。不得将其重启或作为 NC-L2 的实现模板。

## 2. 已存在、可复用的内核构建产物

NB #44 / Linux 6.1.194 的既有构建 Run：

- Run：[#49060568694](https://github.com/njosd/panther-x2-armbian/actions/runs/49060568694)
- Run conclusion：success
- Kernel source：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- Kernel release：`6.1.194-legacy-rockchip64`
- Armbian Framework：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel Debian Artifact：`panther-x2-nb-6.1.194-kernel_default-jp_tvbox-debs`
- Artifact ID：`16656840085`
- Artifact SHA-256：`40dd31364b0efd5ca2ce6c5e6c672c09d1056957be4b4ae44d7cade90b4d0461`
- 对应 audit Artifact：`panther-x2-nb-6.1.194-kernel_default-jp_tvbox-audit-report`，ID `16656685525`
- 两个 Artifact 均未过期（查询时间 2026-12-18）。

这套既有 Debian 包中包含精确 Headers 包。当前仓库已有的 `.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` 已明确引用该 Run、Artifact、Kernel commit、Kernel Release 和 Headers DEB SHA-256。该工作流的路径是下载并校验既有 Headers，而不是重新运行 NB 内核构建。

## 3. 既有 L2 验证证据与限制

历史 Run [#50075500590](https://github.com/njosd/panther-x2-armbian/actions/runs/50075500590) 成功完成了：

- 下载并使用既有 NB #44 产物；
- 准备匹配的 NB Kernel Kbuild tree；
- 构建 RKNPU 模块；
- 通过 Kernel 顶层 Makefile 执行外部模块构建；
- 上传构建证据。

但该 Run 使用的驱动源码 commit 是旧版本 `8be8d4ad3885b0480a5aae4619392fff89230698`，不是 PR #3 当前 HEAD `c8209d42f7d35ffda13980ac871acce70d01db3c`。因此它证明“复用已有内核构建材料进行模块验证”这条路线可行，不构成当前 PR HEAD 的 L2 验收。

当前 `.github/workflows/test-rknpu-pr3-l2-6.1.194.yml` 已将驱动 Pin 更新为 PR #3 当前 HEAD，并引用上述既有 NB #44 Headers Artifact。该 Workflow 尚不能直接视为 NC 正式入口，且其实现仍有待收敛项：

- 在 Workflow 中手工固定 `ARCH`、`CROSS_COMPILE`、`LOCALVERSION`、Kernel Release、源码 commit 和 Headers Artifact 标识；
- 独立 checkout Kernel source，并对 Headers 输出目录执行 `modules_prepare`；
- 这些操作没有重建 Kernel Image 或 in-tree modules，但仍不是 NC 期望的完整 Artifact/Manifest 参数继承机制；
- 尚未由当前 PR HEAD 的一次成功 Run 证明完整 L2 验收。

## 4. NC 正确的构建/验证边界

### S1–S4：只负责生成并缓存内核构建身份

- S1：精确源码及 Git 元数据快照。
- S2：Armbian 原生 patch lifecycle 与补丁后源码快照。
- S3：最终 Kernel 配置及配置身份。
- S4：Armbian 原生 Kernel build/install/Headers/Debian packaging；导出同一次构建的 Kernel Release、最终 `.config`、`Module.symvers`、Headers、工具链身份、源码/Framework/patch/config identity、包 Hash 和 Stage Manifest。

S4 是内核构建的唯一阶段。S4 Artifact 有效时，后续 L2 不得重新运行 S1–S4。

### L2：只消费 S4 Artifact

L2 输入必须来自指定 S4 Artifact 和其 Manifest，包括：

- Kernel Release 与源码/Framework/patch/config identity；
- Armbian Headers / Kbuild 输出；
- 同次构建的 `.config` 与 `Module.symvers`；
- 原构建架构、工具链及编译器身份；
- RKNPU 源码 commit、模块构建规则和输入 Hash。

L2 只执行 RKNPU 外部模块编译、modpost、ELF、vermagic、符号依赖及产物 provenance 检查。它不得调用 `./compile.sh build`，不得重新生成 Kernel Image、in-tree modules 或 Kernel Debian packages。

若 Kbuild 需要准备 host tools/generated files，应严格证明该步骤仅作用于临时 L2 工作副本，不修改或覆盖 S4 父 Artifact；能直接消费已准备 Headers 时优先直接消费。不能把 `modules_prepare` 误报为完整内核编译，也不能把它当作已经实现完整 Artifact 复用的证据。

## 5. NC 正式入口与临时 PR 验收的区别

- 当前 `test-rknpu-pr3-l2-6.1.194.yml` 可以作为 PR #3 当前 HEAD 的临时 L2 验收 harness，但在参数自动继承和 Artifact schema 收敛前，不应被称为 NC 正式 L2。
- NC 正式实现仍应由唯一入口统一选择 S1–S4、L1–L4 阶段，校验父 Artifact ID/digest/Manifest，并按输入身份复用有效 Artifact。
- 不为 S1、S2、S3、S4、L2 等各阶段建立互相平行的正式 Workflow。
- 本次 NB #44 Artifact 可用于验证当前 PR #3 的驱动 ABI（前提是 Manifest/Headers 身份校验全部通过），但不能替代未来 NC 自身 S4 Artifact 的完整输出接口验收。
- 不能把旧 NB build 或 PR #3 旧 driver commit 的成功结果移植为当前 PR HEAD 的验收结果。

## 6. 当前状态与下一步

| 项目 | 状态 |
|---|---|
| Run #50253244161 完整内核构建 | CANCELLED；不重启 |
| NB #44 / 6.1.194 Kernel Debian Artifact | 已存在，可复用 |
| 真实 Kernel source S1/S2 | VERIFIED（Run #50240498282）；不重跑 |
| 旧 driver commit 的模块/DTBO 构建 | VERIFIED（Run #50075500590）；只作为流程证据 |
| 当前 PR #3 HEAD L1 审查 | 尚未完成 |
| 当前 PR #3 HEAD L2 | 尚未通过 |
| 当前 PR #3 HEAD L3 | 需核对是否有覆盖当前 HEAD 的有效证据 |
| NC 单一入口及 S1–S4/L1–L4 Artifact 交接 | 尚未实现 |
| PR #3 合并、Panther 生产 Pin 更新 | 未执行；保持冻结 |

下一步按以下顺序推进：

1. 完成 PR #3 当前 HEAD 的 L1 完整源码审查，并核对 L3 证据的源码身份。
2. 审查现有 PR #3 L2 harness 与 NB #44 Artifact/Manifest 的真实字段，确定哪些 Kbuild 参数可从 Armbian 构建产物自动导出，消除重复手工固定值。
3. 将当前 PR 的临时 L2 验收改为仅下载/校验既有 Kernel Artifact，再编译当前 PR HEAD 的外部模块；禁止完整 Kernel build。
4. L2 当前 HEAD 验收通过后，再将这套实现纳入 NC 唯一入口和标准 Stage Artifact schema。
5. L1/L2/L3 全部满足 PR 合并门禁后，才允许 Ready、Squash Merge 和后续单独更新 Panther 平台 Pin。

本报告不授权重建 Kernel、不授权设备操作、不授权 PR 合并或生产 Pin 修改。


## 7. 补充核实：Armbian 原生工具链身份与 L3 输入连续性

对 NB #44 Run #49060568694 的完整 Job 日志进行只读筛查，找到以下原生构建运行时证据：

- Armbian 解析出的目标架构：`AArch64`。
- `KERNEL_COMPILER=aarch64-linux-gnu-`。
- Armbian 报告的 Kernel compiler：`aarch64-linux-gnu-gcc 14.2.0`。
- 日志显示 Kernel headers package 从同次 Kernel worktree 导出，并包含该次构建的 `.config` 与 `Module.symvers`。
- 当前临时 L2 workflow 安装 GCC 14 cross compiler，与上述工具链主版本匹配；但它仍然手工指定 prefix/version，而非从父 Stage Manifest 读取。

这说明 S4 的工具链身份并非无法获得：Armbian 在原生构建阶段已经解析并输出了这些值。正式 S4 应将架构、`KERNEL_COMPILER`、实际 compiler binary/version、host compiler 等写入机器可读 Manifest；L2 只读取 Manifest，不重新猜测或让用户输入。

另对 PR #3 旧验证 commit `8be8d4ad3885b0480a5aae4619392fff89230698` 与当前 HEAD `c8209d42f7d35ffda13980ac871acce70d01db3c` 执行 GitHub compare：

- 当前 HEAD 正好领先 4 commits。
- 这 4 commits 只修改 `docs/development/panther-rknpu-patch-migration.md`、`src/rknpu_drv.c`、`src/rknpu_iommu.c`。
- 三个 DTS overlay、Makefile 及 DTBO 构建规则没有变化。

结合 Run #50075500590 已对三层 DTBO、顺序组合和 NB #44 base DTB 结构做过验收，**L3 的源输入身份连续性已得到确认，可复用旧 Run 的 L3 证据**；仍须在正式验收记录中引用原 Run 和精确 DTS tree identity，不能把旧 driver module build 当作当前 HEAD 的 L2 证据。



## 8. 实际解包 NB #44 Headers DEB：Kbuild 身份字段可自动读取

已下载并校验来源为 Run #49060568694 的 Kernel Debian Artifact ZIP（Artifact ID `16656840085`，ZIP SHA-256 `40dd31364b0efd5ca2ce6c5e6c672c09d1056957be4b4ae44d7cade90b4d0461`），只在临时分析目录解包 Headers DEB，没有修改仓库或设备。

实际 Headers DEB 核对结果：

- Package：`linux-headers-legacy-rockchip64`
- Architecture：`arm64`
- Headers tree：`/usr/src/linux-headers-6.1.194-legacy-rockchip64`
- `include/config/kernel.release`：`6.1.194-legacy-rockchip64`
- `include/generated/compile.h`：
  - `UTS_MACHINE="aarch64"`
  - `LINUX_COMPILER="aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0, GNU ld ..."`
- `.config`：
  - `CONFIG_ARM64=y`
  - `CONFIG_CC_VERSION_TEXT="aarch64-linux-gnu-gcc (Debian 14.2.0-19) 14.2.0"`
  - `CONFIG_GCC_VERSION=140200`
  - `CONFIG_CLANG_VERSION=0`
- `Module.symvers`、`.config`、生成头文件和 Kbuild Makefile 均存在。

因此当前 NB #44 的 L2 Kbuild 参数无需再手工写死：

| Kbuild 字段 | 自动来源 |
|---|---|
| `ARCH=arm64` | Headers DEB Architecture + `UTS_MACHINE` + `CONFIG_ARM64` |
| `CROSS_COMPILE=aarch64-linux-gnu-` | `LINUX_COMPILER` / `CONFIG_CC_VERSION_TEXT` 中的编译器 executable |
| Compiler identity/version | `compile.h` 与 `.config` |
| `KERNEL_RELEASE` | `include/config/kernel.release` |
| `LOCALVERSION` | Kernel source `kernelversion` 与上述 release 的差值；执行时由精确 source tree 自动计算并再次核验 |
| `Module.symvers` / `.config` | 同一个 Headers DEB 内直接读取并计算 Hash |

`HOSTCC` 可使用 Runner 原生 host compiler 默认值，不应作为用户输入。若 Headers 中无法解析出架构、编译器或 release，或 source tree 计算的 release 与 Headers 不一致，L2 应立即 fail-closed。

这次实际解包关闭了“这些参数能否从 Armbian 原生 Headers 产物继承”的关键疑问。下一步可把解析逻辑写成有回归测试的 resolver，并让临时 PR #3 L2 harness 消费它；仍不需要重新构建 Kernel。


## 9. 复用现有 ABI 导出 helper，避免再造一套

继续检查仓库后发现已有脚本 `scripts/panther-x2-nb/export-kernel-build-inputs.sh`（当前 main blob SHA `3566a36245badb75268e77a6858ad488c984cac7`）。它目前：

- 从 Armbian `output/debs` 中定位唯一 Headers DEB；
- 解包并校验 `.config`、`Module.symvers`、generated headers 与 modpost 文件；
- 导出 Headers DEB、`kernel.config`、`Module.symvers` 和 `KERNEL-BUILD-INPUTS-MANIFEST.txt`。

但它当前没有被 NB workflow 或 NC L2 workflow 调用，也没有导出 `ARCH`、`CROSS_COMPILE`、compiler identity/version、`LOCALVERSION` 等 Kbuild context。

**纠偏要求：不另写一套重复的 Headers 导出工具。** 后续应先评估扩展该 helper 或将其核心能力抽成 NC 可复用函数，并为解析出来的 Kbuild context 增加回归测试。临时 PR #3 L2 harness 应下载既有 NB #44 Artifact，将 Headers DEB 放入受控 staging 路径后调用同一导出逻辑；再从 Headers 的 `compile.h` / `.config` 和精确 Kernel source tree 派生 Kbuild 参数。

当前阶段没有修改该 helper、没有修改 PR #3 L2 workflow，也没有触发新 CI。这样避免在没有审清已有实现前重复造工具。
