# 阶段性报告索引

测试/调查报告按 YYYY-MM/ 归档。长期有效的技术结论应回写对应主题文档；报告保留当时的环境、证据和结论。

## 2026-11

- [Panther X2 eMMC U-Boot 与 Vendor Storage 审计](2026-11/EMMC-UBOOT-VENDOR-STORAGE-AUDIT.md)：记录 eMMC BOOT/ROOTFS 只读检查、原始用户区 LBA 64/16384 与 Ophub U-Boot 二进制逐字节匹配、idbloader 内部 E25/RK3568 FDT 与旧 UART 的强指纹吻合、Vendor Storage LAN_MAC 条目结构及待验证的实际启动与 MAC 读取路径；MAC 和 UUID 已脱敏。
- [Panther X2 TF 启动故障调查](2026-11/TF-BOOT-FAILURE-INVESTIGATION.md)：汇总 6.12.81 实机 MMC 枚举后 EXT4/JBD2 I/O 错误的已知证据和未证明问题。
- [6.12.81 STMMAC 实验补丁 v2 静态审计](2026-11/61281-RTL8211F-DMA-WORKAROUND-PATCH-V2-REVIEW-20261118.md)：记录 PHYCR2 注入与 DMA 延时的代码位置、Panther X2 ethernet0 限定条件、接口核对结果及尚未完成的补丁应用/编译/实机验证。

## 2026-12

- [N87 Debian 诊断用户空间过渡（2026-12-06；CI Run 47606277384 成功，Artifact 15968878621）](2026-12/PANTHER-X2-PROJECT-A-N87-READY-WAIT-PACKAGE-20261206.md)：BusyBox 限定为 RAM 引导/救援层，Debian Bookworm ARM64 使用 util-linux 管理 /run、/tmp；记录最新实机启动中 nosuid 导致诊断入口未执行，以及后续 CI/实机验收边界。

- [N87 READY/WAIT 基线包（2026-12-06）](2026-12/PANTHER-X2-PROJECT-A-N87-READY-WAIT-PACKAGE-20261206.md)：从 BL-2 分支建立独立 N87 基线，自动启动到只读 READY/WAIT；3E_DATA 以 `ro,noload` 挂载，不改网络状态、不执行 one-shot、不发帧；PREPARE-ONLY CI run 47601688653（已成功，Artifact ID 15967885180）。


N87 follow-up correction (2026-12-06): startup log review found BusyBox mount --bind incompatibility in 3E entry. Replaced bind mounts with direct devtmpfs/proc/sysfs and RAM tmpfs mounts inside chroot. N87 now requests eth0 administrative UP solely for carrier/link observation; no IP/DHCP/ARP/test frame, EEE/PHY/MMIO write, or one-shot probe. This package revision passed corrected CI run 47604530720 (commit 31bfab002bafe8b656c4a99dbaa52e3597ad3d3c; artifact 15969120913; ZIP SHA256 4f98a8a5a26073a88f9f7f7f59d4bcb41fd2756bc6d84f57499fe6e36e78382e). No hardware boot yet; eth0 carrier and successful 3E interactive entry remain unverified.
