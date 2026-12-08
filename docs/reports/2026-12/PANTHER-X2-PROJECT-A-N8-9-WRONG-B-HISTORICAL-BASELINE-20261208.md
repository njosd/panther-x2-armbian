# N8-9 错误 B 样本历史基线档案（不可覆盖）

- 样本标识：`N8-9-B-WRONG-HISTORICAL-BASELINE`
- 归档日期：2026-12-08
- 仓库：`njosd/panther-x2-armbian`
- 性质：历史构建产物与 A/B 对照样本；不是正确 B 的替代品，也不是发布版本。
- 原则：保留原始错误 B 的身份、构建输入、产物哈希、已知元数据错误和证据缺口。后续正确 B 必须另建独立档案，不得覆盖本档案。

## 1. 样本定位与证据边界

本档案用于后续三方对照：

1. A：Linux 6.1.134 general 样本；
2. 错误 B：Linux 6.1.99 RK35xx BSP 历史构建样本（本档案）；
3. 正确 B：后续按修正目标生成的新样本，尚待构建/实测。

用户明确提出的分析逻辑是：A 与错误 B 是两套不同的实现组合；对照时既要保存它们的共同内容，也要保存各自不同的内容。不能仅凭 A/B 差异就断言某个单独组件无故障，也不能把共同内容预先认定为根因。等正确 B 出现后，再以三方变化关系判断真正值得追踪的差异。

**实机证据必须分层标注：**本轮历史记录可直接确认 A 的实机身份与基础网络 PASS；错误 B 的 Artifact 构建身份和文件哈希可确认，但现存 B Manifest 标记 `hardware_boot=NOT_RUN`，此前 SU08G 卡上文件哈希对应 A。因而不能把 A 的启动/DHCP/Ping 日志算作 B 的实测证据。用户对 A/错误 B 两套组合均正常的判断作为后续比较假设保留，但在补齐 B 的独立实机身份凭证前，B 的硬件 PASS 状态标为 **待证据闭环**。

## 2. 错误 B 构建产物身份

- Artifact ID：`16125971989`
- ZIP SHA-256：`9d012b85b9a312a0e4a5d57bc5a9c7d95614b192d420d3dcb4685391c11b5ac7`
- 镜像文件：`panther-x2-n8-9-B-kernelrelease=6.1.99-n8-9-b.img.gz`
- 压缩镜像 SHA-256：`ae697a62632516370f7916645890d28a5a89d472b51366d629550051a8d02735`
- 解压原始镜像 SHA-256：`545dbe898335067d2be22bcc1605527c9d6ea51e0b02f19601180623afa24869`
- 原始镜像大小：7,948,206,080 bytes
- Kernel Image SHA-256：`6444990ee99f86ad9506375302ef20308b13bc72c31a933c4c48b14d9912b1a3`
- Panther DTB SHA-256：`07e975dd86363754667c37edb88266bd4f84b24e8753f46cf7a6df5304088eee`
- uInitrd SHA-256：`8416e4ca9b556eb2f6b0de7ec594ac4a14ad20b3779942c909ae77c8af0b7be7`
- boot.scr SHA-256：`f2c6a56f2742d0d060ade98a8f635739dc6dd4f1450282be3cc7a1a45bf78c47`
- 共享 rootfs gzip SHA-256：`5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb`

## 3. 错误 B 内核构建来源

- Kernel release：`6.1.99-n8-9-b`
- 源码仓库：`unifreq/linux-6.1.y-rockchip`
- 源码 Commit：`e1ae5c80f59ecd3f7cdd285c35110d21d42923d8`
- 配置仓库：`ophub/kernel`
- 配置仓库 Commit：`bb8963e789d1be07ac41ed25a8f04de96768dc18`
- 配置路径：`kernel-config/release/rk35xx/config-6.1`
- 最终 .config SHA-256：`0ce8df3aa8c36a820f6000b83e9982860e88864321074399c72bd63792798d74`
- LOCALVERSION：`-n8-9-b`
- 构建时间记录：`2025-04-11 16:24:46 UTC`
- `CONFIG_MODVERSIONS=y`
- B 配置禁用 `CONFIG_MALI_BIFROST` 与 `CONFIG_MALI_MIDGARD`；此项属于当前历史配置事实，不将其扩展为本轮网络因果结论。
- 工具链 SHA-256：`47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`

