# Panther X2 NB / NC：基础软件包与 NPU 集成构建模型

更新日期：2026-12-18  
状态更新（2026-12-19）：**NB #44 / 6.1.194 已 CLOSED；其后续失败/取消尝试已归档，不是 NC 的输入或父流程。NC 是独立 Armbian 原生构建，当前固定目标为 Linux 6.1.195，已拥有自己的 Workflow、scripts 和 tests 命名空间。NC 静态与 RootFS 回归已通过，但完整构建、最终 TF 镜像和默认启动 DTB 的 NPU IOMMU 集成尚未完成。权威执行顺序以 [执行控制计划](../00-project/EXECUTION-CONTROL-PLAN.md) 为准。

本文保留 NB / NC 的架构设计与历史验证记录。当前 NB #44 是封存的基础系统证据样本；NC 从自己的 Kernel / Framework / NPU 固定输入开始独立构建，不依赖 NB workflow、Artifact 或缓存。本文旧段落中若仍出现“NC 在 NB 已验证产物之上构建”或旧脚本路径，以本段、执行控制计划和仓库边界迁移记录为准。

## 0. 最新实现状态补充 — 2026-12-19

本节是当前交付边界的权威补充；后文中关于单一 DTBO 输入、NPU 包仅有一个 Overlay 或 staging 测试尚未执行的旧记录，均以本节为准。

### NPU 功能包的默认内容

当前 RKNPU 源码固定为 `njosd/rknpu-module` commit `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`。NPU 包默认携带三层设备树，固定顺序：

1. Base Resource：`rk3566-rknpu-overlay.dts`
2. IOMMU：`rk3566-rknpu-iommu-overlay.dts`
3. OPP/Devfreq：`rk3566-rknpu-opp-overlay.dts`

三层均作为默认输入构建；分层不是可选功能开关。构建脚本会对本次 NC 选定的 base DTB 执行有序 `fdtoverlay`，并用 `fdtget` 校验 NPU/IOMMU phandle、OPP 频率/电压、1000 MHz disabled、600 MHz 初始时钟、供电常开和 QoS 属性。

当前 NC NPU DEB 内容为：
- 与同次 NC Kernel build 匹配的 `rknpu.ko`；
- 三个有序 DTBO，安装在 `/usr/lib/panther-x2-npu/overlays/`；
- merged DTB 审计副本，安装在 `/usr/lib/panther-x2-npu/dtb/`；
- `NPU-BUILD-PROVENANCE.txt`、overlay notes 和 package metadata。

默认启动 DTB 由 Stage A 在 linux-image/linux-dtb 打包前替换，因此 NPU DEB postinst 不修改 `/boot` 或启动配置；最终包内容仍待完整 Armbian build 验收。

### 已有验证，不等于完整交付

