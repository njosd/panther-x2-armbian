# Panther X2 Project A：N8-8 MAC—PHY TX 路径软件差异审查

- 建立日期：2026-12-07
- 阶段：N8-8
- 状态：**CLOSED（software-only review complete; root cause unresolved）**
- 前置阶段：[N8-7 结项报告](PANTHER-X2-PROJECT-A-N8-7-CLOSEOUT-20261207.md)
- 研究对象：Panther X2 / RK3566 / RTL8211F / STMMAC-DWMAC4
- 目标：解释为什么同一板级硬件在 6.1.65 / 6.1.116 黄金基线下可正常通信，而 6.18.63 的单帧 TX 已完成 Linux/DMA/descriptor/GMAC 内部状态推进，却未被 iMac 抓包捕获。

## 1. 阶段目标与边界

N8-8 只研究软件栈、源码来源、补丁、配置与设备树差异，优先判断是否存在能解释 N8-7 观测结果的版本回归。研究不预设 RTL8211F 驱动就是根因，也不把 Armbian 当作网卡驱动作者。

**默认仅做静态研究：**
- 固定版本源码比较、git history/blame、补丁差异、构建 workflow/manifest、最终 .config、DTS/DTB 差异；
- 复用 N8-7/N8-6/N8-5/N8-3 已有日志、trace、报告和构建工件；
- 必要时使用离线静态脚本或源码级测试，但不触碰 Panther 设备。

**不在本阶段默认执行：**
- 新硬件测试、新测试帧、PHY PCS/MAC loopback；
- BMCR/MDIO/vendor register、GRF/CRU/PMUCRU/PMIC/IO-domain 写入；
- EEE、速率、双工、时钟、pinctrl、reset 或链路状态变更；
- 示波器、逻辑分析仪、RGMII/MDI 波形或电气测量；
- 写卡、重启、部署、安装软件或修改现有网络服务；
- 未经单独批准的新内核构建或设备运行验证。

## 2. N8-7 提供的固定故障观测边界

N8-7 已完成唯一 1514-byte N87M one-shot：
- sendto 接受完整帧；
- STMMAC G1 命中 marker；
- DMA mapping 成功；
- descriptor OWN handoff 与 q0 Tail pointer 写入/readback 匹配；
- GMAC_DEBUG TPESTS/TFCSTS 在 G4 采样中进入 WAIT/XFER；
- descriptor OWN 清零，dma_rmb 后完成记录，驱动 reclaim；
- trace 32/32，无 overrun/drop；
- iMac en0 同步抓包未捕获目标帧。

因此 N8-8 的软件审查重点是：从 MAC 内部 TX engine 已活动的边界，追查到 RGMII/PHY 发送配置与驱动状态管理中是否存在 6.18 独有差异。GMAC_DEBUG 活动不是 RGMII 电气输出证明，iMac 未捕获也不能单独定位 PHY、交换机或线缆。

完整证据、寄存器值、artifact checksum 与 CI run 见 N8-7 结项报告；不重复执行 N8-7。

## 2.1 历史审查与实机证据的继承规则（强制）

每个子项开始前，先检索并引用仓库既有报告、日志、trace、构建产物和源码结论。不得只凭计划摘要重新推导，也不得重复已完成实验。历史结论必须保留证据等级、版本适用范围和限制。

本轮必须纳入综合判断的既有证据：
- **N8-2 MAC loopback：** 已失败，rx_seen=0、-ETIMEDOUT；这是 MAC 内部 loopback 失败，不代表 PHY PCS 或外部 RGMII 失败；不重跑。
- **N8-3 PHY PCS loopback：** 三次尝试均未形成有效数据路径测试，不能判 PCS PASS/FAIL；不重跑，不再写 BMCR/MDIO。
- **N8-5 P2/P3：** 已有 TX descriptor completion/reclaim、Tail 和 MMC 统计证据；MMC good-only 分类未保留，广播/长度桶零值在黄金基线也存在，不能据此判帧错误；不重跑。
- **N8-6：** DT/pinctrl/CRU/PMUCRU/IO-domain 只读运行时审查已完成。driver binding、supplier links 等有证据；live GRF/PMUGRF、实际电压/频率和物理波形仍有明确边界；不重复运行时审计。
- **N8-7：** sendto、DMA mapping、descriptor OWN、Tail 写入/readback、GMAC TX engine WAIT/XFER、completion/reclaim 均有正向证据；trace 32/32 无丢失；iMac 未捕获目标帧。内部 XFER 不等于 RGMII/PHY 实际发射。不得重跑 N8-7 one-shot、trace 或 iMac capture。
- **启动日志黄金对照：** 6.1.116 完整日志与 6.18.63 三份独立日志已对照；未见 Enabling HW TC / RX Parser marker。6.1.65 完整原始日志尚未找到，相关 marker 保持 unknown。
- **RXP 风险：** DWMAC510 RXP 路径存在条件性旧值恢复覆盖风险，但 6.1.116 与 6.18.63 完整 probe 日志均未见启用 marker，Panther 实际 RXP 调用缺乏证据；除非找到新的调用证据，否则保持低优先级。
- **GMAC clock 历史差异：** 6.1.116 与 6.12.81 曾发现 bulk/逐项 clock enable、等待时间及错误处理差异；必须继续核对 6.18 实际调用链与命中条件，不能仅凭 helper 文本推断。
- **RGMII delay / PHY interface：** Panther 历史 DT 为普通 RTL8211F-CG（PHY ID 0x001cc916）、phy-mode=rgmii；PHY 侧 delay 与 SoC 侧 delay 的旧审查结论应复用，不重新做位域分析。
- **JL2xx1 workaround：** 专项报告确认其原始用途为 JL2xx1 PHY，但旧版通用 STMMAC MDIO 注册路径没有 PHY ID 条件，可能向地址 0 发起四次写操作。它不是 Panther RTL8211F 专用配置；历史事务实际寄存器接受/最终状态无读回证据。专题已审查完成，列为历史差异/低优先级背景，不再重复审查调用链，不作为首要根因。

具体引用至少包括 N8-7 closeout、N8-5 P2/P3、N8-6 readonly audit、N8-2/N8-3 报告、2026-12-06 boot log golden comparison，以及 2026-11 PHY/MDIO、RGMII delay、GMAC clock 专项报告。若某报告未能读取或证据缺失，明确标记缺口，不得声称已复核。

## 2.2 统一判断框架：从差异到实际执行

每个候选必须逐层回答：
1. **源码差异：** 精确版本、commit、文件、函数、引入/删除该行为的 commit 或 patch。
2. **构建身份：** 该代码是否进入实际运行的 Image/module/DTB；patch stack、.config、构建输入是否一致。
3. **执行条件：** Panther 的 PHY ID、phy-mode、Synopsys ID/ops、feature bits、DTS 属性、Kconfig 和运行状态是否满足条件。
4. **调用路径：** 哪个 probe/config_init/link_up/runtime PM/clock/reset callback 实际触发；调用顺序、分支、返回值和错误传播是什么。
5. **最终状态：** 能否从既有只读日志/trace/readback 证明最终配置；没有读回时必须标 unknown，不能用写入意图代替最终值。
6. **测试现象关联：** 是否解释 N8-5/N8-6/N8-7 的正向证据与外部未捕获现象；是否存在反证或更合理的替代解释。

必须区分“源码相同但执行路径不同”和“源码不同但本机不命中”。每个结论明确标记：已实机验证、源码确认、构建输入确认、推断、未知。
## 2.3 N8-8-0：历史证据回溯与构建身份盘点（2026-12-07）

**本子项状态：历史证据回溯已完成首轮；版本身份矩阵已建立；仍有若干 binary-to-source 缺口，故标记 PARTIAL-CLOSED。下一技术项为 N8-8B-1。**

### 2.3.1 五版本身份矩阵

| 版本 | 角色/实机表现 | 源码端点与构建来源 | Image / config / DTB / patch 证据 | 身份结论 |
|---|---|---|---|---|
| **6.1.65-ophub** | 第一黄金基线；同一 Panther X2 实机 1Gbps/Full、DHCP、网关/外网 IPv4、DNS 均成功 | 源码候选 unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc；未证明该 SHA 就是原始 Image 的精确构建输入 | 原始 IMG SHA256 0326e757a72182b5e60b112000ceef808bcb3a2bfd954448bbb6c9b16eb6f3ea；Image SHA256 d11b0c781a8ac0ffc153ff60e1b1bd88a926afd8f810dd13896d2f0ea16e8bef；DTB SHA256 d03ec12df0d69bfa0f0ab5ac462a8fffd8ae5d1c512032ff9468df89248d289f；IKCONFIG 与 modules.builtin 已提取，GMAC/PHY 主链 built-in。原始 build run/checkout SHA、完整 patch stack 未闭环 | **实机正常身份已验证；二进制资产可识别；源码构建来源未绑定** |
| **6.1.116-ophub** | 后期黄金基线；Panther 实机 1Gbps/Full、DHCP 与双向网络正常 | 比较源码端点 unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e；这是已固定的源码比较端点，不等于已证明的原始 build commit | boot archive SHA256 68e991e78c19ecaf96d766a058b9b1149a57efcef5a729fd971edf47808ed6d2；DTB archive 2c60c79d67fee948689fa3ac17cd834e33553f1c65f03bf852529372ae37d5e5；modules archive d8056b6abe03cdee392e56e4d5cf20ccfd5d1f577d579fbf29923cfba6a1b529；完整 kernel.config 与 Ophub general config 模板 7,677 个符号比较差异为 0；GMAC/PHY 主链 built-in。Image 单体 hash、精确 build source commit、完整 patch stack 在本轮回读资料中未闭环 | **实机正常身份已验证；配置/资产归档充分；源码 commit 仍未绑定到 Image** |
| **6.1.174-rk35xx-ophub** | 最早明确记录的故障版本 | **已由原始 Actions run #296 / job #129816642520 日志确认**：ophub/linux-6.1.y-rockchip@c2f148dece4b67ebd30aefad1bdd1990f41e5633；实际 inputs：kernel_version=6.1.y、kernel_auto=true、kernel_sign=-rk35xx-ophub、kernel_config=kernel-config/release/rk35xx | 官方资产 6.1.174.tar.gz SHA256 49e2e81132b249b2b1e55fa18fa1fa002ddf9c91dc433cd672f914ab17af668a；config SHA256 8bbb46648ed7e28e0a49d16fe895802657a53f8ad788a9023ed730033473cf83；Panther DTB SHA256 871bad4ded75e9da3aea61e26a9a26516c9f39968c49d5f32de2124420185e75；GMAC/STMMAC/PHY 主链 built-in。官方发布包与 build run 已关联；历史实机安装文件是否逐字节等于该包尚无现场 hash 闭环 | **官方自动构建的源码输入/参数已验证；历史实机二进制对应关系部分绑定** |
| **6.12.81-rk35xx-ophub** | 后续故障线；实机 1Gbps/Full、RX 有活动，但 DHCPv4 无 lease、IPv4 路由为空 | ophub/linux-6.12.y-rockchip@661b2d8bf1284556f8876d5ed5fb80c64b22f94c；run 43405957386 已锁定；构建配置模板 kernel-config/release/rk35xx/config-6.12 | 官方包 SHA256 72c1c331a5da0853f80563aa05e9285749da6187bad0276878b386d4913b9b5b；实机 Image SHA256 f3164d866f075e01472ed04ba380535a1d5dfcf1b622f10484368a3a5543bb4c；运行 DTB SHA256 00220c6cabc02573099e74dec912787dcb629ff5904f280f25bc782e92332185；config blob SHA-1 966f4b6ac7c0ad59179d6ae272423500601fab07；主链 built-in。官方资产与历史实机 Image 的逐字节关系未闭环 | **构建源码/配置和实机运行身份均有强证据；资产安装对应关系仍有限制** |
| **6.18.63+ / N8-7** | 当前目标线；link 1Gbps/Full、RX 正常；N8-7 唯一帧在 GMAC 内部进入 WAIT/XFER 并完成 reclaim，但 iMac 未捕获 | Linux source ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f；G5-A2 固定源代码身份 | G5-A2 Image SHA256 97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7；G5-A2 kernel config SHA256 aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045；G5-A2 DTB SHA256 5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0；N8-7 patch SHA256 8d3baa65164a5ad0fc55e369c181990b78ea1d0ae616f0e157403e0848e8873b；最终 Etcher artifact ID 16014951376，来自 run 47710847360，ZIP SHA256 0f060dfe18f3a34f8220f6609053c08822f8ebb6dc084dda3ec7e3a1d0a8b0f8，raw image SHA256 6352c1e5edc1307be457364618fab0c67d9dc91d020ad16673bf0cd9470d914b，压缩镜像 SHA256 f3441645f718844787c9456efcaea1222e2598affc0f3675feec0af4d7e6f902。run 47710817127（build）与 47710847360（后续选定交付工件）均为成功记录；最终交付工件取后者。G5-A2 完整历史 patch stack / N8-7 最终 Image 内部独立 hash / 最终 .config 独立 hash 尚未在 closeout 中单列 | **源码 commit、冻结输入、N8-7 patch 与最终镜像工件身份已绑定；最终运行 Image 与 G5-A2 base 的逐文件 hash 关系仍有边界** |

### 2.3.2 身份核验的关键更正：6.1.174 源码归属

PANTHER-X2-6.1.174-BSP-GMAC-CLOCK-ENABLE-AND-RGMII-ORDER-DIFF-20261119.md 曾依据当时缺少 Actions 输入证据的情况，将 c2f148d 排除为 6.1.174 实际构建源码，并将其 100–200µs settle / 逐项 clock enable 实现标为独立后期 BSP 样本。

该结论已被 PANTHER-X2-B2-0-6.1.174-BUILD-PROVENANCE-CLOSEOUT-20261124.md 的原始 run #296 job log 直接证据取代：实际 source_hash=c2f148dece4b67ebd30aefad1bdd1990f41e5633，且 kernel_source=ophub/linux-6.1.y-rockchip。因此，**c2f148d 的源码行为必须作为官方 6.1.174 构建的有效源码差异纳入后续 6.1.116→6.1.174 / 6.1.174→6.12.81 比较**。但历史实机安装文件与官方资产的逐字节对应仍未证明；不得把源码输入确认扩大成实机文件 hash 确认。

### 2.3.3 已回溯的测试现象与证据边界

| 证据来源 | 已确认现象 | 对 N8-8 的约束 |
|---|---|---|
| 6.1.65 原版实机 Ethernet baseline | 1000Mb/s Full、DHCP、网关/外网 IPv4、DNS 成功 | 同一板级硬件有完整正常 TX/RX 黄金证据；但不自动证明后续版本使用完全相同的启动固件/镜像组合 |
| 6.1.116 完整基线 | 1000Mb/s Full、PHY RTL8211F、网络正常；完整 GMAC/PHY 日志 | 主要软件黄金比较线；源码 endpoint 不能冒充精确 build SHA |
| 6.1.174 故障记录 | 最早明确故障版本；官方构建源码身份已由 run #296 直接确认 | 是 6.1.116→6.1.174 的关键回归窗口；须纳入 c2f148d 的真实 clock/glue 行为 |
| 6.12.81 实机网络记录 | Link 1000/full，RX MMC 894 帧；DHCPv4 no lease，RX dropped=67；EEE disabled | 与 6.18 单帧 iMac 未捕获不是同一测试形态，不能把 DHCP 表现直接等同于 N8-7 TX 边界 |
| N8-5 扩展 P2 | 单帧 Tail MMIO 写入/回读一致，callback rc=0；DMA callback -22 是可选 callback 缺失语义，不是 mapping failure | 不重跑 P2；不把 -22 当 DMA 失败 |
| N8-6 只读运行时审计 | 6.18.63 runtime DT：GMAC compatible rockchip,rk3568-gmac / snps,dwmac-4.20a、RGMII、TX/RX delay 0x30/0x10、PHY ID 0x001cc916、1G/full；DT clock parent 为 125MHz external fixed-clock 声明；live clock rate、GRF、pinmux、电压、波形未验证 | 不重复运行时审计；把声明与实测状态分开 |
| N8-7 one-shot | 1514-byte sendto 成功；G1/G2/G3/G4 均正向；GMAC TPESTS/TFCSTS WAIT→XFER；iMac en0 未捕获目标帧 | 最后正向软件点是 GMAC 内部 TX engine 活动；外部交付位置未知 |

### 2.3.4 已完成的静态审查（复用，不重做）

