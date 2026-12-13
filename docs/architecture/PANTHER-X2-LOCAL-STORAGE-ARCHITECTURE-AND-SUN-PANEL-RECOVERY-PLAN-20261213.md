# Panther X2 本地存储架构与 Sun-Panel 恢复计划

更新日期：2026-12-13  
状态：**Docker 基础环境已安装并运行；64GB TF 数据盘已准备；Sun-Panel / Immich 尚未部署。**

> Docker 与 TF 数据盘的实机配置和验收证据以[Docker / TF 数据根目录基线报告](../reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)为准。本文件记录整体存储职责和后续应用数据规划。

## 1. 第一阶段范围与当前决定

第一阶段以 Panther X2 本地服务为主，不接入 FN NAS，不设计 NAS 同步、故障转移或自动归档。后续阶段再单独评估 NAS。

| 介质 | 当前/目标职责 | 状态 |
|---|---|---|
| eMMC（约 29.1 GiB） | Armbian、内核/模块、Docker Engine、containerd/runc 程序、Compose/服务定义、系统配置 | 当前系统与 Docker 程序运行于 eMMC |
| 64GB TF | Docker Engine 数据根目录、containerd 持久化 root、应用数据暂存目录 | 已重新分区为 GPT 单 ext4 分区，卷标 PANTHER_DOCKER，挂载于 `/mnt/tf` |
| 外置 SSD（后续接入） | Immich 照片/视频原件、PostgreSQL 数据库、缩略图、转码、profile、模型及缓存等完整应用数据 | 尚未接入；正式使用前需验证接口、文件系统、可靠性和启动保护 |
| USB 500GB HDD | 历史照片导入暂存、数据库/配置/系统备份的候选介质 | 尚未完成健康、容量和恢复验证；不作为 PostgreSQL 在线目录 |
| FN NAS | 第二阶段再研究 | 第一阶段不作为 Immich 启动依赖 |
| iMac | 管理、历史照片整理、批量迁移与文件访问 | 不作为 Panther 服务运行依赖 |

**TF 卡决策更新：** 旧文档曾将 SN64G 64GB TF 标记为保留的历史参考卡。用户已在 2026-12-13 明确授权清空并改作 Docker 数据盘，该卡已完成重新分区和 ext4 格式化。不得继续沿用旧的“保持原样”状态。此前出现 I/O 错误的 256GB ASTC 卡暂停使用，不作为当前 Docker 数据盘。

## 2. 当前 Docker 存储布局

    eMMC
    ├── Armbian / Linux
    ├── Docker Engine 程序
    ├── containerd / runc 程序
    ├── /etc/docker/daemon.json
    ├── /etc/containerd/config.toml
    └── systemd unit / drop-in / TF guard 脚本

    64GB TF，挂载 /mnt/tf
    ├── docker/       Docker data-root
    ├── containerd/   containerd 持久化 root
    └── appdata/      应用持久化目录（当前为空）

当前配置：

- Docker `data-root=/mnt/tf/docker`。
- containerd 配置格式 version 3，`root=/mnt/tf/containerd`。
- containerd `state=/run/containerd`，保留在临时运行目录。
- TF 由 fstab 按 UUID 挂载到 `/mnt/tf`；具体 UUID 不在公开仓库披露。
- Docker/containerd 的软件包本体在 eMMC，运行数据在 TF。不得把“程序安装位置”和“运行数据位置”混为一谈。

Docker 29.1.3、containerd 2.2.1、runc 1.3.4 已安装；Docker 当前 Storage Driver 为 overlayfs。Docker、docker.socket 和 containerd 当前均为 active。尚未拉取镜像、创建容器或部署应用。

## 3. TF 挂载保护与验证边界

已创建本机 UUID guard 脚本，并为 `docker.socket`、`docker.service`、`containerd.service` 配置 systemd drop-in：

- 增加 `RequiresMountsFor=/mnt/tf` 和挂载顺序依赖。
- 服务启动前执行 UUID guard，拒绝在目标 TF 文件系统未正确挂载时启动。
- 保护覆盖 Docker socket activation，而不只保护 dockerd。
- 不直接修改 Ubuntu 软件包提供的原始 unit 文件。

正常挂载时 guard、systemd 配置静态验证、containerd 启动和 Docker 启动均已通过。2026-12-13 完成一次受控重启：TF 自动挂载成功；重启后 docker.socket 为 active，而 docker.service/containerd.service 初始 inactive；执行 `docker info` 后 Docker 与 containerd 均转为 active，Docker RootDir 为 `/mnt/tf/docker`，containerd root 为 `/mnt/tf/containerd`。

**负向逻辑验证：** 使用临时脚本副本和模拟 `findmnt`，分别模拟 UUID 不匹配及 TF 未挂载，两种情况下 guard 均提示失败并返回退出码 `1`。没有拔卡、卸载真实 TF 或停止现有服务。该测试验证脚本分支逻辑，不等同于真实介质故障下 systemd 拒绝启动的端到端演练。

