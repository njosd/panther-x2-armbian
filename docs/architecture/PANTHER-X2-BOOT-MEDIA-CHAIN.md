# Panther X2 启动介质链路基准

更新时间：2026-12-14（根据既有 UART、SRAM、eMMC 备份记录复核修订）

## 结论

**当前 Panther X2 已验证的启动模式是 eMMC 引导前级 + TF 承载后续 U-Boot/Linux 的混合启动。** TF 上确实承载完整 Linux 启动文件和根文件系统，但现有记录不证明在 eMMC 保持原状时，BootROM 能完全独立从 TF 冷启动。

本机已有直接的 BootROM source SRAM 读数 `0xFDCC0010 = 0x00000002`，Rockchip U-Boot 定义 source ID 2 为 eMMC。结合 eMMC user area LBA64 的 RKNS IDB、eMMC boot0/boot1 全零、SPL 与 U-Boot proper 日志，当前不再只是“eMMC 优先”的推断。

## 一、直接证据

### 1. BootROM 来源：eMMC（实机只读 SRAM 记录）

2026-11-18 在 U-Boot proper 暂停现场读取：
```text
=> md.l 0xfdcc0010 4
fdcc0010: 00000002 00000040 c08dfd97 5ef93ffc
```

Rockchip U-Boot 源码定义 `BROM_BOOTSOURCE_ID_ADDR = CONFIG_ROCKCHIP_IRAM_START_ADDR + 0x10`，source ID `2=eMMC`、`5=SD`。这是本机现场读数，不是仅依据优先级推断。

### 2. eMMC 启动代码位置：user area，不是 boot0/boot1

2026-11-20 eMMC 只读备份和 EXT_CSD 审计记录：
- `PARTITION_CONFIG=0x00`，未选择标准 boot0/boot1 启动分区。
- boot0、boot1 各 4 MiB；boot0 全分区 4 MiB 扫描全零，boot1 与 boot0 完整逐字节相同，因此 boot1 也全零。
- eMMC user area LBA64 存在 `RKNS` IDB header，完整数据哈希匹配当时的 Panther X2 `idbloader.img`。
- eMMC user area LBA16384 存在 FIT/FDT header，完整数据哈希匹配当时的 Panther X2 `u-boot.itb`。
- 当时 SPL 的构建指纹与 eMMC user area LBA64 中的旧 E25 SPL 对应。

### 3. SPL → U-Boot proper：从 TF 加载

2026-11-17/19/2026-12-09 多份 UART 日志显示：
- SPL 打印 `Trying to boot from MMC2`。
- Rockchip SPL/ATAGS 映射：SPL `BOOT_DEVICE_MMC2` 对应 SD/TF，proper 的 `mmc 1`。
- U-Boot proper 明确打印 `dwmmc@fe2b0000: 1 (SD)`、`Bootdev(atags): mmc 1`。
- 随后 `mmc1 is current device`、`Scanning mmc 1:1...`、`Found U-Boot script /boot.scr`。

这闭环证明：当前 SPL 从 TF/SD 读取下一阶段 U-Boot proper。注意 SPL 的 MMC2 和 proper 的 mmc1 是不同编号体系。

### 4. U-Boot proper → Linux：从 TF 加载

同一组日志中，U-Boot proper 从 `mmc 1:1` 读取 TF 上的 `/boot.scr`，再读取内核、initrd、Panther X2 DTB；Linux 命令行中的 root UUID 对应 TF rootfs。2026-12-09 的 Linux 启动检查进一步明确显示：
- `Root filesystem : SU08G TF / 3E_DATA (ext4)`
- `eMMC access : not mounted by Panther X2 initramfs`

因此 TF 承载的不只是内核，而是后续 U-Boot proper、启动脚本、内核、initrd、DTB 和 Linux rootfs。

## 二、关键历史记录交叉核对

| 记录 | 观察 | 结论 |
|---|---|---|
| 2026-11-18 SRAM + UART | BROM source ID 2；SPL/ATAGS 显示从 TF 取 proper | BootROM 来源 eMMC；SPL 后续从 TF 加载 |
| 2026-11-19 JP idbloader 测试 | eMMC LBA64 写入/回读 JP idbloader 后，实机出现 JP SPL/DDR V1.10；随后从 MMC2/TF 取 proper | 当时实际执行的 SPL 来自 eMMC user area；不是 TF 上那份 idbloader |
| 2026-11-24 Linux 6.1.65 TF 启动 | SPL 为 2023-04-23 / DDR V1.13；proper 为 2023-04-23；proper 从 mmc1 找到 TF `/boot.scr`，Linux 6.1.65 正常启动 | 证明 TF 可承载完整 Linux 启动链后半段；不证明 BootROM 从 TF 加载 SPL |
| 2026-12-09 Linux 6.1.161 SU08G | SPL 2023-04-23；proper 2023-11-12 JP；mmc1 为 SD/TF；rootfs 明确为 SU08G TF | eMMC 前级 + TF proper/kernel/rootfs 的混合链 |

注意：6.1.65 的 SPL/proper 版本较早，6.1.161 的 proper 为 JP 版本；两者都不能单独作为“TF 上的完整 SPL 已被 BootROM 执行”的证据。`Trying to boot from MMC2` 是 SPL 加载下一阶段的日志，不是 BootROM 加载 SPL 的来源日志。

