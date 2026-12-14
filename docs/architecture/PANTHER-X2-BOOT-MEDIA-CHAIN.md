# Panther X2 启动介质链路基准

更新时间：2026-12-14

## 结论

当前 Panther X2 应按 **eMMC 引导 + TF 承载 Linux 系统** 的混合启动模式规划和验证。不得假设仅将完整镜像写入 TF，就能让 RK3566 BootROM 一定从 TF 加载新 U-Boot。

## 证据

### 1. RK3566 BootROM 介质优先级

Rockchip《RK3566 Hardware Design Guide》V1.1，章节 2.1.5 System Boot Sequence，列出的优先级从高到低为：
1. Serial NOR Flash (FSPI)
2. Serial NAND Flash (FSPI)
3. NAND Flash
4. eMMC Flash
5. SDMMC Card

参考：
- https://dl.xkwy2018.com/downloads/RK3568/RK356X/Hardware/Rockchip_RK3566_Hardware_Design_Guide_V1.1_EN.pdf
- PINE64 RK3566 开发资料也记录 eMMC 在 SD-Card 之前：https://pine64.org/documentation/Quartz64/Development/

### 2. Panther X2 介质映射（实机记录）

来自 PANTHER-X2-HARDWARE-INVENTORY.md：
- eMMC：控制器 fe310000.mmc；U-Boot mmc 0。
- TF/SD：控制器 fe2b0000.mmc（SDMMC0）；U-Boot mmc 1。
- SDIO：fe2c0000.mmc；U-Boot mmc 2。

历史 U-Boot 环境记录 boot_targets=nvme mmc1 mmc0 usb0 pxe dhcp，即旧 U-Boot proper 启动后的扫描目标中，TF (mmc1) 排在 eMMC (mmc0) 前面。注意：这只是 U-Boot proper 启动后的扫描顺序，不能覆盖 BootROM 加载 SPL/IDB 时的介质优先级。

### 3. 实机启动记录

NB #44 / Linux 6.1.194 实机验收记录（2026-12-13）：
- NB #44 镜像先在 TF 上完成启动验收。
- 随后安装到 eMMC。
- 拔除 TF 后，设备仍能从 eMMC 成功启动。

这证明当前 eMMC 已存在可独立启动的引导链及 Linux 系统。结合 RK3566 BootROM 的 eMMC 优先级，TF 插入时应首先怀疑 BootROM 仍从 eMMC 加载 IDB/SPL，再由 eMMC 中的 U-Boot proper 扫描并启动 TF 上的内核/根文件系统。

### 4. 仍需实机日志确认的细节

尚未取得一次完整冷启动 UART 日志，能明确区分 BootROM 实际从 eMMC 还是 TF 读取 IDB/SPL、U-Boot proper 实际从哪个介质加载，以及内核、DTB、initrd 与 rootfs 各自来自哪个介质。

所以当前 TF 启动为 eMMC 引导 + TF 系统是强推断，依据是 SoC 官方启动优先级、板级介质映射和 eMMC 无 TF 独立启动实测；最终启动源仍应由 UART 日志和 U-Boot 设备信息确认。

## 对 U-Boot v2026.10 候选测试的影响

此前候选镜像打包工作流把完整的 ROCK 3C RK3566 u-boot-rock-3c-rk3566.bin 写到 TF 镜像 LBA 64，并假定这足以从 TF 启动候选 U-Boot。这个假设对当前 Panther X2 不成立或未经证明：
- eMMC 中有效的 IDB/SPL 可能先于 TF 被 BootROM 选中；
- 因此 TF LBA 64 上的候选固件可能完全不会执行；
- 即使 Linux 从 TF 启动，也不等于新 U-Boot 从 TF 启动。

不得把该候选 TF 镜像作为“新 U-Boot 已在 Panther X2 启动”的验证证据。

## 下一步建议

1. 保持 eMMC、SN64G 不变，不清除、不覆盖 eMMC 引导区。
2. 先利用现有启动链，采集一次插入 SU08G 后的完整 UART 冷启动日志，确认 BootROM/U-Boot 启动来源和扫描路径；不重复已完成的基础网络测试。
3. 若确认 eMMC U-Boot 从 TF 加载 Linux，则可以构建纯 TF 系统镜像供系统启动测试，但这只验证 TF 上的 kernel/DTB/rootfs，不验证新 U-Boot。
4. 新 U-Boot 测试应另行设计安全方案：先核对候选板级 DDR/PMIC/存储初始化兼容性、备份 eMMC 启动区及恢复路径，再决定是否在明确授权后更新 eMMC 引导程序。不得将“TF 镜像包含新 U-Boot”误当作已测试新 U-Boot。