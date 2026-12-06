# Panther X2 Project A：DWMAC4 GMAC_CONFIG.TE 只读接口审计（2026-12-02）

- 日期：2026-12-02
- 范围：主机侧只读源码审查；固定 Linux 6.18.63 与黄金基线 6.1.65、6.1.116
- 目标：确认是否存在受支持、范围受限、不会引入无边界 MMIO 读取的 GMAC transmitter-enable（TE）运行态观察接口
- 设备操作：未连接 Panther X2；未执行命令、寄存器读取、debugfs 挂载、驱动重载、构建、写卡或配置修改
- 结论：**NO SUITABLE EXISTING NARROW INTERFACE FOUND；TE 继续保持橙色未验证**

## 1. 结论摘要

1. DWMAC4 的 `GMAC_CONFIG` 位于 MAC 寄存器偏移 `0x0000`；`GMAC_CONFIG_TE` 为 bit 1。该定义在固定 6.18.63 与 6.1.65/6.1.116 黄金源码中一致。
2. STMMAC 的标准 ethtool `get_regs` 接口确实存在，但它不是 TE 专项读取接口：回调会调用 `stmmac_dump_mac_regs()` 和 `stmmac_dump_dma_regs()`；DWMAC4 MAC dump 函数遍历 `GMAC_REG_NUM`，逐项读取整个 MAC 寄存器区，而后还读取 DMA 寄存器。
3. 6.18.63 的 STMMAC debugfs 只创建 `descriptors_status` 与 `dma_cap` 两个只读文件；前者读取 TX/RX descriptor ring，后者输出已探测的 DMA capability。没有暴露 `GMAC_CONFIG` 或 TE 的条目。
4. 6.18.63 R1 构建审计记录 `CONFIG_DEBUG_FS=y`，但这只说明该构建包含 debugfs 支持；不证明任意运行实例已挂载 debugfs，也不增加 TE 读取入口。
5. 6.1.65 与 6.1.116 的 ethtool 寄存器转储结构相同，同样是整段 MAC + DMA dump；DWMAC4 `dump_regs` 同样按 `GMAC_REG_NUM` 遍历。黄金基线没有提供可复用的 TE 单寄存器读取接口。

因此，标准 ethtool register dump 虽然是驱动支持的接口，但读取范围远超单个 TE 位，且当前没有对整个寄存器范围逐项完成副作用/安全性审计。按本项目既定边界，不将它用于本轮 TE 观察；不以“接口是只读/标准接口”为理由放宽读取范围。

## 2. 寄存器定义

固定源码中的定义：

- `GMAC_CONFIG = 0x00000000`
- `GMAC_CONFIG_TE = BIT(1)`
- `GMAC_CONFIG_RE = BIT(0)`

TE 的 bit 定义属于源码静态事实，不是 Panther 实机当前 TE 值的证据。即使未来直接读到 TE=1，也只说明 MAC 配置寄存器的发送使能位为 1；不能证明 RGMII TXC/TXD/TX_CTL 波形、RTL8211F PHY 编码或 MDI 差分发送成功。

## 3. 6.18.63：标准 ethtool register dump 的实际读取范围

