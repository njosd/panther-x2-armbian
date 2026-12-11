# Panther X2 项目 C：Armbian 6.1.193 常驻系统与家庭照片中心平台

**状态：ACTIVE（2026-12-11 起）**

项目 C 是 Panther X2 后续唯一活跃项目。项目 A（最小系统/网络验证）与项目 B（历史 GMAC TX 专项调查）均已关闭并归档；其历史文档、构建产物和证据保留，不再作为执行路线。

## 当前基线

项目 C 从现有 NA 通用 Etcher 打包体系及 Linux 6.1.193 实机验证结果开始，不另建第二套打包器或并行 workflow。

- 仓库：`njosd/panther-x2-armbian`
- 当前主线：`main`
- 唯一 NA workflow：`.github/workflows/build-panther-x2-na.yml`
- 构建入口：`scripts/panther-x2-na/`
- Armbian Build Framework：`armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- Kernel：`unifreq/linux-6.1.y@0be2604739501bcf7f73769528fc0fcd4f499e71`
- 实际 kernel release：`6.1.193-g0be260473950-dirty`
- 成功 Actions run：`48721071146`
- Etcher artifact：`16490188893`（`panther-x2-linux-6.1.193-NA-Armbian-default-Etcher-PREPARE-ONLY`）
- 镜像 SHA-256：`de95bafa1b2b31f0caa7b4530809bfbec7f66d17e59ec200557164654e21dd8b`
- Artifact ZIP digest：`sha256:fbafa2026af057eba337fab867645cc5eba1c2e8ae82f0347c1d9fe9f399c939`
- Artifact 到期时间：2027-01-10（应在到期前另行归档/续存所需构建产物）

构建采用 Armbian Noble 标准 CLI 用户空间，保留原版默认 NetworkManager + Netplan、首次登录/首次运行流程和默认软件包行为；内核使用版本默认 ARM64 defconfig，仅保留为根文件系统挂载所需的 ext 文件系统配置，以及已审查的 NA 构建依赖修正。详细规则以 NA workflow、脚本及对应构建报告为准。

## 193 实机验证摘要

以下结果来自 2026-12-11 用户在 SU08G TF 启动 6.1.193 后提供的实机输出：

- [已验证] 成功启动 Linux 6.1.193、Armbian Noble CLI；根文件系统位于 TF。
- [已验证] 4 x Cortex-A55，最高 1.8GHz；RAM 约 3.83GiB。
- [已验证] 板载有线网卡实际接口名为 `end0`；驱动 `st_gmac`，RTL8211F 链路 1000Mb/s Full，DHCP 地址曾为 `192.168.9.125/24`，默认网关 `192.168.9.1`。
- [已验证] eMMC 与 TF 均被识别，eMMC 分区未挂载、未写入。
- [已验证] Panfrost/Mali-G52 驱动初始化，DRM render 节点存在；实际 GPU workload 未测。
- [已验证] Hantro VPU decoder/encoder 驱动注册，`/dev/video0` 与 `/dev/video1` 存在；实际编解码未测。
- [已验证] 当前镜像没有 NPU 设备节点、NPU 设备树节点、NPU 驱动或 RKNN Runtime；这仅表示当前镜像尚未提供 NPU 软件链，不代表 RK3566 硬件不支持 NPU。RKNN 驱动/runtime 作为后续专项工作。
- [已验证] Docker 未安装；内核启用了 namespaces、cgroups、cgroup v2、seccomp，OverlayFS/VETH/Bridge/NAT 模块文件及依赖索引存在。模块未加载验证，Docker Engine/Compose 尚未安装或运行。
- [待验证] eMMC/TF 持续读写性能、eMMC 健康寿命指标、VPU 实际编解码、GPU 实际 workload、持续负载温度与长期稳定性。

温度 25°C CPU / 26.1°C GPU 是当时空闲观测值，不代表持续负载温度。当前证据和边界见 `docs/reports/2026-12/PANTHER-X2-PROJECT-C-6.1.193-BASELINE-AND-HARDWARE-AUDIT-20261211.md`。

## 项目 C 当前任务顺序

1. **NA 镜像网络命名修订（脚本已修改，待构建/实机验证）：** 实机已确认 `ID_PATH=platform-fe010000.ethernet`。现有 NA 打包程序已加入仅匹配该路径的 systemd `.link` 规则，固定名称为 `eth0`；保留原版 NetworkManager、Netplan、DHCP 和 DTS，不重编内核、不新增 workflow。为避免仅因 `.link`/导出脚本变化而重新安装整套 Armbian 用户空间，NA workflow 已改为按 Armbian 源码版本复用 Noble CLI rootfs 缓存，并兼容恢复此前带旧缓存键的缓存；rootfs 导出脚本会在缓存缺失、损坏或缓存内容被重建时失败停止，不再静默执行完整用户空间重建。下一步运行唯一 NA workflow，复用 6.1.193 内核缓存并重新导出 rootfs、组装镜像，在 SU08G TF 验证 `eth0` 与 DHCP。详情见 `docs/reports/2026-12/PANTHER-X2-PROJECT-C-ETH0-NETWORK-NAME-20261211.md`。
2. **eMMC 116 系统只读盘点：** 识别现有 Armbian 6.1.116、Docker Engine/Compose、容器、镜像、卷、bind mounts、数据库和照片数据位置；不启动旧服务、不安装软件、不写 eMMC。
3. **制定迁移与回滚方案：** 明确系统分区替换边界、Docker 数据独立备份、备份校验、恢复顺序、启动链和失败回滚。不得假定 Docker 数据全部位于某一个目录。
4. **经单独授权后迁移：** 在备份和恢复演练方案通过、设备与分区再次核对、用户明确授权后，才将 193 安装到 eMMC。优先保护旧 Docker 程序配置和数据；未确认可恢复前不得覆盖旧系统。
5. **Docker / Immich 验证：** 在 eMMC 迁移安全门通过后，再安装/验证 Docker 与 Immich；NPU/RKNN 独立进行兼容性研究。
6. **存储与备份架构：** 评估 eMMC、TF、外部存储与 iMac 数据访问，形成可靠备份和恢复流程。

## 强制约束

- 当前阶段是架构研究与能力验证，不是部署阶段。
- 不安装软件、不修改内核/DTS/驱动/网络配置、不启停服务、不写 TF/eMMC，除非用户针对该操作明确授权。
- SN64G 64GB TF 参考卡保持原样，不得写入。
- SU08G 是当前测试 TF；eMMC 现有 6.1.116 和 Docker 程序/数据必须先盘点和保护。
- 不删除项目 A/B 历史文件，不重复已完成测试；只补充有明确目的的验证。
- 所有结论标记为已验证、静态审计、待验证或推测。
- 每个镜像只运行一个构建流程；保留单一 NA workflow 的分步构建、缓存恢复和单一 Etcher artifact 设计。

## 相关既有资料

- NA 构建流程：`scripts/panther-x2-na/`
- NA workflow：`.github/workflows/build-panther-x2-na.yml`
- NA 打包修正：`docs/reports/2026-12/PANTHER-X2-NA-PACKAGING-CORRECTION-20261210.md`
- Armbian 原版 rootfs 恢复：`docs/reports/2026-12/PANTHER-X2-NA-ARMBIAN-ROOTFS-RESTORATION-20261210.md`
- 项目 A 归档：`docs/reports/2026-11/PANTHER-X2-PROJECT-A-MASTER-ROADMAP-20261121.md`
- 项目 B 归档：`docs/reports/2026-11/PANTHER-X2-GMAC-TX-INVESTIGATION-STAGE-1-4-SUMMARY-20261120.md`