## 4. DTS 与启动链记录

B 的 DTS 准备脚本以 A 固定版本的 Panther DTS 为输入，复制到 BSP 源码树，仅移除 B 源码树中不存在的 `&usb_host0_xhci` overlay，并增加 Panther DTB Makefile 构建项。GMAC1、MDIO1、RTL8211F、SDHCI/mmc0 TF 与 UART2 的板级定义按脚本说明保留；脚本未主动改动网络/clock/pinctrl 定义。

A/B 使用相同的启动命令序列和装载地址：
- bootargs：`console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init`
- TF：`mmc 1:1`
- Kernel Image 地址：`0x00280000`
- uInitrd 地址：`0x0a200000`
- DTB 地址：`0x0a100000`
- 启动命令：`booti`

B 与 A 共用同一 uInitrd 和 rootfs 压缩内容；boot.scr 哈希不同，但脚本记录的实际启动命令相同。两份镜像均依赖既有 eMMC SPL；TF SPL 区域为空，不是自包含启动链。N8-9 不写 eMMC。

## 5. A 与错误 B 的当前已知对照

| 项目 | A：6.1.134 general | 错误 B：6.1.99 RK35xx BSP |
|---|---|---|
| 源码仓库 | `unifreq/linux-6.1.y` | `unifreq/linux-6.1.y-rockchip` |
| 源码 Commit | `c3c74d9402655c1e32aeed2276b937aa27cb067d` | `e1ae5c80f59ecd3f7cdd285c35110d21d42923d8` |
| 配置路径 | `general/config-6.1` | `rk35xx/config-6.1` |
| Kernel release | `6.1.134-n8-9-a+` | `6.1.99-n8-9-b` |
| MODVERSIONS | disabled | enabled |
| STMMAC_SELFTESTS | enabled | disabled |
| STMMAC_FULL / ETHTOOL | 未作为 B 的专属组合启用 | enabled |
| DWMAC_ROCKCHIP_TOOL | 未作为 B 的专属组合启用 | enabled |
| GPU kernel drivers | general config 历史设置 | Mali Bifrost/Midgard disabled |
| Panther DTS | general 源码原生 DTS | 从固定 A DTS 复制，去除 USB xHCI overlay |
| uInitrd | 相同 | 相同 |
| rootfs gzip | 相同 | 相同 |
| 启动参数/装载地址 | 相同 | 相同 |

两边共同启用的核心网络/TF 配置包括：
`CONFIG_NET`、`CONFIG_NETDEVICES`、`CONFIG_ETHERNET`、`CONFIG_PACKET`、`CONFIG_INET`、`CONFIG_STMMAC_ETH`、`CONFIG_STMMAC_PLATFORM`、`CONFIG_DWMAC_ROCKCHIP`、`CONFIG_PHYLINK`、`CONFIG_PHYLIB`、`CONFIG_REALTEK_PHY`、`CONFIG_MDIO_DEVICE`、`CONFIG_MDIO_BUS`、`CONFIG_OF_MDIO`，以及 MMC/ext4/ramdisk 所需配置。两者使用相同工具链与配置仓库 Commit，但选择不同配置文件。

上述“相同/不同”仅为后续三方差异审计的事实索引，不是单组件因果判定。A/B 是整体组合样本，存在配置与源码之间的交互依赖。

## 6. 已知打包元数据错误（保留原样）