1. **普通线性 skb TX / descriptor / completion：** PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md 已比较 6.1.116 与 6.18.63。DMA mapping、OWN handoff、barrier、completion/reclaim 的普通线性帧关键语义未见遗漏；6.18 的源顺序调整未显示普通帧必然失败机制。TX completion interrupt/coalescing 有差异，但无 Panther ring stuck 证据。
2. **DWMAC4 layout / queue / DMA reset：** PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md 已确认 Panther 使用 default DWMAC4 register layout、TX queue0→DMA channel0、PBL/AXI 输入与黄金 DTS 一致。6.18 移除 6.1.116 的 1500ms pre-reset delay，并把 DMA reset failure 从 fatal 改成 warning-and-continue；实际 reset 是否超时未验证。N8-7 后续确实观测到 TX engine WAIT/XFER 和 descriptor completion/reclaim，故该差异不能未经进一步证据就解释当前“内部活动后未捕获”。
3. **RK3568 glue / DTS：** R6 审计已识别 6.1→6.18 powerup 生命周期从 probe 内直接调用转为 STMMAC platform init callback，及 GRF CON1 bit7 写入语义变化；不重复一般函数 diff，但 N8-8C 必须沿 Panther 实际调用顺序重新组织这些既有结论。
4. **RTL8211F / PHYLIB：** R4 与 B2-0 历史审计已确认普通 RTL8211F-CG、RGMII 分支、PHYCR2 掩码、EEE 配置和 soft-reset 差异；6.18 probe 新增 WOL/PME event 清除写，普通默认路径不再无条件 soft reset，并新增 PHY-mode EEE 配置。只追实际调用时序和 TX 关联，不重做寄存器位域/JL2xx1 专题。
5. **RXP：** 启动日志黄金对照已表明 6.1.116 与三份 6.18.63 完整 probe 记录都没有 Enabling HW TC / RX Parser marker；当前不作为主候选。
6. **N8-2/N8-3/N8-5/N8-6/N8-7：** 相关实机结果按 §2.1 继承，不重复运行或补做同类实验。

### 2.3.5 N8-8-0 仍未闭合的身份缺口

- 6.1.65：精确源码构建 commit、原始构建 Actions run、完整 patch stack 未确认。
- 6.1.116：精确源码构建 commit、原始构建 run、完整 patch stack 未确认；当前 5eb841b 是可复用比较端点。
- 6.1.174：run #296 的源码和构建参数已确认；历史实机安装文件与官方 6.1.174.tar.gz 的逐字节同一性未确认。
- 6.12.81：run/source/config 与运行时 Image/DTB hash 已有强证据；官方包与历史安装文件逐字节关系未确认。
- 6.18.63 N8-7：源码 commit、G5-A2 frozen input、N8-7 patch 和最终 Etcher artifact 已确认；最终镜像内部 Image、最终 .config、完整基础 patch stack 的独立 hash 未在结项报告中逐项列明。
- **6.18 DTB artifact identity must not be conflated:** R6-3 的早期 driver-inspection artifact DTB SHA256 为 5d2e5ff87df7a4e4e0d199efa8db24fbf8ef5143b5ba39f7b15cc50e1352df82，且与当时归档的 6.1.116 DTB 字节级相同；G5-A2 manifest 记录的 DTB SHA256 则为 5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0，两者不同。它们是不同构建工件，不能用 R6-3 的 hash equality 代替 N8-7 G5-A2 DTB 身份。N8-6 报告记录了 2026-12-05 运行时 DT 属性，但未单独记录该运行时 DTB 的 SHA256；运行时属性证据有效，二进制 hash 关联仍未闭环。
- 所有版本：不以 kernel release 字符串替代 source commit；不以源码 endpoint 替代运行 Image 身份；不以 DT source 相同替代实际加载 DTB hash。

**N8-8-0 阶段结论：** 五版本角色、已知源码端点、构建来源证据等级、关键资产 hash 和历史实机现象已形成统一矩阵。精确源码到历史运行 Image 的密码学级闭环并非所有版本都能取得；该缺口已显式记录，不阻止以高/中置信度源码端点继续进行静态差分，但任何结论必须注明比较限制。

## 3. 审查主线与优先级（按故障边界排序）

### 审查顺序说明

N8-8 不按源码目录机械遍历，也不以文件差异数量决定优先级。必须把历史源码审查、构建身份、实际调用条件、初始化顺序、最终运行状态和实机测试现象放在同一证据链中。源码相同但执行路径/前置状态不同，仍可能产生不同结果；源码不同但 Panther 不命中该分支，则不能作为根因。

### N8-8B：Synopsys STMMAC / DWMAC4 / GMAC TX 路径（第一技术优先级）

固定比较 Panther Synopsys ID 0x51 对应的实际 ops/platform path，覆盖：
- stmmac_xmit、DMA mapping、descriptor OWN、tail pointer、writeback/completion；
- dwmac4_dma_ops、dwmac4_core_ops、GMAC TX enable 与 TX protocol engine；
- MTL active queue、TX FIFO allocation、Store-and-Forward、TX pause/flow-control；
- GMAC_DEBUG、TPESTS/TFCSTS、MTL TX DEBUG 状态定义及统计；
- EEE/LPI 进入/退出与 TX wakeup；
- DMA interrupt/status、runtime PM、clock enable/disable 和错误处理。

N8-7 已证明本次帧的 mapping、OWN、Tail、completion/reclaim 与 GMAC 内部 TX engine WAIT/XFER；不得把这些已验证步骤列为需要重跑的测试。比较重点是 6.18 与黄金版本是否存在能影响 doorbell 后 TX engine 到 GMII 的软件差异。

### N8-8B-1：DWMAC4 TX queue → MTL FIFO → GMAC protocol engine 首轮审查（2026-12-07）

**状态：首轮静态审查 PARTIAL-CLOSED；未发现可解释当前 N8-7 现象的 MTL queue/TE/flow-control 直接软件回归。下一项转 N8-8C-1；EEE/LPI 生命周期差异保留为跨层待核项，交由 N8-8A-1 结合 RTL8211F 实际配置条件复核。**

#### B1.1 N8-7 G4 原始样本的位域重解码

本节只重解释已经归档的 G4 只读数据，不重新读取设备、不重新发帧、不重复 trace。

| G4 归档值 | 固定源码位定义 | 可支持的判断 |
|---|---|---|
| GMAC_CONFIG = 0x08072203 | GMAC_CONFIG_TE=BIT(1)，RE=BIT(0) | TE=1、RE=1；发送窗口中 MAC transmitter 处于 enable 配置 |
| MTL TX OP MODE = 0x003f000a | TXQEN=BIT(3)，TXQEN_AV=BIT(2)，TSF=BIT(1)，TQS=bits[24:16] | TXQEN=1、TSF=1、TQS=0x3f；TX queue enabled，Store-and-Forward enabled |
| MTL TX DEBUG = 0x00010012 | TXSTSFSTS=BIT(5)，TXFSTS=BIT(4)，TWCSTS=BIT(3)，TRCSTS=bits[2:1]，TXPAUSED=BIT(0) | TX status FIFO not full；TX FIFO not empty；FIFO controller active bit=0；read controller state=READ；TXPAUSED=0 |
| GMAC_DEBUG = 0x00000000 → 0x00030000 → 0x00070000 | TPESTS=BIT(16)；TFCSTS=bits[18:17]；TFCSTS 0=IDLE、1=WAIT、3=XFER | GMAC TX protocol engine 由 IDLE 进入 WAIT，再进入 XFER |

N8-7 报告记录 G4 共 20 次 GMAC_DEBUG 样本，首末样本跨度约 44.041µs，间隔约 2–3.5µs。GMAC_CONFIG、MTL TX OP MODE、MTL TX DEBUG 是同一 G4 采样窗口的只读快照；不可把不同寄存器读数夸大为同一硬件周期的原子快照。

**综合边界：** 已有证据不止证明 DMA descriptor 被回收；它还显示 TX queue enabled、Store-and-Forward、MTL FIFO 非空且 read controller 正在 READ、队列未处于 TXPAUSED，GMAC TX protocol engine 最终进入 XFER。软件可见链条已经推进至 GMAC 的 GMII/MII TX protocol engine。它仍不证明 TXC/TXD/TX_CTL 在 SoC pad 上出现正确电气波形，也不证明 RTL8211F 输入端收到信号。

#### B1.2 与 6.1.116 的 MTL TX queue 配置源码对照

固定源码：
- 6.1.116：unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e；
- 6.18.63：ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9。

两版 dwmac4_dma.c 的 dwmac4_dma_tx_chan_op_mode()：
- SF_DMA_MODE 分支均置位 MTL_OP_MODE_TSF；
- 均按 qmode 设置 TXQEN / TXQEN_AV；
- 均按 fifosz 计算 TQS=fifosz/256-1；
- 6.18 改用 dwmac4_addrs 地址描述和 u32_replace_bits()，6.1.116 使用固定地址宏及 mask/shift；对 Panther default DWMAC4 layout、queue0/channel0 的正常 SF 配置，未发现行为差异。

6.1.116 的 cut-through threshold 分支存在旧表达式 mtl_tx_op &= MTL_OP_MODE_TTC_MASK，而 6.18 使用 mtl_tx_op &= ~MTL_OP_MODE_TTC_MASK。该差异仅在非 SF_DMA_MODE 的 threshold/cut-through 分支触发；N8-7 实际 MTL TX OP MODE 的 TSF=1，说明当前发送配置是 Store-and-Forward，不能把该旧表达式差异当作本次帧的命中根因。归类 C（源码差异存在，但 Panther 本次配置不命中）。

两版 dwmac4_debug() 对 TX FIFO not-empty、status FIFO full、FIFO controller active、read-controller state、TXPAUSED 的位定义和统计语义一致；6.18 使用 FIELD_GET()，6.1.116 使用 shift/mask，未发现含义回归。

#### B1.3 Flow control 与 EEE/LPI 的实际条件

- N8-7 MTL TX DEBUG 的 TXPAUSED=0，GMAC TFCSTS 最终为 XFER 而不是 GEN_PAUSE；现有采样不支持“TX queue 正被 pause flow control 阻塞”作为解释。
- 6.18 phylink MAC ops 新增/使用 mac_enable_tx_lpi、mac_disable_tx_lpi 回调；6.1.116 则在 stmmac_mac_link_up() 内调用 phy_init_eee()、stmmac_eee_init() 和 stmmac_set_eee_pls()，并使用旧的 EEE timer / xmit disable 路径。两者均有硬件 LPI timer 与软件 timer fallback，但生命周期由驱动内部管理迁移为 phylink MAC callbacks，必须作为真实执行路径差异保留。
- 6.18 stmmac_mac_enable_tx_lpi() 只有在 STMMAC_FLAG_EN_TX_LPI_CLK_PHY_CAP 被平台设置时才使用 PHY 传入的 tx_clk_stop；默认 tx_lpi_clk_stop 来自 STMMAC_FLAG_EN_TX_LPI_CLOCKGATING。通用 DT parser 仅在 DT 存在 snps,en-tx-lpi-clockgating 时设置旧 flag；Panther DTS 没有该属性，Rockchip dwmac-rk glue 也未设置对应 LPI clock-gating flag。因此现有源码/DTS 证据不支持 Panther 启用 TX LPI clock gating；此结论是构建/源码条件确认，不是对 N8-7 当时 LPI_CTRL_STATUS 的运行时读回。
- N8-6 曾记录 6.18 系统 EEE enabled/active；但 N8-7 G4 未采样 GMAC4_LPI_CTRL_STATUS，故目标帧发送窗口内的 LPIEN、LPITXA、LPIATE、LPITCSE 状态仍为 unknown。
- N8-7 目标帧确实从 MTL FIFO 推进到 GMAC TX protocol engine XFER，降低了“EEE/LPI 使本帧完全无法唤醒 MAC TX engine”的可能性；但不能仅凭 XFER 排除 LPI 与 RGMII/PHY 之间的跨层时序问题。

EEE/LPI 源码调用模型差异已审查；结合 N8-01 的 EEE OFF 负对照后，当前因果优先级为 **D 级**。EEE runtime-active 是状态事实，但关闭后 TX 仍零捕获，因此不再作为主要故障候选，不重复切换或测试。

#### B1.4 N8-8B-1 首轮结论

1. 本帧 GMAC_CONFIG.TE=1 已由 N8-7 G4 读回，不再列为未知，也不再围绕 TE 生命周期重复审查。
2. TX queue enabled、TSF enabled、MTL FIFO not-empty/read、TXPAUSED=0、GMAC TPESTS/TFCSTS WAIT→XFER 均有既有运行时证据。
3. 6.1.116 与 6.18 的正常 SF queue setup 语义一致；6.1.116 cut-through threshold mask 差异未被 Panther 本次 SF 配置命中。
4. 未发现新的 DWMAC4 MTL queue/flow-control 源码差异能够解释“GMAC 内部已 XFER，但 iMac 未捕获”。
5. 目前最后一个软件可见正向点仍是 GMAC TX protocol engine；再往后需要 RK3566 TX clock / GRF / RGMII interface 与 PHY 实际执行链证据。下一步 N8-8C-1 复用 R6、G6-B 和 GMAC clock 历史审计，重点重排真实调用者、初始化顺序和构建版本，不重复 N8-6 运行时审计。

### N8-8C：Rockchip RK3566 glue / DTS / 时钟 / pinctrl 集成（第二技术优先级）

固定比较：
- stmmac platform glue（dwmac-rk 等）、SoC match data、Synopsys ID 0x51 ops 选择；
- Panther DTS 中 GMAC/MDIO/PHY 节点、phy-mode、clock inputs/outputs、TX/RX delay、reset GPIO/时序；
- CRU/PMUCRU clock parent/rate/enable 路径及错误处理；
- GRF/PMUGRF interface mode、pinctrl group、IO-domain 供电声明；
- 6.1.65、6.1.116 与 6.18.63 的设备树编译输入、overlay、DTB hash 和启动时实际加载身份。

N8-6 已完成的运行时 DT/pinctrl/clock/IO-domain 只读核查不得重复。N8-8 对这些内容只比较源码、DTS 和构建输入，明确区分 DTS 声明、driver call、运行时读数与真实电气状态。

### N8-8C-1：RK3566/RK3568 GMAC clock、GRF 与 powerup 执行链首轮审查（2026-12-07）

**状态：首轮静态执行链审查 PARTIAL-CLOSED；N8-8A-1 首轮静态调用链 PARTIAL-CLOSED；N8-8A-2 capability 位定义 CLOSED、实机值 UNKNOWN；N8-8D-1 kernel Image source/config/patch provenance CLOSED；N8-8D-2 base-image lineage PARTIAL-CLOSED、6.1.116 exact Image identity UNKNOWN；N8-8E 五版本统一矩阵 CLOSED；下一项 N8-8F 结论与最小后续建议。** 本节复用 R6、G6-B、N8-6 与既有 GMAC clock regression 报告；不重复 pinctrl/CRU/IO-domain 运行时读取，不访问设备。

#### C1.1 版本源码路径对照

| 项目 | 6.1.116 正常基线 | 6.1.174 / 6.12.81 故障线 | 6.18.63 N8-7 |
|---|---|---|---|
| clock enable | bulk prepare/enable；随后 enable clk_phy；检查 bulk/PHY clock 返回；等待 5ms | 逐项 clk_prepare_enable；未检查逐项返回；等待 100–200µs；设置 clk_enabled=true | bulk prepare/enable；enable clk_phy 并检查错误，失败时回滚 bulk clocks；RK3568 的 IO clock select / RMII gate helper 无 mask、实际 no-op；等待 5ms |
| CSU | 无 CSU disable 路径 | 调用 rockchip_csu_disable(csu_aclk/pclk) | 不再调用该 CSU 路径 |
| RGMII GRF 顺序 | CON0 delay values → CON1 interface selection + delay enable | CON1 interface selection + delay enable → CON0 delay values | generic masked interface selection（bits[6:4]）→ CON0 delay values → CON1 bit7 clear + delay enable |
| PHY regulator | regulator_enable 错误会打印，但旧 rk_gmac_phy_power_on() 最终仍返回 0 | 同 6.1.116 | regulator_enable 错误会向上返回并使 powerup/probe 失败 |
| powerup 调用 | rk_gmac_probe() 在 stmmac_dvr_probe() 前直接调用 rk_gmac_powerup() | 同旧式 probe 调用路径 | rk_gmac_probe() 注册 plat_dat->init；stmmac_dvr_probe() 入口立即调用 init，再进入 __stmmac_dvr_probe() |

