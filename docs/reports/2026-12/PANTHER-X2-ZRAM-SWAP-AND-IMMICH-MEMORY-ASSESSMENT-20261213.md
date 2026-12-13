# Panther X2 ZRAM / Swap 运行状态与 Immich 内存规划评估（2026-12-13）

## 1. 范围与结论

本报告记录 Panther X2 当前 NB #44 / Armbian Ubuntu Noble 24.04、Linux `6.1.194-legacy-rockchip64` eMMC 常驻系统的内存、ZRAM、Swap 与相关运行环境只读检查。

**结论：系统已由 Armbian 原生 `armbian-zram-config` 管理 ZRAM；当前 1.9 GiB ZRAM Swap 和 50 MiB `/var/log` ZRAM 均正常工作。没有观察到磁盘/TF 后备 Swap。当前没有证据要求调整 ZRAM、增加 Swap 或修改 swappiness；建议保留现状，待 Immich 实际负载出现后再评估。**

本轮仅执行只读命令，没有安装软件、修改配置、重启服务或变更存储。

## 2. 实测内存快照

`free -h` 输出：

| 指标 | 实测值 |
|---|---:|
| 物理内存总量 | 3.8 GiB |
| 已使用 | 503 MiB |
| free | 2.6 GiB |
| buff/cache | 906 MiB |
| available | 3.3 GiB |
| Swap 总量 | 1.9 GiB |
| Swap 已使用 | 0 |

这是检查时的空闲状态快照，不代表 Immich 并发导入、缩略图生成或机器学习任务下的峰值内存需求。

## 3. ZRAM 设备实测

`zramctl`、`swapon --show` 和 `/sys/block/zram*/` 的结果：

| 设备 | disksize | 当前算法 | 用途/状态 | 证据 |
|---|---:|---|---|---|
| `/dev/zram0` | 2,049,122,304 bytes（约 1.91 GiB） | lzo-rle | 已启用为 Swap，优先级 5；Swap 使用量 0 | `swapon --show`、`zramctl`、sysfs |
| `/dev/zram1` | 52,428,800 bytes（50 MiB） | lzo-rle | 挂载为 `/var/log`，用于压缩日志存储 | `zramctl` 显示 mountpoint `/var/log` |
| `/dev/zram2` | 0 bytes | lzo-rle（设备当前算法属性） | 已预创建但未配置容量、未启用 | sysfs `disksize=0` |

补充观察：

- `/dev/zram0` 的 `zramctl` 快照显示 DATA 4K、COMPR 74B、TOTAL 12K；`swapon --show` 报告 Swap USED 为 0B。两者是不同统计接口/口径，不应混为一谈。
- `/dev/zram1` 的 `zramctl` 快照显示 DATA 1004K、COMPR 377K、TOTAL 624K。
- 三个设备的 `backing_dev` 均为 `none`。
- 当前 `/proc/swaps` 仅列出 `/dev/zram0`，没有发现 TF/ext4 文件或分区作为后备 Swap。

## 4. Armbian 管理服务与内核参数

| 项目 | 实测结果 |
|---|---|
| systemd unit | `armbian-zram-config.service` |
| Loaded | enabled |
| Active | active (exited) |
| 退出状态 | `status=0/SUCCESS` |
| 初始化日志 | 成功设置 1.9 GiB Swap，并创建日志 ZRAM 文件系统 |
| `vm.swappiness` | 100 |
| `/proc/pressure/memory` | 文件不存在 |

`active (exited)` 表示初始化型服务已成功执行并退出；ZRAM 设备仍由内核持续提供，不代表服务失效。`/proc/pressure/memory` 不存在只说明当前运行环境没有该 PSI 接口，不能仅凭这一项推断具体内核配置原因。

配置文件 `/etc/default/armbian-zram-config` 存在（约 1.6 KiB）；本轮没有修改或完整审计其全部参数。系统没有 `/etc/armbian` 目录。

