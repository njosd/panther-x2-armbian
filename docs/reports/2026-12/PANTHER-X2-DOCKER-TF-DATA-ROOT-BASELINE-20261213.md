# Panther X2 Docker 基础环境与 TF 数据盘配置验收（2026-12-13）

## 1. 范围与结论

本报告记录 Panther X2（RK3566）在 NB #44 / Armbian Ubuntu Noble 24.04、Linux `6.1.194-legacy-rockchip64` eMMC 常驻系统上完成的 Docker Engine 安装、64GB TF 数据盘准备、数据目录迁移配置和首次启动验证。

**阶段结论：Docker 与 containerd 已安装并运行；Docker/containerd 数据根目录已指向 64GB TF 卡；配置解析、重启自动挂载、Docker socket activation、containerd 启动及两类 TF 异常保护逻辑均已通过当前验证。TF 卡长期可靠性、备份恢复及真实介质故障场景仍待验证。**

本次操作已获用户明确授权。此前“SN64G 64GB TF 参考卡保持原样”的旧约束已由用户在本次操作中明确变更：允许清空该 64GB 卡并用作 Docker 数据盘。该卡已重新分区和格式化；不得再将旧约束误认为当前状态。

## 2. 已确认的存储架构

### 2.1 当前分工

| 介质 | 当前/目标职责 | 状态 |
|---|---|---|
| eMMC（约 29.1 GiB） | Armbian、内核/模块、Docker Engine、containerd、runc 程序、系统配置和 systemd unit/drop-in | 已运行 |
| 64GB TF | Docker data-root、containerd root、应用持久化目录 | 已格式化、挂载并验证 |
| 外置 SSD（后续） | Immich 照片/视频原件、PostgreSQL 数据库、缩略图、转码、模型及缓存等完整应用数据 | 尚未接入，待后续架构/迁移 |
| USB HDD | 后续用于导入暂存及独立备份的候选介质；在线数据库目录不放在机械 USB HDD | 尚未完成备份验证 |

### 2.2 TF 卡当前布局

- 容量类别：64GB TF，当前系统识别约 59.5 GiB。
- 分区：GPT 单分区，ext4，卷标 `PANTHER_DOCKER`。
- 挂载点：`/mnt/tf`。
- fstab：按文件系统 UUID 挂载，选项为 `defaults,noatime,nofail`；具体 UUID 不写入公开仓库。
- 目标目录：
  - `/mnt/tf/docker`
  - `/mnt/tf/containerd`
  - `/mnt/tf/appdata`

当前系统实际识别设备为 TF 分区；设备节点名仅作为当次运行观测，不应在文档或脚本中作为跨启动固定身份。身份保护使用文件系统 UUID，公开仓库不记录该 UUID。

### 2.3 TF 初步写入测试

- 单次顺序写入测试：256 MiB，`dd ... conv=fdatasync` 完成，观测约 21.7 MB/s。
- 写入完成后执行 `sync`，并计算了测试文件 SHA-256。
- 随后的读取测试可能命中 Linux page cache，显示值不能视为 TF 卡真实读取吞吐。
- 这只是单次顺序写入冒烟测试，不代表随机 I/O、持续负载、耐久性或长期可靠性已通过。

此前 256GB ASTC TF 卡在设备上出现过 I/O 错误和掉线现象，当前暂停使用；不能仅凭现有证据断言故障一定来自卡片本体或读卡器/卡槽。

## 3. 软件安装与目录配置

### 3.1 已安装的软件包

软件本体由 Ubuntu Noble 软件源安装在 eMMC：

| 组件 | 已安装版本 | 位置/职责 |
|---|---|---|
| Docker Engine（docker.io） | 29.1.3-0ubuntu3~24.04.2 | eMMC，程序本体 |
| containerd | 2.2.1-0ubuntu1~24.04.4 | eMMC，程序本体 |
| runc | 1.3.4-0ubuntu1~24.04.1 | eMMC，程序本体 |

Docker CLI 报告版本：`29.1.3`。containerd 报告主版本：v2。

### 3.2 Docker 配置

`/etc/docker/daemon.json`：

```json
{
  "data-root": "/mnt/tf/docker"
}
```

已执行 `dockerd --validate --config-file=/etc/docker/daemon.json`，结果为 `configuration OK`。

### 3.3 containerd 配置

`/etc/containerd/config.toml` 使用 containerd 2.2 默认配置格式，版本为 3。关键字段：

```toml
version = 3
root = '/mnt/tf/containerd'
state = '/run/containerd'
```

已通过 `containerd --config /etc/containerd/config.toml config dump` 验证解析结果。持久化 root 位于 TF；运行时 state 保留在 `/run/containerd`，属于临时运行目录。

### 3.4 应用数据

`/mnt/tf/appdata` 已创建，目前为空。尚未部署 Immich 或 Sun-Panel。

## 4. TF 挂载保护

### 4.1 UUID 校验脚本

已创建 `/usr/local/sbin/panther-tf-guard`。脚本通过：

```sh
findmnt -rn -o UUID --target /mnt/tf
```

取得 `/mnt/tf` 实际挂载文件系统 UUID，并与本机配置的预期 UUID 比较；不匹配或未挂载则返回失败。预期 UUID 是设备本地配置，不在公开仓库披露。

在当前 TF 已正确挂载的状态下，脚本实测退出码为 `0`（脚本成功时不输出提示文本）。

### 4.2 systemd drop-in

未修改软件包自带的 unit 文件，新增以下 drop-in：

