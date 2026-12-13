# Panther X2 本地存储架构与 Sun-Panel 恢复计划

更新日期：2026-12-13  
状态：**本地存储架构已确认；Sun-Panel 原始备份已传入 Panther，数据恢复待执行。**

## 1. 第一阶段范围

第一阶段先建设 Panther X2 本地家庭照片中心，不接入 FN NAS，不设计 NAS 同步、故障转移或自动归档。后续阶段再单独评估 NAS。

| 设备 | 第一阶段职责 | 不承担的职责 |
|---|---|---|
| eMMC（约 29.1 GiB） | Armbian、内核/模块、Docker Engine、Compose/服务定义、系统配置 | 不存放照片主库；避免大体积媒体和缓存 |
| TF 256GB（计划新增，尚未确认已插入/格式化） | Immich PostgreSQL、原始媒体库、缩略图、转码、模型缓存；Sun-Panel 持久化配置/数据库/uploads | 不作为唯一备份介质 |
| USB 500GB 机械硬盘（现有） | 历史照片导入暂存、数据库/配置/系统备份 | 第一阶段不承担 PostgreSQL 在线数据目录 |
| FN NAS（计划建设） | 暂不接入；第二阶段再确定照片同步/归档 | 第一阶段不作为 Immich 启动依赖 |
| iMac | 管理、历史照片整理、批量迁移与文件访问 | 不作为 Panther 服务运行依赖 |

## 2. 建议目录布局

以下是目标布局，不代表当前已创建或挂载：

```text
eMMC
├── /opt/services/
│   ├── sun-panel/compose.yaml
│   └── immich/compose.yaml
├── /var/lib/docker/              # Docker Engine 运行数据
└── /etc/                         # 系统与服务配置

TF 256GB（建议 ext4，待卡片实测后确定）
└── /mnt/tf-data/
    ├── sun-panel/
    │   ├── conf/
    │   ├── database/
    │   └── uploads/
    └── immich/
        ├── postgres/
        ├── library/
        ├── thumbs/
        ├── encoded-video/
        ├── profile/
        └── model-cache/

USB HDD
└── /mnt/usb-data/
    ├── photo-import/
    ├── staging/
    ├── database-backup/
    ├── app-config-backup/
    └── system-backup/
```

## 3. Immich 数据放置原则

- PostgreSQL 数据库放 Panther 本地 TF；不放 FN NAS，不依赖网络共享。
- 原始照片/视频放 TF 本地媒体库；第一阶段不接入 NAS。
- 缩略图、转码文件、profile 与模型缓存放 TF；可重建数据与原始媒体区分目录。
- USB 机械硬盘用于导入暂存和备份，不作为数据库在线目录。
- eMMC 保留系统、Docker 运行环境和 Compose 定义，控制容量与日志增长。
- TF 的文件系统暂定 ext4；正式格式化前先核对设备身份、容量、健康状态，并由用户确认。不得误写 SN64G 参考卡。
- TF 卡承担数据库属于成本优先的阶段性方案；正式长期运行前需评估随机 I/O、持续写入和耐久性。未来更换 SSD 时再评估迁移 PostgreSQL/媒体数据。
- 第一阶段不做 NAS 在线/离线切换，不做自动同步后删除本地原件。

## 4. 备份与恢复原则

- 数据库与 Sun-Panel 持久化数据需要定期备份到 USB HDD；条件允许时再增加独立异地/网络副本。
- TF 不是备份。原始照片至少需要另一份独立副本；USB HDD 当前容量和健康状况需先核实。
- 数据库备份必须使用一致性备份方式；不能仅在数据库运行时直接复制 PostgreSQL 数据目录。
- 恢复前先校验备份、在独立目录提取与检查，保留原始归档；确认内容和版本后再导入正式服务目录。
- NAS 后续作为第二阶段设计，不改变第一阶段本地可运行原则。

## 5. Sun-Panel 原始备份与恢复状态

原始归档：`/root/app-data.tar.gz`（从 iMac 的 `~/Desktop/Panther-X2-Backup/app-data.tar.gz` 复制）。

- iMac 与 Panther 两端 SHA256 已核对一致：`e3040e7e22896081ee8c5d68ed775910e771f5b8f8d127fc61209693af98b7a2`。
- 归档只读目录清单已定位：
  - 配置：`root/docker_data/sun-panel/conf/conf.ini`
  - 数据库：`var/lib/docker/overlay2/ada57b6a912b89003c713771025ea090f1e0133884fc1964ea9263f78da3f029/diff/app/database/database.db`
  - 上传文件：同一 Overlay2 层的 `diff/app/uploads/`
- 上传目录包含多级日期目录和图标/图片文件；此前历史整理记录为 31 个文件，但本次归档的完整性与当前文件数仍需在设备上复核。
- 原始归档不得修改或删除。提取应使用独立暂存目录，不直接解压整个归档，不覆盖任何现有服务数据。
- 当前 NB #44 eMMC 系统已启动；当前 Docker 未安装/未运行。Sun-Panel 应用恢复与容器部署分开验收。
- TF 256GB 尚未完成设备核验/格式化/挂载。因此在 TF 准备好前，只能把恢复文件提取到明确标记的临时暂存目录，不应把 eMMC 临时目录误当作最终持久化位置。
- Sun-Panel 新容器正式部署前，需确认旧数据结构与目标镜像版本兼容；优先评估 V1 直接升级到 V2.0.2，只有直接升级不可行才评估 V1.8.1 过渡。旧版本号尚未证实。

## 6. 当前设备基线

截至 2026-12-13：
- NB #44 / Linux `6.1.194-legacy-rockchip64` 已写入 eMMC 并成功从 eMMC 启动。
- eMMC 根分区为 `/dev/mmcblk0p1`，约 29.1 GiB。
- 当前 eth0 已取得 LAN 地址 `192.168.9.6/24`，网关连通性已验证。
- USB HDD 为 TOSHIBA MQ01ABD050 500GB，当前 NTFS 分区；此前检查未挂载。
- Docker 尚未安装或运行。
- RGA 模块已加载并创建 V4L2 节点；真实图像运算尚未验证。
- TF 256GB 是计划新增设备，尚未提供实机识别结果。

## 7. 下一步

1. 先完成 Sun-Panel 归档完整性检查（gzip test、成员数量/大小清单）。
2. 在独立临时目录提取配置、SQLite 数据库和 uploads；校验 SQLite 与文件清单，不触碰原始归档。
3. 等 256GB TF 接入后，核对设备身份、容量、健康状态和文件系统，再建立最终持久化目录。
4. 将恢复数据迁入 TF 的 Sun-Panel 目录，确认权限与数据结构。
5. 再部署/启动独立 Sun-Panel 容器，验证登录、分组、卡片、图标/壁纸；通过后再确定正式服务切换。
6. 完成后备份恢复数据与 Compose 配置到 USB HDD。

## 8. 操作安全边界

本文件是架构决策与执行计划，不授权格式化 TF、写入 USB HDD、安装 Docker、启动/停止服务或覆盖现有数据。涉及设备写入和服务变更时，按步骤确认目标、影响范围和回退方式。
