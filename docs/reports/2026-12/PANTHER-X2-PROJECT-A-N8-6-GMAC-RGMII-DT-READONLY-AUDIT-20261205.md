# Panther X2 Project A：N8-6 GMAC / PHY / RGMII 只读运行时配置核查（2026-12-05）

## 1. 范围与结论

本报告归档 N8-6A 至 N8-6D-5 的 Panther X2 实机只读观察。目标是从运行时设备树、sysfs 和内核配置核对 GMAC1、RTL8211F PHY、RGMII pinctrl 与 CRU/PMUCRU 时钟声明，为后续判断 MAC→RGMII→PHY 边界提供软件配置证据。

**阶段结论：设备树中的 GMAC/PHY/pinctrl/clock 关系已解析到较完整程度；实际 pinmux 寄存器状态、时钟运行频率、RGMII 电气波形、PHY 线路侧发送均未验证。** 本轮未挂载 debugfs、未写寄存器、未改配置、未重启、未发送测试帧。

## 2. 运行环境与设备节点

- 设备：Panther X2，RK3566。
- 内核：`Linux none 6.18.63+ #1 SMP Sat Dec 5 01:52:20 UTC 2026 aarch64 GNU/Linux`。
- GMAC platform node：`/sys/devices/platform/fe010000.ethernet`。
- 运行时设备树根：`/sys/firmware/devicetree/base`。
- GMAC DT node：`/sys/firmware/devicetree/base/ethernet@fe010000`。
- PHY sysfs node：`/sys/devices/platform/fe010000.ethernet/mdio_bus/stmmac-0/stmmac-0:00`。

## 3. N8-6A：GMAC 设备树

已读取：

| 属性 | 结果 |
|---|---|
| compatible | `rockchip,rk3568-gmac`、`snps,dwmac-4.20a` |
| status | `okay` |
| reg | `0xfe010000`，size `0x10000` |
| phy-mode | `rgmii` |
| tx_delay | `0x30` |
| rx_delay | `0x10` |
| pinctrl-names | `default` |
| pinctrl-0 | phandle `0x4c` 至 `0x51` |
| reset | CRU phandle `0x0f`，reset ID `0xec` |

GMAC driver 绑定为 `rk_gmac-dwmac`。设备 supplier links 可见 PMIC、GPIO、pinctrl 和 regulator 依赖；supplier link 的存在只证明依赖关系建立，不能证明实际电压或引脚复用寄存器值。

## 4. N8-6B：PHY 与链路

| 项目 | 结果 |
|---|---|
| PHY ID | `0x001cc916` |
| PHY driver | RTL8211F Gigabit Ethernet |
| PHY interface | `rgmii` |
| MDIO address | `0`（设备树 `reg=0`） |
| PHY compatible | `ethernet-phy-ieee802.3-c22` |
| PHY DT status | `okay` |
| ethtool link | 1000Mb/s / Full / Link detected yes |
| EEE | enabled-active；本端和链路伙伴支持 100/1000baseT Full EEE |

PHY 供电 phandle `0x19` 解析到：

`/sys/firmware/devicetree/base/i2c@fdd40000/pmic@20/regulators/SWITCH_REG1`

其 regulator-name 为 `vcc_3v3`。这确认设备树供电引用目标，不代表本轮测得该 rail 实际电压。

启动日志报告 TX delay `0x30`、RX delay `0x10`；PHYCR2 reset 后读回 `0x0023`。这些是配置/寄存器观察，不能替代 RGMII 波形或 PHY MDI 输出测量。EEE active 仅是待评估运行条件，尚无证据证明它是故障原因。

## 5. N8-6C：pinctrl 设备树配置

GMAC 的 `pinctrl-0` 六个引用均已解析：

| phandle | 节点 | 功能组 |
|---|---|---|
| `0x4c` | `/pinctrl/gmac1/gmac1m0-miim` | MIIM |
| `0x4d` | `/pinctrl/gmac1/gmac1m0-tx-bus2` | TX bus |
| `0x4e` | `/pinctrl/gmac1/gmac1m0-rx-bus2` | RX bus |
| `0x4f` | `/pinctrl/gmac1/gmac1m0-rgmii-clk` | RGMII clock |
| `0x50` | `/pinctrl/gmac1/gmac1m0-clkinout` | clock in/out |
| `0x51` | `/pinctrl/gmac1/gmac1m0-rgmii-bus` | RGMII bus |

