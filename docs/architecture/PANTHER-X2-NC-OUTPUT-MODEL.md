# Panther X2 NB / NC：基础软件包与 NPU 集成构建模型

更新日期：2026-12-18  
状态更新（2026-12-19）：**NB #44 / 6.1.194 已 CLOSED；其后续失败/取消尝试已归档，不是 NC 的输入或父流程。NC 是独立 Armbian 原生构建，当前固定目标为 Linux 6.1.195，已拥有自己的 Workflow、scripts 和 tests 命名空间。NC 静态与 RootFS 回归已通过，但完整构建、最终 TF 镜像和默认启动 DTB 的 NPU IOMMU 集成尚未完成。权威执行顺序以 [执行控制计划](../00-project/EXECUTION-CONTROL-PLAN.md) 为准。

本文保留 NB / NC 的架构设计与历史验证记录。当前 NB #44 是封存的基础系统证据样本；NC 从自己的 Kernel / Framework / NPU 固定输入开始独立构建，不依赖 NB workflow、Artifact 或缓存。本文旧段落中若仍出现“NC 在 NB 已验证产物之上构建”或旧脚本路径，以本段、执行控制计划和仓库边界迁移记录为准。

## 0. 最新实现状态补充 — 2026-12-17

本节是当前交付边界的权威补充；后文中关于单一 DTBO 输入、NPU 包仅有一个 Overlay 或 staging 测试尚未执行的旧记录，均以本节为准。

### NPU 功能包的默认内容

当前 RKNPU 源码固定为 `njosd/rknpu-module` commit `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`。NPU 包默认携带三层设备树，固定顺序：

1. Base Resource：`rk3566-rknpu-overlay.dts`
2. IOMMU：`rk3566-rknpu-iommu-overlay.dts`
3. OPP/Devfreq：`rk3566-rknpu-opp-overlay.dts`

三层均作为默认输入构建；分层不是可选功能开关。构建脚本会对本次 NC 选定的 base DTB 执行有序 `fdtoverlay`，并用 `fdtget` 校验 NPU/IOMMU phandle、OPP 频率/电压、1000 MHz disabled、600 MHz 初始时钟、供电常开和 QoS 属性。

计划中的 NPU deb 内容为：
- 与本次 NB kernel ABI 匹配的 `rknpu.ko`；
- 三个有序 DTBO，安装在 `/usr/lib/panther-x2-npu/overlays/`；
- `OVERLAY-ORDER.txt`；
- build provenance 和 OPP/Overlay 说明。

包安装只放置文件，不应用 Overlay、不改写活动 DTB 或启动配置。实际应用仍是独立、可回退且需明确授权的步骤。

### 已有验证，不等于完整交付

