# Panther X2 Project A：6.18.63 启动日志与黄金基线逐次对照（2026-12-06）

## 1. 目的与范围

把可重新打开的 6.18.63 启动记录与 6.1.116 完整黄金基线、6.1.65 黄金基线报告逐项比较，核实 GMAC/STMMAC/PHY 初始化是否有差异，尤其确认 FRPSEL / `Enabling HW TC` / RX Parser 是否实际启用。

本报告只使用已提供并归档的日志、历史报告和固定源码；没有访问 Panther、没有新设备读取、没有寄存器 dump、没有发送测试帧。

## 2. 证据文件

| 版本/日期 | 证据文件 | 完整性与边界 |
|---|---|---|
| 6.1.65-ophub（2026-11-24） | [完整脱敏串口启动日志](../../evidence/boot/2026-11-24-panther-x2-6.1.65-original-tf-boot-redacted.log)；[基线报告](../2026-11/PANTHER-X2-6.1.65-ORIGINAL-TF-BOOT-ETHERNET-BASELINE-20261124.md) | 完整日志 1,045 行 / 68780 bytes；SHA256 `b12607df1aed27a682d13cc09597965a70c74df741595bc5bb2e9db84d859063`。包含 DDR、SPL/U-Boot、Linux 启动、systemd、GMAC/PHY、链路建立至登录提示。 |
| 6.1.116-ophub（2026-11-17） | [panther-eth-baseline-redacted.txt](../../evidence/network/panther-eth-baseline-redacted.txt) | 已脱敏的完整基线采集，包含 kernel boot dmesg、GMAC/PHY、ethtool、统计和网络状态。 |
| 6.18.63（2026-12-03） | [N8-2 kernel boot extract](../../evidence/boot/2026-12-03-panther-x2-6.18.63-n8-2-kernel-boot-redacted.log) | 从 841 行 N8-2 transcript 提取完整 kernel boot dmesg block，从 Booting Linux 到最后记录的 11.586742s 启动消息；后续 N8-2 测试命令和 register dump 未重复归档。SHA256（脱敏 boot block，不含头部）：`1a028b0e8afb0b0868babe7a89afa1bb4c4f4264b214287839372fee303e3acf`。 |
| 6.18.63（2026-12-04） | [G5-A2 / 3E BL-02 full transcript](../../evidence/boot/2026-12-04-panther-x2-6.18.63-g5-a2-3e-bl02-uart-redacted.log) | 完整提供的启动与 post-boot read-only transcript，行结束符归档时标准化；包含完整 kernel boot/GMAC probe 段。SHA256（脱敏 transcript body，不含头部）：`223bf7a8b4d5e92578a901f14dbe81fe39ee8d31c1ad663b81f94897626779ac`。 |
| 6.18.63（2026-12-05） | [G5-A2 / 3E UART full transcript](../../evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log) | 完整提供的 SPL/U-Boot、Linux startup 与 3E BL-02 shell transcript；该基线阶段 eth0 保持 DOWN。SHA256（整个脱敏文件）：`f7b9571ce0c4bc13f125f94529377fc71cf87c53fee2101b48a7e718394adc45`。 |

## 3. GMAC / PHY 初始化逐项对照

| 检查项 | 6.1.65 报告 | 6.1.116 完整基线 | 6.18.63 12/03 | 6.18.63 12/04 | 6.18.63 12/05 |
|---|---|---|---|---|---|
| GMAC 节点 | `fe010000`，`rk_gmac-dwmac` | `fe010000.ethernet`，`rk_gmac-dwmac` | 相同节点/驱动 | 相同节点/驱动 | 相同节点/驱动 |
| MAC compatible / IP | `rockchip,rk3568-gmac` / `snps,dwmac-4.20a` | Synopsys ID `0x51`，DWMAC4/5 | Synopsys ID `0x51`，DWMAC4/5 | Synopsys ID `0x51`，DWMAC4/5 | Synopsys ID `0x51`，DWMAC4/5 |
| PHY interface | RGMII | RGMII | RGMII | RGMII | RGMII |
| TX/RX delay | TX `0x30` / RX `0x10` | TX `0x30` / RX `0x10` | TX `0x30` / RX `0x10` | TX `0x30` / RX `0x10` | TX `0x30` / RX `0x10` |
| Clock direction | input from PHY | input from PHY | input from PHY | input from PHY | input from PHY |
| DMA / checksum capability | 报告确认 DMA/GMAC 正常 | DMA HW capability、RX checksum、TX checksum | 同样支持 | 同样支持 | 同样支持 |
| RFS | 摘要未逐行列出 | `Enabled RFS Flow TC (entries=10)` | `Enabled RFS Flow TC (entries=10)` | `Enabled RFS Flow TC (entries=10)` | `Enabled RFS Flow TC (entries=10)` |
| TSO | 摘要未逐行列出 | supported / feature enabled | supported / feature enabled | supported / feature enabled | supported / feature enabled |
| PHY | RTL8211F，ID `0x001cc916` | RTL8211F，MDIO addr 0 | RTL8211F | RTL8211F | RTL8211F |
| Link state | 1000Mb/s Full，DHCP 成功 | 1000Mb/s Full，flow control rx/tx，DHCP 成功 | N8-2 诊断启动记录 | BL-02 baseline 中 eth0 DOWN | BL-02 baseline 中 eth0 DOWN；之后 N8-5 独立运行记录 link 1000/full |