所有组均为 GMAC1 M0。涉及 Bank 3 的 pin 编号与配置：

- MIIM：pins 20、21，config phandle `0xb2`。
- TX：pins 13、14 使用 `0xb5`；pin 15 使用 `0xb2`。
- RX：pins 9、10、11 使用 `0xb2`。
- RGMII clock：pin 7 使用 `0xb2`；pin 6 使用 `0xb6`。
- clock in/out：pin 16 使用 `0xb2`。
- RGMII bus：pins 4、5 使用 `0xb2`；pins 2、3 使用 `0xb5`。

配置 phandle：

| phandle | 节点 | 属性 |
|---|---|---|
| `0xb2` | `pcfg-pull-none` | bias-disable；未声明 drive-strength |
| `0xb5` | `pcfg-pull-none-drv-level-2` | bias-disable；drive-strength=2 |
| `0xb6` | `pcfg-pull-none-drv-level-1` | bias-disable；drive-strength=1 |

drive-strength 数值是 Rockchip pinctrl 配置级别，本报告不把它直接换算为 mA。

尝试读取 `/sys/kernel/debug/pinctrl` 时发现 debugfs 未挂载，目录不可用；没有因此挂载 debugfs。故当前只确认 DT 中声明的 pin group/config，**没有验证内核运行态 pinmux 寄存器是否确实采用这些配置**。

## 6. N8-6D：CRU / PMUCRU 时钟设备树

### 6.1 GMAC 时钟引用

GMAC node 的 `clocks` 与 `clock-names` 解析如下：

| 名称 | provider phandle | clock ID |
|---|---:|---:|
| `stmmaceth` | `0x0f` | `0x186` |
| `mac_clk_rx` | `0x0f` | `0x189` |
| `mac_clk_tx` | `0x0f` | `0x189` |
| `clk_mac_refout` | `0x0f` | `0x0c7` |
| `aclk_mac` | `0x0f` | `0x0c3` |
| `pclk_mac` | `0x0f` | `0x0c4` |
| `clk_mac_speed` | `0x0f` | `0x189` |
| `ptp_ref` | `0x0f` | `0x0c8` |

Provider phandle `0x0f` 对应 `/clock-controller@fdd20000`，compatible 为 `rockchip,rk3568-cru`，`#clock-cells=1`，`#reset-cells=1`。

GMAC 的 `assigned-clocks` 为 CRU IDs `0x189`、`0x187`、`0x186`；`assigned-clock-parents` 依次引用 CRU ID `0x187`、CRU ID `0x186`、provider phandle `0x4b`。因此设备树声明的父级关系为：

```text
CRU clock 0x189 <- CRU clock 0x187
CRU clock 0x187 <- CRU clock 0x186
CRU clock 0x186 <- provider phandle 0x4b
```

phandle `0x4b` 已解析为 `/external-gmac1-clock`：

| 属性 | 结果 |
|---|---|
| compatible | `fixed-clock` |
| clock-output-names | `gmac1_clkin` |
| #clock-cells | 0 |
| clock-frequency | `0x07735940` = 125,000,000 Hz |

这表示设备树声明了 125 MHz 的 GMAC1 外部固定时钟源；**不是对实际时钟引脚或 PHY 输入端的频率测量**。

### 6.2 CRU 自身 assigned clock 配置

CRU 自身 `assigned-clocks` 原始 cell：

- provider phandle `0x1d` / ID `0x05`，assigned rate `0x00008000` = 32,768 Hz。
- provider phandle `0x0f` / ID `0x04`，assigned rate `0x47868c00` = 1,200,000,000 Hz。
- provider phandle `0x1d` / ID `0x01`，assigned rate `0x0bebc200` = 200,000,000 Hz。

