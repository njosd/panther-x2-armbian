# Panther X2 Armbian / 项目 C

本仓库当前唯一活动主线为**项目 C：Armbian 常驻系统与家庭照片中心平台**。最新实机基线为 NB #44 / Linux 6.1.194，已写入 eMMC 并成功启动；项目 A、项目 B 已关闭归档，历史资料完整保留。

> **跨仓库协同说明（2026-12-17）**：Panther X2 是统一主项目，技术工作方向固定称为「Panther X2 系统平台」与「Panther X2 NPU 驱动适配」。这两个名称指工作方向，不是历史项目编号。仓库职责、跨仓库依赖、当前驱动专项状态和统一验收规则见[仓库与工作方向协同说明](docs/00-project/PANTHER-X2-REPOSITORY-COORDINATION.md)。

## 项目状态

- [项目总索引](projects/README.md)
- [项目 C：当前唯一活动项目](projects/project-c/README.md)
- [项目 A：已关闭归档](projects/project-a/README.md)
- [项目 B：已关闭归档](projects/project-b/README.md)

## 项目 C 当前基线

- [NB #42 / Linux 6.1.194 eMMC 启动与基础系统验收报告](docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md)
- [NA / Linux 6.1.193 TF 历史构建与硬件核查报告](docs/reports/2026-12/PANTHER-X2-PROJECT-C-6.1.193-BASELINE-AND-HARDWARE-AUDIT-20261211.md)
- [Panther X2 硬件与启动设备基准（含 Linux/U-Boot MMC 编号、eMMC/TF 分区及 U-Boot ext4 读取实测）](docs/hardware/PANTHER-X2-HARDWARE-INVENTORY.md)
- NB 基础软件包构建实现：`.github/workflows/build-panther-x2-nb.yml` 与 `scripts/panther-x2-nb/`；它不是 NC 正式入口。
- NB / NC 职责、L1–L4 分段复用和唯一执行顺序以 [执行控制计划](docs/00-project/EXECUTION-CONTROL-PLAN.md) 为准。
- Armbian Build Framework：`armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- 实际 kernel release：`6.1.194-legacy-rockchip64`
- 已成功构建 Actions run：`49060568694`
- 主 Etcher Artifact：`16656182204`
- 当前实机验证介质：eMMC，6.1.194 已成功启动；旧系统数据状态未验证。

## NB / NC 构建与交付模型

- [NB / NC 构建模型](docs/architecture/PANTHER-X2-NC-OUTPUT-MODEL.md)：NB 独立完成 Linux 6.1.y 基础软件包原生构建与打包验证；NC 在此基础上集成 NPU，并通过 L1–L4 阶段复用完成原生 Debian 包及整体/分包交付。NC 正式入口和完整端到端流程尚待实现。

- [Armbian 真实内核源码快照研究（2026-12-18）](docs/reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：合成 Git 跨 Job S1/S2 已验证；真实 NB #44 / 6.1.194 源码 S1/S2 已由 Run #50240498282 验证通过。

## RGA / RKNPU 实施架构

- [项目 C 实施架构与计划：NB 基础软件包、NC NPU 集成与 RGA 原生模块](docs/architecture/PANTHER-X2-PROJECT-C-IMPLEMENTATION-ARCHITECTURE-AND-PLAN.md)
- RGA 当前处于 NB 配置改动后的 CI 验收阶段；尚未确认最终模块包和镜像通过。
- RKNPU 集成与 Debian 包交付属于 NC；按 L1–L4 阶段复用 NB 基础构建成果，严格绑定 Kernel ABI。

## 当前任务顺序

构建与驱动集成严格遵循 [权威执行控制计划](docs/00-project/EXECUTION-CONTROL-PLAN.md)，本 README 不另设并行顺序：

1. **NB：** 完成 Linux 6.1.y 基础软件包的 Armbian 原生构建与 Debian 打包验证。
2. **NC-L1：** 审查并锁定 NPU 驱动、补丁、DTS/DTBO、Extension、工具链及输入 Hash。
3. **NC-L2：** 使用 NB 对应构建身份的精确 Kbuild / Headers / Module.symvers 编译 RKNPU 模块并完成 modpost、ELF、vermagic 验证。
4. **NC-L3：** 验证 Panther X2 平台 DTS/DTBO、资源关系和 Armbian Extension 集成。
5. **NC-L4：** 使用 Armbian 原生机制生成 Debian 包并完成 separate / bundle 交付；整体封装不重复构建。
6. **实机验收：** 软件层验收完成后，另行取得明确授权再执行。

每阶段复用前阶段已验证产物。输入未变化不重复执行；输入变化只使受影响阶段及下游失效。Immich、存储、备份恢复、iMac 访问和采购评估属于平台应用阶段，不改变 NB / NC 构建顺序。

## 强制约束

- NB / NC 的职责、阶段顺序和产物复用以执行控制计划为唯一依据；不以历史 NA 流程替代当前 Armbian-native NB / NC 设计。
- 一个镜像只运行一个 Actions 构建流程；保留分步构建、缓存复用和单一 Etcher artifact。
- 当前阶段是研究和验证；未经明确授权，不安装软件、不启停服务、不修改系统配置或驱动。
- 64GB SN64G TF 已于 2026-12-13 经用户明确授权清空并改作 Docker 数据盘；SU08G 仍为独立测试卡。
- 当前 eMMC 运行 6.1.194；本轮新安装的 Docker 程序位于 eMMC，Docker/containerd 运行数据位于 64GB TF。此前旧系统中的 Docker 数据是否仍存在或可恢复，仍未验证，不作推断。
- 保留项目 A/B 的历史文档、证据和分支；归档不等于删除。
- 结论明确区分已验证、静态审计确认、待验证和推测。

## Docker、本地存储与 Sun-Panel 恢复

- [Docker / TF 数据根目录基线与验收报告](docs/reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)
- [ZRAM / Swap 与 Immich 内存规划评估](docs/reports/2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)
- [Panther X2 本地存储架构与 Sun-Panel 恢复计划](docs/architecture/PANTHER-X2-LOCAL-STORAGE-ARCHITECTURE-AND-SUN-PANEL-RECOVERY-PLAN-20261213.md)
- Docker Engine 29.1.3、containerd 2.2.1、runc 1.3.4 已安装在 eMMC；Docker data-root 为 64GB TF 的 /mnt/tf/docker，containerd root 为 /mnt/tf/containerd。systemd TF 挂载/UUID guard 已配置，正常挂载下的服务启动通过。
- 64GB TF 已改作 Docker 数据盘；256GB ASTC TF 曾出现 I/O 错误/掉线，暂停使用。外置 SSD 后续承载 Immich 完整数据；USB HDD 作为导入暂存与备份候选；FN NAS 暂不接入。
- 已完成一次受控重启：TF 自动挂载、docker.socket activation、Docker 与 containerd 恢复正常；UUID 不匹配及模拟 TF 未挂载两种 guard 逻辑负向测试均通过。真实介质故障端到端演练、独立备份恢复和外置 SSD 验证仍待完成。Sun-Panel 2.0.2 已恢复并正式运行，Portainer CE 2.45.5 已完成初始化并接管本机 Docker；Immich 尚未部署。Armbian 原生 ZRAM/Swap 已完成只读评估，当前配置保持不变。
