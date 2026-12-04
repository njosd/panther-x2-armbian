# Panther X2 Project A — N8-02 单项 MAC Loopback 诊断入口设计

- 日期：2026-12-02
- 阶段：设计审查；未实现、未构建、未部署
- 目标内核：Linux 6.18.63+（当前实机配置已确认 `CONFIG_STMMAC_SELFTESTS` 未启用）
- 源码基准：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 当前实机：Panther X2 / RK3566，`eth0`，DWMAC4，EEE 已恢复 ON/active，1Gbps Full，carrier=1（N8-01 结束时状态）
- 本文不授权构建、写卡、刷机或实机 loopback。

## 1. 目标与明确排除项

目标：在诊断内核中提供一个**只执行一次 DWMAC4 MAC internal loopback 测试**的入口，复用 STMMAC 原有测试帧构造与接收校验逻辑。

不做：
- 不运行完整 `ethtool -t` offline selftest suite；
- 不改变 PHY loopback、EEE、速率/双工、MTU、MAC 地址、过滤器或网络地址；
- 不通过 `devmem`、debugfs 通用寄存器接口或用户态任意 MMIO 写 LM；
- 不在当前常驻 3E 内核直接试验；
- 不把 MAC loopback PASS 解释为 RGMII、PHY 或外部线路 PASS。

## 2. 固定源码路径确认

固定源码文件 SHA：
- `stmmac_selftests.c`: `5571201356f154a5d4663c156d7b148b969462da`
- `stmmac_ethtool.c`: `c616a1c95e5dde044c4d5914b9da12aabb80a3e1`
- `stmmac.h`: `b76acfe0d958be6ffbca54374dfa9981590a8c14`
- `dwmac4_core.c`: `259e2ebed8c14dfdb9318da9be03c5f1dc9b1284`

### 2.1 可复用的单帧测试逻辑

`stmmac_test_mac_loopback()` 在 `stmmac_selftests.c` 中是 static：
- 设定目标 MAC 为 netdev 当前 MAC；
- 调用 `__stmmac_test_loopback()`；
- helper 构造 UDP 测试 skb，注册本机 packet_type 接收校验 handler；
- 使用 `dev_direct_xmit()` 发送；
- 等待 completion，校验目的 MAC、IP/UDP、magic 和测试 ID；
- 默认超时 `STMMAC_LB_TIMEOUT` 为 200ms；
- cleanup 路径移除 packet handler 并释放测试私有结构。

该函数不是可由外部模块直接调用的导出 API。不能假设单独编译一个外部模块即可复用它。

### 2.2 硬件 loopback 控制

DWMAC4 `dwmac4_set_mac_loopback()` 读取 `GMAC_CONFIG`，仅设置/清除 `GMAC_CONFIG_LM`，再写回寄存器。该 callback 由 DWMAC4 ops table 提供。

必须通过 STMMAC 驱动已有 `stmmac_set_mac_loopback()` wrapper 和设备私有状态调用；不得复制寄存器地址或在用户态写寄存器。

### 2.3 现有标准入口不可窄化

`stmmac_selftest_run()` 固定遍历 `stmmac_selftests[]` 的所有项。其前置条件包括：
- `ETH_TEST_FL_OFFLINE`；
- `netif_carrier_ok(dev)`；
- 等待 TX queues drain 200ms；
- 启用 MAC loopback；
- 执行完整数组；
- 最后关闭 MAC loopback。

因此 `ethtool -t eth0` 不是单项入口。不能通过只读取第一项结果来避免其他测试执行。

## 3. 推荐实现方向：诊断构建专用、设备绑定的 debugfs 单项触发器

在诊断内核中，为目标 stmmac netdev 增加一个**只接受固定触发字串**的 debugfs 文件，例如 `/sys/kernel/debug/stmmac/<device>/mac_loopback_once`。

要求：
1. 仅在 `CONFIG_DEBUG_FS` 且明确启用项目专用诊断 Kconfig 时编译/创建。
2. 文件只接受精确的 `run\n`，不接受寄存器地址、寄存器值、掩码、任意命令或接口名参数。
3. debugfs 节点绑定当前 netdev/stmmac_priv，不允许用户选择任意 MMIO base。
4. 只允许一次运行；通过 mutex 防止并发触发。
5. 只执行 `stmmac_test_mac_loopback(priv)`，不得调用 `stmmac_selftest_run()`。
6. 结果通过 write 返回值及只读 result 节点/内核日志报告；至少记录 PASS/FAIL、errno、测试耗时。
7. 不增加常驻系统的通用调试接口；项目专用入口只进入诊断内核，不进入最终常驻内核。

说明：debugfs 是诊断接口，不是稳定 ABI；此方案仅适合一次性诊断构建，不作为产品功能。

## 4. 执行状态机与恢复要求

建议实现严格状态机：

```text
IDLE
  -> PREFLIGHT
  -> QUIESCE_TX
  -> ENABLE_LM
  -> SEND_AND_VALIDATE_ONE_FRAME
  -> DISABLE_LM
  -> POSTCHECK
  -> DONE
```

错误路径均必须进入 `DISABLE_LM`，再进入 POSTCHECK。任何在启用 LM 后发生的普通错误/超时都不能直接 return。

### PREFLIGHT