CRU 自身 `assigned-clock-parents` 有一项：provider phandle `0x1d` / ID `0x08`。CRU 输入时钟引用为 phandle `0x1c`，clock name 为 `xin24m`。

phandle `0x1d` 已解析为 `/clock-controller@fdd00000`：

| 属性 | 结果 |
|---|---|
| compatible | `rockchip,rk3568-pmucru` |
| reg | base `0xfdd00000`，size `0x1000` |
| #clock-cells | 1 |

这些是设备树分配值和 provider 引用，不等于运行时读取到的当前频率。

### 6.3 内核配置能力

`/proc/config.gz` 读取结果：

- `CONFIG_COMMON_CLK=y`
- `CONFIG_COMMON_CLK_ROCKCHIP=y`
- `CONFIG_DEBUG_FS=y`
- `CONFIG_DEBUG_FS_ALLOW_ALL=y`
- `CONFIG_ROCKCHIP_GRF=y`
- `CONFIG_ROCKCHIP_IODOMAIN=y`

说明相关时钟框架、debugfs、GRF 和 IO-domain 驱动配置已编入内核；不代表对应硬件状态已被读取或验证。当前未挂载 debugfs，未获得 `clk_summary` 或 live pinctrl 状态。

## 7. 证据等级与当前缺口

| 项目 | 状态 | 说明 |
|---|---|---|
| GMAC DT 节点与寄存器资源 | **已验证（运行时 DT）** | status、compatible、reg、phy-mode 等已读取 |
| RTL8211F 绑定及链路 | **已验证（运行时状态）** | PHY ID、driver、1000/full/link 已读取 |
| PHY 供电 DT 引用 | **已验证（DT 引用）** | 解析到 SWITCH_REG1 / vcc_3v3；实际 rail 电压未测 |
| GMAC pinctrl group/config | **已验证（DT 声明）** | 六个组和 config phandle 已解析 |
| live pinmux 状态 | **未验证** | debugfs 未挂载，未读寄存器 |
| GMAC 时钟树父子关系 | **已验证（DT 声明）** | CRU、PMUCRU、external fixed-clock phandle 已解析 |
| 125 MHz 外部时钟实际输出 | **未验证** | 只有设备树 fixed-clock 声明 |
| GMAC 时钟当前运行频率 | **未验证** | 无 clk_summary/live rate 读取 |
| GRF RGMII 模式运行态寄存器 | **未验证** | 仅确认 GRF 驱动配置和设备树引用 |
| GMAC IO 电压域实际电压 | **未验证** | 仅确认 IODOMAIN 配置存在 |
| RGMII TXC/TXD[3:0]/TX_CTL 波形 | **未验证** | 没有示波器/逻辑分析仪实测 |
| RTL8211F MDI 线路侧发送 | **未验证** | 无 PHY 模拟线路侧测量 |
| 对端收到完整帧 | **未验证** | 本轮无对端抓包 |

## 8. 下一步建议

1. 结束 N8-6D 设备树关系解析；不再重复已完成的 phandle/pinctrl/clock-name 读取。
2. 进入 N8-6E：只读核对 GRF 中 GMAC1 RGMII mode 与 IO-domain 节点/consumer 关系。优先利用现有设备树和源码资料，不挂载 debugfs、不写寄存器、不改变供电或 pinctrl。
3. 如果 N8-6E 仍无法得到 live state，明确标记软件只读可观测性边界，不为追求“完整”而扩大探测或更改运行环境。
4. 完成 N8-6E 后，评估是否具备进入 N8-7 物理信号观测的资料条件。既有板级资料检索未找到 Panther X2 专用原理图/netlist/testpoint，不能臆造测点；物理接线和新测试帧均需单独授权。

## 9. 安全与操作记录

本轮仅执行 sysfs / runtime device-tree / kernel-config 只读读取。未安装软件、未修改内核/驱动/设备树/网络服务、未挂载 debugfs、未写 MDIO/GRF/CRU、未切换 EEE、未发包、未重启、未访问或写入 eMMC/TF 存储介质。

**N8-6D 状态：设备树时钟关系解析完成；运行时实际时钟状态待验证。**