固定 Linux 源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`。

### 3.1 ethtool 回调

`drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c`：

- `stmmac_ethtool_get_regs_len()` 对 GMAC4 返回 `GMAC4_REG_SPACE_SIZE`。
- `stmmac_ethtool_gregs()` 依次调用：
  - `stmmac_dump_mac_regs(priv, priv->hw, reg_space)`
  - `stmmac_dump_dma_regs(priv, priv->ioaddr, reg_space)`
- 随后将 GMAC4 DMA channel 区域复制到 ethtool 约定的 DMA dump 区域。

该回调没有 offset/mask 参数，也没有只读取 `GMAC_CONFIG` 的专用分支。

### 3.2 DWMAC4 MAC dump

`drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c` 中的 `dwmac4_dump_regs()`：

- 获取 MAC 寄存器基址 `hw->pcsr`；
- 循环 `i = 0 .. GMAC_REG_NUM - 1`；
- 对每个索引执行 `readl(ioaddr + i * 4)` 并写入 dump buffer。

所以通过 `ethtool -d` / `get_regs` 读取 TE，会同时读取整个定义范围的 MAC registers，并伴随 DMA register dump；这不符合“只观察一个已知状态位”的窄范围要求。

## 4. 6.18.63：STMMAC debugfs 实际暴露内容

固定源码：`drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`，`CONFIG_DEBUG_FS` 分支。

STMMAC 初始化时创建：

- `/sys/kernel/debug/stmmaceth/<ifname>/descriptors_status`（0444）
- `/sys/kernel/debug/stmmaceth/<ifname>/dma_cap`（0444）

源码行为：

- `descriptors_status` 输出 RX/TX descriptor ring 的地址与 des0..des3；接口未 IFF_UP 时直接不输出 ring。已有专项审计指出，活动 DMA 场景下它不是带锁的一致性快照，不能高频轮询。
- `dma_cap` 输出硬件 capability 缓存值，不读取 `GMAC_CONFIG.TE`。
- 这两个文件均没有读取 `GMAC_CONFIG` 的代码路径，也没有 TE 字段。

R1 的真实构建配置审计（报告：`PANTHER-X2-B2-1-TX-TRACE-OBSERVABILITY-AUDIT-20261125.md`）记录 `CONFIG_DEBUG_FS=y`。但该配置事实不等于设备端 debugfs 当前已挂载，更不能把其他 debugfs 文件的存在推断成 TE 接口存在。

## 5. 与黄金基线交叉核对

固定源码端点：

- 6.1.65：`unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`
- 6.1.116：`unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`
- 6.18.63：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`

| 审查项 | 6.1.65 | 6.1.116 | 6.18.63 |
|---|---|---|---|
| `GMAC_CONFIG` / TE 位定义 | `0x0` / bit 1 | `0x0` / bit 1 | `0x0` / bit 1 |
| ethtool `get_regs` | MAC + DMA dump | MAC + DMA dump | MAC + DMA dump |
| DWMAC4 MAC dump | 遍历 `GMAC_REG_NUM` | 遍历 `GMAC_REG_NUM` | 遍历 `GMAC_REG_NUM` |
| TE 单寄存器 ethtool/sysfs/debugfs 入口 | 未发现 | 未发现 | 未发现 |

黄金版本的 `stmmac_ethtool_gregs()` 同样调用 MAC 与 DMA dump；`dwmac4_dump_regs()` 同样遍历寄存器范围。因此没有可从黄金版本直接继承的窄读取方法，也没有发现 6.18.63 独有的 TE 读取接口退化。

## 6. 当前可用接口与本项目安全边界

| 接口 | 是否存在 | 是否能单独读取 TE | 本轮决定 |
|---|---|---|---|
| 标准 ethtool `get_regs` | 是 | 否；读取整个 MAC dump 并伴随 DMA dump | 不用于本轮 TE 检查 |
| STMMAC debugfs `descriptors_status` | 源码支持 | 否；只读取 descriptor ring | 不适用，且不高频轮询 |
| STMMAC debugfs `dma_cap` | 源码支持 | 否；输出 capability 缓存 | 不适用 |
| STMMAC 专用 TE sysfs/debugfs/ethtool statistic | 未发现 | — | 不存在可确认的现成窄接口 |
| `devmem` / 任意 MMIO 映射 / dummy-syscon debugfs | 可人为实现或调用 | 可能 | 明确禁止，不采用 |

这里的“未发现”限定于本次固定版本中审查的 STMMAC/DWMAC4 ethtool、core 与 main/debugfs 路径；不声称穷尽所有外部厂商私有补丁或运行时私有工具。但目前没有证据表明 Panther X2 的目标驱动提供了额外的受支持 TE 单项接口。

## 7. 决策与后续

