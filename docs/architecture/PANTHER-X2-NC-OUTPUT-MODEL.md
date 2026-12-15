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