- NB #44 / Linux 6.1.194 的模块、Makefile 三层 DTBO 构建和实际 base DTB 叠加验证：[Run #50075500590](https://github.com/njosd/panther-x2-armbian/actions/runs/50075500590)，没有重建 kernel Image。
- NPU extension staging / shell regression：[Run #50077252664](https://github.com/njosd/panther-x2-armbian/actions/runs/50077252664)，通过。
- 这些结果验证源码、模块和 Overlay 静态组合；没有执行 NPU-enabled Armbian/NC 完整构建，也没有生成/安装最终 NPU deb。

### RKNN Runtime 单独交付

`librknnrt.so` 是板端 RKNN 推理所需的用户空间 Runtime，不能视为 `rknpu.ko` 的组成部分。Runtime 应作为独立包纳入 NC 设计，和 driver deb 分开管理版本与兼容性。当前 2.5.0 仅是候选版本；RK3566 适配、与驱动 0.9.8 的兼容性、二进制获取来源及再分发许可尚未全部核实。因此目前不把 Runtime 二进制放入仓库或公共 CI Artifact，也不依赖设备首次启动时在线下载。

`rknn_server` 不作为 ARM64 正常推理的默认服务依赖；PC 端 `rknn-toolkit2` 不安装到 Panther X2。Immich 默认 ML service 不会自动使用 RKNN Runtime，Immich 后端适配需单独评估。

### 当前未完成的交付门

- NC 正式构建入口、阶段截断/复用及基础构建材料导出仍未完成。
- NPU deb 尚未通过受控 NB #44 package harness 实际生成；package install/remove、depmod、依赖闭包尚未验证。
- `separate` / `bundle` 产物组织与 cache hit/miss 尚未实现/验证。
- Runtime 独立 deb、版本/许可证和实际推理验收尚未完成。
- 主 NB workflow 的 NPU fail-closed guard 保持开启。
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

未来由 NC 正式构建入口收集系统构建参数及 NPU 交付选项。不得把这些选项描述为现有 NB workflow 已具备的完整 NC 入口：

| 输入 | 类型 | 默认值 | 规则 |
|---|---|---|---|
| 是否构建 NPU 支持 | choice / boolean | 否 | 否时完全走 NB 原有路径；是时才启用 NPU 附加构建 |
| NPU 交付方式 | choice | 分离交付 | 仅在选择“是”时生效；可选“分离交付”或“整合交付” |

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
- **NC 回归：** Native staging static validation Run `50481667104` 和 RootFS regression Run `50481667102` 均通过，覆盖 6.1.195 resolver、board DTS SHA256 staging、输入身份、缓存恢复、RootFS handoff、Workflow YAML/shell 和安全门禁。
- **系统 DTS：** 三个 Panther X2 专属 NPU overlay 已复制到系统仓库 `config/armbian/dts/panther-x2/`，NC extension 已按 SHA256 校验并 staging；NPU 仓库旧 DTS 文件暂时保留以维持来源追溯。
- **默认 DTB：** 尚未完成。当前 builder 能构建并验证三层 overlay 和 merged DTB，但尚未在 `pre_package_kernel_image` hook 中替换实际默认 DTB，也未验证最终 linux-dtb DEB/TF 镜像包含 IOMMU-enabled DTB。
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

## 9. Armbian extension 与 NPU 附加包集成设计（2026-12-17）

本节记录对固定 Armbian Build Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的只读源码核查结果。以下是已核实的原生接口与建议设计，不表示 NC extension 已实现或构建已通过。

### 8.1 Extension 注入与启用

- Armbian extension manager 支持通过 `ENABLE_EXTENSIONS`（兼容变量 `EXT`）启用 extension；逗号分隔多个名称。
- Extension 查找优先级包括 `${USERPATCHES_PATH}/extensions`，其次为 Armbian 源码树的 `extensions`。
- 目录式 extension 的标准形式为 `<extension-root>/<extension-name>/<extension-name>.sh`。
- 因此 NC 的建议形式是由 NB 准备阶段把受版本控制的 NPU extension 放入实际构建使用的 `userpatches/extensions/<name>/<name>.sh`，并在 Armbian extension manager 初始化前显式启用。不能只在宿主机 export 一个变量后就假定 Docker 内构建环境会继承它。
- **已核实的注入路径：** `prepare-armbian-build.sh` 将 extension 文件复制到 Armbian checkout 的 `userpatches/extensions/`；现有 `panther-x2-eth0` 即采用此方式。
- Panther 板级配置在 `do_main_configuration` 加载板级配置时执行 `enable_extension`；固定版本 `main-config.sh` 随后才调用 `initialize_extension_manager`。因此板级配置中的 `enable_extension` 调用处于允许加载 extension 的时间窗口。
- 固定版本 `cli-docker.sh` 明确将宿主机 `USERPATCHES_PATH` bind-mount 到容器内默认位置；不需要依赖宿主机自定义环境变量穿透 Docker，也不需要为 NPU 单独传递 `ENABLE_EXTENSIONS`。
- **NC 最小注入方案：** 沿用现有模式，由准备脚本把 NPU extension 放入 `userpatches/extensions/panther-x2-npu.sh`（浮动文件形式，与现有 eth0 extension 一致）；在 Panther 板级配置中仅当 `PANTHER_INCLUDE_NPU_SUPPORT=yes` 时调用 `enable_extension "panther-x2-npu"`。NPU 默认关闭，不加载该 extension。
- **仍待确认：** 上述路径已由固定版本源码静态核实，但尚未通过 NC 实际构建验证；同时还需核实 extension 输入文件如何纳入 Armbian artifact 版本摘要。

### 8.2 同次内核构建中的 NPU 包生成

固定 Armbian 版本提供以下集成点：

- `artifact_kernel_extra_packages`：登记额外 kernel artifact Debian 包。
- `pre_package_kernel_headers`：headers 打包阶段的 extension hook，可访问实际内核构建树及 headers 暂存内容；必须保留并确认 `KERNEL_HAS_WORKING_HEADERS=yes`，否则不能假定该 hook 一定执行。
- `create_kernel_deb`：使用 Armbian 原生 Debian 包生成流程创建附加包；NPU 包应使用独立暂存目录和独立内容回调，不修改 `linux-headers` 包目录。
- 附加包登记需要正确建立 artifact package / deb 映射；只登记包名而不生成对应 deb 不构成完整交付。
- NPU 模块和 DTBO 的编译输入必须来自本次 NB kernel build tree、同次生成的配置/符号资料及对应工具链；禁止使用 DietPi headers 或另一轮构建的同版本 headers 替代。

建议职责分工：

1. `artifact_kernel_extra_packages` 在 artifact 版本准备阶段登记 NPU 附加包。
2. `pre_package_kernel_headers` 在实际内核树和 headers 材料可用时，构建 RKNPU 模块与 DTBO，并通过 Armbian 的 `create_kernel_deb` 生成独立 NPU deb。
3. Armbian 原生 artifact 机制负责收集、命名和缓存基础 kernel deb 与附加 NPU deb。
4. NC 外层只负责将已生成的基础镜像与 NPU 包按 `separate` 或 `bundle` 组织交付，不重复构建内核或驱动。

### 8.3 缓存身份必须包含 NPU 外部输入

Armbian 会依据 artifact 版本决定是否复用缓存。固定版本 `artifact_kernel_prepare_version()` 的执行顺序已核实：先计算内核源码、补丁、配置和通用 hook 哈希，再调用 `artifact_kernel_version_parts`，随后才登记 `artifact_kernel_extra_packages`，最后形成 artifact 版本。因而 NPU 输入摘要必须在 `artifact_kernel_version_parts` 中加入，才能在缓存查找前生效。

需要特别注意：固定版本内建的 `hash_hooks` 列表包含 `pre_package_kernel_image`、`kernel_copy_extra_sources`、`pre_package_kernel_headers` 和 `kernel_extra_create_patches`，**不包含 `artifact_kernel_version_parts` 本身**。所以不能依赖该版本 hook 函数自动进入通用 hook hash；必须显式计算并加入摘要值。hook 函数中调用的外部脚本、控制文件、DTS 或其他仓库源码也不会因此自动递归纳入哈希。

因此，NC extension 必须把 NPU 输入身份显式纳入 kernel artifact 版本组成，至少包括：

- RKNPU 外部源码的精确 Git commit（若源码以归档形式提供，则使用归档 SHA-256）；
- DTBO DTS / overlay 输入内容摘要；
- NPU 构建脚本、补丁 series、Debian 控制文件摘要；
- 影响产物的编译参数和工具链身份。

上述摘要必须在 artifact 缓存查找之前确定。NPU 任一输入变化都应改变 artifact 身份，避免复用过期的 NPU deb。缓存命中时复用已包含 NPU deb 的完整 artifact；缓存未命中时才执行内核和 NPU 附加包构建。

### 8.4 当前完成状态与实施边界

| 项目 | 状态 |
|---|---|
| Armbian extension manager / `ENABLE_EXTENSIONS` 机制 | 固定版本源码已核实 |
| extension 标准目录与加载优先级 | 固定版本源码已核实 |
| `artifact_kernel_extra_packages` / headers hook | 固定版本源码已核实 |
| Armbian 原生附加 deb 生成机制 | 固定版本源码已核实 |
| NPU 外部输入纳入 artifact 缓存身份 | 设计要求已明确，尚未实现 |
| NB workflow 到 Docker 的 extension 注入 | 固定版本源码及现有 eth0 路径已静态核实；NC 尚未构建验证 |
| 同次 kernel tree 编译 RKNPU / DTBO | 设计已明确，尚未构建验证 |
| NC 正式 workflow 与交付 | 尚未实现 |

**下一步顺序：** extension 文件注入路径已经核实，无需再追查 Docker 环境变量传递。下一步只需收敛 NPU artifact 摘要的文件清单和版本字段，再确定单一 NPU extension 的三个 hook（`artifact_kernel_version_parts`、`artifact_kernel_extra_packages`、`pre_package_kernel_headers`）及最小参数接口。当前不新增 workflow、不触发 Actions、不修改设备，也不重建内核。


## 10. NB kernel source snapshot transport research（2026-12-18）

为后续 NPU L2 跨 Job 构建准备精确源码输入，新增独立研究记录：[Panther X2 Armbian 真实内核源码快照研究](../reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)。

- **已验证（合成仓库）：** Run #50239003257 的 Full/Shallow S1 导出、Artifact 上传、独立 Job 下载/恢复及 Armbian 原生 checkout 全部通过。
- **已建立、待运行（真实源码）：** 独立 workflow `.github/workflows/validate-panther-real-kernel-source-snapshot.yml`，固定 NB #44 的 `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb` 和 Framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`。
- 真实源码实验复用 NB resolver 的完整历史 `blob:none` partial clone 形态，S1/S2 调用固定 Framework 的 `kernel_prepare_git()`；S2 关闭 promisor remote 外网回退，检查目标 commit 的全部文件 blob 在恢复对象库中可用。
- 这不是 Armbian ORAS Full/Shallow gitball 的实际下载验证，也不是 kernel build。补丁、最终 `.config`、`Module.symvers`、headers、compiler identity 和 L2 package 尚未由本轮验证。
- 生产 NB workflow、NB kernel pin、实机和现有服务均未修改。NPU L2 后续必须继续消费同一次 Armbian 构建的精确 headers / `Module.symvers`，不能用源码快照替代 ABI 构建材料。

