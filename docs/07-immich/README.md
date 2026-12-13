# Immich

保存 Immich 服务架构、数据库/媒体存储、AI任务、备份恢复及局域网临时算力协作研究。基础系统和存储可靠性未验收前，不进入正式部署。

## Panther X2 当前资源基线（2026-12-13）

- 当前实机：NB #44 / Armbian Ubuntu Noble 24.04 / Linux `6.1.194-legacy-rockchip64`，RK3566，约 4GB RAM。
- 空闲快照：总内存 3.8 GiB、已用 503 MiB、available 3.3 GiB；Swap 1.9 GiB，检查时使用量为 0。该快照不能代表 Immich 满载能力。
- Armbian 原生 ZRAM 已启用：`/dev/zram0` 约 1.91 GiB Swap（优先级 5），`/dev/zram1` 50 MiB 挂载于 `/var/log`，`/dev/zram2` 预创建但 disksize=0。活动算法为 lzo-rle，`vm.swappiness=100`。当前 `/proc/swaps` 仅列出 zram0，未发现磁盘/TF 后备 Swap。
- 决策：保留现有 ZRAM/Swap 配置；不立即增加 TF Swap、不扩大 ZRAM、不修改算法或 swappiness。待 Immich 代表性负载出现后，结合 zramctl、vmstat、/proc/vmstat、容器内存、CPU/I/O 与 OOM 记录再评估。
- 当前 `/dev/rknpu*` 不存在，`/sys/kernel/debug/rknpu/version` 不可用；`/dev/dri/card0` 和 `renderD128` 存在不能证明 NPU 可用。RKNN 加速不得作为现阶段 Immich 方案前提。
- Docker Engine 已运行；Docker CLI 当前没有 `docker compose` 子命令。Portainer CE 2.45.5 已连接本机 Docker，可通过 Stacks 管理 Compose 项目。暂不为 Compose CLI 单独安装软件。

详细只读证据与评估见：[Panther X2 ZRAM / Swap 运行状态与 Immich 内存规划评估](../reports/2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)。

## 当前规划边界

- Immich 尚未部署；本节是资源评估，不是性能验收或部署授权。
- Panther X2 负责长期常驻服务、数据库及日常低并发手机照片备份；首次大批量导入和高负载 AI/缩略图任务需评估局域网临时算力。
- 资源规划优先考虑限制任务并发、避免批量任务影响日常备份，而不是先扩大 Swap。
- 照片原件、数据库、缩略图和备份的最终存储布局仍以项目 C 存储架构决策为准。
