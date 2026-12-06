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
    A["用户态 AF_PACKET / sendto"]:::green
    B["Linux 网络核心 / skb"]:::green
    C["netdev / stmmac_xmit"]:::green
    D["DMA mapping：DMA_TO_DEVICE"]:::green
    E["TX descriptor / OWN / tail pointer"]:::green
    F["DWMAC4 writeback / skb reclaim"]:::green
    G["GMAC transmitter enable：CONFIG.TE"]:::amber
    H["MAC → RGMII：TXC / TXD / TX_CTL"]:::amber
    I["RTL8211F PHY 接收与编码"]:::amber
    J["PHY MDI 差分发送"]:::amber
    K["交换机 / 对端物理接收"]:::amber
    L["对端抓包：正确帧、内容与序列号"]:::red
    A --> B --> C --> D --> E --> F --> G --> H --> I --> J --> K --> L
    P1["N7 探针1 PASS：stmmac_xmit()；skb=$arg1；64B 内容匹配"]:::probe
    P2["N7 探针2 PASS：dwmac4_set_tx_owner()；desc=$arg1；ownership 交接可见"]:::probe
    P3["N7 探针3 PASS：dwmac4_set_tx_tail_ptr()；chan=0；tail pointer 更新可见"]:::probe
    P4["N7 探针4 PASS：dwmac4_wrback_get_tx_status()；des3=0x30000000；ret=0"]:::probe
    C -.-> P1
    E -.-> P2
    E -.-> P3
    F -.-> P4
    N82["N8-2 MAC 内部 loopback：FAIL；rx_seen=0；-ETIMEDOUT；不经过 PHY，失败点未定位"]:::amber
    F -. "独立诊断支线" .-> N82
    N81["N8-1 EEE ON/OFF 受控对照：无完整结果"]:::amber
    N83["N8-3 PHY PCS loopback：三次尝试无效；carrier off，帧未进 MAC；非 PASS/FAIL"]:::amber
    N84["N8-4 TE 只读观察：无合适现成窄接口"]:::amber
    G -.-> N84
    H -.-> N83
    I -.-> N81
    classDef green fill:#dcfce7,stroke:#16a34a,color:#14532d,stroke-width:1.5px;
    classDef amber fill:#fef3c7,stroke:#d97706,color:#78350f,stroke-width:1.5px;
    classDef red fill:#fee2e2,stroke:#dc2626,color:#7f1d1d,stroke-width:1.5px;
    classDef probe fill:#dbeafe,stroke:#2563eb,color:#1e3a8a,stroke-width:1.2px;