错误 B Manifest 中的 project 字段被硬编码为：
`Panther-X2-Project-A-N8-9`

这是打包元数据错误，不代表 B 内核来自 A，也不改变本档案记录的源码仓库、Commit、Kernel release、Image/DTB 哈希。原始错误值必须保留，不回写或“修正”历史 Artifact。

## 7. 实机测试证据状态

### A 样本（独立证据已归档）

A 的实机网络基线报告：
`docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-A-6.1.134-ETHERNET-BASELINE-20261208.md`

A 的独立文件哈希与 SU08G 卡上文件一致；实机观察到 RTL8211F、1000Mbps Full Duplex、DHCP DORA、网关 Ping 5/5。此结论仅覆盖基础有线网络，不代表 DNS、外网、TCP/UDP 或长期稳定性通过。

### 错误 B 样本（身份/实测待闭环）

- Artifact 与构建产物身份：已记录。
- Manifest：`hardware_boot=NOT_RUN`。
- 历史 SU08G 只读文件检查：卡上 Image/DTB/boot.scr 与 A 哈希匹配，不能作为 B 已刷写/启动证据。
- 因此现有可追溯证据不足以证明错误 B Artifact 曾在 Panther X2 上启动并完成 DHCP/网络测试。
- 不把 A 实机日志复制为 B 日志，不把“B 构建成功”写成“B 实机通过”。

如果后续找到独立的 B 实机日志、启动时 `/proc/version`、运行文件哈希或等价身份材料，应作为本档案的追加补充，记录来源和时间；不得覆盖本节原始证据状态。

## 8. 后续正确 B 的三方对照规则

正确 B 建成后，新增独立样本档案，并建立逐项三方矩阵：

1. A 与错误 B 均存在且分别有证据的内容；
2. A 与错误 B 各自不同、但各自组合运行正常的内容；
3. 正确 B 相对错误 B 的变更；
4. 正确 B 相对 A 的变更；
5. 三方中首次与故障状态共同出现的变化；
6. 仍受组合依赖、证据等级或实机身份限制的项目。

不得只按配置文件文本差异下结论；需要同时考虑源码 Commit、实际 .config、编译产物、DTB、启动资产、运行态驱动/PHY 绑定和网络实测证据。

## 9. 归档完整性与限制

- 本档案保存已知的构建身份、哈希、源码/配置来源、DTS/启动脚本关系、差异索引和证据缺口。
- GitHub Artifact 原始 ZIP/镜像本体仍由 Artifact ID 指向；本 Markdown 不替代二进制 Artifact，也不声称把二进制镜像重新上传到仓库。
- 原始日志如含 MAC、家庭网络地址、序列号、账号或内核指针，应按仓库隐私规则脱敏后再归档；未取得原始证据不得补造。
- 不触发新构建、不刷写 TF、不操作 eMMC、不重复 A 已完成的采集。


## 10. 2026-12-08 错误 B 实机运行补充与身份定义修正（优先于 §1、§7 的旧证据状态）

用户已明确确认：本次实机采集对象就是错误 B。错误 B 的打包内容是**B 版本的非内核部分 + 误打包进去的 A 版本内核**。因此，错误 B 的身份不得按运行时内核版本字符串判断；uname -r、/proc/version、LOCALVERSION 等内核版本字段在这个混合包中只描述被误装入的 A 内核，不代表整个镜像属于 A。

### 10.1 错误 B 的固定定义

- 内核：误用了 A 版本 Linux 6.1.134 内核。
- 内核以外的内容：属于 B 版本，包括本样本原有的 B 版非内核打包内容；不得因内核显示 A 的版本号而整体归类为 A。
- 身份规则：**错误 B 不看内核版本号判断样本身份**。必须结合该历史 Artifact 的非内核文件、打包输入、DTB、boot.scr、uInitrd/rootfs 和 Artifact 来源识别。
- 错误性质：构建/打包时发生跨样本内核混装；不是简单的 Manifest 字段拼写错误。
- 历史 Artifact 原样保留，不覆盖、不重命名、不重写历史哈希。

