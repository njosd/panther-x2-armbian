# Panther X2 Project-A 3E BL-01 自动启动缺陷与修正 — 2026-12-02

## 结论

**3E 镜像已完成实机内核启动，但自动进入 3E / BL-01 失败。根因已定位；修正版 G6-A initramfs 已成功构建并通过下载后独立内容/哈希核验。新完整 3E 镜像正在重新构建，尚未实机验证。**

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
