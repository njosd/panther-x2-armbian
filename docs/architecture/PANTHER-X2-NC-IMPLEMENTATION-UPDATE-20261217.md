# Panther X2 NC implementation update — 2026-12-17

> **状态口径更新（2026-12-18）：** 本文保留当日代码与 CI 的历史实现证据；其旧 NB/NC 入口描述及“NC 唯一正式入口、NB 内部复用阶段”口径已由 [权威执行控制计划](../00-project/EXECUTION-CONTROL-PLAN.md) 取代。当前 NB 独立负责 Linux 6.1.y 基础软件包原生构建验证；NC 在其已验证能力之上集成 NPU，并以 L1–L4 分段复用方式构建交付。本文中的局部测试结果不能替代 NC 正式阶段验收。

## 最新实现状态补充 — 2026-12-17

本节为当前权威状态；下方原始记录是较早阶段快照，凡与本节关于单层/可选 Overlay、未执行测试等描述冲突之处，均以本节为准。

### 当前三层 Overlay 输入集

RKNPU 源码固定到 `njosd/rknpu-module` commit `8be8d4ad3885b0480a5aae4619392fff89230698`，三个输入层和 blob 身份如下：

| 层 | DTS | Git blob |
|---|---|---|
| Base Resource | `dts/rk3566-rknpu-overlay.dts` | `5c5183de4ae88cb1e85d28485c31ad977d4fe9e2` |
| IOMMU | `dts/rk3566-rknpu-iommu-overlay.dts` | `19d553813b6c10b4020373ef26d5d19b180f4dcf` |
| OPP/Devfreq | `dts/rk3566-rknpu-opp-overlay.dts` | `94d53ff6e229d92257d06f64233d1b58a4567b5f` |

默认顺序固定为 **Base Resource -> IOMMU -> OPP/Devfreq**。分层是源码和构建组织方式，不表示 IOMMU 或 OPP 被禁用或可从默认组合中省略。

### 当前代码行为

- `panther-x2-npu.sh` 固定 RKNPU source commit、三个 DTS 路径/blob、overlay 顺序；NPU artifact digest 同时纳入三层身份及 `dtc`、`fdtoverlay`、`fdtget` 等 host-tool identity。
- RKNPU 仓库 Makefile 的 `dtbo` target 已改为生成三个独立 DTBO；`install-dtbo` 使用 00/Base、10/IOMMU、20/OPP 顺序。
- `build-npu-package.sh` 使用固定源码的 Makefile 构建三层；用本次 Armbian 选定的 base DTB 执行有序 `fdtoverlay`，再用 `fdtget` 验证 NPU/IOMMU phandle、节点状态、七档频率和电压、禁用的 1 GHz 档、600 MHz 初始时钟、`vdd_npu` 常开及 `pm_qos`。
- 设计中的 NPU deb 包含 `rknpu.ko`、三个有序 DTBO、`OVERLAY-ORDER.txt` 和完整 provenance/说明文件。包安装只放置数据文件，不应用 Overlay、不改写 boot 配置。
- `prepare-npu-extension.sh`、Debian control 和 staging regression test 已同步到三层输入集。

### 已完成的构建证据

