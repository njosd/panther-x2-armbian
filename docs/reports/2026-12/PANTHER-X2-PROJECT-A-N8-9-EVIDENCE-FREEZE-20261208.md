# N8-9 实机 A/B 证据固化与阶段结项（2026-12-08）

## 1. 目的与边界

本报告集中索引 N8-9 已收集的构建、静态审计和实机 A/B 证据，为 N9 提供冻结基线。它不替代各专项原始报告，不把不同样本身份合并，也不把统计计数直接解释为物理线路发送。

N8-9 的诊断目标是比较传统 Linux general 样本与 RK35xx BSP 样本在 Panther X2 上的有线网络表现。N8-9 已完成其版本边界确认、构建输入审计、Etcher PREPARE-ONLY 镜像生成和现有实机证据收集。根因仍未定位。

## 2. 样本身份冻结

| 样本 | 内核 / 来源 | 固定源码 | 身份与状态 |
|---|---|---|---|
| A | Linux 6.1.134 general | `unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d` | 已有独立实机基础网络 PASS |
| B-native | Linux 6.1.99 RK35xx BSP | `unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8` | 原生 BSP 样本；已采集运行时 TX/RX 证据，TX 异常 |
| B-wrong | 历史错误混合包 | 见错误 B 历史档案 | 独立保留，不作为 B-native 的替代或实机结论 |

共享历史配置来源：`ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`。A 使用 general/config-6.1，B-native 使用 rk35xx/config-6.1。不得以错误 B Manifest 的 `project` 字段或错误包中的 uname 推断 B-native 身份。

构建记录：
- N8-9 workflow Run：`47857108001`，A/B PREPARE-ONLY Etcher 镜像构建成功。
- A Artifact：`16078420647`。
- B Artifact：`16076743390`。
- B-native kernel release：`6.1.99-n8-9-b`。
- B-native raw image SHA-256：`14ce7bc2476b49edf55ba0703c97cfdf34589a471bfc4cbd6659382c1c7cabe8`。
- B-native compressed image SHA-256：`c3448b65ef0f3af41af2a30923b2090edcdbeec454e369773885b406e3539170`。
- initramfs ext4 mount 参数修正：commit `7496916cc529f9921632e8f610d207da96cf0c26`，Run `47966941634`；将共享 A/B 挂载参数由 `rw,noatime` 改为 `rw`。此修正属于启动/挂载问题，不是 GMAC 根因。

## 3. A 样本：已验证事实

来源：[A / Linux 6.1.134 实机网络基线](PANTHER-X2-PROJECT-A-N8-9-A-6.1.134-ETHERNET-BASELINE-20261208.md)。

- Linux `6.1.134-n8-9-a+`；Panther X2 / RK3566；SU08G TF；Debian 12 Bookworm 3E_DATA。
- `st_gmac` / `rk_gmac-dwmac` 绑定 RTL8211F，PHY ID `0x001cc916`，MDIO address 0，RGMII。
- 1000Mb/s Full Duplex，carrier=1。
- DHCPv4 DORA 成功，获得 IPv4 和默认路由；网关 ICMP 5/5，0% loss。
- 采集统计有 RX/TX 活动，错误计数为 0。
- A 的 GMAC compatible、DWMAC4/5、32/32-bit DMA width、offload/ring/coalesce、DT、MDIO/PHY、IRQ/NAPI 等详见 A 基线报告。

结论仅为：**A 基础有线网络 PASS**。外网 IPv4、DNS、双向 TCP/UDP、长时间稳定性、断链恢复和 DHCP renew 不在已验证范围。

## 4. B-native 样本：已采集运行证据

来源为 N8-9 实机 A/B 采集记录及本轮对话中用户提供的终端结果。这里固化的是已观察事实，不将它们升级为根因结论。

- 原生内核：`6.1.99-n8-9-b`，用户确认属于 Rockchip RK35xx BSP。
- 驱动：`st_gmac`；设备 eth0；RTL8211F，PHY ID `0x001cc916`，MDIO address 0，RGMII。
- Link 曾报告 1000Mb/s Full Duplex、carrier/link UP；RX 路径持续有流量。
- 对照采集中的一组 TX 快照：`ip -s -s link` TX 2394 bytes / 7 packets；`mmc_tx_octetcount_gb=2422`、`mmc_tx_framecount_gb=7`、`tx_pkt_n=7`、`q0_tx_pkt_n=7`、`tx_clean=213`；`tx_normal_irq_n=0`、`q0_tx_irq_n=0`。TX error、fatal bus error、TX process stopped、underflow、carrier error 等记录为 0。
- 后续 B-native 复核快照：RX 1056 packets / 76563 bytes，TX 0 packets / 0 bytes；该快照进一步确认 RX 正常而 TX 没有形成 netdev TX 计数。
- DHCPv4 Discover 未获得 Offer；该结果是网络症状，不是根因定位。
- EEE 在 B 的采集环境中显示 enabled-active / negotiated on；没有证据证明 EEE 是根因。
- B 的 clock-names 比 A 多 `pclk_xpcs`、`clk_xpcs_eee`；B 另有 `snps,reset-gpio`、`snps,axi-config`、`snps,mtl-rx-config`、`snps,mtl-tx-config` 等属性。DTS phandle 数字不可跨 DTB 直接比较，必须解析到实际节点。
- B kernel config 包含 `CONFIG_DWMAC_ROCKCHIP=y`、`CONFIG_ROCKCHIP_IOMMU=y`、`CONFIG_DMADEVICES=y`、`CONFIG_DMA_ENGINE=y` 等；详见原始 N8-9 A/B 采集及静态审计材料。