**仍待验证：** 断电恢复、数据备份与恢复、真实介质故障场景及长期可靠性。详见 Docker 基线报告。

## 4. 未来应用目录规划

应用部署前，目录仅作为规划，不代表已经创建或挂载：

    外置 SSD（未来 Immich 数据盘）
    └── immich/
        ├── postgres/       PostgreSQL 在线数据库
        ├── library/        原始照片与视频
        ├── thumbs/         缩略图
        ├── encoded-video/  转码视频
        ├── profile/        用户头像等衍生文件
        └── model-cache/    模型与可重建缓存

    64GB TF
    ├── docker/             Docker Engine 运行数据
    ├── containerd/         containerd 运行数据
    └── appdata/
        └── sun-panel/      Sun-Panel 配置、数据库和 uploads（部署前需恢复验证）

    eMMC
    ├── /opt/services/      Compose 文件与服务定义
    └── /etc/               系统与应用配置

Immich 规划采用整体迁移原则：照片/视频原件、PostgreSQL、缩略图、转码、profile、模型及缓存均纳入外置 SSD 的目录设计。迁移时必须按 Immich 官方支持的备份/迁移方式处理数据库一致性，不能在数据库运行时直接复制 PostgreSQL 数据目录。

## 5. 备份与恢复原则

- TF 不是备份。Docker 数据、应用配置、数据库和原始照片都必须有独立备份副本。
- USB HDD 可作为导入暂存和备份候选介质；先核实健康状态、可用容量和实际读写，再确定备份任务。
- 数据库备份使用一致性备份方式；不要在数据库运行时直接复制在线数据目录。
- 原始照片至少保留另一份独立副本；条件允许时增加异地或网络副本。
- 恢复前校验备份，先在独立暂存目录提取和检查，保留原始归档；确认内容、版本与权限后再导入正式服务目录。
- NAS 后续作为第二阶段设计，不改变第一阶段本地可运行原则。

## 6. Sun-Panel 恢复状态

- 原始 Sun-Panel 备份此前已从 iMac 复制到 Panther；历史会话记录过两端校验值一致。
- 备份中包含配置、SQLite 数据库和 uploads。恢复前仍需在设备上复核归档完整性、成员数量/大小、SQLite 完整性及上传文件清单。
- 原始归档不得修改或删除；提取使用独立暂存目录，不覆盖现有数据。
- 当前 Docker 基础环境已安装，但 Sun-Panel 尚未部署。恢复数据与新容器部署分开验收。
- 目标持久化目录规划为 `/mnt/tf/appdata/sun-panel`；恢复前先确认旧数据结构与目标镜像版本兼容。旧容器版本尚未证实，不得假定升级兼容。
- 需验证登录、分组、卡片、图标、壁纸和上传文件，再决定正式服务切换。

## 7. 当前设备与存储验证摘要

截至 2026-12-13：

- NB #44 / Linux `6.1.194-legacy-rockchip64` 已从 eMMC 启动。
- Docker Engine 29.1.3、containerd 2.2.1、runc 1.3.4 已安装。
- Docker RootDir 实测为 `/mnt/tf/docker`，Storage Driver 为 overlayfs。
- containerd root 配置为 `/mnt/tf/containerd`，实际目录已产生运行数据。
- 64GB TF ext4 挂载于 `/mnt/tf`；单次 256 MiB 顺序写入约 21.7 MB/s。该数据不是长期可靠性或随机 I/O 结论。
- Docker、docker.socket、containerd 当前 active。
- 尚无 Immich / Sun-Panel 容器或镜像；尚未验证重启、TF 缺失保护、备份恢复及外置 SSD。

详细证据：[Docker / TF 数据根目录基线报告](../reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md)。

## 8. 下一步

1. 已完成受控重启及 Docker/containerd 自动恢复验证；不重复执行。
2. 已完成 UUID 不匹配和模拟 TF 未挂载两种 guard 逻辑负向测试；真实介质故障端到端演练须先制定不损坏数据的测试方案。
3. 完成 Docker/containerd 与应用数据的备份和恢复方案。
4. 接入外置 SSD，评估文件系统、性能、耐久性、自动挂载及服务启动保护。
5. 评估 4GB RAM 下 Immich 服务组合的资源需求和局域网临时算力协作方式。
6. 完成 Sun-Panel 备份验证与恢复后，再部署容器。
7. 评估通过后再部署 Immich，并完成手机备份、去重审核、分类归档、共享和恢复演练。

## 9. 操作安全边界

本文件记录已确认的架构与已完成的基础配置，不自动授权后续格式化、分区、迁移、覆盖数据、部署应用或启停其他服务。任何破坏性存储操作必须先确认目标设备、影响范围和回退方式。公开仓库不记录家庭 LAN 地址、设备 MAC、TF 文件系统 UUID、密码、令牌、照片或数据库内容。
