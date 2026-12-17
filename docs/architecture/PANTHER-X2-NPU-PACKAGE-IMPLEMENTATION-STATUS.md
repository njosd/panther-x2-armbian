# Panther X2 NPU package integration — implementation status

更新日期：2026-12-17

本文记录 NC/NB NPU 附加包集成的代码落地状态。它补充并更新
`PANTHER-X2-NC-OUTPUT-MODEL.md` 中早期“extension / NPU package 尚未实现”的阶段性记录。
所有结论均区分代码实现、静态核对和实际构建验证。

## 当前边界

- NPU 仍是显式 opt-in；默认关闭。
- NPU 驱动仓库继续独立维护：`njosd/rknpu-module`。
- Panther 主仓库只负责将固定版本的 RKNPU 模块和 DT overlay 集成进同一次 Armbian kernel artifact。
- 不在基础镜像中自动安装 NPU 包；不自动加载模块；不自动应用 DT overlay；不修改启动配置。
- NPU 开启路径仍由 NB workflow guard 拦截，直到 NC 构建和交付闭环通过验证。
- 本轮未触发 Actions，未构建内核，未操作 Panther X2 实机。

## 已提交实现

| 文件 | 用途 |
|---|---|
| `scripts/panther-x2-nb/armbian/panther-x2-npu.sh` | Armbian extension；添加 NPU artifact 版本摘要、附加包登记和 headers 阶段构建 hook |
| `scripts/panther-x2-nb/armbian/build-npu-package.sh` | 获取固定 RKNPU commit；清理旧模块/DTBO 输出；用同次 kernel tree 编译模块和 DTBO；检查内核包 release 与 vermagic；生成带 ABI provenance 的 deb |
| `scripts/panther-x2-nb/npu-package/control` | NPU Debian 包控制模板 |
| `scripts/panther-x2-nb/prepare-npu-extension.sh` | 将 NPU extension、构建脚本和 control 文件注入 Armbian `userpatches`；关闭时只写入 `no` 且不复制 NPU 文件 |
| `config/armbian/panther-x2.conf` | 根据 `PANTHER_INCLUDE_NPU_SUPPORT=yes` 条件启用 extension |
| `.github/workflows/build-panther-x2-nb.yml` | 增加 staging regression test 和准备步骤；保留 NPU build fail-closed guard |
| `tests/panther-x2-nb/test-npu-extension-preparation.sh` | 静态检查 shell 语法，验证开启/关闭 staging 路径和 opt-in artifact package ID 注册 |

## Armbian 固定版本接口核对

