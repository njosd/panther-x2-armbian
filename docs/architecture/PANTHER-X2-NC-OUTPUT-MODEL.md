# Panther X2 NC：NB 扩展构建与交付模型

更新日期：2026-12-14  
状态：**交付模型已确认；NB workflow 输入已接入并设置安全门；精确 ABI 导出、NPU 包构建与交付仍待实现。**

本文定义 NC 的用户输入、构建边界和交付结果。它是 NB 的扩展规格，不代表当前仓库已经具备完整 NC 构建能力。

## 1. 总体原则

- **NB 是唯一基础系统构建主线。** NC 必须复用 `.github/workflows/build-panther-x2-nb.yml`、`scripts/panther-x2-nb/`、固定 Armbian Build Framework 和 Armbian 原生 `./compile.sh build` 生命周期。
- 不另建第二套完整系统/内核构建体系，不复制 NB 的 kernel resolver、板级配置、rootfs、镜像打包、manifest、校验和缓存逻辑。
- NPU 功能包与基础镜像分离。安装 NPU 功能不要求通过 `armbian-install` 把 TF 系统整体迁移到 eMMC，也不替换现有系统、内核或 U-Boot。
- 关闭 NPU 选项时，构建输入、基础镜像和现有 NB 产物行为应与 NB 保持一致。
- 开启 NPU 选项时，NC 在 NB 基础构建之外增加与该次 NB 精确内核构建身份匹配的 NPU 功能包。

## 2. 输入界面

在现有 NB 手动触发输入中增加：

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

1. **NC 输入与分支逻辑：** 在 NB workflow 上增加上述两个输入；默认关闭时证明 NB 原有行为与产物不变。
2. **NB 构建材料导出：** 从同一次 NB 构建中保留并导出精确的 kernel config、Module.symvers、release、源码 commit 和 manifest，供 NPU 包流程消费；不得用另一份“版本号相同”的 headers 代替。
3. **NPU 包构建：** 复用已审计的 RKNPU 源码与兼容补丁，生成可安装 Debian 包及检查/回退资料。未完成源码兼容和包脚本审计前，不把输入选项暴露为可用的成功交付功能。
4. **分离交付：** NPU 开启时先发布基础镜像和 NPU 包两个独立 artifact。
5. **整合交付：** 仅在两个独立 artifact 都成功并校验后，再将其封装为一个下载压缩包；整合步骤不得重新构建基础镜像或驱动。
6. **SU08G 实机验证：** 先在独立 TF 上验证完整软件链与卸载回退。
7. **eMMC 部署：** 只有 SU08G 验证通过且获得明确授权后，才在 192.168.9.6 的 eMMC 系统安装；不重装基础系统。

## 7. 当前状态

- **已确认：** NB 是唯一基础镜像构建主线；NC 只增加可选 NPU 附加构建。
- **已确认：** 三种交付形式为“基础镜像”“基础镜像 + NPU 包（分离）”“一个整合压缩包（内部仍含两个独立产物）”。
- **已确认：** NPU 选项默认关闭；关闭时 NB 行为不变。
- **已确认：** 不采用 `armbian-install` 将 TF 系统整体迁移到 eMMC。
- **已实现（第一步）：** NB workflow 已增加 `include_npu_support`（默认 `false`）与 `npu_delivery_mode`（`separate` / `bundle`）两个手动触发输入；NPU 选项开启时目前会 fail-closed 停止，避免误用独立审计 workflow 的固定版本模块。
- **待实现：** 从同一次 Armbian-native NB 构建中导出最终 `.config`、`Module.symvers`、kernel release / ABI provenance，并让 RKNPU 包流程消费这些材料；随后实现 NPU Debian 包、分离/整合 artifact 发布。
- **待验证：** RGA 最终模块包内容及实机能力；RKNPU 包的实机驱动初始化和 RKNN 推理能力。
- **禁止推断：** 有 NPU 包构建产物不代表 NPU 已在设备可用；驱动加载成功也不代表 RKNN 或 Immich 已实际使用 NPU。

## 7. 正式入口与 Armbian 原生构建集成边界（补充决议）

**NC 是唯一正式用户入口；NB 是 NC 内部复用的基础构建能力，不要求用户先独立运行 NB，再运行 NC。**

- NC 应在一个正式 workflow 入口中收集系统构建参数、`include_npu_support` 和 `npu_delivery_mode`。
- NC 内部只运行一次固定版本的 Armbian Build Framework 原生 `./compile.sh build` 生命周期；不另起一套自定义内核/系统镜像构建流程。
- 现有 NB workflow 的成熟脚本、板级配置、source resolver、缓存、rootfs、镜像制作和 manifest 能力，应作为 NC 内部基础构建实现复用/整合；不能形成“先 NB、后 NC”的双重正式操作流程。
- Armbian 内核/DTS/板级补丁应进入 Armbian 标准 patch/userpatches 集成路径，并由同一次 Armbian 构建消费。RKNPU 外部模块的源码兼容补丁按固定 series 应用在该次构建的模块构建阶段；不得用另一条独立内核构建结果冒充 NC 的正式产物。
- 在同一次 Armbian 构建结束时，导出精确的 kernel release、源码 commit、最终 `.config`、`Module.symvers`、headers、工具链与构建 manifest。RKNPU Debian 包必须消费这些同次构建材料并通过 ABI/vermagic/modpost 校验。
- NPU 关闭时，NC 应与当前 NB 基础镜像路径及产物行为保持一致；NPU 开启时，追加独立 NPU 功能包。分离/整合交付只改变 artifact 组织，不触发第二次系统或内核构建。
- TF 卡独立测试与 eMMC 最终交付使用同一套 NC 构建产物和验收流程；存储介质是部署目标/测试维度，不应分叉出两套打包体系。不得默认执行整机迁移或写入 eMMC。

**当前实现状态：** NC 目标规格已确认，但正式 NC workflow 尚未完成。现有 `build-panther-x2-nb.yml` 是 Armbian-native 基础构建实现；现有 `test-rknpu-nb-6.1.194.yml` 是驱动源码/模块编译审计工作流；`package-panther-x2-npu-tf-image.yml` 是历史 TF 测试镜像封装流程。后二者可保留作阶段性验证证据，但都不是 NC 最终生产打包入口。

## 8. Armbian extension 与 NPU 附加包集成设计（2026-12-17）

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
