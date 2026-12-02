# Panther X2 Project-A 3E BL-01 自动启动缺陷与修正 — 2026-12-02

## 结论

**3E 镜像已完成实机内核启动，但自动进入 3E / BL-01 失败。根因已定位并提交源代码修正；修正版 initramfs 和新 3E 镜像尚未构建、尚未实机验证。**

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