- NB #44 实际 headers / Panther X2 base DTB 验证：[Run #50075500590](https://github.com/njosd/panther-x2-armbian/actions/runs/50075500590)。该运行用 RKNPU Makefile 构建三层 DTBO，并完成驱动编译、链接、modpost、modinfo、ELF 检查和三层 Overlay 有序叠加；没有重建 kernel Image。
- 该运行使用的 RKNPU source commit：`8be8d4ad3885b0480a5aae4619392fff89230698`；模块版本 0.9.8，vermagic `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`，模块 SHA256 `5789af2376b969564259b423c72510fa3206f98052df31860ea14a94d735aaf0`。
- 轻量 staging / shell regression：[Run #50077252664](https://github.com/njosd/panther-x2-armbian/actions/runs/50077252664)，对 main commit `ddd1cbf8e11bbb8ea24aebcf3c1f7a85294f0d11` 执行，结果通过。
- 上述验证是驱动模块构建和 DTBO 静态组合验证，不是 NPU-enabled Armbian/NC 完整包构建，也不是 Panther X2 实机验证。

### 仍然 fail-closed 的事项

- `include_npu_support=true` 仍由主 NB workflow guard 拦截；未解除 guard。
- 尚未实际生成最终 NPU deb，尚未验证 package install/remove、cache hit/miss、separate/bundle 或 NC 正式入口。
- RKNN Runtime 2.5.0 是独立用户空间包的候选；与驱动兼容性仍需目标环境确认，SDK 二进制来源及再分发许可未解决。Runtime 不应塞入 driver deb，也不得提交到公共仓库或公共 CI Artifact。
- Immich 默认 ML service 不会因安装 `librknnrt.so` 自动使用 NPU；Immich 后端适配属于单独阶段。
- OPP 电压仍为候选值；PVTPLL SCMI bytes 仍属于 BL31/SCMI 路径，不是 DTS 属性，不由本包修改。
- 未加载模块、未 probe、未执行 IOMMU DMA attach、未验证 Devfreq/PVTPLL/推理；没有对 Panther X2 实机进行任何安装或配置变更。

### CI 触发记录

一次主分支脚本提交误触发了普通 NB workflow run `50076135229`（`include_npu_support=false`），它不是 NPU 包验收；另有排队运行 `50076174215`。后续开发提交使用 `[skip ci]`，并通过独立轻量测试 workflow 验证，避免因 NPU 包脚本修改反复触发普通 NB 镜像构建。

---

本文是 2026-12-17 的实现状态快照；如与 2026-12-18 权威执行控制计划或更新后的 NC 输出模型冲突，以后两者为准。

## 2026-12-17 实现快照结论（历史记录；不定义当前入口）

- 当时的设计曾将 NC 描述为唯一正式入口；该入口/职责表述已由 2026-12-18 执行控制计划取代。当前 NB 是独立基础软件包验证目标，NC 在其已验证能力上集成 NPU。
- 现有 NB workflow 中的 NPU opt-in 输入、staging 准备步骤和 fail-closed guard 属于过渡实现；不能视为 NC 正式入口或 NC 完整构建。
- 单文件 Armbian extension 已提交，使用 userpatches/extensions/panther-x2-npu.sh 浮动文件模式；不是原规格第 8.1 节曾建议的目录式 extension。
- extension 已实现三个 hook：artifact_kernel_version_parts、artifact_kernel_extra_packages、pre_package_kernel_headers。
- NPU artifact 独立版本字段 N 在缓存查找前加入；输入摘要包含固定 Armbian commit、RKNPU commit、overlay blob、extension、构建脚本、Debian control、架构、编译器身份和 make/cpp/dtc 版本。
- Armbian 固定版本只要求 artifact_map_packages[id]=package-name；框架随后自动生成 artifact_map_debs 与 reversioned map。无需手工写第二张 deb 映射表。
- NPU 模块和 DTBO 由同一次 Armbian kernel tree 构建，生成独立 NPU deb；包内带 .config、Module.symvers、源码和工具链 provenance。
- 构建脚本会用 fdtoverlay 将 DTBO 临时叠加到本次构建选定的 Panther X2 base DTB，检查 overlay fixups/符号引用；只生成临时验证 DTB，不修改基础 DTB，也不写入启动配置。
- NPU deb 不自动安装进基础 rootfs，不自动加载模块，也不自动应用 DT overlay。
- NPU 开启仍被 workflow guard 拦截。未完成 CI 包构建、缓存 hit/miss、分离/整合交付验证前，不移除 guard。

## 本轮静态复核新增结论

- 固定 Armbian create_kernel_deb 的 package directory、DEBIAN directory、package name 和 kernel release 通过 Bash 函数动态作用域供 callback 使用；当前嵌套创建 NPU deb 的调用结构与接口相符，工作目录在内层调用后显式恢复。
- 每次 NPU 构建前先执行 RKNPU Makefile 的 clean，避免复用 source cache 中残留的模块或 DTBO。
- 除模块 vermagic 外，还要求 kernel tree 的 kernelrelease 与 Armbian 的 kernel_version_family 完全一致，避免模块安装目录和实际 vermagic 不一致。
- RKNPU repo、commit、overlay 路径和 blob 身份统一由 extension 常量提供，构建脚本不再维护重复的硬编码副本。
- RKNPU Makefile 的 all/clean/dtbo 目标及 Kbuild 的 rknpu.ko 输出路径已静态核对；尚未在 Armbian runner 上实际编译。
- 本轮在临时目录对 Bash 语法、NPU staging 开启/关闭路径、包输入复制及 artifact package ID 注册进行了本地复现检查，结果通过。该检查不是 GitHub Actions，也不代表 Armbian 模块/DTBO 构建成功。

## NPU OPP 与 BL31 PVTPLL 的状态边界

- 当前候选 overlay 的 OPP 频率节点为 200、297、400、600、700、800、900 MHz；297 MHz 是 DTS 中的标称节点，口头简称 300 MHz 时不要误写成 300000000 Hz。
- overlay 中的 opp-microvolt 值采用 Rockchip 官方 RK356x BSP 的参考范围作保守候选：200/297/400/600 MHz 为 850 mV，700 MHz 为 875 mV，800 MHz 为 925 mV，900 MHz 为 975 mV；1000 MHz 保持 disabled。
- 这些电压不是 Panther X2 专属实测或硅分档数据。Panther X2 当前仅有 vdd_npu 初始 900 mV、声明范围 500 mV–1.35 V 的静态证据；没有确认 Panther X2 的 NPU silicon binning/eFuse 电压表。因此这些 OPP 电压只能称为保守候选，不得描述为 Panther X2 已验证的正式工作点。
- 用户接受保留网上 RK3566 参考值作为候选，但不能据此宣称已验证或在设备上默认启用。overlay 作为独立可选文件交付，不自动应用；实际应用前仍需独立审核和实机验证。
- BL31/SCMI set_rate 使用的 PVTPLL 配置值（900/800 MHz: 0xb3；700 MHz: 0xdb；600 MHz: 0xfb；400/297/200 MHz: 0x00）属于另一层固件寄存器配置，不是 DTS OPP 属性，也没有随本次 NPU deb 交付。
- 当前驱动路径使用标准 OPP v2，不使用 BSP 的 PVTM/L0–L3/NVMEM 分档 helper；芯片校准和动态调频行为仍未验证。

## 未验证事项

1. staging regression test 尚未由 GitHub Actions 实际执行。
2. 尚无 NPU-enabled Armbian kernel artifact 的实际构建结果；因此 fdtoverlay 对选定 base DTB 的兼容性检查也尚未执行。
3. 尚未验证 NPU deb 的生成、包内容、依赖、安装/卸载和 cache hit/miss。
4. separate / bundle 交付尚未实现。
5. RKNN Runtime 不包含在当前 NPU deb；BL31/SCMI PVTPLL 配置也不在本次包内。
6. 尚未进行 Panther X2 实机模块加载、overlay 应用、OPP/PVTPLL 或推理验证。

## 操作边界

本轮仅修改 GitHub 仓库代码与文档。未触发 Actions，未构建内核，未操作 Panther X2 实机，未更改设备配置。