## 三、SoC 资料与板级实测的关系

Rockchip《RK3566 Hardware Design Guide V1.1.0》§2.1.5 给出普通 BootROM 启动介质顺序：SPI NOR → SPI NAND → NAND → eMMC → SDMMC。该顺序与本机 BROM source ID=2 的现场读数相互吻合。

参考：
- https://dl.xkwy2018.com/downloads/RK3568/RK356X/Hardware/Rockchip_RK3566_Hardware_Design_Guide_V1.1_EN.pdf
- 本仓库 `docs/reports/2026-11/PANTHER-X2-UBOOT-BOOTLOG-DELTA-AND-MIXED-CHAIN-20261118.md`
- 本仓库 `docs/reports/2026-11/PANTHER-X2-EMMC-BOOT0-BOOT1-EXTCSD-ANALYSIS-20261120.md`
- 本仓库 `evidence/uart/2026-12-09-panther-x2-6.1.161-uart-redacted.log`
- 本仓库 `docs/evidence/boot/2026-11-24-panther-x2-6.1.65-original-tf-boot-redacted.log`

## 四、对 U-Boot v2026.10 TF 镜像方案的影响

此前把完整 ROCK 3C RK3566 `u-boot-rock-3c-rk3566.bin` 写入 TF LBA64，并期待 Panther X2 执行该 SPL 的方案不成立：当前 BootROM source ID 指向 eMMC，且 eMMC user area LBA64 有有效 IDB。TF LBA64 的候选固件不能被视为本次冷启动一定会执行的固件。

若目标只是提供可启动的 TF 系统，现有 eMMC 前级可从 TF 加载后续 proper/kernel/rootfs；若目标是验证新 U-Boot proper，应针对 SPL 实际读取的 TF 后续固件位置（当前布局为 LBA16384 的 FIT/U-Boot proper）设计兼容镜像，而不是把整合式 TPL/SPL/U-Boot 二进制简单写到 LBA64。当前上游候选是 ROCK 3C 板级整合镜像，尚不能直接当成 Panther X2 FIT proper 使用。

## 五、证据等级与边界

- **已验证：** 本机一次 U-Boot proper 现场读取的 BROM source ID 为 eMMC；eMMC user area LBA64 有 IDB；boot0/boot1 全零；多次 UART 日志证明 SPL 从 TF 加载 proper，proper 从 TF 加载启动脚本及 Linux 文件；6.1.65 和 6.1.161 均从 TF 完成 Linux 启动。
- **高置信度：** 当前正常启动依赖 eMMC user area 中的 SPL 前级，随后从 TF 读取 proper/Linux 系统。
- **未验证：** 在 eMMC 保持现状时，是否存在某种板级 strap/特殊 ROM 模式能让 BootROM 绕过有效 eMMC IDB 并独立从 TF 加载 SPL。现有日志没有证明这种模式。
- **没有做过：** 物理移除/禁用 eMMC 后的 TF-only 冷启动；本项目也不应为此贸然改写 eMMC 引导区。

## 六、后续原则

1. 保持 eMMC、SN64G 不变；不为验证而破坏现有引导链。
2. 不再要求用户重新采集 UART；当前已有记录足以确定正常启动链为混合模式。
3. 纯 TF 镜像可用于替换/测试 TF 上的 proper、kernel、DTB、initrd、rootfs，但必须保留与当前 eMMC SPL 相容的启动布局。
4. 新 U-Boot proper 测试应围绕 TF LBA16384 的 FIT 阶段另行构建；先验证 ROCK 3C 候选如何拆分/重打包为 Panther X2 兼容的 FIT，不能直接写入候选整合 `.bin`。
5. 不更新 eMMC 启动区，除非用户另行明确授权，并且恢复路径、备份校验、板级 DDR/PMIC/存储兼容性已先审查。


## 七、U-Boot v2026.10 proper-only 提取进展（2026-12-14）

按此前 SPL 版本对照结论，eMMC 现有 SPL 固定保留，不作为本轮升级对象。已验证的 ROCK 3C RK3566 v2026.10 整合镜像中，proper FIT 位于镜像相对 LBA16320；整合镜像按 LBA64 起写时，恰好对应设备绝对 LBA16384。

已从上游签名与 SLSA 验证通过的候选整合镜像中独立提取 FIT，大小 1,141,248 bytes，SHA-256 为 `178bb13f2ceff58e22d8cade527de14099571d4f8e268ce5f3edfe8b22ba3280`。五个 FIT payload 的内嵌 SHA-256 均通过。候选 FIT control FDT 仍标识 Radxa ROCK 3C，故目前只确认位置与封装结构，不代表 Panther X2 板级兼容。

完整静态分析见：
- `docs/reports/2026-12/PANTHER-X2-UBOOT-V2026.10-PROPER-FIT-EXTRACTION-20261214.md`
- GitHub Actions run: https://github.com/njosd/panther-x2-armbian/actions/runs/49203971292
- Artifact: https://github.com/njosd/panther-x2-armbian/actions/runs/49203971292/artifacts/16713394351

未写 TF/eMMC，未更换 eMMC SPL，未进行实机启动。
