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

- [Armbian 真实内核源码快照研究（2026-12-18）](docs/reports/2026-12/PANTHER-X2-ARMBIAN-REAL-KERNEL-SOURCE-SNAPSHOT-RESEARCH-20261218.md)：合成 Git 跨 Job S1/S2 已验证；真实 NB #44 / 6.1.194 源码 S1/S2 workflow 已建立，待运行。

## RGA / RKNPU 实施架构

- [项目 C 实施架构与计划：NB 基础软件包、NC NPU 集成与 RGA 原生模块](docs/architecture/PANTHER-X2-PROJECT-C-IMPLEMENTATION-ARCHITECTURE-AND-PLAN.md)
- RGA 当前处于 NB 配置改动后的 CI 验收阶段；尚未确认最终模块包和镜像通过。
- RKNPU 集成与 Debian 包交付属于 NC；按 L1–L4 阶段复用 NB 基础构建成果，严格绑定 Kernel ABI。

## 当前任务顺序

1. 按权威执行计划完成 NB Linux 6.1.y 基础软件包构建与打包缺口验收；其中 RGA 模块包内容作为 NB 适用检查项。
2. 审计官方 Rockchip 与移植版 RKNPU 0.9.8 源码，设计独立 Debian 包生成流程。
3. NB 阶段完成后，按 NC-L1 至 NC-L4 顺序推进 NPU 集成与原生打包；不以独立 RKNPU workflow 替代 NC 验证。，确认 CPU、NPU 设备树/驱动/设备节点、MMC/USB、网卡驱动与速率及 `wlan0` 归属。
2. 研究 RKNN Runtime 与 Immich 加速兼容性，严格区分设备树、驱动、Runtime 和实际模型执行。
3. Docker 基础环境已完成；评估 Immich 在 4GB RAM 下的资源需求、存储布局和部署方式，尚不部署应用。
4. 设计照片存储、手机备份、去重审核、外部存储、iMac 访问、独立备份与恢复方案。
5. 评估局域网临时算力协作，形成最终架构和采购建议；评估完成前不急于采购。

## 强制约束

- 复用现有 NA 打包程序，不复制出第二套打包器，不创建并行 workflow。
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
