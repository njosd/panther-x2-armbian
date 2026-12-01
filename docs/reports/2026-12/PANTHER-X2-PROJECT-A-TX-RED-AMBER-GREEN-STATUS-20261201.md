# Panther X2 Project A：TX 红橙绿状态图（2026-12-01）

- 日期：2026-12-01
- 范围：Project B 已归档 TX 证据 + Project A G6-B/N7 单帧 trace + N7 后 MAC→PHY 源码审计
- 用途：当前 TX 故障边界与后续工作优先级图；替代此前仅以“驱动接受请求”作为绿色终点的旧版状态表达。
- 约束：本报告仅整理已有证据；不授权设备操作、寄存器访问、构建、写卡、驱动重载或系统修改。

## 1. 红橙绿状态图

颜色定义：

- **绿色（已验证）**：已有直接运行时证据支持该路径节点。
- **橙色（未闭合 / 证据不足）**：尚无足够直接证据证明该节点完成。
- **红色（端到端结果未通过）**：预期的对端交付结果没有被观察到。红色不等于已证明某个硬件组件损坏。

```mermaid
flowchart TD
    A[用户态 AF_PACKET / sendto]:::green
    B[Linux 网络核心 / skb]:::green
    C[netdev / stmmac_xmit]:::green
    D[DMA mapping：DMA_TO_DEVICE]:::green
    E[TX descriptor / OWN / tail pointer]:::green
    F[DWMAC4 writeback / skb reclaim]:::green
    G[GMAC transmitter enable：CONFIG.TE]:::amber
    H[MAC → RGMII：TXC / TXD / TX_CTL]:::amber
    I[RTL8211F PHY 接收与编码]:::amber
    J[PHY MDI 差分发送]:::amber
    K[交换机 / 对端物理接收]:::amber
    L[对端抓包：正确帧、内容与序列号]:::red

    A --> B --> C --> D --> E --> F --> G --> H --> I --> J --> K --> L

    classDef green fill:#dcfce7,stroke:#16a34a,color:#14532d,stroke-width:1.5px;
    classDef amber fill:#fef3c7,stroke:#d97706,color:#78350f,stroke-width:1.5px;
    classDef red fill:#fee2e2,stroke:#dc2626,color:#7f1d1d,stroke-width:1.5px;
```

**当前已确认的最后一个绿色节点：DWMAC4 descriptor writeback / skb reclaim。** 从该节点往后的 MAC transmitter enable、RGMII 波形、PHY 线侧发送及对端交付均未形成直接证据闭环。iMac 未捕获目标帧是端到端失败证据，但不能反推故障必然位于 PHY。

## 2. 绿色节点的证据

| 节点 | 证据来源 | 已验证内容 | 边界 |
|---|---|---|---|
| AF_PACKET / sendto | Project B 历史记录；Project A N7 | 测试帧提交成功；N7 sendto 返回 64，errno=0 | 系统调用成功本身不代表物理发送 |
| 网络核心 / skb | Project B 历史记录；N7 trace | outgoing 路径可观察；N7 目标帧关联到 skb 路径 | 不等于对端收到 |
| stmmac_xmit | Project B 历史记录；N7 trace | 进入驱动；N7 skb 长度 64，内容与发送端目标帧一致 | 不等于 MAC 物理出线 |
| DMA mapping | N7 trace | DMA_TO_DEVICE、长度 64，映射地址与 descriptor 中地址一致 | 不直接证明 DMA 读出的电气结果 |
| descriptor / OWN / tail pointer | Project B 历史记录；N7 trace | descriptor handoff、channel 0 tail pointer 更新 | descriptor 状态不等于 PHY 发送 |
| DWMAC4 writeback / reclaim | Project B 历史记录；N7 trace + 固定源码解码 | des3=0x30000000；OWN 清零、ERROR_SUMMARY 清零；ret=0 对应 tx_done；随后 DMA unmap 与 skb 回收 | 表示 DWMAC4 报告描述符完成且无 TX error summary，不证明 RGMII/MDI 出线 |

