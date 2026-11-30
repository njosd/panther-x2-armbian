# G5-A2 PHYCR2 read-only diagnostic patch and object-build gate (2026-11-30)

## Authorization and scope

The user explicitly authorized one narrowly scoped diagnostic change:

- Read the RTL8211F-CG PHYCR2 register after the existing successful PME-event clear in `rtl8211f_probe()`.
- Log the complete 16-bit value, or log a read error.
- Do not change PHY configuration, reset behavior, link state, probe success/failure behavior, MAC state, DMA, or packet path.

This work is isolated on branch `project-a-g5-a2-phycr2-readonly`. It is deliberately outside `patches/6.18.63/` so the existing G5-A1 ordered patch-series workflows cannot accidentally pick it up.

## Fixed source and patch

- Repository: `ophub/linux-6.18.y`
- Fixed source commit: `aee4e352a15d636cbc484f56819c6e59474dfd9ff`
- File: `drivers/net/phy/realtek/realtek_main.c`
- Patch: `patches/6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch`

The change is restricted to the `rtl8211f_probe()` function:
1. Add a separate local `int phycr2`.
2. After the existing PME-event clear succeeds, call `phy_read_paged(phydev, RTL8211F_PHYCR_PAGE, RTL8211F_PHYCR2)`.
3. On a negative result, emit `dev_warn()`; otherwise emit `dev_info()` with the full 16-bit value.
4. Preserve the existing `ret` variable and final return path unchanged.

The PHYCR2 data register is not written. The page helper may perform page-selector management writes while it holds the MDIO bus lock and restores the prior page. The observation is post-reset / pre-`config_init()`, because the G5-A2 reset is executed during MDIO bus registration before the PHY driver's probe.

The target PHY match is the RTL8211F-CG ID `0x001cc916`; the RTL8211F-VD match uses a separate probe path and is not modified.

## Build-only verification design

Workflow: `.github/workflows/g5-a2-phycr2-object-build.yml`

The workflow:
- checks out the exact fixed kernel source commit;
- configures ARM64 with PHYLIB and REALTEK_PHY enabled;
- compiles the unmodified `realtek_main.o` as a baseline;
- checks and applies only the isolated diagnostic patch;
- asserts the source diff touches only `drivers/net/phy/realtek/realtek_main.c`, with 11 insertions and no deletions;
- asserts the diagnostic call does not overwrite the probe return code;
- compiles the patched `realtek_main.o`;
- compares baseline and patched object files and publishes both objects, hashes, source diff and verdict.

This is a single-translation-unit cross-build gate, not a full kernel build, not a DTB build, and not a runtime test. Earlier workflow attempts exposed and corrected CI harness issues (a shortened source SHA, patch hunk counts, and a shell assertion); the final run #9 completed all build and audit steps successfully. No compiler error remained.

## Current status

- Patch file committed to the isolated branch.
- Dedicated workflow committed to the isolated branch.
- Workflow run #9: **PASS** — run ID `46417215449`, job ID `141843456211`, commit `fe72c5517239adb6a3a3913f0451ef9a5eaee581`.
- GitHub artifact: `g5-a2-phycr2-readonly-object-build-evidence`, artifact ID `15376472936`, ZIP SHA-256 `367fb015257af8ef2ac779ae01703a11d8cbca114c4fb0f619ee712b0263f71b`.
- Baseline ARM64 `realtek_main.o` SHA-256: `e9965b7f8b4ae1a7afc2f5b52680468e46e401ddd75dd4b3feaa450d074023fa`.
- Patched ARM64 `realtek_main.o` SHA-256: `b1afd19b50aa854043e09e8683b49687c4cd7dce8b855b8dc3eca316d2045884`.
- Both objects are ELF64 AArch64 relocatable objects; the hashes differ.
- The downloaded artifact ZIP was independently re-hashed locally: size `164,437` bytes; SHA-256 `367fb015257af8ef2ac779ae01703a11d8cbca114c4fb0f619ee712b0263f71b`, matching GitHub artifact metadata.
- The ZIP contains 10 expected files. Independent extraction confirmed `BUILD-VERDICT.txt`, `source-diff-numstat.txt`, source diff, ARM64 object file types and both object SHA-256 values.
- The captured build config explicitly has `CONFIG_NET=y`, `CONFIG_NETDEVICES=y`, `CONFIG_MDIO_BUS=y`, `CONFIG_PHYLIB=y`, and `CONFIG_REALTEK_PHY=y`.
- Ordered patch applicability, `git diff --check`, exact single-file / 11-insertion / 0-deletion source-scope assertion, diagnostic log assertions, and baseline/patched object compilation all PASS.
- No source was applied to a Panther runtime image.
- No full kernel or DTB build has been claimed.
- No hardware was accessed.
- No TF/eMMC was written.
- No PHY register was read on the physical device.
- No interface open, DMA, TX/RX, DHCP or G6-A operation occurred.

