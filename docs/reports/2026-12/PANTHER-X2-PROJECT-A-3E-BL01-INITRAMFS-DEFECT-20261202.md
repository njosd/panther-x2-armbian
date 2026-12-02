# Panther X2 Project-A 3E BL-01 自动启动缺陷与修正 — 2026-12-02

## 结论

**更新至 2026-12-02：3E 自动入口与 BL-01 已在 Panther X2 实机全部通过。** 本报告保留前期故障及修复过程；最终实机验收证据见文末“3E 自动入口修复后实机验收”。

本次失败不是 DDR、MMC 控制器、SU08G 卡或 Linux 设备编号问题，而是 initramfs 的 BusyBox applet 链接不完整。

## 本轮实机证据

- DDR 初始化日志识别 LPDDR4、双 CS、4 GiB；最终频率 1560 MHz，CS0/CS1 read/write training 均输出完整 min/mid/max/range 结果。
- U-Boot 从 TF 启动分区加载 Linux 6.18.63、G5-A2 DTB 和 G6-A RAM initramfs。
- Linux 正确识别 Panther X2、4 个 CPU、约 4 GiB RAM。
- Linux MMC 枚举结果：
  - `mmcblk0: mmc0:0001 DF4032 29.1 GiB`：内部 eMMC。
  - `mmcblk1: mmc1:e624 SU08G 7.40 GiB`：目标 SU08G TF。
  - `mmcblk1: p1 p2`：SU08G 两个分区均已识别。
- 因此本轮实际编号为 eMMC=`mmcblk0`、SU08G=`mmcblk1`，与 3E init 脚本按 MMC 产品名 SU08G 搜索设备的设计一致。
- Linux 执行 RAM initramfs 的 `/init`；自动流程未进入 3E_DATA 挂载及 `enter-3e.sh --baseline` 阶段。
- 日志没有显示 eMMC 或 TF 分区被挂载；没有证据表明本轮执行了持久化存储写入。

## 根因证据

下载并解包本轮使用的 G6-A 自动启动 initramfs artifact（Actions run `46808174535`，artifact `15570071510`）后，直接检查 cpio 内容：

- 存在 `bin/test -> busybox`。
- 不存在 `bin/[ -> busybox`。
- 实际 `/init` 在第 31、33、39、44、46、53、54 行等位置调用 `[ ... ]`。
- 因 `[` 命令链接缺失，所有相关条件判断报 `[: not found`；最终执行 fallback，输出“SU08G TF card was not identified”。

这条错误信息是脚本条件判断失败造成的假阴性，不是 MMC 枚举失败。BusyBox 的 `test` applet 已编入且有链接，故采用将脚本中的 `[ ... ]` 条件表达式改写为 POSIX `test ...` 的最小修复，不扩大 BusyBox applet 集合。

## 已提交的源代码修正

- 文件：`scripts/panther-x2-g6-a-initramfs/init`
- 分支：`project-a-g6-a-initramfs-ip-tool`
- 修正提交：`1c0cab5cce1c548faec59de594f749799bc21ed1`
- 变更：把所有 `[ ... ]` 条件判断改为已存在的 `test ...` applet；不改变 TF 按型号识别逻辑、设备挂载目标、3E 自动进入路径、网络设置或测试流量行为。
- 本次未修改 Kernel、DTB、U-Boot、DDR 参数或 G5-A2 PHYCR2 补丁。

## 下一步门槛

1. 对修正后的 initramfs 执行 ARM64 BusyBox ash 语法检查，并增加构建检查，确保源脚本不再依赖未链接的 `[` 命令。
2. 重新构建 G6-A initramfs PREPARE-ONLY artifact，校验 cpio 中 `/init` 与源文件逐字节一致、`test` 链接存在、脚本不再调用 `[`。
3. 以新 initramfs artifact 重新打包完整 SU08G 3E PREPARE-ONLY 镜像；原 artifact 不得覆盖或冒充修正版。
4. 完成镜像静态校验后，再单独进行 SU08G 实机启动验证。自动进入 3E 并完成 BL-01 后，才可记录链路/EEE 基线。

