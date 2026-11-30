# Panther X2 Project A — G6-A interface open / DMA entry-gate review

- 日期：2026-11-30
- 状态：**只读准入审查完成；G6-A HOLD / NOT AUTHORIZED**
- 上位计划：`PANTHER-X2-G0-G10-HARDWARE-ACTIVATION-AND-ABCD-TX-PLAN-20261126.md`
- 固定源码：Linux 6.18.63，`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 本报告不改变 G0–G10 原编号、名称、职责、顺序或验收边界。

## 1. 本轮审查范围

只读复核 G0–G10 原始计划、R2–R7 分段验收计划、G5-A1/G5-A2 执行门报告、G0.4 125MHz 时钟审计、6.1.116 vs 6.18 DWMAC4 reset 差异报告，以及现有黄金系统运行证据。

没有访问 Panther X2，没有执行任何设备命令；没有构建、刷写、重启、接口 UP、MDIO 手动读写、PHY reset、DMA 启动或发包；没有修改内核、DTB、驱动、Kconfig 或网络配置。

## 2. 当前已通过的前置证据

### 2.1 G5-A2 实机结果

G5-A2 已在 SU08G 上实机完成，四项验收全部 PASS：

- MDIO bus 注册：`stmmac-0:00`；
- PHY address 0 枚举；
- PHY ID：`0x001cc916`；
- RTL8211F driver probe/bind；
- `eth0` 保持 DOWN（flags `0x1002`）；
- `vcc_3v3` provider 报告 enabled；
- eMMC DF4032 与 SU08G 身份符合基线；无持久化文件系统挂载。

**边界：** G5-A2 的 MDIO bus registration 曾执行 DTS 指定的 PHY reset GPIO 路径，但未执行 PHY `config_init()`、MAC-PHY attach、phylink start、link negotiation、DMA ring 初始化或 DMA software reset。 G5-A2 的完整原始 UART 启动日志目前未归档；后续 G6-A 必须先冻结 UART 采集方式并完整保存 open/init 日志。PHY ID/driver bind 不能替代这些证据。

详见 `PANTHER-X2-PROJECT-A-G5-A2-MDIO-PHY-CANDIDATE-PLAN-20261130.md` §12。

### 2.2 黄金系统的正向时钟/链路证据

历史 6.1.65 实机报告保存了以下正向证据：

- GMAC 日志：`clock input from PHY`、`init for RGMII`；
- RTL8211F PHY address 0，驱动识别成功；
- `Link is Up - 1Gbps/Full`；
- `clk_summary` 中 `gmac1_clkin`、`clk_gmac1`、`clk_gmac1_rgmii_speed`、`clk_gmac1_rx_tx` 均为 125MHz 且显示 enabled；
- 运行时 GRF delay readback 与 DT 参数吻合。

这是证明 Panther 在黄金系统组合下曾经建立正确软件时钟树和千兆链路的正向证据。它降低了板级设计本身必然错误的可能性，**但不是本轮 6.18 PHY reset 之后的 125MHz 实体波形证明**。

来源：`GMAC-DHCP-UBOOT-INVESTIGATION-2026-11-17.md` §§1、5；`PANTHER-X2-ETHERNET-TX-PHYSICAL-BOUNDARY-AND-SOURCE-AUDIT-2026-11-17.md` §§20、相关 clock 章节。

## 3. G6-A 的真实动作与风险边界

原 G0–G10 计划定义：

- **G6：interface open / DMA**。单独 open，记录 MAC/MTL/DMA reset outcome、ring、queue、IRQ/NAPI、DMA mapping 等。
- **G6-B：** 条件满足后，执行同一帧 A→B→C→D 的单帧 ABCD TX。
- **G7：** 独立 LAN 对端抓包 E6；对端收到完全匹配的帧才是物理 TX PASS。

G6-A 的 interface open 不是被动读取。按固定 6.18.63 调用链，它会进入 STMMAC open 生命周期，触发 PHY 初始化/attach 与 phylink 启动、MAC/MTL/DMA 初始化、DMA software reset、TX/RX ring 资源分配、IRQ/queue/NAPI 及 DMA 启动。即使 G6-A 不运行 ABCD sender，也不能将它描述为“无网络活动”或“只读测试”。

G6-A 必须与 G6-B 分开授权、分开判定。G6-A 未完成且 DMA reset 未明确成功时，绝不发送测试帧。

## 4. G6-A 的首要未闭合项：PHY→GMAC 125MHz 时钟

### 4.1 已有正向软件证据

6.1.65 的实际 `clk_summary` 显示 125MHz clock parent/rate/enable 正常，且同一系统曾建立 1Gbps Full Duplex 链路。这是现有最强正向软件证据，应优先复用，不重复测量已知项目。

### 4.2 仍然不能外推到当前 6.18 会话

G0.4 与 RTL8211F PHYCR2 专题审计保留以下未决项：

- Panther DTS 把 `gmac1_clkin` 描述为 125MHz fixed-clock，并配置 GMAC clock input；fixed-clock 只注册 Linux CCF 逻辑频率，不产生或测量外部信号。
- RTL8211F CLKOUT pin35 是符合输入方向的候选来源，但 PCB 到 RK3566 输入的连线尚无可复核原理图/netlist 证据。
- 6.1.116 曾在 MDIO 注册后写 PHYCR2=`0x1801` 并触发 PHY reset。按现有 RTL8211F Rev.1.7 位定义，`0x1801` 同时涉及 CLKOUT enable、125MHz 选择、清除 RXC enable，以及 bits 13:12 的保留组合；不能把它简化为“正确打开 125MHz”的通用补丁。
- 6.18 通用 RTL8211F 路径不等于 6.1.116 这组 workaround；不能未经验证复制该写入。
- G5-A2 已执行 PHY reset GPIO 路径，但没有运行 PHY `config_init()`。G6-A 首次 open 才进入该初始化/attach 生命周期。当前没有 G5-A2 reset 后 PHYCR2 最终值或 125MHz 实体波形证据。

因此，当前不是判定时钟失败，而是**G6-A 运行条件仍 UNKNOWN**。不得从 PHY ID 成功推断 PHY CLKOUT 或 GMAC 输入时钟有效。

来源：
- `PANTHER-X2-G0-4-GMAC1-CLOCK-RESET-PHY-125MHZ-AUDIT-20261126.md` §§1–7；
- `PANTHER-X2-JL2XX1-WORKAROUND-RTL8211F-REGISTER-SEMANTICS-20261119.md` §§2–7；
- `PANTHER-X2-PROJECT-A-G5-A2-MDIO-PHY-CANDIDATE-PLAN-20261130.md` §§9、12。

## 5. 主机侧只读交叉核对结论：当前时钟证据不足以放行

本轮继续回读方向五 PHY 静态审计、G0.4、R6 与黄金运行记录，得到以下更精确的调用链结论：

1. Panther DTS 没有 `realtek,clkout-disable`、`realtek,aldps-enable` 或 PHY 专属 clock 属性；实际 PHY 为普通 RTL8211F-CG（ID `0x001cc916`）。
2. G5-A2 启用 MDIO bus 时，STMMAC 的 MDIO registration 路径会按 DTS reset GPIO 配置执行 PHY reset callback；这属于 probe 路径的预期副作用。G5-A2 实机已证明 PHY 随后可通过 MDIO 响应并被 RTL8211F driver 绑定，但这不等于确认 PHYCR2 的 CLKOUT 位值。
3. 6.18.63 普通 CG 的 `rtl8211f_probe()` 不再像历史版本那样读取并缓存 PHYCR2 当前 CLKOUT_EN；Panther 没有 `realtek,clkout-disable`，所以 `rtl8211f_config_clk_out()` 不执行，不会由该分支发起 soft reset，也不会主动改写 CLKOUT enable/频率选择。
4. 6.18.63 `rtl8211f_config_init()` 会对 PHYCR2 bit 5 做 mask-RMW 清零；它不设置 bit 0 CLKOUT enable、不设置 bit 11 125MHz select，也不覆盖 bits[13:12]。普通默认路径不再无条件执行旧版 `genphy_soft_reset()`。
5. 6.1.65/6.1.116 的普通 CG driver `config_init()` 与完整 STMMAC MDIO 初始化序列必须分开看：两条黄金线另有位于 PHY driver config_init 前的 JL2xx1 四次 MDIO 写入（含整字 `0x1801` 和 BMCR reset）。其中 6.1.65/6.1.116 实际网络正常是正向证据，但 `0x1801` 同时清除 RXC bit 1、EEE bit 5 并写入 bits[13:12]=01 保留组合，最终 PHYCR2 回读与 RXC/CLKOUT 波形都缺失。不得直接将其复制到 6.18。
6. 旧 6.1.65 `clk_summary` 的 125MHz enabled 与 1Gbps Full Duplex link-up，证明黄金组合当时工作；它不能证明 G5-A2 PHY reset 后 6.18 的 CLKOUT 状态，也不能证明当前 PCB pin35 到 SoC 的物理连线。

**结论：** 黄金正向证据值得保留，但结合 G5-A2 已执行的 reset 路径和 6.18 不主动设置 CLKOUT bit0/bit11 的事实，当前仍不能确认 PHY→GMAC 外部 125MHz 输入在 G6-A open 时有效。这里是一个具体、可测试的前置不确定项，不是已经发现硬件故障。**G6-A 继续 HOLD。**

### 5.1 最小补证方向（仅方案，不执行）

已直接检查固定目标源码 `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`，找到一个比临时外部模块更窄的候选观测点：

- `phy_read_paged()` 在 `drivers/net/phy/phy-core.c` 中实现；内部调用 `phy_select_page()` → `__phy_read()` → `phy_restore_page()`。源码注释明确说明在保存当前页、切换页、读取和恢复页的完整期间持有 MDIO bus lock；错误路径也由 restore helper 统一释放锁并传播错误。
- 该 API 读取 Page `0xa43` / Reg `0x19`（PHYCR2），不会写 PHYCR2 数据寄存器；但分页 helper 可能写 page selector 并恢复原页。因此准确描述应为“PHYCR2 数据只读，伴随受锁保护的 page-select/page-restore 管理写入”，不能称为零 MDIO 写事务。
- `rtl8211f_probe()` 是 Panther PHY ID `0x001cc916` 对应的实际 probe callback。当前它调用 `rtl821x_probe()`，然后清除 PME event registers。此处已有活跃 `phydev` 指针，无需外部设备查找。
- 外部临时模块虽可使用 `fwnode_phy_find_device()` 获得带 device refcount 的 PHY 对象，但 6.18 STMMAC remove 顺序仍会执行 `unregister_netdev()`、`phylink_destroy()`、`stmmac_mdio_unregister()`；后者会 `mdiobus_unregister()` 并 `mdiobus_free()`。单有 PHY device reference 不足以自动证明 bus/controller lifetime 与 remove 并发安全。**因此当前不建议走外部模块路线。**
- 最窄候选是只在现有 `rtl8211f_probe()` 中、完成既有 PME 清理后，增加一次 `phy_read_paged(phydev, RTL8211F_PHYCR_PAGE, RTL8211F_PHYCR2)`，用 `dev_info` 输出完整 16-bit 值及错误状态；读取失败只记录结果，不改变 probe 返回值、不阻断正常绑定。它发生在 G5-A2 MDIO probe 生命周期，接口仍 DOWN，不进入 G6-A。

若未来单独批准该诊断候选，必须把变更限制为这一处只读观测；不加 PHY 写入、不触发 reset、不改 config_init 行为、不改变 PHY link、DMA 或 MAC 配置。先 build-only、二进制差异审计、PREPARE-ONLY artifact 审计，再单独申请 SU08G 实机启动授权。目标读数为完整 PHYCR2，以便同时看到 CLKOUT enable bit0、RXC enable bit1、EEE bit5、125MHz select bit11 及 bits[13:12]；不能只打印 bit0/bit11 而丢失历史 0x1801 位域矛盾的上下文。

该读数只证明 PHY 管理寄存器配置，不证明 pin35 实际波形或 PCB 连线。若读数符合预期，可将其作为 G6-A 风险评估的正向软件证据，再结合黄金 6.1.65 link-up 证据决定是否申请 G6-A；若不符合预期或读取失败，保持 HOLD，不写 PHYCR2、不强制 CLKOUT。

### 5.2 精确补丁边界与返回码保护（仅设计，未修改源码）

目标源码交叉核对结果：

- `rtl8211f_probe()` 的 PHY ID 匹配表是精确 `0x001cc916`，名称为 `RTL8211F Gigabit Ethernet`，其 `.probe = rtl8211f_probe`。RTL8211F-VD（`0x001cc878`）使用另一条 `rtl821x_probe` 路径，不会误触发本诊断。
- probe 当前先执行 `rtl821x_probe()`，解析 LED trigger，然后写 WOL page 关闭 PME events；该写操作失败会立即返回。诊断读取应放在 PME 清理成功之后、wakeup-source 处理之前。
- `phy_read_paged()` 内部调用 `phy_select_page()`、`__phy_read()`、`phy_restore_page()`。page helper 持有 MDIO bus lock，恢复原 page 后释放锁，并传播最早错误。其 page selector 切换/恢复会有管理性 MDIO 写事务；PHYCR2 数据寄存器本身只读。
- `RTL8211F_PHYCR_PAGE=0xa43`、`RTL8211F_PHYCR2=0x19` 已是同一驱动既有宏；无需增加寄存器地址或 bit mask。PHYCR2 bit11 的 125MHz 选择值按原始 16-bit 值记录，不在诊断代码中新增未经驱动定义的写操作。

若后续经单独授权实现，建议的唯一逻辑增量如下（示意，不是已提交 patch）：

```c
int phycr2;

