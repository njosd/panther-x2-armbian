# Panther X2 NPU package integration — implementation status

## RKNPU PR #3 merge and source-pin update — 2026-12-18

- RKNPU driver PR #3 is merged into `njosd/rknpu-module` at `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`.
- Panther integration source pin has now been updated to this merge commit in:
  - `scripts/panther-x2-nb/armbian/panther-x2-npu.sh`
  - `scripts/panther-x2-nb/prepare-npu-extension.sh`
  - `tests/panther-x2-nb/test-npu-extension-preparation.sh`
- The three DTS overlay blob identities are unchanged by the merge:
  - Base Resource: `5c5183de4ae88cb1e85d28485c31ad977d4fe9e2`
  - IOMMU: `19d553813b6c10b4020373ef26d5d19b180f4dcf`
  - OPP/Devfreq: `94d53ff6e229d92257d06f64233d1b58a4567b5f`
- NB #74 / run `50247836697` is a successful 6.1.195 base image build, but its recorded inputs show `INCLUDE_NPU_SUPPORT=false`; it is not an NPU-enabled image and must not be presented as one.
- The existing dedicated TF image workflow is still hard-coded to NB #44 / 6.1.194 and RKNPU 0.9.8-era artifacts. It is not suitable for the requested 6.1.195 + PR #3 image.
- The production NPU guard in the NB build workflow remains closed. No 6.1.195 module/DTBO build using PR #3, no NPU-enabled TF image assembly, and no hardware runtime test has yet been completed.
- The PR #3 source pin update is a source-integration correction only; it does not claim the full Armbian extension hook or the resulting image has passed end-to-end validation.

## Latest implementation checkpoint — 2026-12-17

This section is authoritative. The earlier sections below are a historical snapshot; any single-overlay or pre-staging-test statements that conflict with this checkpoint are superseded.

### Current safety boundary

- NPU remains explicit opt-in; default is off.
- The production NPU build guard in `.github/workflows/build-panther-x2-nb.yml` remains enabled and fail-closed.
- No NPU-enabled Armbian/NC package build has been performed; no device was accessed, no module was loaded, and no overlay or boot configuration was applied.
- The three overlay layers are built and included in the NPU package input set by default. Package installation only places DTBO data files; it does not apply them or modify boot configuration.

### Frozen RKNPU source inputs

- Repository: `njosd/rknpu-module`.
- Pinned source commit: `8be8d4ad3885b0480a5aae4619392fff89230698`.
- Default overlay order: **Base Resource -> IOMMU -> OPP/Devfreq**.
- Base Resource: `dts/rk3566-rknpu-overlay.dts`, blob `5c5183de4ae88cb1e85d28485c31ad977d4fe9e2`.
- IOMMU: `dts/rk3566-rknpu-iommu-overlay.dts`, blob `19d553813b6c10b4020373ef26d5d19b180f4dcf`.
- OPP/Devfreq: `dts/rk3566-rknpu-opp-overlay.dts`, blob `94d53ff6e229d92257d06f64233d1b58a4567b5f`.
- The driver repository Makefile `dtbo` target builds all three outputs. Its `install-dtbo` target uses 00/Base, 10/IOMMU, 20/OPP ordering.

### Panther NB #44 evidence