注：12/03、12/04、12/05 三份 6.18.63 记录来自不同 build timestamp / boot session；它们不是同一份 dmesg 的重复复制。12/03 是 N8-2 transcript 中的完整 kernel boot block，12/04 与 12/05 为独立 G5-A2/3E 启动记录。

## 4. FRPSEL / RXP 实际启用情况

固定 6.18.63 源码调用关系：

```text
stmmac_tc_init()
  ├─ tc_rfs_init()              -> "Enabled RFS Flow TC (entries=10)"
  └─ if (!dma_cap.frpsel)
       return 0
     else allocate tc_entries
       -> "Enabling HW TC ..."
       -> stmmac_rxp_config() on interface open
```

**关键区分：** `Enabled RFS Flow TC (entries=10)` 只证明 RFS 初始化，不证明 FRP/RXP 已启用。只有 FRP capability 允许且 `tc_entries` 分配成功，才进入 HW TC / RX Parser 配置路径。

逐份检索结果：

| 记录 | `Enabled RFS Flow TC` | `Enabling HW TC` | `RX Parser` |
|---|---:|---:|---:|
| 6.1.116 完整基线 | 有 | 未见 | 未见 |
| 6.18.63 12/03 boot extract | 有 | 未见 | 未见 |
| 6.18.63 12/04 full transcript | 有 | 未见 | 未见 |
| 6.18.63 12/05 full transcript | 有 | 未见 | 未见 |
| 6.1.65 full boot log | 有 | 未见 | 未见 |

三份独立 6.18.63 完整启动记录均包含完整 GMAC probe 区段和 RFS 行，却没有 HW TC/RX Parser marker；6.1.116 完整黄金日志也相同。由于源码中 `Enabling HW TC` 与 `tc_entries` 分配成功路径相连，这组重复证据强烈表明上述 6.18.63 启动中没有建立 FRP/RXP 配置，也没有证据表明 `dwmac5_rxp_config()` 在这些运行中被调用。

**结论：** P4-C 的 RXP 整寄存器恢复覆盖 TE 条件性竞态仍然存在于源码，但在已观察的 6.18.63 与 6.1.116 Panther boot 中没有运行时触发证据；应从当前 TX 故障主候选降为低优先级/未观察到的条件性路径。6.1.65 因当前仓库只有摘要报告，不能对 marker 缺失作断言。

## 5. 当前可成立的结论

1. 6.18.63 三个独立启动记录与 6.1.116 黄金基线在 GMAC IP、RGMII、TX/RX delay、PHY 识别、DMA/checksum capability、RFS 和 TSO 初始化上高度一致；没有发现启动阶段 GMAC/PHY 初始化配置的明显版本差异。
2. RFS 与 RXP 是不同功能路径。不能把 RFS 日志当作 RXP 启用证据。
3. 已有日志不支持“6.18.63 启动时 RXP parser 被配置并覆盖 GMAC_CONFIG.TE”的假设；该候选已降级。
4. 6.1.65 完整启动日志确认相同的 RTL8211F/RGMII/1000Mb/s Full 正常基线；日志中存在 `Enabled RFS Flow TC (entries=10)`，但未找到 `Enabling HW TC` 或 `RX Parser` marker，因此该次启动没有 FRP/HW TC/RX Parser 已配置的日志证据。
5. 启动配置一致并不能解释 N8-5 对端未捕获帧。当前主线继续聚焦 N8-5 已到达的 MAC TX accounting 之后：GMII TX protocol engine、MTL TXPAUSED / pause 状态、LPI 状态与 RGMII 输出边界。

## 6. 操作与证据边界

- 本次只读取已有 Library/Project 文件和仓库文件；上传的 12/03、12/04 启动记录均已脱敏。
- 不要求用户重复上传已有日志。
- 不重新执行 N7/N8-2/N8-3/N8-5，不发送新帧，不写 PHY/MDIO/GRF/CRU/PMIC 寄存器，不使用 devmem，不 mount debugfs。
- 后续若发现新的日志缺口，先确认它是否会改变 TX 故障判断；只有确有必要才新增脱敏归档。
