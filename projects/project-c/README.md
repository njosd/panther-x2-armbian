# Panther X2 项目 C：Armbian 常驻系统与家庭照片中心平台

**状态：ACTIVE（2026-12-11 起；2026-12-18 更新）**

项目 C 是 Panther X2 后续唯一活跃项目。项目 A（最小系统/网络验证）与项目 B（历史 GMAC TX 专项调查）均已关闭并归档；其历史文档、构建产物和证据保留，不再作为执行路线。

## 当前基线

当前实机基线已更新为 NB #44 / Linux 6.1.194，系统已写入 eMMC 并成功启动。NB 是独立的 Linux 6.1.y 基础软件包原生构建与验证目标；NC 在 NB 已验证能力之上集成 NPU。两者职责及执行顺序以 [权威执行控制计划](../../docs/00-project/EXECUTION-CONTROL-PLAN.md) 为准。既有 NA / 6.1.193 记录保留为历史验证资料。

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
- 上述 NB #44 基线验收完成后，已另行安装并启动 Docker；详细版本、TF 数据目录和验证边界见 [Docker / TF 数据根目录基线报告](../../docs/reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)。Immich 和 RKNN Runtime 尚未部署/运行；Sun-Panel 已恢复并以正式容器运行。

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

## NC 构建与交付规格（以 2026-12-18 执行计划为准）

- [NC：NB 扩展构建与三种交付形式](../../docs/architecture/PANTHER-X2-NC-OUTPUT-MODEL.md)。这是已确认的目标规格，尚不代表 workflow / NPU 包流程已实现。
- NPU 选项默认关闭；关闭时保持 NB 原有构建行为。开启时可分离交付基础镜像和 NPU 功能包，或将两者封装为一个整合下载包；整合包内部仍保留两个独立产物。
- 当前 NB workflow 中的 NPU 选项/ fail-closed guard 属于过渡实现，不构成 NC 正式入口或完整交付。NC 应在自身统一入口中组织构建参数与 NPU 交付方式，并按 L1–L4 阶段复用成果。最终 ABI 材料必须来自对应的精确 Armbian Kernel 构建身份。
- 不使用 `armbian-install` 将 TF 系统整体迁移到 eMMC；先在 SU08G 验证，再在获得明确授权后单独安装功能包。

## RGA / RKNPU 实施原则（2026-12-13）

项目 C 的加速组件采用分层维护架构，详细权威计划见[《项目 C：实施架构与执行计划》](../../docs/architecture/PANTHER-X2-PROJECT-C-IMPLEMENTATION-ARCHITECTURE-AND-PLAN.md)。

- **NB：** 独立完成 Linux 6.1.y 基础软件包的 Armbian 原生构建与打包验证，不承担 NPU 驱动集成。
- **RGA：** 使用 NB 内核树原生 `CONFIG_VIDEO_ROCKCHIP_RGA=m` 模块，不引入额外厂商 RGA 源码或未经验证的 Overlay。当前已在 NB 准备脚本中加入配置和依赖断言，CI、模块包内容及实机功能仍待验收。
- **NC / RKNPU：** NC 在 NB 已验证的基础构建能力上集成 RKNPU 驱动、DTS/DTBO，并使用 Armbian 原生机制生成 Debian 包；按 L1–L4 分段验证，支持整体或分包交付。
- **升级复用：** 驱动源码、补丁、构建脚本和打包规则可复用；编译好的模块包不能默认跨内核 ABI 复用。内核升级后需按新内核构建材料重新编译并验证。
- **用户态分层：** RKNPU driver、RKNN Runtime、模型工具分别管理；驱动可加载不等于 RKNN 可执行，更不等于 Immich 已获得 NPU 加速。
- **操作边界：** 不自动改 U-Boot、基础 DTB、时钟/电压/OPP/IOMMU，不在设备上安装/加载/卸载驱动，除非另行获得明确授权。

当前 RGA 配置改动仍在 NB CI 验证阶段，不能提前标记为成功。RKNPU 方面，w568w 固定候选源码已在 CI 中针对 NB #44 实际 6.1.194 配置完成内核构建、模块编译和 strict modpost（见 `docs/RKNPU-BSP-AUDIT.md` 的 Run #16 记录）；这只证明编译与符号解析，不代表设备树、模块加载、IOMMU/DMA、RKNN Runtime 或实际推理已验证。官方 Rockchip 驱动包的独立源码审计仍未完成。

