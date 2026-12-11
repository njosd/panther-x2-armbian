# Panther X2 项目 C：Linux 6.1.193 构建基线与实机硬件核查

- 日期：2026-12-11
- 状态：**NA IMAGE BUILD PASS / TF HARDWARE BOOT PASS / BASELINE FROZEN**
- 设备：Panther X2 / RK3566 / 4GB RAM
- 当前介质：SU08G TF 启动；eMMC 保留旧系统，未写入
- 本报告是用户实机输出与 GitHub Actions 构建记录的汇总，不授权任何新设备操作。

## 1. 构建来源与产物

| 项目 | 记录 |
|---|---|
| Repository | `njosd/panther-x2-armbian` |
| NA workflow | `.github/workflows/build-panther-x2-na.yml` |
| Actions run | `48721071146` |
| Run head commit | `887d3d8861363f6ff375634292dc04ffbe2c2cf9` |
| Artifact ID | `16490188893` |
| Artifact name | `panther-x2-linux-6.1.193-NA-Armbian-default-Etcher-PREPARE-ONLY` |
| Artifact size | 1,084,678,951 bytes |
| Artifact expiry | 2027-01-10 |
| Etcher image SHA-256 | `de95bafa1b2b31f0caa7b4530809bfbec7f66d17e59ec200557164654e21dd8b` |
| Artifact ZIP digest | `sha256:fbafa2026af057eba337fab867645cc5eba1c2e8ae82f0347c1d9fe9f399c939` |
| Kernel source | `unifreq/linux-6.1.y@0be2604739501bcf7f73769528fc0fcd4f499e71` |
| Kernel release | `6.1.193-g0be260473950-dirty` |
| Armbian source | `armbian/build@3f3849bf50bfadff94d0d488eb968bdaf970dc72` |
| Armbian userspace | Noble ARM64 standard CLI |

Actions run 所有步骤成功，包括完整 Armbian rootfs 构建、精确内核 payload 复用/构建、独立 GPT/文件系统/镜像组装及单一 Etcher artifact 上传。Artifact 为 PREPARE-ONLY 构建产物；实际 TF 启动是之后由用户完成的独立实机验证。

NA 设计保留 Armbian 默认 NetworkManager + Netplan、默认 CLI 软件包、first-login/first-run、默认服务和维护工具；没有用 Debian slim 替代，也没有为了本机未使用而删除无线、蓝牙或其他硬件驱动。内核配置沿用目标版本默认 ARM64 defconfig；NA 对 MHI/NSS 的修正只将缺失的可选外部 QSDK NSS provider 改为显式 opt-in，不删除 MHI 硬件驱动。

## 2. 6.1.193 实机启动与基础系统

**已验证：**
- SU08G TF 启动成功。
- 系统显示 Armbian Noble CLI。
- `uname -r`：`6.1.193-g0be260473950-dirty`。
- 根文件系统来自 TF；eMMC 分区未挂载。
- AArch64，4 x Cortex-A55，全部 online。
- CPU 频率范围 408MHz–1.8GHz，governor `ondemand`。
- `MemTotal=4,014,716 kB`，约 3.83GiB；空闲时可用内存约 3.6GiB。
- 无 swap。
- 当时空闲温度：CPU 25°C、GPU 26.1°C；未做持续压力温度测试。

## 3. 有线网络

**已验证：**
- Panther X2 板载有线网卡当前 Linux 接口名为 `end0`，不是 `eth0`。
- udev/systemd predictable naming 依据设备树 `ethernet0` alias 与 `99-default.link` 选择 `end0`。
- 驱动：`st_gmac`；平台设备：`fe010000.ethernet`。
- PHY：RTL8211F，PHY address 0。
- 1000Mb/s Full Duplex，autonegotiation on，carrier/link detected。
- DHCP IPv4：`192.168.9.125/24`；默认网关：`192.168.9.1`。
- 快照中 TX errors/carrier/collisions 为 0；RX errors 为 0，RX dropped 66。该单次快照不足以判断丢包原因。

**项目 C 决策：** 正式镜像接口名统一为 `eth0`。应通过 systemd `.link` 文件在 NA rootfs 构建阶段适配；不改内核、不改 DTS、不修改原版 NetworkManager/Netplan/DHCP 逻辑。修改后必须重新生成 Etcher 镜像并在 SU08G 上验证接口名、链路和 DHCP。

## 4. 存储识别

**已验证：**
- 当前运行时识别到 eMMC 与 SU08G TF 两个块设备及其分区。
- TF 当前包含 PANTHER_BOOT（512MiB ext4）和 PANTHER_ROOT（约 6.9GiB ext3）。
- eMMC 当前可见 BOOT（约 255MiB ext4）和 ROOTFS（约 28.9GiB ext4）分区；在 193 TF 启动会话中未挂载、未写入。
- eMMC boot0/boot1 各 4MiB，当前只读状态。

