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


## 10. N8-6E：当前运行环境 IO-domain consumer 状态（2026-12-05）

### 10.1 当前运行时 DT

当前设备运行时 DT 的 IO-domain 节点：

- 路径：`/sys/firmware/devicetree/base/syscon@fdc20000/io-domains`
- compatible：`rockchip,rk3568-pmu-io-voltage-domain`
- status：`okay`
- 九路 supply 属性均存在：
  - `pmuio1-supply` → phandle `0x18`
  - `pmuio2-supply` → phandle `0x18`
  - `vccio1-supply` → phandle `0x19`
  - `vccio2-supply` → phandle `0x1a`
  - `vccio3-supply` → phandle `0x1b`
  - `vccio4-supply` → phandle `0x1a`
  - `vccio5-supply` → phandle `0x19`
  - `vccio6-supply` → phandle `0x19`
  - `vccio7-supply` → phandle `0x19`

PMUGRF 节点 `syscon@fdc20000` compatible 为 `rockchip,rk3568-pmugrf`，reg base `0xfdc20000`、size `0x10000`。主 GRF 节点 `syscon@fdc60000` compatible 为 `rockchip,rk3568-grf`，reg base `0xfdc60000`、size `0x10000`。

### 10.2 当前运行时 driver binding / supplier

IO-domain platform device：

`/sys/devices/platform/fdc20000.syscon/fdc20000.syscon:io-domains`

只读观察：

- `driver` symlink 指向 `/sys/bus/platform/drivers/rockchip-iodomain`。
- uevent 报告 `DRIVER=rockchip-iodomain`，`OF_NAME=io-domains`，compatible 与当前 DT 一致。
- device links 存在：`supplier:i2c:0-0020`、`supplier:regulator:regulator.14`、`regulator.15`、`regulator.19`、`regulator.9`。
- 父 platform device 的 `waiting_for_supplier=0`。
- `dmesg | grep -iE 'io-domain|iodomain|voltage domain|vccio|pmu grf'` 没有匹配输出。

结合本次 DT 九路 supply 全部存在，以及固定 6.18.63 `rockchip_iodomain_probe()` 控制流：**当前 driver binding 证明 probe 已返回成功**；本次 probe 已越过 regulator handle 获取、电压查询、每个适用 domain 的 write callback 调用和 notifier 注册步骤。这里的 regulator voltage 是 regulator framework 的软件报告值（SWITCH_REG1 可经 vcc9 上游 fixed 3.3V supply 传播），不是实际 rail 的电压测量。

### 10.3 关键证据边界与历史结论纠正

必须沿用 G4-P1 2026-11-29 的正式纠正：此前“SWITCH_REG1 无直接 get_voltage，所以 index 2 必然失败”的判断已撤回。RK809 SWITCH_REG1 descriptor 的 `supply_name=vcc9`，PMIC DTS 的 `vcc9-supply` 指向 fixed 3.3V `vcc3v3_sys`，regulator core 可沿 upstream supply fallback 返回软件电压。因此本次成功 binding 与完整 supply mapping 并不矛盾。

但成功 binding **不证明 selector MMIO 写入成功**：RK3568 `rk3568_iodomain_write()` 调用 `regmap_write()` 后忽略返回值并返回 0。probe 因此无法把单笔 selector 写入失败传播为 probe failure；当前 driver binding 不能作为 14 次 selector transaction 全部成功的证据。没有 selector register readback，也没有物理 rail 电压/纹波测量。

本次无 dmesg 匹配输出只是“当前检索没有匹配日志”，不是 selector 写成功或未发生写入的证据。supplier links 证明设备依赖关系建立；`waiting_for_supplier=0` 证明当前没有等待 supplier，不替代电气测量。

### 10.4 N8-6E 状态

| 项目 | 状态 |
|---|---|
| 当前 IO-domain DT status 与九路 supply 引用 | **已验证（运行时 DT）** |
| PMUGRF / GRF 节点身份和资源范围 | **已验证（运行时 DT）** |
| IO-domain driver binding | **已验证（运行时 sysfs）** |
| regulator supplier links / waiting state | **已验证（运行时 sysfs）** |
| probe 越过 regulator 电压查询和 notifier 注册 | **由精确源码控制流 + 成功 binding 支持** |
| RK3568 selector regmap_write 单笔成功 | **未验证**（驱动忽略返回值） |
| PMUGRF/GRF selector 实际寄存器值 | **未验证**（未读寄存器） |
| GMAC1 VCCIO5 实际电压 | **未验证** |
| GRF RGMII mode 当前寄存器值 | **未验证**；静态定义/软件配置已由 G0.4 审计 |
| RGMII 物理波形 | **未验证** |

**N8-6E 只读运行时 consumer 状态核查完成。** 不再通过 bind/unbind、debugfs、devmem、regmap 或 PMIC 操作追求 selector readback；这些都超出当前只读边界或可能产生副作用。

## 11. N8-6 总结与下一步

N8-6A 至 N8-6E 已完成软件可安全只读取得的配置/枚举证据：GMAC/PHY、pinctrl DT、CRU/PMUCRU clock DT、IO-domain DT 与 consumer binding。G0.4 已经完成 GRF RGMII mode/delay 的静态寄存器定义审计，因此不重复做该项源码审计。

N8-6 的边界是：**设备树配置与驱动 probe/binding 已验证；selector 实际写入结果、live GRF/PMUGRF 值、时钟实际频率、pinmux live 状态、IO rail 电压和 RGMII 波形仍未验证。**

下一阶段进入 N8-7 软件侧 MAC→PHY 边界诊断。根据用户明确决策，后续不安排任何硬件测试或物理测量；以 6.1.65/6.1.116 黄金基线作为板级硬件可正常工作的依据。N8-7 只做 N8-3 三次无效尝试报告重建（既非 PASS 也非 FAIL）、三版本 PHY/phylib 与 STMMAC 软件路径差分、脱敏启动日志黄金基线对照和已有运行态证据解码。不得重复 N7/N8-2/N8-3/N8-5，不写 PHY/MDIO/GRF/CRU/PMIC 寄存器，不发新测试帧。详见 [N8-7 软件侧诊断计划](PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md)。


## 12. 2026-12-06 后续状态补充

N8-3 执行报告已归档：三次裸写 MDIO 尝试均未形成有效 PCS loopback 数据路径测试，帧未进入 MAC，既非 PASS 也非 FAIL；设备恢复到报告记录的基线。N8-7 已完成 6.18.63 启动日志脱敏归档，并与 6.1.116 黄金采集对照；两者均未见 `Enabling HW TC` / `RX Parser`，RXP 实际执行证据缺失。

N8-7 还解码了 N8-5 既有发送后 GMAC Reg0 快照：TE=1/RE=1、1000Mbps Full 编码匹配；并复核 MMC、MTL、EEE/LPI 与 pause 状态。没有新增硬件读取、寄存器写入、物理测量或测试帧。详见 [N8-7 软件侧诊断计划](PANTHER-X2-PROJECT-A-N8-7-SOFTWARE-ONLY-DIAGNOSTIC-PLAN-20261205.md)。