## Armbian 内核源码快照研究（2026-12-18）

- [真实内核源码快照研究报告](../../docs/reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)
- [已验证] 合成 Git 仓库 Full/Shallow 跨 Job S1/S2 通过：Actions Run #50239003257。
- [已建立、待运行] 真实 NB #44 / Linux 6.1.194 源码 S1/S2 workflow：`.github/workflows/validate-panther-real-kernel-source-snapshot.yml`。
- 固定源码为 `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`，Framework 为 `armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`。真实测试按 NB resolver 的完整历史 `blob:none` partial clone 形态执行，不与 Armbian ORAS Full/Shallow gitball 混称。
- 本轮只验证补丁前源码缓存、精确 commit checkout、目标文件 blob 完整性和跨 Job 恢复；不执行补丁、配置、编译、打包或实机操作。真实源码 S1/S2 通过后，再进入原生补丁阶段验证。

## 项目 C 当前任务顺序

1. **NB RGA 验收：** 完成当前 NB CI，确认 RGA 配置解析、模块构建、进入最终 Armbian 模块 Debian 包及镜像校验；随后再安排只读实机核查。\n2. **RKNPU 独立包准备：** 审计官方/移植版驱动兼容性，设计消费 NB 精确内核构建材料的独立 Debian 包生成流程；不把驱动并入基础镜像。\n3. **NB #42 只读硬件枚举：** 在当前 6.1.194 eMMC 系统上一次性核实 CPU、NPU 设备树/驱动/设备节点、MMC/USB、板载网卡驱动与协商速率，以及 `wlan0` 的 sysfs 归属；不重复已经通过的启动、DHCP、根分区和内存识别检查。
4. **NPU/RKNN 能力评估：** 区分设备树节点、驱动绑定、设备节点、RKNN Runtime 和实际模型执行；不把其中任一层的存在等同于 Immich 可加速。
5. **Immich 资源与部署评估：** Docker 基础环境已完成并记录；基于当前 4GB RAM、64GB TF 数据盘和未来外置 SSD 规划，评估 Immich 服务组合、数据库/媒体目录、模型处理及局域网临时算力协作。尚不部署应用。
6. **存储、备份与恢复架构：** 评估 eMMC、TF、外部存储和 iMac 数据访问，形成独立备份、校验、恢复演练及回滚方案。
7. **局域网临时算力协作：** 评估首次批量导入和高负载任务由其他局域网机器协助的可行性，Panther X2 保持长期常驻服务角色。
8. **采购决策：** 在硬件、软件和存储评估完成前不急于购买新主机或存储设备。

## 强制约束

- 当前阶段是架构研究与能力验证，不是部署阶段。
- 不安装软件、不修改内核/DTS/驱动/网络配置、不启停服务、不写 TF/eMMC，除非用户针对该操作明确授权。
- 64GB SN64G TF 已于 2026-12-13 经用户明确授权清空并改作 Docker 数据盘；当前为 ext4，挂载于 /mnt/tf。不得再套用此前“保持原样”的旧状态。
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


## 本地存储架构、Docker 与 Sun-Panel 恢复（2026-12-13）

