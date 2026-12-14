# Panther X2：U-Boot v2026.10 proper FIT 提取与静态审计

日期：2026-12-14  
分支：uboot-mainline-v2026.10-candidate  
状态：上游签名/来源验证通过；proper FIT 已提取；未刷写、未启动实机。

## 1. 本轮范围与固定前提

本轮按此前 SPL 版本对照结论执行：**保留 eMMC 现有 SPL，不把更换 SPL 纳入目标**。现有 eMMC SPL 已能稳定完成前级启动；本轮只研究它从 TF LBA16384 读取的 U-Boot proper FIT。

不修改 eMMC、TF、U-Boot 环境或设备配置。当前机器不需要重新采集 UART；本轮只使用仓库历史日志、已归档 FIT 和上游发布物。

## 2. 上游候选身份

上游：schneid-l/u-boot-rockchip  
Release：v2026.10-013c6ce  
Board defconfig：rock-3c-rk3566  
文件：u-boot-rock-3c-rk3566.bin

- 文件大小：9,497,088 bytes
- SHA-256：3861a9a48598cfeba6f60a33c9424f47ed1f00afc93c9631c7f2148eb4ef2851
- U-Boot：v2026.10
- BL31：Arm Trusted Firmware v2.15.0
- rkbin commit：3e288fe814e059dd06833495f845cab04ac20a5c
- DDR blob：RK3566 1056 MHz v1.26
- OP-TEE：none

仓库 GitHub Actions run 49203971292 已完成以下检查：
1. 上游 cosign 签名 SHA256SUMS 验证通过；
2. 候选二进制 SHA-256 校验通过；
3. SLSA build provenance 验证通过；
4. FIT 定位、提取及全部内嵌 payload SHA-256 验证通过。

注意：manifest 中的 DDR v1.26 属于该整合镜像的 TPL/SPL 启动前级。提取 proper FIT 时，这段 TPL/SPL 不会被使用；本方案仍由 eMMC 现有 SPL 完成 DRAM 初始化。FIT 中包含的是新的 BL31 和 U-Boot proper。

## 3. FIT 在整合镜像中的位置

静态扫描候选二进制后，识别到 U-Boot proper FIT：

| 项目 | 值 |
|---|---:|
| FIT 文件内偏移 | 8,355,840 bytes（0x7f8000） |
| 相对镜像 LBA | 16320 |
| 标准镜像写入起点 | LBA64 |
| 对应设备绝对位置 | **LBA16384** |
| FIT FDT header totalsize | 2,560 bytes |
| External data base | 2,560 bytes |
| 提取文件长度（512 字节对齐） | 1,141,248 bytes |

计算关系：

- 候选整合镜像的 FIT 起点：8,355,840 / 512 = 16320 sectors；
- 若整合镜像按 Rockchip 约定从 LBA64 开始，实际 FIT 位置为 64 + 16320 = LBA16384。

因此，候选 proper FIT 的实际位置与 Panther X2 现有 SPL 从 TF 加载 U-Boot proper 的 LBA16384 完全对齐。这里提取的是 FIT 本身，不是把整合镜像写入 TF，也不涉及 LBA64 的候选 SPL。

## 4. 提取出的 FIT 内容

提取文件：

- 文件名：u-boot-proper-v2026.10-rock3c.itb
- 大小：1,141,248 bytes
- SHA-256：178bb13f2ceff58e22d8cade527de14099571d4f8e268ce5f3edfe8b22ba3280

FIT 默认配置为 config-1：

- description：rockchip/rk3566-rock-3c.dtb
- compatible：radxa,rock-3c / rockchip,rk3566
- firmware：atf-1
- loadables：u-boot、atf-2、atf-3
- fdt：fdt-1

所有五个 payload 的 FIT 内嵌 SHA-256 均已逐一验证：

| Image | 大小 | 相对 FIT 数据区偏移 | Load address | 类型 |
|---|---:|---:|---:|---|
| u-boot | 907,656 | 0x0a00 | 0x00800000 | standalone |
| atf-1 | 102,400 | 0x0de400 | 0x00040000 | firmware |
| atf-2 | 1,581 | 0x0f7400 | 0x00059000 | firmware |
| atf-3 | 112 | 0x0f7c00 | 0xfdcd0000 | firmware |
| fdt-1 | 125,448 | 0x0f7e00 | — | flat_dt |

FIT control FDT：

- model：Radxa ROCK 3C
- compatible：radxa,rock-3c / rockchip,rk3566
- 大小：125,448 bytes

## 5. 与现有 eMMC / JP-TvBox FIT 对照

此前归档的 eMMC 原版 FIT 和 JP-TvBox TF FIT 均已能从仓库直接读取并解析。

