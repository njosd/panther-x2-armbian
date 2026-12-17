# Panther X2 NC implementation update — 2026-12-17

本文是 PANTHER-X2-NC-OUTPUT-MODEL.md 的实现状态补充。若原规格第 7、8 节中的“待实现 / 尚未实现”描述与本文冲突，以本文和 PANTHER-X2-NPU-PACKAGE-IMPLEMENTATION-STATUS.md 的当前状态为准。

## 当前结论

- NC 仍是最终唯一正式用户入口的目标；正式 NC workflow 尚未完成。
- 现有 NB workflow 已具备 NPU opt-in 输入、staging 准备步骤和 fail-closed guard。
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