## 严格边界

- 本次 3E 实机启动证明 Kernel/DTB/initramfs 能运行，不证明 3E 自动启动通过。
- BL-01 尚未执行完成；eth0 UP、RTL8211F attach、1Gbps/Full、EEE enabled-active 均未在本次自动流程中验证。
- 没有 DHCP、ARP、IP 地址配置或测试帧发送。
- 没有挂载或写入 eMMC；SN64G 不在操作范围。
- 原 3E artifact `15571426348` 保留为失败候选，不应再次用于自动 BL-01 验收。



## 2026-12-02 修正版 G6-A initramfs 构建与独立审计

### 构建来源

- G6-A workflow run：`46814038253`，结论 SUCCESS。
- G6-A workflow commit：`a7545f9e70f10ace79cd1f86c94f5dddae4c333f`。
- Artifact ID：`15573325915`；artifact 名称：`panther-x2-g6-a-initramfs-ip-PREPARE-ONLY`。
- Artifact ZIP SHA256：`f69bcf2317e5e8f61e1963d576ed181a833a4e3fe8f08efb50348fc6c7b2b90f`。
- `uInitrd` SHA256：`96407a4dd9dccf7683740a2538d30e0804e6d10bef0048155f70fdd3655bacde`。
- `initramfs.cpio.gz` SHA256：`8b218c7ea5b915ea243404b74fb952ad1e31cbd479778f1094db79237a0775da`。

### 下载后独立核验

- Artifact ZIP 内 8 项文件均通过 `SHA256SUMS`。
- Manifest 字段格式已纠正，包含 `busybox_test_applet=enabled_and_linked`、`busybox_ip_link=built_and_read_only_smoke_tested`。
- cpio 内 `init` 与仓库源文件逐字节一致；`bin/test` 为指向 `busybox` 的符号链接；`bin/[ ` 不存在；`/init` 不再含 `[ ` 条件依赖。
- BusyBox 1.37.0 为静态 ARM64 构建；applet 清单含 `ash`、`ip`、`sleep`、`test`。
- 以上是构建工件与内容审计，不是 Panther 实机验证。

### 完整 3E 重新打包

- `.github/workflows/build-panther-x2-3e-package.yml` 已更新，改用 G6-A run `46814038253` / artifact `15573325915`，并记录 commit、artifact ZIP SHA256 和实际 uInitrd SHA256。
- 增加 cpio 内容门禁：要求 `/init` 与源码一致、`bin/test` 确为 BusyBox 符号链接、`[` 链接不存在。
- 更新提交：`eef0bd48c9fd741b44ed1b6b14e45cf7884647c8`。
- 新完整 3E package run：`46815847577`，截至本报告更新时仍排队/等待执行；较早的过渡 run `46815788669` 使用同一新 initramfs，但早于最后一轮门禁强化，不作为最终候选。

### 当前状态与边界

- 修正版 G6-A initramfs：构建 SUCCESS，下载后独立核验 PASS。
- 完整 3E SU08G 镜像：尚未完成最终构建与独立镜像审计。
- Panther 实机 BL-01：NOT TESTED；不得声称自动启动、链路或 EEE 基线通过。
- 没有烧录 TF、没有访问或写入 eMMC、没有硬件启动。
- 没有发包、DHCP、ARP 或 IP 配置；旧失败 artifact `15571426348` 不得复用。


## 2026-12-02 完整 3E SU08G PREPARE-ONLY 镜像构建与下载后审计

### 最终构建