6.1.174 的源代码身份已由 run #296/job #129816642520 锁定为 ophub/linux-6.1.y-rockchip@c2f148dece4b67ebd30aefad1bdd1990f41e5633；6.12.81 为 ophub/linux-6.12.y-rockchip@661b2d8bf1284556f8876d5ed5fb80c64b22f94c。两者的 Panther RK3568 RGMII helper 与逐项 clock enable/100–200µs 等待路径在本次检查的函数范围内一致。

#### C1.2 clock enable 差异的实际意义

1. 6.1.174/6.12.81 的逐项 clock enable 返回值不检查；若某个 clock prepare/enable 失败，函数仍可能继续并把 clk_enabled 标为 true。这是明确的错误处理退化。
2. 6.1.174/6.12.81 在 clocks enable 与 GRF/RGMII 配置、PHY regulator 上电之间只等待 100–200µs；6.1.116 和 6.18.63 均等待 5ms。该等待发生在 PHY regulator enable 之前，不能错误描述为“PHY 上电后少等 5ms”。
3. CSU 调用不是 Panther 当前路径上的有效动作：6.1.174 的 rockchip_csu provider 仅匹配 rk3562-csu；6.12.81 仅匹配 rk3562-csu / rk3572-csu，没有 rk3566-csu。两版 rk_gmac_csu_init() 在 rockchip_csu_get() 失败时将句柄设为 NULL；CSU helper 对未注册 provider 或 NULL handle 返回 0。因此 Panther RK3566 的 rockchip_csu_disable() 调用是 no-op，不能将其作为当前故障原因。
4. 6.18.63 恢复了 6.1.116 的 bulk enable + 5ms settle + enable error checking 方式。因此 6.1.174/6.12.81 的 clock enable 退化可以解释历史故障窗口中的一个高价值回归候选，但**不能单独解释 6.18.63 N8-7 仍然存在的外部帧未捕获**；6.18 已不走该退化路径。
5. 6.18 的 phy-supply regulator error handling 更严格；N8-6 已观察到 RTL8211F 绑定、1000/full link，N8-7 也有正常 RX 与 GMAC TX engine 活动，这与 regulator enable 失败不相符。没有必要为此重复 regulator 测试。

#### C1.3 RGMII GRF 写入顺序与位语义

Panther 实际匹配 RK3568 ops，GMAC1 resource base 0xfe010000，实例 ID=1；phy-mode=rgmii，TX/RX delay=0x30/0x10。

- 6.1.116：RK3568 专用 set_to_rgmii() 先写 CON0 的 RX/TX delay 值，再写 CON1 的 RGMII interface selection bits[6:4] 和 delay enable bits[1:0]。
- 6.1.174/6.12.81：set_to_rgmii() 先写 CON1（interface selection + delay enable），再写 CON0 delay 值；即 enable 早于 delay value。
- 6.18：rk3568_ops 新增 rk3568_init() 设置 GMAC1_CON1 地址和 gmac_phy_intf_sel_mask=GENMASK_U16(6,4)。rk_gmac_powerup() 先通过通用 mask path 设置 interface selection；随后 RK3568 helper 写 CON0 delay 值，再写 CON1 的 bit7 clear 与 delay enable。该顺序在 delay enable 前先装载 delay value，与 6.1.116 的关键顺序相近。
- G6-B/TRM 核对已确认 RK3568 CON1 bit7=0 对应 RMII/RGMII，bit7=1 对应 SGMII/QSGMII。6.1.65/6.1.116 的 RGMII 写入未将 bit7 纳入 write mask；6.18 明确清 bit7。按 TRM，6.18 的显式 clear 符合 RGMII 目标，不能仅因其与旧代码不同就判为回归。
- 两版 delay 字段仍为 CON0 RX[14:8]、TX[6:0]，enable 仍为 CON1 bit1/bit0；6.18 GRF_FIELD 与旧 HIWORD_UPDATE 的 7-bit mask/value 语义相同。

因此，6.1.174/6.12.81 的 enable-before-value 顺序是实际源码差异，但 6.18 已恢复 value-before-enable。6.18 当前失败不能直接归因于 6.1.174/6.12.81 的写入顺序。

**针对最终 N8-7 Image 的补丁栈限定：** 上表描述的是固定 6.18 源码函数的基础行为。最终 N8-7 Image 还应用了 Panther G5-A1 patch 0002（RK3568 checked RGMII callback）。因此最终运行代码不是仅有上游的 generic interface-select + void callback：checked callback 被选择时会跳过 generic selector 分支，在一个 callback 中按 selector(CON1) → CON0 delay values → CON1 mode/delay-enable 的顺序写入，随后 readback 校验 CON0/CON1；失败时按 CON1、CON0 顺序尝试 rollback。该补丁没有改变已确认的 selector/value/enable 先后关系，但增加了错误传播、readback 和失败回滚。

#### C1.4 powerup callback 的真实调用时序更正

R6 报告原先把“6.18 从 rk_gmac_probe 直接调用改为 plat_dat->init callback”推导成相对 STMMAC core probe 的时序改变。2026-12-07 对固定源码调用图复核后，已在 R6 报告中更正：

- 6.1.116：rk_gmac_probe() 在调用 stmmac_dvr_probe() 之前直接调用 rk_gmac_powerup()。
- 6.18：rk_gmac_probe() 注册 plat_dat->init=rk_gmac_init，再调用 devm_stmmac_pltfr_probe()；该路径进入 stmmac_dvr_probe()，其第一步调用 plat_dat->init()，之后才进入 __stmmac_dvr_probe()。

所以两个版本都在 STMMAC core 的 __stmmac_dvr_probe() reset/初始化路径之前执行 Rockchip powerup。变化是 callback/API 归属，不是相对 core reset 的先后顺序。不得再把 callback relocation 单独列为时序回归。

#### C1.5 125MHz 外部 clock 链与既有运行时证据

- Panther DT 声明 clock_in_out=input，SCLK_GMAC1 parent 指向 external fixed-clock gmac1_clkin，clock-frequency=125,000,000Hz。该项是设备树/CCF 模型，不是物理测量。
- N8-6 运行时 PHYCR2 readback 为 0x0023；按既有 RTL8211F 位域审计，bit0=CLKOUT_EN，因此软件寄存器状态显示 PHY CLKOUT enable 已置位。该证据削弱“6.18 因缺少 JL2xx1 workaround 而必然没有 CLKOUT enable”的推断；不重做 JL2xx1 事务审计。
- 但 PHYCR2 bit0=1 不等于示波器确认 CLKOUT pin 实际输出 125MHz；N8-6 未取得 live clk_summary/rate，未测 PHY CLKOUT 波形，也未测 RGMII TXC/TXD。
- N8-7 G4 的 GMAC_CONFIG.TE=1、MTL FIFO READ、GMAC TFCSTS=XFER 证明 MAC 内部时钟/发送状态机已活动到协议引擎；仍不证明 SoC pad 上的 RGMII 时钟/数据波形。
- 6.18 RK3568 speed callback 对 1Gbps 设置 clk_mac_speed=125MHz。与旧版一样，clk_set_rate 错误会记录日志，但不会阻止后续 MAC enable。N8-7 GMAC_CONFIG 的 1Gbps speed 字段不能替代 CCF live rate 或引脚波形测量。

#### C1.6 N8-8C-1 首轮结论与候选排序

1. **历史回归候选（6.1.116→6.1.174/6.12.81）：** 逐项 clock enable 未检查错误 + settle 从 5ms 缩短到 100–200µs，源码与构建身份有直接证据，且发生在 RGMII/PHY 初始化前。属于高价值历史回归候选；尚无时钟失败日志/波形证明它就是根因。
2. **当前 6.18.63 N8-7 故障：** 6.18 已恢复 bulk clock enable、错误检查和 5ms settle；因此前述历史回归不能单独解释 N8-7 的 GMAC 内部 XFER 后未捕获。
3. **GRF bit7 / delay 顺序：** 6.18 显式清 bit7 符合 TRM 的 RGMII 编码；delay value-before-enable 顺序与 6.1.116 相近。没有 live GRF readback 但没有证据支持把它列为首要根因。
4. **外部 125MHz clock：** DT parent 链与 PHYCR2 CLKOUT_EN=1 已有软件证据；物理 clock waveform 和 live CCF rate 仍 unknown。保持为硬件边界未证实项，不通过新增设备探测来填补。
5. **callback/init 时序：** 相对 STMMAC core reset 的顺序没有变化，降级排除。

**N8-8C-1 阶段结论：** 当前可用静态证据已解释 6.1.174/6.12.81 的 clock bring-up 退化，并证明 6.18 采用更接近 6.1.116 的 bulk/5ms 路径；但 N8-7 仍未跨过 MAC→RGMII 物理输出边界。下一项进入 N8-8A-1，只复核 6.18 RTL8211F/phylib/EEE/CLKOUT 实际调用条件和时序，复用既有 PHYCR2/JL2xx1/RGMII 位域结论，不重复位域审计或硬件测试。

### N8-8A：Realtek RTL8211F / phylib / phylink（第三技术优先级）


### N8-8A-2：DWMAC4 EEE capability bit 与既有日志核查（2026-12-07）

**状态：源码位定义 CLOSED；实际硬件 feature 值与运行态 EEE 仍 UNKNOWN。** 本项只读取固定源码和仓库已有日志，没有设备操作。

#### A2.1 DWMAC4 capability 的确切来源

6.18.63 固定源码中：
- GMAC HW Feature 0 寄存器地址由 DWMAC4 定义为 GMAC_HW_FEATURE0；
- bit 13 定义为 GMAC_HW_FEAT_EEESEL；
- dwmac4_get_hw_feature() 从 ioaddr + GMAC_HW_FEATURE0 读取该寄存器，并执行 dma_cap->eee = (hw_cap & GMAC_HW_FEAT_EEESEL) >> 13；
- stmmac_hw_init() 调用 stmmac_get_hw_features()，成功时打印 “DMA HW capability register supported”，并把读取结果保存在 priv->dma_cap。

因此 6.18 EEE 是否进入 phylink-managed 路径，不是由 CONFIG_REALTEK_PHY 或 DTS 单独决定，而是依赖运行时 GMAC_HW_FEATURE0 bit13，同时要求平台未设置 STMMAC_FLAG_EEE_DISABLE。RGMII 已在 6.18 STMMAC 的 LPI interface mask 支持集合内。

#### A2.2 既有启动日志能证明什么

已读取并核对：
- evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log；
- evidence/boot/2026-12-04-panther-x2-6.18.63-g5-a2-3e-bl02-uart-redacted.log。

两份日志都出现：
- rk_gmac-dwmac fe010000.ethernet: DMA HW capability register supported；
- G5-A2 probe diagnostic 输出 PHYCR2 post-reset readback 0x0023；
- 3E-BL-02 只读阶段的 eth0 始终为 state DOWN，phydev sysfs link absent，PHY association FAIL，Link detected=no；
- 该阶段没有打开 eth0，且策略明确禁止 raise eth0 / alter EEE / transmit frames；
- ethtool EEE 查询返回 netlink error: Operation not supported，脚本据此记录 “EEE enabled/active: FAIL”。

**必须更正对该 EEE FAIL 的解读：** 该失败发生在 eth0 DOWN、PHY 未 attach 的只读阶段，不能证明硬件不支持 EEE，也不能证明 N8-7 链路运行时 EEE disabled。它只是“接口未打开时无法取得 EEE 状态”的预期结果。两份日志均只打印 capability register supported，没有打印 GMAC_HW_FEATURE0 原始值或 EEESEL bit13，因此不能从日志反推出 dma_cap.eee。

同理，PHYCR2=0x0023 是 G5-A2 专用 probe/readback 位置的早期值，发生在后续 attach/config_init 路径之前；不能作为 config_init 后 bit5 的最终状态，也不能作为 N8-7 发帧瞬间 PHY EEE 状态。

#### A2.3 构建配置与运行身份缺口

当前仓库可见的 B1 kernel.config.fragment 与本次 6.18 N8-7 镜像不是同一构建输入，不能拿来代表 N8-7 的最终 .config。已检索当前仓库文件树，未找到可直接关联 N8-7 最终 Image 的完整 .config 或逐项 Kconfig manifest；N8-8-0 已记录的 build/image/source identity 缺口继续保留。当前可确认的 6.18 源码路径包含 REALTEK_PHY driver 与 PHYLINK 调用，但最终镜像中的 CONFIG_REALTEK_PHY / CONFIG_PHYLINK 配置值仍应以该镜像构建记录或 config artifact 为准。

#### A2.4 更新后的候选等级

- **EEE/LPI 管理模型差异：D 级（不作为主要根因）**。尽管 `ethtool --show-eee eth0` 确认 EEE enabled-active，N8-01 已在 EEE disabled 条件下重复相同 TX 观察，iMac 仍零捕获；这比当前 active 状态更直接，不支持将 EEE 列为主要根因。
- **EEE 不支持 / dma_cap.eee=0：未知，不得推断**。只有寄存器 feature bit 或已归档 ethtool capability 输出能确认。
- **PHYCR2 bit5 最终状态：未知**。0x0023 不能替代 config_init 后读回。
- **6.18 PHY init 省略旧版 soft reset：C 级（保持）**。没有新的最终 PHY 状态证据，优先级不变。

**N8-8A-2 阶段结论：** 已把 EEE feature 判断精确定位到 GMAC_HW_FEATURE0 bit13，并纠正两份 G5-A2/3E 日志中 “EEE FAIL” 的证据含义：由于接口 DOWN 且 PHY 未 attach，该结果不能用于判断链路运行时 EEE。结项后补充证据已确认运行态 EEE enabled-active；仓库仍没有 N8-7 实机 GMAC feature bit 原始值、发送瞬间 TX LPI 状态或最终 PHYCR2 bit5 值。A1/A2 目前已完成静态路径和现有日志能提供的证据，不再要求用户重跑 3E 或 N8-7。下一步转入 N8-8D：只读梳理 Armbian 构建来源、patch stack、.config/DTB/镜像身份缺口；如构建输入无法闭环则明确标 unknown，不启动构建。





### N8-8A-2：DWMAC4 EEE capability bit 与既有日志核查（2026-12-07）

**状态：源码位定义 CLOSED；实际硬件 feature 值与运行态 EEE 仍 UNKNOWN。** 本项只读取固定源码和仓库已有日志，没有设备操作。

#### A2.1 DWMAC4 capability 的确切来源

6.18.63 固定源码中：
- GMAC HW Feature 0 寄存器地址由 DWMAC4 定义为 GMAC_HW_FEATURE0；
- bit 13 定义为 GMAC_HW_FEAT_EEESEL；
- dwmac4_get_hw_feature() 从 ioaddr + GMAC_HW_FEATURE0 读取该寄存器，并执行 dma_cap->eee = (hw_cap & GMAC_HW_FEAT_EEESEL) >> 13；
- stmmac_hw_init() 调用 stmmac_get_hw_features()，成功时打印 “DMA HW capability register supported”，并把读取结果保存在 priv->dma_cap。

因此 6.18 EEE 是否进入 phylink-managed 路径，不是由 CONFIG_REALTEK_PHY 或 DTS 单独决定，而是依赖运行时 GMAC_HW_FEATURE0 bit13，同时要求平台未设置 STMMAC_FLAG_EEE_DISABLE。RGMII 已在 6.18 STMMAC 的 LPI interface mask 支持集合内。

#### A2.2 既有启动日志能证明什么

已读取并核对：
- evidence/boot/2026-12-05-panther-x2-6.18.63-g5-a2-3e-uart-redacted.log；
- evidence/boot/2026-12-04-panther-x2-6.18.63-g5-a2-3e-bl02-uart-redacted.log。

两份日志都出现：
- rk_gmac-dwmac fe010000.ethernet: DMA HW capability register supported；
- G5-A2 probe diagnostic 输出 PHYCR2 post-reset readback 0x0023；
- 3E-BL-02 只读阶段的 eth0 始终为 state DOWN，phydev sysfs link absent，PHY association FAIL，Link detected=no；
- 该阶段没有打开 eth0，且策略明确禁止 raise eth0 / alter EEE / transmit frames；
- ethtool EEE 查询返回 netlink error: Operation not supported，脚本据此记录 “EEE enabled/active: FAIL”。

