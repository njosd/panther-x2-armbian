# Panther X2 项目 C：Armbian 常驻系统与家庭照片中心平台

**状态：ACTIVE（2026-12-11 起；2026-12-13 更新）**

项目 C 是 Panther X2 后续唯一活跃项目。项目 A（最小系统/网络验证）与项目 B（历史 GMAC TX 专项调查）均已关闭并归档；其历史文档、构建产物和证据保留，不再作为执行路线。

## 当前基线

当前实机基线已更新为 NB #44 / Linux 6.1.194，系统已写入 eMMC 并成功启动。NB 是独立的 Armbian-native workflow；既有 NA / 6.1.193 记录保留为历史验证资料，不与 NB 构建流程混用。

- 仓库：`njosd/panther-x2-armbian`
- 当前主线：`main`
- 当前 workflow：`.github/workflows/build-panther-x2-nb.yml`
- 当前构建入口：`scripts/panther-x2-nb/`
- 最近成功 NB Actions run：`49060568694`
- NB 主 Etcher Artifact：`16656182204`
- Kernel：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- 实际 kernel release：`6.1.194-legacy-rockchip64`
- Armbian Build Framework：`armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- 历史 NA workflow：`.github/workflows/build-panther-x2-na.yml`（独立历史构建线，不与 NB 混用）
- 历史 NA 构建入口：`scripts/panther-x2-na/`

NB #44 使用 Armbian 原生构建生命周期、Ubuntu Noble 24.04 用户空间及版本默认 ARM64 内核配置；具体输入、产物和验收边界见 NB #42 实机报告。

## 最新实机基线：NB #44 / Linux 6.1.194（2026-12-13）

- [完整验收记录](../../docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md)
- [已验证] GitHub Actions NB #42 构建成功；内核源码为通用 `unifreq/linux-6.1.y`，精确 commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- [已验证] Armbian 26.11.0-trunk / Ubuntu Noble 24.04，Linux `6.1.194-legacy-rockchip64`；镜像已通过 Etcher 写入 eMMC 并从 eMMC 成功启动。
- [已验证] Panther X2 / RK3566 板型识别成功；eMMC ext4 根分区约 29.1G，约 4GB RAM 被识别。
- [已验证] 板载以太网接口为 `eth0`，链路 UP，DHCPv4 和 IPv4 默认路由成功。
- [已观察、未定性] 系统出现 `wlan0`，当前 DOWN；设备来源和驱动归属未核实。
- [待验证] CPU 详细信息、NPU/RKNN 软件链、GPU/VPU workload、实际以太网速率、完整 IPv6、USB/TF 枚举、存储性能、温度和长期稳定性。
- Docker、Immich 和 RKNN Runtime 均未在本次验证中安装或运行。

此前文档中“eMMC 保留 6.1.116 与旧 Docker 环境、尚未写入”的描述属于 6.1.193 TF 测试阶段的历史状态，不再代表当前 eMMC 状态。旧系统数据是否仍存在或可恢复，本次没有验证，不作推断。

## 6.1.193 NA 实机验证历史摘要

以下结果来自 2026-12-11 用户在 SU08G TF 启动 6.1.193 后提供的实机输出：

- [已验证] 成功启动 Linux 6.1.193、Armbian Noble CLI；根文件系统位于 TF。
- [已验证] 4 x Cortex-A55，最高 1.8GHz；RAM 约 3.83GiB。
- [已验证] 板载有线网卡实际接口名为 `end0`；驱动 `st_gmac`，RTL8211F 链路 1000Mb/s Full，DHCPv4 动态获取地址，默认路由指向家庭 LAN 网关（具体地址已脱敏）。
- [已验证] eMMC 与 TF 均被识别，eMMC 分区未挂载、未写入。
- [已验证] Panfrost/Mali-G52 驱动初始化，DRM render 节点存在；实际 GPU workload 未测。
- [已验证] Hantro VPU decoder/encoder 驱动注册，`/dev/video0` 与 `/dev/video1` 存在；实际编解码未测。
- [已验证] 当前镜像没有 NPU 设备节点、NPU 设备树节点、NPU 驱动或 RKNN Runtime；这仅表示当前镜像尚未提供 NPU 软件链，不代表 RK3566 硬件不支持 NPU。RKNN 驱动/runtime 作为后续专项工作。
- [已验证] Docker 未安装；内核启用了 namespaces、cgroups、cgroup v2、seccomp，OverlayFS/VETH/Bridge/NAT 模块文件及依赖索引存在。模块未加载验证，Docker Engine/Compose 尚未安装或运行。
- [待验证] eMMC/TF 持续读写性能、eMMC 健康寿命指标、VPU 实际编解码、GPU 实际 workload、持续负载温度与长期稳定性。

温度 25°C CPU / 26.1°C GPU 是当时空闲观测值，不代表持续负载温度。当前证据和边界见 `docs/reports/2026-12/PANTHER-X2-PROJECT-C-6.1.193-BASELINE-AND-HARDWARE-AUDIT-20261211.md`。

## RGA / RKNPU 实施原则（2026-12-13）

项目 C 的加速组件采用分层维护架构，详细权威计划见[《项目 C：实施架构与执行计划》](../../docs/architecture/PANTHER-X2-PROJECT-C-IMPLEMENTATION-ARCHITECTURE-AND-PLAN.md)。

- **NB：** 唯一基础系统镜像主线，继续使用 Armbian-native workflow；目标是稳定后安装到 eMMC 长期运行。
- **RGA：** 使用 NB 内核树原生 `CONFIG_VIDEO_ROCKCHIP_RGA=m` 模块，不引入额外厂商 RGA 源码或未经验证的 Overlay。当前已在 NB 准备脚本中加入配置和依赖断言，CI、模块包内容及实机功能仍待验收。
- **RKNPU：** 与基础镜像分离，后续独立生成可安装/卸载/升级/回退的 Debian 驱动包；不另建完整内核构建系统，优先消费与 NB 精确匹配的源码、配置、`Module.symvers` 和构建 provenance。
- **升级复用：** 驱动源码、补丁、构建脚本和打包规则可复用；编译好的模块包不能默认跨内核 ABI 复用。内核升级后需按新内核构建材料重新编译并验证。
- **用户态分层：** RKNPU driver、RKNN Runtime、模型工具分别管理；驱动可加载不等于 RKNN 可执行，更不等于 Immich 已获得 NPU 加速。
- **操作边界：** 不自动改 U-Boot、基础 DTB、时钟/电压/OPP/IOMMU，不在设备上安装/加载/卸载驱动，除非另行获得明确授权。

当前 RGA 配置改动仍在 NB CI 验证阶段，不能提前标记为成功；此前 w568w RKNPU 0.9.8 对 Linux 6.1.194 的编译因内核 API 不兼容失败，官方源码包兼容性尚待审计。

## 项目 C 当前任务顺序

1. **NB RGA 验收：** 完成当前 NB CI，确认 RGA 配置解析、模块构建、进入最终 Armbian 模块 Debian 包及镜像校验；随后再安排只读实机核查。\n2. **RKNPU 独立包准备：** 审计官方/移植版驱动兼容性，设计消费 NB 精确内核构建材料的独立 Debian 包生成流程；不把驱动并入基础镜像。\n3. **NB #42 只读硬件枚举：** 在当前 6.1.194 eMMC 系统上一次性核实 CPU、NPU 设备树/驱动/设备节点、MMC/USB、板载网卡驱动与协商速率，以及 `wlan0` 的 sysfs 归属；不重复已经通过的启动、DHCP、根分区和内存识别检查。
4. **NPU/RKNN 能力评估：** 区分设备树节点、驱动绑定、设备节点、RKNN Runtime 和实际模型执行；不把其中任一层的存在等同于 Immich 可加速。
5. **Docker / Immich 兼容性研究：** 先基于现有系统与官方要求进行静态评估，明确 4GB RAM 的资源限制、数据库和媒体存储需求；未经单独授权不安装或启动服务。
6. **存储、备份与恢复架构：** 评估 eMMC、TF、外部存储和 iMac 数据访问，形成独立备份、校验、恢复演练及回滚方案。
7. **局域网临时算力协作：** 评估首次批量导入和高负载任务由其他局域网机器协助的可行性，Panther X2 保持长期常驻服务角色。
8. **采购决策：** 在硬件、软件和存储评估完成前不急于购买新主机或存储设备。

## 强制约束

- 当前阶段是架构研究与能力验证，不是部署阶段。
- 不安装软件、不修改内核/DTS/驱动/网络配置、不启停服务、不写 TF/eMMC，除非用户针对该操作明确授权。
- SN64G 64GB TF 参考卡保持原样，不得写入。
- SU08G 是测试 TF；当前实机系统已位于 eMMC。
- 不删除项目 A/B 历史文件，不重复已完成测试；只补充有明确目的的验证。
- 所有结论标记为已验证、静态审计、待验证或推测。
- NB 使用单一 Armbian-native workflow；NA 是独立历史构建线，不复制或混用脚本、缓存和产物。每个镜像只运行一个构建流程。

## 相关既有资料

- NA 构建流程：`scripts/panther-x2-na/`
- NA workflow：`.github/workflows/build-panther-x2-na.yml`
- NA 打包修正：`docs/reports/2026-12/PANTHER-X2-NA-PACKAGING-CORRECTION-20261210.md`
- Armbian 原版 rootfs 恢复：`docs/reports/2026-12/PANTHER-X2-NA-ARMBIAN-ROOTFS-RESTORATION-20261210.md`
- 项目 A 归档：`docs/reports/2026-11/PANTHER-X2-PROJECT-A-MASTER-ROADMAP-20261121.md`
- 项目 B 归档：`docs/reports/2026-11/PANTHER-X2-GMAC-TX-INVESTIGATION-STAGE-1-4-SUMMARY-20261120.md`


## 本地存储架构与 Sun-Panel 恢复（2026-12-13）

- [本地存储架构与 Sun-Panel 恢复计划](../../docs/architecture/PANTHER-X2-LOCAL-STORAGE-ARCHITECTURE-AND-SUN-PANEL-RECOVERY-PLAN-20261213.md)
- **第一阶段只做 Panther 本地存储，不接入 FN NAS，不做 NAS 同步/故障转移。**
- eMMC：Armbian、Docker Engine、Compose/服务定义及系统配置。
- TF 256GB（待插入和核验）：Immich PostgreSQL、原始媒体、缩略图、转码、模型缓存，以及 Sun-Panel 配置/数据库/uploads。文件系统暂定 ext4，正式格式化前必须核对设备身份。
- USB 500GB 机械硬盘：历史照片导入暂存、数据库/配置/系统备份；暂不承载 PostgreSQL 在线数据目录。
- FN NAS：第二阶段再研究；第一阶段 Immich 不依赖 NAS。
- Sun-Panel 原始归档已从 iMac 复制到 Panther，双方 SHA256 一致；配置、Overlay2 数据库和 uploads 路径已定位。归档完整性检查和独立提取尚未完成；Docker 尚未安装，TF 也尚未准备，因此当前不宣称 Sun-Panel 已恢复。
