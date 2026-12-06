# Panther X2 Project A：RTL8211F PHY PCS Internal Loopback 设计与单次验证计划（2026-12-03）

> **状态更新（2026-12-06）：本文件仅保留为历史设计计划，已由 [N8-3 实机尝试报告](PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md) 取代。三次裸写 MDIO 尝试均未形成有效 PCS 数据路径测试，既非 PASS 也非 FAIL。用户已决定不再安排新的 PHY loopback、硬件测试、寄存器写入或物理测量；不得将下文步骤作为当前执行指令。后续只做 N8-7 软件分析与已有日志/源码差分。**


- 日期：2026-12-03
- 目标板：Panther X2 / RK3566
- 当前已观测 PHY：Linux PHY driver `RTL8211F Gigabit Ethernet`，MDIO address 0，PHY ID `0x001cc916`
- 精确芯片后缀/修订：**尚未从芯片丝印或板级 BOM 核实**；下述寄存器语义依据 RTL8211F(I)/RTL8211FD(I) CG datasheet，执行前须核对器件变体兼容性
- 状态：**设计方向确认；尚未在设备执行；等待恢复 3E BL-1、只读核对与单次测试授权**

## 1. 目标与边界

N8-2 测试的是 RK3566 DWMAC MAC 内部回环，失败结果为 `rx_seen=0 length_ok=0 data_ok=0`、`-ETIMEDOUT`。它没有经过 RTL8211F 的数据回环路径。

下一项改为 RTL8211F PHY PCS internal loopback，目标路径：

```text
RK3566 DWMAC TX
    -> RK3566 RGMII TX pins
    -> RTL8211F RGMII receive / PCS loopback path
    -> RTL8211F RGMII TX path
    -> RK3566 RGMII RX pins
    -> RK3566 DWMAC RX / RX DMA
```

这会跨越 RK3566 与 RTL8211F 之间的 RGMII 数字接口，并经过 PHY 内部 PCS loopback；不会经过 PHY 的模拟 MDI 线路侧、变压器/磁性器件、网线或对端设备。

因此：
- PHY PCS loopback PASS：证明该次条件下 MAC TX、RGMII TX、PHY PCS loopback、RGMII RX、MAC RX/DMA 形成可工作的数字回环路径。
- PHY PCS loopback FAIL：仍需按发送、RGMII、PHY loopback、接收和状态管理逐层定位；不能直接判定 PHY 芯片损坏。
- PASS/FAIL 均不能证明 PHY 的模拟发送器、MDI 差分输出、磁性器件、网线或交换机端口工作正常。

## 2. RTL8211F 寄存器依据

RTL8211F(I)/RTL8211FD(I) CG 数据手册的 BMCR（Clause 22 基本模式控制寄存器，寄存器 0）定义：

- BMCR bit 14：Loopback。
- bit 14 = 1：Enable PCS loopback mode。
- bit 14 = 0：Disable PCS loopback mode。
- 数据手册说明该 loopback 将 RGMII transmit data 路由到 RGMII receive data path。

参考资料：
- Realtek RTL8211F(I)-CG / RTL8211FD(I)-CG Datasheet，Track ID JATR-8275-15 Rev. 1.4，BMCR 表：<https://robu-prod-media.s3.ap-south-1.amazonaws.com/uploads/2025/08/C187932.pdf>
- 另一份 RTL8211F(I)/RTL8211FD(I) CG 数据手册镜像（BMCR 表相同）：<https://www.boardcon.com/download/RTL8211F-CG-Realtek.pdf>

**器件变体限制：** 当前 Linux PHY ID 和驱动名称支持 RTL8211F 系列识别，但不能仅凭 PHY ID 推断完整订货后缀、封装或硅修订。正式写寄存器前应先确认板上实际器件标识及对应数据手册。

## 3. Linux 6.18.63 phylib 路径审查