固定 Armbian commit：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`。

- `artifact_kernel_version_parts` 在 artifact cache 查询前执行；NPU 独立版本字段 `N` 在此加入。
- `artifact_kernel_extra_packages` 在同一准备阶段执行。固定版本框架只要求 extension 增加 `artifact_map_packages[id]=package-name`，随后由 Armbian 自动生成 `artifact_map_debs` 和 reversioned map；无需 extension 手工写第二张映射表。
- 固定版本 `create_kernel_deb` 接受 package name、输出目录、callback 和 artifact deb ID；`dpkg_deb_build` 按 artifact deb ID 从两张映射表取最终包名和输出路径。
- `pre_package_kernel_headers` 在 headers 包回调中执行。当前 NPU 构建从该 hook 内嵌套调用 `create_kernel_deb`；固定版本 callback 所需的 package directory、DEBIAN 目录、kernel release 等变量由 Bash 动态作用域提供。构建脚本保存并恢复调用前工作目录。
- Armbian 的 `KERNEL_COMPILER` 在 arm64 source config 中预先设定为 `aarch64-linux-gnu-` 默认值；它不是等到内核编译时才产生。NPU 版本摘要因此可在缓存查询前读取编译器身份。
- 以上为固定版本源码静态核对，尚未通过一次真实 NC/NB 构建验证。

## 构建输入身份与 ABI 边界

- RKNPU 源码固定 commit：`3419553ca18188461dee9f4253729324d978d6e8`。
- Overlay DTS：`dts/rk3566-rknpu-overlay.dts`。
- Overlay Git blob：`6df72cfbe6216dfa850925aa8f1e82c734e720df`。
- 独立版本字段：`N`，在 Armbian `artifact_kernel_version_parts` hook 中、缓存查找前生成。
- 摘要输入包括固定 Armbian framework commit、RKNPU commit、overlay blob、extension 文件、构建脚本、Debian control、目标架构、编译器身份和 make/cpp/dtc 版本；文件摘要不依赖 runner 工作目录路径。
- `artifact_kernel_extra_packages` 注册唯一附加包 ID：`panther-x2-npu`。
- `pre_package_kernel_headers` 要求 `KERNEL_HAS_WORKING_HEADERS=yes`，并检查本次 `kernel_work_dir/.config` 和 `Module.symvers`。
- GCC 模式显式传入 Armbian `KERNEL_COMPILER`；Clang 模式传入 `CC=clang LLVM=1 CROSS_COMPILE=`。
- 模块和 DTBO 使用同一内核源码树；每次构建前清理 RKNPU 仓库内旧模块和 DTBO 输出。
- 构建脚本同时检查内核树 `kernelrelease` 与 Armbian `kernel_version_family` 完全一致，再检查模块 vermagic 的 release 部分；避免模块 release 与包内安装目录不一致。
- NPU 包通过 Armbian `create_kernel_deb` 生成，不另建 Debian 打包体系。
- 包内 `NPU-BUILD-PROVENANCE.txt` 记录 Armbian framework commit、kernel source commit/release、架构、编译器、host build tools、最终 `.config` SHA-256、`Module.symvers` SHA-256、RKNPU commit、overlay blob 和模块 vermagic。

## BL31 PVTPLL 配置与 DTS OPP 的边界

- `0xb3`、`0xdb`、`0xfb`、`0x00` 是 BL31/SCMI `set_rate` 路径使用的 NPU PVTPLL 配置值，写入 `GRF_NPUPVTPLL_CON0`（`0xfdc60740`）；它们不是 DTS 的 `opp-microvolt` 或 `opp-level` 值。
- 当前静态整理的频率映射为：900/800 MHz 使用 `0xb3`，700 MHz 使用 `0xdb`，600 MHz 使用 `0xfb`，400/297/200 MHz 使用 `0x00`。这些值涉及高 16 位写使能及 PVTPLL ring-length/oscillator 配置；TRM 对 ring-length 的文字说明存在不一致，不能把寄存器位解释直接当作实机稳定性证明。
- 当前固定 overlay DTS 自身提供 200、297、400、600、700、800、900 MHz OPP；1000 MHz 项保持 disabled。DTS OPP 的电压候选值与 BL31 PVTPLL 配置是两层不同机制。
- 本次 NPU deb 只包含 RKNPU kernel module 和 DT overlay，不修改或打包 BL31/SCMI 固件。因此不能把上述 PVTPLL 映射描述为已随本次 NPU deb 交付。
- Panther X2 实机上的 PVTPLL 稳定性、电压裕量及完整动态调频行为仍未验证。

## 基础镜像隔离

固定 Armbian commit 的 `lib/functions/rootfs/distro-agnostic.sh` 已静态核实：
内核 artifact map 中的附加包不会仅因登记就自动安装进 rootfs。基础镜像阶段明确安装
`linux-image`、`linux-dtb`，并按配置选择 `linux-headers`；不会遍历并安装全部
kernel artifact packages。因此当前 NPU deb 可随 kernel artifact 输出，但不会因登记
而自动进入基础镜像。

DTBO 放入独立包的 `/usr/lib/panther-x2-npu/rk3566-rknpu.dtbo`，模块放入对应
kernel release 的 `/lib/modules/<release>/updates/rknpu.ko`。包脚本只执行 depmod；
没有安装 overlay 到 /boot、没有启用 overlay、没有 modprobe 或自动加载配置。

## 尚未完成 / 禁止宣称已验证

1. 新增 staging regression test 已接入 workflow，但尚未由 Actions 实际执行。
2. 尚未完成 NC/NB NPU 开启路径的真实 Armbian CI 构建。
3. 尚未验证附加 deb 在 Armbian artifact cache hit / miss 两条路径均正确生成、缓存和输出。
4. 尚未验证 Debian 包的最终内容、依赖关系、安装/卸载和 depmod 行为。
5. 尚未对 RK3566 实机进行模块加载、NPU probe、IOMMU、PM runtime、OPP、时钟、电源域、PVTPLL 或推理验证。
6. `separate` / `bundle` 交付选择仍未实现；当前 workflow 中 NPU 开启仍 fail-closed。
7. RKNN Runtime 和 BL31/SCMI 固件不包含在本次包内。

## 下一步

1. 继续静态检查包内 maintainer scripts、Debian control 依赖及 NPU 模块 Makefile 的实际输入输出。
2. 完成 staging test 和 workflow YAML 的静态验证；不触发完整内核构建。
3. 另行安排一次 NC 构建验证同次内核树模块构建、DTBO 生成、release/vermagic 和 deb 输出。
4. CI 通过后，再实现 separate / bundle 交付；最后才考虑解除 guard。