## Acceptance criteria before considering a test image

1. Workflow must pass patch applicability and source-scope assertions.
2. Baseline and patched ARM64 object compilation must both pass.
3. The two object files must differ.
4. The generated source diff and object hashes must be reviewed.
5. A separate PREPARE-ONLY package and artifact audit must be completed before any request to flash SU08G.
6. Physical boot/run requires a separate explicit authorization. This authorization does not grant permission to flash or boot.

G6-A remains HOLD / NOT AUTHORIZED.


## Next gate: full ARM64 kernel Image with the diagnostic

A dedicated workflow has been added: `.github/workflows/g5-a2-phycr2-full-kernel-build.yml`.

It deliberately rebuilds the G5-A1 baseline plus this one diagnostic patch:
- starts from the frozen G4-P1 kernel config and exact G4-P1 mixed-boot DTB;
- reapplies the already validated G5-A1 A1/B/A2/A3 patch series unchanged;
- applies the one G5-A2 RTL8211F-CG PHYCR2 readback patch;
- merges the same G5-A1 wired-network Kconfig fragment;
- requires the resulting `kernel.config` to match the verified G5-A1 config SHA-256 `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`;
- checks that only the three expected source files are changed (`dwmac-rk.c`, `stmmac_main.c`, `realtek_main.c`), and that the Realtek diagnostic delta remains 11 insertions / 0 deletions;
- builds a full ARM64 `Image`, verifies the PHYCR2 log strings are embedded, and confirms the frozen G4-P1 reference DTB remains unchanged.

Run #3: **IN PROGRESS**, workflow run ID `46419429461`, job ID `141850436935`. The frozen G4-P1 inputs and G5-A1 baseline artifact passed checksum/provenance checks; the existing four-patch series plus the diagnostic patch applied successfully; Kconfig merge and exact G5-A1 config hash comparison passed. The full `Image` build is currently running.

Run #1/#2 exposed one workflow-only mistake: G4-P1 base config was incorrectly compared byte-for-byte with the G5-A1 config after the wired-network fragment had been merged. Those configs are expected to differ. The invalid comparison was removed; the correct comparison is now made after merging the same fragment, against the verified G5-A1 baseline config.

This gate does not create an Etcher image, change the G5-A2 DTB, access Panther hardware, write TF/eMMC, or open the network interface. The G5-A2 PREPARE-ONLY image remains a separate subsequent step after this full Image build and its artifact audit pass.


---

## 2026-11-30 G5-A2 实机 PHYCR2 只读诊断与 G5 收尾记录

### 实机证据（用户提供的当前启动日志及 RAM initramfs 只读命令输出）

- 内核启动：Linux 6.18.63+，Panther X2，4 CPU / 4 GiB RAM。
- 存储枚举：mmcblk1 识别为 SU08G（7.40 GiB）；日志同时枚举 eMMC DF4032。/init 报告未挂载持久文件系统，根文件系统为 RAM tmpfs；本轮未观察到 eMMC/TF 文件系统挂载或写入。仅凭日志不能作出“绝对没有任何底层写入”的保证。
- PHY 诊断日志：RTL8211F Gigabit Ethernet stmmac-0:00: PHYCR2 post-reset readback: 0x0023。这证明本次启动中 RTL8211F probe 路径完成了 PHYCR2 读回；不证明链路协商或数据收发。
- 运行时设备树：
  - /proc/device-tree/ethernet@fe010000/status = okay
  - /proc/device-tree/ethernet@fe010000/mdio/status = okay
  - /proc/device-tree/ethernet@fe010000/mdio/ethernet-phy@0/status = okay
- 驱动与接口：
  - /sys/bus/platform/devices/fe010000.ethernet/driver 指向 rk_gmac-dwmac。
  - /sys/class/net 中存在 eth0 和 lo。
  - eth0/operstate = down；eth0/flags = 0x1002，IFF_UP 未置位。
  - /sys/class/net/eth0/carrier 读取返回 Invalid argument；/sys/class/net/eth0/phydev 不存在。两项均记录为当前 RAM runtime 的观察结果，不单独推断 PHY 故障或物理链路状态。
- 启动横幅和 initramfs shell prompt 仍显示 G4-P1。这与本次运行时 DT 的 GMAC/MDIO/PHY 全部为 okay 不一致；“复用的旧启动脚本/initramfs 文案”是合理推测，但尚未通过包内文件逐项追溯确认。版本身份以运行时证据和最终包内 DTB 哈希审计为准，不以 shell prompt 判断。
- 本轮只执行了读取 /proc/device-tree、/sys 与日志信息的操作。未执行 interface UP、PHY config_init/attach、link negotiation、DMA 启动、TX/RX、DHCP 或 ABCD 发送。