| 项目 | eMMC 原版 FIT | JP-TvBox TF FIT | v2026.10 候选 FIT |
|---|---|---|---|
| 文件大小 | 1,431,552 | 1,464,832 | 1,141,248 |
| FIT header totalsize | 2,547 | 2,543 | 2,560 |
| External data base | 2,560 | 2,560 | 2,560 |
| U-Boot proper image | uboot | uboot | u-boot |
| ATF images | atf-1 至 atf-5 | atf-1 至 atf-5 | atf-1 至 atf-3 |
| control FDT | Radxa E25 / RK3568 | Radxa ROCK 3C / RK3566 | Radxa ROCK 3C / RK3566 |
| config 结构 | firmware + loadables + fdt | firmware + loadables + fdt | firmware + loadables + fdt |
| config signature 节点 | 有 | 有 | 无 |

有利因素：

1. 三者均采用 FIT FDT header + external data 的结构；
2. 三者均通过 configuration 的 firmware、loadables、fdt 属性组织启动 payload；
3. 现有 SPL 已经实际加载过 JP-TvBox FIT；JP FIT 同样使用 external data 和多个 ATF loadables；
4. 候选 FIT 的每个 image 都有 SHA-256 hash 节点，且本轮已验证全部匹配。

仍需审查的差异：

1. 候选 FIT 的 image 节点名称和数量不同。通用 FIT 语义允许 configuration 按引用选择 image，但仍需静态核对旧 SPL 的具体解析路径。
2. 候选 U-Boot proper 的 load/entry 为 0x00800000；现有 eMMC 与 JP FIT 的 U-Boot proper load address 为 0x00a00000。必须核对现有 SPL 的 RAM 使用范围、FIT 加载地址和 BL31 handoff，不能只凭 FIT 格式相同就判定地址安全。
3. 候选 FIT 使用 BL31 v2.15.0；现有 FIT 使用旧 Rockchip BL31 payload。是否保留新 BL31，或仅替换 U-Boot proper 并复用已知可启动的 ATF payload，需要单独评估。
4. 现有两份 FIT 有 sha256,rsa2048 的 configuration signature 节点，候选 FIT 没有 signature 子节点。旧 SPL 二进制包含 FIT 解析/哈希相关字符串，但目前尚未闭环其是否强制要求签名及其公钥来源。不能直接把“旧 FIT 有签名”解释为“候选无签名必然失败”，也不能反向认定一定接受。

## 6. NPU 相关的附带发现

候选 FIT 的 atf-2 payload 中包含字符串：

- clk_scmi_cpu
- clk_scmi_gpu
- clk_scmi_npu

对应的 TF-A v2.15.0 源码文件：

https://github.com/ARM-software/arm-trusted-firmware/blob/v2.15.0/plat/rockchip/rk3568/drivers/scmi/rk3568_clk.c

该源码定义了 RK3568 平台的 SCMI NPU clock get/set/status 操作及 NPU PVTPLL rate table。候选 manifest 使用 TF-A v2.15.0 的 RK3568 platform port。

证据边界：这是候选 BL31/SCMI 固件中的静态代码线索，不证明它在 Panther X2 上已启用，也不替代 Linux NPU controller、IOMMU、power-domain、driver 和 RKNN runtime 的适配验证。

## 7. 当前结论

**已验证：**

- 新候选整合镜像中存在独立 U-Boot proper FIT；
- FIT 正好位于现有启动链的 TF 绝对 LBA16384；
- FIT 已从候选整合镜像中独立提取；
- 所有 FIT payload 的 SHA-256 与内嵌 hash 节点一致；
- 上游发布签名、二进制校验和 SLSA provenance 均通过；
- 提取过程没有使用候选 TPL/SPL，也没有改写设备。

**尚未验证：**

- 现有 eMMC SPL 是否接受该候选 FIT 的具体 configuration、image 节点和无签名状态；
- 0x00800000 的 U-Boot proper load address 与当前 SPL/BL31 内存布局是否完全无冲突；
- 新 BL31 v2.15.0 与当前 eMMC SPL 所初始化的 DRAM 状态是否兼容；
- ROCK 3C control FDT 与 Panther X2 的 U-Boot 控制器、PMIC、GPIO、MMC、USB 等板级资源是否匹配；
- 新 proper FIT 是否能在 Panther X2 实机启动。

**没有执行：**

- 没有写入 TF 或 eMMC；
- 没有替换 eMMC SPL；
- 没有制作或发布完整 TF 启动镜像；
- 没有进行实机启动测试。

## 8. 后续顺序

1. 先审计旧 SPL 的 FIT 加载、签名验证和 load address 处理路径；
2. 对比 v2026.10 control FDT 与已实际启动过的 JP-TvBox control FDT，并结合 Panther X2 Linux DTS，确定需要保留、修改或禁用的 U-Boot 设备节点；
3. 单独评估 BL31 v2.15.0 与旧 SPL/DRAM handoff 的兼容性；不要把 DDR v1.26 与新 FIT 混为一谈；
4. 静态审计通过后，再构建 Panther X2 专用 proper FIT。整个过程中 eMMC 现有 SPL 保持不动。

