# Panther X2 NB #42：Linux 6.1.194 eMMC 启动与基础系统验收

- 日期：2026-12-12
- 状态：**CI BUILD PASS / ETCHER IMAGE WRITE PASS / eMMC BOOT PASS / BASIC NETWORK PASS**
- 设备：Panther X2（RK3566）
- 本记录依据 GitHub Actions 构建结果及用户提供的实机只读输出。
- 本报告只记录已发生的构建和启动结果，不授权后续安装软件、修改配置、驱动或服务。

## 1. 构建来源与产物

| 项目 | 记录 |
|---|---|
| Repository | `njosd/panther-x2-armbian` |
| Workflow | NB 独立 Armbian-native workflow |
| Actions run | [`48975274782`](https://github.com/njosd/panther-x2-armbian/actions/runs/48975274782) |
| Run head commit | `b2ff34a5b064f920813abe758a6f0c546296e65e` |
| Kernel source | `https://github.com/unifreq/linux-6.1.y` |
| Kernel source commit | `617de09a01778f2dd32faab2a3dc2630bded7eeb` |
| Kernel release | `6.1.194` |
| Armbian framework commit | `3f3849bf50bfadff94d0d488eb968bdaf970dc72` |
| OS release | Ubuntu Noble 24.04 |
| DTS selection | `kernel_default` |
| U-Boot selection | `jp_tvbox` |
| Main image artifact ID | `16620510725` |
| Main artifact name | [`panther-x2-nb-6.1.194-kernel_default-jp_tvbox`](https://github.com/njosd/panther-x2-armbian/actions/runs/48975274782/artifacts/16620510725) |
| Main artifact size | approximately 600.5 MiB |
| Image file | `Armbian-unofficial_26.11.0-trunk_Panther-x2_noble_legacy_6.1.194.img.xz` |
| Debian packages artifact ID | `16620455883` |
| Audit report artifact ID | `16620635404` |

构建耗时约 70 分 44 秒。构建、镜像压缩、Artifact 上传、Debian packages 和 audit report 均成功。APT 依赖安装首先使用 Azure Ubuntu archive 镜像并成功；镜像容错逻辑保留官方签名和校验流程。

已纳入构建的 `0001-disable-vendor-pcie-mhi.patch` 成功应用，MODPOST 成功。Panther X2 板载以太网的 systemd `.link` extension 已进入最终 rootfs。

主镜像 Artifact 提供压缩 Etcher 镜像、校验文件、说明和 `BUILD-MANIFEST.txt`。首次刷写使用该 `.img.xz` 即可；本次没有要求在系统内另行安装本次生成的 Debian packages。

## 2. 实机安装与启动

**已验证：**

- Etcher 成功识别并写入 NB #42 主镜像。
- 镜像已写入 eMMC，Panther X2 从 eMMC 成功启动。
- Linux kernel release：`6.1.194-legacy-rockchip64`。
- 系统识别为 Armbian Panther X2，Ubuntu Noble 24.04 用户空间。
- `/etc/armbian-release` 报告：`BOARD=panther-x2`、`BOARDFAMILY=rk35xx`、`BOOT_SOC=rk3566`、`BRANCH=legacy`。
- eMMC 根分区为 ext4，容量约 29.1G，已挂载为系统根目录。
- 系统识别约 3.8GiB 可用物理内存总量；空闲快照中约 3.5GiB available。
- Armbian zram swap 约 1.9GiB，快照中未使用。

以上证明该镜像已完成实际 eMMC 启动；不等同于长期稳定性、存储寿命或数据恢复能力验收。

## 3. 有线网络

**已验证：**

- 板载有线接口名称为 `eth0`，对应本机板载以太网设备。
- 接口状态为 UP，物理链路为 LOWER_UP。
- DHCPv4 成功，取得局域网 IPv4 地址。
- IPv4 默认路由经由家庭 LAN 网关建立。
- 本报告不记录 DHCP 地址、网关地址、MAC 地址或 IPv6 前缀。

**未验证：**

- 实际协商速率与双工状态（本次提供的输出未包含可确认速率的证据）。
- IPv6 完整地址、默认路由及 DNS 状态（原始输出不完整，不能据此下结论）。
- 持续吞吐、双向压力和长期链路稳定性；本次未进行吞吐或压力测试。

## 4. 其他网络接口观察

- [已观察] 系统还出现 `wlan0`，当前状态 DOWN、无地址。
- [未验证] `wlan0` 对应的实际设备、驱动、设备树来源及其是否属于板载硬件。
- 不因接口名存在就断言设备具有板载 Wi-Fi；本次未执行禁用、卸载或配置修改。

## 5. 存储状态

**已验证：**

- eMMC 块设备被系统识别。
- 约 29.1G ext4 根分区已挂载为 `/`。
- 系统能够从 eMMC 完成启动并进入正常用户空间。

**未验证：**

- eMMC 健康寿命指标、持续读写性能、掉电行为及长期可靠性。
- TF、USB 设备枚举及读写性能。
- 备份完整性、恢复演练和旧系统数据迁移结果。

本次启动结果不能证明此前系统/容器数据已迁移或可恢复；相关数据状态必须以独立备份和恢复验证为准。

## 6. 当前结论分级

### 已验证

1. NB #42 / Linux 6.1.194 Armbian 镜像构建成功。
2. Etcher 镜像可识别并成功写入 eMMC。
3. Panther X2 从 eMMC 启动 Linux 6.1.194 成功。
4. Armbian 正确识别 Panther X2 板型及 RK3566 SoC 标识。
5. eMMC ext4 根分区成功挂载。
6. 约 4GB RAM 被系统识别。
7. 板载以太网接口命名为 `eth0`，链路 UP，DHCPv4 和 IPv4 默认路由成功。

### 待验证

- CPU 型号/核心数/频率的本轮实机枚举记录。
- NPU 设备树节点、驱动绑定、设备节点、RKNN Runtime 和实际模型执行能力。
- GPU/VPU 实际 workload。
- `wlan0` 的设备归属。
- 以太网协商速率、IPv6 完整状态、吞吐和长期稳定性。
- TF/USB 枚举、存储性能、eMMC 健康信息、温度与功耗。
- Docker、Immich、数据库、媒体存储、备份与恢复；本次没有安装或运行 Docker/Immich。

## 7. 后续工作边界

下一步适合进行一轮精简的只读硬件枚举，集中核实 CPU、NPU 设备树/驱动/设备节点、MMC/USB、网卡驱动与速率，以及 `wlan0` 的 sysfs 归属。不要重复已通过的基础启动、`ip -br`、`lsblk` 和内存识别检查。

在架构评估完成前：
- 不安装 Docker、Immich、RKNN Runtime 或其他软件。
- 不修改内核、DTS、驱动、网络配置或系统服务。
- 不进行未经要求的吞吐/压力测试。
- 不采购新主机或存储硬件。
- 所有后续结论继续区分已验证、未验证和推测。

