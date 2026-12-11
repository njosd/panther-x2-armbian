# Panther X2 硬件与启动设备基准

- 最近实机核验：2026-12-11
- 设备：Panther X2 / Rockchip RK3566 / 4 GiB LPDDR4
- 用途：长期保存板级硬件身份、Linux 与 U-Boot 设备编号映射、存储布局及已验证的启动读取能力。
- 证据原则：区分本次实机实测、历史实测和静态 DTS 结论；设备编号不得跨 Linux/U-Boot 直接套用。

## 1. SoC 与内存

| 项目 | 当前基准 | 证据状态 |
|---|---|---|
| SoC | Rockchip RK3566 | 实机启动识别 |
| CPU | 4 × Cortex-A55 | 6.1.193 实机识别 |
| RAM | 4 GiB LPDDR4 | 多次实机启动识别 |
| UART console | UART2 / ttyS2，1500000 baud，8N1 | 实机使用 |
| U-Boot proper | U-Boot 2017.09-armbian（JP-TvBox 启动链） | 历史 UART 实机记录；当前交互提示符已实机进入 |

## 2. 存储控制器与编号映射

### 2.1 Linux 设备编号（本机 6.1.193 实测）

| Linux MMC | 控制器地址 | 设备 | 识别信息 |
|---|---|---|---|
| `mmc0` / `/dev/mmcblk0` | `fe310000.mmc`（SDHCI） | eMMC | DF4032，CID `450100444634303332010f37d8066500` |
| `mmc1` / `/dev/mmcblk1` | `fe2b0000.mmc`（SDMMC0） | TF/SD | SU08G，CID `035344535530384780b16ad9b700c15f` |
| `mmc2` | `fe2c0000.mmc`（SDIO） | SDIO 接口 | 当前无块设备 |

### 2.2 U-Boot 设备编号（2026-12-11 实机 `mmc list`）

本次 U-Boot 原始输出：

```text
dwmmc@fe2b0000: 1 (SD)
dwmmc@fe2c0000: 2
sdhci@fe310000: 0
```

对应关系：

| U-Boot 设备 | 控制器地址 | 实际设备 | Linux 对应 |
|---|---|---|---|
| `mmc 0` | `sdhci@fe310000` | eMMC | `mmc0` |
| `mmc 1` | `dwmmc@fe2b0000` | SU08G TF/SD | `mmc1` |
| `mmc 2` | `dwmmc@fe2c0000` | SDIO | `mmc2` |

**重要：** 当前本机 Linux 与 U-Boot 的数字编号恰好对应，但这是本板当前固件/设备树组合的实测结果，不应把 Linux alias 规则当作 U-Boot 编号规则。需要引用启动脚本时，使用已实测的 U-Boot 编号：eMMC 为 `mmc 0`，TF 为 `mmc 1`。

## 3. eMMC 身份与分区

### 3.1 设备身份

- Linux 设备：`/dev/mmcblk0`
- 容量：约 29.1 GiB（标称 32 GB）
- 型号/名称：DF4032
- CID：`450100444634303332010f37d8066500`
- eMMC boot0 / boot1：各 4 MiB（历史及当前 Linux 识别记录）

### 3.2 GPT 分区（2026-12-11 Linux 与 U-Boot 双侧核验）

U-Boot `part list mmc 0`：

- Partition map：EFI/GPT
- p1 label：`primary`
- Start LBA：`0x00000800`（2048）
- End LBA：`0x03a3d7ff`
- Type GUID：`0fc63daf-8483-4772-8e79-3d69d8477de4`（Linux filesystem）
- Partition GUID：`5425cfb1-0fc4-44e8-b66c-15ee551dd137`

Linux 侧对应 `/dev/mmcblk0p1`，ext4，UUID：

`0fc24088-69bb-4b62-87a3-08c8d9f91fc2`

**布局说明：** 当前 eMMC user area 是一个 GPT Linux filesystem 分区；单分区布局已由实机确认，不应误判为安装异常。

## 4. TF 测试卡身份与分区

- 当前测试卡：SU08G，Linux `/dev/mmcblk1`，U-Boot `mmc 1`。
- 容量：Linux 约 7.4 GiB。
- CID：`035344535530384780b16ad9b700c15f`。

U-Boot `part list mmc 1`：

| 分区 | GPT label | Start LBA | End LBA | 用途 |
|---|---|---:|---:|---|
| p1 | `PANTHER_BOOT` | `0x8000`（32768） | `0x107fff`（1081343） | 启动文件，512 MiB ext4 |
| p2 | `PANTHER_ROOT` | `0x108000`（1081344） | `0xecdfde` | 根文件系统，约 6.9 GiB ext3 |

Linux 文件系统 UUID：
- TF p1：`830df2b9-9b3f-497b-ad1f-503fd6fe5939`
- TF p2：`188dbfad-8cf0-402f-a2cd-ee05bf83786a`

SN64G 旧对照 TF 与当前 SU08G 测试卡不同；不得混淆或对 SN64G 执行写入。

## 5. U-Boot 对 eMMC 的读取能力（2026-12-11 实机）

本次在 U-Boot `=>` 提示符执行：

```text
mmc dev 0
fstype mmc 0:1
ext4ls mmc 0:1 /
ext4ls mmc 0:1 /boot
```