### G5-A2 实机验收边界

**本轮已验证：** 6.18.63 诊断内核启动；SU08G 被识别；GMAC/MDIO/PHY live-DT status 为 okay；GMAC platform driver 已绑定；eth0 已注册且保持 DOWN；RTL8211F probe 日志成功读回 PHYCR2=0x0023。

**本轮未验证：** carrier/物理链路状态、PHY attach/config_init 完整状态、link negotiation、MAC/DMA 初始化、TX/RX、DHCP、对端抓包及任何网络连通性。

**结论：** G5-A2 PHYCR2 被动只读诊断在本次实机启动中取得目标读数；G5-A2 本轮限定范围完成。不得将其表述为 GMAC 数据通路或网络功能通过。

### 构建与 PREPARE-ONLY 包来源记录

- 完整诊断内核 workflow run 46419429461，artifact 15380120938；诊断 Image SHA-256：add5acfeff83b720a90c307689b40a655b4997d5086d220e7e462f707bf05158；kernel.config SHA-256 与 G5-A1 baseline 一致：aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045。
- PREPARE-ONLY workflow run 46426180640，artifact 15382675131，名称 panther-x2-g5-a2-SU08G-Etcher-image-PREPARE-ONLY；GitHub artifact digest：sha256:ac6127fdd35f30b8c87ae8ccd90aef4090f190905d9c39bee36dcc0b02d9d325。
- PREPARE-ONLY workflow 内输入来源、Image/config 哈希、G5-A2 DTB 语义差异、镜像清单与上传步骤均 PASS。
- **独立包审计状态：COMPLETE（限定范围）。** 最终 Artifact 已下载，ZIP/GitHub digest、包内文件哈希、gzip/raw image、GPT 主备 CRC、镜像内关键文件与来源 Artifact 的逐项比对均通过；未运行完整 e2fsck，也未逐字节回读实体 SU08G。详见本报告后续“PREPARE-ONLY Artifact 下载后独立审计”章节。
- 本次最终镜像中的运行 DTB 身份已由包内 DTB SHA-256、G5-A2 DTB-only 来源 Artifact 和 FDT 节点属性解析闭合；它不是 G4-P1 frozen reference DTB。

### 阶段状态与后续门

- G5-A2 实机被动 PHYCR2 诊断：**COMPLETE（限本节已列明的观察范围）**。
- G5 最终交付独立 Artifact 审计：**PENDING**。
- G6-A interface open / PHY attach-config_init / phylink / MAC-DMA 初始化：**HOLD / NOT AUTHORIZED**；本轮没有进入 G6-A。
- 后续先完成 PREPARE-ONLY artifact 独立审计并同步来源链；之后重新审阅既有 G6-A 准入审查、STOP 条件和回退条件。任何接口开启或 DMA 操作均需另行明确授权。
- 继续保持 SN64G（旧 64G TF）和 eMMC 不触碰；SU08G 是本轮测试介质。原 G0–G10 阶段编号、G6/G7/ABCD 职责及顺序不变。


---

## 2026-11-30 PREPARE-ONLY Artifact 下载后独立审计（完成）

### GitHub Artifact 与 ZIP 层

- PREPARE-ONLY run：46426180640；artifact：15382675131；名称：panther-x2-g5-a2-SU08G-Etcher-image-PREPARE-ONLY。
- 从 GitHub 独立下载 ZIP，大小 14,746,299 bytes；本地 SHA-256 为 ac6127fdd35f30b8c87ae8ccd90aef4090f190905d9c39bee36dcc0b02d9d325，与 GitHub artifact digest 完全一致。
- ZIP integrity 检查 18 个成员全部 OK；包内 SHA256SUMS 所列 17 个文件逐项重算全部 OK。
- 包内 gzip 镜像通过 gzip -t；压缩文件 SHA-256 c3915b63220842c20e72a5c426296e4bb3ae9b5a222b195f12a03ba7bb1e39a0，与包内 tf-image-gzip-sha256.txt 一致。
- 解压 raw disk image 大小 7,948,206,080 bytes（15,523,840 sectors）；SHA-256 867fc0a912ff04c9704c21b8801f7ecb7fb965c4bbbd99a2ff6bea478602ab61，与包内 tf-image-raw-sha256.txt 一致。

### GPT / ext4 / 镜像内文件