/* after the existing successful PME-event clear */
phycr2 = phy_read_paged(phydev, RTL8211F_PHYCR_PAGE,
                        RTL8211F_PHYCR2);
if (phycr2 < 0)
        dev_warn(dev, "PHYCR2 post-reset read failed: %d\\n",
                 phycr2);
else
        dev_info(dev, "PHYCR2 post-reset readback: 0x%04x\\n",
                 phycr2);
```

关键约束：
- 必须使用独立的 `phycr2` 局部变量；**不能覆盖现有 `ret`**。现有 `ret` 保存 PME 写操作的成功结果，并在函数末尾返回；把寄存器值放进 `ret` 会把正数寄存器值当成 probe 返回值，破坏驱动绑定。
- 读失败只打印诊断告警；不改变现有 `ret`，不改变 probe 的返回行为。
- 仅精确匹配的 RTL8211F-CG probe 执行；不改 RTL8211F-VD 或其他 PHY。
- 读取时机是 MDIO probe 阶段、G5-A2 已执行的 GPIO reset 之后、后续 PHY `config_init()` 之前。因此该读数是 **post-reset / pre-config_init**。6.18 `config_init()` 对 PHYCR2 bit5 的 mask-RMW 会保留 bit0/bit11（除非 MDIO 读写发生错误）；所以这条读数可以判断 reset 后 CLKOUT/RXC 配置，不能替代 link/波形验证。
- 不增设 Kconfig、不改 DTS、不写 PHYCR2、不调用 reset、不启动接口、不触发 DMA。

**源码审查状态：** 补丁插入点、匹配范围、页锁 API 和返回码陷阱均已定位。当前仍未修改内核源码、未构建、未产生新 artifact。该设计可进入“用户审阅/授权实现”门槛，但 G6-A 仍 HOLD。

## 6. G6-A 另一个强制 STOP 项：DMA software reset

6.1.116 与 6.18.63 的固定源码对照确认：

- 6.1.116 在 DMA software reset 前有 1500ms 等待；reset poll 失败则中止 DMA 初始化。
- 6.18.63 不再有该 1500ms pre-reset wait；同一 reset helper 失败后会记录 warning，但把错误清零并继续 DMA channel/ring 初始化。
- 当前没有 Panther 6.18 实机 DMA reset readback/log，不能认定该 reset 会失败，也不能认定 1500ms 等待对 Panther 必需。

G6-A 首次 open 必须保存完整原始 kernel log，并明确记录 DMA software reset 是否完成。**任何 reset timeout、reset warning 或不能证明 reset 完成的情况都立即 STOP；不接受 warning-and-continue 的后续状态，不进入 G6-B。**

不预先补回 1500ms delay，也不改 reset 错误策略。先观察真实结果；只有正向证据明确指出必要修复时，才提出单变量最小补丁。

来源：`PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-DWMAC4-RESET-QUEUE-CHANNEL-DIFF-20261130.md` §§4–8。

## 7. G6-A 正式执行前的检查清单

以下全部完成并由用户审阅前，保持 HOLD：

1. **Clock/PHY readiness：** 先完成一次主机侧只读交叉核对：黄金 6.1.65 的运行时 clock tree/PHY 状态、6.1.116 PHYCR2 workaround 的真实作用边界、6.18 RTL8211F `config_init()` 的寄存器操作与 reset 顺序。优先利用现有软件证据；若仍不能判断，再提出一个最小只读补证方案。不得预先写 PHYCR2、强制 CLKOUT、改 DTS clock direction 或手动 reset PHY。
2. **启动资产冻结：** 确认本次使用的 Image/config/DTB/initramfs/bootargs 哈希；DTB 必须是已通过 G5-A2 的确切候选。G6-A 不得同时改源码、Kconfig、DTB、bootargs、initramfs 或工具。
3. **运行前基线：** 只读记录 eMMC CID/容量/枚举、SU08G CID、`vcc_3v3` state（若有支持接口可记录 consumer count，否则写 UNAVAILABLE）、GMAC/PHY driver binding、`eth0` DOWN 状态、可用 clock 状态及 kernel log tail。不得为取证挂载 debugfs 或直接访问 MMIO/PMIC。
4. **单次授权与操作范围：** 用户明确授权一次 G6-A interface open/DMA init；不包含 G6-B 发包、PHY 手动 MDIO 写入、regulator 控制、额外 reset、suspend/resume、unbind/rebind、重启或持久存储写入。
5. **观察能力：** 预先确定原始 UART log 保存方式、DMA reset 结果、TX/RX ring、DMA address width/mask、IRQ、queue/NAPI、MAC/MTL 状态和错误计数的实际可用只读入口。不可用的观测项如实标记 UNAVAILABLE，不以计数器猜测硬件状态。
6. **停止/退出方案：** 在 open 前确定成功后的正常 close 路径和失败时如何停止；禁止在同一会话盲目 unbind/rebind 或 power-cycle。任何未定义的恢复动作均须另行授权。

## 8. G6-A 执行时的 STOP 条件

出现任一项立即停止，不继续 G6-B：

- DMA software reset timeout/warning，或无法确认 reset complete；
- clock/reset/pinctrl/regmap/regulator/PHY 初始化错误；
- PHY attach/config_init 异常、MDIO 访问失败或出现无法解释的链路状态；
- TX/RX ring allocation、DMA mask/address width、DMA mapping、IRQ、queue/NAPI 或 MAC/MTL 初始化失败；
- kernel warning/oops/panic；
- eMMC 消失、身份变化、读错误，或 `vcc_3v3` 意外 disable/错误/状态变化；
- 出现非预期 packet activity、存储异常或其他未列入授权范围的硬件行为。

STOP 后保留现场日志、最后成功边界和只读状态；不在同一会话重试、不做手工寄存器写、不做 PHY reset、不 unbind/rebind、不 power-cycle。

## 9. G6-B / G7 仍严格分离

G6-A PASS 仅证明接口 open 和 DMA 初始化达到可观察的成功边界，不证明真实 TX。

G6-B 仍是独立单帧门：使用已冻结的 64-byte、EtherType `0x88B5` 广播帧，将同一 run_id/sequence/hash 关联到：
- A：用户态 AF_PACKET 提交；
- B：网络核心 skb；
- C：STMMAC `stmmac_xmit()`；
- D：DMA mapping；
- 后续 descriptor/OWN、completion/reclaim。

G7 由独立 LAN 对端逐帧 pcap 完成 E6。只有对端收到 MAC/EtherType/sequence/length/payload hash 全部匹配的唯一预期帧，才判定物理 TX PASS。不得以 sendto 成功、TX counter 增长、descriptor completion 或 link UP 代替。

原 G8 RX、G9 ARP/IPv4/ICMP、G10 TCP/UDP/按需服务的名称、职责、顺序不变。

## 10. 本轮结论与下一步

- G5-A2：实机 PASS / COMPLETE。
- G6-A：**HOLD / NOT AUTHORIZED**；不是功能 FAIL。
- 首要未闭合项：PHY→GMAC 125MHz 在 G5-A2 reset 后、6.18 config_init/open 生命周期下的状态仍未知。
- DMA reset timeout 是 G6-A 必须观察的高优先级 STOP 条件；不提前改补丁。
- 6.1.65 既有 125MHz clock tree 和 1Gbps link-up 是正向证据；优先复用，不重跑、不要求默认测板。
- 不改变 G0–G10 原阶段顺序；不合并 G6-A/G6-B/G7；不执行接口 UP 或发包。

**下一项唯一任务：** 只读审查现有 PHY/MDIO page-lock API 与可用观测入口，形成 PHYCR2 Page 0xa43 / Reg 0x19 的最小只读补证方案；不实施补丁、不构建、不访问设备。补证结果或替代方案经用户审阅前，不放行 G6-A。