- [x] 固定 6.18.63 源码确认 TE 位定义。
- [x] 审查 6.18.63 ethtool register dump 的调用链与读取范围。
- [x] 审查 6.18.63 STMMAC debugfs 文件清单及各自内容。
- [x] 对照 6.1.65 与 6.1.116 黄金基线。
- [x] 核对已有 R1 构建报告中的 `CONFIG_DEBUG_FS` 状态，并保留其构建范围边界。
- [x] 确认当前没有合适的现成窄范围 TE 读取接口。
- [ ] Panther TE 单项/帧内同步 readback：未执行；现有 N8-5 发送后宽 dump 已在 §9 事后解码为 TE=1/RE=1，但不覆盖目标帧瞬间。
- [ ] RGMII/PHY 物理发送测量：不属于本轮范围，仍未验证。

**当前决策：没有可用的 TE 单项安全读取接口；不发起新的实机读取。** 但 N8-5 已有的发送后宽范围 dump 可供事后解码，详见 §9。该证据只覆盖发送后快照，不覆盖目标帧精确发送窗口。不得重复执行 ethtool 全寄存器 dump、devmem、dummy-syscon debugfs 或无边界寄存器读取。

若后续确实需要 TE 运行态证据，应先单独设计一个由 STMMAC/DWMAC4 驱动拥有、严格限定为单个 `GMAC_CONFIG` 读取并只输出 TE bit 的只读诊断路径；在设计审查、构建验证和明确授权前，不实现、不构建、不部署。即便该路径最终读得 TE=1，也只提升“MAC transmitter enable”这一节点的证据等级，不改变 RGMII、PHY、MDI 和端到端节点状态。

## 8. 固定源码链接

### Linux 6.18.63

- [dwmac4.h](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4.h)
- [dwmac4_core.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [stmmac_ethtool.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c)
- [stmmac_main.c](https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/net/ethernet/stmicro/stmmac/stmmac_main.c)

### 黄金基线 6.1.65 / 6.1.116

- [6.1.65 dwmac4_core.c](https://github.com/unifreq/linux-6.1.y/blob/4428b96f34a16e9a0beeed1dcb0ae3d4326145fc/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [6.1.65 stmmac_ethtool.c](https://github.com/unifreq/linux-6.1.y/blob/4428b96f34a16e9a0beeed1dcb0ae3d4326145fc/drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c)
- [6.1.116 dwmac4_core.c](https://github.com/unifreq/linux-6.1.y/blob/5eb841b59d6ead6e264163785a634e78f0253c8e/drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c)
- [6.1.116 stmmac_ethtool.c](https://github.com/unifreq/linux-6.1.y/blob/5eb841b59d6ead6e264163785a634e78f0253c8e/drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c)

### Panther X2 项目证据

- [Project A TX 红橙绿状态图（2026-12-01）](PANTHER-X2-PROJECT-A-TX-RED-AMBER-GREEN-STATUS-20261201.md)
- [Project A TX 追踪观测能力审计（2026-11-25）](../2026-11/PANTHER-X2-B2-1-TX-TRACE-OBSERVABILITY-AUDIT-20261125.md)


## 9. 2026-12-06 对 N8-5 既有 dump 的事后解码（非新增读取）

N8-5 报告 §11.3 保存的发送后 `GMAC Reg0=0x08072203`，按固定 6.18.63 `dwmac4_dump_regs()` 的 `ioaddr+i*4` 映射，Reg0 对应 `GMAC_CONFIG` offset 0。位定义 TE=bit1、RE=bit0，故发送后快照 TE=1、RE=1；DM=1、PS=0/FES=0、LM=0，与 1000Mbps Full、MAC loopback 关闭相符。

与 N8-5 `dwmac4_dma_start_tx` 的 `P2_START_TE=1` trace 合并，接口 TX start 和发送后两个观察点均 TE=1。**目标帧 2338.758465 的精确发送窗口仍无同步 TE 读回**，不能证明帧内每一时刻 TE 恒为 1。该事后解码不改变本报告“无 TE 单项安全读取接口”的结论，也不证明 GMII/RGMII 引脚输出。