固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`。

- `drivers/net/phy/phy_device.c` 的 `genphy_loopback()` 实现标准 PHY loopback：启用时设置 `BMCR_LOOPBACK` 并按当前 speed/duplex 编码 BMCR，然后轮询 BMSR 的 link-status；禁用时清除 loopback 位并调用 `phy_config_aneg()`。
- `drivers/net/phy/phy.c` 的 `phy_loopback()` API 持有 `phydev->lock`，调用 PHY driver 的 `.set_loopback`（若未提供则回退 `genphy_loopback()`），并处理 link down/up 状态通知及 `loopback_enabled` 状态。
- 这比用户态直接写 MDIO BMCR 更合适：它通过 phylib 管理 PHY 锁和 link 状态，避免只改寄存器却让 phylib 状态机完全不知情。
- 但 `phy_loopback()` 是内核 API，不是一个通用用户态命令。当前 3E BL-1 是否提供可调用入口、RTL8211F 绑定的具体 PHY driver 是否覆盖 `.set_loopback`，仍需在固定内核源码与 BL-1 运行时确认。

重要实现细节：generic `genphy_loopback()` 会设置 loopback 和固定 speed/duplex 编码，并轮询 BMSR link status；关闭时清 loopback 并重新配置 autoneg。不能假定开启后 link/carrier 一定保持原样，也不能将原始 BMCR 其他位的逐位恢复视为已自动保证。测试设计必须记录开启前 BMCR、speed/duplex/autoneg 与 PHY link 状态，并在退出后确认恢复到 BL-1 原工作状态。

## 4. 单次测试方案（待确认 BL-1 接口后冻结）

### 4.1 前置只读检查

1. 确认已从 N8-2 切回 3E BL-1，记录 `uname -a`、启动镜像/DTB 身份和运行环境。
2. 确认 `eth0`、MDIO PHY address 0、PHY ID `0x001cc916`、实际 PHY driver 名称及 `phydev` 绑定。
3. 只读获取 BMCR（寄存器 0）、BMSR（寄存器 1）、当前 speed/duplex/autoneg/carrier；记录 BMCR 原值，禁止先写寄存器。
4. 确认 BL-1 上可用的受支持 PHY loopback 入口。优先使用 phylib `phy_loopback()` 管理接口；不把裸 MDIO 写入作为默认方案。
5. 确认单帧发送与 RX 捕获工具。RX 捕获必须排除 `PACKET_OUTGOING`/本机 TX tap，只有实际从 RX 路径收到的目标帧才能计为 PASS。

### 4.2 单次执行

- 测试期间暂停普通网络业务，明确告知会短暂中断链路。
- 记录开启前状态；通过 phylib loopback API 启用 PHY PCS loopback，记录返回码、BMCR readback、PHY link 和 netdev carrier。
- 发送一个唯一标识的 Ethernet 测试帧，目的 MAC 使用本机 MAC，接收端校验完整帧字节、长度及唯一序号。
- 不运行完整 `ethtool -t` suite，不重复发送多轮，不同时改变 RGMII delay、MAC loopback、EEE、速率或其他 PHY 厂商寄存器。
- 若启用 loopback 后 phylib API 返回失败、BMSR link-status 不满足、netdev carrier 不满足发送路径前置条件，立即停止；不得把“测试无法启动”记为数据路径 FAIL。

### 4.3 清理与恢复

- 无论 PASS、FAIL、超时或中途异常，都必须走统一清理路径关闭 PHY loopback。
- 通过 phylib API 禁用 loopback，检查 BMCR bit 14 清零、autoneg/speed/duplex 恢复、PHY link/carrier 回到原状态。
- 若状态未恢复，不继续网络测试；保留现场并停止，先分析恢复方式。不得通过随意 PHY reset 或写入猜测值处理。
- 测试结束后重新检查 BL-1 原有网络状态与关键服务。

## 5. 主要风险与停止条件

| 风险 | 控制 |
|---|---|
| PHY 精确后缀未知 | 写寄存器前确认丝印/BOM/数据手册变体 |
| phylib loopback 会改变 BMCR speed/duplex/autoneg 行为 | 记录原状态；使用 phylib API；执行后验证恢复 |
| loopback 模式下 link/carrier 行为不同 | 先验证 API 返回及 link 状态；carrier 不满足发送条件即停止，不误判数据路径 |
| 用户态直接 MDIO 写绕过 phylib 状态管理 | 不作为首选；优先 kernel phylib API |
| RX 捕获误把本机 TX tap 当作回环成功 | 明确过滤 outgoing packet，只认真实 RX |
| 普通网络业务被中断 | 事前暂停业务，单次测试，完成后恢复 |
| 测试失败后 PHY 留在 loopback | 强制清理并读回 BMCR bit 14；恢复失败即停止后续操作 |

## 6. 当前决策

**下一步不是立即写 BMCR，也不是直接执行 `ethtool -t`。**

先恢复 3E BL-1。然后只做只读核对：精确 PHY 变体、驱动绑定、BMCR/BMSR、phylib loopback 可调用路径、BL-1 现有测试工具。确认后再冻结一个单次 PHY PCS loopback 实施方案，并在执行前明确中断影响及恢复步骤。

本报告是设计/源码审查计划；尚未在 Panther X2 上启用 PHY loopback、写入 MDIO、发送测试帧、构建或部署任何新镜像。
