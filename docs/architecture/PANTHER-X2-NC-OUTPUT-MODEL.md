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

- NPU 功能包只针对已存在的 Panther X2 Armbian 系统，不执行完整系统迁移，不运行 `armbian-install`。
- 在 SU08G 上完成安装/卸载、驱动 probe、IOMMU、PM Runtime、电源域、时钟、IRQ/DMA、RKNN Runtime 和实际推理验证后，才考虑在 192.168.9.6 的 eMMC 系统部署。
- 安装包不得默认替换内核、U-Boot 或基础 DTB；不得未经明确批准自动应用 overlay、改写启动配置、加载模块或重启。
- 如最终验证确实需要 DTB / overlay 或启动配置改动，应把它作为独立、可回退、需明确授权的安装步骤，不能隐藏在普通包安装副作用中。
- 设备端安装、加载、卸载和系统配置变更均需按项目操作授权执行；仓库 CI 成功不等于授权修改设备。

## 6. 实施顺序与完成门

实施顺序以 [NB / NC 执行控制计划](../00-project/EXECUTION-CONTROL-PLAN.md) 为准：先完成 NB Linux 6.1.y 基础软件包原生构建与打包验证，再推进 NC-L1、NC-L2、NC-L3、NC-L4。L1–L4 是同一套 NC 构建实现中的可截断验证阶段，不是四套独立 Workflow。

1. **NB 基础构建能力：** 固化 Framework、Kernel、配置、补丁和工具链身份；验证 Armbian 原生 Kernel / Headers / DTB / Modules Debian 包，导出可复用 ABI 材料和 provenance。
2. **NC-L1 输入审查：** 锁定驱动、补丁、三层 DTBO、Extension、包控制文件、工具链及 hash。
3. **NC-L2 模块构建：** 消费 NB 对应构建身份的精确 Kernel / Headers / Module.symvers 等产物，编译模块并完成 modpost、ELF 和 vermagic 验证。
4. **NC-L3 平台集成：** 验证 Panther DTS/DTBO 顺序、资源关系和 Extension 集成；输入未变且已有证据可复核时复用，不重复构建。
5. **NC-L4 原生打包：** 通过 Armbian 原生机制生成 NPU Debian 包并审查依赖、内容和适用生命周期。
6. **交付组织：** separate 发布独立产物；bundle 只封装已验证产物，不重建上游阶段。
7. **实机验证：** 另行计划并取得具体操作授权后执行。

## 7. 当前状态（2026-12-18 口径）

- **NB 职责：** 独立完成 Linux 6.1.y 基础软件包 Armbian 原生构建与打包验证；现有 NB #44 / 6.1.194 证据是基础基线，不自动代表所有 ABI 导出与软件包复用接口均已验收。
- **NC 职责：** 在 NB 已验证能力上集成 RKNPU，并通过同一套 NC 构建实现中的 L1–L4 阶段完成审查、模块编译、平台集成、原生 Debian 打包和交付。
- **交付形式：** 基础交付、NPU 分包交付、整体封装交付；整体封装只组织已验证产物，不重新构建上游阶段。
- **已完成的局部证据：** 三层 DTBO / base DTB 组合、NPU staging、package callback harness 等按各自精确输入引用；它们不等于 NC 正式 Armbian 端到端构建和最终包交付通过。
- **待实现/验证：** NC 正式入口、L1–L4 阶段截断与 Hash 复用、NPU-enabled Armbian 原生端到端打包、完整 separate/bundle 发布闭环。
- **Runtime：** RKNN Runtime 独立管理；版本、来源、兼容性、许可和推理验证仍需单独闭合。
- **设备安全：** 不采用 `armbian-install` 将 TF 系统整体迁移到 eMMC；设备端安装、模块加载和 Overlay 应用均需单独授权。
- **禁止推断：** 有 NPU 包构建产物不代表 NPU 已在设备可用；驱动加载成功也不代表 RKNN 或 Immich 已实际使用 NPU。

## 8. NC 构建入口与 Armbian 原生构建集成边界

**NB 与 NC 是两个职责不同的构建目标：NB 独立验证基础软件包；NC 在此基础上完成 NPU 集成。NC 需要自己的正式构建入口，但不得把 NB workflow 直接改称 NC，也不得要求用户先运行 NB workflow 再运行 NC。**

- NC 正式入口应收集系统构建参数、`include_npu_support` 和 `npu_delivery_mode`，并提供 L1–L4 阶段选择/截断及阶段产物复用能力。
- NC 内部使用固定版本 Armbian Build Framework 的原生构建与 Debian 打包生命周期；不另起自定义内核/系统镜像打包体系。
- NB 已验证的 resolver、板级配置、patch 管理、缓存、构建材料导出和打包能力可复用/整合进 NC 实现；复用代码/能力不等于复用 NB workflow 作为 NC 的执行入口。
- NC 每阶段记录输入/输出 Hash 和构建身份；输入未变时复用前阶段产物，输入变化时只使受影响阶段及下游失效。
- Armbian 内核/DTS/板级补丁应进入 Armbian 标准 patch/userpatches 集成路径，并由同一次 Armbian 构建消费。RKNPU 外部模块的源码兼容补丁按固定 series 应用在该次构建的模块构建阶段；不得用另一条独立内核构建结果冒充 NC 的正式产物。
- 在同一次 Armbian 构建结束时，导出精确的 kernel release、源码 commit、最终 `.config`、`Module.symvers`、headers、工具链与构建 manifest。RKNPU Debian 包必须消费这些同次构建材料并通过 ABI/vermagic/modpost 校验。
- NPU 关闭时，NC 应与当前 NB 基础镜像路径及产物行为保持一致；NPU 开启时，追加独立 NPU 功能包。分离/整合交付只改变 artifact 组织，不触发第二次系统或内核构建。
- TF 卡独立测试与 eMMC 最终交付使用同一套 NC 构建产物和验收流程；存储介质是部署目标/测试维度，不应分叉出两套打包体系。不得默认执行整机迁移或写入 eMMC。

**当前实现状态（2026-12-19）：** NC Workflow 和独立 NC scripts/tests 已存在；静态与 RootFS regression 已通过。NC 完整 Armbian 构建、6.1.195 TF 镜像和最终发布仍未完成。现有独立驱动编译 workflow 和历史 TF 镜像封装流程只作为辅助/历史证据，不是 NC-L1 至 NC-L4 的正式生产实现。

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