- `/etc/systemd/system/docker.socket.d/tf-storage.conf`
- `/etc/systemd/system/docker.service.d/tf-storage.conf`
- `/etc/systemd/system/containerd.service.d/tf-storage.conf`

配置为相关单元增加 `RequiresMountsFor=/mnt/tf`、`After=mnt-tf.mount`，并在启动前调用 UUID 校验脚本。保护范围包括 Docker socket，避免只保护 daemon 而遗漏 socket activation。

已执行 `systemctl daemon-reload`、`systemd-analyze verify docker.socket docker.service containerd.service`；verify 没有输出错误。通过 `systemctl cat` 和 `systemctl show` 确认 drop-in 已合并，三个单元的 `ExecStartPre` 均显示为 guard 脚本。

**负向验证（2026-12-13）：** 使用临时脚本副本及 PATH 中的模拟 `findmnt`，未卸载真实 TF、未停止服务、未修改原脚本。UUID 不匹配时脚本提示 `TF storage check failed` 并返回 `1`；模拟未挂载时提示 `got not-mounted` 并返回 `1`。两项保护逻辑测试均通过。此方法验证脚本分支逻辑，不等同于真实 TF 拔除/故障演练。

## 5. 实机启动与验收证据

### 5.1 启动过程

- containerd 单独启动成功，`systemctl is-active containerd` 返回 `active`。
- containerd 进程为 `/usr/bin/containerd`。
- 启动后 `/mnt/tf/containerd` 已产生数据；当时约 68 KiB。后续检查约 92 KiB。
- `/var/lib/containerd` 不存在，未观察到使用默认 eMMC 数据目录的迹象。
- 随后启动 Docker 成功，`docker info --format 'DockerRootDir={{.DockerRootDir}}'` 返回 `DockerRootDir=/mnt/tf/docker`。

### 5.2 当前服务和存储状态

最后一次验收输出：

| 项目 | 结果 |
|---|---|
| docker.service | active |
| docker.socket | active |
| containerd.service | active |
| Docker RootDir | `/mnt/tf/docker` |
| Docker Storage Driver | `overlayfs` |
| TF 文件系统 | ext4，rw，挂载于 `/mnt/tf` |
| TF 容量 | 约 59 GiB，总使用约 257 MiB，可用约 56 GiB |
| `/mnt/tf/docker` | 约 184 KiB |
| `/mnt/tf/containerd` | 约 92 KiB |
| `/mnt/tf/appdata` | 约 4 KiB |

服务启用状态与运行状态不同：`docker.socket` 当前为 enabled；`docker.service` 和 `containerd.service` 的 UnitFileState 为 disabled，但本次已手动启动，且当前均为 active。Docker 服务通过 socket/依赖关系运行。重启后的完整行为尚未验证。

### 5.3 SSH 连接中断记录

安装过程中的一次 SSH 会话结束，服务端日志记录为客户端 `Normal Shutdown`，数秒后重新认证成功；当时系统 uptime 连续、SSH 服务 active，未见该时间窗口内 OOM、进程被杀或 TF I/O 错误记录。没有证据表明 Panther 主机重启或 Docker/containerd 崩溃。

## 6. 尚未执行 / 尚未通过的项目

- 已完成一次受控重启验证：TF 自动挂载成功；重启后 docker.socket 为 active，而 docker.service/containerd.service 初始为 inactive；执行 `docker info` 后 Docker 与 containerd 均转为 active，Docker RootDir 为 `/mnt/tf/docker`，containerd root 为 `/mnt/tf/containerd`。
- 已通过临时模拟分别验证 UUID 不匹配和 TF 未挂载两种 guard 失败分支，均返回退出码 `1`；尚未进行真实介质缺失/挂载故障时 systemd 单元拒绝启动的端到端演练。
- 尚未验证断电恢复、文件系统异常恢复、Docker/containerd 数据备份与还原。
- 尚未执行 Docker 镜像拉取、容器创建或 Compose 部署。
- Immich、Sun-Panel 均未部署；数据库、照片媒体库和应用持久化数据尚未创建。
- 尚未验证外置 SSD 的连接、文件系统、挂载保护和 Immich 全量迁移流程。
- 尚未评估 RK3566 4GB RAM 下 Immich 全套服务的持续资源占用、照片索引速度和模型处理能力。
- TF 单次顺序写入测试不能替代长期可靠性评估。

## 7. 后续工作顺序

1. 已完成一次受控重启，验证 TF 自动挂载、docker.socket activation、Docker RootDir 和 containerd root 恢复正常。
2. 已完成 UUID 不匹配及模拟 TF 未挂载两种 guard 逻辑负向测试；真实介质故障端到端演练仍待设计，避免为验证而冒险拔卡或卸载数据盘。
3. 完成 Docker/containerd 数据目录备份与恢复方案。
4. 接入并评估外置 SSD，确定 Immich 全部数据目录及其启动保护、备份和迁移流程。
5. 最后再部署 Sun-Panel / Immich；先做版本与资源评估，不因 Docker 已运行就默认适合直接部署。

## 8. 操作边界与隐私

- 本报告只记录已经实施的 Docker 基础环境和已验证结果；不构成后续部署 Immich、Sun-Panel 或写入其他存储设备的授权。
- 不在公开仓库记录家庭 LAN 地址、设备 MAC、TF 文件系统 UUID、密码、访问令牌、家庭照片或应用数据库内容。
- 不上传原始 Sun-Panel 备份、容器层内容、数据库、照片或任何凭据。
- 后续任何破坏性存储操作必须先确认目标设备、影响范围和回退方案。
