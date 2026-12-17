# Panther X2 活动 BL31：SCMI NPU 描述表与回调审计

日期：2026-12-14

## 1. 审计对象与完整性

对象是 Panther X2 当前 TF 启动使用的 JP-TvBox FIT：

- 仓库：`njosd/panther-x2-armbian`
- 文件：`docs/research-assets/bootloader/panther-x2/JP-TvBox-U-Boot/u-boot.itb`
- FIT 大小：1,464,832 bytes
- FIT SHA-256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`
- 全部 payload 提取工作流：`audit-panther-x2-jp-fit-payloads.yml`
- Actions run：`49186127667`
- Artifact：`16705518264`
- 工作流提交：`874dae0c72d95b1d06eb471eb619ec2940afcdba`

本次从 FIT 提取所有外部数据 payload，并逐一校验其 SHA-256 与 FIT 内嵌 hash。所有 payload 均通过。

| FIT image | Load address | Size | SHA-256 |
|---|---:|---:|---|
| atf-1 | 0x40000 | 0x26000 | `5938a9cdfc82a91694095542f0234a9d624767d04890af9993c5d617ceee64e9` |
| atf-2 | 0x68000 | 0x4a4b | `0965dc802219fc88189a8b9c30a76866e21b5b6078a1fd768b385b0c9278f7bd` |
| atf-3 | 0xfdcd0000 | 0x2000 | `be991af0436b7dc90a67b43c58e0376662045061f99f816aa22f070fc2b14b1c` |
| atf-4 | 0xfdcc9000 | 0x2000 | `695349eb368a0142c8d2d4609e975ac97c713bd22562e3cef6a21b5d1ef90723` |
| atf-5 | 0x66000 | 0x1df4 | `315a4195a9f6536f971c695a79fcab4870363fc7fc97f355bd091d8d7092261a` |

## 2. 关键发现：SCMI 时钟描述表在 atf-2

`atf-2` 加载到地址 `0x68000`。它不是普通可读字符串代码段，而是 BL31 使用的结构化数据，其中包含时钟名称指针、回调表指针和频率表指针。

在 `atf-2` 中可解码出四个连续时钟描述记录，记录顺序为：

| SCMI clock index | Name pointer | Name | Ops pointer | Rate table pointer | Rate count |
|---:|---:|---|---:|---:|---:|
| 0 | 0x6451f | clk_scmi_cpu | 0x68030 | 0x68150 | 10 |
| 1 | 0x6452c | clk_scmi_gpu | 0x68060 | 0x681a0 | 12 |
| 2 | 0x64539 | clk_scmi_npu | 0x68078 | 0x681a0 | 12 |
| 3 | 0x64546 | clk_scmi_ddr | 0x68048 | 0 | 0 |

这里的 index 是按时钟描述记录顺序，并与 Linux SCMI provider 使用 CLOCK_ATTRIBUTES 枚举索引作为 clock ID 的机制对应。第三条记录是 NPU，因此 NPU SCMI clock ID 为 2。该结果与 Panther X2 实机 trace 中对 `clk_scmi_npu` 触发的 CLOCK_RATE_GET 请求负载 `02000000` 完全一致。

## 3. NPU callback 表

NPU ops pointer 为 `0x68078`。该地址连续三个 64-bit 指针为：

| Slot | Function address | Binary behavior | Callback role |
|---|---:|---|---|
| 1 | 0x5e29c | 读取 CRU 0xfdd2011c，依据分频字段计算并返回频率 | get_rate |
| 2 | 0x5e3a8 | 将第二参数置 0，调用 0x5e2d4；成功后保存目标频率 | set_rate |
| 3 | 0x5e3d8 | 仅返回 0，没有寄存器访问或状态修改 | set_status |

该三槽顺序与 Rockchip RK3568 SCMI clock ops 公开参考实现中的 `.get_rate`、`.set_rate`、`.set_status` 顺序一致。参考补丁：

- Repository：`maskedeken/openwrt`
- Commit：`6dfde443b7a98a12bb6ab6cb769e665f478c804d`
- File：`package/boot/arm-trusted-firmware-rockchip/patches/001-feat-rk3568-support-SCMI-for.patch`
- URL：https://github.com/maskedeken/openwrt/blob/6dfde443b7a98a12bb6ab6cb769e665f478c804d/package/boot/arm-trusted-firmware-rockchip/patches/001-feat-rk3568-support-SCMI-for.patch

该补丁是公开参考实现，不是当前 Panther BL31 的精确源码证明；本机 callback 地址和行为来自当前活动 FIT 的静态反汇编。

### 3.1 NPU get_rate

函数 `0x5e29c` 读取 CRU `0xfdd2011c`，检查时钟配置状态位，并根据分频字段计算返回频率。该行为与 NPU 时钟查询回调吻合。

此前实机只读 trace 已确认：

- Linux 查询 `/sys/kernel/debug/clk/clk_scmi_npu/clk_rate`
- 活动 BL31 收到 SCMI CLOCK_RATE_GET，clock ID = 2
- 响应状态为 0，返回 594,000,000 Hz
- debugfs 输出为 594000000

因此，当前活动固件的 NPU get_rate 路径已形成静态描述表、反汇编和运行时请求/响应三方闭环。

### 3.2 NPU set_rate

函数 `0x5e3a8` 是 NPU rate setter wrapper：

1. 保存输入目标频率。
2. 将第二参数设为 0。
3. 调用 `0x5e2d4`。
4. 若返回成功，将目标频率保存到 BL31 运行时数据地址 `0x77038`。

函数 `0x5e2d4` 的机器码包含对以下寄存器的直接写入：

- CRU `0xfdd2011c`（CLKSEL_CON7）
- GRF `0xfdc60740`（NPU PVTPLL 配置寄存器）

这确认当前活动 BL31 中存在 NPU 时钟频率设置实现，而不是空函数。

但尚未运行时发送 NPU CLOCK_RATE_SET，因此尚不能证明对 ID 2 的具体频率设置请求会被固件接受、达到目标频率并稳定运行。当前阶段不发送此请求。

### 3.3 NPU set_status

函数 `0x5e3d8` 的机器码只有：

```asm
mov w0, #0
ret
```

它不访问寄存器、不改变状态，却返回成功。结合 ops 表中第三槽为 `set_status`，可以确认当前活动 BL31 的 SCMI NPU status callback 是 no-op success。

这意味着 SCMI CLOCK_CONFIG_SET 的 NPU enable/disable 路径不能据此认为会实际开关 NPU 时钟。它返回成功不等于硬件状态发生变化。NPU 电源域、总线时钟和本地 CRU clock-gate 仍须按 Linux genpd/CCF 的独立路径审计，不能把 SCMI set_status 当作电源域上电证据。

## 4. NPU 频率表

NPU 描述记录指向 `0x681a0`，count 为 12。该表包含：

```
100, 200, 300, 400, 500, 600,
700, 800, 900, 1000, 1100, 1200 MHz
```

GPU 描述记录也指向同一张 12 项频率表。

这张表是固件描述数据中的可用频率列表，不代表当前频率，也不代表每个频点已在 Panther X2 上经过负载和稳定性验证。

当前实机 CLOCK_RATE_GET 报告 594 MHz。该值来自固件 getter 读取时钟配置寄存器后的计算结果；它不是独立频率计量，也不是 NPU 正在执行任务的证明。

## 5. 对 RKNPU 候选驱动的影响

**历史状态勘误（2026-12-17）**：此前“Panther 适配构建排除了 devfreq 对象（`RKNPU_NO_DEVFREQ`）”的表述不准确。复核 `njosd/rknpu-module` 当前迁移分支 `work/migrate-panther-rknpu-patches-20261217`（HEAD `8aaf4ff5410d0529d663d61a2ce81e4933c3d6db`）确认：Kbuild 包含 `src/rknpu_devfreq.o`，非 FPGA probe 路径调用 `rknpu_devfreq_init()`，而 `npu_devfreq_target()` 会调用 `dev_pm_opp_set_rate()`。但 probe 未检查 `rknpu_devfreq_init()` 返回值；编译/链接不等于 devfreq 初始化成功或实际运行。当前应记为“驱动包含 devfreq OPP 路径，有编译/链接证据；devfreq 实机初始化、governor 行为和频率切换未验证”。

候选驱动的上电流程会启用 SCMI NPU clock 和本地 CRU clocks，并通过 Linux runtime PM / genpd 处理设备电源状态。结合本次发现：

1. SCMI NPU RATE_GET 已验证可用。
2. 固件存在 NPU RATE_SET 实现，但未实机验证。
3. 固件 SCMI NPU set_status 是 no-op success，不能作为真实 clock enable/disable 的控制手段。
4. Linux NPU genpd 仍需独立启用并验证；当前 Panther live DTB 尚无 NPU power-domain device node。
5. 本次不改变候选驱动、DTB 或设备运行状态。

## 6. 验证状态

### 已验证

- 当前 TF 使用的 FIT 完整性及所有外部 payload 的 FIT hash。
- `atf-2` 含四个 SCMI clock 描述记录。
- NPU 是第三条记录，Linux SCMI clock ID = 2。
- NPU ops 指针为 `0x68078`，三个 callback 地址为 `0x5e29c / 0x5e3a8 / 0x5e3d8`。
- NPU get_rate 读取 CRU 时钟配置寄存器并计算返回值。
- NPU set_rate 路径进入 NPU PVTPLL/CRU 配置机器码。
- NPU set_status callback 仅返回成功，不改变硬件状态。
- NPU 频率描述表有 12 项，100 MHz 至 1.2 GHz。
- 实机 CLOCK_RATE_GET 对 ID 2 成功返回 594 MHz。

### 尚未验证

- 活动 BL31 对 NPU ID 2 的 CLOCK_RATE_SET 请求是否成功，以及具体频率切换结果。
- 活动 BL31 CLOCK_CONFIG_SET 的外层协议路径如何调用此 no-op callback（不为验证而主动触发）。
- Linux NPU genpd / bus de-idle 是否能在 Panther X2 上成功。
- NPU 寄存器访问、DMA/IOMMU、驱动加载和 RKNN 实际推理。
- 长时间稳定性、功耗、温度和性能。

## 7. 下一步

继续对照 NB 6.1.194 的 genpd、PM clock 和候选 RKNPU 驱动上电路径，重点确认在 SCMI set_status no-op 的条件下，哪些本地 CRU clocks 和 NPU power-domain 必须由 Linux 显式控制。

不发送 NPU RATE_SET / CONFIG_SET，不加载模块，不应用 overlay，不修改设备配置。若将来确需验证写操作，另行制定独立 TF、可恢复且明确授权的实机测试方案。