**必须更正对该 EEE FAIL 的解读：** 该失败发生在 eth0 DOWN、PHY 未 attach 的只读阶段，不能证明硬件不支持 EEE，也不能证明 N8-7 链路运行时 EEE disabled。它只是“接口未打开时无法取得 EEE 状态”的预期结果。两份日志均只打印 capability register supported，没有打印 GMAC_HW_FEATURE0 原始值或 EEESEL bit13，因此不能从日志反推出 dma_cap.eee。

同理，PHYCR2=0x0023 是 G5-A2 专用 probe/readback 位置的早期值，发生在后续 attach/config_init 路径之前；不能作为 config_init 后 bit5 的最终状态，也不能作为 N8-7 发帧瞬间 PHY EEE 状态。

#### A2.3 构建配置与运行身份缺口

当前仓库可见的 B1 kernel.config.fragment 与本次 6.18 N8-7 镜像不是同一构建输入，不能拿来代表 N8-7 的最终 .config。已检索当前仓库文件树，未找到可直接关联 N8-7 最终 Image 的完整 .config 或逐项 Kconfig manifest；N8-8-0 已记录的 build/image/source identity 缺口继续保留。当前可确认的 6.18 源码路径包含 REALTEK_PHY driver 与 PHYLINK 调用，但最终镜像中的 CONFIG_REALTEK_PHY / CONFIG_PHYLINK 配置值仍应以该镜像构建记录或 config artifact 为准。

#### A2.4 更新后的候选等级

- **EEE/LPI 管理模型差异：D 级（不作为主要根因）**。尽管 `ethtool --show-eee eth0` 确认 EEE enabled-active，N8-01 已在 EEE disabled 条件下重复相同 TX 观察，iMac 仍零捕获；这比当前 active 状态更直接，不支持将 EEE 列为主要根因。
- **EEE 不支持 / dma_cap.eee=0：未知，不得推断**。只有寄存器 feature bit 或已归档 ethtool capability 输出能确认。
- **PHYCR2 bit5 最终状态：未知**。0x0023 不能替代 config_init 后读回。
- **6.18 PHY init 省略旧版 soft reset：C 级（保持）**。没有新的最终 PHY 状态证据，优先级不变。

**N8-8A-2 阶段结论：** 已把 EEE feature 判断精确定位到 GMAC_HW_FEATURE0 bit13，并纠正两份 G5-A2/3E 日志中 “EEE FAIL” 的证据含义：由于接口 DOWN 且 PHY 未 attach，该结果不能用于判断链路运行时 EEE。结项后补充证据已确认运行态 EEE enabled-active；仓库仍没有 N8-7 实机 GMAC feature bit 原始值、发送瞬间 TX LPI 状态或最终 PHYCR2 bit5 值。A1/A2 目前已完成静态路径和现有日志能提供的证据，不再要求用户重跑 3E 或 N8-7。下一步转入 N8-8D：只读梳理 Armbian 构建来源、patch stack、.config/DTB/镜像身份缺口；如构建输入无法闭环则明确标 unknown，不启动构建。




### N8-8A-1：RTL8211F-CG → phylib/phylink → STMMAC EEE/LPI 实际执行路径（2026-12-07）

**状态：静态调用链首轮 PARTIAL-CLOSED。** 固定源码：
- 6.18.63：ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9；
- 6.1.116 比较端点：unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e。
6.1.116 实际运行镜像与此源码端点的精确绑定仍有身份缺口；不要把源码对照直接提升为实机确定差异。

#### A1.1 6.18 普通 RTL8211F-CG 的真实调用顺序

Panther 的 PHY ID 0x001cc916 命中 realtek_drvs[] 中 exact RTL8211F 项，普通 CG 分支，不是 RTL8211F(D)(I)-VD。实机历史记录 PHY 地址 0、phy-mode=rgmii、IRQ=POLL；DTS 无 realtek,aldps-enable、realtek,clkout-disable、realtek,led-data、wakeup-source 或 PHY LED 子节点。

6.18 实际链条（源码确认）：

1. MDIO PHY device 与 Realtek driver 绑定，调用 rtl8211f_probe()。该 probe 先走 rtl821x_probe()，解析 optional ALDPS/CLKOUT 属性；随后无条件清除 RTL8211F WOL page 0xd8a reg16 的 PME event bits（写 0）。Panther 没有 wakeup-source，因此后续 wake IRQ 注册分支不命中。该 WOL 清理不是发送路径配置，当前降级为低相关性。
2. STMMAC 的 stmmac_init_phy() 通过 phylink 连接 PHY；phylink_connect_phy() → phylink_attach_phy() → phy_attach_direct()。
3. phy_attach_direct() 设置 PHY interface、IRQ 等关键参数后，明确调用 phy_init_hw()。
4. phy_init_hw() 先 deassert reset，再执行 PHY driver config_init()。普通 RTL8211F 的 rtl8211f_config_init() 顺序为：ALDPS helper → RGMII delay helper → CLKOUT helper → LED config → PHY EEE helper。
5. Panther 未配置 realtek,aldps-enable，ALDPS helper直接 no-op；未配置 realtek,clkout-disable，CLKOUT helper直接 no-op，不触发它内部的 genphy_soft_reset()；RGMII=rgmii 则 PHY TX/RX 内延迟均配置为 0；无 PHY LED 配置时 LED helper 不构成有效的板级 LED 重配置。
6. 最后 rtl8211f_config_phy_eee() 无条件对 page 0xa43 reg 0x19 的 PHYCR2 bit5 做 mask-clear。该动作不由 DT 属性门控，也不检查 EEE link-up 是否已经发生。

#### A1.2 与 6.1.116 黄金源码的实质差异

| 项目 | 6.1.116 旧路径 | 6.18.63 新路径 | Panther 命中情况 |
|---|---|---|---|
| PHY probe | RTL8211F probe 缓存 PHYCR1/PHYCR2 相关状态；旧代码不执行 6.18 新增的无条件 PME 清理写 | rtl8211f_probe() 无条件清 page 0xd8a reg16 | 6.18 命中；与普通 TX 无直接机制联系，低优先级 |
| config_init 组织 | 单体函数：ALDPS mask update → RGMII delay → optional LED → restore cached PHYCR2 CLKOUT_EN | 拆分 helper：ALDPS → RGMII delay → optional CLKOUT disable → LED → PHY EEE | 普通 CG/RGMII 命中共同路径；optional 属性分支不命中 |
| PHYCR2 bit5 | 不主动清除 PHY-mode EEE bit5，旧代码主要 mask 更新 bit0 CLKOUT_EN | 无条件清除 PHYCR2 bit5，注释明确为 Disable PHY-mode EEE so LPI is passed to the MAC | 6.18 确定命中；这是本次最重要 PHY 生命周期差异 |
| soft reset | 普通 CG 的旧 config_init() 在 has_phycr2 路径恢复 CLKOUT_EN 后调用 genphy_soft_reset() | 默认 Panther DT 下 CLKOUT helper no-op，config_init 结束不再无条件 soft reset | 6.18 不命中 soft reset；实质时序差异，最终硬件副作用尚无读回证据 |
| resume | 旧 RTL8211F resume 主要走 genphy_resume + 20ms settle | 新 resume 走 genphy_resume + 20ms，并重新应用 RGMII delay | 仅系统恢复路径；N8-7 冷启动/单帧证据未表明经历 suspend/resume，当前不命中 |

**解释边界：** 6.18 的 phy_init_hw() 本身并不意味着一定执行 RTL8211F driver 的 soft_reset callback；RTL8211F 普通项未提供可替代旧 config_init 中显式 genphy_soft_reset() 的无条件 reset 路径。因此“6.18 省略旧版 config_init 末尾 reset”是代码事实；它是否导致某个 PHY strap/vendor 状态未按预期锁存，当前没有 reset 后/最终寄存器序列或电气证据，不能直接判根因。

#### A1.3 EEE/LPI：两版实际管理模型不同，不是简单的“开/关”差异

**6.1.116：MAC link-up 时按需初始化 EEE**
- stmmac_mac_link_up() 在 phy != NULL && dma_cap.eee 条件下调用 phy_init_eee(phy, !plat->rx_clk_runs_in_lpi)；
- 根据返回值设置 priv->eee_active，随后调用 stmmac_eee_init()，并设置 eee_enabled / tx_lpi_enabled、EEE PLS。
- 这是一条由 STMMAC MAC link-up callback 直接管理的旧式路径；是否执行取决于实际 MAC feature register 的 dma_cap.eee。
- 6.1.116 PHY config_init() 不会主动清除 PHYCR2 bit5，故 PHY-mode EEE 状态可能保留既有 PHY 配置；现有历史报告未给出其最终 bit5 readback。

**6.18.63：phylink 管理 EEE/LPI**
- stmmac_phylink_setup() 设置 mac_managed_pm=true、mac_requires_rxc=true。当且仅当 priv->dma_cap.eee 且平台未设置 STMMAC_FLAG_EEE_DISABLE 时，RGMII 被加入 lpi_interfaces，设置 LPI capabilities、timer，并将 eee_enabled_default=true。
- phylink_create() 还要求 MAC ops 实现 LPI enable/disable、LPI capabilities 非零、interface 在 LPI mask 中，才令 mac_supports_eee=true；默认 EEE 和 TX-LPI 配置随之置为 enabled。
- phylink_bringup_phy() 在 MAC 支持且默认 EEE enabled 时调用 phy_support_eee()，并把 EEE/TX-LPI timer 配置写入 PHY 软件状态；随后按 PHY 能力读取 TX clock-stop capability。
- PHY link change 将 phydev->enable_tx_lpi 复制到 phylink；link-up 后若 mac_supports_eee && phy_enable_tx_lpi，调用 phylink_activate_lpi()，进而调用 stmmac_mac_enable_tx_lpi()。
- STMMAC callback 设置 eee_active/eee_enabled，配置 LPI timer；硬件 timer 设置失败会退回 software timer，但 callback 仍返回 0。
- 与上述 MAC-managed EEE 配套，RTL8211F config_init() 清除 PHYCR2 bit5，使 PHY 不在 PHY-mode 自行处理 EEE LPI，而把 LPI 交给 MAC。

**关键未知：** N8-7 归档尚未证明 6.18 实机 dma_cap.eee 是否为 1、phylink 是否实际进入 mac_supports_eee 分支、PHY enable_tx_lpi 最终值，以及 N87M 发送瞬间 MAC 是否处于 LPI / wakeup 过渡。GMAC_CONFIG 和 G4 TPESTS/TFCSTS 的已存样本不能回答这些问题。不得据源码的 eee_enabled_default=true 就断言设备一定启用了 EEE；其前置 feature 条件仍须满足。

#### A1.4 对 N8-7 现象的候选排序

1. **D 级：6.18 EEE/LPI 所有权与调用模型变化（非当前主要根因）。** 源码差异明确且普通 RTL8211F-CG/RGMII 命中；若实机 dma_cap.eee=1，则 6.18 会走 phylink-managed LPI，旧版则由 STMMAC link-up 中 phy_init_eee() / stmmac_eee_init() 管理。PHY bit5 还被新驱动无条件清除。但 N8-01 已在 EEE disabled 时复测相同 TX，iMac 仍零捕获，故此差异不作为当前主要根因候选。
2. **C 级：旧 config_init 尾部 soft reset 被省略。** 确实是 Panther 默认属性组合下的实际调用差异，但缺少 reset 对最终 PHYCR2、RGMII/时钟输出和发送路径的因果证据；PHY 已建立 1Gbps/full link，N8-7 GMAC engine 已进入 XFER，暂不优先。
3. **D 级：6.18 probe 无条件 PME event clear。** 确实执行，但属于 PHY WOL event 配置，与正常数据 TX 无直接路径关联。
4. **D 级：LED、VD-only CLKOUT、ALDPS opt-in、PHY IRQ handler、resume delay。** 当前 Panther 普通 CG DT/冷启动条件下不命中或无证据命中，不作为当前 TX 根因候选。

#### A1.5 下一步只补静态证据，不触碰设备

- 核对 6.18 STMMAC feature-register decode 如何设置 dma_cap.eee，确认 RK3566 DWMAC4 读取哪个 HW feature bit；再查 N8-7 已归档启动日志/trace 是否已有该 capability 的只读打印。
- 查 6.18 build .config 是否启用 CONFIG_REALTEK_PHY、CONFIG_PHYLINK，并把实际 6.18 image build manifest 与运行日志身份关联；6.1.116 实际镜像身份缺口继续单独标记。
- 从既有启动日志查 EEE initialized、Energy-Efficient Ethernet、LPI 或 ethtool 输出；没有记录就标记 unknown，不要求用户重跑。
- 在静态资料足够后再决定是否进入 N8-8D/E。不得为补 EEE 状态而在 Panther 上执行 ethtool set、MDIO 读写、EEE toggle、重启或再次发送帧。

**N8-8A-1 阶段结论：** 已确认 6.18 把普通 RTL8211F-CG 的 PHY-mode EEE bit5 清除，并在 MAC 支持 EEE 时采用 phylink-managed LPI；6.1.116 使用旧式 STMMAC link-up phy_init_eee() 路径，且旧 PHY driver 不主动清 bit5。这个差异比 probe 的 PME 清理更值得继续追踪，但目前缺少 N8-7 实机 dma_cap.eee、phylink LPI active 状态和发送瞬间 LPI/wakeup 证据。下一项先做**N8-8A-2：只读源码与既有日志核实 DWMAC4 EEE capability bit 和构建配置**，不做新实机测试。



固定比较：
- 6.18.63：ophub/linux-6.18.y，commit aee4e352a15d636cbc484f56819c6e59474dfd9f；
- 6.1.65：unifreq/linux-6.1.y，commit 4428b96f34a16e9a0beeed1dcb0ae3d4326145fc；
- 6.1.116：黄金基线的实际构建源码 commit、patch stack 尚需从仓库构建记录固定，不得用近似 tag 替代。

重点文件/调用路径：
- drivers/net/phy/realtek/realtek_main.c（6.18）与 drivers/net/phy/realtek.c（旧 6.1 树）；
- RTL8211F PHY ID、probe/config_init、ALDPS、RGMII delay、EEE、LED/clock output、suspend/resume；
- phylib state machine、genphy_read_status、link-down/up、软复位与 autoneg；
- phylink MAC/PHY interface 配置与 Rockchip glue 的协作；
- PHY driver callback、延时/寄存器页操作、错误处理和恢复路径。

已知初始差异（待重新固定源码逐项核对，不等于根因）：
- 6.18 RTL8211F config_init 包含 ALDPS、RGMII delay、clock output、LED 和 PHY EEE 配置等分步 helper；
- 6.1 旧版 config_init 以 page/register 方式设置 ALDPS/RGMII delay，并调用 genphy_soft_reset；
- 6.18 对普通 RTL8211F 的 resume 会重新配置 RGMII delay；相关新代码必须检查具体 PHY variant 与调用条件；
- 6.18 显式 PHY-mode EEE 配置与 6.1 旧实现存在差异。
每项差异都必须追踪来源 commit、适用 PHY ID/variant、实际调用条件及是否可能影响 TX。不得仅凭函数存在差异推断因果。


### N8-8D-1：N8-7 最终 Image 的 kernel source / patch / config provenance（2026-12-07）

**状态：N8-7 内核 Image 身份与项目补丁栈 CLOSED；基础镜像其余组件来源 PARTIAL。** 本节读取了真实 Actions workflow 与 run 元数据，不仅依据报告摘要。

#### D1.1 最终 Image 的实际构建记录

- 最终 Etcher package workflow：run 47710847360，workflow ID 443424247，workflow path .github/workflows/build-panther-x2-n8-7-etcher-package.yml，branch project-a-n8-7-g2-g4-static-audit，workflow head commit efecb0764502111ab489a706d704ae6d5937b3e6。
- 同一 workflow 的前序 run 47710817127 使用同一 workflow、同一分支，后续 run 47710847360 是最终候选 artifact；本节不要求重跑任何 workflow。
- N8-7 workflow 固定 KERNEL_SOURCE_REPO=https://github.com/ophub/linux-6.18.y.git，KERNEL_SOURCE_COMMIT=aee4e352a15d636cbc484f56819c6e59474dfd9f；在 ubuntu-24.04 runner 使用 aarch64-linux-gnu 工具链直接 make Image。
- 最终 kernel release 被检查为 6.18.63+；构建时从冻结 G5-A2 artifact 取 kernel.config，SHA256=aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045，执行 olddefconfig 后逐项比较，确认配置没有 drift。
- 最终 Etcher artifact ID 16014951376，ZIP size 119,690,602 bytes；ZIP SHA256 0f060dfe18f3a34f8220f6609053c08822f8ebb6dc084dda3ec7e3a1d0a8b0f8。Raw image SHA256 6352c1e5edc1307be457364618fab0c67d9dc91d020ad16673bf0cd9470d914b；compressed image SHA256 f3441645f718844787c9456efcaea1222e2598affc0f3675feec0af4d7e6f902。与 N8-7 closeout 记录一致。