N7 trace 完整性：369/369 entries；overrun、commit overrun、dropped events 均为 0。目标帧在 `stmmac_xmit` 观察到的 64 字节与发送端一致。原始 trace/pcap 保留在用户本机，公开仓库仅保存脱敏报告与哈希。

## 3. 橙色节点的证据缺口

| 节点 | 当前状态 | 已有证据 / 缺口 |
|---|---|---|
| GMAC transmitter enable（TE） | **未验证** | DWMAC4 `GMAC_CONFIG_TE` 为 bit 1；N7 未记录该位运行时 readback。G6-B open 日志有接口与 link-up 记录，但不能替代 TE 状态。 |
| MAC → RGMII TXC/TXD/TX_CTL | **未验证** | 无 TX 时钟、数据、控制信号波形或等价直接观测。 |
| RTL8211F PHY 接收与编码 | **未验证** | 无 MAC-to-PHY 输入侧与 PHY 内部发送处理的直接证据。 |
| PHY MDI 差分发送 | **未验证** | 无合适线侧仪器测量。 |
| 交换机 / 对端物理接收 | **未定位** | iMac 抓包未见目标帧，但不能仅凭抓包结果区分 Panther 物理出线、交换机路径与抓包点限制。 |

另一个独立的前置证据缺口：G6-A DWMAC4 software reset 结果、TX/RX ring 数量及 IRQ/NAPI 完整初始化证据未记录，故 G6-A 状态必须保持 **EVIDENCE INCOMPLETE**。不得以 N7 后续 descriptor writeback 倒推 G6-A PASS。

## 4. 红色节点：端到端交付未通过

- Project B：异常版本下 hEX 未观察到相应 DHCP Discover；iMac 对广播和发往其有线 MAC 的单播测试帧均未捕获。
- Project A N7：iMac en0 对 EtherType `0x88b5` 的抓包为 0 个目标帧；filter 收到 13,358 packets，kernel dropped 为 0。
- 因此端到端 TX 验收未通过。

**红色的准确含义：对端未观察到预期帧。** 它不是“数据在 Linux 软件路径中丢失”的证据，也不是“PHY 已被证明损坏”的结论。

## 5. Project B 已完成工作如何影响优先级

Project B P1–P4 已封存，以下结果直接继承，不重复执行：

- P1：JL2xx1 / RTL8211F PHYCR2 四次写入语义部分解码，但 JLSemi 原始意图、Reserved bits 行为及 Panther 实机效果证据不足；已停止扩展猜测。
- P2：U-Boot / Linux GMAC 与 PHY 时钟交接审计未找到已证实根因；JP proper 精确来源与运行时状态仍有证据缺口。
- P3：未发现 6.1.174-rk35xx 与 6.12.81-rk35xx 共有、正常 6.1.116 不存在且命中 Panther 普通 RGMII TX 的有效 STMMAC core 差异。
- P4：Rockchip pinctrl 首 pin 错误处理源码缺陷存在，但进一步审计未找到 Panther 正常路径中首 pin mux 写入失败的实际触发来源，已降为极低优先级理论候选。
- Project B 已完成的 DMA descriptor、queue/channel、tail pointer、时钟、RX/NAPI、DHCP、MAC、offload、EEE、速率等测试不再重复，除非出现能改变原结论的新证据。

Project B 的证据仍严格保留其适用版本和条件，不将旧版本结果伪装成 6.18.63 的直接运行时证明。

## 6. 当前判断与下一步