- Driver + three-layer DTBO validation: [Run #50075500590](https://github.com/njosd/panther-x2-armbian/actions/runs/50075500590), job `154381964080`.
- Exact driver source checked out: `8be8d4ad3885b0480a5aae4619392fff89230698`.
- Kernel source: `617de09a01778f2dd32faab2a3dc2630bded7eeb`; reused NB #44 headers artifact from run `49060568694`, artifact `16656840085`. No kernel Image rebuild.
- Module version `0.9.8`, vermagic `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`, ELF64 AArch64.
- Module SHA256: `5789af2376b969564259b423c72510fa3206f98052df31860ea14a94d735aaf0`.
- All three DTBOs compiled via the repository Makefile and were applied in order to the actual NB #44 Panther X2 base DTB. Structural checks passed for exported symbols, NPU/IOMMU phandle equality, enabled node status, seven enabled OPPs, disabled 1 GHz OPP, 600 MHz assigned clock, `regulator-always-on`, and `pm_qos`.
- Evidence artifact: `17126901977`, ZIP SHA256 `364e69897b3a45974929ec4c49a297a76f9d4656c09413ec3496268aba8e3a57`.

| DT artifact | SHA256 |
|---|---|
| Base Resource DTBO | `35468833d8f78a77763c04e376155c815f720faac5fc7d59f24e41a0c8285a68` |
| IOMMU DTBO | `40b2b600c2020e9d432709bb122ccfed882d7095c8a07095eb368cced1f1c880` |
| OPP/Devfreq DTBO | `0e4a1304951b008050c9c2f880cfb5f7bf070c89a36ce16f6fc5aa31c3ddd3f1` |
| Combined validation DTB | `6e20d58186ced386d2aedc4b90d11f251e13f605c9806ed3e3c6ca7b111fd075` |

### Main-repository NC integration implementation (currently staged in NB-era paths)

- `panther-x2-npu.sh` pins the source commit and all three DTS paths/blob IDs; the artifact digest includes the overlay order and host tool identities (`dtc`, `fdtoverlay`, `fdtget`).
- `build-npu-package.sh` builds the three DTBOs using the pinned repository Makefile, validates ordered composition against the exact selected base DTB with `fdtoverlay` and `fdtget`, and checks the IOMMU phandle, all OPP frequencies/voltages, disabled 1 GHz point, 600 MHz initial rate, supply policy, and QoS property.
- The NPU deb contains `rknpu.ko`, three ordered DTBOs under `/usr/lib/panther-x2-npu/overlays/`, the complete merged alternative DTB at `/usr/lib/panther-x2-npu/dtb/rk3566-panther-x2-npu.dtb`, `OVERLAY-ORDER.txt`, and provenance/overlay notes. The merged DTB already contains all three layers and is used as one FDT; do not apply the individual DTBOs on top of it. Package installation does not apply overlays or replace the active DTB.
- `control`, `prepare-npu-extension.sh`, and the staging regression test were updated to the three-layer input set.
- Lightweight regression: [Run #50077252664](https://github.com/njosd/panther-x2-armbian/actions/runs/50077252664) passed against main commit `ddd1cbf8e11bbb8ea24aebcf3c1f7a85294f0d11`; it ran Bash syntax checks and NPU extension staging on/off tests.
- Debian package callback harness: [Run #50080974442](https://github.com/njosd/panther-x2-armbian/actions/runs/50080974442) passed. It reused the exact NB #44 headers/base DTB and a previously built `rknpu.ko`, built the three DTBOs and full merged DTB, invoked the real package callback, and built/inspected a test `.deb`. Package metadata: `panther-x2-npu-legacy-rockchip64`, version `26.11.0-trunk`, architecture `arm64`, dependency `linux-image-legacy-rockchip64 (= 26.11.0-trunk)`. Test package SHA256: `0d7473341f27fe19638899dd60e8b8c4b6326ed396dd200f170ec3f720efe631`. The package test verified the merged DTB payload hash, three DTBO hashes/order, provenance, no-double-apply guidance, module metadata/hash, and depmod-only maintainer scripts.

### Still pending

1. Exercise the complete `panther_x2_npu_build_and_package` extension hook end-to-end inside the pinned Armbian build environment; the current callback harness deliberately bypasses the full hook and the production NPU guard remains closed.
2. Verify real dpkg install/remove and depmod behavior in a disposable test root. Callback-level `.deb` metadata, payload, dependency, provenance, and maintainer-script checks have passed.
3. Implement and validate NC separate/bundle delivery and cache hit/miss behavior.
4. Add the separate RKNN Runtime package. Runtime 2.5.0 is only a candidate; binary source, compatibility, and redistribution permission remain unresolved. Do not commit the SDK binary or publish it in public CI artifacts.
5. Validate on the Panther X2 TF only after the complete code and package set is frozen. Module load, NPU probe, IOMMU runtime, Devfreq transitions, RKNN inference, and Immich backend remain unverified.

### CI side effect record

A main-branch script push unintentionally triggered ordinary NB workflow run `50076135229` with `include_npu_support=false`; it is not an NPU package acceptance run. A second queued run `50076174215` is expected to stop at the staging test. Do not treat either as NPU validation. Subsequent main-branch development commits use `[skip ci]`; the dedicated lightweight regression workflow is used for script tests.

---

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