#### D1.2 最终 N8-7 Image 的 patch stack（按实际应用顺序）

N8-7 workflow 在固定 Ophub source commit 上，先从 G5-A2 definition commit 39d4344a9c94b0150cc8c55179cd37989d8cef77 取出并应用以下 6 个 patch，然后应用 N8-7 trace patch，并执行 rework-tracepoint-layout.py，最后编译 Image：

| 顺序 | 项目补丁 | SHA-256 | 实际影响 |
|---|---|---|---|
| 1 | 6.18.63/0001-net-stmmac-rockchip-safe-gmac-exit.patch | 2504e3ab21c21ff28cc069410ea6c26e3f740ad02664a1560b1b2f504ca24772 | 保护失败 probe/exit 路径，不在正常成功 powerup/powerdown 序列改变行为 |
| 2 | 6.18.63/0002-net-stmmac-rockchip-check-rk3568-rgmii-grf.patch | 042c207dc77dfdcfe3765854452dd221ee6bc7aba729a390cd99db447ef744bf | Panther RK3568 RGMII 使用 checked callback；selector→CON0→CON1 写入、readback 和 rollback |
| 3 | 6.18.63/0003-net-stmmac-rockchip-pair-powerup-powerdown-state.patch | faedaa0cda2e5ba526538aa317aa47786f109bcf920423b444389d533083f9f1 | 增加 PHY supply、runtime-PM ref、integrated-PHY power ownership 状态；powerup 错误时 unwind |
| 4 | 6.18.63/0004-net-stmmac-balance-runtime-pm-on-probe-error.patch | 1c90798801230edd9ff6fa9b2c925de900d65fed74896168aa0cff15c66d6552 | 只修复 STMMAC probe 失败分支的 runtime-PM 引用平衡 |
| 5 | 6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch | 9fb9d22810bd928a61fead0284db25aacb987ae93d198897a874bf3af1a97d8f | 在 RTL8211F probe PME cleanup 后只读 PHYCR2；不写 PHYCR2 数据寄存器 |
| 6 | 6.18.63-g5-a2/0002-phy-core-guard-runtime-put-when-disabled.patch | 036d2530759c668b4ebb57420ef5383672a5b76f36ea395cd6f55069cf8777b4 | generic PHY runtime-PM disabled 时跳过不匹配的 put |
| 7 | 6.18.63-n8-7/0001-net-stmmac-n87-g1-g4-tracepoints.patch（rework 后最终 patch） | 8d3baa65164a5ad0fc55e369c181990b78ea1d0ae616f0e157403e0848e8873b | N8-7 G1-G4 trace/只读 G4 状态采样 |

**特别纠正 N8-5 与 N8-7 Image 的关系：** N87 READY-WAIT base-image run 47606277384 的制作 workflow 曾下载 N8-5 passive-probe Image，并把它暂时装入 base image；但 N8-7 最终 kernel workflow 从固定 Ophub source commit 重新编译新的 N8-7 Image，并覆盖 base image 中的 Image 与 kernel.config。N8-7 最终 workflow 实际 patch loop 只应用上述 G5-A1/G5-A2 六个 patch + N8-7 patch，**没有应用 N8-5 P2/P3 patches**。因此 N8-5 patch 不属于最终 N8-7 kernel Image 的代码身份；N8-5 工具/脚本是否作为用户态辅助文件留在 data partition，不改变这一结论。

#### D1.3 最终 kernel config 与 DTB 证据

- G5-A2 kernel build run 46799140824（workflow commit 39d4344a9c94b0150cc8c55179cd37989d8cef77）从冻结 G4-P1 kernel.config 与 G5-A1 network fragment 合并，olddefconfig 后生成 SHA256=aa7edf... 的 config；workflow 明确验证 CONFIG_STMMAC_ETH、CONFIG_STMMAC_PLATFORM、CONFIG_DWMAC_ROCKCHIP、CONFIG_MDIO_BUS、CONFIG_PHYLIB、CONFIG_REALTEK_PHY 等为 y。
- N87 package workflow run 47606277384 又明确验证 CONFIG_PHYLINK=y、CONFIG_PHYLIB=y、CONFIG_REALTEK_PHY=y、CONFIG_STMMAC_ETH=y、CONFIG_DWMAC_ROCKCHIP=y 等 required symbols；N8-7 workflow复用相同 G5-A2 config SHA 并确认 olddefconfig 无 drift。故最终 N8-7 Image 中这些驱动均为 built-in 配置，不是依赖模块加载顺序。
- N87 base-image workflow从 G5-A2 DTB artifact 读取 Panther DTB，并验证 SHA256=5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0；N8-7 workflow只覆盖 Image/kernel.config，不覆盖 DTB。因此 N8-7 final package 继承该 G5-A2 DTB。注意 R6-3 早期 driver-inspection DTB SHA 5d2e5ff... 是另一份工件，不能替代最终 DTB hash。
- N8-7 workflow从 N87 base image 提取 u-boot.itb，并与仓库 JP-TvBox-u-boot.itb 做 cmp；但该 workflow没有重新编译 U-Boot。U-Boot、boot.scr、uInitrd、rootfs/data partition 均继承 base-image 流程，不能把它们误说成由 N8-7 kernel compile 产生。

#### D1.4 Armbian / Ophub / Panther 的来源归因

| 层 | 当前可证来源 | 不能外推的内容 |
|---|---|---|
| N8-7 Linux kernel 基础代码 | ophub/linux-6.18.y 固定 commit aee4e352... | 不能称为 Armbian framework 自行编写的驱动；也不能仅凭 Ophub repo 名称将全部代码归为 Rockchip BSP |
| RK3566 glue、Realtek PHY、STMMAC | 固定 Linux source commit 中的相应文件 + Panther 项目 patch stack | 各个 upstream/vendor 原始贡献的更早 ancestry 尚未逐 commit 归因 |
| Panther board/kernel integration | 上表 G5-A1/G5-A2/N8-7 项目补丁及固定 DTB | 不是 Armbian 通用补丁；具体每个 patch 都属于本仓库的 Panther Project A overlay |
| N8-7 kernel build | 本仓库 GitHub Actions 直接 fetch kernel source、套用项目 patch、用交叉编译器构建 Image | 不是从 Armbian Build framework 完整执行一次标准 kernel packaging |
| DTB/U-Boot/rootfs/base image | 从 G5-A2/G6-A/N87 base-image artifacts 继承；其中 DTB hash 已固定 | G6-A 更早的 Armbian rootfs、U-Boot build provenance 仍需追溯，当前不能声称整张 Etcher 镜像全部由 N8-7 workflow 从 Armbian 源码重建 |

#### D1.5 对 N8-8B/C/A 既有结论的影响

1. N8-8C-1 的 upstream source comparison 需要以上述最终 patch overlay 为准。C1.3 的 RGMII selector/value/enable 顺序结论仍成立，但最终 N8-7 Image 实际执行的是 G5-A1 patch 0002 的 checked callback，增加 GRF readback、rollback 和错误传播；不能只写成未打补丁的 upstream callback。
2. G5-A1 patch 0003 会在 Panther powerup/powerdown 路径执行资源 ownership/runtime-PM 引用管理；这不是 6.18 upstream 默认代码。其是否发生异常没有当前日志证据，但它属于真实运行代码，后续统一矩阵必须纳入。
3. G5-A1 patch 0001 与 0004 分别只作用于 exit/probe error path；N8-7 正常 probe/link-up 的现有证据没有显示这些错误分支命中，优先级低。
4. G5-A2 PHYCR2 readback patch 只在 probe PME cleanup 后读取 PHYCR2，不改变 bit5；它解释了 0x0023 的观测时点。G5-A2 generic PHY runtime-PM patch修正 disabled-PM 的 put guard，不是 RTL8211F config_init 或 TX data path 配置。
5. N8-7 trace patch属于运行 Image 的真实代码身份；N87M 发送时启用 trace events，存在观测插桩开销，但没有引入 sleep/delay、寄存器写入或新的硬件配置。故 N8-7 现象首先限定为“该 instrumented Image 下的单帧结果”，不能不加区分地外推到无 N8-7 patch 的 clean 6.18 kernel。

**N8-8D-1 阶段结论：** N8-7 kernel Image 的 source commit、config SHA、patch stack 和 built-in 网络驱动配置已经闭环；最终 DTB SHA 也可从 base-image workflow 固定。N8-7 kernel 不是 N8-5 patch overlay，也不是直接安装 Armbian kernel package。剩余缺口集中在 G6-A rootfs/U-Boot 更早来源、6.1.116 黄金镜像 exact build provenance，以及各 Linux source file 的 upstream/vendor ancestry。下一项 N8-8D-2：只读追溯 N87 base-image 的 DTB/U-Boot/rootfs 来源与 6.1.116 identity 缺口；不启动构建、不重跑 workflow、不操作设备。



### N8-8D-2：N87 base-image / U-Boot / initramfs 与黄金基线身份缺口（2026-12-07）

**状态：N8-7 测试系统的启动/用户态来源链 PARTIAL-CLOSED；6.1.116 exact Image provenance 仍 UNKNOWN。**

#### D2.1 N8-7 的 base-image 继承链

N87 READY-WAIT base-image package run 47606277384（workflow head ec137cbeaf9e7e5efcaaf295f587d2c0e33e9929）不是一个完整 Armbian rootfs image 的简单重打包。其输入链如下：

| 组件 | 来源 run / revision | 最终使用方式 |
|---|---|---|
| G6-A boot-only base | run 46534055875，workflow head 10b6d3e5d1872e3429348915c3ef631b4ba20e88 | 提供单分区 PANTHER_BOOT 基础镜像 |
| G6-A initramfs | run 46819463117，workflow head 0b296b9135882f17d421ecd7ba4bcf2ec9b6970e | N87 workflow 解包旧 initramfs 后替换 /init，再重新打包 uInitrd |
| G5-A2 DTB | run 46395415951 | SHA256 5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0 |
| G5-A2 kernel config | run 46799140824 | SHA256 aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045 |
| N8-5 工具/旧 Image | run 47337780315 | 在 N87 base-image 组装时曾临时作为 kernel Image；之后由 N8-7 workflow 覆盖，不属于最终 N8-7 Image |
| G4-P1 boot support | run 46274025751 | 继承 boot.scr、boot.cmd、U-Boot proper、boot-support 相关资产 |

N8-7 最终 workflow 再从 N87 base image 展开镜像，只覆盖 Image 与 kernel.config，并加入 N8-7 patch/manifest；它不重建或替换 DTB、uInitrd、boot.scr、boot.cmd 或 U-Boot proper。

#### D2.2 该测试镜像没有传统 Armbian rootfs

N87 package workflow 在第二分区建立 3E_DATA，并使用 3e/Dockerfile 通过 Docker Buildx 构建 ARM64 离线工具环境：
- 基础容器为 debian:bookworm-slim；
- Debian apt 源固定为 snapshot.debian.org 的 20261201T000000Z snapshot；
- 安装 ethtool、tcpdump、trace-cmd、strace、iproute2、mmc-utils、dtc 等离线审计工具；
- 该环境被放入 3E_DATA，作为工具箱，不是完整的持久化系统 rootfs。

N87 uInitrd 则从 G6-A BusyBox initramfs 派生，替换 /init 为 N87 READY/WAIT 脚本。该脚本挂载 proc/sys/devtmpfs，按产品名识别 SU08G，并将 3E_DATA 以 ext4 ro,noload 只读挂载；不把 3E_DATA 作为系统根文件系统，也不挂载 eMMC。bootargs 使用 rdinit=/init。

因此 N8-7 运行环境应准确描述为：**Linux 6.18.63+ kernel + G5-A2 DTB + N87 RAM initramfs + 只读 3E_DATA 工具环境**。不应称为完整 Armbian Noble/Jammy rootfs，也不应将 Armbian network-manager/systemd 配置当作 N8-7 TX 现象的默认解释。

#### D2.3 U-Boot proper 与 SPL 边界

- G4-P1 runtime workflow 从 B1 artifact 取得 JP-TvBox U-Boot proper，并验证 SHA256=a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce。
- B1 workflow 下载来源是本仓库固定 revision 下的 research asset：docs/research-assets/bootloader/panther-x2/JP-TvBox-U-Boot/u-boot.itb；仓库对象 Git blob SHA1=2e453265e2e87e0ebd41897131fa6447dff4c0d1。
- 2026-11-17 实机启动 manifest 将候选记录为 ophub/u-boot jp-tvbox commit 8bb67df906cdc8c4e33a30e5e4d562c5cb0e32a6；但 SOURCE.md 明确指出该归档二进制的上游构建 commit/原始下载 URL 尚未独立闭环。两者应记为“候选版本记录 + 已固定二进制指纹”，不能写成完整可复现源码构建链。
- N8-7/N87 TF 镜像在 raw LBA 16384 放置 U-Boot proper（u-boot.itb），没有把 idbloader.img 写入 TF 镜像；G4-P1 boot plan 描述的启动链是既有 eMMC SPL → TF JP-TvBox U-Boot proper → TF Image/uInitrd/DTB。
- 2026-11-17 启动日志中 SPL/DDR 版本字符串与归档 JP-TvBox idbloader 的静态字符串不一致。由于 N8-7 镜像本身不含 idbloader，这个差异不能归因于 N8-7 TF Image；实际 eMMC SPL 的精确二进制身份仍未闭环。

#### D2.4 6.1.116 黄金镜像身份边界

6.1.116 用户实机运行与网络正常的事实继续成立：用户确认运行内核为 6.1.116-ophub，eth0 1Gbps/full，DHCP 成功，LAN 网关和 iMac IPv4 通信正常。其硬件归档保存了 kernel.config、完整 dmesg、runtime FDT、磁盘 DTB 和启动配置；磁盘 DTB SHA256=5d2e5ff87df7a4e4e0d199efa8db24fbf8ef5143b5ba39f7b15cc50e1352df82，runtime FDT SHA256=f6d95eb21889f57372ace6292bf82b25e1c3fca52da662b60cb1cec832aa9e32。

但当前可见归档未提供与该次运行逐字节绑定的完整 kernel Image、原始 build manifest 或 Actions checkout SHA。因此：
- unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e 仍是高置信度静态源码比较端点；
- 不能把该 commit 宣称为实际部署 6.1.116 Image 的精确构建 SHA；
- 不能将 5d2e5ff...（R6-3 早期 driver-inspection DTB）与 5f78520...（N8-7 最终 G5-A2 DTB）混为同一份 DTB；
- 6.1.65 原始镜像身份、Kernel Image hash 和配置已在原始镜像审计中固定，但其 2023 年 Actions checkout SHA 同样不可证；它仍是已启动的历史黄金基线，不等于已完整复现的构建链。

#### D2.5 N8-8 归因边界

1. N8-7 单帧结果属于上述固定的 instrumented 6.18 Image + G5-A2 DTB + N87 initramfs/tooling 环境；不外推为“标准 Armbian 6.18.63 发行镜像”的行为。
2. N8-7 kernel Image 的驱动配置为 built-in；PHY/MDIO/STMMAC 初始化不依赖模块加载顺序。
3. N8-7 用户态没有常规持久化 Armbian rootfs，因此当前优先排查内核驱动、SoC glue/DTB、PHY 生命周期和硬件边界，而不是 systemd 网络管理器、NetworkManager 或发行版网络脚本。
4. 6.1.116 与 6.18.63 的源代码路径比较有价值，但因 6.1.116 Image exact identity 缺失，所有差异都应标记为“源码端点比较”，不能假定两个实际二进制完全等于所选 source commit。
5. Armbian 仍可能参与早期 G4/G6 boot-support 或历史发行镜像的来源，但不是 N8-7 kernel Image 的直接编译器，也不是 N87 工具环境的 rootfs 发行版来源。