- [本地存储架构与 Sun-Panel 恢复计划](../../docs/architecture/PANTHER-X2-LOCAL-STORAGE-ARCHITECTURE-AND-SUN-PANEL-RECOVERY-PLAN-20261213.md)
- [Docker / TF 数据根目录基线与验收报告](../../docs/reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)
- **已完成 Docker 基础环境：** Docker Engine 29.1.3、containerd 2.2.1、runc 1.3.4 安装于 eMMC；Docker data-root 指向 64GB TF 的 /mnt/tf/docker，containerd root 指向 /mnt/tf/containerd，Docker Storage Driver 为 overlayfs。
- **TF 启动保护：** 已配置 UUID guard 及 docker.socket、docker.service、containerd.service 的 systemd drop-in。2026-12-13 已通过一次受控重启，验证 TF 自动挂载、docker.socket activation、Docker RootDir 和 containerd root 恢复正常；另以临时模拟分别验证 UUID 不匹配和 TF 未挂载时 guard 均返回 1。真实介质故障下 systemd 拒绝启动的端到端演练仍未执行。
- 64GB TF：GPT 单 ext4 分区，卷标 PANTHER_DOCKER，挂载点 /mnt/tf；应用持久化目录 /mnt/tf/appdata 已创建，目前为空。公开仓库不记录文件系统 UUID。
- 外置 SSD 后续承载 Immich 全部数据（原始媒体、PostgreSQL、缩略图、转码、profile、模型和缓存）；SSD 尚未接入。
- 256GB ASTC TF 曾出现 I/O 错误/掉线，当前暂停使用。
- 第一阶段不接入 FN NAS。USB HDD 仅作为导入暂存和独立备份候选介质，健康、容量和恢复能力仍待验证。
- Sun-Panel 2.0.2 已从原始备份恢复：原始归档 SHA-256 已核对，SQLite integrity 检查通过，独立测试副本迁移验证成功，正式数据已复制到 `/mnt/tf/appdata/sun-panel`，正式容器运行正常。测试容器 `sun-panel-test` 保留为停止状态，测试目录、暂存源和原始归档未删除。
- Portainer CE 2.45.5 已运行于主机 9443 HTTPS，管理员初始化完成，已能通过 local Environment 管理本机 Docker；当前采用官方英文界面，暂不更换第三方汉化镜像。
- Immich 尚未部署；没有创建 Immich 容器或导入照片。


## ZRAM / Swap 与 Immich 内存评估（2026-12-13）

- [只读评估报告](../../docs/reports/2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)
- [已验证] 物理内存 3.8 GiB；空闲快照 available 3.3 GiB；Swap 1.9 GiB、使用量 0。
- [已验证] Armbian `armbian-zram-config` 已启用：zram0 约 1.91 GiB Swap（priority 5），zram1 50 MiB 挂载 `/var/log`，zram2 预创建但 disksize=0；活动算法 lzo-rle，`vm.swappiness=100`。
- [已验证] `/proc/swaps` 仅列出 zram0；没有观察到磁盘/TF 后备 Swap。ZRAM 服务 enabled、active (exited)、status 0/SUCCESS。
- [决策] 保留现有配置；不增加 TF Swap、不扩大 ZRAM、不更换算法、不调整 swappiness。待 Immich 实际负载后再观察容器内存、vmstat、zramctl、CPU/I/O 和 OOM。
- [已验证] 当前 `/dev/rknpu*` 不存在、RKNPU version 文件不可用；DRM 节点存在不等于 NPU 可用。Docker CLI 无 `docker compose` 子命令，Portainer Stacks 可用于 Compose 项目管理。
- [待验证] Immich 部署后的峰值内存、压缩开销、批量任务与日常备份并行影响；当前空闲内存快照不作为满载能力结论。


## NC 唯一正式构建入口（2026-12-15 补充）

NC 是用户唯一正式触发入口；NB 是 NC 内部复用的 Armbian-native 基础构建能力，不要求用户先运行 NB 再运行 NC。NC 应在一次标准 Armbian `./compile.sh build` 生命周期内完成基础系统构建，并在同一次内核构建输出中导出精确 `.config`、`Module.symvers`、headers、kernel release 和 provenance，供可选 RKNPU Debian 包构建消费。

Armbian 内核/DTS/板级补丁通过 Armbian 标准 patch/userpatches 路径集成；RKNPU 外部模块兼容补丁按固定 series 应用在 NC 的模块构建阶段。当前独立 RKNPU CI 是编译审计工具，不是最终生产打包入口；当前 TF 镜像封装 workflow 是阶段性测试流程，不代表最终 NC 交付。TF 独立验证与 eMMC 最终交付应使用同一 NC 构建体系和同一产物身份，不分叉成两套系统打包方案。

**尚未实现：** NC 正式 workflow 入口、NB 内部构建能力复用/重构、同次 Armbian 构建 ABI 材料导出与 RKNPU 包消费、NC 的三种交付形式闭环。