```

**当前已确认的最后一个绿色证据层：DWMAC4 descriptor writeback / skb reclaim，加上 N8-5 的 MAC MMC TX aggregate accounting。** N8-5 另确认 TX start 时 TE=1、发送后既有快照 TE/RE=1；目标帧精确发送窗口的 TE、MTL FIFO、GMII TPESTS 仍未同步观察。RGMII 波形、PHY 线侧发送及对端交付仍未形成直接证据闭环。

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
| GMAC transmitter enable（TE） | **部分观察，帧内未知** | N8-5 TX start trace 的 TE=1；发送后既有 GMAC Reg0 解码为 `GMAC_CONFIG`，TE/RE=1。目标帧精确发送窗口没有同步 readback，不能证明帧内恒为 1。 |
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


## 10. 2026-12-03 N7 四个核心探针与 N8-2 结果更新

本节补充 N7 四个核心 kprobe 的准确位置、参数与结果，并纳入 N8-1 至 N8-2 的阶段性结论。N7 的四个核心探针是控制器探针；frame_bytes 是独立的辅助内容探针，不计入四个核心探针。

### 10.1 N7 四个核心探针位置与结果

| 序号 | 探针事件 | 函数/位置 | 关键参数或观测字段 | N7 结果 |
|---|---|---|---|---|
| 1 | stmmac_xmit | stmmac_xmit()，STMMAC 驱动发送入口 | skb=$arg1；skb len=64、data_len=0 | PASS：目标帧进入驱动；帧内容与发送端目标一致 |
| 2 | tx_owner | dwmac4_set_tx_owner()，TX descriptor 所有权交接 | desc=$arg1 | PASS：目标帧对应 descriptor ownership 交接被记录 |
| 3 | tail_ptr | dwmac4_set_tx_tail_ptr()，TX DMA channel tail pointer 更新 | priv / ioaddr / tail_ptr / chan | PASS：channel 0 tail pointer 更新被记录 |
| 4 | wb_status | dwmac4_wrback_get_tx_status()，TX descriptor writeback 状态解码 | desc=$arg2、des3、ret | PASS：des3=0x30000000、OWN=0、ERROR_SUMMARY=0、ret=0（tx_done） |

辅助探针 frame_bytes 在帧进入驱动路径时核对实际帧字节与发送端目标内容一致。它已禁用，但仍注册；无需为此额外重启，原报告中的 RAM-only 清理边界继续有效。

四个核心探针与辅助内容探针共同支持：N7 目标帧通过用户态提交、网络核心、STMMAC 发送、DMA mapping、descriptor handoff、channel 0 tail pointer 更新及 DWMAC4 writeback/reclaim。N7 的 369/369 trace entries 完整，overrun、commit overrun、dropped events 均为 0。

**证据终点仍是 DWMAC4 descriptor writeback/reclaim。** 四个探针没有观察 RGMII 电气波形，也没有证明 PHY MDI 线侧发送。

### 10.2 N8-1：EEE ON/OFF 对照状态

回溯记录没有找到一组在其他条件保持一致、仅切换 EEE ON/OFF、并对同一发送验收条件进行对照的完整实测记录。因此状态为 **INCOMPLETE / NO CONTROLLED A-B RESULT**。

不能把此前零散 EEE 操作或 Project B 的历史 EEE 检查改写成这项受控对照 PASS。不因图表更新而重复 Project B 已完成的 EEE 专项检查；只有出现明确的新证据问题、并单独批准后，才考虑补充受控对照。即使 EEE 对照 PASS，也只能降低 EEE 对链路表现的怀疑，不能替代 RGMII/PHY 物理发送证据。

### 10.3 N8-2：MAC 内部 loopback 单次实测

运行环境：Linux 6.18.63、SU08G TF RAM-only 测试环境；RTL8211F，MDIO 地址 0，PHY ID 0x001cc916；接口 UP，最终 carrier=1、1000Mb/s Full Duplex。

唯一一次执行 ethtool -t eth0 offline 的结果：

- 测试结果：**FAIL**
- 返回：-110 / ETIMEDOUT
- rx_seen=0
- length_ok=0
- data_ok=0

测试后接口仍 UP，PHY 仍为 1Gbps/Full、carrier=1。测试后的 TX/RX packet 统计是接口启动以来累计值，不是本次 loopback 的单次增量，不能据此归因测试帧。

**结果解释：** 本次 MAC-side internal loopback 没有在其接收验证回调中观察到目标帧。但现有证据尚不能区分测试帧未成功提交、MAC loopback 配置未生效、RX DMA/回调未捕获等原因。因此记录为“测试 FAIL、具体失败环节未定位”，不能直接判定 MAC 硬件损坏。

N8-2 的回环点在 RK3566 DWMAC MAC 内部，不经过 RTL8211F 的数据回环路径；不覆盖 MAC→RGMII 外部信号、PHY PCS、MDI、磁性器件、网线或对端接收。它是独立诊断支线，不改变 N7 已经证明的 descriptor completion 事实，也不能替代外部 TX 验收。

### 10.4 N8-4：GMAC transmitter enable（TE）只读观察

主机侧源码审计已完成：固定 6.18.63 与黄金 6.1.65/6.1.116 均未发现现成的 TE 单寄存器窄读取接口。标准 ethtool get_regs 会读取整段 MAC 与 DMA registers；STMMAC debugfs 只有 descriptors_status、dma_cap，没有 TE 项。

因此当时没有 TE 单项安全读取入口，不能为补证据使用 ethtool 全寄存器 dump、devmem、dummy-syscon debugfs 或无边界 MMIO。2026-12-06 对 N8-5 已有发送后 GMAC Reg0 dump 作事后解码，确认发送后 TE=1/RE=1；该结果不覆盖目标帧瞬间。详见本报告末尾 2026-12-06 TE 证据边界更新。

### 10.5 N8-3：RTL8211F PHY PCS loopback 实机尝试结论（2026-12-04 报告归档）

详细记录见 [N8-3 PHY PCS Loopback 实机尝试报告](PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md)。三次裸写 MDIO 尝试均未形成有效 PCS 数据路径测试：第一次 BMCR=0x5040 编码错误并导致 link down；第二次 BMCR=0x4140 后，phylib/link 管理延迟将 carrier 置 off 并清除 TE/RE，20 帧 TX/RX 均无增量；第三次手动置回 TE/RE 后仍无 TX 增量、无 outgoing tap；QDISC_BYPASS 返回 ENOBUFS，帧仍未进入驱动发送路径。最终恢复 BMCR=0x1040、carrier=1、operstate=up、TE/RE=1。

**状态：无效尝试 / 未形成有效测试，既非 PASS 也非 FAIL。** 本轮不能评价 PHY PCS loopback 数据路径是否工作；不得把它作为 PHY/RGMII 故障证据。未知项包括有效 TX 条件下 PCS 是否回环，以及逐帧 DMA/descriptor/RX DMA/NAPI 路径。本报告不授权重跑或新建硬件测试。

## 11. 橙色区域细化：后续测试项目与优先级

以下项目是证据缺口对应的候选工作，不构成设备操作、构建、寄存器写入或物理测量授权。

| 优先级 | 项目 | 要回答的问题 / 方法 | 当前前置条件与边界 |
|---|---|---|---|
| P0 | N8-2 FAIL 路径静态复核 | 只读追踪 selftest 入口、MAC loopback 位设置/清除、测试帧提交、TX descriptor/writeback、RX descriptor/NAPI/接收回调；核对 TX queue 是否 stopped/frozen | 先利用现有源码与日志；不重跑 N8-2，不重发测试帧，不改驱动 |
| P1 | N8-3 既有报告软件路径重建 | 分析 carrier-off、TE/RE 清零与 TX 未进入 MAC 的状态管理路径；不评价 PCS 数据路径 | 三次裸写 MDIO 尝试已归档且均无效；不重跑，不发新帧 |
| P2 | RGMII TXC/TXD[3:0]/TX_CTL 物理观测 | 同步观察六路信号，确认 MAC→PHY 接口是否存在时钟、控制和数据活动及其时序 | SoC pad 映射已知，但 Panther 专用原理图/netlist/testpoint 未找到；物理接入 BLOCKED，不猜测焊盘或芯片脚 |
| P3 | PHY MDI 线侧发送观测 | 使用合适的 Ethernet 物理层分析/差分测量设备，确认 PHY 是否产生线侧发送活动 | 需要适当仪器、可靠夹具和安全测量方案；不能用普通抓包结果替代 |
| P4 | TE 单项只读观察 | 若仍有必要，设计驱动自有、严格只读单个 GMAC_CONFIG 并只输出 TE bit 的诊断接口 | 现成接口不存在；先完成设计审查，不使用全寄存器 dump/devmem |
| P5 | EEE 受控 ON/OFF 对照 | 仅在明确需要补齐 N8-1 证据时，保持其他条件一致比较 EEE ON/OFF | Project B 已完成的 EEE 检查不重复；必须定义单一变量、测试帧和恢复步骤 |

### 11.1 建议的判定顺序

1. **先做 N8-2 静态失败路径复核。** 目标是弄清 rx_seen=0 可能停在哪一层，特别是 loopback 配置是否真正生效、TX queue 是否可用，以及 RX 验证回调是否能捕获真实 RX。先用已有源码和日志，不启动新的硬件测试。
2. **再准备 N8-3 PHY PCS loopback。** 这是目前最有价值的数字路径隔离测试，但必须先恢复 BL-1 并完成只读前置核对；不直接写 BMCR，不绕过 phylib 作为默认方案。
3. **并行推进 RGMII 测量资料缺口。** 需要 Panther X2 专用 PCB/netlist/testpoint 资料，才能判断是否有安全可测位置。资料缺失时保持 BLOCKED。
4. **TE 和 EEE 不抢占主线。** TE 没有安全现成窄接口；EEE 受控 A/B 尚不完整，但不是重复执行旧专项测试的理由。
5. **最后才是 MDI 线侧与外部端到端确认。** 只有前面边界证据足够、测量条件适当时才考虑。

### 11.2 禁止重复与状态边界

- 不重复 N7 的四个核心探针、frame_bytes、DMA mapping、descriptor handoff、tail pointer、writeback/reclaim。
- 不重发 N7 的同一目标帧，不把 N7 369/369 完整 trace 重新做一遍。
- 不重复 Project B 已完成的 DMA、queue/channel、时钟、RX/NAPI、DHCP、MAC、offload、EEE、速率专项检查，除非新证据能改变原结论。
- N8-2 只保留一次 FAIL 记录，不重跑、不修正该测试包、不为它追加驱动补丁。
- 不把 N8-2 MAC 内部 loopback FAIL 等同于 RGMII/PHY FAIL。
- 不把 PHY PCS loopback PASS 等同于 MDI/对端发送 PASS。
- 不把源码静态审计、接口/link up、carrier=1 或 descriptor writeback 等同于物理发送成功。
- 所有实机操作、寄存器写入、构建、写卡和探头接入均须另行明确授权。

## 12. 更新后的总判断

截至 2026-12-06（本节为历史快照，后续以本报告末尾 12-06 更新为准）：

- **绿色：** N7 已验证到 DWMAC4 descriptor writeback/reclaim；四个核心探针各自位置与观察结果已明确。
- **橙色：** TE 在 TX start 和发送后两个观察点已为 1，但目标帧窗口仍未知；MAC→RGMII 波形、PHY PCS/编码、MDI 线侧发送、交换机/对端物理接收仍未形成直接证据闭环；N8-1 EEE 受控 A/B 结果不完整；N8-3 三次裸写 MDIO 尝试无效，未形成有效 PCS 测试（非 PASS/FAIL）。
- **独立失败诊断：** N8-2 MAC 内部 loopback 单次 FAIL（rx_seen=0、-ETIMEDOUT），失败环节未定位；不外推为 PHY 或物理链路损坏。
- **红色：** N7 对端 iMac en0 未捕获目标帧，端到端 TX 交付验收仍未通过。

本图仍是证据状态图，不是根因判决图。颜色只表达证据状态；任何状态升级都必须有新的、可核验的直接证据。


## 13. 2026-12-03 N8-2-R：TX callback 返回与 descriptor completion 边界校正

N8-2 的 `dev_direct_xmit()` 没有返回非零错误，只能说明 STMMAC TX callback 返回 `NETDEV_TX_OK`。6.18.63 `stmmac_xmit()` 的 DMA mapping failure（以及条件性 EST max-SDU drop）路径会释放 skb、增加私有 drop 统计，但仍返回 `NETDEV_TX_OK`。因此不能把 N8-2 结果描述成“TX descriptor 已提交”。

当前证据边界进一步明确：

- N7：另一轮测试已有实际 DMA mapping、OWN handoff、tail-pointer、writeback/reclaim 完整 trace；该证据不重复、不转移到 N8-2。
- N8-2：只确认 direct-xmit/driver callback 没有返回提交错误；其 DMA mapping、descriptor OWN、tail-pointer 和 writeback/reclaim 均没有逐帧证据。
- N8-2 `rx_seen=0` 仍只表示测试 RX handler 没观察到目标帧，不区分 silent drop、TX completion 未发生或 RX 路径未捕获。

新增详细审查：[N8-2-R / STMMAC TX callback 至 descriptor completion 边界审查](PANTHER-X2-PROJECT-A-N8-2-R-TX-DESCRIPTOR-COMPLETION-GAP-REVIEW-20261203.md)。固定 6.1.65/6.1.116/6.18.63 源码对照未发现普通线性小帧 TX handoff/completion 的无条件 6.18 回归；DWMAC4 per-packet doorbell 是 tail-pointer 写入。当前 BL-1 没有本次审查直接取得的运行时快照；任何新的单帧 TX-only 诊断都需另行设计与授权。

颜色状态不变：N7 绿色终点仍为 DWMAC4 descriptor writeback/reclaim；MAC→RGMII、PHY/MDI 仍橙色；对端端到端交付仍红色。N8-2 保持独立 FAIL 诊断，不外推为 PHY/RGMII FAIL。

## 2026-12-06 证据状态更新：N8-3 与 TX 帧完整性报告

本节为本报告中较早 N8-3 计划状态的后续修订，以两份已归档实机报告为准。

1. [N8-3 实机尝试报告](PANTHER-X2-PROJECT-A-N8-3-PHY-PCS-LOOPBACK-EXECUTION-20261204.md)证明三次裸写 MDIO 尝试均未形成有效测试；carrier off 使帧未进入 MAC。N8-3 必须标记为 **INVALID / NOT TESTED EFFECTIVELY（既非 PASS 也非 FAIL）**，而不是 PHY PCS loopback FAIL。最终设备状态已恢复到报告记录的基线。
2. [TX 帧完整性报告](PANTHER-X2-PROJECT-A-TX-FRAME-INTEGRITY-AND-N8-2-RECHECK-20261204.md)记录第二轮 593,032 帧、37,954,048 字节（64 bytes/frame）；对端广播增量仅背景水平，错误/丢弃计数为零。报告确认发帧数/帧长与 MAC MMC 计数一致，并强烈反对有效广播帧仅 payload 错误；但 NDIS CRC/error 上报未验证，FCS 后线路错误、目的地址/帧边界错误及 NIC 静默丢弃仍未知。该结果不等于观测到 RGMII 波形或 PHY MDI 发射。
3. TX 状态图的绿色证据终点仍是 DWMAC4 descriptor writeback/reclaim；MAC TX 统计及帧长一致性是额外的 MAC 计数层证据，不把橙色 G–K 提升为绿色。对端未捕获目标帧的红色端到端结果不变。
4. 后续工作回到原始问题：Linux/DWMAC4 软件完成发送，但 MAC 计数之后未观察到对端有效帧。N8-3 只作为 carrier/link 管理导致 TX 未进入 MAC 的状态证据；不以它推断 PCS 物理数据通路。


## 2026-12-06 N8-5 MMC TX 聚合计数解释补充

N8-5 的 `mmc_tx_framecount_gb=1`、`mmc_tx_octetcount_gb=68` 表明 MAC MMC TX 聚合统计块记录了一帧/68 字节；underflow/carrier error 计数为 0。由于 N8-5 未保留 `mmc_tx_framecount_g` / `mmc_tx_octetcount_g`，无法判断该帧是否被 good-only 计数认可。

与 6.1.116 黄金基线交叉核对后，`mmc_tx_broadcastframe_g`、地址分类计数和长度桶即使在 1,557 个 good-only TX frames 的情况下也为 0，因此这些零值在 Panther 上没有判别力，不能用来推断 N8-5 帧为 bad。

状态图增加一个证据说明：descriptor completion/reclaim 之后，已有 MAC MMC TX 统计块记账证据；它比单纯软件 descriptor reclaim 更接近 MAC TX accounting，但仍不能证明 GMII/RGMII 引脚输出或 PHY MDI 发射。绿色边界不越过 MAC 物理输出边界，MAC good/bad 分类保持未知。


## 2026-12-06 MTL TX 配置源码差分补充

6.18.63 的 `dwmac_is_xmac()` 包含 `DWMAC_CORE_GMAC4`，所以 Panther DWMAC4 仍按 TX channel 数分摊 FIFO；6.1.65 / 6.1.116 的 FIFO 分摊结果在 Panther 核心类型上相同。N8-5 启动日志中的 `TX Checksum insertion supported` 使 TX operation mode 走 Store-and-Forward/TSF 分支；6.1 两个黄金版本在相同条件下也走相同分支。暂未发现 6.18 的 MTL TX FIFO setup 有明确版本回归。

这属于源码条件与启动 capability 的路径推导，不是 MTL queue/TQS 的硬件 readback。实际 active queue count、TQS、qmode 仍 unknown；不把 `numtxqueues=8` 当作 active MTL queue count 证据。


## 2026-12-06 TE 证据边界更新：N8-5 发送后快照

N8-5 接口 TX start trace 记录 TE=1；原报告中发送后保存的 `GMAC Reg0=0x08072203` 经固定源码映射为 `GMAC_CONFIG`，其中 TE=1、RE=1。故 TX start 和发送后两个观察点均确认 TE=1。目标帧精确发送窗口内没有同步 TE 读回，仍不能证明帧内每一时刻 TE 恒为 1；但“TE 一直未使能”已不符合现有证据。

此解码使用已有快照，不新增宽范围寄存器读取。GMII TX protocol engine（TPESTS）、MTL FIFO 的目标帧瞬时状态以及 RGMII pin output 仍未验证。


## 2026-12-06 GMAC_DEBUG / MTL / EEE / TX clock 状态边界补充

- `GMAC_DEBUG.TPESTS/TFCSTS` 与 `MTL_CHAN_TX_DEBUG` 由 `ethtool -S` 在调用时采样；它们不是硬件逐帧历史计数。N8-5 未保留发送瞬间的这些状态，6.1.116 黄金基线零值也不能用于逐帧排除。
- EEE enabled/active 只证明链路 EEE 协商状态。6.18 普通 TX 入口仍有软件 LPI exit 路径；没有目标帧发送瞬间的 LPI flags/exit status 证据。EEE/LPI 暂列低优先级 unknown，不做关闭 EEE 的试错。
- 6.1.65、6.1.116、6.18.63 的 RK3566 1Gbps RGMII speed callback 均将 `clk_mac_speed` 设为 125MHz，且在 MAC enable 前执行；实际运行时频率仍未验证。

本轮没有发现上述路径中足以解释故障的明确 6.18 软件回归。MAC core→GMII TX protocol engine 是否在目标帧期间实际推进，仍是当前最重要的未闭环软件可观测边界。


## 2026-12-06 MTL active TX queue count 证据修正

Panther X2 的 6.18.63 / 6.1.65 / 6.1.116 DTS 均未设置 `snps,tx-queues-to-use`；三版本 STMMAC 平台数据默认 active TX queues=1。驱动为 netdev 预分配 8 个 queue，因此 N8-5 `ip link` 的 `numtxqueues=8` 是 allocation count，不是 active MTL TX queue count。实际 queue count 可被 `ethtool -L` / DWMAC510 mqprio runtime configuration 改变，N8-5 未保存 `ethtool -l` 快照，故实际运行值仍标记为未实测；默认 1 是当前最有根据的预期。


## 2026-12-06 N8-7 one-shot 探针源码落点复核

固定 6.18.63 源码确认 tail-pointer 写入发生在 `stmmac_flush_tx_descriptors()` 内的 `wmb()` 之后；探针的短窗口采样应从该函数返回后开始。descriptor completion 快照应在 `stmmac_tx_clean()` 确认 OWN 清零后、skb 释放前，以唯一 marker 关联目标 skb。q0 MTL debug 地址应使用平台地址 helper，不硬编码寄存器默认偏移。

该方案仍为**待授权提案**，未构建、未写卡、未重启、未发帧。即使采样到 GMII TPESTS/MTL FIFO 活动，也只能证明 MAC 内部状态机活动，不能宣称 RGMII 电气输出或 PHY MDI 发射已验证。详见 [N8-7 计划 §6.18](PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md#618-n8-7-one-shot-探针源码落点与可行性复核-2026-12-06)。


## 2026-12-06 帧完整性报告结论范围修正

Realtek USB GbE 的 NDIS CRC/error/discard 计数没有经过坏帧注入验证，因此零值不能排除 FCS 后 RGMII/PHY/MDI 错误，也不能证明没有电气信号到达对端 PHY。当前只确认：板上 MAC MMC 记录的发帧数量与 64-byte 长度一致；对端没有报告收到目标广播突发；有效广播目的地址与 FCS 下仅 payload 内容错误的假设受到强烈反证。具体 TX 物理输出与对端接收/丢弃边界仍未知。