**N8-8D-2 阶段结论：** N8-7 的运行内核、DTB、initramfs、只读工具分区和 U-Boot proper 继承关系已足够支持后续软件归因；不存在可供归因的传统 Armbian rootfs/network-manager 层。U-Boot proper 二进制有固定 SHA，但 SPL 来源及上游构建链仍 partial；6.1.116 的运行结果可信，但实际 Image 与 build commit 仍未绑定。下一步进入 N8-8E：统一版本矩阵，将“实机结果、源码差异、最终 N8-7 patch overlay、实际命中路径、未知证据”放到同一张表，按因果距离重新排序，不再扩大通用源码阅读。



### N8-8E：五版本统一证据矩阵与候选重新排序（2026-12-07）

**状态：首轮统一矩阵 CLOSED；因果结论进入 N8-8F。** 本节只汇总已经完成的测试、源码审查和 N8-7 最终 patch overlay，不重复测试。

#### E1. 五版本运行结果与身份可信度

| 版本 | 实机结果 / 观测边界 | 源码/构建身份 | 身份等级 |
|---|---|---|---|
| 6.1.65 | 原始 Armbian 镜像已在 Panther X2 TF 实机启动；eth0 建链并取得 DHCP/IPv4，作为历史正常基线 | 原始镜像 SHA256 0326e757...；Kernel SHA256 d11b0c78...；源码候选 unifreq/linux-6.1.y@4428b96f... 与 banner/DTS吻合，但原始 Actions checkout SHA 不可证 | 镜像/运行事实高；source commit 为候选 |
| 6.1.116 | 实际 eMMC 系统运行；RTL8211F 1Gbps/full，DHCP、hEX 和 iMac IPv4 通信正常 | 源码比较端点 unifreq/linux-6.1.y@5eb841b...；磁盘 DTB SHA256 5d2e5ff...、runtime FDT f6d95e...；归档有 kernel.config/dmesg，但没有与实际运行 Image 绑定的完整 Image/build manifest | 运行事实高；source endpoint 高置信候选，exact binary identity 未闭环 |
| 6.1.174 | 最早有明确历史故障证据的版本；记录显示网络/DHCP 异常，不能把故障起点提前指定到 6.1.117 | ophub/linux-6.1.y-rockchip@c2f148de...；此前 build/run 证据支持该源码端点，但实际运行 Image 的完整 hash/build manifest 未与设备二进制绑定 | source endpoint 高置信；runtime binary identity 部分 |
| 6.12.81 | 已知故障版本；旧 Project B 的 GMAC/PHY 实验结论已归档，不重跑 | ophub/linux-6.12.y-rockchip@661b2d8...；SN64G 历史比较系统，保持保护 | source endpoint 固定；具体镜像字节身份不作为本轮重测目标 |
| 6.18.63 N8-7 | eth0 注册、RTL8211F 绑定、1Gbps/full；N87M sendto_rc=1514；G1-G3 完成，G4 TPESTS/TFCSTS 到 WAIT/XFER；iMac capture 目标帧 0 | Ophub Linux commit aee4e352... + G5-A1/G5-A2/N8-7 patch stack；config SHA aa7edf...；final DTB SHA 5f78520...；Etcher artifact/image hashes见 N8-7 closeout | kernel Image/build/patch/DTB identity 高；运行环境为 instrumented N8-7 package |

#### E2. 实际调用路径矩阵（源码差异必须看命中条件）

| 路径 | 6.1.65/6.1.116 正常线 | 6.1.174/6.12.81 故障线 | 6.18.63 N8-7 实际代码 | 结论 |
|---|---|---|---|---|
| Rockchip GMAC clock enable | bulk prepare/enable、检查错误、5ms settle | 逐项 enable 未检查返回、100–200µs settle | upstream bulk enable、检查错误、5ms；G5-A1 powerup ownership patch 叠加 | 可解释旧故障窗口；不能单独解释 6.18 |
| RK3568 RGMII GRF | selector/value/enable 的旧专用 helper | CON1 interface/enable 先于 CON0 delay value | G5-A1 checked callback：selector→CON0→CON1，readback/rollback | 6.18 最终运行代码已纳入 checked callback；没有日志证据显示 GRF 写入失败 |
| CSU | 无有效 Panther CSU disable 路径 | 调用 CSU helper，但 RK3566 provider 不匹配，实际 no-op | 不走旧 CSU disable 路径 | 不作为根因 |
| PHY identity / mode | RTL8211F-CG ID 0x001cc916，addr0，RGMII | 同一普通 CG 匹配 | 同一普通 CG 匹配 | 设备/PHY 型号本身不是已知差异 |
| PHY config_init EEE | 旧 PHY driver 不主动清 PHYCR2 bit5 | 6.1.174/6.12 PHY 分支保留旧配置模型 | 6.18 普通 CG 无条件清 PHYCR2 bit5，将 LPI 所有权交给 MAC | 真实执行路径变化；运行态条件仍 unknown |
| PHY soft reset | 旧普通 CG config_init 末尾 genphy_soft_reset() | 旧路径 | Panther 默认属性下 6.18 不执行该无条件 reset | 源码差异真实，因果证据不足 |
| EEE/LPI 管理 | STMMAC link-up phy_init_eee()/stmmac_eee_init() | 6.12 PHY state-machine差异只在 MDIO status error 分支；无该错误证据 | 若 GMAC_HW_FEATURE0 bit13=1 且平台未禁用，则 phylink-managed LPI | D级（N8-01 已确认 EEE OFF 未改善 TX）；enabled-active 仅为当前状态事实 |
| MAC/MTL TX queue | 旧 STMMAC queue setup | 无已确认的、命中 Panther 当前路径且可解释 N8-7 的差异 | N8-7 G4 已读出 queue enabled、TSF、FIFO非空/READ、TXPAUSED=0 | 暂无 MTL queue/flow-control 直接根因 |
| TX DMA / descriptor / Tail / reclaim | 旧路径 | 不作为当前 N8-7 问题重跑 | G1-G3证明 mapping、OWN handoff、Tail write/readback、OWN-clear completion、reclaim | 已验证边界，不重复调查 |
| MAC TX engine | 旧路径 | — | G4证明 GMAC TPESTS/TFCSTS进入 WAIT/XFER | 内部发送引擎有活动，不等于 SoC pad/PHY/wire 已发出有效帧 |
| 6.18 GMAC→RGMII→PHY 软件交接 | 黄金版本证明同一板级硬件曾正常 TX/RX；N8-7 无法由 iMac 捕获目标帧 | — | GMAC TX engine 已 WAIT/XFER；6.18 clock/GRF/PHY 初始化与状态管理已做首轮静态审查 | 当前未闭合的是 6.18 软件配置/执行链如何把 GMAC TX 活动交付给 PHY；不得据此推断硬件故障，也不安排物理测量 |

#### E3. 候选重新排序（按对现象的因果距离，不按代码改动大小）

| 优先级 | 候选/边界 | 当前证据 | 判断 |
|---|---|---|---|
| 1（软件交接链未闭合） | 6.18 GMAC TX engine → RK3566 RGMII interface → RTL8211F 初始化/运行状态 | N8-7 已证明 GMAC 内部 WAIT/XFER；6.1.65/6.1.116 同板黄金基线证明硬件链路具备正常工作的能力；6.18 版本执行链仍有软件差异和状态证据缺口 | 继续离线核对最终 Image 的 Panther patch overlay、powerup/runtime-PM ownership、GRF checked callback 与 PHY reset sequencing；不安排示波器、逻辑分析仪、探针或其他硬件测试 |
| 5（D级，降级） | 6.18 EEE/LPI 所有权变化 | PHYCR2 bit5 无条件 clear；phylink EEE path 依赖 HW feature bit13；当前 enabled-active 已确认，但 N8-01 已实测 EEE OFF 后 TX 仍零捕获 | 源码差异保留为历史记录，不作为当前主要根因方向；不重复 EEE ON/OFF |
| 3（C级） | 6.18 省略旧 config_init 尾部 genphy_soft_reset | 源码调用差异明确；最终 PHY 状态和 reset 副作用未知 | 保留为次级候选，不因代码差异直接判根因 |
| 4（C级/测试限定） | N8-7 instrumented Image 的 trace overhead | N8-7 patch在TX路径插入trace、G4只读寄存器采样；无sleep/delay/MMIO写 | N8-7结果只代表instrumented Image；但现有证据没有显示插桩改变了GMAC配置或阻止硬件发送 |
| 历史回归（对6.1.174/6.12.81重要，对6.18不适用） | 逐项clock enable未检查 + 100–200µs settle | 两故障线源码明确；6.18已恢复bulk/5ms | 高价值历史回归候选，不能解释6.18 N8-7 |
| 降级/排除 | MTL queue/flow-control | G4寄存器显示queue active、FIFO read、未pause | 未发现直接回归 |
| 降级/排除 | JL2xx1 workaround | 通用MDIO注册路径旧写事务已审；用途不匹配且无因果证据；不是RTL8211F专用条件分支 | 不再作为首要方向 |
| 降级/排除 | CSU disable | RK3566无对应provider，helper no-op | 不作为根因 |
| 降级/排除 | WOL PME cleanup、LED、ALDPS opt-in、resume | Panther当前普通CG/冷启动路径不命中或与TX无直接关系 | 不再扩大调查 |

#### E4. 本轮明确不做的重复工作

- 不重跑 N8-2 MAC loopback、N8-3 PHY PCS loopback、N8-5 P2/P3、N8-6、N8-7。
- 不重复 TX descriptor、Tail pointer、completion/reclaim、G4 queue/MTL状态解码。
- 不重复 PHYCR2 位域、JL2xx1 MDIO事务、RGMII delay/pinctrl/IO-domain审计。
- 不重复构建 N8-7 kernel/Image/Etcher package，不触发重复 Actions。
- 不对 SN64G 或 eMMC 做写入，不启动/切换黄金基线，不做 PHY/MAC loopback、寄存器写入或物理测量。

**N8-8E 阶段结论：** 目前没有一项静态软件差异能够单独解释 6.18.63 中“Linux/DMA/descriptor/GMAC内部发送已推进，但外部接收端无帧”的现象。旧 6.1.174/6.12.81 clock bring-up 退化是历史故障候选，6.18 已恢复 bulk/5ms 路径；EEE/LPI 因 N8-01 EEE OFF 未改善 TX 降为 D 级。后续聚焦 6.18 最终 Panther patch overlay 与黄金基线之间的 powerup、runtime-PM、GRF/clock 和 PHY 初始化执行差异；不转向物理测量，不把软件交接链未闭合解释成硬件故障。




### N8-8F：最终结论与最小后续建议（2026-12-07）

**状态：软件静态审查完成；根因未闭环。**

#### F1. 最终结论

**N8-8 在当前授权范围内没有找到能够单独解释 N8-7 现象、且已证实命中实际运行路径的软件根因。**

可以确认的事实：
1. N8-7 的 sender 成功把 1514-byte frame 交给内核；STMMAC DMA mapping、descriptor OWN handoff、Tail write/readback、completion/reclaim 均已通过既有 trace 证实。
2. G4 只读样本证明 GMAC TX protocol engine 进入 WAIT/XFER，MTL queue/FIFO 处于工作状态。
3. iMac capture 未看到目标帧。因此 Linux 接受帧与 GMAC 内部 TX engine 活动已证实，端到端交付未完成。6.1.65/6.1.116 黄金基线已证明同一 Panther 板级硬件具备正常 Ethernet TX/RX 能力；当前应定位 6.18 软件版本/补丁/初始化状态差异，不把缺少物理波形证据解释成硬件故障。
4. 6.18.63 最终 N8-7 Image 的 source/config/patch/DTB 身份已基本闭环；其实际运行环境是 N87 RAM initramfs + 只读工具分区，不是完整 Armbian rootfs。
5. 6.1.174/6.12.81 的逐项 clock enable 错误处理和 100–200µs settle 是历史故障窗口中的高价值回归候选；6.18.63 已恢复 bulk enable、错误检查和 5ms settle，故该差异不能单独解释 N8-7。
6. 6.18 普通 RTL8211F-CG 初始化无条件清 PHYCR2 bit5，并在硬件 EEE capability 成立时使用 phylink-managed LPI。结项后只读 `ethtool --show-eee eth0` 确认当前 EEE `enabled - active`，双方通告 100M/1G EEE，TX LPI timer 为 1,000,000µs。但 N8-01 已确认 EEE OFF 后 TX 仍零捕获；因此 EEE enabled-active 仅作为运行状态事实，EEE/LPI 根因优先级为 D 级。GMAC HW_FEATURE0 bit13 原始值、发帧瞬间 LPI 状态仍未知，但不据此重启该方向。
7. 6.18 省略旧版 config_init 尾部 genphy_soft_reset 是真实源码差异；Realtek 数据手册建议设置 PHYCR2 bits 后执行 PHY reset，因此该差异是 C 级厂商 sequencing mismatch。但无证据证明 bit5 clear 未 reset 会阻断 TX，也没有最终 PHYCR2/CLKOUT 波形或因果证据。
8. G5-A1 checked RGMII callback、powerup/runtime-PM ownership patch 属于 N8-7 最终 Image 的真实代码；已有正常 probe、PHY attach 和 1Gbps/full link 证据，没有记录其错误回滚路径被触发。

#### F2. 当前不建议做的事

- 不建议仅凭 EEE/LPI 源码差异就制作“关闭 EEE”补丁或改变 PHYCR2 bit5。
- 不建议恢复旧版无条件 PHY soft reset；没有证据证明它是必要条件。
- 不建议改 RGMII TX/RX delay、GRF bit7、clock parent/rate 或 PHY CLKOUT。
- 不建议回退 6.18 bulk clock enable/5ms 路径，也不建议为旧 6.1.174/6.12.81 的 clock 退化再次构建。
- 不建议重复发送 N87M、重复 G4 采样、重跑 N8-2/3/5/6/7 或再次构建 N8-7 Etcher 镜像。

这些操作会同时改变多个变量，当前证据不足以支持任何一项。

#### F3. 后续软件审查顺序（不安排硬件测试）

1. **优先审查最终 N8-7 Image 的项目补丁 0003（powerup/powerdown ownership）**：逐条核对 `phy_supply_enabled`、`pm_ref_held`、`integrated_phy_enabled` 状态标志与 `rk_gmac_powerup()`、`rk_gmac_powerdown()`、runtime-PM enable/disable、probe/remove/suspend/resume 的实际调用顺序，尤其检查 init callback 发生在 STMMAC core runtime-PM enable 之前的场景。先做源码调用图与既有启动日志交叉验证，不预设补丁有 bug。
2. **随后审查项目补丁 0002（RK3568 checked RGMII GRF callback）**：确认最终 N8-7 Image 选择该 callback 的条件、selector→CON0→CON1 写入/读回/rollback 分支，以及已有日志能否证明成功路径或错误路径被命中；不访问设备寄存器。
3. **再审查补丁 0004 与 G5-A2 PHY runtime-PM guard**：核对 STMMAC/PHY runtime-PM 引用计数在成功 probe、失败 probe、remove 与 PHY attach/detach 路径的配对关系。
4. **最后回到 C 级 PHY reset sequencing**：将 6.1.116 与 6.18 的 RTL8211F config_init 调用顺序、PHYCR2 写入、reset、后续 phylib link-up 逐步对齐；只在存在能解释 TX 的软件机制时提升优先级。

全部工作只使用已归档源码、patch、构建 workflow、启动日志和测试记录。禁止示波器/逻辑分析仪/探针/电压/波形等硬件测试；不写寄存器、不切换 EEE、不重启、不刷卡、不重跑既有测试、不触发构建。若源码证据不足，明确标记 UNKNOWN，不以硬件测量作为补救要求。

#### F4. 停止条件与交接

- N8-8 当前软件静态审查已完成；后续若继续，只能按 F3 做软件源码/patch/日志审查，不安排硬件测试；不把“未找到软件根因”写成“已证明硬件故障”。
- 保留 EEE enabled-active 作为当前运行状态事实，但 EEE/LPI 因 N8-01 OFF 未改善 TX 降为 D 级；另保留 C 级 PHY soft-reset 差异，以及 GMAC→RGMII→PHY→wire 未闭合边界。
- 6.1.116 实际运行正常的证据继续有效；其 exact Image/build commit 身份缺口保留，不再为历史复现扩大溯源。
- 本项目后续排查不安排物理测量或硬件测试；未经单独授权不执行任何设备状态变更、寄存器访问、启动黄金基线、切换启动介质、写卡或构建。
- 只读 EEE 状态快照已完成并归档于本报告末尾 addendum；后续对话不得重跑已完成测试或重复查询，不重复构建，不同时启动多个 workflow。