- 最终 workflow run：[`46817584881`](https://github.com/njosd/panther-x2-armbian/actions/runs/46817584881)，run #41，commit `f8bc9c0860aaa55bf703b83b3ad00ba31c33387e`，结论 SUCCESS。
- 过渡 run #40（`46817509914` / commit `2baf2c417f393a70cd1239744ced5f5c851e6e59`）因 Git blob 哈希分隔符错误失败，不作为产物来源。
- 最终 artifact：`panther-x2-project-a-3e-SU08G-PREPARE-ONLY`，artifact ID `15573454578`，大小 77,831,030 bytes。
- GitHub artifact ZIP SHA256：`75c8a726493e84c41005885f199047cf4aa4335680634064ebcaf2509adb0cb8`；下载后独立计算完全一致。

### 下载后独立审计

- ZIP 内全部 9 项文件通过 `SHA256SUMS`。
- gzip stream 完整性检查通过；解压原始镜像大小 `7,948,206,080` bytes，独立 SHA256 为 `746978036ef186a501cd099de624a681bb636d62787626b9afb276f9f7d43041`，与工件内 raw hash 记录一致。
- 压缩镜像 SHA256：`ce29d04b18be7aa48f7567bda978709db0d0bfabf7d8827138ff7437cd823b78`。
- GPT 结构独立解析通过：总计 15,523,840 个 512-byte sectors；PANTHER_BOOT LBA 32768–1081343（512 MiB）；3E_DATA LBA 1114112–15523806。
- 两个分区的 ext4 magic 与卷标正确；构建 workflow 对两个分区执行只读 `e2fsck -fn`，均通过。GPT 工具提示分区 2 末端未落在 2048-sector 边界，这是因分区延伸至 GPT 最后可用 LBA；GPT 校验无错误，尾部保留 32 MiB，提示仅涉及部分磁盘加密工具，不影响本测试镜像用途。
- 构建 workflow 以只读方式挂载镜像分区，确认 `Image`、`kernel.config`、`uInitrd`、`boot.scr`、`boot.cmd`、`dtb/rockchip/rk3566-panther-x2.dtb` 和 `TEST-INFO.txt` 均存在，并对关键启动文件与构建来源执行逐字节比对；同时校验 3E_DATA 内容清单及工具库存。
- 3E_DATA 可用空间：`6,560,702,464` bytes（约 6.11 GiB），超过 4 GiB 证据空间要求。

### 关键构建来源与内容

- Kernel：Linux `6.18.63`，源码 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`；Image SHA256 `1aaae7756db1c2ae821c2cfcdab524b03c31e5db3c9a6ab09100730f63351696`；kernel.config SHA256 `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`。
- G5-A2 Kernel artifact 来源 run `46799140824`；G5-A2 独立审核 Panther DTB 来源 run `46395415951`，DTB SHA256 `5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0`。
- G6-A RAM initramfs 来源 run `46814038253` / artifact `15573325915`；uInitrd SHA256 `96407a4dd9dccf7683740a2538d30e0804e6d10bef0048155f70fdd3655bacde`。精确 /init Git blob SHA 校验已通过。
- 内核构建包括 RTL8211F PHYCR2 readback diagnostic 与 generic PHY runtime-PM enabled guard；两项均为 compiled-only，尚未实机验证。
- Green-path 网络组件及所需非网络组件按本次 3E 测试设计启用；Wi-Fi/蓝牙不在本测试范围。没有 DHCP、ARP、IP 配置或测试帧发送。

### 当前最终状态与下一步

- 3E 完整 SU08G 镜像：CI 构建 SUCCESS；下载后 ZIP、文件哈希、压缩流、raw 镜像、GPT、ext4 和启动文件静态审计 PASS。
- 可进入下一步：用户将该 PREPARE-ONLY 镜像写入专用 SU08G TF 并在 Panther X2 实机启动；写卡和启动由用户执行，本次没有代为操作。
- 实机 BL-01 尚未验证。只有用户完成启动并提供 UART/屏幕日志后，才能判断 SU08G 自动识别、3E_DATA 挂载、eth0/PHY/1000Mbps-Full/EEE 基线是否通过。
- 本次未访问 Panther X2、未写入任何实体 TF、未访问或修改 eMMC；SN64G 不在操作范围。


## 2026-12-02 3E 自动入口修复后实机验收 — PASS

### 实机结论

用户在 Panther X2 + SU08G TF 上启动修正版 3E 包。自动启动链成功完成：G6-A initramfs 识别 SU08G、挂载 3E_DATA、定位 ARM64 dynamic loader、进入 ARM64 工具根文件系统，并自动运行 BL-01。日志最终明确输出：

```
3E_BL01_RESULT=PASS
3E_BL01_TEST_FRAMES=NONE
3E_BL01_IP_CONFIGURATION=NONE
3E_BL01_DHCP_ARP=NONE
3E_BL01_EEE_TARGET=enabled-active
```

### 入口链证据

- Kernel：Linux 6.18.63+，Panther X2 machine model；4 个 Cortex-A55 全部启动，识别 4 GiB RAM。
- DDR：LPDDR4，双 CS，最终频率 1560 MHz；CS0/CS1 read/write training 与 CA training 均输出完整结果。
- 存储枚举：`mmcblk0` 为 DF4032 eMMC（29.1 GiB）；`mmcblk1` 为 SU08G TF（7.40 GiB）。
- 自动脚本识别 SU08G 为 `mmcblk1`，目标数据分区为 `/dev/mmcblk1p2`。
- EXT4 成功以 RW 挂载 3E_DATA：UUID `33303a00-d504-4ca2-b503-2ed5b89eaadb`。
- ARM64 dynamic loader 成功定位：`/lib/ld-linux-aarch64.so.1`；ARM64 工具环境启动并自动执行 BL-01。
- 之前的 BusyBox `[` 缺失问题与 loader 路径问题均已不再阻断入口。

### BL-01 四项实机验收

| 检查项 | 实机证据 | 结果 |
|---|---|---|
| eth0 administrative UP | `eth0 administrative UP: PASS`；最终 flags 含 `UP,LOWER_UP` | PASS |
| RTL8211F association | `/sys/class/net/eth0/phydev` 指向 `stmmac-0:00`；PHY ID `0x001cc916`；driver `RTL8211F Gigabit Ethernet` | PASS |
| Link | 内核报告 `Link is Up - 1Gbps/Full`；ethtool: `Speed: 1000Mb/s`, `Duplex: Full`, `Link detected: yes` | PASS |
| EEE baseline | ethtool: `EEE status: enabled - active`；本地及对端均广告 100/1000baseT Full EEE | PASS |

最终接口状态为 `<BROADCAST,MULTICAST,UP,LOWER_UP>`，`state UP`。BL-01 目标全部通过。

### 严格边界与未验证项目

- 本次只执行 interface UP、PHY 关联/身份、链路协商及 EEE baseline。
- 未配置 IP 地址；未执行 DHCP、ARP；未发送测试帧。
- 未执行 EEE disable/off 对照测试。
- 该结果不证明 TX/RX 数据路径、DMA ring 的持续运行、单帧发送到对端或端到端网络连通性；这些仍按原 G6/G7/ABCD 计划另行准入。
- eMMC 被枚举，但脚本明确声明 never mounted；日志显示只将 SU08G 的 `/dev/mmcblk1p2` 挂载到 3E_DATA。当前提供日志没有 eMMC 挂载或写入证据。此结论限定为本次日志范围。
- SN64G 未参与。

### 阶段状态

- 3E 自动启动链：**实机 PASS**。
- BL-01：**实机 PASS（四项全部通过）**。
- G5-A2 Green path 的 GMAC/MDIO/RTL8211F 从 probe 继续到 interface open、carrier/link negotiation 的验证已完成。
- EEE baseline 为 enabled-active；EEE off 对照仍未执行。
- 本报告此前各节记录的失败现象与“尚未测试”结论均为当时状态；本节是 2026-12-02 后续实机结果，优先作为最新状态依据。