实测结果：
- `mmc dev 0` 成功，显示 `mmc0(part 0) is current device`。
- `fstype mmc 0:1` 返回 `ext4`。
- `ext4ls mmc 0:1 /` 成功列出 eMMC Ubuntu 根文件系统目录。
- `ext4ls mmc 0:1 /boot` 成功，但目录仅有 `.` 和 `..`，即当时为空目录。

这证明当前 U-Boot proper 能初始化 eMMC 并直接读取 eMMC p1 的 ext4 文件系统；不证明内核、DTB、initrd 已部署在 eMMC，也不证明 eMMC 独立启动已经完成。

## 6. U-Boot 对 TF 启动分区的读取能力（2026-12-11 实机）

本次在 U-Boot `=>` 提示符执行：

```text
mmc dev 1
ext4ls mmc 1:1 /
ext4ls mmc 1:1 /dtb/rockchip
fatls mmc 1:1 /
```

实测结果：
- `mmc dev 1` 成功，当前设备为 TF。
- `ext4ls mmc 1:1 /` 成功列出 TF 启动分区内容。
- 根目录存在 `armbianEnv.txt`（260 bytes）、`boot.cmd`（603 bytes）、`boot.scr`（675 bytes）、`Image`（38,185,472 bytes）、`dtb/`、`BUILD-MANIFEST/` 等文件。
- `ext4ls mmc 1:1 /dtb/rockchip` 成功列出 `rk3566-panther-x2.dtb`（111,998 bytes）。
- `fatls mmc 1:1 /` 返回 `Unrecognized filesystem type`。这是预期结果：该分区已由 Linux/U-Boot 识别为 ext4，不是 FAT；应使用 `ext4ls`，不能把该提示误判为分区损坏。

这证明当前 U-Boot proper 能直接读取 TF 启动分区中的 6.1.193 内核与 Panther X2 DTB 文件。它与上一节 eMMC ext4 可读结果共同证明 U-Boot 能访问两种介质上的 ext4 分区；但不代表 eMMC 已部署启动文件或已实现独立启动。

## 7. 2026-12-11 6.1.193 当前启动现场（动态状态，非永久硬件属性）

当前 6.1.193 测试系统从 SU08G TF 启动：

- Running kernel：`6.1.193-g0be260473950-dirty`
- Linux root：`/dev/mmcblk1p2`（TF，ext3）
- Linux `/boot`：`/dev/mmcblk1p1`（TF，ext4）
- TF `/boot` 中存在 `Image`、`dtb/rockchip/rk3566-panther-x2.dtb`、`boot.cmd`、`boot.scr`、`armbianEnv.txt`。
- 当前 TF `boot.cmd` 使用 U-Boot `mmc 1:1` 加载 `/Image` 和 Panther X2 DTB；bootargs 将根分区指定为 `PARTLABEL=PANTHER_ROOT`。
- eMMC 根文件系统 UUID 为 `0fc24088-69bb-4b62-87a3-08c8d9f91fc2`；当前 eMMC `/boot` 为空。
- eMMC 根文件系统中存在 `/lib/modules/6.1.193-g0be260473950-dirty` 模块目录；但本次只读检查未发现 eMMC 上的 `Image`、DTB、initrd 或 `boot.scr`，dpkg 状态中也未发现对应的 Linux kernel image package。
- eMMC `/etc/fstab` 的 `/boot` 条目仍引用 TF p1 UUID `830df2b9-9b3f-497b-ad1f-503fd6fe5939`。

因此截至本次记录：eMMC 根文件系统存在且 U-Boot 可读取，但 6.1.193 启动文件/配置仍依赖 TF，**eMMC 独立启动尚未完成**。这属于当前安装/启动配置状态，不是 eMMC 控制器或 ext4 读取能力故障。

## 8. U-Boot 启动环境历史基线

以下环境值来自 2026-11-22 已归档 U-Boot 会话，不是 2026-12-11 本次重新采集；只有 U-Boot 环境发生变化时才需重新核验：

- `bootcmd=run distro_bootcmd;boot_fit;boot_android ${devtype} ${devnum};`
- `boot_targets=nvme mmc1 mmc0 usb0 pxe dhcp`
- `devtype=mmc`
- `devnum=1`
- `kernel_addr_r=0x00280000`
- `ramdisk_addr_r=0x0a200000`
- `fdt_addr_r=0x0a100000`

历史 U-Boot 版本记录：`U-Boot 2017.09-armbian (Nov 12 2023 - 15:05:14 +0000)`。

## 9. 后续引用规则

1. 查询 Linux 设备时使用 Linux 映射；编写 U-Boot 命令/脚本时使用 U-Boot 映射。
2. 当前实测 eMMC U-Boot 设备为 `mmc 0`，TF 为 `mmc 1`。无需每次重复执行 `mmc list`，除非更换 SPL/U-Boot、DTB、启动固件或设备连接状态发生变化。
3. 当前 eMMC p1 是 ext4 且 U-Boot 可读；无需重复验证 `fstype` / `ext4ls`，除非分区/文件系统被修改或更换。
4. 任何写入前仍须单独确认目标设备、分区、具体内容、风险及回滚方式。本文档记录事实，不构成写入授权。
5. SPL 启动源、U-Boot proper 来源、U-Boot MMC 设备枚举是不同层级；不要仅凭 `Trying to boot from MMCx` 推断 Linux MMC 编号或 proper 实际加载位置。