**N8-8 最终状态：CLOSED（software-only review complete; root cause unresolved）。**


## 4. Armbian / Ophub / Panther 驱动来源归因（本轮结论）

- **N8-7 kernel Image：** 直接从固定 Ophub Linux source commit 编译；不是通过 Armbian Build framework 完整构建。STMMAC、DWMAC4、Rockchip glue、Realtek PHY 代码来自该固定 kernel source tree，叠加 G5-A1/G5-A2/N8-7 Panther Project patch stack。
- **Armbian framework：** 是历史 6.1.65 / 6.1.116 发行系统与部分早期 boot-support 的来源线索；不是 N8-7 kernel Image 的直接编译步骤。6.1.65 的历史 Armbian build checkout SHA 未证；6.1.116 的实际 Image build identity 未闭环。
- **Rockchip vendor/BSP：** 6.1.174/6.12.81 的 RK35xx Rockchip source endpoints 属独立源码线；不能把它们的 dwmac-rk.c 行为等同于通用 6.1.116 或 6.18.63。
- **Realtek PHY：** 6.18 普通 RTL8211F-CG 路径位于固定 source commit 的 drivers/net/phy/realtek/realtek_main.c；G5-A2 只加 probe 后只读 PHYCR2 readback，不改 PHYCR2 数据寄存器。
- **Panther Project patch：** 最终 N8-7 Image 的实际 patch 顺序与 SHA 已在 D1.2 固定。尤其 checked RGMII callback、powerup/runtime-PM ownership patch 均为实际运行代码，不能只看未打补丁的 upstream helper。
- **未知项：** 6.1.116 精确 Image/build commit、JP-TvBox U-Boot proper 上游可复现构建链、实际 eMMC SPL 二进制身份仍未知。未知项不通过名称或时间相似性补猜。

## 5. 统一矩阵与证据等级

N8-8E 已完成五版本运行结果矩阵（E1）、实际调用路径矩阵（E2）及候选重新排序（E3）。后续引用时以 E1–E3 为唯一汇总口径，避免在不同章节维护多份不一致表格。

根因等级仍按以下规则解释：
- **A：** 差异明确存在于实际运行构建，触发条件已证实，且能解释 N8-7 的正向/反向证据；
- **B：** 差异明确、机制合理，但实际 feature/call condition 或运行态状态缺证；
- **C：** 源码差异存在，但当前命中证据弱，或无法解释 N8-7 的观测边界；
- **D：** 无实质差异、未命中当前路径，或已由现有证据降级。

当前没有 A 级软件根因；EEE/LPI 为 D 级（N8-01 EEE OFF 未改善 TX）；旧 PHY soft-reset 差异为 C 级；6.1.174/6.12.81 clock bring-up 是历史故障候选，不适用于解释已恢复 clock 路径的 6.18.63。

## 6. 执行顺序与当前进度（单步推进，不并行开多个重复流程）

1. **N8-8-0：历史证据回溯与构建身份冻结 — PARTIAL-CLOSED。** 五版本角色、运行结果、source endpoint 与 binary identity 的差异已记录；6.1.65/6.1.116 exact historical checkout/build SHA 缺口保留。
2. **N8-8B-1：DWMAC4 TX queue → MTL FIFO → GMAC protocol engine — PARTIAL-CLOSED。** N8-7 G4 样本重解码；queue active、FIFO READ、TXPAUSED=0，无直接 MTL queue/flow-control 回归证据。
3. **N8-8C-1：RK3566 glue / clock / GRF / powerup — PARTIAL-CLOSED。** 旧 6.1.174/6.12.81 clock enable/settle 退化已确认；6.18 修复路径已确认。N8-7 最终 G5-A1 checked RGMII callback 与 powerup/runtime-PM ownership patch 已在 N8-8D-1 回溯并补入 C1 解释。
4. **N8-8A-1/8A-2：RTL8211F/phylib/phylink/EEE/LPI — PARTIAL-CLOSED。** 6.18 PHYCR2 bit5 清除与 phylink-managed LPI 条件已确认；DWMAC4 EEE capability 位为 GMAC_HW_FEATURE0 bit13。当前 EEE enabled-active 已确认，但 N8-01 EEE OFF 仍 TX 零捕获，故该方向降为 D 级；发送瞬间 LPI 状态和最终 PHYCR2 bit5 仍 unknown。
5. **N8-8D-1/8D-2：构建来源与 base-image provenance — PARTIAL-CLOSED。** N8-7 final Image source commit、config SHA、patch stack、built-in driver config、DTB hash、initramfs/tool partition 与 U-Boot proper 继承链已追溯；6.1.116 Image exact identity、eMMC SPL 与 JP-TvBox 上游构建链仍未闭环。
6. **N8-8E：统一五版本差异矩阵与候选排序 — CLOSED。** 已将实机结果、源码差异、最终 N8-7 patch overlay、命中条件与未知证据合并；当前没有可单独解释 N8-7 现象的已证实软件根因。
7. **N8-8F：最终结论与最小后续建议 — CLOSED。** 当前无 A 级软件根因；EEE/LPI 已因 N8-01 EEE OFF 未改善 TX 降为 D 级，保留 C 级 PHY soft-reset 差异和未闭合的 GMAC→RGMII→PHY→wire 边界。`ethtool --show-eee` 只读快照仅记录当前状态；不重复 EEE 测试。

## 7. 本阶段明确不重复的工作

- 不重跑 N7/N8-2/N8-3/N8-5/N8-6/N8-7。
- 不重复 N8-7 G1–G4 trace、N87M one-shot、iMac capture。
- 不重复 N8-6 DT/pinctrl/CRU/PMUCRU/IO-domain 运行时审计。
- 不重新做 PHY PCS loopback，不写 MDIO/PHY/GRF/CRU/PMIC 寄存器。
- 不重新构建或打包 N8-7 Etcher 镜像。
- 不同时启动多个重复 workflow；每个必要 CI 任务先检查是否已有可复用成功工件。

## 8. 结项交付

**N8-8 已完成 software-only review，root cause unresolved。** 结项后一次只读 EEE 状态快照已完成并记录于本报告 addendum；后续若要采集发帧瞬间 LPI/wakeup 相关证据，须另行设计并取得授权。

N8-8 最终交付：
1. 三个内核版本的精确构建身份清单；
2. RTL8211F/phylib/phylink 函数级差分报告；
3. STMMAC/DWMAC4 MAC TX→MTL→GMII 差分报告；
4. RK3566 glue/DTS/clock/pinctrl 差分报告；
5. Armbian patch stack 与驱动来源归因表；
6. 统一根因候选矩阵，清楚标注已验证/源码确认/推断/未知；
7. 软件修复或版本选择建议；如没有足够证据，明确结论与停止条件。

**最终状态：N8-8 CLOSED（software-only review complete; root cause unresolved）。** 当前没有 A 级软件根因；EEE/LPI 为 D 级（N8-01 已实测 EEE OFF，TX 仍零捕获；不作为主要根因候选），PHY soft-reset 为 C 级；GMAC→RGMII→PHY→wire 外部边界仍未闭合。EEE 只读状态快照已完成；进一步设备观测需另行授权，不执行配置变更、寄存器访问、物理测量、写卡或构建。

---

## N8-8 结项后只读运行态补充：EEE negotiated/active（2026-12-07）

**证据来源：** 用户在 N8-7 正在运行、eth0 已 UP 的环境中执行一次 `ethtool --show-eee eth0`，并提供完整终端输出。未执行 set-eee、interface down/up、发送测试帧或寄存器访问。

原始输出要点：

| 字段 | 实机结果 | 可支持的结论 |
|---|---|---|
| EEE status | `enabled - active` | EEE 已启用，当前链路报告为 active |
| Tx LPI | `1000000 (us)` | TX LPI timer 配置值为 1,000,000 µs（1 秒）；不是对实际 LPI 驻留时间或某次发送唤醒延迟的测量 |
| Supported EEE link modes | 100baseT/Full、1000baseT/Full | 本端报告支持两种 EEE 链路模式 |
| Advertised EEE link modes | 100baseT/Full、1000baseT/Full | 本端通告两种 EEE 链路模式 |
| Link partner advertised EEE link modes | 100baseT/Full、1000baseT/Full | 对端通告相同两种 EEE 链路模式 |

### 证据等级更新

1. **已实机验证：** EEE 在本次 N8-7 运行态中为 `enabled - active`；本端和 link partner 均通告 100M/1G EEE 模式。EEE 不再只是“源码支持但是否启用未知”的候选。
2. **仍未知：** 这份 ethtool 输出没有显示 GMAC `HW_FEATURE0` bit13 原始 readback，也没有给出某一具体发帧时刻 MAC/PHY 是否处于 TX LPI、LPI exit/wakeup 是否正常。
3. **因果结论不升级：** 单独看 enabled-active 快照不能证明 EEE 导致 TX 故障；更重要的是，N8-01 已在 EEE disabled 时观察到相同的零捕获结果。因此 EEE/LPI 降为 D 级，不再作为主要根因候选。
4. **不建议立即关闭 EEE：** 当前没有获批任何配置变更；不执行 `ethtool --set-eee`，不改 PHYCR2 bit5，不 down/up eth0，也不制作关闭 EEE 的补丁。

### 对后续排查的影响

- N8-8 原静态审查状态保持 **CLOSED（software-only review complete; root cause unresolved）**；本节作为结项后的只读证据补充，不重开已完成的 N8-8 子项。
- 本节的 EEE 优先级上调结论已被后续回溯到的 N8-01 ON/OFF 对照覆盖并撤销：EEE OFF 未改善 TX，当前 EEE/LPI 分级以本报告末尾“N8-01 EEE ON/OFF 对照”补录为准（D 级）。
- 若要进一步确认因果，需要新的、独立授权的观测设计；不得以本次 `--show-eee` 输出为依据直接改变链路状态或寄存器。
---

## N8-8 结项后历史反证补录：N8-01 EEE ON/OFF 对照（2026-12-02）

**证据来源：** 2026-12-02 N8-01 实机测试记录（历史对话中已确认完成；测试结果提交标识 `412e60a223df99ef3746a009d51eef2eada96d2a`）。测试环境为 Panther X2、Linux 6.18.63+、`st_gmac`、`eth0`、1Gbps Full。此项早于本次 N8-8 结项后 `--show-eee` 快照，必须与其合并判断。

| 项目 | EEE ON | EEE OFF |
|---|---:|---:|
| EEE 状态 | `enabled - active` | `disabled`（由 `ethtool --set-eee eth0 eee off` 后查询确认） |
| Link | 1Gbps Full | 短暂链路重协商后恢复 1Gbps Full，carrier=1 |
| 测试帧 | 64-byte、EtherType `0x88b5` | 同一 64-byte、EtherType `0x88b5` |
| sender `sendto_rc` | 64 | 64 |
| `boundary_A` | PASS | PASS |
| iMac 目标帧捕获 | 0 | 0 |
| iMac capture filtered | 1379 | 2167 |
| iMac capture drops | 0 | 0 |

PCAP：`N8EEEON01.pcap`、`N8EEEOFF01.pcap`（历史记录位置：`/Users/osd/Desktop/N8-01-CAPTURES/`）。测试结束后 EEE 已恢复 `enabled - active`，链路为 1Gbps Full、carrier=1。该测试没有留下“EEE OFF 后 TX 恢复”的现象；ON/OFF 两组的 sender 边界结果相同，iMac 均为零捕获。

### 对 N8-8 候选排序的修正

1. **EEE OFF 反证优先于当前 EEE active 状态快照。** `ethtool --show-eee` 只说明当前链路 EEE enabled-active；N8-01 则在同一 6.18.63+ 平台上实际关闭 EEE、确认 disabled，并重复同一发送/抓包观察，结果仍然完全不通。
2. **EEE/LPI 不再作为 TX 不通的主要根因候选。** 由于关闭 EEE 未改善 TX 可见性，EEE 不是解释该故障的必要条件，也没有证据支持它是主要原因。N8-8 根因排序中将 EEE/LPI 从 B 级候选降为 **D 级（已做 ON/OFF 对照，OFF 未改善）**；可以保留“EEE active 是当前运行状态”这一事实，但不能再据此推动关闭 EEE、改 PHYCR2 或新增 EEE 专项测试。
3. **不把 N8-01 当作对所有可能时序交互的数学证明。** 它足以排除“只要关闭 EEE 就能恢复 TX”及“EEE active 是当前 TX 不通的单一解释”；若未来有独立证据指向某个特定 LPI exit/wakeup 时序缺陷，必须先说明为何该机制能解释 EEE OFF 组仍然零捕获，再提出新的验证。当前没有这样的证据。
4. **禁止重复 N8-01。** 不再次切换 EEE ON/OFF，不重发相同测试帧，不重复 iMac 抓包。N8-01 已完成，测试后配置已恢复；本轮不触碰设备。

本补录修正 N8-8 原先把 EEE/LPI 维持为 B 级运行态候选的结论；此前的 `enabled - active` 快照仍保留为当前状态记录，但不再作为 TX 故障归因证据。
---

## N8-8 结项后静态资料补充：RTL8211F PHYCR2 reset sequencing（2026-12-07）

**证据来源：** Realtek《RTL8211F(I)-CG/RTL8211FD(I)-CG Datasheet》Rev.1.4，Track ID JATR-8275-15，2014-11-17；复用本仓库 `PANTHER-X2-RTL8211F-PHYCR2-EXECUTION-ORDER-AND-RESET-BOUNDARY-20261119.md`、`PANTHER-X2-B2-1-R6-ROCKCHIP-DWMAC-GLUE-AUDIT-20261126.md`、`PANTHER-X2-G0-4-GMAC1-CLOCK-RESET-PHY-125MHZ-AUDIT-20261126.md` 与 N8-8A-1/D1-1 结论。外部数据手册 PDF：`https://atta.szlcsc.com/upload/public/pdf/source/20190902/C187932_1913F3711F05FE1324DF2946D70D648D.pdf`。

### 1. 厂商资料能确认的 reset 语义

- BMCR bit15 是 software reset。数据手册说明软件复位后 BMCR/BMSR 返回默认值，并可能改变 PHY 内部状态及物理链路状态；它**没有**在该处声明所有 vendor page 寄存器都会恢复默认值。
- 数据手册 PHYCR2（Page `0xa43`, Reg `0x19`）表格后明确注明：设置 PHYCR2 bits 后应执行 PHY reset（Page 0 / Reg 0 bit15）。PHYCR2 中 bit0=CLKOUT enable、bit11=CLKOUT 125/25MHz 选择、bit5=PHY-mode EEE enable、bits[13:12]=CLKOUT SSC capability。
- 数据手册另将 PHYRSTB hardware reset 与 software reset 区分：硬件 reset 后所有寄存器回默认值；不可把这条硬件 reset 规则套用到 BMCR software reset。

### 2. 对照 Panther 两版实际 config_init 路径

| 项目 | 6.1.116 普通 RTL8211F-CG | 6.18.63 普通 RTL8211F-CG（N8-7 Image） |
|---|---|---|
| RGMII delay | 配置 PHY 内部 TX/RX delay 后继续执行 PHYCR2 bit0 mask update | 配置 PHY 内部 TX/RX delay；默认 `realtek,clkout-disable` 不存在，optional CLKOUT helper no-op |
| PHYCR2 写入 | 按 probe 缓存值恢复 bit0（CLKOUT_EN） | `rtl8211f_config_phy_eee()` 无条件清 bit5；默认路径不写 bit0/bit11 |
| config_init 末尾 reset | 执行 `genphy_soft_reset()` | 不再无条件执行旧版 `genphy_soft_reset()` |
| 厂商 reset sequencing 对照 | PHYCR2 写入后有 software reset，与数据手册建议顺序相符 | PHYCR2 bit5 被写入后没有紧随的 PHY software reset，与数据手册建议的顺序不同 |

### 3. 证据边界与候选等级