1. 不再重复绿色节点的 skb、DMA mapping、descriptor、tail pointer、writeback 检查；不重发 N7 帧。
2. 继续主机侧只读审计 6.18.63 与两条黄金基线 6.1.65、6.1.116 的 MAC/RGMII/PHY 配置和安全观测接口。
3. 首个值得评估的软件观察缺口是 GMAC transmitter enable（TE）的单寄存器只读状态；先审查是否存在安全、已支持的读取接口。不得使用 devmem、dummy-syscon debugfs 或无边界寄存器 dump。
4. 即使 TE=1，也只能证明 MAC 配置为启用发送，不能证明 RGMII 波形或 PHY MDI 发射。
5. 若静态审计不能找到安全读取方式，保持橙色未验证，不为补齐图表而冒险访问 MMIO。
6. 若未来需要物理边界验证，先明确测试点、仪器带宽/探头、停机窗口和风险；没有适当仪器时不做低质量测试。
7. 所有 Panther 实机操作均须另行说明目标、命令、影响、停止条件并取得明确授权。

## 7. 参考报告

- Project B P1–P4 阶段性总结：`docs/reports/2026-11/PANTHER-X2-GMAC-TX-INVESTIGATION-STAGE-1-4-SUMMARY-20261120.md`
- Project B TX 物理边界与源码审计：`docs/reports/2026-11/PANTHER-X2-ETHERNET-TX-PHYSICAL-BOUNDARY-AND-SOURCE-AUDIT-2026-11-17.md`
- Project A N7 trace 归档：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-G6B-N7-ABCD-TX-TRACE-ARCHIVE-20261201.md`
- Project A N7 MAC→PHY 边界源码审计：`docs/reports/2026-12/PANTHER-X2-PROJECT-A-G6B-N7-MAC-PHY-BOUNDARY-SOURCE-REVIEW-20261201.md`
- Project A 唯一权威总路线图：`docs/reports/2026-11/PANTHER-X2-PROJECT-A-MASTER-ROADMAP-20261121.md`

## 8. 记录性质

本图是证据状态图，不是根因判决图。绿色仅表示对应的软件/描述符观察点已由现有记录验证；橙色表示缺少直接证据；红色表示端到端交付结果未达到验收要求。任何后续状态变更必须附带新的可核验记录。


## 9. 2026-12-02 TE 只读接口审计后续

主机侧只读审计已完成，详见 [DWMAC4 TE 只读接口审计（2026-12-02）](PANTHER-X2-PROJECT-A-TE-READONLY-INTERFACE-AUDIT-20261202.md)。

- 标准 STMMAC ethtool `get_regs` 会读取整个 DWMAC4 MAC register dump，并伴随 DMA register dump；它不是 TE 单项读取接口，本项目不使用该宽范围 dump。
- STMMAC debugfs 仅暴露 `descriptors_status` 与 `dma_cap`，没有 `GMAC_CONFIG.TE` 状态文件。
- 6.1.65、6.1.116 黄金基线的 ethtool/DWMAC4 dump 结构相同，也没有发现可继承的 TE 单项读取接口。
- 因此本轮没有执行 Panther 实机读取；**TE 继续保持橙色未验证**。TX 状态图其余颜色与证据边界不变。

当前 TE 接口子任务状态：**STATIC AUDIT COMPLETE / NO SUITABLE EXISTING NARROW INTERFACE**。如需继续取得 TE 运行态证据，必须先独立审查驱动自有、严格限定为单个 `GMAC_CONFIG` 读取的只读诊断设计；在设计审查和明确授权前不实现、不构建、不部署。


## 2026-12-02 TE 生命周期源码审计补充

固定 6.18.63 与黄金 6.1.65/6.1.116 对照后，未发现 6.18 独有的 `GMAC_CONFIG.TE` 清零或整寄存器覆盖路径。TX DMA start 三版本均通过 read-modify-write 设置 TE；DWMAC4 4.00+ MAC disable callback 显式清 TE；其他已审查的 core 配置及 link-up speed/duplex 更新均保留 TE。hwif callback 依 MAC HW version ID 选择，现有 N7 归档未记录该 ID，Panther 实际 callback 分支仍未确认。该结论属于源码静态审计，不是 Panther 实机 TE readback；TE、RGMII TXC/TXD/TX_CTL、PHY/MDI 仍保持橙色未验证。详见 [TE 生命周期审计](PANTHER-X2-PROJECT-A-GMAC-CONFIG-TE-LIFECYCLE-AUDIT-20261202.md)。