**解释边界：** TX 软件/MAC 统计增长不等于帧已到达 PHY 或从网口物理发射。反过来，某个快照 TX=0 也只描述该采样窗口。必须结合 descriptor、DMA、MAC/MTL、completion 和外部接收证据判断实际数据流向。

## 5. 关键 A/B 行为差异线索（不是根因）

1. A 有 DHCP DORA 和网关 ping 成功；B-native 未获得 DHCP Offer。
2. A 统计中有 TX completion/IRQ 活动；B 某快照中 TX 软件/MAC 计数增长，但 TX normal IRQ 为 0，且 `tx_clean` 已增长。其计数语义必须回到 B 对应源码核实，不能直接推断 DMA 已正确读取 payload 或 MAC 已完成物理发送。
3. A/B 都是 STMMAC + Rockchip GMAC + RTL8211F / DWMAC4 类路径，且固定源码中基础 `stmmac_xmit()`、`stmmac_flush_tx_descriptors()`、DWMAC4 descriptor submit/tail-pointer 的部分函数体相同；Rockchip glue、clock 初始化、GRF 写入顺序、completion scheduling 等存在差异。函数相同不代表运行行为和硬件可见性必然相同。
4. 跨版本现象（6.1 BSP、6.12 BSP、6.18 BSP 的 TX 异常与传统 Linux 核心正常）是本项目需要解释的观察结论；目前尚未由一组完全等价的跨全部版本实机证据独立证明共同代码根因。

## 6. 错误 B 历史样本的隔离规则

[错误 B 历史档案](PANTHER-X2-PROJECT-A-N8-9-WRONG-B-HISTORICAL-BASELINE-20261208.md)保持不可覆盖。它包含历史构建产物身份、Manifest 元数据错误及其证据边界。错误 B 不得与 B-native 的 6.1.99 原生运行数据拼接，也不得把 A 的实机日志归入错误 B。

## 7. N8-9 结论与关闭条件

### 已完成
- 首次 RK35xx BSP 导入边界与 A/B 固定源码身份已记录。
- A/B DTS、配置、构建输入与主要静态差异已审计。
- A/B Etcher PREPARE-ONLY 镜像已构建并保存 Artifact 身份与 SHA-256。
- A 基础有线网络实机 PASS。
- B-native 的 RX/TX 异常运行证据已收集。
- initramfs ext4 mount 参数问题已独立识别并修正。

### 尚未完成 / 不宣称
- 尚未找到导致 TX 异常的首个执行行为分歧点。
- 尚未证明 TX descriptor/payload 的 DMA 可见性、GMAC DMA 读取、MTL/MAC 输出和 PHY 侧接收之间的完整因果链。
- 尚未证明 TX 统计、descriptor completion/reclaim 与真实物理输出的一致关系。
- 尚未形成最小修正，也未完成修正后的 A/B 物理发送恢复验证。
- N8-9 的 A 与 B-native 结果并非所有网络项目均等价完成；不能宣称 TCP/UDP/外网/DNS/长期稳定性已通过。

**N8-9 状态：证据冻结完成，诊断目标未根因闭环。** 后续执行研究转入 N9，不重复 N8-9 已完成的采集。

## 8. N9 的证据输入

N9 直接复用本报告、A 基线、错误 B 历史档案、N8-9 静态审计、N8-8 软件差异审查，以及此前 N8-5/N8-7 的 TX descriptor/completion/GMAC 观测结论。每条引用必须保留其原始证据等级和适用版本；不同内核版本的计数器字段/实现需按源码确认。

原始用户日志如未在仓库中形成独立文件，不得声称已上传原始日志；本报告对这些数据明确标注为对话采集记录摘要。后续若补传原始脱敏日志，应新增不可变证据文件并在本报告索引，不覆盖本报告。