**用户提供的旧系统信息：** eMMC 原先运行 Armbian 6.1.116，并保留 Docker 程序和数据。该 Docker 数据的具体目录、容器、卷、数据库状态和备份可恢复性尚未重新盘点，不应推断其全部位于 rootfs 或某个单一目录。

**未验证：** eMMC 健康寿命、CID 运行时完整读回、TF/eMMC 吞吐和随机 I/O 性能、长时间负载可靠性。

## 5. GPU / VPU / NPU

### GPU
- [已验证] `/dev/dri/card0` 与 `/dev/dri/renderD128` 存在。
- [已验证] Panfrost 初始化 Mali-G52，devfreq 目录存在。
- [待验证] OpenGL/compute/container workload；headless 环境的 VOP 显示错误不等同于 Panfrost 初始化失败。

### VPU
- [已验证] Hantro VPU decoder/encoder 驱动注册；`/dev/video0` 为 decoder，`/dev/video1` 为 encoder。
- [待验证] V4L2 格式枚举和真实视频编解码；当前未安装额外测试工具。

### NPU
- [已验证] 当前 193 系统没有 `/dev/rknpu*`、NPU platform device/driver、RKNN library 或设备树 NPU compatible 节点。
- [已验证] 内核启用了通用 IOMMU 与 Rockchip IOMMU；当前观察到的两个 IOMMU 实例 `fdea0800`、`fdee0800` 与 VPU decoder/encoder 地址对应，不能当作 NPU 识别证据。
- [结论边界] 这证明当前镜像尚未启用可用 RKNN 软件链，不证明 RK3566 NPU 硬件不支持。驱动、RKNN Runtime 与 Immich RKNN 后端列入后续兼容性研究；不在本阶段安装。

## 6. Docker 容器基础条件

**已验证：**
- Docker CLI、Engine service、Compose plugin 当前均未安装。
- 内核配置启用 namespaces（UTS/IPC/PID/USER/NET）、cgroups、memory cgroup、cpuset、cgroup BPF、seccomp。
- cgroup v2 已挂载于 `/sys/fs/cgroup`。
- `overlay`、`veth`、`bridge`、`br_netfilter`、`nf_nat`、`iptable_nat` 模块文件存在，`modinfo` 可读取，`modules.dep` 有依赖条目。
- 这些模块尚未执行加载或运行时验证；Docker daemon 未安装/启动。

**判断：** 内核容器基础条件较完整，当前没有证据要求重新编译内核；实际 Docker 安装和容器运行仍属后续验证。

## 7. 当前风险与未闭合项

1. `end0` 改名 `eth0` 需要更新 NA rootfs 并重新打包/实机验证。
2. eMMC 116 与 Docker 数据尚未盘点；不得直接刷写 193。
3. Docker/Compose 尚未安装；实际容器网络、OverlayFS mount、镜像存储和 ARM64 服务镜像仍待验证。
4. 4GB RAM 低于 Immich 官方通常建议的资源配置，需要规划 ML 任务和批量导入负载；不能假设 NPU 会解决 RAM 压力。
5. GPU/VPU workload、eMMC/TF 性能、持续温度/稳定性尚未验证。
6. NPU/RKNN 是后续独立软件适配任务。

## 8. 安全与迁移原则

- 先只读盘点 eMMC 116：系统身份、Docker 版本、Compose 文件、容器列表、镜像、named volumes、bind mounts、数据库、媒体数据、systemd 服务和启动依赖。
- 对 Docker 数据分别确定程序配置、数据库、上传媒体、缓存、模型和外部挂载位置；不假设所有数据都在 `/var/lib/docker`。
- 制定独立备份和校验方案，明确哪些数据在 eMMC 上、哪些在外部存储。
- 需要保留旧 116 的可恢复能力；在完整备份、校验和回滚计划通过前不覆盖 eMMC。
- eMMC 写入前重新核对目标设备、分区、启动链和影响范围，并由用户单独明确授权。
- 迁移后逐项验证 193 启动、`eth0`、DHCP、Docker 容器、数据库和数据可读性；不以系统能启动作为数据迁移成功。

## 9. 下一阶段

项目 C 第一项任务是对现有 NA workflow 做 `eth0` 命名适配，仍使用同一个 workflow 和同一个镜像并发组；之后重新构建 6.1.193，并在 SU08G TF 上完成网络名称/DHCP 验证。完成后再进行 eMMC 116/Docker 的只读盘点与迁移规划。

本报告不授权安装 Docker、修改当前运行系统、写入 TF/eMMC 或启动 eMMC 上的新系统。