## 5. 相关 Immich 运行环境检查

同一轮只读检查记录：

- RAM：3.8 GiB；当时 available 约 3.3 GiB。
- `/dev/rknpu*` 不存在。
- `/sys/kernel/debug/rknpu/version` 不可读取/不存在。
- `/dev/dri/card0` 与 `/dev/dri/renderD128` 存在；这只能证明 DRM 设备节点存在，不能证明 RKNPU 可用。
- `docker compose version` 返回 `docker: unknown command: docker compose`；当前 Docker CLI 未提供 Compose 子命令。
- Portainer CE 2.45.5 已完成管理员初始化，并已能连接本机 Docker Environment；可使用 Portainer Stacks 管理 Compose 应用定义，无需据此立即安装 Compose 插件。
- Immich 尚未部署。本报告不构成 Immich 性能或容量验收。

## 6. 评估与决策

### 6.1 当前决策

**保留 Armbian 当前原生 ZRAM 配置，不作变更。**

理由：

1. ZRAM Swap 已存在且正常启用，当前无 Swap 使用压力。
2. 独立的 50 MiB 日志 ZRAM 已将 `/var/log` 放在压缩内存设备上。
3. 当前未观察到 TF/磁盘 Swap；没有证据支持为了“后备”而立即新增 TF Swap。
4. 当前 swappiness=100 与 ZRAM 组合并非故障证据；不应在没有负载数据时凭经验修改。
5. RK3566 CPU 资源有限，变更压缩算法或扩大 ZRAM 可能带来 CPU/内存开销，当前没有实测收益依据。

### 6.2 后续 Immich 负载评估方法

待 Immich 部署获得单独授权后，在真实代表性任务期间观察：

- `free -h`、`vmstat` 与 `/proc/vmstat` 中的页交换/回收计数；
- `zramctl` 的 DATA、COMPR、TOTAL 和压缩比变化；
- Docker 容器内存使用量及是否触发 OOM；
- CPU 占用、I/O 等待和 TF/外置 SSD 活动；
- 日常手机备份与数据库响应是否受到批量任务影响。

只有观察到持续内存压力、明显压缩 CPU 开销、OOM 或交互延迟后，才比较调整 swappiness、ZRAM 大小/算法、任务并发或局域网临时算力。优先通过限制 Immich 任务并发和将首次批量分析转移到局域网其他机器来控制峰值，而不是先扩大 Swap。

## 7. 结论等级与未验证项

### 已验证
- 当前 RAM/Swap 快照。
- zram0/zram1/zram2 的容量、活动算法属性及设备状态。
- zram0 是当前唯一启用的 Swap，优先级 5，当前 USED=0。
- zram1 的 mountpoint 为 `/var/log`。
- Armbian ZRAM 初始化服务 enabled，最近一次状态为 active (exited)、成功退出。
- `vm.swappiness=100`。
- 当前无 `/proc/pressure/memory` 接口。
- 当前 Docker CLI 无 `docker compose` 子命令；Portainer 本机 Docker Environment 可用。

### 待验证
- Immich 实际运行时的峰值内存、ZRAM 压缩开销、CPU/I/O 影响和 OOM 风险。
- 代表性批量导入、缩略图任务与日常备份并行时的服务响应。
- RKNPU 驱动、Runtime 与 Immich 任务的后续分层可用性。

### 不作推断
- 不把 1.9 GiB ZRAM 逻辑容量等同于新增 1.9 GiB 物理内存。
- 不把 DRM 节点存在等同于 NPU 可用。
- 不把当前空闲内存快照等同于 Immich 满载能力。
- 不把 PSI 文件缺失直接等同于某个确定的内核配置缺项。

## 8. 操作边界

本报告对应操作全部为只读检查。Armbian ZRAM 服务、设备容量、压缩算法、swappiness、Swap 布局和 Docker 配置均未修改。后续任何系统配置变更仍需用户针对具体操作明确授权。