1. **源码确认：** 6.18 对普通 Panther RTL8211F-CG 会写 PHYCR2 bit5，但默认不写 CLKOUT bit0/bit11，也不在 `config_init()` 末尾执行旧版 software reset；6.1.116 则在 bit0 mask update 后执行 `genphy_soft_reset()`。
2. **厂商资料确认：** Realtek 数据手册建议在设置 PHYCR2 bits 后执行 PHY reset。故 6.18 的 PHYCR2 bit5 写入后缺少 reset 是一个真实的厂商时序不一致，令原有 C 级 soft-reset 差异获得了更具体的资料依据。
3. **仍不能推出：** 资料没有明确说明本次 bit5 clear 若不随后 reset 就一定不生效、一定影响 CLKOUT，或会阻断正常 TX。也没有证据表明 6.18 未写 bit0/bit11 会关闭 CLKOUT；这两位的数据手册默认值均为 1。不得把该差异升级为根因或直接移植旧版 reset。
4. **readback 时间点限制：** N8-7 Image 中 G5-A2 PHYCR2 readback patch 位于 `rtl8211f_probe()` 的 PME cleanup 之后；它发生在后续 `phy_init_hw()` / `rtl8211f_config_init()` 之前。因此既有 `PHYCR2=0x0023` 只能代表 probe 时点，不能代表 6.18 config_init 清 bit5 后的最终值。
5. **RGMII clock 名词必须区分：** 数据手册 §7.11.1 说明 1000Base-T 的 RGMII TXC 始终由 MAC 产生，RXC 由 PHY 产生；RTL8211F pin35 的 CLKOUT 是单独的 125/25MHz reference clock 输出，不等同于 RGMII TXC。R6-5/G0.4 已确认 `gmac1_clkin` 是 DTS fixed-clock 逻辑模型，RK809 CLKOUT1/2 没有连接声明；RTL8211F pin35 到 SoC GMAC external clock input 的 PCB 实际连线仍未证实。
6. **后续观测边界：** 若未来单独批准物理验证，至少应把 MAC 侧 RGMII TXC/TXD[3:0]/TX_CTL 与 PHY pin35 CLKOUT 作为两个不同观测对象；先验证 MAC TXC/TXD 是否到达 PHY RGMII 输入，再独立核实 external reference clock。不能仅凭 pin35 有 125MHz 就认定 RGMII TX 数据正确，也不能把 CCF fixed-clock 的 125MHz 声明当作实测。

**分级维持 C 级（厂商 sequencing mismatch，因果未证实）。** 当前不写 PHYCR2、不增加 soft reset、不切换 EEE、不重跑 N8-01/N8-7。N8-8 总体仍为 CLOSED；此项是结项后的静态资料补充，不重开已完成的测试阶段。
---

## 2026-12-07 后续方向纠正：继续软件差异审查，不安排硬件测试

用户再次明确：6.1.65 与 6.1.116 黄金基线已在同一 Panther X2 板级硬件上证明 Ethernet 正常；用户没有示波器或逻辑分析仪，也不接受把后续排查转向硬件测量。此前报告中关于“物理波形测量”的建议不再作为执行计划，现正式撤销。

**项目判断原则：** 黄金基线证明该板级硬件具备正常工作的能力。6.18.63 的 TX 异常优先按 kernel source、Panther patch overlay、DTS/DTB、clock/reset/GRF 初始化顺序、runtime-PM/power ownership 和 PHY 生命周期等软件因素追查。N8-7 GMAC 内部 WAIT/XFER 与 iMac 零捕获之间的边界仍未由软件证据完全闭合，但这不是要求用户证明硬件故障的理由。

**下一轮软件审查优先级：**
1. 先审查最终 N8-7 Image 的 G5-A1 patch 0003 `pair-powerup-powerdown-state`：`phy_supply_enabled`、`pm_ref_held`、`integrated_phy_enabled` 三个状态标志，与 Rockchip init callback、STMMAC runtime-PM enable、suspend/resume/remove 的调用顺序和引用计数配对关系。
2. 再审查 G5-A1 patch 0002 `check-rk3568-rgmii-grf`：最终 Image 的 callback 选择条件、selector/CON0/CON1 写入顺序、readback 与 rollback 错误路径；只使用 patch/source/build log，不读写设备寄存器。
3. 审查 G5-A1 patch 0004 与 G5-A2 PHY runtime-PM guard 的跨层引用配对，避免将 PHY core runtime-PM disabled 的历史 underflow 与 GMAC glue PM reference 混为一谈。
4. 再将 6.1.116 与 6.18 RTL8211F `config_init()` 的 PHYCR2 写入/soft-reset/link-up 顺序做逐步调用图对照。C 级 reset sequencing mismatch 保留为待证差异，不直接补 reset。

**明确禁止：** 不安排示波器、逻辑分析仪、探针、电压或波形测试；不重跑 N8-01/N8-2/N8-3/N8-5/N8-6/N8-7；不写寄存器、不切换 EEE、不重启、不刷写 SN64G/eMMC、不重复构建、不并行触发 Actions。
### N8-8 软件-only 续查首轮：G5-A1 patch 0003 的 runtime-PM API 语义（2026-12-07）

**本轮只完成 API 语义核对，不代表 patch 0003 的完整生命周期审计已经结束。** 已读取 G5-A2 definition commit `39d4344a9c94b0150cc8c55179cd37989d8cef77` 中的原始 patch `patches/6.18.63/0003-net-stmmac-rockchip-pair-powerup-powerdown-state.patch`，并对照固定 Linux 6.18.63 source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f` 的 `include/linux/pm_runtime.h` 与 `drivers/base/power/runtime.c`。

1. patch 0003 在 `rk_gmac_powerup()` 中调用 `pm_runtime_get_sync(dev)`；若返回负值且不是 `-EACCES`，执行 `pm_runtime_put_noidle()` 回滚并退出；若为 `-EACCES`，保留引用并设置 `pm_ref_held=true`。
2. Linux 6.18 `pm_runtime_get_sync()` 的 API 注释明确：usage counter 在所有返回情况下都会递增，即使返回错误；其底层 `__pm_runtime_resume()` 先执行 `atomic_inc(&dev->power.usage_count)`，再调用 `rpm_resume()`。`rpm_check_suspend_allowed()` 在 `disable_depth > 0` 时返回 `-EACCES`。
3. 因此，当 Rockchip `plat_dat->init` 在 STMMAC core 启用 runtime PM 之前执行时，`pm_runtime_get_sync()` 返回 `-EACCES` 但 usage reference 已经增加；patch 对 `-EACCES` 特殊放行并保留 `pm_ref_held`，在 API 语义上符合“runtime PM disabled 阶段取得 no-resume usage reference”的设计意图。**不能仅凭 `-EACCES` 就认定此处是 probe 错误或引用泄漏。**
4. `pm_ref_held`、`phy_supply_enabled`、`integrated_phy_enabled` 三个状态标志用于避免重复获取/释放资源；但仅核实 get_sync 的 API 语义，还不足以证明 init→probe→runtime PM→suspend/resume→exit 全路径引用严格配对。
5. N8-7 归档启动日志显示 GMAC probe、RGMII 初始化、DWMAC4 capability decode、PHYCR2 probe readback 均继续完成；日志没有出现本次检索范围内的 runtime-PM usage-count underflow 文本。该日志证据支持正常 probe 路径，但不能替代完整的 PM reference lifecycle 静态证明。

**当前结论：** patch 0003 的 `-EACCES` 处理与 Linux 6.18 runtime-PM API 语义一致；暂未发现这个单点逻辑本身存在错误。完整状态机与 callback 配对仍是下一项静态审查任务，不对设备做测试。

## 2.4 N8-8 历史黄金线与 RK35xx BSP 分界补充审查（2026-12-07）

**状态：只读源码/仓库证据补充完成；根因仍未确认。** 本节补充用户在本轮明确的升级历史，并把既有源码、DTS、MDIO/PHY、时钟与启动链证据放在同一时间线上。它不撤销 N8-8 的 CLOSED 状态，也不代表新增实机测试。

### 2.4.1 必须保留的实机版本时间线

- 6.1.65 是目前已找到的早期原始镜像；Dropbox 中未找到 6.1.116 原始镜像。
- 6.1.116 不是全新安装：它是在 6.1.65 正常系统上经过数次升级得到，网络仍正常。
- 从该 6.1.116 状态升级到 6.1.174、6.1.19x 后网络故障；全新安装 6.12.x、6.18.x 也出现网络故障。
- 因此，“升级得到的 6.1.116 正常”不能被替换成“全新安装的 6.1.116 正常”。两种安装路径的 U-Boot/SPL、启动环境、持久化配置及设备初始状态是否一致，尚未证明。
- 这条时间线支持检验“继承状态 A 在 65→116 升级路径中保留、在后续版本/新装路径中丢失或改变”的假设，但 A 的具体内容尚未知；这只是待验证假设，不是事实结论。

### 2.4.2 产品线分界：6.1.116 → 6.1.174 不只是小版本升级

| 版本 | 当前识别的源码产品线 | 证据等级/限制 |
|---|---|---|
| 6.1.65 | Ophub general kernel（源码候选 unifreq/linux-6.1.y） | 原始镜像与实机正常已确认；精确 Image build commit 未闭环 |
| 6.1.116 | Ophub general kernel（比较端点 unifreq/linux-6.1.y） | 实机正常且来自 6.1.65 升级路径已确认；不是原始镜像，精确 build commit 未闭环 |
| 6.1.174-rk35xx | Rockchip RK35xx BSP（ophub/linux-6.1.y-rockchip） | Actions run #296 / job #129816642520 已确认 source hash c2f148dece4b67ebd30aefad1bdd1990f41e5633、kernel_config=kernel-config/release/rk35xx |
| 6.12.81-rk35xx | Rockchip RK35xx BSP（ophub/linux-6.12.y-rockchip） | 已有源码/构建与实机证据；不代表与 6.1.174 完全相同的执行路径 |
| 6.18.63 | Ophub linux-6.18.y 新内核线 | N8-7 交付构建身份已有较强绑定；不能直接套用 6.1.174 BSP 差异解释 |

**关键判断：** 6.1.116→6.1.174 同时跨越 general kernel→RK35xx BSP 产品线；它不是仅由 58 个 patch-level 版本差异构成的干净升级比较。该分界是高价值调查线索，但尚不能证明 BSP 导入本身就是故障原因。

### 2.4.3 Panther X2 DTS/DTB 对照

- 6.1.65 与 6.1.116 的 Panther 板级 DTS blob 完全相同：`1e3153c392d8de617f72b3133eaeddf45569bde8`。
- 6.1.116 与 6.1.174 的 Panther board DTS 中 GMAC1 覆盖项一致：RGMII、`clock_in_out="input"`、PHY supply、TX/RX delay、reset GPIO、PHY address 和 pinctrl 未见差异。
- 两者板级 DTS 的语义差异集中在 USB host/PHY 节点，不是 GMAC1。
- SoC `rk356x.dtsi` 在 6.1.174 增加 `pclk_xpcs` 与 `clk_xpcs_eee`；Panther 使用 RGMII，不走 SGMII/QSGMII XPCS 分支，不能直接用这两个 clock 解释故障。
- G0-P4 已记录 6.1.116 DTB 与某一 6.18.63 审查工件 DTB SHA256 相同（`5d2e5ff87df7a4e4e0d199efa8db24fbf8ef5143b5ba39f7b15cc50e1352df82`），而两版本网络表现不同。该证据只针对该组实际工件，不能扩大成所有 6.18 DTB 均相同。

**结论：** 目前没有证据支持 Panther board GMAC DTS 属性差异是 6.1.174 回归的直接根因；DTB 也不足以单独解释 6.1.116 与 6.18.63 的表现差异。U-Boot/SPL、FDT 传递、启动环境和 PHY 初始状态仍未排除。

### 2.4.4 RTL8211F 驱动与 MDIO workaround 顺序

对照源码端点：
- `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`
- `ophub/linux-6.1.y-rockchip@c2f148dece4b67ebd30aefad1bdd1990f41e5633`

`drivers/net/phy/realtek.c` 中 `rtl821x_probe()`、`rtl821x_resume()`、`rtl8211f_config_intr()` 等主要逻辑基本一致；`rtl8211f_config_init()` 存在 LED 配置代码位置调整，但 Panther 未设置 `realtek,led-data`，当前没有证据表明这会改变 Panther 实际执行路径。因此尚无证据把故障归因于 RTL8211F 驱动算法在 BSP 中被重写。

6.1.116 的 MDIO 初始化顺序需按真实调用顺序理解：
1. MDIO bus 注册并扫描 PHY；
2. Realtek PHY probe 读取并缓存 PHYCR1/PHYCR2 的部分状态；
3. STMMAC 在 bus register 返回后执行四次 MDIO workaround 写入（含 PHYCR2 写入及 BMCR software reset）；
4. 后续 PHY attach / phylink config_init；
5. Realtek config_init 按 probe 时缓存值恢复部分 PHYCR1 ALDPS、PHYCR2 CLKOUT 状态，配置 RGMII delay，并执行其 reset 路径；
6. PHY autoneg/link-up。

6.1.174 缺少该组 STMMAC 四次写入，但 Realtek 驱动主要逻辑仍相近。由于 probe 缓存与后续恢复存在交互，不能把“6.1.174 缺少四次写入”直接等同于“最终 PHY 寄存器必然不同”。目前没有对应 PHYCR1/PHYCR2 最终运行时 readback，最终寄存器状态必须标记 **UNKNOWN**。

特别是 workaround 中 `0x1801` 的位语义、两次 soft reset 对相关状态的影响，以及 Realtek probe cache 是否覆盖其中部分修改，仍需以精确寄存器定义/驱动代码和已有事务证据闭环。6.1.116 正常而 6.1.174 故障，是解释该 workaround 实际作用时必须正面处理的反证。

### 2.4.5 RK35xx BSP GMAC clock 与 DMA reset 差异

既有 P3/D3 源码审计确认：
- 6.1.116 general 路径采用 bulk clock enable、错误检查及约 5ms settle；
- 6.1.174/6.12.81 RK35xx BSP 路径采用逐项 clock enable，部分错误处理较弱，settle 时间约 100–200µs；
- 6.1.116 取 `stmmac_clk` 作为 MDC divider 输入，6.1.174 使用 `pclk_mac`；
- 6.1.116 DMA reset 前有约 1500ms 等待并以 10ms 间隔轮询；6.1.174 缺少该等待，轮询间隔约 0.5ms。

这些是**源码行为差异**，不是实机时钟失败或 reset timeout 的证据。6.18 路径恢复了 bulk enable、错误检查和约 5ms settle，因此 6.1.174/6.12.81 的短 settle 不能作为 6.18 故障的共同根因。6.1.174 的 `mac_requires_rxc` / `phylink_prepare_resume()` 属于恢复路径行为，不能直接解释冷启动首次 link-up。

### 2.4.6 U-Boot/SPL 与继承状态仍是未闭合变量

- 6.1.116 实机 eMMC boot region 的 U-Boot 文件已完成哈希核验并匹配 Ophub Panther X2 U-Boot。
- 6.1.65 原始镜像 FIT 默认 FDT 指向 Radxa E25，但 Linux 启动配置会加载 Panther X2 DTB；不能把 FIT 默认 FDT 当作 Linux 实际使用的 FDT。
- 6.1.65 当时实际使用的完整 SPL/U-Boot 组合、6.1.65→6.1.116 升级期间是否替换启动链，以及持久化启动环境是否变化，尚未完全闭环。
- 不重复已完成的 P2 启动链检查；仅从仓库已有哈希、镜像内容、启动日志与构建来源记录中继续查缺口。

### 2.4.7 当前结论与后续分工

**已确认：**
- 6.1.116 的正常状态来自 6.1.65 升级路径；不能假定 fresh 6.1.116 等价。
- 6.1.116→6.1.174 跨越 general kernel 与 RK35xx BSP 产品线。
- Panther GMAC board DTS 未发现足以解释故障的差异。
- RTL8211F 驱动核心初始化算法未发现明确的 BSP 重写回归。
- RK35xx BSP 的 GMAC clock / DMA reset 路径与 general kernel 存在明确源码差异。

**未确认：**
- 任一候选差异是否在历史实机上触发并导致 TX 故障；
- 6.1.116 workaround 的最终 PHY 寄存器效果；
- 6.1.65→6.1.116 升级过程中的 SPL/U-Boot/环境变量变化；
- 6.1.116 与 6.1.174 实际运行 Image 的逐字节构建身份是否完全绑定。

**后续：** N8-8 保持软件审查结项，不再无限扩展相同源码差异。用户已提出新增 N8-9 对照验证：定位 2025 年 RK35xx BSP 首次导入的真实上游提交/版本边界，选择导入前后紧邻且确实不同的两个 BSP 版本，分别制作独立 Etcher 可烧录包并进行实机对照。版本边界尚待确认，未开始构建；不在此之前猜测版本号或触发重复构建。