- GPT 主、备 header signature、header CRC 和 partition-entry CRC 均通过独立计算；主备表互相指向正确。
- 唯一分区为 PANTHER_BOOT，GPT，start LBA 32768，end LBA 15523806；容量/sector count 与 SU08G manifest 一致。
- 分区 ext4 superblock magic=0xef53，block size=4096；从镜像内 ext4 文件系统直接读取根目录及启动文件成功。本轮未运行完整 e2fsck，因此不将其表述为完整文件系统 fsck 通过。
- 镜像内 /Image：33,081,856 bytes，SHA-256 add5acfeff83b720a90c307689b40a655b4997d5086d220e7e462f707bf05158，与 G5-A2 PHYCR2 full-kernel build 诊断 Image 一致。
- 镜像内 /dtb/rockchip/rk3566-panther-x2.dtb：116,270 bytes，SHA-256 5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0，与 G5-A2 DTB-only 来源 Artifact 完全一致；对该二进制 FDT 直接解析，GMAC、MDIO、ethernet-phy@0 的 status 均为 okay。
- 镜像内 /uInitrd：496,070 bytes，SHA-256 a386e01f7e45c672467a46f2d4f2af3df7f5f07a1a1d2022cab24409f927f67a，与冻结的 G4-P1 RAM initramfs 一致（这是本次有意复用的 runtime support）。
- 镜像内 /boot.scr SHA-256 c2fe7ab060f7a9c26ae9f5b206beb6616eb613bf92b70464c4a624c0e9d9d72e；/boot.cmd SHA-256 5259dfc81019bb48325d711e86c1f60329ca71f71fea9936444b3d41b1fbf5a2；均与 TF-FILES-SHA256 清单一致。
- 镜像 raw LBA 16384（8 MiB）处的 U-Boot proper 与 ZIP 内 JP-TvBox-u-boot.itb 逐字节一致，SHA-256 a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce。
- kernel.config SHA-256 aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045，与诊断内核构建记录一致。

### 来源 Artifact 与打包选择交叉核对

- G5-A2 DTB-only 来源 run 46395415951 / artifact 15364309957 独立下载 ZIP 大小 12,475,101 bytes；SHA-256 9d3f88fa7cb8b01a11666010fefc09edf56d69fc4c0c963eaf7275e3825cd776，与 GitHub digest 一致；ZIP integrity 通过。
- 来源 Artifact 内 DTB SHA-256 与最终磁盘镜像内 DTB 完全一致；来源 DTS diff 仅包含 MDIO status disabled->okay、PHY status disabled->okay 两处变化，其他节点/属性未变。
- DTB-only Artifact 自带的 Image 是 G5-A1 baseline（SHA-256 97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7）；最终镜像实际包含的是 G5-A2 诊断 Image（SHA-256 add5ac...bf05158）。因此最终打包正确采用了修正后的 G5-A2 full-kernel Artifact，而没有误用 DTB-only Artifact 内的 baseline Image。
- 包内 boot support manifest 与实际 /uInitrd 哈希一致，说明 G4-P1 frozen initramfs 被有意复用；实际 DTB 则为 G5-A2 候选哈希，不是 G4-P1 frozen reference DTB。

### G4-P1 启动文案差异说明

镜像内 boot.cmd（并由对应 boot.scr 执行）保留 G4-P1 文案，包括“Panther X2 G4-P1 DTB loaded”和“GMAC remains disabled”。但该脚本实际只设置 bootargs、从 TF 加载 /Image、/uInitrd、/dtb/rockchip/rk3566-panther-x2.dtb 并执行 booti；其中没有将 GMAC/MDIO/PHY 节点置为 disabled 的操作。实际加载的 DTB 已由文件哈希及 FDT 属性解析确认 GMAC/MDIO/PHY 均为 okay。故 G4-P1 横幅/shell prompt/echo 是复用支持文件中的陈旧标签和提示，不代表实际运行 DTB 是 G4-P1 frozen reference DTB。该文案问题已记录；不修改已交付 Artifact，也不要求重刷。

### 独立审计结论

**PASS（限定范围）。** ZIP/GitHub digest、内部 SHA256SUMS、gzip、raw image hash、GPT 主备表 CRC、ext4 关键文件读取、镜像内 Image/DTB/uInitrd/boot scripts/U-Boot 与其来源清单均通过。未执行完整 e2fsck；未读取用户实体 SU08G 卡的逐字节内容；因此本审计证明下载 Artifact 的内容和内部结构，不宣称实体卡逐字节读回一致。

### 阶段门更新

- G5-A2 实机 PHYCR2 被动诊断：COMPLETE（限定观察范围）。
- G5 PREPARE-ONLY Artifact 独立审计：COMPLETE（本节限定范围）。
- G5 收尾：COMPLETE（构建、打包、下载后独立审计及本次实机被动 PHYCR2 观察均已记录）。
- G6-A：HOLD / NOT AUTHORIZED；尚未执行 interface UP、PHY config_init/attach、phylink、MAC/MTL/DMA reset/ring/IRQ、TX/RX、DHCP。后续须重新审阅既有 G6-A 准入门和 STOP 条件，并取得明确授权。
