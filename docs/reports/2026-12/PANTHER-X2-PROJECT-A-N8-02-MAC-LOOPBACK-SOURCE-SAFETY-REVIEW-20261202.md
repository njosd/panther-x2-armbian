# Panther X2 Project A — N8-02 DWMAC4 MAC internal loopback 源码与风险审查

- 日期：2026-12-02
- 阶段：N8-02（设计/源码审查；未进入实机执行）
- 固定目标源码：Linux 6.18.63，`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 参照：Project A N7 实机归档、N8-01 EEE ON/OFF 实机归档、既有 TE 生命周期及 TE 只读接口审计
- 设备操作：未连接 Panther X2；未运行 ethtool self-test；未设置 MAC loopback；未读写 MMIO；未修改网络配置、驱动、内核或 DTB
- 结论：**DWMAC4 MAC loopback 硬件控制路径存在；但标准 ethtool offline self-test 会运行整套测试，不是可接受的 N8-02 单项入口。N8-02 暂不准入实机执行。**

## 1. N8-02 要回答的问题

N8-02 目标是验证 DWMAC4 MAC 内部 TX→RX 环回路径，尽量绕开外部 RGMII、RTL8211F PHY、MDI、线缆和对端设备。

成功结果可支持：
- MAC 内部 loopback 控制可用；
- 目标帧能够通过内部 TX→RX 路径到达驱动接收侧；
- 结合 RX descriptor、DMA 与接收包校验，可证明更大范围的 MAC/DMA 内部路径工作。

成功结果不能证明：
- MAC→PHY 的 RGMII TXC/TXD/TX_CTL 波形正确；
- PHY 已将帧编码并从 MDI 发出；
- 线缆、交换机和对端接收正常。

失败结果也不能直接等同于 MAC 硬件故障；必须先排除 loopback 模式不适配、RX ring/过滤条件、PHY/link 前置条件、驱动测试入口和测试帧接收条件。

## 2. 6.18.63 源码确认

固定源码文件：
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c`
- `drivers/net/ethernet/stmicro/stmmac/dwmac4.h`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c`

### 2.1 DWMAC4 硬件 loopback 控制位

`dwmac4_core.c` 中的 `dwmac4_set_mac_loopback(ioaddr, enable)`：
- 读取 `GMAC_CONFIG`；
- enable 时设置 `GMAC_CONFIG_LM`；
- disable 时清除 `GMAC_CONFIG_LM`；
- 写回同一个 `GMAC_CONFIG`。

这是对 MAC 配置寄存器的 read-modify-write，只修改 LM 字段；既有 TE 生命周期审计也确认该路径保留其他位（包括 TE）。DWMAC4 ops table 将该函数挂接到 `.set_mac_loopback` callback。

这证明固定源码提供了硬件 loopback 控制回调，不证明 Panther 当前运行时 LM 值，也不证明实机执行时寄存器写入成功。

### 2.2 驱动内置 MAC loopback 测试的数据路径

`stmmac_selftests.c` 的 `stmmac_test_mac_loopback()` 调用 `__stmmac_test_loopback()`：
1. 创建驱动自检 UDP 测试 skb，目的 MAC 为 netdev 当前 MAC 地址；
2. 注册仅用于接收校验的 packet_type handler；
3. 使用 `dev_direct_xmit()` 注入测试 skb；
4. 等待接收侧 handler 收到帧；
5. 校验目的/源 MAC、IP 协议、UDP 目的端口、固定 magic 和测试 ID；
6. 成功返回 0，超时返回 `-ETIMEDOUT`。

该方法不只是设置 LM 位；它还需要发送路径、MAC 内部环回、RX DMA/descriptor、接收侧 packet_type 分发和测试帧校验共同工作。因此，N8-02 结果应准确命名为“MAC 内部 loopback TX→RX 测试”，不能将它描述为纯粹只测 MAC TX。

### 2.3 自检运行前置条件与控制流程

`stmmac_selftest_run()`：
- 只接受 `ETH_TEST_FL_OFFLINE`；
- 要求 `netif_carrier_ok(dev)`；
- 等待 TX queues drain 200 ms；
- 调用 `stmmac_set_mac_loopback(..., true)`；
- 遍历整个 `stmmac_selftests[]`；
- 遍历结束后调用 `stmmac_set_mac_loopback(..., false)`。

内置表不止 MAC Loopback，还包括 MMC Counters、EEE、Hash/Perfect/Multicast/Unicast filters、Flow Control、RSS、VLAN/SVLAN、RX parser、SA insertion/replacement、Jumbo、Split Header、TBS 等项目。

## 3. 关键安全发现：禁止把 `ethtool -t eth0` 当作 N8-02 单项测试

6.18.63 的 ethtool `.self_test` callback 指向 `stmmac_selftest_run()`。该函数遍历整个自检表，没有用户态“只运行第一个 MAC Loopback 项”的选择参数。

因此：
- `ethtool -t eth0` 会触发 offline self-test 套件，而不是只触发 MAC Loopback；
- 自检套件中有临时修改 MAC filter、multicast/unicast address、promiscuity、flow-control、RSS、VLAN 等运行状态的测试；
- offline self-test 期间网络服务可能受影响；
- 本项目当前只需要 N8-02 单项，不能接受将整套自检引入测试变量。

**决策：不运行 `ethtool -t eth0`，不以其结果代表 N8-02。**

另外，源码的正常收尾是在所有测试循环结束后才清除 LM。若启用 loopback 后发生不可恢复的系统异常/掉电，不能依赖用户态脚本保证自动恢复。未来任何窄化测试入口必须把 LM 清除作为明确的必经收尾，并设计失败/中止恢复路径。

## 4. 当前不可采用的替代方式

| 方法 | 决策 | 原因 |
|---|---|---|
| `ethtool -t eth0` | 禁止作为 N8-02 | 会运行整套 offline self-test，不是单项 |
| `devmem` / 任意 MMIO 写 LM | 禁止 | 绕过驱动锁、状态管理和生命周期；可能与 MAC/队列并发访问冲突 |
| 临时 sysfs/debugfs 写寄存器 | 禁止 | 当前没有受支持的窄 loopback 控制接口；自行暴露写入口需另行设计/审查 |
| 手工重置 PHY/接口后写 LM | 不采用 | 会扩大影响面，并混入 PHY reset、link renegotiation 等变量 |
| 直接运行整套自检后只看第一项结果 | 禁止 | 其余测试仍会执行，不能靠忽略输出消除副作用 |

## 5. 推荐的最小化 N8-02 方案（仅设计，未实施）

若继续推进，优先设计一个**只执行 MAC Loopback 一项**的受控入口，复用固定 6.18.63 内核已有的 `stmmac_test_mac_loopback()` 测试逻辑，而不是自行用任意 MMIO 写寄存器。

建议设计约束：
1. 入口只允许指定 `eth0`，并确认它绑定目标 stmmac/DWMAC4 设备。
2. 执行前确认 netdev 已 UP、carrier=1、1Gbps Full；保留接口 MAC、EEE、队列、MTU、地址和路由原状。
3. 等待 TX 队列排空；记录测试前 EEE/link/carrier、关键 TX/RX counters 与设备日志基线。
4. 只启用 LM，发送一帧有唯一 marker/sequence 的小帧，并等待本机接收侧确认；不要运行其他 selftest 项。
5. 测试后无论 PASS、timeout 或普通错误，都必须清除 LM；清除后检查原有 link、EEE、carrier 是否恢复。
6. 必须有执行超时和人工中止后的恢复说明；若驱动/内核卡死或掉电，不能假定 LM 自动清除。
7. 记录 TX 与 RX 侧证据，区分 skb 注入、TX descriptor、RX descriptor、接收 handler；不把单一 MMC counter 增长作为完整 PASS。
8. 不将 loopback 测试结果解释为 RGMII/PHY/外部线路 PASS。

实现选择尚待进一步审查：
- 首选：在驱动自检代码中增加明确的“仅 MAC Loopback”受控测试入口，并确保只调用单项测试；
- 备选：构建单独的诊断内核/模块，但必须确认是否能安全访问 STMMAC 私有状态和 callback；不能用外部模块直接猜测或映射 MAC 寄存器。
- 不建议新增常驻通用寄存器写接口。

## 6. 实机准入前仍需补齐的证据

| 项目 | 当前状态 | 准入要求 |
|---|---|---|
| Panther 实际 MAC HW version / ops 分支 | N7 归档未记录 | 从已有启动日志/驱动信息中查证；不为此重复发包 |
| 内核是否包含 `CONFIG_STMMAC_SELFTESTS` 及相关自检代码 | 需核对最终 3E 内核配置/构建证据 | 只读审查现有 build config/artifact；不能假定内置 |
| 6.18.63 的单项测试入口 | 不存在已确认的用户态单项选择接口 | 设计/审查最小化入口 |
| LM 设置/清除恢复路径 | 源码 callback 已确认；实机恢复未验证 | 受控入口须保证 cleanup，并具备失败处理 |
| RX ring/descriptor 基线 | N7 主要记录 TX descriptor，G6-A 前置证据仍有 INCOMPLETE 项 | 复用已有证据；仅补真正缺失且有区分度的只读证据 |
| 运行时 EEE/link 状态 | N8-01 完成后 EEE 已恢复 enabled-active，1Gbps Full，carrier=1 | 执行前再次核对，不提前改变状态 |

## 7. N8-02 当前决定与下一步

**当前状态：SOURCE REVIEW COMPLETE / HARDWARE EXECUTION BLOCKED。**

已确认：
- DWMAC4 LM loopback 控制回调存在；
- 驱动提供 MAC Loopback 自检逻辑；
- 自检需要 TX→内部 loopback→RX 接收校验；
- 标准 ethtool offline self-test 会遍历整个自检套件，不能安全地作为单项 N8-02 入口。

未执行：
- 未运行 `ethtool -t`；
- 未启用 LM；
- 未发测试帧；
- 未读取或写入任何寄存器；
- 未修改设备配置或构建新内核。

**下一步只做一个工作：** 审查最终 3E 运行内核的配置/构建证据，确认 `CONFIG_STMMAC_SELFTESTS`、selftests 编译条件和相关对象是否实际包含；随后再设计“仅 MAC Loopback 单项”的最小入口。没有完成入口审查与独立授权前，不在 Panther 实机执行 N8-02。

## 8. 依据文件

- Project A N7 实机归档：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md`
- N8-01 EEE ON/OFF 实机归档：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-01-EEE-ON-OFF-RESULTS-20261202.md`
- DWMAC4 TE 生命周期审计：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md`
- TE 只读接口审计：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md`
- RGMII TX 物理观测可行性评估：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-RGMII-TX-PHYSICAL-OBSERVABILITY-ASSESSMENT-20261202.md`
- 固定 Linux 6.18.63 源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