- NB #44 / Linux 6.1.194 的模块、Makefile 三层 DTBO 构建和实际 base DTB 叠加验证：[Run #50075500590](https://github.com/njosd/panther-x2-armbian/actions/runs/50075500590)，没有重建 kernel Image。
- NPU extension staging / shell regression：[Run #50077252664](https://github.com/njosd/panther-x2-armbian/actions/runs/50077252664)，通过。
- 这些是 NB #44 / 6.1.194 的历史实验结果，不是 NC 6.1.195 ABI 证据。NC 目前已有独立 RootFS regression 与 staging CI；完整 NC build 尚未执行。

### RKNN Runtime 单独交付

`librknnrt.so` 是板端 RKNN 推理所需的用户空间 Runtime，不能视为 `rknpu.ko` 的组成部分。Runtime 与 driver DEB 分开管理版本和兼容性。v2.5.0 的官方来源、LICENSE、ARM64 文件 Git blob SHA1/size 已完成静态核验；NPU 仓库实现了用户主动接受许可后的本地下载/校验/安装/卸载/状态工具，但尚未执行。与 driver pin 的运行时兼容性仍未验证，下载后的本地 SHA256、C API smoke test 和设备推理验证仍待完成。因此不把 Runtime 二进制放入仓库、公共 CI Artifact、NPU DEB 或公共 TF image。

`rknn_server` 不作为 ARM64 正常推理的默认服务依赖；PC 端 `rknn-toolkit2` 不安装到 Panther X2。Immich 默认 ML service 不会自动使用 RKNN Runtime，Immich 后端适配需单独评估。

### 当前未完成的交付门

- NC 正式 Armbian 入口和 NC 专属 scripts/tests 已完成；完整 6.1.195 构建尚未执行。
- NPU DEB package builder、Artifact registration、RootFS installer hook 和 provenance 已实现并通过静态/RootFS CI；真实同次 Kernel build 产物及最终镜像仍待验证。
- 当前 NC 交付模式固定为 separate；bundle 不在当前交付范围。
- Runtime v2.5.0 官方 LICENSE 已审查：用户必须先阅读/接受，且未明确授权第三方再分发原始未修改 Runtime 二进制，因此不进入 NPU DEB/公共 Artifact/公共 TF image。NPU 仓库已记录 tag/commit、ARM64 文件路径、Git blob SHA1/size，并实现用户主动接受许可后的本地下载/校验/安装/卸载/状态工具（未执行）；下载后的本地 SHA256 和 driver/Runtime 兼容性仍待验证；model-backed C API 初始化/query/destroy smoke-test 工具已实现但尚未执行，执行时需要用户授权的 RKNN 模型。
- NB workflow 已移除 NPU 职责，NC build 保留精确 workflow_dispatch + branch/version allowlist。
- 未在 Panther X2 实机加载模块、应用 Overlay、修改启动配置或运行推理。

---

## 1. 总体原则与职责边界

- **NB：** 独立完成 Panther X2 Linux 6.1.y 基础软件包的 Armbian 原生构建与打包验证，覆盖 Kernel Image、Headers、DTB、Modules 及对应 Debian 包和 provenance。NB 不负责 NPU 驱动集成。
- **NC：** 从自身固定的 Kernel、Framework、NPU driver 和板级输入独立执行 Armbian 原生构建、NPU 集成、Debian packaging、RootFS 与 TF 镜像交付。NB #44 只提供历史证据，不是 NC 前置步骤。
- NB #44 的 workflow 与脚本仅作为历史构建实现保留；NC 当前使用 `.github/workflows/build-panther-x2-npu-armbian-native.yml`、`scripts/panther-x2-nc/` 和 `tests/panther-x2-nc/`。NC 不调用 NB 目录，也不把 NB 的构建产物作为固定输入。
- NC 使用同一固定 Armbian Build Framework 和原生构建/打包机制，不另起一套完整内核或系统打包体系，也不要求用户先独立运行 NB 再运行 NC。
- NPU 功能包与基础系统产物可分开交付。安装 NPU 功能不要求通过 `armbian-install` 把 TF 系统整体迁移到 eMMC，也不自动替换现有系统、内核或 U-Boot。
- NC 的 NPU 关闭模式应保持基础构建行为；NPU 开启时增加与本次精确 Kernel 构建身份匹配的 NPU 功能包。

## 2. NC 输入界面

当前 NC 正式构建入口为独立 Armbian-native workflow；输入与固定值如下。NB workflow 不提供 NPU 输入，也不负责 NPU 构建：

| 输入 | 类型 | 默认值 | 规则 |
|---|---|---|---|
| NPU 支持 | 当前 workflow 固定启用 | 是 | NC workflow 设置 `INCLUDE_NPU_SUPPORT=true`；系统板级模板默认 `no`，由 NC preparation 显式 opt-in |
| NPU 交付方式 | 当前 workflow 固定 | separate | 只交付独立 NPU DEB 和完整 TF 镜像；bundle 暂不启用 |

建议 workflow input 标识：

- `include_npu_support`：`false` / `true`，默认 `false`。
- `npu_delivery_mode`：`separate` / `bundle`，默认 `separate`。

“交付方式”只控制最终下载物如何组织，不改变基础镜像或 NPU 包本身的构建内容。

## 3. 三种交付结果

这是两种构建模式下的三种交付形式：

| 编号 | 条件 | 下载产物 | 内容 |
|---|---|---|---|
| 1. 基础交付 | NPU = 否 | 基础镜像 artifact | NB 原有可刷写镜像及 manifest / checksum |
| 2. 分离交付 | NPU = 是，方式 = separate | 两个独立 artifact | 基础镜像 artifact + NPU 功能安装包 artifact |
| 3. 整合交付 | NPU = 是，方式 = bundle | 一个整合下载 artifact | 一个压缩包，内部同时包含基础镜像和 NPU 功能安装包及各自校验资料 |

第 2、3 种的底层构建产物完全相同，区别仅是下载交付形式。整合交付不得把两个内部产物合并成不可独立维护的单体安装程序。

## 4. 组件边界

### 4.1 基础镜像

- 继续使用 NB 原有 Armbian-native 构建。
- RGA 使用 NB 内核树原生 `rockchip-rga.ko`，随 NB 对应的内核模块 Debian 包交付；不另引入厂商 RGA 源码或未经验证的 Overlay。
- RGA 的构建/模块包/probe/实际图像处理仍按各自验收层级判定，不因出现 NC 选项就宣称功能已验证。
- NPU 选项开启与否，不应让基础镜像被迫包含实验性 RKNPU 驱动或 RKNN Runtime。

### 4.2 NPU 功能安装包

目标是提供一个用户侧单独安装入口；内部可以包含多个版本化组件，但必须可审计、可独立升级和回退。候选内容包括：

- 与该次 NB kernel release、源码 commit、配置和 ABI 精确匹配的 RKNPU kernel driver Debian package；
- 经来源、许可证和 ABI 兼容性审计的 RKNN Runtime（只有确认适用于 RK3566 / 当前系统后才纳入）；
- 必要的配置、设备规则、安装前检查、卸载/回退脚本和说明；
- 构建 manifest、来源 commit、模块 vermagic / 符号兼容性信息及 SHA-256。

RGA 不应被重复塞入 NPU 包：它属于 NB 内核模块交付。若未来验证发现额外用户态组件确有必要，再以独立依赖形式纳入，不得将“RGA”名称当作功能已通过的证据。

### 4.3 精确兼容性

NPU 包必须绑定目标 NB 构建身份，至少记录：

- kernel release；
- Linux source repository / commit；
- Armbian framework commit；
- 最终 kernel `.config`；
- 对应 `Module.symvers` 或可证明等价的符号版本资料；
- RKNPU 源码 commit、补丁版本、工具链与构建参数。

不得仅凭相同的 Linux 主/次版本号认定模块兼容。内核升级后，必须使用新内核对应的构建材料重新生成并验证模块包。

## 5. 安装和设备安全边界

- NC 最终 Kernel / linux-dtb 包必须包含经验证的 Panther X2 默认 DTB；NPU 节点与 IOMMU 必须在该默认 DTB 中启用。
- 默认 DTB 的生成和替换属于 NC Armbian 原生 Kernel packaging 阶段，不属于 NPU DEB 的安装副作用。
- NPU DEB 可以附带 DTBO、merged DTB 和 provenance 作为审计/恢复材料，但不得在 postinst 中改写 /boot、启动配置、U-Boot 或自动应用 overlay。
- TF 镜像中的启动配置应继续引用 Armbian 生成的默认 DTB 路径；最终 linux-dtb DEB 和镜像必须验证其文件 SHA256 与 NC Stage A 产物一致。
- 不自动加载模块、不自动重启、不执行 armbian-install、不把 TF 系统迁移到 eMMC。
- 设备端安装、模块加载、IOMMU probe、IRQ/DMA、PM Runtime、Runtime C API 和实际推理验证，均需在 CI 产物通过后另行计划并取得明确授权。
- 仓库 CI 成功不等于授权修改 Panther X2 实机。

## 6. 实施顺序与完成门

NB #44 / Linux 6.1.194 已 CLOSED。NC 不以 NB #44 的 Kernel、Headers、Module.symvers、Artifact、缓存或配置快照为输入。L1–L4 是 NC 内部验证维度，不是 NB → NC 的串行依赖，也不要求拆成四个独立 Workflow。

1. **NC 输入锁定：** Kernel 6.1.195、Armbian Framework、RKNPU driver、Panther X2 board DTS、Kernel config、补丁、工具链和输入 Hash。
2. **L1 驱动与平台输入审查：** 核对 RKNPU driver、Linux API、IRQ/IOMMU/DMA、板级 DTS、overlay 顺序、资源/时钟/电源域和来源许可。
3. **Stage A — 默认 DTB 集成：** 在 Armbian 原生 `pre_package_kernel_image` hook 中复用同次构建的 base DTB，构建并合并 Base Resource → IOMMU → OPP，验证节点/Phandle/OPP，并替换实际打包的默认 DTB。
4. **Stage B — 驱动与 NPU 包：** 在适当的后续 Kernel headers 生命周期中，使用同次构建的 Kernel / Headers / Module.symvers 编译模块、完成 modpost/vermagic/ABI 检查，并生成 NPU DEB；复用 Stage A 的 DTBO、merged DTB 和 manifest，不重复编译或叠加。
5. **L3/L4 RootFS 与镜像交付：** 通过 Armbian 原生包注册、RootFS 安装和镜像生成完成独立 NPU 包及完整 TF 镜像；所有产物记录 provenance、SHA256 和依赖关系。
6. **RKNN Runtime：** 单独核实官方许可、ARM64 文件来源与 SHA256，设计用户主动接受许可后的获取/安装/卸载/状态检查及 C API smoke test。
7. **实机验证：** 仅在完整镜像和软件栈验收后，另行授权执行 TF 卡验证；不得自动写入 eMMC。

## 7. 当前状态（2026-12-19）

- **NB：** NB #44 / 6.1.194 成功基线保留为历史证据；其后失败/取消尝试和 6.1.194 NPU 拼接式工作流已归档，不作为 NC 输入。
- **NC Workflow：** `.github/workflows/build-panther-x2-npu-armbian-native.yml` 已存在；NC 自有实现位于 `scripts/panther-x2-nc/`，测试位于 `tests/panther-x2-nc/`。
- **NC 回归：** Native staging static validation Run `50489893126`、RootFS regression Run `50489897906`、NB base-system boundary regression Run `50489897904` 均通过，head `db74d957e03934672e39d31944a3d2815d06ef0f`，覆盖 6.1.195 resolver、system-owned DTS/DTS_DIR staging、输入身份、缓存恢复、RootFS handoff、Armbian hook 顺序、Stage A clean-before-DTBO、Stage B no-clean、Workflow YAML/shell 和安全门禁。
- **系统 DTS：** 三个 Panther X2 专属 NPU overlay 已复制到系统仓库 `config/armbian/dts/panther-x2/`，NC extension 已按 SHA256 校验并 staging；NPU 仓库旧 DTS 文件暂时保留以维持来源追溯。
- **默认 DTB：** Stage A `pre_package_kernel_image` hook 和 Stage B `pre_package_kernel_headers` 复用逻辑已实现；静态/RootFS CI 已通过 hook 顺序和原子替换 helper 测试。完整 Armbian build 尚未执行，最终 linux-dtb DEB/TF 镜像是否包含 IOMMU-enabled 默认 DTB仍待实证。系统仓库 Draft PR #22 已建立（base 为 PR #21 head），NPU 仓库 Draft PR #4 已建立；均未合并。
- **完整构建：** NC 完整 6.1.195 Armbian build、NPU DEB、最终 TF 镜像尚未执行/交付；完整构建授权门禁保持 fail-closed。
- **Runtime：** 当前 NPU 仓库尚无 RKNN Runtime 下载/许可/安装工具和 C API smoke test；Runtime 不包含在当前 NPU DEB 中。
- **OPP：** 现有 OPP 数值仍是待验证候选，不代表 Panther X2 silicon-bin 或生产稳定性结论。
- **设备安全：** 未刷写 SU08G/eMMC，未修改实机系统或启动配置。

## 8. NC 构建入口与 Armbian 原生构建集成边界

- NC 的正式入口是 `.github/workflows/build-panther-x2-npu-armbian-native.yml`，不得把 NB Workflow 改名冒充 NC。
- NC workflow 只调用 `scripts/panther-x2-nc/` 和 `tests/panther-x2-nc/`；不得调用 `scripts/panther-x2-nb/`、`tests/panther-x2-nb/` 或旧 `scripts/panther-x2-npu/`。
- NC 从固定 Kernel / Framework / driver / board DTS 输入开始独立执行 Armbian 原生生命周期。NB #44 的历史产物和后续失败尝试均不是 NC 输入。
- NPU 关闭时，基础系统也必须由 NC 自身构建；NPU 开启时，在同一 NC Kernel build 中增加驱动和 NPU 包。不得先跑 NB 再跑 NC，也不得用另一个 Run 的 Kernel/Headers/Module.symvers 冒充同次构建输入。
- Kernel config 必须显式启用并验收 `CONFIG_ZONE_DMA32=y`；IOMMU 必须进入最终默认启动 DTB，而不仅是生成独立 DTBO 或 NPU DEB 内的 merged DTB。
- NC 的 Kernel、Headers、Module.symvers、DTB、模块、NPU DEB、RootFS 和 TF image 必须有一致的 provenance/hash/ABI 关系。
- S1–S4、L1–L4、R1–R4 是研究/验收维度，不是要求拆成独立 Workflow/Artifact 的固定流水线。必须遵循固定版本 Armbian Framework 的原生生命周期；只在材料足够、接口可验证时跨阶段复用。
- 输入未变时复用有效产物；输入变化时只使受影响阶段及下游失效。不得为了缓存命中率或阶段独立性破坏 Armbian 原生流程。
- NC 完整构建授权门禁不得为测试方便而绕过；本次目录迁移和回归测试不触发完整 Kernel build，不操作设备。

## 9. NC Armbian extension 与 NPU 附加包集成（当前实现与待完成项）

本节按固定 Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的源码核查结果和当前 NC 实现更新。

### 9.1 Extension 注入

- NC 的准备脚本 `scripts/panther-x2-nc/prepare-npu-extension.sh` 将 extension 放入实际构建使用的 `userpatches/extensions/panther-x2-npu.sh`，并将 builder、control、Armbian Framework commit、System repository commit 和三个系统仓库 DTS 文件 staging 到 `userpatches/panther-x2-npu/`。
- Panther X2 board config 仅在 NPU support 显式开启时启用该 extension；NPU 默认关闭。
- 固定 Framework 的 extension manager / `ENABLE_EXTENSIONS` / `USERPATCHES_PATH` bind mount 行为已静态核实，NC extension staging 和 identity 回归已通过。
- 当前 NC workflow 调用独立 `scripts/panther-x2-nc/`，不调用 NB 路径。

### 9.2 NPU 输入身份与缓存

当前 NC extension 的 Artifact identity 显式覆盖：
- RKNPU driver repository 精确 commit；
- System repository commit；
- 三个 Panther X2 board DTS 的 SHA256；
- extension、NPU package builder、Debian control 文件内容摘要；
- Armbian Framework commit 和 Kernel Artifact 的输入身份；
- 同次 Kernel build 的配置、补丁和 ABI 身份。

系统 DTS 在 NC extension staging 时按 SHA256 校验，identity manifest 在缓存查找前形成并持久化；RootFS regression 已验证跨生命周期 identity persistence、cache recovery、DEB reversion 和 artifact obtain orchestration。

### 9.3 Armbian 原生包生命周期

固定 Framework 的 `kernel-debs.sh` 已确认：
- `artifact_kernel_extra_packages` 用于登记额外 NPU Kernel Artifact DEB。
- `pre_package_kernel_image` 在 linux-image 包复制 DTB 到 `/usr/lib/linux-image-...` 前执行；随后才生成独立 linux-dtb DEB。
- `pre_package_kernel_headers` 位于 linux-headers package callback，执行顺序晚于 linux-image 和 linux-dtb 包。

因此当前实现拆为两个 hook：
1. **Stage A — `pre_package_kernel_image`（已实现）：** 从 `tmp_kernel_install_dirs[INSTALL_DTBS_PATH]` 读取本次构建的 base DTB，使用系统仓库 DTS 构建并按 Base Resource → IOMMU → OPP 顺序合并，完成结构验证后原子替换 `BOOT_FDT_FILE`。写入 base、merged、default DTB SHA256 和 stage manifest。
2. **Stage B — `pre_package_kernel_headers`（已实现）：** 只构建 RKNPU 模块并创建 NPU DEB；复用 Stage A 已生成的 DTBO、merged DTB 和 manifest，不再次清理 staged DTS、不重复编译/合并 overlay。

当前 builder 已拆分：Stage A 在 `pre_package_kernel_image` 中编译 DTBO、合并/验证 merged DTB、原子替换 `INSTALL_DTBS_PATH/BOOT_FDT_FILE` 并写入 stage manifest；Stage A 在 DTBO 编译前执行一次完整 `make clean`；Stage B 在 `pre_package_kernel_headers` 中校验 manifest 和默认 DTB hash 后直接编译模块并创建 NPU DEB，不再调用任何 clean target，避免删除 Stage A DTBO/merged DTB，也不重编译/二次合并 staged overlays。该实现已通过静态和 RootFS 回归，但尚未由完整 Armbian build 实际执行。

### 9.4 当前验证边界

- 已通过：NC extension staging、DTS SHA256 校验、Artifact identity、Kernel Artifact cache recovery、RootFS package registration/handoff、shell/YAML 静态检查、Armbian hook 顺序静态核验、Stage A/Stage B 单次构建边界和默认 DTB 原子替换 helper。
- 未执行：完整 Kernel / RKNPU build、真实 Stage A overlay 编译/合并、最终 linux-dtb DEB 内容检查、TF 镜像生成。
- NPU DEB 安装脚本不修改启动配置；默认 DTB 应由同一次 NC Kernel build 生成并进入 linux-dtb DEB。
- RKNN Runtime 仍独立于 Kernel driver，当前未包含在 NPU DEB 中。

### 9.5 当前下一步

下一步是在授权的 NC branch 上通过 workflow_dispatch 启动完整 Armbian 6.1.195 构建，实际验证 Stage A overlay 编译、默认 DTB 进入 linux-image/linux-dtb DEB、NPU DEB RootFS 安装、模块 ABI/vermagic、最终 TF 镜像和完整 provenance。此 build 不写入任何实机存储。

## 10. 历史研究：NB #44 kernel source snapshot transport（2026-12-18；非 NC 输入）

**历史状态说明：** 本节是围绕 NB #44 / Linux 6.1.194 的研究记录，相关 workflow 已归档。其 S1/S2 成功或未完成的实验结果均不是 NC 的 Kernel 输入、父 Artifact 或必须复用的前置步骤。NC 应从自身 6.1.195 固定输入重新验证所需的跨 Run 恢复机制。\n\n为后续 NPU L2 跨 Job 构建准备精确源码输入，新增独立研究记录：[Panther X2 Armbian 真实内核源码快照研究](../reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)。

- **已验证（合成仓库）：** Run #50239003257 的 Full/Shallow S1 导出、Artifact 上传、独立 Job 下载/恢复及 Armbian 原生 checkout 全部通过。
- **已建立、待运行（真实源码）：** 独立 workflow `.github/workflows/validate-panther-real-kernel-source-snapshot.yml`，固定 NB #44 的 `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb` 和 Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- 真实源码实验复用 NB resolver 的完整历史 `blob:none` partial clone 形态，S1/S2 调用固定 Framework 的 `kernel_prepare_git()`；S2 关闭 promisor remote 外网回退，检查目标 commit 的全部文件 blob 在恢复对象库中可用。
- 这不是 Armbian ORAS Full/Shallow gitball 的实际下载验证，也不是 kernel build。补丁、最终 `.config`、`Module.symvers`、headers、compiler identity 和 L2 package 尚未由本轮验证。
- 生产 NB workflow、NB kernel pin、实机和现有服务均未修改。NPU L2 后续必须继续消费同一次 Armbian 构建的精确 headers / `Module.symvers`，不能用源码快照替代 ABI 构建材料。