### 10.2 本次实机采集（用户终端原始输出）

当前运行环境报告：
- 板卡：Panther X2 / RK3566；4× Cortex-A55；约 4 GiB RAM。
- uname -a /proc/version：6.1.134-n8-9-a+，构建时间 2025-04-11 03:49:10 UTC。按上述定义，这是错误 B 中误打包的 A 内核身份，不是错误 B 镜像身份。
- /proc/cmdline：console=ttyS02,1500000 earlycon loglevel=8 ignore_loglevel printk.time=1 rdinit=/init。
- 运行时 FDT 大小 114816 bytes；SHA-256 88493522abf0f0c21d92e8d808bf3a2a71bbcfa9a4d009d7b352e9b8c5350960。该值是运行时 flattened device tree 的哈希，不与磁盘 DTB 文件哈希直接等同。
- eth0：UP / LOWER_UP；MAC 在仓库外部原始记录中保留，本档案不重复暴露完整 MAC。
- 驱动：st_gmac；设备路径 fe010000.ethernet。
- PHY：RTL8211F；PHY ID 0x001cc916；MDIO stmmac-0:00；RGMII。
- 链路：1000 Mbps Full Duplex，autonegotiation enabled。
- IPv4：192.168.9.123/24；默认网关 192.168.9.1；DNS 配置 192.168.9.1。
- 网关 Ping：5 transmitted / 5 received / 0% loss，平均 RTT 0.598 ms。
- ip -s link：RX 3745 packets、dropped 20、errors 0；TX 156 packets、errors/dropped/carrier/collisions 均为 0。
- ethtool -S：TX frame count 156、RX frame count 3745；TX underflow/carrier/collision、RX CRC/alignment/run/jabber/FIFO overflow 等所列错误均为 0；fatal bus error IRQ、TX/RX process stopped 均为 0。
- dmesg 确认 rk_gmac-dwmac fe010000.ethernet probe、DWMAC4/5、RTL8211F attach、RGMII 配置和 1Gbps Full link up。
- /proc/config.gz 中与 A 内核一致的关键项包括 # CONFIG_MODVERSIONS is not set、CONFIG_STMMAC_SELFTESTS=y；这与历史 B 构建配置记录 CONFIG_MODVERSIONS=y、CONFIG_STMMAC_SELFTESTS disabled 不同，符合“运行的是 A 内核”的混合包解释。

### 10.3 实机结论与边界

**错误 B 当前混合组合的基础有线网络实机测试：PASS。** 已验证 GMAC probe、RTL8211F PHY 绑定、千兆全双工链路、IPv4 地址/默认路由、网关 ICMP 5/5 和采集时所列收发错误计数为零。

该结果证明“B 版非内核内容 + A 版误打包内核”这一组合能够完成基础网络通信；**不能**作为 B 原生 6.1.99 BSP 内核的实机通过证据，也不能扩展为外网、DNS 解析、TCP/UDP、持续吞吐或长期稳定性 PASS。

设备 date -u 返回 1970-01-01，属于设备时钟未设置的采集限制；报告日期以本次会话记录为准。

### 10.4 后续三方样本定义

1. A：A 版内核 + A 版其余内容。
2. 错误 B：A 版误打包内核 + B 版非内核内容（本档案，不可覆盖）。
3. 正确 B：B 版内核 + B 版非内核内容（新构建，独立 Artifact 和报告）。

所有后续三方矩阵必须按上述实际组合拆分内核与非内核内容。**禁止使用 uname / 内核版本字符串将错误 B 整包归类为 A。** 对正确 B 必须增加内核二进制内嵌版本、源码 Commit、最终 .config、Image SHA、DTB SHA 与样本 Manifest 的交叉校验，防止再次发生跨样本混装。
