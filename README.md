# Panther X2 Armbian / 项目 C

本仓库当前唯一活动主线为**项目 C：Armbian 6.1.193 常驻系统与家庭照片中心平台**。项目 A、项目 B 已关闭归档，历史资料完整保留。

## 项目状态

- [项目总索引](projects/README.md)
- [项目 C：当前唯一活动项目](projects/project-c/README.md)
- [项目 A：已关闭归档](projects/project-a/README.md)
- [项目 B：已关闭归档](projects/project-b/README.md)

## 项目 C 当前基线

- [6.1.193 构建基线与实机硬件核查报告](docs/reports/2026-12/PANTHER-X2-PROJECT-C-6.1.193-BASELINE-AND-HARDWARE-AUDIT-20261211.md)
- [Panther X2 硬件与启动设备基准（含 Linux/U-Boot MMC 编号、eMMC/TF 分区及 U-Boot ext4 读取实测）](docs/hardware/PANTHER-X2-HARDWARE-INVENTORY.md)
- 构建工作流：`.github/workflows/build-panther-x2-na.yml`
- 构建脚本：`scripts/panther-x2-na/`
- Armbian Build Framework：`armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel：`unifreq/linux-6.1.y@0be2604739501bcf7f73769528fc0fcd4f499e71`
- 实际 kernel release：`6.1.193-g0be260473950-dirty`
- 已成功构建 Actions run：`48721071146`
- 现有 Etcher 镜像 SHA-256：`de95bafa1b2b31f0caa7b4530809bfbec7f66d17e59ec200557164654e21dd8b`
- 当前实机验证介质：SU08G TF；eMMC 6.1.116 与 Docker 程序/数据尚未改动。

## 当前任务顺序

1. 在现有 NA rootfs 构建阶段加入 systemd `.link` 规则，将板载网卡命名为 `eth0`；不改内核/DTS，不改变 NetworkManager、Netplan 和 DHCP 默认行为。仍使用唯一 NA workflow，重新生成 6.1.193 Etcher 镜像并在 SU08G TF 验证。
2. 对 eMMC 现有 6.1.116 与 Docker 环境做只读盘点，明确 Compose、容器、镜像、named volumes、bind mounts、数据库、媒体文件及外部挂载位置。
3. 制定独立备份、校验、恢复演练和回滚方案。未确认完整可恢复前，不覆盖 eMMC。
4. 只有在迁移方案通过并获得用户对具体写入操作的单独明确授权后，才迁移 6.1.193 到 eMMC。
5. 再验证 Docker、Immich、存储、备份恢复及后续 RKNN/NPU 适配。

## 强制约束

- 复用现有 NA 打包程序，不复制出第二套打包器，不创建并行 workflow。
- 一个镜像只运行一个 Actions 构建流程；保留分步构建、缓存复用和单一 Etcher artifact。
- 当前阶段是研究和验证；未经明确授权，不安装软件、不启停服务、不修改系统配置、不写 TF/eMMC。
- SN64G 64GB TF 参考卡保持原样；SU08G 是当前测试卡。
- eMMC 旧系统、Docker 配置和数据必须优先保护；不能假定 Docker 数据全部位于 `/var/lib/docker`。
- 保留项目 A/B 的历史文档、证据和分支；归档不等于删除。
- 结论明确区分已验证、静态审计确认、待验证和推测。