只读验证：
- 设备仍是目标 DWMAC4 stmmac instance；
- netdev registered、UP、carrier=1；
- 不处于 reset、suspend、remove 或 shutdown；
- 确认 MAC loopback callback 存在；
- 诊断入口不与 ethtool selftest、link adjust、reset、remove 并发；
- 记录当前 EEE、speed、duplex、carrier、MAC 地址、MTU、TX/RX counters。

**carrier 约束特别说明：** 现有 `stmmac_selftest_run()` 要求 carrier=1，即使 MAC loopback 逻辑绕过外部线路，标准测试框架仍要求有效物理链路。本项目首轮复用该约束，不擅自删除，避免扩大差异。

### QUIESCE_TX

- 等待现有 TX 队列排空；
- 使用有上限的超时；
- 不停止/重启整个 netdev，不重置 DMA，不重置 PHY；
- 如果无法排空，退出，不启用 LM。

### ENABLE_LM

- 通过驱动现有 wrapper/callback 启用；
- wrapper 失败时不得继续发包；
- 成功后记录进入环回状态；
- 只有在确认成功后才标记 `lm_may_be_enabled=true`。

### SEND_AND_VALIDATE_ONE_FRAME

- 复用现有 `stmmac_test_mac_loopback()`；
- 单次发送，使用原有 200ms completion timeout；
- 接收校验只认可预期测试帧；
- 记录 TX injection 返回状态、接收 handler 是否命中、最终 errno；
- 不把 TX DMA completion 单独等同于 RX loopback 成功。

### DISABLE_LM（强制）

- 使用同一个驱动 wrapper/callback 清除 LM；
- 不允许只依赖脚本退出或用户态 finally；
- 若清除失败，记录严重错误并将测试判定为恢复失败；
- 在驱动内部完成，不能让用户态另发寄存器写操作补救。

### POSTCHECK

- 重新读取 link/carrier、EEE、speed/duplex；
- 确认 LM 已清除（只能通过驱动受控只读状态/寄存器读回路径；若不具备可信读回接口则记录“清除回调已调用，硬件位未独立读回”，不得虚报已读回）；
- 对照 MAC 地址、MTU、EEE 配置和 link 是否改变；
- 输出完整结果与 errno。

### 中止与掉电限制

- 内核崩溃、硬件挂死、掉电等不可恢复事件无法由软件 cleanup 保证复原；
- 因此诊断构建只能在可接受重启恢复的测试窗口运行；
- 重启后驱动 probe/core init 应按正常初始化重新配置 MAC，之后再核验 EEE/link；
- 不承诺“任何异常下绝对自动恢复”。

## 5. 关于 debugfs 实现的待审查风险

该方向尚未到可编码/准入阶段，还需审查：
- 当前 stmmac probe/remove 的 debugfs 创建/删除生命周期；
- debugfs 节点与 netdev unregister、设备 remove 的竞态；
- 设备锁、RTNL 与现有 link adjust/reset 路径的锁顺序，避免死锁；
- `stmmac_test_mac_loopback()` 及其 packet handler 是否可在新增调用上下文安全运行；
- 驱动是否必须在触发入口持有 RTNL，及其对 `dev_direct_xmit()` 的影响；
- 现有 callback wrapper 的返回值、锁和调用约束；
- debugfs disabled / partial init / probe failure 的清理路径。

若无法证明锁顺序与生命周期安全，不采用 debugfs 触发器，改为在驱动内部新增明确受控的测试 callback，但仍须只运行单项。

## 6. 不采用的替代方案

| 方案 | 决定 |
|---|---|
| `ethtool -t eth0` | 不用：运行整套测试 |
| 外部模块调用 static helper | 不用：helper 非导出且依赖 stmmac 私有结构 |
| 用户态 `devmem` 写 `GMAC_CONFIG.LM` | 禁止 |
| debugfs 通用寄存器读写器 | 禁止 |
| sysfs 稳定 ABI | 不用：一次性诊断不应新增产品 ABI |
| 修改常驻 3E 内核 | 不用：保持当前可启动基线冻结 |

## 7. 构建和验证分层

后续若通过锁/生命周期审查，按顺序推进：

1. **Patch review only**：只改诊断构建源码，当前运行系统不变。
2. **CI compile**：只编译相关 stmmac 对象和诊断内核，做 sparse/编译告警检查；不刷机。
3. **静态审计**：检查所有返回路径、超时路径、remove 并发和 LM cleanup。
4. **QEMU/模拟测试**：仅验证入口状态机、拒绝条件、并发保护与错误清理逻辑；QEMU 不能替代 Panther DWMAC4 实机环回证据。
5. **PREPARE-ONLY 工件**：独立于当前 3E 底包，明确标识诊断内核，不覆盖冻结底包。
6. **实机准入**：另行审查风险和授权后才可写入 SU08G 并启动；不得写 SN64G 或 eMMC。

## 8. 当前结论与下一步

**当前状态：N8-02 单项入口设计方向确定；尚未进入补丁编码。**

推荐方向为诊断构建专用、设备绑定、固定命令、只调用 `stmmac_test_mac_loopback()` 的 debugfs 单项触发器，但仍需完成 probe/remove 生命周期和锁顺序审查。

下一步工作应先审查：
1. stmmac debugfs 生命周期；
2. netdev RTNL / stmmac lock 顺序；
3. loopback callback wrapper 调用约束；
4. 在这些审查通过后，再形成最小 patch。

未授权前不改当前设备，不构建/刷写诊断内核，不执行 N8-02 实机环回。
