# Panther X2 项目 A：最小系统与基础网络验证总路线图

- 建立日期：2026-11-21
- 项目统一名称：**项目 A（Panther X2 最小系统与基础网络验证）**
- 文档角色：唯一权威总路线图
- 配套执行文档：[项目 A 分阶段实施计划](PANTHER-X2-PROJECT-A-IMPLEMENTATION-PLAN-20261121.md)

- **2026-12-02 最新进展：3E 自动启动与 BL-01 已在 Panther X2 实机全部通过。** 修正版入口成功挂载 SU08G 的 3E_DATA、定位 ARM64 loader 并自动执行 BL-01；eth0 UP、RTL8211F 关联、1000Mbps/Full、EEE enabled-active 四项均 PASS。未配置 IP、未做 DHCP/ARP、未发测试帧；EEE off、数据路径与 ABCD 单帧仍未验证。详见 [3E BL-01 实机验收报告](../2026-12/PANTHER-X2-PROJECT-A-3E-BL01-INITRAMFS-DEFECT-20261202.md)。

- 当前阶段（2026-11-30）：**G5 收尾 COMPLETE（限定范围）；G6-A 已获授权进入 interface-open 准备，但尚未执行硬件 interface open。** 当前 G5-A2 RAM initramfs 的 BusyBox 无 `ip/ifconfig`，已新增 G6-A 专用静态 BusyBox `ip link` initramfs 构建 workflow；PREPARE-ONLY 工件已由最新 workflow commit `07419dd5d60d6d6e3ff238102dc5e21399a644c9` 的 Actions run #6 `46447330546` 成功构建并独立审计（artifact `15391564369`，ZIP SHA256 `b9e3648006f2632c003032ea57b49940453b8bdd400302e955b6e03d803553d0`）。静态 AArch64 BusyBox、最小 `ip link` applet、initramfs 内容、uInitrd CRC 和内部哈希均通过。尚未在 Panther X2 启动；G6-A interface open 未执行。只读复核 G5-A2 启动链确认从 TF `mmc 1:1` 加载 Image/uInitrd/DTB 后 `booti`，不保存环境、失败不自动 fallback；下一步若获准制作完整 PREPARE-ONLY 镜像，只替换 uInitrd，其他启动组件及分区布局原样复用。详见 [G6-A 最小 RAM initramfs 控制工具准备记录](PANTHER-X2-PROJECT-A-G6-A-INITRAMFS-PREPARE-20261130.md)。 G5-A2 实机被动 PHYCR2 读回 `0x0023`；live DT 的 GMAC/MDIO/PHY status 均为 `okay`，`rk_gmac-dwmac` 已绑定，`eth0` 已注册且保持 DOWN。PREPARE-ONLY run `46426180640` / artifact `15382675131` 已完成下载后独立审计：GitHub ZIP digest、内部文件哈希、gzip/raw image、GPT 主备 CRC、镜像内 Image/DTB/uInitrd/boot scripts/U-Boot 来源一致性均通过（未运行完整 e2fsck，未逐字节读取实体 SU08G）。TX/RX、DHCP、链路协商及 G6-A 硬件路径未验证。boot.cmd/boot.scr 与 G4-P1 initramfs 保留旧标签；实际镜像 DTB 已独立确认是 G5-A2 候选，GMAC/MDIO/PHY 均为 okay。详见 [G5-A2 PHYCR2 实机诊断与 G5 收尾记录](PANTHER-X2-PROJECT-A-G5-A2-PHYCR2-READONLY-DIAGNOSTIC-BUILD-20261130.md)。
- 历史阶段状态（2026-11-29，保留原记录）：**G4-P0 COMPLETE / PASS；G4-P1 首轮 selector source audit COMPLETE，进入 golden-baseline-aligned bounded-design review。** SWITCH_REG1 虽无直接 voltage ops / sysfs microvolts，但 descriptor `supply_name=vcc9`，PMIC 节点 `vcc9-supply` 指向固定 3.3V `vcc3v3_sys`，regulator core 可递归解析上游电压；此前 index 2 必然失败的预测已撤回。6.1.65/6.1.116 的 RK809 regulator、IO-domain、Panther DTS 对应源码 blob 一致；6.18.63 保留相关供电拓扑和 selector 算法。完整映射静态计算为 14 次 selector writes；黄金版本同样忽略 `regmap_write()` 返回值且不回滚此前 selector writes，这属于黄金代码既有行为，不是 6.18 新回归。eMMC `vmmc-supply` 与 GMAC1/IO-domain 共用 SWITCH_REG1。当前最小候选方向是恢复与黄金版本完全一致的 `&pmu_io_domains` 节点（status=okay + 原九路 supply phandle），而不是自创局部映射或固定 regulator alias；候选仍未构建、未启动、未获实机授权。G4-P0 已完成 SU08G RAM 实机 driver binding；未测 selector MMIO、未启用 GMAC/MDIO/PHY、未测 TX。下一步已确认 eMMC `&sdhci` 通过 `vmmc-supply` 使用同一 SWITCH_REG1；黄金 6.1.65/6.1.116 MMC 路径会在 host 电源状态切换时操作 VMMC，且 Rockchip DW-MMC probe 为 asynchronous-preferred，不能以“未挂载”推断 regulator 未被触碰。候选改为评估两节点 DTB delta：恢复黄金 `&pmu_io_domains` 九路映射，同时仅禁用 eMMC `&sdhci` host；TF `&sdmmc0` 必须保持可用。已完成源码级控制器分离审计：Panther Linux aliases 为 mmc0=&sdhci（eMMC，FE310000）、mmc1=&sdmmc0（TF，FE2B0000）、mmc2=&sdmmc1（SDIO）；候选禁用 &sdhci 不改变 &sdmmc0 的独立控制器、TF pinctrl/supply 或既有 U-Boot TF 启动链。Linux TF enumeration 在候选 DTB 下仍待实机验证。候选 DTB 定义为恢复黄金 &pmu_io_domains 九路映射 + 仅禁用 &sdhci，保持 &sdmmc0 okay、&sdmmc1/GMAC1/MDIO1/PHY disabled。下一步先生成并审核 build-only 输入差异及 workflow 约束；候选尚未构建、未写卡、未实机运行。已审查现有 G4-P0 workflow：可复用其 kernel Image/config 与 G3 frozen provider artifact，不必重编内核；但 G3 原始 DTB 的九路 supply phandle 当前尚未被 workflow 逐项断言，下一步先核验 G3 artifact 的九路属性及 phandle 目标，再设计只恢复 `&pmu_io_domains` 的 DTB-only build-only workflow。第一轮保留 eMMC SPL 混合启动链，Linux `&sdhci` 与 TF `&sdmmc0` 均保持 enabled。
- 2026-11-29 G4-P0 首次实机运行结果：PASS。使用 PREPARE-ONLY artifact `15309568796` 在 SU08G 启动 Linux 6.18.63，进入 RAM initramfs 交互 shell；IO-domain DT 节点 status=okay、PMUGRF syscon 与 IO-domain platform device 存在，`/sys/bus/platform/drivers/rockchip-iodomain/` 下存在指向该设备的 symlink，确认 driver binding。无持久文件系统挂载；本日志未检查 block-device enumeration。无 selector 事务仅为精确源码/DTB 静态预期，未做运行时 MMIO trace；不得升级为运行时证明。GMAC/MDIO/PHY 仍 disabled，未测 TX。G4-P full mapping 仍 NO-GO。详见 [G4-P0 首次实机运行观察报告](PANTHER-X2-G4-P0-FIRST-PHYSICAL-RUNTIME-OBSERVATION-20261129.md)。
- 2026-11-29 相关阶段报告：[G4-P0 首次实机观察](PANTHER-X2-G4-P0-FIRST-PHYSICAL-RUNTIME-OBSERVATION-20261129.md)、[G4-P1 电气证据门审查](PANTHER-X2-G4-P1-ELECTRICAL-EVIDENCE-GATE-REVIEW-20261129.md)、[6.18.63 GMAC1 / STMMAC / DWMAC4 补充源码审计](PANTHER-X2-PROJECT-A-6.18.63-GMAC-DMA-SUPPLEMENTAL-SOURCE-AUDIT-20261129.md)。后续按 G4-P1 工作顺序推进；G4-P0 不重复，未获得单独授权不得执行新的硬件操作。


### 2026-11-29 G4-P1 关键纠错：SWITCH_REG1 电压可沿上游 supply 解析

此前 2026-11-27 G4-P 分析认为 SWITCH_REG1 没有 `get_voltage`，所以 `regulator_get_voltage()` 必然失败。2026-11-29 对精确 6.1.65、6.1.116 和 6.18.63 源码/DTS 复核后，该结论已正式撤回：
- RK809 SWITCH_REG1 descriptor 的 `supply_name="vcc9"`；
- Panther RK809 PMIC 父节点定义 `vcc9-supply = <&vcc3v3_sys>`；
- `vcc3v3_sys` 是固定 3.3V regulator；
- RK809 regulator driver 的 `config.dev` 为 PMIC I2C client，regulator core 通过该 parent device 的 OF 节点解析 `vcc9-supply`；
- regulator core 在 regulator 无直接 voltage op 时递归读取已解析的上游 regulator。

因此 SWITCH_REG1 无 sysfs `microvolts` 不等于 regulator API 不可读；“index 2 必然失败”及对应 partial-write 风险预测均不成立。6.1.65/6.1.116 两个黄金源码端点的 RK809 regulator、IO-domain 和 Panther DTS 文件 blob 完全相同；6.18.63 保留相同相关供电链及 regulator-core fallback。

当前 G4-P1 应转向 selector 专项只读审计：逐索引列出 PMUGRF VSEL0/1/2 写入、mask/value、regmap_write 返回值处理、notifier 注册/失败 unwind，以及所有共享 consumer 的启用可能性。不得把 G4-P0 driver bind 当作 selector 写成功证据，也不得直接启动 full mapping。详见 G4-P1 电气证据门报告 §9（commit 47bda9537ce62767c2f317bfc6f87da68d0ce758）。

### 2026-11-29 当前阶段顺序校正：G4-P0 已完成，转入 G4-P1

阶段顺序以已完成的实机证据为准，不再把 G2/G3 的历史 HOLD 或准入状态套用到当前阶段：
- G2：历史阶段，已关闭；不作为当前工作门。
- G3：RK809 provider runtime 阶段已完成并归档，提供后续 IO-domain 工作的基础证据。
- G4-P0：binding-only 阶段已完成。精确候选 artifact 在 SU08G 实机启动到 RAM initramfs shell，IO-domain child driver binding 得到运行时 sysfs 证据；无需重复启动。
- G4-P1：当前阶段。先做主机侧、只读的软件到硬件电源域反推和黄金基线交叉审计，再决定是否存在安全、最小化的下一步实验设计。
- G4-P full nine-supply mapping：继续 NO-GO；不能因 G4-P0 PASS 而自动放行。

G4-P1 的工作顺序：
1. 以固定 Linux 6.18.63 Panther DTS / G4-P0 DTB 为当前软件描述，逐项提取九个 IO-domain supply、RK809 regulator 通道、约束和消费者。
2. 与 6.1.65、6.1.116 两条黄金基线核对相同节点、regulator descriptor、供电引用、pin group/domain 对应关系及驱动行为。
3. 将“源码/DTS 已证实”“Linux 运行时框架回报”“板级推断”“物理测量”分层记录，不把前三者冒充电压实测。
4. 用户已确认 DC 为唯一外部供电来源，USB-UART 无反向供电，板上各路电源最终来自 DC；不再重复追问供电源，也不把逐路识别 DC-DC 输出列为默认前置条件。
5. 仅在主机侧审计得出明确且可控的最小方案后，另行进行设计审查；未获单独授权，不构建新的 probe 候选、不访问设备、不写介质、不触发 selector/PMIC 操作。

## 0. 统一项目定义

从 2026-11-21 起，关于 Panther X2 的“最小系统”“最小验证系统”“最小 RAM Linux”“最小网络系统”“JP U-Boot 测试基线”及其架构、组件选择、实施步骤，统一称为**项目 A**。后续对话和仓库维护均以本总路线图及配套实施计划为工作基线。旧文档如有冲突，以本文件为准。

项目 A 的目标是建立尽可能精简、可重复构建、可审计、可回退的 Linux 验证环境，按顺序证明：
1. 固定已验证启动入口，启动最小 RAM Linux；
2. 在不依赖 DHCP/DNS/SSH 等复杂服务的情况下，验证基础静态网络连通性；
3. 扩展验证少量 TCP/UDP 端到端通信；
4. 完成基础验证后，再评估长期 U-Boot 与正式系统架构；
5. 按真实需求逐层增加用户空间，形成可维护系统的基础。

**项目 A 不是完整 Armbian/Ubuntu 部署，也不是 Immich 部署。** 家庭照片中心、NPU/RKNN、数据库、照片存储与备份恢复属于后续独立阶段。

## 1. 项目边界与项目拆分

项目 A 只负责最小 Linux 启动、基础硬件枚举、Panther X2 板载有线千兆以太网口连通性、构建可复现性和长期启动架构评估。**网络硬件范围唯一限定为板载有线千兆以太网口。** Wi-Fi/无线网络、蓝牙及其控制器、总线设备、驱动、固件、协议和用户空间组件全部永久排除在项目 A 的研究、构建、测试、验收和后续逐项引入范围之外；USB/PCIe 外接网卡也不属于项目 A。

网卡历史故障根因调查、GMAC/MDIO/PHY 专项根因排障及驱动专项回归，仍属于独立历史专题；项目 A 不恢复这些根因调查，也不重复其专项实验。但项目 A 必须继承这些历史故障线索作为风险输入，并在 B1 建立干净基线时隔离所有可能干扰网络验证的组件。隔离是项目 A 的变量控制和实验设计，不是继续调查项目 B 的故障根因。干净基线通过后，才按单变量计划逐项引入网络组件，观察哪个组件/组合首次改变结果。

### 1.1 项目 B 历史成果继承规则（重要）

项目 B 是此前历史故障排除与技术研究的归档项目，目前封存，不主动恢复专项调查；但**项目 A 必须充分继承和使用项目 B 的全部相关既有成果**。项目归属与成果使用范围不同：封存限制的是继续开展项目 B 的新任务，不限制项目 A 查阅、引用和应用项目 B 的历史成果。

- 项目 A 开展任何相关研究前，先检索项目 B 的历史报告、原始日志、源码分析、实验记录、构建产物和已验证结论。
- 项目 B 中已经完成且证据充分的实验，项目 A 直接采用其结果，禁止重复执行；不得仅因任务现在归入项目 A 就重新跑一遍。
- 已验证结论可作为既有事实和设计输入；未验证、条件性结论、推测和候选方案必须保留原证据等级及适用条件，不得因跨项目引用而升级可信度。
- 只有当既有证据无法回答项目 A 的具体问题、目标环境发生实质变化，或证据存在明确缺口时，才允许提出最小化补充验证。执行前说明引用了哪些旧成果、旧实验为何不足、新验证要区分什么问题，并遵守项目 A 的授权与安全约束。
- 项目 A 可以将项目 B 的技术结论用于架构选择、风险判断、组件筛选和测试设计；但不得借此自动恢复项目 B 的专项故障排查。

## 2. 固定主线顺序

**JP-TvBox U-Boot proper 已验证测试基线 → 最小 RAM Linux 启动 → 最小静态网络连通性 → 基础 TCP/UDP 验证 → 长期 U-Boot 评估 → 正式用户空间融合。**

B1—B3 固定当前已验证的 JP-TvBox U-Boot proper，不同时更换 SPL、U-Boot proper、Kernel、DTB、initramfs 多个变量。先证明最小 Linux 和基础网络可运行，再决定是否改变启动固件。

## 3. U-Boot 论证与当前启动链

### 3.1 为什么先用 JP-TvBox U-Boot proper

选择 JP-TvBox proper 作为首轮测试入口，是基于已有 Panther X2 实机证据和控制变量原则，不代表它是最终选型：

- 2026-11-17/18 UART 记录证明，Panther X2 实际进入过 JP-TvBox U-Boot proper，并从 TF 读取启动文件、加载 Kernel/DTB/initrd。
- JP proper 归档 SHA-256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`；大小 1,464,832 bytes。
- 实际观察到的是**现有 eMMC 前级 SPL → TF 上 JP-TvBox U-Boot proper** 的混合链，不是完整 JP SPL+proper 组合。UART 记录中的 SPL build date 为 2023-04-23、DDR V1.13；proper build date 为 2023-11-12，并自报 Radxa ROCK3 Model C。
- 2026-11-18 一次 U-Boot proper 对 BootROM source tag 的只读读取指向 eMMC（source ID 0x02）；SPL 后续从 MMC2/TF 加载 proper。不能描述成 TF 自包含启动。
- JP-TvBox `idbloader.img` 与当前 eMMC 安装的 Panther X2 `idbloader.img` 是不同二进制，不能混为一谈。
- 先固定 JP proper、仅替换 Linux 侧最小系统资产，可以减少变量，便于定位最小 Linux 本身的启动问题。

### 3.2 当前已观察启动链

```text
BootROM 从 eMMC 启动
  -> eMMC 当前活动 SPL / DDR 初始化
  -> SPL 从 TF/SD（MMC2）读取 JP-TvBox U-Boot proper
  -> JP proper 从 TF ext4 分区加载 Kernel、Panther X2 DTB、uInitrd
  -> Linux 以 RAM initramfs 作为根文件系统运行
```

关键哈希：
- JP-TvBox U-Boot proper：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`
- 当前 eMMC Panther X2 IDB：`990afd3e1a96094a1b6ef0b32ea55cb9cb2d6de53bd7e368d6c77fea4eddd91e`
- 当前 eMMC Panther X2 proper：`3a662accda44a1efcb7822972f701dc95ef07a81830f7679440de04d916ab0af`
- JP-TvBox IDB 归档：`e8450168f8ac0b35b4ebabe901654d58d6b73cc3d24a5154ef23384339975f63`

混合链是已观察到的测试入口，不代表最终启动架构已经确定。

### 3.3 长期 U-Boot 候选与评估

B1—B3 不换 U-Boot。完成最小 Linux 与基础网络验证后，再比较：
- Panther X2/Ophub 原版 U-Boot；
- JP-TvBox U-Boot 及完整 SPL 组合；
- Rockchip 官方 RK3566 loader/SPL/DDR/BL31 组合；
- NixOS/mainline U-Boot Panther X2 配方；
- 其他具备 Panther X2 实机证据且可复现构建的候选。

比较必须覆盖源码 commit、defconfig、最终 .config、control FDT/SPL DTS、RK3566 BootROM/SPL/DDR/BL31/proper 衔接、Panther X2 4GB LPDDR4 双 CS/rank 匹配、MMC/TF/eMMC 时序、FDT 交接、Vendor 数据读取、升级回滚和救援恢复。不能只凭版本新旧或一次启动成功下结论。

NixOS 配方仅作为研究样本；其曾出现 ROCK 3C EVB control FDT/target 等配置，需逐项验证，不得因配方名称认定已完整适配 Panther X2。Rockchip DDR/BL31 候选必须有本机颗粒、双 CS 拓扑和板级依据。

## 4. 架构与组件选择原则

### 4.1 最小化、分层启用与单变量试验

- 先构建一个纯 RAM 的最小 Linux 启动底座，不构建完整 Ubuntu/Armbian rootfs。
- B1 不预置 B2/B3 网络工具、网络协议或 Ethernet 驱动；冻结 B1 artifact 保留 RK35xx 基础配置中的 BLOCK/MMC/USB host/USB storage 驱动和 MODULES，Wi-Fi/蓝牙仍永久排除。
- Linux B1 从 initramfs/RAM 运行；U-Boot 启动前从 TF 读取 Image/uInitrd/DTB。冻结 B1 `.config` 保留 BLOCK/MMC/USB host/USB storage 与 MODULES；DTB 保留 TF/eMMC、USB host/PHY0，禁用 SDIO/Wi-Fi。Linux 可枚举已启用设备，但 `/init` 不挂载/写入持久化文件系统；网络协议栈与网卡驱动仍隔离。
- B1 保留 ARM64、RK3566 SoC 启动支持、UART2 console、必要时钟/pinctrl、initramfs/gzip、devtmpfs/procfs/sysfs、静态 BusyBox ash，以及冻结基线的 MMC/USB host 支持；不加载或 probe GMAC/STMMAC/DWMAC、MDIO/PHY/PCS。
- 有线千兆网口链路的后续依赖审查范围仅限 Ethernet MAC/GMAC、MDIO、PHY、PCS 及相关 pinctrl/clock/reset/regulator/DMA/interrupt；共享于 UART/SoC 启动的基础设施不得盲目关闭，必须按设备节点/依赖关系精确处理。
- Wi-Fi/无线网络、蓝牙及其控制器、驱动、固件、协议和用户空间组件永久排除，不进行依赖追踪或逐项引入；只在 clean-test DTB/镜像准入检查中确认相关节点、驱动、固件和用户空间内容未混入。
- USB 外接网卡与 USB/PCIe 网络适配器不属于项目 A；B1 保留板载 USB host/PHY0，但不启用 USB 网卡驱动。干净基线通过后，只围绕板载有线千兆 Ethernet 按单变量实验逐项加入最小依赖闭包，完成构建审计和目标硬件验证后再继续。
- B2、B3 只在相应网络组件已逐项放行后，按层次验证接口/link、静态地址、ARP、ICMP、TCP/UDP；不把多项组件、配置或测试捆绑为一次试验。
- 同一轮 B1—B3 尽量固定 Kernel、DTB、initramfs、BusyBox、工具版本和启动链。只有当前证据明确要求时才变更其中一项，并将变更作为独立试验。
- 不因完整发行版通常包含某组件，就提前加入它；不为追求“最小体积”而删除后续阶段明确需要、且不会干扰当前阶段的工具。

### 4.2 新系统从头构建、上游优先

- 不复刻 6.1.116 的用户空间、包版本或历史构建方法。
- 6.1.116 只作为已知正常行为参照和必要时的对照资产。
- 组件优先选对应项目当前维护的上游主线或正式稳定版；固定版本、commit/tag、工具链、配置、依赖和哈希。
- 不在同一轮同时滚动升级多个组件；完成一轮验证后再升级并回归。
- 上游已有标准能力时优先配置使用；只有明确缺口才考虑本地 glue/patch。补丁必须单独管理并记录来源、原因、影响和回退方式。

### 4.3 硬件目标单一化

唯一目标硬件为 Panther X2 / RK3566，不建立其他 SoC/板型兼容矩阵。硬件相关组件优先采用明确支持 RK3566 的 Rockchip 资料/代码及 Panther X2 板级资产；通用用户空间组件使用各自上游项目，不为单板 fork 通用工具。

必须保留或验证：
- UART2 串口控制台及跨启动阶段日志；
- U-Boot proper 在启动前读取 TF 上的启动文件；Linux B1 的 MMC 控制器驱动与 TF/eMMC 节点保持冻结基线状态，SDIO 节点禁用，Linux root 仍为 RAM initramfs；
- Panther X2 板载有线千兆以太网口（仅在 B1 干净基线通过后，按阶段引入并验证）；
- 原有硬件复位功能，不凭外观猜测 GPIO 或改变按键语义；
- RK809/PMIC 电源由启动固件完成必要初始化；B1 不为此引入非启动必需的 PMIC 用户空间或存储组件。

Wi-Fi/无线网络、蓝牙、USB/PCIe 网络适配器及其他非板载有线千兆网口网络设备全部排除，不列为项目 A 候选或后续任务。

### 4.4 RAM initramfs 优先

- 第一阶段根文件系统运行在 RAM。
- 不挂载 TF/eMMC 持久化文件系统作为根，不自动挂载，不写持久化日志。
- 主要证据经 UART 输出。
- `/init` 必须存在、可执行，并明确作为早期用户空间入口（例如 `rdinit=/init`）。
- 按需挂载 procfs、sysfs、devtmpfs、tmpfs。
- Linux block-layer RO 只能作为 Linux 启动后的软件层保护，不能保护 BootROM/SPL/BL31/U-Boot。

### 4.5 可复现构建和证据分级

固定源码仓库、tag/commit、下载地址、SHA-256、工具链、配置和依赖；保存 build manifest、文件清单、构建日志、产物摘要及必要 SBOM。严格区分：
- 静态检查通过；
- CI 构建成功；
- 产物结构/哈希审查通过；
- Panther X2 实机启动成功；
- 网络验收通过。

所有结论标记为：已验证、静态审计确认、待验证、推测/候选。新任务先回读仓库，不重复已完成测试。

## 5. 组件候选边界

### 5.1 Kernel 与 DTB

- 必须使用 Panther X2 专用 `rk3566-panther-x2.dtb`，不得用 E23/E25/ROCK 3C DTB 替代。
- Kernel、DTB、模块和必要固件必须来自匹配版本。
- 干净基线内核必须具备 ARM64、RK3566 SoC、initramfs/initrd、gzip、devtmpfs、UART2 console、必要时钟/pinctrl，并保留冻结 B1 artifact 中的 BLOCK/MMC/USB host/USB storage 与 MODULES；网络协议栈、Ethernet/GMAC、MDIO/PHY、无线/蓝牙仍不启用。TF 文件由 U-Boot 在 Linux 启动前读取，Linux root 为 RAM initramfs。
- 有线千兆以太网相关 Kconfig 必须建立分类清单，区分启动必需、共享依赖和 Ethernet 专用项。干净基线不编入网络栈及 Ethernet 驱动；后续只对板载 Ethernet 所需依赖闭包逐项审查、引入并记录配置差异。
- Wi-Fi/无线网络、蓝牙及其他非目标网络设备配置一律列入永久排除清单，不进入后续逐项引入计划。
- 目标系列固定为 Linux 6.18.y，不以 6.12 或 6.1 作为项目 A 构建目标。
- 首轮源码构建候选为 ophub/linux-6.18.y commit aee4e352a15d636cbc484f56819c6e59474dfd9f（Makefile 明确为 6.18.63）；这是精确源码输入候选，不等于 CI 构建或 Panther X2 实机验收通过。
- Ophub 6.18.64 预编译包已完成只读审计，其 config 含 CONFIG_NET=y、CONFIG_STMMAC_ETH=y、CONFIG_DWMAC_ROCKCHIP=y、CONFIG_PHYLIB=y、CONFIG_REALTEK_PHY=y，不能作为 B1 干净 Kernel。
- B1 不使用预编译 Image/DTB；必须从锁定源码自建 Kernel，并以独立 allnoconfig + 最小 fragment 生成最终 config。
- clean-test DTB 从同一源码 commit 的 Panther X2 DTS 派生；自动核验 Panther X2/RK3566 model/compatible、UART2 stdout-path，以及 GMAC/MDIO、MMC/SDIO、USB、Bluetooth UART 节点隔离状态。
- 最终 config 必须证明网络栈、Ethernet 驱动、无线/蓝牙、USB、MMC/block、模块和持久化文件系统均未启用；最终二进制与 DTB 需分别提供证据。
- 首轮源码候选只有在 CI 构建、artifact 审查和目标硬件启动前检查完成后，才可锁定为 B1 Kernel+DTB；TF 写入须核对目标介质身份并取得相应授权。

### 5.2 Initramfs 与 BusyBox

- 使用小型 gzip initramfs；静态 BusyBox 提供 ash 和最小命令集。
- 首轮 BusyBox 固定为 1.37.0，源码包 SHA-256 `3311dff32e746499f4df0d5df04d7eb396382d7e108bb9250e7b519b837043a4`；构建使用 allnoconfig + 明确 applet fragment，并在 QEMU 下核验 ARM64 静态二进制及实际 applet 清单。
- B1 只建立 `/init` 实际调用的 ash/sh/cat/dmesg/mkdir/mount/tail/uname 命令链接，不建立完整 applet 链接树；网络 applet 必须不存在。
- `/init` 短小、可读、可审计；只挂载 procfs/sysfs，不探测或挂载持久化存储。
- BusyBox 不是正式系统用来替代 Debian/Ubuntu 用户空间的决定。

### 5.3 板载有线千兆以太网工具按阶段引入（干净基线不预置）

干净基线不包含网络用户空间工具。项目 A 后续网络验证只针对 Panther X2 板载有线千兆以太网口。只有当必要内核网络子系统、板载 Ethernet MAC/GMAC 驱动及其依赖已分别通过前置验证后，才按单变量计划逐项引入 ip、ARP/ICMP、TCP/UDP 工具。Wi-Fi、蓝牙及其他网络设备永不纳入后续引入。不得为了避免重建镜像而把尚未验证的网络工具提前塞入干净基线；每次新增工具均记录版本、依赖、二进制属性和行为验证。

| 功能 | 镜像策略 | 启用/验收阶段 |
|---|---|---|
| 接口、链路、地址、路由 | 预置最小 `ip` 能力；先验证 BusyBox `ip`，缺功能再引入必要 iproute2 | B2，逐项启用 |
| ARP/ICMP | 预置最少可用工具或 BusyBox applet；必要时预置 `arping` | B2，分别验收 |
| 只读接口状态查询 | 初始不强制加入 ethtool；确有信息缺口再单独引入正式稳定版 | B2/B3 按需，单独验证 |
| TCP/UDP | 可预置 BusyBox nc 或经审查的轻量工具；不启动监听、不执行收发 | B3，TCP 与 UDP 分开验收 |
| DHCP/DNS | 不预置、不作为静态连通性前置条件 | B4 有明确需求时分别评估 |
| SSH/NetworkManager/systemd/udev | 不预置、不启动 | B4 有明确需求时逐项评估 |
| tcpdump | 初始不预置；优先由外部主机抓包，确有缺口再单独评估 | 条件触发 |

禁止因工具已预置而在 B1 提前执行 B2/B3 测试。工具缺失或功能不足时，先证明缺口，再单独改变组件集合；不得与内核、DTB、驱动或网络配置同时变更。

历史候选版本不自动构成当前锁版。每个工具在实施阶段重新核实上游稳定版本、依赖和构建选项。

### 5.4 构建与打包

- 使用独立手动触发 workflow `.github/workflows/build-panther-x2-b1-clean-ram.yml`，不覆盖完整 Armbian 构建流程。
- workflow 从锁定源码构建 Kernel、派生 clean-test DTB、构建静态 BusyBox 和 gzip initramfs；旧的预编译包/hybrid workflow 已禁用并仅留作历史记录。
- 6.18.63 在 CONFIG_NET=n 下的 kobject_uevent stub 需应用一项最小兼容补丁：无网络分支拒绝非空 skb、对空指针直接返回，不引用网络 skb 释放函数；该补丁不启用网络栈或修改 Ethernet 驱动，必须随构建输入和哈希一起审计。
- 产物仅包括 Kernel、DTB、initramfs/uInitrd、boot.scr、JP proper 参考文件、manifest、文件清单、SHA-256 和构建日志；不生成 raw/hybrid 磁盘镜像，不写 TF/eMMC。
- CI artifact 在审查前保持 PREPARE-ONLY；写入专用 TF 前核对介质身份、容量、挂载状态并取得相应授权。全面 eMMC WP/Rescue 研究已由用户明确取消为 B1 前置阻塞项；任何 eMMC 修改仍须另行授权。

## 6. 启动介质、Vendor 数据与安全边界

### 6.1 启动介质目标

当前测试使用已有 eMMC 前级 SPL + TF JP proper 路径；长期目标是正式系统从 eMMC 启动，TF 作为开发/救援介质。TF 能否实现 BootROM→SPL→proper 完整自包含，必须服从 RK3566 BootROM 规则和 Panther X2 板级硬件事实。已有证据显示普通 BootROM 启动优先级 eMMC 高于 SD；`SDMMC0_DET` 不是启动源选择脚；旧式 IDB card flag 或 Android BCB recovery 标记不能当作通用 TF 冷启动开关。

不得清除 eMMC IDB、改写 boot area/EXT_CSD、短接或拆焊来试验 TF 启动。若后续找到原厂 eMMC 隔离/启动选择硬件机制，再评估 TF 完整启动；若没有，明确接受硬件限制，不把未实现目标写成既定方案。

### 6.2 Vendor 数据原则

现有只读解析记录发现 eMMC Vendor Storage 中有 LAN_MAC 条目 ID=3、12 bytes，包含两个网口 MAC。Rockchip 参考实现将 Vendor Storage 放在 eMMC user area LBA 7168 起始的 4 份 64 KiB 副本；当前四份副本逐份有效性仍需只读核验。

长期 U-Boot 设计必须只读明确的 eMMC 权威 Vendor 数据，校验格式、版本、长度、校验和、MAC 合法性及顺序，通过标准 U-Boot 环境/FDT fixup 传给 Linux。读取失败明确报错，不随机生成并冒充板载 MAC；不自动修复、迁移或写回 Vendor Storage；仓库不公开真实 MAC 字节。

### 6.3 实验介质安全

- 8GB SU08G 是指定实验 TF，CID：`035344535530384780b16ad9b700c15f`，sectors：15,523,840。用户已授权清空该卡，但每次破坏性操作前仍须重新核对 CID、型号、容量、设备节点和挂载状态。
- 64GB SD64G 对照卡保持原样，不格式化、不分区、不写入。
- eMMC DF4032 保持只读，不擦除、不重分区、不替换 IDB，不修改 boot area、EXT_CSD、Vendor Storage 或原系统。
- 仅在用户逐次明确授权后，才执行写 TF、启动实验系统或硬件写保护设置。
- eMMC 芯片级 power-on write protect 的支持、覆盖范围和实际保护状态尚未完成验收；不得假设已启用。
- Linux `blockro` 不能替代 pre-Linux 写保护。

B1 写卡/启动放行前必须完成实际执行 eMMC SPL/前级资产身份核对、自动写入路径审计或经验证的硬件隔离保护、eMMC 各区域写入目标矩阵、异常/回退路径分析，并取得本次操作授权。任一项不清楚即停止。

## 7. 阶段总览（B0—B7）

| 阶段 | 名称 | 目标 | 当前状态 |
|---|---|---|---|
| B0 | 基线与安全前置审计 | 固定启动入口、Linux 资产候选、介质身份和必要安全边界 | 部分完成；全面 eMMC WP/Rescue 不再作为 B1 阻塞项 |
| B1 | 最小 RAM Linux 干净基线 | 进入 `/init`，UART shell 可交互；Linux 不启用网络、Ethernet、MMC/block、USB、无线/蓝牙和模块，根文件系统完全在 RAM | 构建流程已提交；CI/实机未验证 |
| B2 | 板载有线千兆网口分层验证 | 仅对板载 Ethernet 的内核网络基础、MAC、MDIO/PHY 依赖按单项引入；再验证 link、静态地址、ARP、同网段与网关 ICMP | 未开始 |
| B3 | 板载有线千兆网口 TCP/UDP 验证 | 仅通过板载有线千兆网口进行 TCP 与 UDP 双向端到端验证，分开测试且结果可重复 | 未开始 |
| B4 | 网络组件按需扩展 | 根据明确需求加入 DHCP/DNS/SSH 等 | 条件触发 |
| B5 | 长期 U-Boot 与启动架构评估 | 候选源码、配置、板级适配、安全和恢复比较 | B1—B3 后启动 |
| B6 | 最小正式用户空间与上游体系融合 | 从 RAM 验证环境逐层迁移到可维护 rootfs | 后续 |
| B7 | 长期运行能力与其他项目衔接 | 存储、温控、NPU/RKNN、容器、Immich 等独立评估 | 后续 |

## 8. 当前状态与下一步

### 已验证（有直接实机证据）
- Panther X2 曾通过现有 eMMC 前级 SPL 启动 JP-TvBox U-Boot proper。
- JP proper 曾从 TF ext4 分区加载 Kernel、DTB、uInitrd 并进入 Linux。
- BootROM source tag 的一次实机只读读取指向 eMMC；SPL 后续从 MMC2/TF 加载 proper。
- 设备为 RK3566、4GB LPDDR4；历史启动日志记录双 CS/rank 参数。
- SU08G 8GB TF 的 CID/name/sectors 已识别；已确认两个分区卸载。

### 静态审计确认
- eMMC Vendor Storage 存在 LAN_MAC ID=3、12-byte 双 MAC 项；真实 MAC 不公开。
- Rockchip 参考实现 Vendor Storage 起点为 eMMC user area LBA 7168，4 份 64 KiB 副本。
- 6.18.64 预编译包的实际 config 含 `CONFIG_NET=y`、`CONFIG_STMMAC_ETH=y`、`CONFIG_DWMAC_ROCKCHIP=y`、`CONFIG_PHYLIB=y`、`CONFIG_REALTEK_PHY=y`，不能作为 B1 干净 Kernel。
- 首轮 B1 源码候选为 6.18.63 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`；尚待 clean config/build/DTB/artifact 验证。
- Linux block-layer RO 与 pre-Linux 写保护属于不同保护层。

### B2-0 方向二：Linux 网络核心静态审计状态（2026-11-25）
- 原始范围内明确列出的 generic network-core 子项 §3～§24、§26 已完成四版本源码/Kconfig/已有配置静态审计；四版本矩阵、普通 DHCP/UDP TX 适用性与证据等级见方向二报告 §53。
- §54 完成报告内部一致性审校；§55 完成结项条件评估；用户于 2026-11-25 明确批准“证据边界明确的有条件结项”，正式结项记录见方向二报告 §56。
- **当前状态：方向二已结项（证据边界明确）。** 6.1.65/6.1.116 来源绑定、6.1.174 历史 config 缺口及运行时队列/特殊 skb 证据限制均按 §55.2 保留；不重复已完成 generic network-core 审计。
- 按 B2-0 原顺序进入方向三 STMMAC/DWMAC4/DMA 驱动核心静态审计。D3-1 platform probe/resource parsing 与 D3-2 MDIO/PHY attach 四版本静态审计均已结项；D3-2 确认黄金版本有、故障版本缺失的四次 PHYCR2/BMCR MDIO 写入差异，保留为待关联候选，不认定根因。D3-1 至 D3-4 已按静态源码范围结项。D3-3 确认黄金版本 DMA reset 前有 1500ms delay、实际故障源码缺失，reset poll interval 从 10ms 缩短至 0.5ms；DWMAC4 DMA/AXI/PBL/channel init 软件逻辑总体相同，硬件 addr64 运行时值保留未知。D3-4 确认 6.1.65 TSO 多 descriptor mapping 记录过早 unmap 风险、后续版本已修复；TX coalescing timer 默认值 1000→5000us，普通 DHCP 单 skb 不命中 TSO 条件分支。D3-5 RX descriptor/buffer/page-pool 四版本静态审计已结项：page-pool create/refill、DMA sync、普通 skb allocation failure 和 DWMAC4 RX OWN/status 未发现可解释普通 DHCP RX 丢失的无条件回归。D3-6 DMA API/coherency/IOMMU 四版本静态审计已结项：普通 streaming cache sync 四版本一致；GMAC1 无 dma-coherent/iommus，按 non-coherent direct DMA path；6.12 coherent prep 的 clean-only 变化不包含实际 6.1.174 故障源码，且有 ARM64 DMA API 设计理由；6.12 unaligned kmalloc bounce 条件不命中普通 DMA_TO_DEVICE。D3-7 STMMAC IRQ/NAPI/watchdog/recovery 四版本静态审计已结项：DMA status RI/TI/TBU/FBE/TPS 处理、NAPI schedule gate、timeout/global reset 与 per-channel recovery 顺序未发现普通 DHCP 的无条件阻断回归。D3-8 四版本总矩阵与一致性审校已完成。**方向三 D3-1～D3-8 静态技术审计已于 2026-11-25 按“证据边界明确的有条件结项”正式归档**，详见 `PANTHER-X2-B2-0-DIRECTION-3-CLOSEOUT-20261125.md`。未验证的源码 provenance、历史 config 与运行时证据边界继续保留，不重复已完成审计。按 B2-0 原顺序推进方向四 Rockchip GMAC glue / CCF / CRU / clock / reset（原组件方向 B2-3）。已完成四版本 GMAC clocks enable 主路径、CRU mux/gate/reset、CCF/PLL、probe/setup/power handoff 与 RGMII callback 首轮核对；识别出 bulk/逐项 enable 与错误检查、5ms/100–200µs 等待、RGMII GRF 写入顺序差异；补齐 HCLK_USB/PCLK_USB 两项 critical flag 的四版本差异，并区分 HCLK_USB 不在 GMAC1 parent chain、PCLK_USB critical 经 CCF parent recursion 保持与 GMAC1 共用的 ACLK_USB 父链；若 ACLK_USB 实际选择 GPLL 且当时 GPLL enable reference 为 0，PCLK_USB critical parent recursion 可能触发后期 GPLL callback；历史 parent/reference/时序未验证；HCLK_USB 不在 GMAC1 父链。regulator/runtime-PM 错误传播弱点为四版本共有项。方向四已完成与方向二 generic network-core、方向三 STMMAC/DWMAC4/DMA 的跨层一致性审校：两组 delay 分属不同调用层；STMMAC pclk/pclk_mac 不等同于 CRU PCLK_GMAC1/ACLK_GMAC1；未发现跨方向结论冲突。**方向四（原组件方向 B2-3）已完成既定静态审计范围，并于 2026-11-25 按“证据边界明确的有条件结项”正式归档**，详见 `PANTHER-X2-B2-0-DIRECTION-4-ROCKCHIP-GMAC-GLUE-CCF-CRU-AUDIT-PROGRESS-20261125.md`。补齐内容包括四版本 RGMII speed callback rate mapping、powerdown/suspend/resume 适用性、最终总矩阵及方向二/三跨层一致性。主要版本差异为 bulk→逐项 clock 获取/enable 与错误检查减弱、5ms→100–200µs settle、RGMII GRF 写入顺序反转、HCLK_USB/PCLK_USB critical flags 与后期 GPLL callback；这些均为源码差异或条件性候选，不是已证实 TX 根因。GMAC1 专属 CRU mux/gate/reset mapping、Panther DTS RGMII 输入配置及 speed-rate mapping 未发现确定性故障回归；regulator/runtime-PM 错误传播是四版本共同弱点。历史 clock enable/clk_set_rate 返回值、ACLK_USB 实际 parent/GPLL reference、GRF/PHY 波形和电源状态仍未验证。**方向五（原组件方向 B2-4）MDIO/PHYLIB/PHYLINK/RTL8211F 已于 2026-11-25 开始只读静态审计，尚未结项**，首轮四版本 Realtek PHY driver、paged MDIO API、PHYLIB 状态机、PHYLINK RGMII mode 与 6.18.63 目标 PHY driver 差异见 `PANTHER-X2-B2-0-DIRECTION-5-MDIO-PHYLIB-PHYLINK-RTL8211F-AUDIT-PROGRESS-20261125.md`。重点保留：历史四版本普通 RTL8211F 初始化主路径基本一致；6.18.63 新增 PHY-mode EEE bit5 清除、默认 config_init 不再无条件 soft reset、speed status 改读 MII_RESV2，以及 suspend/resume 新逻辑。以上均为静态源码差异，不证明运行时 PHY 状态或 TX 根因。方向五已完成 15 份既有 PHY 专题报告交叉审校、PHYCR2 0x1801 完整位域与执行顺序边界澄清、PHYLIB autoneg/status/start/stop 及 PHYLINK connect/disconnect/MLO_AN_PHY/link callback 覆盖，并形成四版本差异矩阵；关键更正是 Realtek config_init 局部主路径相近不代表完整 PHY 初始化序列相同，6.1.65/116 的 STMMAC 前置 workaround 与 6.1.174/6.12 缺失差异必须保留。6.18.63 的 bit5 单 bit EEE 清除不能等同恢复 0x1801。方向五原定静态审计范围已全部覆盖，已形成四版本差异矩阵、PHYCR2 0x1801 完整位域/执行顺序边界、mac_requires_rxc/RXC_ALWAYS_ON 适用性、候选优先级及证据等级评估；建议按“证据边界明确的有条件结项”归档，**用户已批准按“证据边界明确的有条件结项”归档**。运行时 PHYCR2/MDIO 读回、reset retention 与 RXC/CLKOUT 波形仍未验证；不因此授权设备访问。B2.1 未启动。 主要待关联候选为黄金版本的四次 PHY MDIO workaround 写入及 DMA reset 前 1500ms delay（故障源码缺失），以及 MDC CSR clock source 变化；均缺少现场 PHY/clock/reset 证据，不认定根因。方向四已按证据边界明确的有条件结项归档；方向五正在进行只读静态审计，尚未结项；B2.1 仍未启动。

### 尚未验证
- B1 clean Kernel/DTB/BusyBox/initramfs workflow 能否成功构建；
- clean Kernel/DTB/initramfs 组合能否在 Panther X2 启动；
- B2/B3 静态网络与 TCP/UDP 连通性；
- eMMC 芯片级写保护能力和完整覆盖；
- JP proper 新系统重复启动稳定性；
- 长期 U-Boot 候选完整板级适配。

**当前优先事项：** 复核 B1 PREPARE-ONLY artifact、SU08G 目标身份和 U-Boot 启动地址，按用户已授权的混合启动链完成 B1 RAM Linux 启动验收。全面 eMMC WP/Rescue 研究不再作为前置阻塞项；不擅自写 eMMC，任何 eMMC 修改均须另行明确授权。

## 9. 关联文档与维护

- [项目 A 分阶段实施计划](PANTHER-X2-PROJECT-A-IMPLEMENTATION-PLAN-20261121.md)
- [B1 最小 RAM 启动与 eMMC 安全关口审计](PANTHER-X2-MINIMAL-RAM-BOOT-PLAN-AND-EMMC-SAFETY-GATE-20261121.md)
- [P1 initramfs 启动链静态审计](PANTHER-X2-P1-INITRAMFS-BOOT-CHAIN-AUDIT-PROGRESS-20261120.md)
- [P2 上游用户空间组件审计](PANTHER-X2-P2-UPSTREAM-USERSPACE-COMPONENT-AUDIT-20261120.md)
- [P2 启动架构与 eMMC Vendor 数据审计](PANTHER-X2-P2-BOOT-ARCHITECTURE-AND-EMMC-VENDOR-DATA-REVIEW-20261120.md)
- [U-Boot 候选研究](PANTHER-X2-UBOOT-CANDIDATE-RESEARCH-20261117.md)
- [U-Boot 启动日志与混合链证据](PANTHER-X2-UBOOT-BOOTLOG-DELTA-AND-MIXED-CHAIN-20261118.md)

关联资产目录：
- JP-TvBox U-Boot：`docs/research-assets/bootloader/panther-x2/JP-TvBox-U-Boot/`
- Panther X2 原版 U-Boot：`docs/research-assets/bootloader/panther-x2/ophub-original/`
- 最小 initramfs：`scripts/panther-x2-minimal-initramfs/`
- 最小 RAM boot workflow：`.github/workflows/build-panther-x2-minimal-ram-boot.yml`（状态以当前文件和 Actions 实际结果为准）

## 10. 变更记录

| 日期 | 变更 |
|---|---|
| 2026-11-21 | 建立项目 A 统一名称和唯一权威总路线；明确项目边界、JP proper 测试基线、最小 RAM 启动与静态网络顺序、组件原则、U-Boot 长期评估、安全门和证据分级。 |
| 2026-11-21 | 强化单变量试验纪律；明确组件预置与启用分离、失败即停和证据记录。 |
| 2026-11-22 | 修订项目 A 总目标：B1 必须先建立不含未经验证网络变量的干净基线，GMAC 及其他可能影响网络行为的组件均须隔离；基线通过后按单变量逐项引入。此决定优先于此前允许预置网络工具/驱动的表述。 |
| 2026-11-22 | 项目 A 网络范围收敛为 Panther X2 板载有线千兆以太网口；Wi-Fi/无线网络、蓝牙及其全部相关组件永久排除，不审计、不构建、不测试、不列入后续引入。USB/PCIe 外接网卡亦排除。 |


## 11. 单变量、可归因的试验纪律（2026-11-21 修订）

本节是项目 A 的强制执行约束，优先于本文及旧报告中与之冲突的“每阶段增加组件”或“先纯启动、后重建网络镜像”等旧表述。核心原则：**步子小一点，风险可控。**

### 11.1 干净基线与网络组件隔离（强制前置门）

- B1 第一阶段构建纯 RAM 启动基线：Kernel 网络栈、Ethernet/GMAC/MDIO/PHY 驱动、MMC/block、USB、无线/蓝牙和模块全部关闭；不预置网络用户空间工具、固件或服务。
- Kernel 最终 `.config` 必须证明网络协议栈与 Ethernet/PHY 专用代码未编入；DTB 反编译与结构检查证明 GMAC/MDIO/PHY、SDIO/Wi-Fi 节点禁用，TF/eMMC、USB host/PHY0 与 UART1/UART2 保持冻结状态，Bluetooth 子节点移除；不得用仅禁用 DTB 节点冒充驱动代码已移除。
- Linux B1 只保留 UART2 console、SoC 时钟/pinctrl 和 initramfs 必需支持；不得为了隔离网络而误关闭 UART/SoC 启动依赖。TF 只由 U-Boot 在 Linux 启动前读取，Linux 不启用任何 MMC/block 设备。
- 干净基线通过后，才按组件清单逐项引入网络子系统、设备驱动及最小依赖闭包、用户空间工具。每次只改变一个组件/最小依赖闭包，失败即停并回到最近已验证基线。
- DHCP、DNS、SSH、NetworkManager、systemd、udev、Docker、NPU/RKNN、GPU、Immich、数据库和存储服务继续排除，除非后续有独立需求与批准。

### 11.2 单次试验只改变一个变量

每次试验必须事先写明唯一目标、固定条件、唯一变量、预期结果和停止条件。不得在同一次试验中同时更换 Kernel/DTB/驱动、增加组件、修改网络配置或改变启动链。若必须变更多个项目，拆分为多个独立试验，每次只推进一个变化。

### 11.3 分层推进与失败即停

按启动与设备识别、接口/link、二层 ARP、静态 IPv4/路由、ICMP、TCP、UDP 的边界逐层验证。上一层未通过，不进入下一层；失败先确定故障边界并分析已有证据，不以叠加组件或多项配置“试试看”。

### 11.4 每次试验的记录要求

记录试验编号、目标、基线版本与哈希、硬件/介质身份、固定条件、唯一变量、操作前后状态、完整命令、退出码、UART/kernel 日志、两端收发证据、结果、证据等级、停止原因及唯一建议的下一步。任何结论必须能追溯到本次实际输入与原始证据。

### 11.5 无效试验判定

若一次试验同时改变多个变量，或缺少足够记录以区分变量影响，则该试验不能作为可靠的故障定位证据；应先恢复或重新建立已知基线，再设计单变量验证。不得把相关性直接写成根因。



## 12. 2026-11-22 优先级修订：先建立 U-Boot 网络基准

用户明确调整项目 A 当前优先级：历史版本已证明 Linux 可以启动，当前最重要的未知项是 U-Boot 能否独立打通板载有线千兆网口。**先在当前运行的 U-Boot 会话中完成网络基准实测，再继续 B1 clean RAM Linux；不再要求 B1 通过后才允许 U-Boot 网络验证。** 本修订覆盖第 2 节原先的先后顺序，但不取消 B1 的隔离价值。

新顺序：U-Boot 只读识别 Ethernet/MDIO/PHY → 确认 link → DHCP → ping LAN 网关 → ping 已知外部 IP；随后 B1 无网络 RAM Linux；再到 B2 单变量引入 Linux 网络组件；最后 B3 分开验证 TCP/UDP。

用户已明确授权当前 U-Boot 会话的板载有线网口初始化、DHCP 和基本连通性实测。授权不包含重启、换 U-Boot/SPL、启动新镜像、写 TF/eMMC、持久化环境修改或 MII/MDIO 寄存器写入。禁止 save/saveenv/fatwrite/tftpflash/tftpput/download/fastboot/rockusb/ums、任何存储写入及 boot/source/reset。DHCP help 显示 DHCP/TFTP 组合命令，必须先审计 autoload=no 是否能阻止 TFTP 自动下载；确认前不执行 DHCP。

现场初步证据：help dhcp、help mii、help mdio 已核对；mdio list 实际输出 ethernet@fe010000:，证明一个 MDIO bus 已注册，但 PHY、link、DHCP、IP 连通尚未验证。完整过程见 [U-Boot 网络基准实测记录](PANTHER-X2-UBOOT-NETWORK-BASELINE-20261122.md)。

本修订仅改变验证优先级，不恢复项目 B 的 GMAC/MDIO/PHY 根因专项调查；范围仍仅限板载有线千兆网口。未来 TF 写入须重新核对目标卡身份并取得相应授权；任何 eMMC 写入/修改须另行说明并取得明确授权。全面 eMMC WP/Rescue 研究不再作为 B1/B2 的通用阻塞项。

## 13. 新增 U0：U-Boot proper 启动完成后的恢复检查点

在当前 U-Boot 网络基准测试前，正式建立 U0（U-Boot post-startup baseline）：当前 proper 已启动并停留在 => 提示符、尚未执行 DHCP/网络连通性测试的状态。当前只完成帮助、环境变量、MII/MDIO 枚举查询；没有 DHCP、下载、存储写入、环境修改或新增测试组件。具体快照见 U-Boot 网络基准实测记录 PANTHER-X2-UBOOT-NETWORK-BASELINE-20261122.md 的 U0 节。

U-Boot 网络测试完成后，必须先恢复临时环境变量和测试产生的临时网络参数，核对启动链、U-Boot proper、提示符及身份变量未改变，再宣布回到 U0。不得把 DHCP 后的环境状态直接带入 B1。无法在不重启/不写存储的条件下恢复的内部运行时状态要如实记录；不允许为了清理而擅自 reset/reboot。U0 回归核对通过后，才继续 B1 clean RAM Linux。

## 14. Linux 首次启动前的 U-Boot 交接强制阶段门

项目 A 正式进入 Linux 前，必须先完成 `PANTHER-X2-UBOOT-LINUX-HANDOFF-INVENTORY-20261122.md` 中所有适用信息项的发送端核查。未核实项不得留空带过；须明确归类为已核实、已核实不适用、Linux重新初始化、有意缺省/已知限制或未核实。存在未核实项、地址冲突、镜像身份不明、最终FDT/bootargs未冻结时，不允许启动Linux。

通过该门后签署 `PRE-HANDOFF READY`，归档同一启动链的固件身份、Kernel/DTB/initramfs哈希与地址长度、最终FDT副本及哈希、bootargs、内存布局、固件接口、硬件资源责任归属和UART证据。首次进入Linux后，再执行独立的 `POST-HANDOFF VERIFIED` 接收端核验。不能在Linux启动前声称Linux已正确接收。

当前U0与U-Boot网络测试完成后的清理/回归要求仍然有效；完成U0回归后，继续交接审计，不得直接跳过阶段门进入Linux。


## 15. 2026-11-22 网络验证策略纠偏：以 6.1.116 正向对照和双端报文为依据

用户指出：若项目 A 仍然依赖源码对照和猜测参数，可能重演项目 B 未能最终定位故障的教训。自本节起，项目 A 的网络验证方法以实机可重复实验、逐层输入/输出证据和双端报文为主，源码/Kconfig/设备树分析只用于确定最小依赖和参数来源，不作为网络成功的替代证明。具体方案见 [分层网络验证方案](PANTHER-X2-NETWORK-LAYERED-VALIDATION-PLAN-20261122.md)。

### 15.1 6.1.116 正向控制

仓库既有 6.1.116 记录确认：Panther X2 的 eth0 / fe010000.ethernet 使用 rk_gmac-dwmac，PHY 为 RTL8211F（PHY ID 0x001cc916），RGMII，曾验证 1000Mbps Full Duplex；用户确认 DHCP 获得 LAN IPv4，ping hEX 和 iMac 均 0% 丢包，错误/丢弃计数为 0。原始脱敏网络采集文本、内核配置、dmesg、运行时 FDT 和磁盘 DTB 已归档。该结果是 Linux 正向控制，禁止重复采集/重复跑已完成的泛化网络测试。

原版 U-Boot 曾输出 `Net: No ethernet found.`，而后续 Linux 6.1.116 能独立初始化网卡并正常通信。这支持 U-Boot 不枚举/不初始化网卡不必然阻止 Linux 自行初始化。历史前级 SPL/proper 二进制身份未完全闭环，因此不得称为与当前混合启动链同条件对照。

### 15.2 当前 JP proper 的 DHCP 异常及证据边界

2026-11-22 用户在 `autoload=no` 已读回确认的情况下执行 `dhcp`，首先出现 `EQOS_DMA_MODE_SWR stuck`，随后发生 AArch64 Data Abort 并停在 `Please RESET the board`。没有 DHCP 成功结果、DHCP 报文往返、TFTP 下载或存储写入证据。该结果只证明本次 U-Boot 网络初始化/命令路径在 EQOS DMA 软件复位等待阶段附近异常退出；不能判定 PHY/GMAC 硬件损坏、DHCP 服务器故障或 Linux 网络必然受影响。禁止重试 DHCP，不恢复 U-Boot GMAC 根因专项。

异常后实体 Reset 未恢复；断电重启恢复 U-Boot proper。重启后重新核对：proper 版本与原基线一致；ethaddr 不变；ethact/ethprime/autoload 及 ipaddr/serverip/gatewayip/netmask/bootfile 均未定义；bootcmd/bootdelay/distro_bootcmd/boot_targets 与 PXE/DHCP 自动启动入口已读取。当前 U0 为“身份和环境快照部分恢复”，尚未重核 MDIO/MII 设备枚举，不宣布完整 U0 回归。bootdelay=0 且 boot_targets 包含 pxe/dhcp，后续启动必须先运行已验证的 UART 自动 Ctrl-C 脚本，再上电；不能人工抢按。

### 15.3 对 Linux 独立初始化的含义

6.1.116 正向对照表明 Linux 曾在原版 U-Boot 不枚举 Ethernet 的情况下自行初始化并正常通信；因此 U-Boot 网络功能不是 Linux 网络可用的必要条件。当前 JP proper 的 DMA 异常与原版 U-Boot 的“未枚举网卡”不是同一现象。断电重启会重新启动硬件/启动链，冷启动后 Linux 成功只能证明该启动组合下 Linux 能独立初始化，不能证明 U-Boot DMA 异常后同一启动周期内的硬件残留状态无影响。项目 A 不为证明这一点重试崩溃路径。

### 15.4 B1/B2/B3 实际网络验证方法

- B1：纯 RAM、无网络基线，只验证启动、UART、内存和 BusyBox/initramfs；不预置网络工具/服务。
- B2：依据目标源码 Kconfig/Makefile 实际依赖，逐个引入最小依赖闭包；从网络核心、Ethernet MAC/stmmac-Rockchip、MDIO/PHYLIB/目标 PHY、板级 Panther X2 DTB资源，到 Link、静态 IPv4、ARP、ICMP，逐层推进。每层未通过不进入下一层。
- B3：TCP、UDP分别验证双向 payload。
- 参数必须有 Panther X2 板级 DTB、6.1.116 正向基线、目标驱动资源和实机日志来源；不得从 ROCK3C FDT 猜参数。
- 每个网络测试均需 Panther X2 端、LAN 对端和返回方向的证据；驱动 probe、carrier、TX/RX计数增长不能单独作为成功判据。ARP/ICMP/TCP/UDP 的报文到达/响应/接收要分别证实。
- DHCP、DNS等高层服务推迟到静态 IPv4、ARP、ICMP验证通过后。

### 15.5 阶段顺序与当前门槛

当前 JP proper U-Boot DHCP 测试因异常挂起，不再阻挡或替代 Linux 分层网络验证；但 Linux 首次启动仍必须先通过第14节 PRE-HANDOFF READY。先完成本轮异常和重启后快照归档、6.1.116正向对照整理及交接发送端审计，再启动 B1。B1通过后再进入 B2/B3，不提前启用网络组件。


### 15.6 B1 启动脚本与 TF 旧版本隔离（2026-11-22）

静态审查发现旧 `boot.cmd` 在加载失败时调用 `reset`，已从仓库版移除；但此前实机检查记录中的 TF `boot.scr` 仍为旧版本，不能因 Git 提交而视为已更新。当前不得执行旧 TF `boot.scr`。新 artifact 必须重新构建、审查、哈希锁定；写入专用 TF 前必须重新核对介质身份并取得单独授权。不得写 eMMC；若确需修改 eMMC，另行说明风险和恢复方式并取得明确授权。

旧 U-Boot 会话记录的 Kernel/FDT/initramfs 地址在 DHCP异常后断电重启，尚未绑定当前会话；旧 TF Kernel/uInitrd 的文件身份哈希也未闭环。因此 PRE-HANDOFF READY 仍未通过。B1 首次启动保持暂停，先完成新 artifact 与当前启动地址/内存布局审计。


## 16. 2026-11-22 6.18.y 网络配置不得作为正确基线：正向对照与故障归因策略

用户明确提醒：如果项目 A 直接沿用 Ophub 现有 6.18.y 的完整配置，Panther X2 网络很可能仍然不通；这也是启动项目 A 的原因。该提醒作为**风险前提和审计约束**记录，不将“6.18.y 必然故障”升级为已完成的根因结论；当前尚无一份在同一启动链、同一硬件条件下完成的 6.18.y 实机端到端失败报告。

### 16.1 禁止把 Ophub 6.18.y 当作正确答案

- Ophub 6.18.y 的 Kernel config、Panther X2 DTB、DTS、驱动和 patch 集只能作为待审计对象，不是可直接复用的已验证配置。
- CONFIG_STMMAC_ETH=y、CONFIG_DWMAC_ROCKCHIP=y、CONFIG_PHYLIB=y、CONFIG_REALTEK_PHY=y 或成功 probe/识别 PHY/Link Up 均不构成网络正确性证明。
- 不允许因 6.1.116 成功就把其全部旧配置、补丁或参数原样复制到 6.18.y；也不允许因 Ophub 6.18.y 是当前发行配置就默认它正确。
- 6.1.116 是行为正向基线；Ophub 6.18.y 是风险审计对象；Panther X2 原始板级 DTS/原厂资料用于确认板级连接。三类证据不可互相替代。
- SoC/板级硬件参数必须来自 Panther X2 专用 DTS、历史成功运行时 FDT、磁盘 DTB和有来源的实测，不得从 ROCK3C 等其他 RK3566 板级配置推断。

### 16.2 新增审计的核心问题

审计不以“找一套看起来正确的配置”为目标，而要确定 6.18.y 里**第一个与已知正常行为发生实质分歧的边界**。依次检查：

1. **资产身份：** 目标 6.18.y 的确切源码 commit、实际发布包、Image、最终 .config、Panther X2 DTB、patch 集和构建日志能否一一对应。Release asset 未下载、哈希未闭环的版本不得作为实测对象。
2. **板级设备树：** 历史 6.1.116 running FDT 与磁盘 DTB差异；6.18 Panther X2 DTB与之的结构差异；只比较目标相关节点和属性，不将全树差异误当故障。
3. **内核配置与依赖：** STMMAC/DWMAC Rockchip、PHYLIB/Realtek、phylink、DMA、clock/reset/pinctrl/regulator、网络核心及相关 Kconfig 依赖的 built-in/module/disabled 状态；配置存在不等于运行时路径正确。
4. **驱动行为变化：** 对照确切版本的 dwmac-rk.c、stmmac_main.c、stmmac_platform.c、stmmac_mdio.c、DWMAC4 DMA/descriptor、realtek.c 及相关 Rockchip clock/reset/GRF 代码；只把命中 Panther X2 实际 RGMII/RTL8211F/fe010000 路径的差异列为高优先级。
5. **初始化时序与硬件状态：** probe、MDIO PHY attach、PHY reset/power、RGMII clock/delay、DMA reset、DMA ring、MAC enable、link-up 回调和接口 open 的实际先后关系；不凭单条日志推断整个链条。
6. **真实报文边界：** 只有在 B1/B2 准入后，才能通过分层实机试验判断报文从协议栈、DMA descriptor、MAC、RGMII、PHY、网线、交换机到对端，以及响应返回的第一个失败边界。TX 统计、tcpdump 本机可见、carrier、DHCP timeout均不能单独定位物理边界。

### 16.3 6.1.116 正向基线的使用方式

6.1.116 只作为“相同 Panther X2 曾实现过何种行为”的参照：
- 固定其历史 Image/DTB/running-FDT/config/dmesg 与网络实测证据；
- 把可观察行为转化为 B2 的分层验收预期；
- 逐项比较目标 6.18 的实现与正向基线，找出候选差异；
- 每个候选差异必须说明它是否进入当前 Panther X2 实际执行路径，以及怎样通过单变量实验验证；
- 不复制未证明必要的历史补丁、驱动、配置或用户空间组件。

### 16.4 B1/B2 实施原则

- B1 仍是无网络的纯 RAM 启动基线。可按最新路线预置后续验证需要的最小工具，但 B1 不启用网络栈、接口、地址/路由，不发送网络流量。
- B2 从已通过的 B1 镜像出发，逐个加入网络协议核心、板载 GMAC 驱动与最小共享依赖、MDIO/PHY、目标 DTB 节点；每轮只有一个明确变量或一个源码/Kconfig 证明不可再拆的最小依赖闭包。
- B2 先验证接口和 PHY/link，再用静态 IPv4、ARP、ICMP建立可观测边界；不以 DHCP 作为首个网络测试。
- B3 单独验证 TCP 与 UDP双向 payload；不能以 ping、link up 或计数器增长替代。
- 失败后停在第一个失败边界，保留全部原始日志与两端抓包，回到最近通过检查点；禁止同时改 DTB delay、reset、clock、DMA 参数或叠加 workaround。
- 任何 workaround 只能在根因证据形成后，作为单独假设、单独 patch、单独试验；不得先加补丁再把结果当成根因证明。

### 16.5 本轮结论状态

- **已确认：** 6.1.116 Panther X2 有线网络曾端到端正常；项目 B 已有多个版本网络异常的历史证据；Ophub 6.18.y 的现有配置尚未通过 Panther X2 B2/B3 端到端验收。
- **用户提供的强风险判断：** 直接照搬 Ophub 6.18.y 配置，大概率无法打通网络。作为本项目的审计前提，不改写成已证实的具体故障根因。
- **未确认：** 6.18.y 究竟是哪一项板级 DT 属性、Kconfig、驱动代码、patch/config 组合、初始化顺序或硬件交接状态导致网络失败。
- **执行要求：** 先完成 6.1.116 正向基线与候选 6.18 发布资产的静态差异矩阵，再按 PRE-HANDOFF 安全门启动 B1，之后才允许 B2 的单变量实机归因。不得将 Ophub 6.18.y 原样配置直接作为 B2 终态。

### 16.6 变更记录

| 日期 | 变更 |
|---|---|
| 2026-11-22 | 将 Ophub 6.18.y 明确列为待审计对象而非正确基线；以 6.1.116 实机正向行为作为对照，要求定位 6.18.y 首个失败边界，禁止照搬整套配置、盲目复制旧参数或先叠加 workaround。 |


## 17. 2026-11-22 基线优先级修订：原始 6.1.65 是首要黄金基线

用户指出：当前机器运行的 6.1.116 是经过多个版本升级后形成的环境，不能将其视为原始出厂/首次安装软件状态；网上另找一台运行 6.1.116 的 Panther X2，也不能替代用户自己保存的原始刷机包。该判断成立，项目 A 的基线优先级据此修订。

### 17.1 基线层级

1. **第一黄金基线：用户持有的原始 6.1.65 完整 Armbian IMG。** 这是本机最早刷机软件的直接原件，也是后续重建软件来源和原始行为的首要参照。镜像 SHA256：`0326e757a72182b5e60b112000ceef808bcb3a2bfd954448bbb6c9b16eb6f3ea`；gzip 内部 IMG 名 `Armbian_24.2.0_rockchip_panther-x2_jammy_6.1.65_server_2023.12.07.img`；解压长度 2,969,567,232 bytes。用户称其为原始刷机包，并已确认当年采用 RKDevTool Boot + System 流程安装到 eMMC。
2. **第二黄金基线：用户设备当前保存的 6.1.116 相关原始归档与实机记录。** 它证明同一台物理设备在后期某个状态下曾实现端到端网络正常，但经历多个版本升级，可能包含 kernel、modules、DTB、rootfs、boot config、U-Boot/SPL 的历史变化。不得把它称为原始系统状态，也不得默认它与 6.1.65 的启动链相同。
3. **第三类参考：网络上其他设备的 6.1.116 或 Ophub 6.18.y 发布资产。** 只作为外部源码/配置/行为比较样本，不可替代用户原件或本机实测。

### 17.2 原始 6.1.65 目前已闭环的事实

- 原始压缩镜像本体 SHA256 和 gzip 内部 IMG 名、时间、大小已由用户 iMac 只读核验；gzip 完整性通过。
- 原始镜像 GPT 和 BOOT ext4 分区结构已读取。
- BOOT 内含 `Image`、`vmlinuz-6.1.65-ophub`、`uInitrd`、`uInitrd-6.1.65-ophub`、Panther X2 专用 `rk3566-panther-x2.dtb`、`armbianEnv.txt`、`boot.cmd`、`boot.scr`。
- `armbianEnv.txt` 的 `fdtfile` 指向 `rockchip/rk3566-panther-x2.dtb`；`boot.scr` legacy header 与 CRC 通过，payload 与 `boot.cmd` 正文一致。
- 原始 Panther X2 Linux DTB 根节点声明 `model = "Panther X2"`、`compatible = "panther,x2", "rockchip,rk3566"`；GMAC1 节点 `fe010000` 启用，RGMII、clock input、TX/RX delay `0x30/0x10`、PHY 地址0、GMAC1 M0 pinctrl、外部 125MHz 时钟设计及 PHY 供电/reset 引用均已静态解析。
- 已有 6.1.65 原始 DTB 与 6.1.116 正常基线的 GMAC 专项交叉核对：两者的 GMAC 主节点语义、M0 pinmux、电气 drive/pull 配置和 125MHz clock-parent 设计高度一致。当前没有证据支持先替换 Panther X2 GMAC DTB。
- 原始镜像内偏移 `0x800000` 处的 FIT 默认配置包含 Radxa E25 / RK3568 的 U-Boot FDT payload；此对象是 FIT 中 U-Boot proper 所用 FDT，不是 Linux 启动脚本实际指定的 Panther X2 Linux DTB。两者不可混为一谈。

### 17.3 仍未闭环的原始来源链

- 尚未找到用户 6.1.65 IMG 的可验证公开原始下载 URL/发布页/发布者 checksum。公开可见的同项目相邻版本为 6.1.74，不可冒充 6.1.65 原件。
- `lintao1890/panther-x2-armbian` 是 Ophub fork/衍生项目，README 说明 kernel 更新机制接入 `ophub/kernel`；但不能据此证明 2023-12-07 的具体 6.1.65 Image、U-Boot、SPL 都由某个 Ophub commit 原样构建。
- 原始镜像 rootfs 中 `/lib/modules/6.1.65-ophub`、`modules.dep`、`modules.builtin`、内核 IKCONFIG/外置 config 尚未完整索引，Image/modules/config 对应关系未闭环。
- 原始 FIT 默认配置中的 U-Boot FDT 身份已知，但当年 RKDevTool Boot 栏实际选择的 Loader 文件无法回忆；现存三个 Loader 候选不能仅凭名称/DDR 字符串推定哪一个曾刷入。用户已确认 RKDevTool Boot + System 流程，但 Loader 精确身份、写入地址/介质和当年完整刷写配置仍未知。
- 当前 eMMC 在本次研究中曾进行过实验性 IDB 替换；当前 U-Boot 版本和 control FDT 不能自动代表 6.1.65 原始启动链。

### 17.4 项目 A 的研究顺序调整

1. 先完整恢复原始 6.1.65 镜像内部所有可验证来源：BOOT 文件、Kernel Image、DTB、initramfs、rootfs、modules、config、network userspace、FIT/Loader 元数据；建立文件哈希与版本对应关系。
2. 追踪 `lintao1890/panther-x2-armbian` 在 2023-12-07 前后的源码、workflow、构建脚本、release/Actions、依赖仓库和 `armbian-update` 版本；对 kernel 二进制来源必须追到确切 commit/build inputs，否则明确标为 unknown。
3. 查明原始 6.1.65 rootfs 中网络管理方案和服务配置，判断原始网络行为依赖哪些 userspace 服务/配置；不能将 6.1.116 后期系统中的 NetworkManager/netplan/interfaces 等状态倒推到原始系统。
4. 对照 6.1.65 原始内核源码/配置与当前候选 6.18.y，先做静态差异和依赖矩阵；6.1.116 只用于同一硬件曾正常工作的补充行为参照。
5. 只有在原始资产身份和 PRE-HANDOFF 安全门闭环后，才考虑恢复原始 6.1.65 软件栈进行实机复测。当前不因“黄金基线”定义而自动授权重刷 eMMC。
6. B1/B2 的最终实验仍遵循最小 RAM 系统、逐层单变量与双端抓包；原始 6.1.65 是软件/板级来源和正向行为的主要参照，不意味着把旧系统整体复制为项目 A 最终镜像。

### 17.5 证据标签

- **已确认：** 用户持有的 6.1.65 IMG 是其明确指定的最早原始刷机包；镜像本体哈希、BOOT 分区、启动配置和 Panther X2 Linux DTB 的关键属性已读取。
- **已确认：** 用户当前机器的 6.1.116 是后期升级状态；它不能单独代表首次安装状态。
- **已确认：** 6.1.65 与 6.1.116 的 GMAC DTB 核心配置高度一致；目前不把 GMAC DTB 当作首要故障差异。
- **未确认：** 原始镜像官方发布 URL/checksum、确切 build commit、原始 Loader 身份、rootfs modules/config/network service 完整清单、原始 eMMC 最终启动链。
- **强制约束：** 后续报告、实验矩阵和结论中，6.1.65 原始镜像列为第一黄金基线；6.1.116 标注为同机后期正常运行参照；外部 6.1.116 标注为第三方样本。

### 17.6 变更记录

| 日期 | 变更 |
|---|---|
| 2026-11-22 | 根据用户指出的版本升级历史，正式将用户原始 6.1.65 完整镜像设为第一黄金基线；将本机 6.1.116 降为后期同机正常参照；将网络上其他 6.1.116 降为外部样本。 |


## 18. 2026-11-22 原始 6.1.65 来源链阶段性闭环

原始 6.1.65 的来源追踪取得进展，详见 `PANTHER-X2-ORIGINAL-SOFTWARE-IMAGE-PROVENANCE-20261120.md` 第26—27节。

- 用户原始 IMG 的构建元数据指向 `ophub/kernel`、`kernel_stable`、`stable`，Panther X2 model_database 将内核 family/tag 设为通用 `6.1.y`，不是 `rk35xx` 专用内核包线。
- 2023-12-07 前最近的 Panther X2 Armbian fork 源码候选为 `31b1b96f258a6d66ecaf8a719145860b533100f6`；它的 workflow 先以 Armbian build 的 `odroidn2` Jammy 基础镜像构建，再调用 Ophub Rebuild action 生成 Panther X2 镜像。
- 对应 kernel source 的强候选为 `unifreq/linux-6.1.y` commit `4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`（2023-12-03，up to 6.1.65）。同一时间窗口没有发现 stmmac/DWMAC Panther X2 专用新改动。
- 当时可见的通用 `config-6.1` 模板标记 6.1.63；2023-12-08 才更新为 6.1.66。模板包含 STMMAC、DWMAC_ROCKCHIP、PHYLIB、REALTEK_PHY 等 built-in 选项，但原始 6.1.65 最终 `.config` 尚未直接抽取，不能将模板等同最终配置。
- Panther X2 的专用 DTS 在候选源码快照中存在，GMAC1 fe010000/RGMII/PHY0/125MHz/pinctrl/reset/delay 配置与已核验原始 DTB一致。
- 公开 Armbian Panther X2 archive 目前只见 6.1.50；同项目公开 Release 只见 2024-01-22 的 6.1.74。均不是用户 6.1.65 原件。尚未找到 6.1.65 同哈希公开副本、Actions run 或官方 checksum。
- Rebuild workflow 的 Armbian build、Ophub action、U-Boot、firmware 多处引用浮动 `main`，所以仅凭项目 commit 仍无法完整复现当日所有构建输入；U-Boot/Loader 精确身份仍未知。

**当前基线判断：** 6.1.65 已有较强的源码/配置/板级 DTS 候选来源链，但 Image 二进制与具体构建 commit/config 尚未实现密码学级绑定。它仍是项目 A 第一黄金基线；6.1.116 只作后期同机正向行为参照。

**下一步：** 从用户原始 IMG 本体直接提取 `config-6.1.65-ophub`、modules 清单、`System.map`、rootfs 网络服务/配置文件与 U-Boot 文件 hash；并审计 `f16bd...` 到 `4428...` 之间 stmmac/Rockchip clock/reset/PHY 的实际差异。未完成前不启动 Linux、不刷写介质。


## 19. 2026-11-24 原版 6.1.65 TF 启动有线网络实机基线

2026-11-24 用户在 Panther X2 上实际启动原版 Armbian 6.1.65（TF rootfs，日志显示 /boot 位于 eMMC），完成 eth0 驱动/链路、DHCP IPv4、hEX 网关 ICMP、外部 IPv4 ICMP 和 DNS 解析验证。完整现场数据与证据边界见：

- `docs/reports/2026-11/PANTHER-X2-6.1.65-ORIGINAL-TF-BOOT-ETHERNET-BASELINE-20261124.md`

**重要边界：** 这是原版 6.1.65 完整 Armbian 系统的实机正向基线，不是 B1 最小 RAM Linux 的测试结果。B1 当时仍处于打包构建阶段；B1 的构建、artifact 审计、目标硬件启动及后续网络验收均须独立完成。不得把本次原版系统测试转记为 B1/B2/B3 通过。


## 2026-11-25 B2-0 最终决策阶段：第一轮版本与组件恢复建议

方向一至方向五的静态审计均已按各自证据边界完成归档，用户已批准方向五有条件结项。现进入 B2-0 最后阶段：版本决策与组件恢复顺序整合。第一轮建议与详细证据见 PANTHER-X2-B2-0-VERSION-AND-COMPONENT-RECOVERY-DECISION-PROGRESS-20261125.md。

第一轮建议：
- 目标内核系列继续保持 Linux 6.18.y；当前 B1 精确源码候选 6.18.63（ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f）作为 B1 与首轮后续网络验证的连续基线候选，但不是已知网络正常版本，也不等于网络版本已最终冻结。
- 6.1.65、6.1.116 继续作为两条黄金行为参照；6.1.174、6.12.81 作为故障对照。不得整套回退到 6.1.116 或将历史源码候选伪装成二进制精确来源。
- 不直接回移 PHYCR2=0x1801、DMA reset 前 1500ms、clock enable/settle、RGMII GRF 写入顺序或 MDC CSR source 补丁；这些只保留为候选，必须有单变量证据才能讨论改动。
- B1 通过后，建议按网络核心 → 缺失的共享 SoC provider → PHY 电源 provider → MDIO/PHY → STMMAC/DWMAC4 → Rockchip glue → 单独恢复 GMAC1 DTB 节点 → 最小只读 ip 工具的顺序，逐项审查和引入。
- 首轮优先 built-in，避免模块装载顺序成为额外变量；具体 Kconfig/Makefile 依赖必须按 6.18.63 精确源码核对。REALTEK_PHY、ETHTOOL_NETLINK 与 RK809 PMIC provider 等不能漏项或假定自动 select。
- 所有网络组件实机引入均以 B1 完整通过和另行授权为前置条件；不把全面 eMMC WP/Rescue 研究作为阻塞项，任何 eMMC 修改仍须另行明确授权。

**阶段状态：** B2-0 决策第一轮建议已归档，尚待逐项审议和最终冻结。B1 当前状态不因本决策而改变；B2.1 未启动。本阶段不访问设备、不构建、不安装、不修改系统/驱动/DTB/Kconfig/网络配置、不读写寄存器、不写 TF/eMMC。


## 2026-11-25 B2-1 实施计划归档

B2-0 方向一至五静态审计及第一轮版本/组件决策已形成归档。B2-1 实施计划已单独建立：`PANTHER-X2-B2-1-IMPLEMENTATION-PLAN-20261125.md`。该计划把 6.18.63 连续基线候选与 R0–R8 组件恢复顺序转化为实施卡、精确依赖核对要求、唯一变量、静态/构建/实机验收、停止回退规则和进入原计划 B2.1 的最终放行清单。

**状态边界：** B2-1 计划文档已建立，尚待用户审阅冻结；B1 尚未完整通过；R0–R8 未执行；原计划 B2.1 未启动。本次仅更新仓库文档，不访问设备、不运行构建、不写 TF/eMMC、不修改系统、驱动、DTB、Kconfig 或网络配置。任何后续实机动作均须满足计划中的阶段门并取得逐次授权。


### 2026-11-25 B2-1 网络验收原则修订

用户指出历史完整安装的 6.18.63/6.18.64 系统仍然网络不通，故仅配置启用、编译成功、驱动 probe、PHY attach 或 carrier 均不得作为网络通过。B2-1 计划已修订：R1–R6 仅标记组件准备通过；R8 最小测试工具提前到 R7 前准备；R7 恢复 Panther GMAC1/MDIO/PHY 后必须执行真实数据面验收，逐层证明 PHY link/速率双工、双向 MAC TX/RX（Panther 与对端计数器/日志相互印证）、ARP、同网段双向 ICMP、hEX 网关双向 ICMP、已知外部 IP 路由及按范围要求的 TCP/UDP 双向 payload。任何组件/补丁/DTB 变更后，使用同一端点和参数完整 A/B 复测；失败即停留当前层，按双端证据定位，再只修改一个组件。MAC/PHY loopback 只作经授权的边界诊断，不替代真实线侧通信。

本次只更新实施计划、报告索引和路线图；没有访问 Panther X2、构建、写卡、修改系统或启动网络实测。

### 2026-11-25 B2-1 TX-first 验收原则修订

用户明确要求网络组件不得一次性全部加入。首项网络实测应在最小必要网络组件集合下，验证 Panther X2 发出的特定 Ethernet 广播帧能否被局域网对端真实接收；未通过不得引入更高层组件。B2-1 已据此修订为 TX-first、one-component-at-a-time：首轮不配置 IPv4，不依赖 DHCP/DNS/ARP/ICMP/路由；通过最小 AF_PACKET/SOCK_RAW 发送程序发送自定义 EtherType（计划采用实验 EtherType 0x88B5）广播帧，携带项目标识、序列号、长度和校验字段，由 iMac/局域网对端抓包逐帧核对。明确核验 CONFIG_PACKET；INET/IPv4 延后到 TX-PASS 后单独引入。TX-PASS 必须以对端实际捕获、帧内容准确、多轮重复、两端计数器与驱动统计相互印证为依据；probe、link up 或 Panther TX counter 增长均不足以通过。TX 通过后再按 RX、ARP、IPv4、ICMP、路由、TCP、UDP、DHCP、DNS 顺序逐层放行，每次只增加一个组件/最小依赖闭包，且 TX 广播测试作为后续回归项。

本次仅修订计划、索引和路线图，没有访问设备、构建、写卡、修改系统或启动网络实测。


## 2026-11-26 R1 first Panther X2 runtime boot — shell reached, initramfs applet defect remains

R1 hybrid PREPARE-ONLY image was written by the user to the dedicated 8GB SU08G TF card and booted on Panther X2. This is the first target-hardware runtime result for the R1 image; it is not an Ethernet test.

**Verified from UART log:**
- Existing eMMC SPL → TF JP-TvBox U-Boot proper → TF Kernel/DTB/uInitrd handoff completed.
- Linux 6.18.63 reached execution of `/init`; Panther X2 model, four CPUs and approximately 4GiB RAM were recognized.
- RAM initramfs became root and BusyBox v1.37.0 ash reached an interactive prompt.
- No persistent filesystem mount or storage write is evidenced in the reviewed log.

**Defect:** `/init` invokes `printf`, but the R1 packaging workflow did not create the BusyBox `printf` applet link. Runtime output repeatedly reported `printf: not found`; initialization diagnostics are incomplete. This is a packaging applet omission, not a kernel boot failure.

**Minimal source correction:** commit `4efd7c7e56abfbc43a8309b4d797cd4cc5c40891` adds `printf` to the R1 BusyBox applet allowlist and validates the extracted `bin/printf -> busybox` link. Kernel, DTB, U-Boot, bootargs, load addresses, image geometry and `/init` source are unchanged. CI repackaging and a subsequent runtime confirmation are pending.

**Not verified:** complete `/init` diagnostics; any Ethernet TX/RX or network connectivity. GMAC1/MDIO/PHY remain disabled in R1 by design. Deferred USB/MMC/PMIC/power-domain probe messages remain recorded observations, not declared fatal without further evidence.

**Safety:** only the authorized SU08G TF was used. SN64G and eMMC were not written. No further storage write or eMMC change is authorized by this record. Detailed evidence: `PANTHER-X2-B2-1-R1-INITRAMFS-DEFECT-CORRECTION-20261126.md`.


## 2026-11-26 R1 printf correction — CI package verification passed

GitHub Actions run `45739520034`, job `139640803045` (`package-r1`), completed successfully; all 11 substantive steps passed. The log directly confirms that BusyBox lists `printf`, the initramfs packaging creates its applet link, and the extracted `bin/printf -> busybox` check succeeds. Final image payload/hash checks and gzip integrity/decompression checks also passed.

Artifact `panther-x2-r1-hybrid-PREPARE-ONLY`, ID `15079994261`, ZIP SHA256 `9b0f4d4310dad56b866934b0b46832079ae6e6a02073d376351ae8fab3d7852b`; raw image SHA256 `e6744be80273f1cb0a6a40b4d6ed46e82361751a359305d538d7578b1892ec44`.

**Status:** applet correction and CI package validation are verified. The second Panther X2 runtime boot is still pending; full `/init` completion is not yet verified. No Ethernet test is implied because GMAC1/MDIO/PHY remain disabled in R1. See detailed report `PANTHER-X2-B2-1-R1-INITRAMFS-DEFECT-CORRECTION-20261126.md`.


## 2026-11-26 R1 corrected runtime and network-core acceptance — PASS

The corrected R1 image has now completed the second Panther X2 target-hardware boot after the BusyBox printf packaging fix. The UART evidence and runtime checks are consolidated in [R1 initramfs correction and runtime acceptance report](PANTHER-X2-B2-1-R1-INITRAMFS-DEFECT-CORRECTION-20261126.md).

**Verified in the running R1 system:**
- Linux 6.18.63+ boots and reaches the interactive R1 BusyBox ash shell; the earlier printf: not found defect is absent.
- RAM-backed rootfs is active; procfs and sysfs are mounted; no persistent filesystem mount is shown.
- /proc/net/dev is readable and lists only lo.
- /sys/class/net contains only the lo virtual interface.
- /proc/net/packet is readable; the PF_PACKET table is empty because no packet socket was opened during this check.
- dmesg reports NET: Registered PF_PACKET protocol family.

**R1 status: PASS — network-core runtime preparation only.** The generic network core and PF_PACKET family registration are present at runtime, and the hardware isolation boundary is consistent with the image: GMAC1/MDIO/PHY remain disabled and no physical Ethernet interface appears. This does **not** verify AF_PACKET socket creation/send or physical Ethernet TX/RX.

The initial inspection's echo: not found messages were caused by the optional BusyBox echo applet link not being present; the follow-up invoked /bin/busybox echo directly and completed all remaining checks. No R1 rebuild is required for this optional diagnostic applet.

**Stage boundary:** R1 is closed. Continue with R2 strictly in the existing R0–R8 order, after reviewing the R2 detailed implementation/acceptance materials. Do not jump to R3 or R7, do not restore GMAC/MDIO/PHY in R1, and do not repeat R1 writing/boot checks. R7 remains the first physical TX-first stage after R2–R6 are independently passed.

The test used the authorized SU08G TF. SN64G and eMMC were not written. No persistent mount is evidenced. No additional storage write or eMMC modification is authorized by this record.


## 2026-11-26 R1 AF_PACKET software API supplement — build preparation

Following the R1 runtime acceptance, the user confirmed the rule that each stage must complete every test that is feasible within that stage; only genuinely unavailable tests may be deferred with an explicit earliest verification stage.

The existing R1 runtime record proved PF_PACKET family registration, but did not create an AF_PACKET socket. A narrow static AArch64 userspace probe has therefore been added:
- `scripts/panther-x2-b2-1/af-packet-probe.c`
- `.github/workflows/build-panther-x2-b2-1-r1-af-packet-probe.yml`
- [R1 AF_PACKET software probe plan](PANTHER-X2-B2-1-R1-AF-PACKET-SOFTWARE-PROBE-PLAN-20261126.md)

The probe separately records AF_PACKET/SOCK_RAW and SOCK_DGRAM socket creation, binds to the existing `lo` interface, attempts raw/datagram sends, and checks for software packet receive observation. It reads the interface index from sysfs rather than opening an AF_INET control socket, preserving R1's `CONFIG_INET=n` boundary. The workflow performs a static AArch64 build, ELF checks and a QEMU non-network self-test only; it does not perform AF_PACKET syscalls under QEMU.

**Current status:** source and build workflow are committed; CI execution/result and target runtime tests remain pending. No AF_PACKET API result is yet claimed. Loopback results, when obtained, will be software-only evidence and will not establish physical Ethernet TX. Physical TX remains unavailable until R7.

**Authorization boundary:** this approval covers repository source, workflow and build-only CI. It does not authorize rebuilding/repackaging the R1 initramfs or TF image, writing SU08G/SN64G/eMMC, or accessing Panther X2. Those steps require separate approval after the static probe artifact is built and reviewed.


### 2026-11-26 R1 AF_PACKET probe source audit corrections

Before treating the probe as build-ready, source review removed a stale `ifreq` block left behind by the sysfs ifindex conversion and changed the test flow so failure of one socket-creation attempt does not suppress independent checks of the other packet-socket types. Current source contains no `AF_INET` control socket and no `struct ifreq` reference. Corrections: `337be3b`, `668e524`.

The detailed probe plan now records these source-audit findings. Actions build status remains unconfirmed; no static build or QEMU self-test PASS is claimed yet. No Panther X2 access, initramfs repackaging, TF write, or eMMC write has occurred.


### 2026-11-26 R1 AF_PACKET dedicated probe image — PREPARE-ONLY PASS

The dedicated probe image preparation has passed CI and independent artifact checks. New repository files:
- `scripts/panther-x2-r1/init-af-packet-probe`
- `.github/workflows/package-panther-x2-r1-af-packet-probe.yml`
- Detailed result: [R1 AF_PACKET software probe plan and test report](PANTHER-X2-B2-1-R1-AF-PACKET-SOFTWARE-PROBE-PLAN-20261126.md)

Successful package workflow: [45745957844](https://github.com/njosd/panther-x2-armbian/actions/runs/45745957844), job `139661965868`. Artifact `panther-x2-r1-af-packet-probe-TF-IMAGE-ETCHER-READY-PREPARE-ONLY`, ID `15082669519`.

Etcher-ready image: `panther-x2-r1-af-packet-probe-PREPARE-ONLY.img.gz`
- Compressed SHA256: `d36f4e74c0c8255f9704aeb5419d96a4bdff35a6ae075b73ca9e409485a1a5a4`
- Decompressed raw 2GiB image SHA256: `6067388ae22c812f280f303fe9906de42d3db07187059311da66fa4b9abe4cde`
- Dedicated uInitrd SHA256: `a00eafa55d06ea65409c0f3ba26018b8a93cd5e75d84c7ee1ca6e50cc65be051`
- Artifact ZIP SHA256: `92e439d9734e3730beb13415652b17af9cf2db0667365b103f35fa527dabca1b`

The image reuses the frozen R1 kernel, DTB, U-Boot proper, bootargs, load addresses and 2GiB GPT/PANTHER_BOOT layout. Only the R1 RAM initramfs and init script are specialized to run the static AF_PACKET probe against `lo` before presenting the shell. GMAC1/MDIO/PHY remain disabled.

The artifact was downloaded and independently checked: ZIP digest matches GitHub metadata, gzip integrity passes, and decompressed image SHA256 matches the CI raw-image hash.

**Stage status:** build and image preparation PASS; Panther runtime AF_PACKET API checks remain pending. This artifact is PREPARE-ONLY. Flashing and booting it on the dedicated SU08G TF require separate explicit user authorization. SN64G and eMMC are excluded; no physical storage was written during this work. The existing R1 image remains the rollback baseline.


## 2026-11-26 R1 AF_PACKET runtime supplement — loopback initially DOWN; corrected retest image prepared

The user booted the first dedicated R1 AF_PACKET probe image on the authorized SU08G TF. AF_PACKET SOCK_RAW (two sockets) and SOCK_DGRAM creation all succeeded; all three sockets bound to lo. Both sendto() attempts returned ENETDOWN and no packet was received. The subsequent read-only check of /sys/class/net/lo/flags returned 0x8: IFF_LOOPBACK set, IFF_UP absent. Thus the first send failure is explained by lo being administratively down; this was not evidence of an AF_PACKET implementation failure. The initial poll output omitted revents, so it cannot establish the exact poll readiness/error condition.

The probe source was corrected in commit 0e6c590cdc27ddd43d819c4d11e4163fad262133 to query interface flags through the AF_PACKET socket, temporarily set only IFF_UP when needed, report the resulting flags and poll revents, and restore the original flags before normal exit. No AF_INET, IP address, route, network service, GMAC1, MDIO or PHY was introduced.

- Static AArch64 build passed: [Actions 45747785913](https://github.com/njosd/panther-x2-armbian/actions/runs/45747785913), artifact ID 15084530876; binary SHA256 d74ad0a1012e1f345cab5ee3901872c800f872d4b57b023fe84ac91f6b617b3e.
- Corrected Etcher PREPARE-ONLY package passed: [Actions 45748363770](https://github.com/njosd/panther-x2-armbian/actions/runs/45748363770), artifact ID 15084507127; ZIP SHA256 b77a6ed8df90f72218c3fabc8b22419af91d937cadf8197da1cab95f0bc98a7b.
- Etcher image SHA256 f7a3c6f21d9150af062b3dc7229a42bc4d7ba2cf83267fc984836a18036da821; decompressed 2GiB raw image SHA256 beac3df7e770dbcb39d4e22995bafbaebfd38317222e387e5a3ee497a7f40d22; uInitrd SHA256 f18503eee87bdb9d65e6b2b64604490a43465e94fac17f243cf3a55f793f4cbd.

Detailed test and artifact record: [PANTHER-X2-B2-1-R1-AF-PACKET-SOFTWARE-PROBE-PLAN-20261126.md](PANTHER-X2-B2-1-R1-AF-PACKET-SOFTWARE-PROBE-PLAN-20261126.md).

**Current boundary:** corrected image is PREPARE-ONLY and has not been written or booted. Previous authorization for the earlier image does not authorize replacing it. A new write requires explicit confirmation and is limited to SU08G; SN64G and eMMC remain excluded. R1 AF_PACKET send/receive acceptance remains pending the corrected target-runtime retest. Physical Ethernet TX remains unavailable in R1 and is still first tested at R7.


### 2026-11-26 R1 AF_PACKET probe root cause and source correction

The corrected R1 runtime probe had confirmed socket creation and bind, but RAW/DGRAM sends returned `ENETDOWN` and RX poll reported `POLLERR`, despite `lo` subsequently showing `IFF_UP`. A read-only audit against upstream Linux v6.18 `net/packet/af_packet.c` identified the probe-order defect: it bound packet sockets while `lo` was DOWN. `packet_do_bind()` records `sk_err=ENETDOWN`; the later `NETDEV_UP` notifier re-registers the hook but does not clear that error.

The probe source now saves the original flags, raises and confirms `lo` UP, and only then binds RAW/RX/DGRAM sockets. The DGRAM bind errno reporting was also corrected. Source commits: `ccdeca7b5e2e2a5ff0068e432a05804a9db9a8c3` and `78f425ebf149e1aae91b0fc9046681c707cfdb7b`.

Build-only CI run [45750270491](https://github.com/njosd/panther-x2-armbian/actions/runs/45750270491) passed the static AArch64 build and QEMU non-network self-test for the bind-order correction. Final-source build run [45750286867](https://github.com/njosd/panther-x2-armbian/actions/runs/45750286867) completed successfully: strict static AArch64 build, ELF/static-link checks and QEMU non-network self-test all passed; artifact ID `15085490793` (ZIP SHA256 `7256cf71be84e6a43660cbd5f387041d212988436cd482d2be8db581acd651f7`). The packaging workflow default probe run ID was updated to this run in commit `2b4b8448b7849dbbf74acba0840bd6e0cdd1919b`; image packaging still requires manual workflow dispatch. The corrected source has not yet been rerun on Panther X2; no new image has been packaged or written. This R1 loopback software probe does not establish physical Ethernet TX/RX. Detailed source audit: [R1 AF_PACKET probe report](PANTHER-X2-B2-1-R1-AF-PACKET-SOFTWARE-PROBE-PLAN-20261126.md).


## 2026-11-26 全阶段黄金基线与默认配置验收强制规则（新增，优先适用于后续执行）

### 既有研究复用优先（2026-11-26 强制工作顺序）

- 每个阶段启动时，必须先从仓库提取本阶段相关的 B2-0 方向审计、专题报告、四版本矩阵、决策报告、既有测试记录及其引用的原始证据；不得直接重新开展已经结项的源码/配置差异研究。
- 先制作“已有结论—来源文件/章节—证据等级—本阶段用途”索引，明确哪些结论可直接复用、哪些有适用条件、哪些只是候选/推测、哪些仍有明确证据缺口。
- 再将阶段功能需求逐项映射到已有报告，只有发现未覆盖路径、原始证据不足、当前 6.18 版本/构建身份变化，或此前结论与新证据冲突时，才开展定点补充审计。
- 不重复已归档的四版本源码对比、Kconfig/Makefile 依赖闭合、TX/RX/PHY/clock/DMA 专题；需要引用时直接引用报告及章节，保留原结论的证据边界和限制。
- 每份阶段报告必须列出“复用的既有报告/章节”与“本轮新增审计项”两栏；若没有新增审计，应明确写明本轮仅复核/复用，不得把复述包装成新研究。
- 本规则与各阶段黄金基线验收门同时执行：先复用已归档的 6.1.65/6.1.116/6.18 差异证据，再验证当前 6.18 默认实现的阶段功能。

本节是项目 A 所有 R 阶段的统一验收规则；与旧段落存在状态或表述冲突时，以本节及最新阶段记录为准。

### 黄金基线层级

- **第一黄金基线：原版 Linux 6.1.65。** 用户原始 Armbian 6.1.65 已在 Panther X2 实机验证板载 Ethernet 驱动、RTL8211F、1Gbps Full、DHCP IPv4、网关/外部 IPv4 连通及 DNS 解析成功。它是每阶段功能目标和相关组件差异审计的首要参照。
- **第二黄金行为参照：Linux 6.1.116。** 用于补充同机历史正常行为及已有配置/源码证据，不取代 6.1.65 第一黄金基线。
- 6.1.174、6.12.81 等已知异常版本仅作故障对照，不作为功能正确性基准。

### 默认配置优先与最小改动

- 每阶段首先审计当前锁定的 Linux 6.18 源码、最终 `.config`、Kconfig/Makefile 依赖、built-in/module 对象及相关 DT/驱动实现，并与黄金基线中同一功能路径的可证实信息对照。
- **6.18 默认配置和默认实现是首选起点。** 不要求配置项、组件版本、依赖结构或实现方式与 6.1.65 相同；升级、重构、符号变化均可接受，但必须说明差异及其证据。
- 不为追求配置一致而机械回移旧配置、旧驱动或历史 workaround。只有当前阶段的功能验证失败，且差异证据指向具体变量时，才允许提出最小、单变量修正。
- 每次改动前后保留 config/source/object/DTB 差异和功能结果；若 6.18 默认实现通过本阶段功能验收，则保留默认实现，不做无必要改动。

### 每阶段强制放行门

1. **黄金基线对照：** 对本阶段涉及的功能路径，列出 6.1.65、必要时 6.1.116 与当前 6.18 的可核实差异。缺少原始配置/源码证据时明确标为未知，不得推断相同或不同。
2. **默认配置审计：** 记录 6.18 最终配置、依赖闭包、构建对象和实际采用的实现；不能以 fragment、Kconfig default 或 `select` 代替最终 `.config`。
3. **实际功能验证：** 使用本阶段安全且边界明确的运行时/功能测试验证默认实现。静态审计、CI 构建、注册/绑定和下游间接证据分别标记，不互相替代。
4. **差异处置：** 通过则接受 6.18 默认实现；失败则回到黄金基线针对性定位，单次只改变一个变量。无法安全验证的项目标记 BLOCKED，并记录最早可验证阶段。
5. **归档与放行：** 黄金基线对照、默认配置审计、本阶段功能证据、限制和回退点均归档后，才可 PASS 并进入下一阶段。存在未解决的本阶段必需功能缺口时，不放行。

### 当前执行状态（2026-11-26）

- R1 AF_PACKET 软件 API 与 loopback outgoing 观察已实机通过；不证明物理 Ethernet TX/RX。
- **R2 已 PASS（按源码复核收窄证据范围）。** 复用现有 R1 最终镜像，只读确认 `rockchip-pinctrl` 绑定、必需的 main-GRF SYSCON lookup 成功、GPIO0–GPIO4 五个 bank 绑定且五个 32-line gpiochip 注册；`rockchip,pmu` 在 pinctrl probe 中是 optional lookup，其返回值未被立即检查，故 PMUGRF regmap 成功与否不由 R2 PASS 证明。6.1.65 Golden 与 6.18.63 provider/关键依赖配置对照均为 y。没有写 GPIO、操作 reset/电源或重建刷写。
- **R3.1 I2C0 controller/adapter、R3.2 RK809 身份读取与 R3.7 状态寄存器只读观察均 PASS-RUNTIME。** 专用 RAM-only initramfs 在 Panther X2 实机运行；RK809@0x20 身份寄存器实测 `0xED=0x80`、`0xEE=0x94`、ID `0x8094`，符合 Linux masked ID 规则。R3.7 对全位 RO 的 `PMIC_SYS_STS(0xF0)` 与 `PMIC_OFF_SOURCE(0xF6)` 各执行一次 I2C_RDWR 只读事务，均 ioctl rc=2、errno=0，实测原始值分别为 `0xC2`、`0x00`。SU08G 仅替换专用 uInitrd，旧 R3.2 uInitrd 备份与哈希核验通过；SN64G/eMMC 未涉及。未扫描总线、未写 PMIC 数据寄存器、未绑定驱动、未调用 regulator API。状态寄存器不提供 rail 电压遥测，不能证明 SWITCH_REG1 或 PHY 供电能力。MFD/regmap 与 regulator probe 存在 PMIC 写入/rail 配置副作用，R3.3–R3.5 BLOCKED；R3.6 PHY supply consumer 最早在 R7-A 验证。R3 整体仍 HOLD/BLOCKED，不放行 R4。
- GMAC1/MDIO1/RTL8211F 在 R3 期间继续 disabled；不执行 PMIC 写入、regulator 开关/电压切换、电源循环、网络发送或镜像重建。

### 全阶段强制执行：6.1.65 黄金基线逐项对照（2026-11-26 补充）

用户再次明确要求：后续每一个阶段、每一项硬件验证，都必须同步对照 Panther X2 已实机正常工作的 Linux 6.1.65 第一黄金基线；不能只在阶段总结时笼统提及，也不能只审计 6.18 单边。

具体执行规则：

1. 每个硬件子项建立 6.1.65 / 6.18 对照记录，至少覆盖 DTS 节点及属性、compatible/match、Kconfig 最终值、驱动源码版本与关键调用路径、built-in/module 对象、probe 顺序与依赖、寄存器初始化/写入、运行时绑定状态、实测功能结果。
2. 对当前阶段所需的硬件行为，明确记录 6.1.65 实际如何完成、6.18 当前如何实现、两者差异，以及差异是否可能解释 6.18 行为。6.1.65 的实机成功是功能行为基准，但不能自动证明某个 6.18 寄存器映射或初始化写入正确。
3. 特别对 R3：逐项比较 RK809/RK808 PMIC compatible 与 variant 识别、I2C regmap、IRQ 数量/bit mapping、status/mask/ack 寄存器、pre-init 表、MFD 子设备、regulator descriptors/constraints、IO-domain consumer 依赖与实际 probe 结果。对 Linux 6.18 把 RK809 复用 RK817 24-bit IRQ layout 的疑点，必须先核实 6.1.65 使用的旧驱动是否采用相同映射、是否有 Rockchip BSP 修订，以及黄金基线启动日志/配置能证明到哪一步。
4. 对后续 R4–R8，同样按功能链比较 clock/reset、GMAC、MDIO、PHY 电源/复位/时钟、RGMII delay 与 pinctrl、DMA/descriptor/IRQ、TX ring/queue、DMA cache/coherency、MAC/PHY link、TX frame 实际对端捕获。不得因某版本名称相同就假定驱动实现相同。
5. 如果 6.1.65 证据不足，标记 UNKNOWN 并提出最小只读补证；不得重复已完成的黄金基线审计，也不得擅自访问/写入 SN64G 黄金介质。复用已归档的 6.1.65 审计报告、源码快照、DTB/config 和实测日志。
6. 每个阶段报告必须有明确的“6.1.65 黄金基线对照”小节；没有该小节及证据对照，不得宣布该硬件子项 PASS 或放行下一阶段。

本规则适用于 R3 及所有后续网络硬件和软件发送阶段，优先级高于临时对话中的局部执行建议。


## 2026-11-26 G0–G10 硬件准入与 ABCD-TX 验证计划

新增执行文件：
- `PANTHER-X2-G0-G10-HARDWARE-ACTIVATION-AND-ABCD-TX-PLAN-20261126.md`：规定 G0 只读准入、G1–G10 硬件/网络分层激活顺序、每门停止条件及 ABCD 同帧 TX 证据要求。
- `PANTHER-X2-G0-1-PROVIDER-CONSUMER-DEPENDENCY-MATRIX-20261126.md`：归并 R2–R6 既有 provider/consumer 证据，避免重复审计。

当前状态：G0.1 第一轮依赖矩阵已归档；G0 尚未完成，不放行硬件激活。下一项唯一任务为 G0.2：只读复核 RK809 MFD/regulator 的 pre-init、IRQ、生命周期与 regulator constraint 自动写入副作用，形成寄存器访问/副作用白名单。不得启用驱动或访问设备。

**ABCD 定义：** A=用户态 AF_PACKET 提交；B=网络核心 skb；C=STMMAC ndo_start_xmit/stmmac_xmit；D=DMA mapping。必须关联同一测试帧的 sequence、length 与 payload hash；D 之后继续记录 descriptor/OWN、completion/reclaim，并以独立对端逐帧捕获作为物理 TX 决定性证据。没有目标 netdev/open/DMA 前置条件的阶段只记录 NOT EXECUTABLE，不伪造测试结果；每隔一至两阶段复核可执行性，一旦条件满足即优先单帧测试。测试帧采用实验 EtherType 0x88B5、ABCD 标识和序列号，不依赖 IPv4/ARP/DHCP/DNS。

本次只同步计划和既有证据矩阵；没有访问 Panther、启动设备、写入存储、修改内核/DTB/PMIC/网络配置或执行发送测试。


### G0 阶段进度更新（2026-11-26）

- G0.1 provider/consumer 依赖矩阵第一轮已归档：`PANTHER-X2-G0-1-PROVIDER-CONSUMER-DEPENDENCY-MATRIX-20261126.md`。
- G0.2 RK809 MFD/regulator 副作用静态审计已归档：`PANTHER-X2-G0-2-RK809-MFD-REGULATOR-SIDE-EFFECTS-20261126.md`。当前 stock MFD/regulator 路径 NO-GO；MFD 的 IRQ ACK/pre-init 写入和 regulator 全量注册/约束/late cleanup 风险未解决，允许写入白名单为空。不是硬件 FAIL，也不是 6.18 网络功能 FAIL。
- 下一项唯一任务：G0.3，只读归并 IO-domain supplier/deferred-probe 证据和 bank/rail mapping；不启用 MFD/regulator、不写 GRF、不启动设备。


### G0.3 阶段进度更新（2026-11-26）

G0.3 静态拓扑和写入路径已归档：`PANTHER-X2-G0-3-IODOMAIN-SUPPLIER-AND-GMAC1-VCCIO5-MAPPING-20261126.md`。关键结果是 Panther GMAC1 M0 使用 GPIO3 pin bank，Rockchip RK3568 硬件设计指南标注 GMAC1 M0 属于 VCCIO5；DTS 中 `vccio5-supply` 与 GMAC1 `phy-supply` 均指向 `vcc_3v3`（RK809 SWITCH_REG1）。IO-domain 成功 probe 会写 PMU GRF VSEL0/VSEL1；R1 缺少 regulator provider 时的该次 defer 路径在写入前退出。后续 deferred-probe 最终 bind 状态仍 UNKNOWN，实际 rail/selector 未验证。

下一项唯一任务为 G0.4：只读整理 clock/reset/PHY reset 与 125MHz 物理时钟来源/测量方案；不启动设备、不写 PMIC/GRF、不做 ABCD 发送。


### G0.4 阶段进度更新（2026-11-26）

G0.4 静态 clock/reset/PHY 依赖审计已归档：`PANTHER-X2-G0-4-GMAC1-CLOCK-RESET-PHY-125MHZ-AUDIT-20261126.md`。CRU clock IDs/mux/gate、SRST_A_GMAC1 ID236、GPIO3_PA1 active-low、RGMII delay/mode 均复用 R6 证据确认。125MHz DTS fixed-clock 仅为 CCF 逻辑模型；RTL8211F CLKOUT pin35 是候选物理来源，实际 PCB 连线与波形仍 UNKNOWN。未执行任何设备或外部测量操作。

下一项唯一任务为 G0.5：审查 ABCD 发送器与同帧 trace/对端抓包夹具，不恢复 GMAC、不发送目标帧。


### G0.5 阶段进度更新（2026-11-26）

G0.5 ABCD-TX sender 与观测夹具审查已归档：`PANTHER-X2-G0-5-ABCD-TX-SENDER-AND-OBSERVABILITY-FIXTURE-20261126.md`。现有 R1 AF_PACKET probe 的 loopback outgoing tap 仅证明软件 API，不是 Ethernet TX；后续必须使用独立 sender，固定 EtherType 0x88B5、ABCD/run_id/sequence/digest，采用单帧、单队列、无 GSO/VLAN/fragments，按 skbaddr、DMA mapping、descriptor address 关联 A/B/C/D；对端 pcap 是 E6 决定性证据。观测配置已有静态构建证据，运行时 tracefs/kprobe 可用性仍待后续授权验证。

G0.1–G0.5 子项报告已齐备；下一步不是启动设备，而是进行 G0 总体准入复核，重点解决 G0.2 stock PMIC path NO-GO 与 G0.3/G0.4 物理状态未知的依赖阻塞。
\n\n### G0.6 阶段进度更新（2026-11-26）\n\nG0.6 已归档 `PANTHER-X2-G0-6-FIXED-REGULATOR-ALTERNATIVE-FEASIBILITY-20261126.md`。R1 artifact 直接确认 `CONFIG_REGULATOR_FIXED_VOLTAGE=y` 且 `reg_fixed_voltage_probe` built-in；6.18 fixed-regulator 无 GPIO/控制 ops 时由 regulator core 标为 always-on，consumer enable 不触发 PMIC 写入。理论上可将经实测已上电的 PMUIO1/2 与 VCCIO5 rail 映射成固定 provider，避开 stock RK809 MFD pre-init/IRQ 副作用；但 IO-domain 仍会写 PMU GRF。VCC3V3_PMU、VCC_3V3 实际电压与 Panther 专用测点尚未确认，方案不得实现或启动。\n\n下一项唯一任务为 G0.7：只读查找 Panther X2 专用原理图/PCB/netlist/官方文档，确认两条 rail 来源及可安全测量点；找不到则列出需用户提供的最小资料。\n\n\n### G0.7 阶段进度更新（2026-11-26）\n\nG0.7 公开资料检索已归档：`PANTHER-X2-G0-7-PANTHER-X2-BOARD-RAIL-TESTPOINT-RESEARCH-20261126.md`。已确认 SoC 级映射为 GMAC1 M0→VCCIO5，UART2 M0/I2C0→PMUIO2；但公开 Panther X2 仓库/产品资料没有板级原理图、PCB netlist 或测试点信息。VCC3V3_PMU、VCC_3V3 的测量位置和实际电压因此 BLOCKED。不能借用其他 RK3566 开发板的测点，也不要求用户盲测。

下一步需要 Panther X2 专用原理图 PDF/PCB netlist，或可读清 RK809、RTL8211F 及周边元件位号的 PCB 正反面高清照片。收到后先静态 net tracing，再单独制定测量方案；资料缺失时不进入 G0 总准入、不启动硬件。


## 2026-11-27 纠正 G0 优先级：Golden-first software reverse audit

用户明确指出：6.1.65 与 6.1.116 两条黄金基线已在同一 Panther X2 硬件上证明板载 Ethernet 正常。当前应优先反向提取黄金系统的真实软件配置、设备树、驱动对象与启动/运行行为，再与 6.18 默认实现比较；不应先追踪 3.3V rail 或要求 Panther PCB 测点资料。

已新增执行计划：`PANTHER-X2-G0-GOLDEN-PMIC-REGULATOR-REVERSE-AUDIT-PLAN-20261126.md`，按 G0-P1 配置/对象恢复、G0-P2 黄金驱动与 DTS 初始化行为、G0-P3 6.18 差异矩阵、G0-P4 最小验证决策顺序执行。

现有证据已确认：6.1.65 Golden `MFD_RK808=y`、`REGULATOR_RK808=y`，built-in 包含 `rk808`、`rk808-regulator`；6.1.116 实机启动日志确认 GMAC1/RTL8211F 成功并达到 1Gbps Full，设备上曾存在 `config-6.1.116-ophub` 与 `System.map-6.1.116-ophub`，但其配置内容尚需从原始归档恢复；6.18.63 R1 未构建 RK8xx MFD 与 RK809 regulator 对象。故当前优先补齐 6.1.116 配置证据并反向审计黄金 RK809 驱动，而不是设计 fixed-regulator 替代方案。

G0.2 原先“stock MFD/regulator NO-GO”修订为 **HOLD / awaiting golden comparison**：6.18 probe 有 PMIC 写入路径是事实，但尚未比较黄金版本的相同初始化行为；不能仅凭存在写操作就判定不安全。仍维持未经授权不启用驱动的操作约束。G0.6 fixed-regulator 仅保留备选；G0.7 PCB/testpoint 搜索降级为背景资料，不再阻塞 G0。没有安排电压测量或要求用户提供原理图。


### 2026-11-27 Golden reverse audit 证据复用更新

进一步回读仓库发现，6.1.116 的真实 `kernel.config` 并非缺失：它已从归档提取，7,677 个符号与对应 Ophub `config-6.1` 模板零差异。6.1.65 的原始 config 与 `modules.builtin` 也已归档，包含 `MFD_RK808=y`、`REGULATOR_RK808=y` 及 rk808/rk808-regulator built-in 对象。

新增逐文件源码比较报告 `PANTHER-X2-G0-GOLDEN-65-116-PMIC-PHY-SOURCE-COMMONALITY-20261127.md`：6.1.65 高置信度候选与 6.1.116 锁定源码的 `drivers/mfd/rk808.c`、`drivers/regulator/rk808-regulator.c`、`drivers/soc/rockchip/io-domain.c`、`dwmac-rk.c` 和 Panther board DTS 完全相同；regulator core 的 `set_machine_constraints`、`regulator_late_cleanup`、late-cleanup work/init 函数也逐字节相同。两条黄金基准在这条软件链上可共享同一行为模型。

因此，前一段“6.1.116 配置内容尚需从原始归档恢复”的表述已被修正为已完成；不再重复配置提取。当前只剩黄金 DTB binary 证据补齐：从已归档的 6.1.65/6.1.116 DTB 包提取原始 DTB，与 6.18.63 R1 DTB 对 PMIC/regulator/IO-domain/GMAC supply 子树做结构化 diff。无须重新提取完整镜像，不访问黄金介质，也不测量 3.3V。


## 2026-11-27 G0 总体复核与下一门计划

G0 复核结论为 **CONDITIONAL PASS（仅计划层面）**：黄金基线配置/对象、驱动行为、6.1.116↔6.18 DTB、ABCD 夹具已有足够证据编制 G2 受控计划。此状态不构成设备操作授权。

详细报告：`PANTHER-X2-G0-OVERALL-REVIEW-AND-G2-CONTROLLED-PLAN-20261127.md`。下一门 G2 仅拟验证 6.18 stock RK8xx I2C transport/core、regmap、MFD children 与 IRQ domain；probe 会执行与黄金版本相同的 RK809 pre-init 写入，必须先单独取得用户授权。G2 不启用 regulator consumer，不恢复 GMAC/MDIO/PHY，不发送测试帧。

DTB 证据修订：6.1.116 磁盘 DTB 与 6.18.63 完整 DTB SHA-256 完全相同；6.1.65 原始 DTB 已有 GMAC1 核心属性解析，只有其 PMIC/IO-domain 原始子树 binary diff 仍缺。不得再把 6.1.116 DTB 列为待提取，也不得要求重新提取 851 MiB 镜像。


## 2026-11-27 G2-S/G2-B/G2 runtime 完成；G2-PROBE 追加审计 HOLD

固定源码对照报告：`PANTHER-X2-G2-RK809-MFD-GATE-REASSESSMENT-20261127.md`。黄金 6.1.116 与 6.18.63 的 RK817 IRQ chip 布局、24-bit mapping、pre-init 表和 MFD cells 一致；没有发现 6.18 新增 RK809 pre-init 写入。黄金实机日志显示 IRQ parent/PWRKEY/RTC child 注册，属于正向运行证据，但计数为 0，不证明物理边沿或所有 IRQ ACK 位状态。6.18 pwrkey IRQ resource 顺序与共同 consumer 驱动 index 约定相符，不应回退。

G2-B build-only 已由 run `45924949130` 完成，Project-A 6.18.63 minimal runtime PREPARE-ONLY 已由 run `45935908005` 完成并独立审计。新增 G2-PROBE 只读审查发现当前 G2-B config 未启用 RTC_DRV_RK808，而 RK809 MFD pre-init 会置 RTC_STOP；仅启用 RK809 节点会使 RTC child 不恢复运行，若启用 RTC child 又会触发 RTC_STATUS W1C 与 RTC alarm IRQ unmask/ACK 写入。此外 RK809 Rev 2.4/2.5 对 0xFA/0xFC reserved W1C/RC 位定义与 Linux RK817 24-bit mapping 未闭合，部分 probe 写入失败无 PMIC register rollback。故 G2-PROBE 继续 HOLD / NOT AUTHORIZED；不得直接启用 runtime DTB 中 RK809 节点。详见 `PANTHER-X2-G2-PROBE-SIDE-EFFECT-AND-RTC-CHILD-REVIEW-20261127.md`。


## 2026-11-27 环境切换原则修订：B1 RAM 基线不是最终运行环境

用户确认项目 A 第一轮总目标不变：在 Panther X2 实机上运行最小网络组件的 Linux 6.18，通过分层验证最终打通板载 GMAC1 的真实 TX 数据流。后续所有阶段不得把 B1 纯净 RAM 系统当成项目 A 的最终网络运行环境。

### 三种环境必须区分

1. **B1-clean（已完成启动基线）**：6.18.63 + Panther X2 DTB + 纯净 RAM initramfs；网络协议栈、GMAC、MDIO、PHY 均隔离。只用于确认启动链、内核、DTB、initramfs 和基础 shell，不再承担后续网络功能验收。
2. **G2-B build-only（构建隔离环境）**：仅验证新增 MFD 配置、依赖闭包、编译链接与产物；RK809 节点保持 disabled，不作为硬件运行环境，不以 QEMU 结果代替 Panther X2 实测。
3. **Project-A 6.18 minimal runtime（项目 A 正式实验运行环境）**：G2-B 通过后，在首次 G2-PROBE 前建立。固定 6.18.63 kernel、匹配 Panther X2 DTB、最小 RAM initramfs/BusyBox 用户空间、固定 JP-TvBox U-Boot proper；之后按门逐项引入所需驱动和用户态工具。此环境运行于 Panther X2 实机，是真实硬件验证环境。首轮不要求 eMMC 持久化 rootfs，也不提前引入完整 Armbian/systemd/NetworkManager/DHCP/DNS。

### 切换时点与执行要求

- B1-clean 通过后不再将 B1 作为后续网络测试镜像；B1 仅保留为可回退的纯净启动基线。
- G2-B build-only 完成后、G2-PROBE 之前，冻结 Project-A 6.18 minimal runtime 的资产清单、最终 `.config`、Image、DTB、initramfs、BusyBox、bootargs、源码 commit、工具链和 SHA-256；准备独立实验介质/镜像，保留 B1 回退资产。
- 从 G2-PROBE 开始，所有需要硬件功能证据的阶段都在 Panther X2 实机的 Project-A 6.18 minimal runtime 中进行；不得用 QEMU 或 B1-clean 的结果代替。
- G2/G3/G4 是 provider/PMIC/IO-domain 等前置组件激活门；GMAC/MDIO/PHY 恢复后才具备真实 TX 的硬件前提。**第一轮真实 TX 测试在 R7/G6 对应门完成后立即进行**，采用预先冻结的 AF_PACKET 专用发送程序和独立对端抓包；不等到 ARP/IP/TCP/UDP。
- 若某个硬件阶段必须重启，继续使用同一套 Project-A runtime 资产，仅修改本阶段允许的唯一配置变量；每轮记录实际启动的 Image/DTB/initramfs 哈希，避免“以为启动的是新镜像”。
- 只有 TX-PASS 后才扩展 RX、ARP、IPv4、ICMP、TCP/UDP；首轮 TX-PASS 前不为方便而引入完整发行版用户空间。

### 存储与安全边界

Project-A minimal runtime 首轮优先采用 RAM initramfs，以避免将 eMMC/TF 存储驱动、持久化挂载和文件系统行为混入 TX 验证变量。启动资产可由已固定的 U-Boot 从专用 SU08G TF 读取；不得写 eMMC，不触碰冻结的 64GB 对照卡。任何 TF 写入/实机启动仍按逐次授权规则执行。RAM 根文件系统不等于 B1-clean：两者内核版本可相同，但网络配置、驱动集合、用户空间和阶段用途不同。

**核心判断：项目 A 的“真实运行环境”指真实 Panther X2 上运行的项目 A 专用 6.18.63 最小系统，不等于必须先安装完整发行版或持久化 rootfs。**


## 2026-11-27 GMAC 风险控制修订

GMAC 是项目 A 当前最高风险堵点。G5-A 之前必须完成黄金与 6.18 的 Rockchip glue 关键调用路径、STMMAC/DWMAC4 最终配置和 built-in 对象、相关 DTB 子树、provider/consumer、clock/reset/pinctrl、trace/回退条件对照。未解释的差异不允许进入 GMAC probe。

启用按 G5-A1 probe-only → G5-A2 MDIO/PHY attach → G6-A interface open/DMA init → G6-B 单帧 ABCD → G7 对端 pcap E6 的次序。第一轮项目 A 的 PASS 标准始终是对端收到正确的同一 TX 帧，不是驱动 probe、netdev 注册、carrier 或计数器增长。详见 G0–G10 计划中的 GMAC 高风险准入章节。

## 2026-11-27 四层知识库与风险模型

新增架构基线：`PANTHER-X2-PROJECT-A-FOUR-LAYER-KNOWLEDGE-BASE-AND-RISK-MODEL-20261127.md`。

项目 A 的技术知识分为 K1 Linux 公共网络栈、K2 通用 MAC/IP 驱动、K3 Rockchip SoC 适配、K4 Panther X2 板级适配。当前排查优先级为 K4 与 K3/K4、K2/K3 等跨层边界优先；K1/K2 初始风险相对较低，但不因使用广泛而免除 6.18.63 版本/配置/实机验证。两条黄金基线降低同板硬件固有缺陷的初始怀疑，但不证明 6.18 适配必然正确。

所有知识条目按 COMMON-VERIFIED、VERSION-DIFF、SOC-ADAPTATION、BOARD-VERIFIED、BOARD-UNVERIFIED、CROSS-LAYER-RISK 及 STATIC-ONLY/BUILD-ONLY/RUNTIME-OBSERVED/E2E-VERIFIED 标注证据范围。该分类只调整知识组织和风险权重，不增加测试阶段、不改变 G0–G10 门序。

G2-B build-only 已通过（run `45924949130`，artifact `15167050233` 已校验）。Project-A 6.18.63 minimal runtime PREPARE-ONLY packaging run `45935908005` 已全部通过，artifact `15170487170` 经独立离线审计；raw image SHA256、Zstandard、GPT 主/备 CRC、ext4 fsck/只读文件校验及 U-Boot proper readback 均通过。未写实体介质、未启动实机。G2-PROBE 因 RTC child 生命周期、IRQ reserved/RC 位语义及失败回滚问题继续 HOLD / NOT AUTHORIZED，不恢复 GMAC/MDIO/PHY。

## 2026-11-27 G2-B workflow 与构建结果

G2-B 专用 workflow 已新增：`.github/workflows/build-panther-x2-g2-b-rk8xx-mfd.yml`，配置片段为 `scripts/panther-x2-g2/g2-rk8xx-mfd.fragment`。它复用成功 R1 artifact（run `45611898629`）中的 R1 最终配置和 Panther DTB，固定 6.18.63 源码重建 built-in-only Image（保留 R1 的 `CONFIG_MODULES=y`，但本门只构建 Image，不构建 modules），显式增加 `I2C=y` 与 `MFD_RK8XX_I2C=y`；`REGULATOR_RK808`、`INPUT_RK805_PWRKEY` 关闭，构建用 DTB 中 RK809、GMAC1、MDIO、PHY 均 disabled。输出构建配置、对象/符号、Image、DTB、manifest 和哈希。

该 workflow 首次运行 `45923164270` 时发现 R1 config 文本格式检查误判，已由 `fbb17c96` 修复。第二次运行 `45923873517` 通过输入、源码、补丁及 Kconfig merge/olddefconfig，但旧 gate 错误禁止 R1 原有 `CONFIG_MODULES=y`；已由 `3833277a` 修复。第三次运行 `45924949130`（workflow commit `f84609c49ca9ecfc116e0f8e86515ba26c82342c`）全部成功，G2-B **BUILD PASS**。Image 编译、RK8xx MFD built-in objects 与 vmlinux linked symbols、RK809/GMAC/MDIO/PHY DTB disabled 检查均通过；artifact `15167050233` 已下载，内部 `SHA256SUMS` 全部校验通过。G2-B 仅证明 build/link 与隔离状态，不证明 PMIC 实机 probe/I2C/IRQ/regulator 行为。下一步准备 Project-A 6.18.63 minimal runtime 资产；G2-PROBE 仍 HOLD / NOT AUTHORIZED，需独立副作用审查和明确授权。QEMU 通用 virt 不模拟 RK3566/Panther X2，不执行无代表性的 QEMU system boot。workflow 未访问设备、未写 TF/eMMC、未访问 PMIC、未触发 probe.


## 2026-11-27 Project-A G2 minimal runtime packaging preparation

G2-B 已完成 BUILD PASS。现已提交以下 runtime 资产准备文件：
- `scripts/panther-x2-g2-runtime/init`：RAM-only 诊断 init，打印 kernel/model/cmdline/memory/network interfaces/DTB node status/mounts/dmesg 后进入 shell；无网络配置、无发送、无存储写入。
- `scripts/panther-x2-g2-runtime/boot.cmd`：沿用已验证的 U-Boot load addresses（Image `0x00280000`、uInitrd `0x0a200000`、DTB `0x0a100000`）和 bootargs；不 saveenv、不 reset，失败时阻止自动 fallback。
- `.github/workflows/package-panther-x2-g2-runtime.yml`：从 G2-B artifact `15167050233` 与 B1 support artifact `14890817693` 固定复用 Image/DTB、静态 BusyBox、JP-TvBox U-Boot proper，构建新 initramfs/uInitrd/boot.scr 和 2GiB PREPARE-ONLY TF image；检查两份 artifact 的内部 SHA256、输入哈希、Kconfig/DTB隔离、BusyBox静态属性、initramfs round-trip、GPT/ext4、U-Boot LBA readback 和最终 SHA256 manifest。

固定输入哈希：
- Image `c8ad5e8c6d4f7b095374abd66e2fc44379e83954c3991b453c3d7c8da3b7edf7`
- kernel.config `ffa99212686a1347145628fd50ecf3341437efe4a4f130002e4b27003c4f553b`
- G2 DTB `f6d83d86231b50c903abdf158893b6caa1e8c2aab931c9bf2dbb1b6ca36576dc`
- static BusyBox `2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`
- JP-TvBox U-Boot proper `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`

安全基线保持 RK809、GMAC1、MDIO、RTL8211F disabled。内核含 MFD built-in 代码不等于发生 probe；DTB 节点禁用时不触发 RK809 probe。该 runtime 只作为后续分阶段实验的共同基础，不含 PMIC 激活或物理 TX 发送。

**纠错（2026-11-27，按冻结 artifact 回溯）：** B1/R1/G2 实际冻结配置包含 `CONFIG_BLOCK=y`、`CONFIG_MMC=y`、`CONFIG_USB=y`、`CONFIG_MODULES=y`。DTB 保留 TF/eMMC、USB host/PHY0、UART1/UART2，禁用 SDIO/Wi-Fi、GMAC1/MDIO/PHY，移除 Bluetooth 子节点；G2 仅将 RK809 节点保持 disabled。RAM-only 指 Linux root 使用 initramfs，`/init` 不挂载/写入持久化文件系统，不等于关闭存储/USB 驱动。当前默认分支 B1 fragment、DTB 生成脚本和 B1 workflow 已与冻结 artifact 合约发生漂移，重新生成 B1 前必须单独审计并修复一致性。

**状态：** PREPARE-ONLY packaging run `45935908005` 全部通过，artifact `15170487170` 已下载并独立审计；raw image SHA256 `9c15acef6a399d51b161b72f5d86a80277ef08c47d23927a2e5939ba5faa9a78`。没有写入任何物理介质，没有 Panther X2 实机启动。G2-PROBE 仍 HOLD / NOT AUTHORIZED；G2 runtime artifact 不得未经新配置审查及授权直接写卡/启动。


## 2026-11-27 G0.5 ABCD sender / pcap verifier 实现状态更新

在不访问 Panther X2、不写入任何 TF/eMMC、不启用 PMIC/GMAC/MDIO/PHY 的前提下，G0.5 已从静态设计推进到独立工具的 SOURCE/BUILD/OFFLINE SELF-TEST PASS：

- 新增 `scripts/panther-abcd-tx/panther-abcd-tx.c`：静态 AArch64 AF_PACKET/SOCK_RAW sender，显式指定接口，仅读接口元数据；拒绝 DOWN/loopback；不修改 link/address/route；只发送一帧 64-byte Ethernet II broadcast，EtherType 0x88B5，包含 ABCD/run_id/sequence/payload_len/SHA-256。sendto 成功仅代表 A 用户态提交，不代表物理 TX。
- 新增 `scripts/panther-abcd-tx/verify-pcap.py`：离线 classic-pcap Ethernet 校验器，验证唯一 0x88B5 帧、MAC、run_id、sequence、payload 长度与 digest。
- 新增 `.github/workflows/build-panther-abcd-tx.yml`：静态交叉编译、AArch64/no-PT_INTERP 检查、QEMU user-mode 纯 self-test、pcap synthetic self-test、SHA256 manifest。
- 最终 Actions run `45941220581` 全部通过，artifact `15172507107`；最终 ELF SHA256 `e0f29848bd4bb8378e3925ac1214731dff987a0b3d5fc2d8fe1fe6fe657bc9f9`。最终下载 artifact 的内部 SHA256 清单及 ELF 架构/静态链接已独立核验。详细记录见 `PANTHER-X2-PROJECT-A-ABCD-SENDER-AND-PCAP-VERIFIER-20261127.md`。

**证据边界：** 以上仅为 SOURCE/BUILD/OFFLINE SELF-TEST PASS；没有将 sender 放入 runtime/initramfs，没有在 Panther 实机执行，没有注册 tracing/kprobe，没有发送物理帧。R1 loopback 证据仍不等价于 Ethernet TX。G2-PROBE 仍 HOLD / NOT AUTHORIZED；G2→G3→G4→G5→G6 顺序和逐门授权不变。只有未来获准阶段在 interface open/DMA 条件满足后，才执行单帧 ABCD；最终 TX PASS 仍必须由独立对端 pcap E6 证明。


### 2026-11-27 G4-P-R provider / regulator 只读运行时观察

- [G4-P-R Provider / Regulator 只读运行时观察（2026-11-27）](./PANTHER-X2-G4-PR-REGULATOR-READONLY-RUNTIME-OBSERVATION-20261127.md)：当前 G3 provider runtime 中 RK809 regulator provider 已绑定；16 个 regulator 名称已盘点，九路 IO-domain supply 映射到四个对象；四路均报告 enabled，三路软件电压回报 3.3V/1.8V/3.3V；SWITCH_REG1 无 microvolts 属性。未读取 PMU GRF，未启动 IO-domain consumer，不构成 G4-P 放行。


本轮在 `panther-x2-g3-provider-runtime` 的 6.18.63+ 环境只读取既有 sysfs/procfs：debugfs 未挂载；RK809 regulator provider 已绑定；16 个 regulator 实例名称已盘点；PMU IO-domain 九路 supply 映射到 regulator.15/.19/.9/.14。四个对象的 framework state 均报告 enabled，num_users 分别为 1/0/1/1；regulator.15/.9/.14 的 microvolts 回报分别为 3300000/1800000/3300000，regulator.19（SWITCH_REG1）无 microvolts 属性。

**阶段边界：G4-S PASS、G4-B PASS、G4-P NO-GO；G4-P-SAFE patch 暂不实施。** 本轮没有读取 PMU GRF VSEL0/1/2，没有确认 IO-domain consumer 最终 bind/selector 状态；没有启停 regulator、挂载 debugfs、访问原始 PMIC/GRF/MMIO 或写入 TF/eMMC。sysfs 软件电压/状态不代表物理 rail 测量，也不构成 IO-domain consumer probe 授权。

2026-11-27 syscon 身份核对已完成：七个 syscon 设备树节点的 compatible 已读取。fdc20000 为 `rockchip,rk3568-pmugrf`，name=syscon，且有 `io-domains` 子节点；fdc50000 为 `rockchip,rk3566-pipe-grf`；fdc60000 为 `rockchip,rk3568-grf`；fdc80000/fdc90000 为 `rockchip,rk3568-pipe-phy-grf`；fdca0000/fdca8000 为 `rockchip,rk3568-usb2phy-grf`。`fdc20000.syscon/waiting_for_supplier=0`；七个 platform-device 目录均未见 `driver` symlink，但源码确认通用 syscon regmap 可由 consumer 的 `syscon_node_to_regmap()` 懒创建，不依赖 syscon platform driver bind，因此该 symlink 缺失不能证明 regmap 未注册。R2 pinctrl 只证明 main-GRF lookup 成功，PMUGRF optional lookup 仍未独立验证。IO-domain child 的 bind 状态仍 UNKNOWN。仍未读取 PMU GRF VSEL0/1/2，也未触发 IO-domain consumer probe。当前没有证据证明存在无需改变运行环境的安全 VSEL 只读入口；不绕过框架直接访问 MMIO。G4-S PASS、G4-B PASS、G4-P NO-GO；G4-P-SAFE patch deferred。详见 G4-P-R 报告。


## 2026-11-27 G4-P runtime IO-domain 节点状态纠正

继续只读核对 G3 provider runtime 后，读取实际运行设备树属性 `/sys/firmware/devicetree/base/syscon@fdc20000/io-domains/status`，值为 **`disabled`**。父设备 `fdc20000.syscon` 已枚举，但没有 IO-domain child platform device；`/sys/bus/platform/drivers/rockchip-iodomain` 目录不存在。结合 6.18.63 的 `simple-mfd` / OF platform populate 机制，disabled 子节点足以解释当前未创建 child device，因此当前没有 IO-domain consumer bind/probe，也没有由该 consumer 执行的 VSEL selector 写入。

这修正此前“IO-domain consumer 当前 bind 状态未知”的表述：当前运行实例的 consumer 未枚举。仍未确认实际启动 DTB 为何保持 disabled、它与冻结 artifact DTB 是否存在差异，以及当前最终 `CONFIG_ROCKCHIP_IODOMAIN` 值。下一步只做只读 DTB/config 对齐，不启用节点、不触发 probe、不读取/写入 PMU GRF MMIO。G4-P 继续 NO-GO，G4-P-SAFE patch deferred。详见 `PANTHER-X2-G4-PR-REGULATOR-READONLY-RUNTIME-OBSERVATION-20261127.md` 第 11 节。


### 2026-11-27 G4-P runtime FDT/config 只读核验能力边界

G3 provider runtime 的 `/sys/firmware/fdt`（118,912 bytes）与 `/proc/config.gz`（47,255 bytes）均存在，但当前最小 BusyBox 仅有 `ash/cat/dmesg/echo/ls/mkdir/mount/printf/sh/tail/test/uname`，没有 gzip、sha256sum、grep、od、dtc、Python 等工具。因此本轮无法在设备端计算 FDT 哈希或解压核对 `CONFIG_ROCKCHIP_IODOMAIN`；不为此安装工具或改变 RAM 环境。

仓库追溯未找到独立 G3 workflow。G2 runtime artifact（run `45935908005` / artifact `15170487170`）为 PREPARE-ONLY，G2 DTB 继承 B1/R1 DTB 并只修改 RK809 节点；它不能在缺少实际启动资产记录时被当作当前 G3 runtime 的确定来源。当前运行树的 IO-domain status=`disabled` 已验证，但运行 FDT hash、最终 `CONFIG_ROCKCHIP_IODOMAIN` 和 G3 runtime artifact 身份仍 UNKNOWN。G4-P 继续 NO-GO；下一步在主机侧追溯 G3 实际资产并离线核验 DTB/config，不改设备。


### 2026-11-27 G3 provenance resolved; G4-P full-supply probe blocked by partial-write risk

G3 runtime provenance 已确认：build-only run `45984035650` / artifact `15192123549`；runtime packaging run `45996817932` / artifact `15196482298`。离线复算 ZIP manifest 的 33 个文件哈希全部通过。冻结 Image/DTB/kernel.config SHA256 分别为 `d1830f649e3bfa789fec3589c2ef16b1e46465846c6bb150e666f8df4c610a61`、`9364c6d7aadddb8520388418e8db570e0b4020a38c5ceb8acbd2343165bb5209`、`bfcadc0626f0a96b369e1475accf0efcedc9adaae8464ea85291c4afa12d9794`。BusyBox applet 清单、bootargs、kernel build timestamp、model 和运行 IO-domain status 与 G3 artifact 相符。G3 明确 `CONFIG_ROCKCHIP_IODOMAIN is not set` 且 DTB child disabled，属于有意隔离。

**新增 G4-P blocker：** Linux 6.18.63 `io-domain.c` 按 supply index 0..8 顺序处理。Panther DTS index0/1 均引用 3.3V `vcc3v3_pmu`；index1 的 RK3568 write handler 会向 PMU GRF IO_VSEL2 offset 0x0148 写 `0x00020000` 和 `0x00200020`。随后 index2 `vccio1` 引用 RK809 `vcc_3v3 / SWITCH_REG1`，但该 regulator 的 `rk817_switch_ops` 没有任何 voltage getter/list operation，DTS 也没有 fixed voltage 或 vin-supply。IO-domain probe 必须调用 `regulator_get_voltage()`，负值即退出。因此当前完整 supply mapping 存在“先写 PMU GRF VSEL2，再在 vccio1 电压读取处失败”的可预测 partial-write 风险；该路径尚未在硬件上触发，严禁通过启用完整 consumer 来验证。另 `rk3568_iodomain_write()` 不检查 VSEL2 两次 `regmap_write()` 返回值，probe 成功不能单独证明写入成功。

下一步只允许设计 G4-P0 binding-only PREPARE-ONLY 候选：CONFIG_ROCKCHIP_IODOMAIN=y、IO-domain child okay、删除全部九路 supply 属性，其余 G3 隔离不变。源码显示无 supply 属性时 optional regulator get 返回 -ENODEV 并跳过，不会调用 voltage read / iodomain write；它只验证 child enumeration、driver bind 和 PMUGRF syscon regmap acquisition，不验证 rail/selector。尚未构建、未启动、未授权硬件试验。真实 supply 路径须先有原理图或独立电气测量，并解决 SWITCH_REG1 缺少 voltage read 的问题。

判定：G3 PASS/TRACEABLE；G4-P full mapping NO-GO；G4-P0 静态设计审计可继续。设备不变更、不触发 probe、不访问 PMU GRF/MMIO、不写 TF/eMMC。详见 G4-P 报告第 14 节。


### 2026-11-27 G4-P0 binding-only static design audit — PASS to build-only design

G4-P0 静态设计审计完成（尚未构建/启动）。Linux 6.18.63 OF default populate 在 arch_initcall_sync 递归处理 simple-mfd 节点；child status okay 时创建 IO-domain platform device。RK3568 IO-domain probe 先取得 parent PMUGRF syscon regmap，再处理 supplies。九个 `*-supply` 属性全部删除后，九次 `devm_regulator_get_optional()` 按驱动逻辑以 -ENODEV 跳过，不进入 voltage read、notifier 或 iodomain_write；RK3568 PMU soc_data 没有 init callback。因此该路径不执行 selector register writes。

必要配置除 `CONFIG_OF=y`、`CONFIG_ROCKCHIP_IODOMAIN=y` 外，还必须 `CONFIG_MFD_SYSCON=y`：若未启用，syscon.h stub 返回 -ENOTSUPP；MFD_SYSCON selects REGMAP_MMIO。建议 built-in IODOMAIN=y。注意 probe 会通过 syscon_node_to_regmap -> of_iomap 建立 PMUGRF MMIO 映射和 regmap 对象，但在无 supply 路径中 IO-domain driver 不调用 regmap_read/write；准确边界是“无 selector 寄存器事务”，不是“完全无 MMIO 映射”。

DTB 只允许 io-domains status=okay 并删除九个 supply properties；其余 G3 资产/硬件隔离保持不变。build 后必须核验 config、compatible、status、九个属性全部缺失，并反编译审计 DTB diff。G4-P0 静态设计 PASS，可进入独立 PREPARE-ONLY build workflow 设计；artifact 尚未构建，实体启动/probe 未执行且未授权。详见 G4-P 报告第 15 节。


## 2026-11-29 Patch A/B 设计状态同步

本日新增静态审计报告：[Patch A/B 错误路径交叉审计](./PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md)。交叉审计将资源获取顺序、失败清理、GRF 事务提交边界、suspend/resume 幂等性及 PM 引用所有权统一到一套状态模型：GRF prepare 成功后保持 pending，只有完整 powerup 成功才 commit；后续失败回滚本轮快照；清理失败保留仍持有资源的状态并继续清理其他独立资源；STMMAC core 与 Rockchip glue 的 PM 引用不得交叉释放。

**阶段结论：** Patch A1/A2/A3 与 Patch B 的设计规格已形成；仍需在正式编码前逐行复核 regulator_disable、runtime-PM put/enable 错误语义及锁/并发边界。SWITCH_REG1/vcc_3v3 共享供电仍是首次 GMAC probe 硬阻断。未修改源码、未构建、未访问设备、未写 TF/eMMC，GMAC/MDIO/PHY 保持禁用。


### 2026-11-29 API 计数语义复核修订

对固定 6.18.63 源码继续核对后，修正 Patch A 的两条清理规则：

- `pm_runtime_put_sync()` 即使返回负值，usage counter 也已递减；调用后清除本次 ownership，不得再次 put。负值只记录 idle/runtime-suspend 错误。
- `regulator_disable()` 负返回不总能证明 consumer 引用仍在：若 regulator 本体关闭失败，consumer count 尚未递减；若失败发生在后续上游 supply disable，则 consumer count 可能已经递减。不得仅凭错误返回盲目二次 disable。Panther vcc_3v3 的 SWITCH_REG1→always-on vcc3v3_sys 供电关系需按固定拓扑处理，未知状态进入 fault/stop。

详细分支与证据见 [Patch A/B 错误路径交叉审计报告](./PANTHER-X2-PROJECT-A-GMAC-PATCH-AB-ERROR-PATH-CROSS-AUDIT-20261129.md) 第 10 节。该修订仍是静态源码结论；没有错误注入或硬件验证。


### 2026-11-29 STMMAC suspend/resume 锁边界补充

进一步核对 STMMAC core 后确认：其 `priv->lock` 在调用 Rockchip glue suspend callback 前已释放；resume 则先调用 glue resume，之后才恢复 pinctrl/PHY/MAC/DMA。因此 Patch A 不能依赖 STMMAC 的 netdev mutex 保护 glue 资源状态，需在 `rk_priv_data` 中设计独立状态转换 mutex。suspend callback 失败时，STMMAC 本层没有直接恢复此前已停止的 DMA/MAC/pinctrl 状态；该场景的完整 PM core 回滚语义仍待专项只读核对。详见 Patch A/B 错误路径交叉审计报告第 11 节。


### 2026-11-29 PM abort 与 RK809 sleep-state 新结论

固定 6.18.63 的 device PM core 确认：设备 system-suspend callback 返回错误时，该设备不会被标记为 is_suspended，后续 PM core resume 会跳过它；只会回滚此前已成功挂起的其他设备。STMMAC 在调用 Rockchip glue suspend 前已 detach netdev、停止 DMA、关闭 MAC/切换 pinctrl sleep（非 WoL），而 glue callback 错误直接向上返回且 STMMAC 本层没有恢复这些状态。因此 Patch A 不能“部分 powerdown 后返回错误并等待 PM core 自动恢复”，必须由驱动显式回滚，或设计为安全的非失败 suspend 路径。

另确认 Panther RK809 SWITCH_REG1 的 `regulator-off-in-suspend` 由 RK817 switch ops 的 `set_suspend_disable` 实现，写 PMIC sleep-enable bit；这与 regulator consumer enable_count/use_count 无关。eMMC SDHCI 与 GMAC 均引用 vcc_3v3 provider，但具体时刻 eMMC 是否持有 enable reference、物理负载走线仍未知。不得将 PMIC sleep policy 当作 consumer disable 或硬件供电实测。

详见专项报告第 12 节。SWITCH_REG1 共享供电阻断不变。


### 2026-11-29 regulator class PM callback 排序边界

进一步确认 regulator class 使用普通 `.suspend/.resume` PM callback；RK809 SWITCH_REG1 sleep-disable policy 在 regulator class suspend callback 中配置，RK817 SWITCH ops 没有独立 resume callback。该配置属于 PMIC sleep-state 策略，实际 rail 切断/恢复时点由 PMIC/system 电源时序决定。当前尚未证明 regulator class provider 与 GMAC/eMMC consumer 的 DPM callback 先后顺序，不能仅凭 supply phandle 推断。详见专项报告第 13 节。


### 2026-11-29 regulator consumer device-link flag 核验

Regulator core 的 `_regulator_get_common()` 为 consumer→regulator provider 建立的 device link 仅带 `DL_FLAG_STATELESS`，没有 `DL_FLAG_PM_RUNTIME`。因此不能将 regulator supply handle/device link 当作 consumer 在 system suspend 中必定先于 regulator class provider suspend 的证据；具体 DPM 排序仍 UNKNOWN。详见专项报告第 14 节。


### 2026-11-29 Panther vcc_3v3 disable 与 WoL 路径细化

进一步按固定 6.18.63 的 regulator core、RK809 regulator ops、Panther DTS 和 dwmac-rk.c 收敛：当前 DTS 下 vcc_3v3 没有 always-on、load、coupling 或 regulator-system-load 配置；其上游 vcc3v3_sys 为 always-on fixed regulator。regulator_disable 的主要 provider-disable 失败发生在 consumer enable_count/use_count 递减前；在当前静态拓扑假设下，负返回可暂按“consumer 引用仍持有”处理，但这只是有条件的静态推导，不是 runtime 计数实测，且需防范动态 load/notifier 或未来 DTS 改动。

WoL 路径保持 PHY supply、clocks、Glue PM reference；非 WoL 路径才 powerdown。当前 dwmac-rk.c 的 powerdown 为 void、忽略 PM put/clock-disable 结果，resume 也忽略 powerup 错误。Patch A 必须显式区分 WoL-retained 与 non-WoL-off 状态；非 WoL 部分失败不能假设 PM core 自动恢复，必须设计本地恢复事务或经过证明的安全完成策略。

详见专项报告第 15 节。未进行运行时 regulator 注入或硬件验证。


### 2026-11-29 STMMAC runtime-PM / Rockchip clocks 交错时序

固定 6.18.63 的 stmmac_platform.c、dwmac-rk.c 与 runtime.c 后，补全非 WoL system suspend/resume 调用链：Rockchip glue 的 pm_runtime_put_sync() 在 usage count 归零时触发 STMMAC runtime suspend，关闭 plat_dat->stmmac_clk/pclk；随后 glue 关闭 PHY supply 与 RK bulk clocks。noirq force_suspend 对已 runtime-suspended 设备不重复 suspend；noirq force_resume 对已 suspended 且无需 force-resume 的设备不主动 runtime-resume。普通 resume 先由 Glue 重新打开 RK clocks/PHY supply，再通过 pm_runtime_get_sync() 触发 STMMAC runtime resume 恢复 platform bus clocks，最后 STMMAC 恢复 MAC/DMA。

两组 clocks ownership 不可混为一谈。runtime resume 失败时 pm_runtime_get_sync() 仍增加 usage count，需 put_noidle 配平，并 unwind 已取得的 PHY supply/RK clocks。若 suspend 中 regulator disable 失败，虽然 consumer ref 按 Panther 静态拓扑仍持有，但 PM ref 与 platform bus clocks 可能已释放；完整恢复必须跨 STMMAC core 与 Rockchip glue 两层，当前仍为 Patch A suspend 实现阻断项。详见专项报告第 16 节。


### 2026-11-29 STMMAC core-side suspend rollback 候选设计

固定 6.18.63 的 stmmac_main.c 证实 platform suspend callback 在 STMMAC 已 detach netdev、停止 queues/DMA、处理 EEE/SerDes、关闭 MAC/切换 pinctrl（非 WoL）、挂起 phylink 并停止 MMSV verification timer 后才调用。当前 callback 错误直接返回，没有 core-side rollback。候选设计是抽取共享 core-resume body：platform suspend 失败时先调用 platform resume/recover，再复用同一 core-resume body；interface-down 只恢复 Glue，WoL 必须保留 PHY/Glue resources 并清 PMT；rollback 失败则保持 detached/fault，不能伪装成功。现有 resume 不是逐位恢复：会重置 queues/descriptors、重做 hw setup，且 timer/EEE/MMSV 是否重新启动需额外验证。详见专项报告第 17 节。该设计尚未实现或验证。


### 2026-11-29 Timer/phylink 恢复闭环审计

第 18 节新增结论：TX queue hrtimer 在 resume 的 stmmac_init_coalesce() 中重新 hrtimer_setup；EEE software timer 使用 timer_delete_sync，可重新 arm，但依赖 EEE negotiation/TX cleanup，不能无条件重启；FPE MMSV 的 ethtool_mmsv_stop() 使用 timer_shutdown_sync，而 link-up/set_mm 后续仍尝试 mod_timer，timer core 明确 shutdown 后 mod_timer 被忽略，形成固定源码生命周期冲突，需区分可恢复 pause 与最终 shutdown。phylink suspend/prepare_resume/resume 均要求 RTNL，WoL 与 non-WoL 分支不同。Panther 是否启用 FPE/MMSV 分支尚未实机确认。Patch A/B 总规格暂不冻结。


### 2026-11-29 MMSV timer 结论纠正

复核 net/ethtool/mm.c 后撤回“FPE MMSV timer shutdown 后不可恢复”的判断：ethtool_mmsv_verify_timer_arm() 每次 arm 前先 timer_setup() 再 mod_timer()；link-up 与 set_mm 在 stop 后通过 apply 调用该 helper，具备显式重新初始化路径。因此此前将其列为固定源码生命周期缺陷不成立。仍需审计 stop/state-update/rearm 在不同调用上下文中的并发序列化，不能仅凭 MMSV spinlock 认定整个事务原子。详见专项报告第 18.3 节修订。

### 2026-11-29 MMSV 跨入口串行化与 Panther FPE 适用性

固定 6.18.63 的 ethtool netlink/ioctl 与 phylink 调用链显示：ethtool set_mm 由 RTNL + netdev ops lock 保护；phylink resolve worker 使用 phydev_mutex/state_mutex，不由上述 RTNL 自动串行化。MMSV spinlock 只保护状态字段/事件，不覆盖 stop -> update -> timer_setup -> rearm 全事务。候选方案是在 task-context transition mutex 下串行化 set_mm、link-state handler、stop/shutdown 与 arm；timer callback/IRQ event 不得获取该 mutex，且需审计锁顺序与所有调用上下文。

Panther DTS 没有 FPE enable 属性。STMMAC FPE 实际支持取决于 DMA feature fpesel、匹配 MAC entry 的 fpe_reg 和 MAC ops 的 map-preemption callback 三者。GMAC 目前必须保持 disabled，故 Panther 实际 capability 未验证；不能为此提前 probe。首次授权 probe 后应只读记录 capability。MMSV timer 已确认可通过 timer_setup 重新初始化，先前“永久不可恢复”的判断已撤回。详见专项审计报告第 18.3、19 节。
### 2026-11-29 MMSV 并发交错与锁方案

固定源码静态推演发现：phylink resolve worker 持有 phylink mutex 调用 STMMAC link callback；ethtool set_mm 走 RTNL + netdev ops lock；MMSV transition API 在各自调用 timer_shutdown_sync 后才单独取得 spinlock 更新状态/arm timer。两种入口没有共同外层锁，因此可构造 link-down shutdown、set_mm 重新 setup+arm、link-down 随后更新状态但不再次 shutdown 的交错。timer callback 的状态判断可能限制后果，但不替代正确的 transition ordering。

phylink_stop() 的 run_resolve_and_disable 在首次 disable 时 flush_work，故 ndo_stop/non-WoL suspend 的 resolve worker 会先排空，再调用 MMSV stop；WoL 则使用专门 disable bit 保留链路。该边界不解决运行态 ethtool set_mm 与 phylink callback 的交错。

建议 state_lock transition mutex 覆盖 link_state_handle、set_mm、stop 的完整 stop -> update -> optional timer_setup/rearm；timer callback/IRQ event handler 只取 spinlock，不得取 mutex；不得持有 spinlock 调用 timer_shutdown_sync；锁序限定为外层 phylink/RTNL/netdev_ops -> transition mutex -> MMSV spinlock。该方案仍需完整 lockdep/调用者审计，尚未实机复现。详见专项报告第 20 节。
### 2026-11-29 MMSV transition 锁依赖审计收敛

固定源码确认 timer callback 与 IRQ event handler 只获取 MMSV spinlock，不反向获取 task-context transition mutex；STMMAC MMSV ops 的 MMIO/irq_ctrl_lock 嵌套方向未发现反向进入 MMSV 锁的路径。phylink resolve 持有 phylink mutex 后进入 MMSV callback；ethtool set 持有 RTNL/netdev_ops lock 后进入 MMSV transition。候选锁序只允许外层锁 -> transition mutex -> MMSV spinlock，transition mutex 内禁止反向获取外层锁。phylink_stop 的 flush_work 必须在获取 transition mutex 前完成。suspend detach 后 ethnl_ops_begin 检查 netif_device_present 并拒绝 set_mm。实现必须提供内部 __stop_locked() 与公开加锁 stop()，避免 set_mm/link_state handler 持 mutex 后递归调用公开 stop 导致自锁。仍待 legacy ioctl detach 检查、全调用者和 lockdep/KCSAN 验证。详见专项报告第 21 节。
### 2026-11-29 Patch A/B 初始化失败矩阵完成

专项报告第 22 节按固定 6.18.63 源码整理了 rk_gmac_powerup、STMMAC probe、PM runtime、remove、suspend/resume 的失败路径矩阵。重点明确四类 PM 引用必须独立配平：Rockchip glue ref、STMMAC probe ref、netdev open ref、remove 临时 ref。pm_runtime_get_sync 即使返回错误仍增加 usage_count，失败时必须 put_noidle；不得机械替换为 resume_and_get，因为 glue init 早于 STMMAC runtime-PM enable。

矩阵新增/重申的源码缺陷：rk_gmac_check_ops 未知 interface 分支最终仍返回 0；rk_gmac_resume 忽略 powerup 错误；rk_gmac_powerdown 无条件 put/disable；RK3568 RGMII callback 为 void 且忽略 regmap_write 返回值；STMMAC core PM get 后失败标签未释放自身 ref。A1/A2/A3 与 B 的唯一所有权和逆序 unwind 规则已明确。SWITCH_REG1 共享供电仍为首次 GMAC probe 硬阻断。详见专项报告第 22 节。

### 2026-11-29 G2 initramfs 诊断脚本缺陷修正

G2 实机记录确认冻结 BusyBox 不含 `[` applet，导致原 `/init` 中使用方括号测试的若干条件分支输出不可信。已将相关条件测试统一改为 BusyBox 已包含的 `test` applet，保留诊断目标与硬件隔离边界；没有改动内核、DTB、Kconfig、bootargs 或任何设备状态。

- 修改：`scripts/panther-x2-g2-stock-runtime/init`
- Commit：`bc12c4c5d6f143f65da4df067152f2f29d4b282d`
- 该修正不要求重跑 G2 实机测试；后续新构建应在 CI 中执行 ash -n，并验证所有脚本所需 applet。

### 2026-11-29 后续阶段入口更新

G2 runtime session 已关闭；不得自动重启、重试或进入 G3。G3 provider runtime 的历史实机证据继续有效。G4-P full nine-supply mapping 仍 NO-GO，原因是 SWITCH_REG1 电压不可读导致可预测 partial-write 风险。G4-P0 binding-only 设计静态 PASS，但 build artifact 尚未生成、实机启动未授权。

下一步仅设计并运行 G4-P0 build-only / PREPARE-ONLY：从可追溯的 G3 冻结资产派生，启用 `CONFIG_ROCKCHIP_IODOMAIN=y`，仅将 `/syscon@fdc20000/io-domains/status` 设为 `okay`，删除九个 `*-supply` 属性；保持 GMAC1/MDIO/PHY、存储控制器等既定隔离边界。必须验证配置、节点、九属性缺失及 DTB diff；构建成功不构成实机启动授权。准确副作用边界：PMUGRF MMIO mapping/regmap object 可建立，但不得发生 selector register read/write。


### 2026-11-29 G4-P0 build-only workflow 已提交（等待 Actions 结果）

已新增独立 G4-P0 配置增量与 build-only workflow，当前仅完成仓库提交，不能提前记为 build PASS：

- 配置增量：`scripts/panther-x2-g4-p0/g4-p0-iodomain-binding-only.fragment`，commit `cf55e7d05ebcedd0d8a575d8ca7c0844604ae406`。
- Workflow：`.github/workflows/build-panther-x2-g4-p0-iodomain.yml`，初始 commit `e577f9f8d1ff2e0c419b57883bdffe7d854d00ad`；随后修正 regmap-mmio object path 与 DTB diff 检查，commit `ea3452796b8dea2499b3d38eb4f76370505ce2c4`。
- 输入固定为 G3 build-only run `45984035650` 的 artifact `panther-x2-g3-rk809-regulator-provider-build-only`；要求校验 G3 内部 SHA256SUMS、manifest、G3 IO-domain disabled 状态及 RK809 provider built-in。
- Linux source 固定 `aee4e352a15d636cbc484f56819c6e59474dfd9f`，复用 G3 cache restore prefix；仅增加 `CONFIG_MFD_SYSCON=y`、`CONFIG_REGMAP=y`、`CONFIG_REGMAP_MMIO=y`、`CONFIG_ROCKCHIP_IODOMAIN=y`。
- DTB 仅将 IO-domain child status 设为 okay，并删除九个 supply properties；GMAC1/MDIO/PHY 保持 disabled。构建后要求精确 compatible/status、九属性缺失、DTB 反编译差异及关键对象/符号审计。
- Workflow 不写实体 TF/eMMC、不启动设备、不访问 PMIC/GRF；artifact 目标为 build-only，不包含自动写卡/实机启动动作。
- 当前状态：**workflow/config 已提交；Actions 是否触发及构建结果尚未由运行记录确认；artifact 尚未审计；G4-P0 实机启动仍未授权**。

实现复核时确认 `regmap-mmio.o` 位于 `drivers/base/regmap/`，已在 workflow 中修正对象路径。DTB diff 检查仅统计实际新增/删除行（排除 diff 文件头），并对以连字符开头的 grep pattern 使用 `--` 防止被解析为选项。


### 2026-11-29 G4-P0 首次 CI 构建结果与审计脚本修正

用户提供 Actions Job：run `46253404295` / job `141316951208`，对应 commit `9dca590a59058fac0216cc335e2df4eacf4a4b74`。

- G3 frozen artifact 下载与 provenance/SHA256 校验：PASS。
- 固定 Linux source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f` 与兼容补丁：PASS。
- G3 config merge 与 G4-P0 Kconfig gate：PASS。
- Linux 6.18.63 Image build：PASS。
- 审计步骤进入对象/符号与 DTB 验证；job 在 DTB diff 文本匹配处失败。失败表达式使用固定 tab 字面量，而 dtc 反编译输出缩进并不保证是 tab；这属于审计脚本匹配错误，不能判定 DTB 变更错误。
- Failed diagnostics artifact：`panther-x2-g4-p0-iodomain-binding-only-failed-diagnostics`，ID `15307863157`，ZIP SHA256 `a930d4d5ca9c95e6459d1a8b71e3f8c87eb84c34a3f43d1f04ecca3e9dddda3c`。
- 正式 build artifact 未上传；因此 G4-P0 build gate 仍未通过。

已在 workflow 中将 status diff 检查改为允许任意空白的正则：删除行匹配 `^-([[:space:]]*)status = "disabled";`，新增行匹配 `^\\+([[:space:]]*)status = "okay";`。修改 commit：`202ae4b7d383ad5c93feaa5a4087229ee3b246dc`。下一次 CI 必须重新跑完整审计步骤；若仍失败，按新日志定位，不重跑硬件测试。当前 G4-P0 仍为 build-only pending，实机启动未授权。


### 2026-11-29 G4-P0 CI build-only result — PASS

用户提供并核验 Actions run 46255955206 / job 141328285867（commit 202ae4b7d383ad5c93feaa5a4087229ee3b246dc）：G3 frozen input/provenance、固定 Linux 6.18.63 source/compat patch、G4-P0 Kconfig gates、Image 编译、IO-domain/SYSCON/REGMAP-MMIO 与 RK809 依赖对象/符号、精确 DTB diff、manifest/SHA256SUMS 全部 PASS。最终 artifact panther-x2-g4-p0-iodomain-binding-only-build，ID 15308592315，SHA256 5e9c62de3d2b79a5338fdca392995d13e0ed4aa3357c1cac46d8ec065587ffef。Image SHA256 c903a7a3a4125e956b2ed18ad29d63892dda2e48fd1a00db1eb2dbbb8a10a6c8；DTB SHA256 c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8。DTB 仅按设计将 io-domains status 设为 okay、删除九个 supply properties；GMAC1 仍 disabled。

本次 cache restore 明确 MISS，故本次重新编译；编译后 cache save 成功。注意本次执行的旧 workflow 仍将 workflow 文件哈希放入 cache key，且没有 early checkpoint artifact step。当前 main 的 workflow 已移除 workflow hash，并在审计前上传 kernel checkpoint；该更新尚未由后续 run 验证。不要将两者混为一谈。

**阶段状态更新：G4-P0 build-only PASS；G4-P full mapping 仍 NO-GO；G4-P0 实机 boot/probe 未授权、未执行。** 没有访问 Panther 硬件，没有 PMIC/GRF runtime 访问，没有写 TF/eMMC。下一步为只读核对 G4-P0 实机准入条件与副作用/停止条件，之后另行取得明确授权；不得自动进入实机测试，不得启用九路 supply 或 GMAC/MDIO/PHY。


### 2026-11-29 G4-P0 runtime admission review completed — authorization still withheld

新增 [G4-P0 实机准入审查](PANTHER-X2-G4-P0-RUNTIME-ADMISSION-REVIEW-20261129.md)。审查结论为静态准入设计有条件通过，但不等于实机授权。特别区分继承 G3 的 RK809 IRQ/MFD pre-init/RTC/PWRKEY/regulator-provider probe 副作用，与 G4-P0 新增的 IO-domain child bind、PMUGRF ioremap/regmap 建立；九个 supply 属性全部缺失时，IO-domain driver 不应执行 regulator voltage query 或 selector register transaction，但 PMUGRF 映射本身仍会发生。

G4-P0 build-only PASS；运行时准入清单的候选下载哈希复核、SU08G/启动包核对、UART/外部断电条件确认、单次被动观察方案及新的明确授权仍未完成。故 G4-P0 实机 boot/probe 继续为 **NOT AUTHORIZED / NOT PERFORMED**。G4-P full mapping 继续 NO-GO；GMAC1/MDIO/PHY 继续禁用。

### 2026-11-29 G4-P0 packaging path added — workflow draft only

主机侧只读检查确认：G4-P0 build-only artifact 不包含 initramfs/uInitrd/boot.scr/完整 TF image，不能直接启动。已新增独立包装草案，复用冻结 B1 BusyBox 与 JP-TvBox U-Boot，不重新构建内核或 BusyBox：
- `scripts/panther-x2-g4-p0-runtime/init`（commit `bcb80a6f`）：只读采集 IO-domain DT status、PMUGRF syscon、platform device/driver、mounts 与 dmesg；不读取 selector register、不操作 PMIC/regulator。
- `scripts/panther-x2-g4-p0-runtime/boot.cmd`（commit `b4e19f77`）：沿用现有 eMMC SPL -> TF U-Boot -> TF Image/uInitrd/DTB -> RAM initramfs 启动链，无自动 fallback。
- `.github/workflows/package-panther-x2-g4-p0-runtime.yml`（commit `f08b6bc0`）：workflow_dispatch-only，下载 G4-P0 build artifact 与冻结 B1 support artifact，校验哈希/config/DTB/BusyBox/U-Boot，runner-local 构建 SU08G 几何 PREPARE-ONLY image，离线只读验证后上传。

该 workflow **尚未由 GitHub Actions 执行**，YAML/runner 结果、最终 image 与 artifact 哈希均未验证；目前只有脚本和 workflow 草案，不是可用启动包。下一步只运行这条 runner-only packaging workflow，核对结果并修正问题；不写实体 TF、不动 SN64G/eMMC、不启动 Panther。G4-P0 实机仍 NOT AUTHORIZED；G4-P full mapping 仍 NO-GO；GMAC/MDIO/PHY 保持禁用。

### 2026-11-29 G4-P0 PREPARE-ONLY artifact packaging and offline review — PASS

用户提供 Actions run `46260215060` / job `141337931337`。runner-only packaging workflow 成功，产物：
- Artifact：`panther-x2-project-a-g4-p0-runtime-PREPARE-ONLY`
- Artifact ID：`15309568796`，GitHub API digest / 独立下载 ZIP SHA-256：`aafcd0f5d418fed18b791846d60eac8fb14eaab42c1482d498d82bfe6a54a58d`
- 压缩 TF image SHA-256：`592d3a8cbc5a933fe506bd701dbf595236e4fa553d1107ce1cea9ca8429e5437`
- raw image SHA-256：`6745a8f2e48919dd6649e1a1bf8a792515094df408376a56f4225b2f050cbd57`
- Image SHA-256：`92b4321d4e2a5ec6d8461a07b78209de3e0d4de9873fda900baa5e68bff1ca9e`
- DTB SHA-256：`c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8`
- kernel.config SHA-256：`c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`
- BusyBox / JP U-Boot proper 沿用冻结 B1 哈希，没有重建。

离线独立复核完成：
- ZIP digest 与 GitHub artifact API digest 一致；包内 SHA256SUMS 15 项全部 PASS。
- Zstandard integrity PASS；解压大小 7,948,206,080 bytes，与 SU08G 固定容量一致。
- GPT primary header、partition entry CRC 独立复核 PASS；PANTHER_BOOT 起始 LBA 32768，结束 LBA 15523806；JP U-Boot proper 在 raw LBA 16384，独立 readback hash 匹配。
- uInitrd AArch64 gzip RAMDisk header、boot.scr U-Boot script header、initramfs 内容、静态 BusyBox、/init 与 boot.cmd 已审查。
- /init 仅挂载 procfs/sysfs，不挂载持久化文件系统、不读取 PMUGRF selector registers、不发出 PMIC/regulator 控制命令；继承的 RK809 probe/PMIC register writes 仍会发生。
- G4-P0 DTB 边界仍为 IO-domain enabled、九路 supply properties 全缺失、GMAC1 disabled。PMUGRF MMIO mapping/regmap creation 预期；IO-domain selector transactions 不预期（这是静态设计结论，不是 runtime 证据）。
- boot chain 保持 eMMC SPL -> TF JP-TvBox U-Boot proper -> TF Image/uInitrd/DTB -> RAM initramfs；无自动 fallback。
- 本次复核没有写实体 TF、没有访问 Panther 硬件、没有触碰 SN64G/eMMC。

详细报告：`docs/reports/2026-11/PANTHER-X2-G4-P0-PREPARE-ONLY-OFFLINE-ARTIFACT-REVIEW-20261129.md`（commit `988cd493f1a824afe947f5f3ad7d05d0d8fdc79e`）。

**重要纠错：**前一轮对话曾将 raw image SHA-256 误写为错误值；以上 manifest 值 `6745a8f2...` 才是正确值，已由包内 `tf-image-sha256.txt` 和 `RUNTIME-MANIFEST.txt` 相互印证。压缩 image hash `592d3a8c...` 未变。

阶段状态：
- G4-P0 build-only：PASS。
- G4-P0 PREPARE-ONLY package：PASS。
- ZIP/internal hashes/GPT primary geometry/U-Boot placement/static payload review：PASS。
- 实体 TF 写入：未执行。
- Panther G4-P0 实机 boot/probe：仍 NOT AUTHORIZED / NOT PERFORMED。
- G4-P full nine-supply mapping：仍 NO-GO。
- GMAC1/MDIO/PHY、ABCD：不属于 G4-P0，保持未启用/未测试。

下一步只进入 G4-P0 operational admission checklist 的最终复核：目标介质身份、UART 与外部 DC stop topology、现场连接状态和允许观察范围。完成后仍须用户针对该 exact artifact + SU08G + 单次 boot 明确授权，才可进入实机；不得自动写卡或启动。


### 2026-11-29 G4-P1 mixed-boot candidate correction (latest authoritative status)

Directly downloaded and parsed both frozen DTB artifacts. G3 artifact `15192123549` contains all nine original IO-domain supply phandles and all nine resolve to the intended RK809 regulators, but its Linux eMMC `&sdhci` and TF `&sdmmc0` nodes are disabled. G4-P0 artifact `15309164787` also has both Linux MMC hosts disabled; its IO-domain node is enabled with all nine supplies removed. This explains why G4-P0's successful mixed boot proves the eMMC SPL → TF U-Boot → TF kernel/initramfs chain before Linux handoff, but does not prove Linux-side eMMC/TF host initialization.

The earlier proposal to disable eMMC in G4-P1 is withdrawn. The first G4-P1 mixed-boot candidate must instead make exactly these three node-level changes relative to G4-P0: (1) restore all nine verified golden IO-domain supply phandles while retaining IO-domain status=okay; (2) set Linux eMMC `&sdhci` status=okay; (3) set Linux TF `&sdmmc0` status=okay. Keep SDIO `&sdmmc1`, GMAC1, MDIO1 and RTL8211F PHY disabled. Preserve SPL/U-Boot, bootargs, initramfs and all other G4-P0 isolation settings. Reuse G4-P0 Image/config; only a DTB-only candidate build is needed. eMMC VMMC/SWITCH_REG1 interaction is intentionally retained and must be observed, not preemptively isolated. Candidate not yet built; no physical write/boot/probe authorization.


### 2026-11-30 G5-A1 positive-impact-first DTB candidate preparation (latest status)

G5-A1 patch/build evidence was rechecked against actual Actions jobs and downloaded artifact:
- Full ARM64 build run `46358998489`, job conclusion SUCCESS; all steps including ordered A1/B/A2/A3 patch application, Kconfig merge, complete Image build, reused-DTB audit and artifact upload succeeded.
- Artifact `15351046596` (`panther-x2-g5-a1-full-kernel-build-evidence`) was downloaded and inspected. Kernel source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`; Image SHA256 `97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`; config SHA256 `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`.
- Exact reused G4-P1 DTB SHA256 `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`; it agrees with the G4-P1 DTB-only artifact `15314067627` and G5-A1 manifest. Base GMAC1 parent, MDIO and RTL8211F PHY are all disabled.
- A new manual workflow `.github/workflows/build-panther-x2-g5-a1-dtb-only.yml` is committed on `project-a-g5-a1-safety` (source pin correction commit `66e3fcb57c83a4e6ec276eafcc5fb1b6d8f0c1fe)). It reuses the exact G5-A1 Image/config and frozen G4-P1 DTB; it changes only `/ethernet@fe010000/status` from disabled to okay. It preserves phy-handle/phy-supply, RGMII/input settings and every other property/node; MDIO and PHY remain disabled; no fixed-link is added. A binary-FDT semantic diff gate requires this to be the sole property delta.
- Status report update commit: `43296e596837e5b3eefdcb6eb98312e5dd4c3688`; report index update commit: `def48fe5fc816a2f6c14aa078fd5c43cd8272cea`.

**Current exact state:** G5-A1 kernel build PASS; DTB-only workflow committed but NOT YET DISPATCHED; candidate DTB and candidate SHA256 do not yet exist. No PREPARE-ONLY package for G5-A1 exists. No physical TF/eMMC write, reboot, hardware probe, MDIO/PHY activation, interface UP, DMA or TX was performed in this continuation.

**Next action:** manually dispatch `build-panther-x2-g5-a1-dtb-only.yml` on `project-a-g5-a1-safety` with input run ID `46358998489`. Review the semantic diff and hashes. Only after that should a separate PREPARE-ONLY package be prepared and independently reviewed. The already recorded single-session G5-A1 probe scope does not bypass the artifact review and shared `vcc_3v3`/eMMC before-after observation and STOP gate. Do not repeat G4-P1 or any historical GMAC fault tests.


### 2026-11-30 DTB-only workflow failure corrected; awaiting a fresh run

- Inspected run `46378390955`, job `141711310057`: frozen input verification passed; binary FDT semantic comparison passed with exactly one change (`/ethernet@fe010000/status: disabled -> okay`); decompiled DTS diff passed. The job failed later while writing the manifest because `EXPECTED_BASE_DTB` was scoped only to a previous Actions step and was unset in the candidate step under `set -u`.
- Fixed by defining the pinned base-DTB SHA256 inside the candidate-generation step. Workflow fix commit: `bd02104dd1823c46f6bbf6ab37a9dcd7ab38e6f4`.
- Status report and index updated: `74078a67`, `327d250f`.
- The failed run uploaded no artifact. The DTB candidate was generated transiently in the failed runner but is not an accepted/retrievable deliverable. Manifest/SHA256SUMS and artifact upload remain unverified.
- Next action: start a **new** workflow run on `project-a-g5-a1-safety` with input run ID `46358998489`. Do not rerun the old failed job because it would reuse the old workflow revision.
- No physical TF/eMMC writes, boot, probe, MDIO/PHY activation, interface UP, DMA or TX.


### 2026-11-30 G5-A1 DTB-only candidate completed and independently audited

- Actions run `46379061043`, job `141713499740`: SUCCESS; artifact `15358250798` uploaded.
- Artifact ZIP SHA256: `85c66ee1ce331e805ad97bdcc8811a8c154a1cb1e8c24c295cb8cbae9932fde1`.
- Independently downloaded candidate, original G4-P1 DTB artifact and G5-A1 full-kernel artifact. Candidate SHA256SUMS PASS. Candidate Image and kernel.config are byte-for-byte identical to the pinned G5-A1 full-kernel artifact.
- Independently parsed and compared all FDT nodes/properties: exactly one semantic delta, `/ethernet@fe010000/status: disabled -> okay`. `phy-handle`, `phy-supply`, RGMII/input properties preserved; MDIO and RTL8211F PHY remain disabled; no fixed-link.
- Candidate DTB SHA256: `31a47eae8a5a09df6959884224f0fddfbc2906a08f9b0d402aabbdddd6de20a0`.
- Status report update commit: `bbd0f2a9bb407b6d3f99adccc5eb9fa8dcc6b251`.
- This artifact is kernel + DTB + manifests/audit only; it is not a bootable/flashable image and contains no boot script/initramfs.
- **Next:** inspect exact known-good G4-P1 runtime/boot package provenance and hashes, then prepare a separate PREPARE-ONLY package reusing its boot metadata and the audited G5-A1 Image/DTB. No physical TF/eMMC write or reboot. Before any later probe, re-check shared `vcc_3v3`/eMMC before-after observations and stop conditions. No Panther device was accessed during this stage.


### 2026-11-30 G5-A1 candidate-aware SU08G packaging workflow updated (current)

The previous Etcher-image workflow was confirmed to be stale: it consumed the old G5-A1 kernel artifact with the original G4-P1 DTB and explicitly required `gmac1_node_status=disabled`. It must not be used for the current G5-A1 probe candidate.

The workflow `.github/workflows/package-panther-x2-g5-a1-tf-image.yml` has now been updated to pin and consume three exact artifacts: G5-A1 kernel run `46358998489` / artifact `15351046596`; audited G5-A1 GMAC-parent-enabled DTB run `46379061043` / artifact `15358250798`; frozen G4-P1 boot-support run `46274025751` / artifact `15314962736`. The workflow validates source identities and internal SHA256SUMS, byte-compares Image/config, independently parses base and candidate FDTs requiring exactly one semantic delta (`/ethernet@fe010000/status: disabled -> okay`), and assembles the candidate DTB with unchanged G4-P1 boot script/initramfs/U-Boot support. MDIO and RTL8211F remain disabled. Manifest records all source artifact IDs and archive digests.

Workflow commits: `85869d5c49e11a2b974124d776329e6031cca9af`, `85aaef6bb80b465ed6f4875ff939b60bec5331a1`, `3ad8f865f4e71cf3fbe5b35de795799f449827fa`.

**Status:** workflow source committed; GitHub Actions execution and the resulting new PREPARE-ONLY artifact are pending inspection. Do not use the older GMAC-disabled image artifact. No physical media write, Panther boot or runtime probe is claimed. Next: inspect the new packaging Actions run, then perform independent full-image artifact audit. Only after both pass, verify current Mac disk identity and obtain final device-number confirmation before writing SU08G. SN64G and eMMC remain strictly excluded.


### 2026-11-30 G5-A1 SU08G PREPARE-ONLY image independently audited — PASS

- Candidate-aware packaging run 46383369668, job 141727873121, SUCCESS; image artifact 15360485247, ZIP SHA256 cf910db4b10dc2f888d86719cd5c96f6fff2dd824027795e78210059d392b8e1.
- Independent audit run 46385560543, job 141735353897, SUCCESS; audit artifact 15359079753, ZIP SHA256 bcdb8a68a456cd9e218939c27c9969acd7d9ddd77da269045c45f2cdb80f57aa.
- Raw image size 7,948,206,080 bytes; raw SHA256 7e637d129e1c84bdd0f704f64eaa286d3fae2f12f14c0abf52c6d344eb7d384f; compressed image SHA256 56e4c4e1549525ae63987500c7cf2ca87d52bc42bf024e3f5e560ee7cf54126c.
- Independent GPT, ext4, file-content hashes, boot-file/source comparisons, U-Boot raw LBA 16384 byte comparison, and complete binary-FDT semantic comparison all PASS. The only DTB semantic change remains GMAC1 parent status disabled -> okay; MDIO and RTL8211F PHY remain disabled.
- sgdisk -v reported no GPT integrity problems and emitted a non-blocking caution about the partition end not being 2048-sector aligned; exact frozen geometry remains unchanged.
- **Current status:** G5-A1 complete TF image packaging and independent audit PASS. This is not hardware validation. No physical media write or Panther boot/probe has occurred.
- **Next:** inspect the current Mac disk list, positively identify SU08G (8GB) versus SN64G (64GB), report the exact device node and await final confirmation before writing. Never modify SN64G or eMMC. After the write, perform the existing G5-A1 probe-only runtime gate; do not enable MDIO/PHY, interface UP, DMA or TX in this stage.


---

## 2026-11-30 文档恢复与 G5 内部回环审计补充（不改变原编号）

本节是增补记录，不替换原有 G0–G10 实施计划。原路线图正文从提交 `343dc95d6e3f2f52b7e06421da7d91406d4399a5` 恢复；保留 G5、G6、G7 及其后续阶段编号和既有准入关系。

### G5 内部验证边界

G5-A1 probe-only 已 PASS。新增的 G5-A1-F 仅表示对 MAC 内部回环可行性的源码审计，不构成新的顶层阶段，也不改变 G5→G6→G7 的先后顺序。

固定 Linux 6.18.63 源码确认 DWMAC4/5 有 MAC Loopback 控制位（`GMAC_CONFIG.LM` bit 12）和 STMMAC packet-loopback selftest。但标准 ethtool selftest runner 要求 OFFLINE mode 与有效 carrier，并执行整个测试数组，而非仅运行 MAC Loopback；打开接口会启动 DMA 并依赖 PHY attach。故当前 MDIO/PHY disabled、eth0 DOWN 的 G5-A1 环境不得运行 `ethtool -t`，不得为此提前打开接口或启动 DMA。

### 原 G6/G7 与单帧 ABCD 测试明确保留

- **G6：** 保留原计划中接口开启、DMA/ring/IRQ 与 TX 数据路径准备/验证职责；不被 G5-A1-F 或 MAC loopback 替代。
- **G7：** 保留原计划中的真实单帧发送验证及后续稳定性验证职责。
- **ABCD 单帧路径：** 保留原定义的端到端分层证据：A userspace `sendto()`；B Linux network core/queue；C STMMAC driver；D DMA/TX descriptor handoff；E6 独立 LAN 对端 pcap 捕获。完整证据用于证明一帧真实 TX 到达对端；它不等同于持续 TX、RX、DHCP/ARP/IP、多队列或高吞吐验证。
- **G5-A2-F：** 仅作为未来可选的 G5 内部回环专项验证子任务，必须先完成 G5-A2 PHY/link 前置条件并设计单项测试、审查副作用与恢复方法；不改变 G6/G7 的原始目标和编号。是否实际执行，仍需单独准入。

### 编号规则

所有 G0–G10 顶层阶段编号、原阶段名称、原测试（包括单帧 ABCD）及其准入顺序继续有效。任何新增核验只作为对应阶段内的子任务/证据项记录，不得擅自重排、替换、合并或重新编号。若后续确需调整，先提出差异和理由，取得用户明确同意后再修改总计划。

本次仅恢复文档并补充说明；不涉及代码、内核配置、DTB、硬件状态或介质写入。


### 2026-11-30 G5-A1 config/clock/register read-scope check

The final G5-A1 build artifact \`15351046596\` contains \`kernel.config\` SHA-256 \`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045\`. \`CONFIG_STMMAC_ETH=y\`; \`CONFIG_STMMAC_SELFTESTS\` is absent (n), so the optional STMMAC selftest suite is not built into this Image. No rebuild is needed.

The DT declares MAC clocks \`stmmaceth\`, \`mac_clk_rx\`, \`mac_clk_tx\`, \`clk_mac_refout\`, \`aclk_mac\`, \`pclk_mac\`, \`clk_mac_speed\`, and \`ptp_ref\`. Fixed-source review shows generic CSR/APB clocks are prepared during platform config and Rockchip GMAC clock bulk + IO clock selection/RGMII mode-delay setup are activated by the driver's probe-time init callback. Runtime log confirms input clock mode, RGMII and TX/RX delay setup; actual live rates/gate states remain NOT VERIFIED.

MAC MMIO resource is \`0xfe010000\` size \`0x10000\`; probe-read IDs/capabilities are verified. No arbitrary-register userspace sysfs read interface is established. Debugfs is compiled in but mount/presence is unknown. Do not mount it, use /dev/mem/devmem, or perform register writes. A bounded read-only presence check of already-mounted debugfs clock/regmap paths may be done; if unavailable, record that and proceed. This is not a new top-level phase and does not block original G5-A2/G6/G7/ABCD plan.


### 2026-11-30 G5-A1 live read-only clock/register interface inventory

The user-provided RAM-only runtime inventory confirms \`/sys/bus/platform/devices/fe010000.ethernet\` exists and exposes its driver/of_node and supplier relationships. The minimal shell lacks \`readlink\`; this is only a tool limitation. \`/sys/kernel/debug/clk\`, \`clk_summary\`, and \`/sys/kernel/debug/regmap\` are absent, so live clock rates/gate states and regmap debug readback are NOT AVAILABLE in this runtime. Do not mount debugfs or install tools to pursue them.

\`eth0/operstate=down\` and \`eth0/flags=0x1002\` (IFF_UP clear), as expected for G5-A1 probe-only. This does not indicate a probe failure. Close this optional inventory and proceed with original G5-A2 preparation; preserve original G0–G10 ordering and G6/G7/ABCD responsibilities.


### 2026-11-30 G5-A2 MDIO / RTL8211F 最小启用候选审计

G5-A2 的精确验收边界为 MDIO bus 注册、PHY address 0 枚举、PHY ID 识别、RTL8211F driver probe/bind；不能把 PHY attach、config_init、link negotiation 混为一项。固定 6.18.63 源码确认 MDIO bus 注册阶段会运行 \`stmmac_mdio_reset()\`，通过 Panther 现有 \`snps,reset-gpio\` 对 GPIO3_PA1 执行 active-low reset（20ms assert、100ms deassert delay）。PHY 枚举后普通 RTL8211F-CG ID \`0x001cc916\` 匹配驱动；driver probe 清零 PME event registers；PHYLIB 随后禁用 PHY interrupts（写 interrupt enable=0 并读取/ack pending status）。这些是 G5-A2 的预期硬件副作用，不是纯只读 ID scan。

保持 \`eth0\` DOWN 时，不进入 STMMAC \`stmmac_init_phy()/phylink_fwnode_phy_connect()\`，不执行 PHY \`phy_init_hw()/config_init()\`、RGMII/EEE/ALDPS/CLKOUT 配置初始化、link negotiation、DMA 或 TX/RX。G5-A2 PASS 只能称为 MDIO/PHY enumeration + ID + driver probe/bind，不得声称 MAC-PHY attach 或 link up。

已新增手动触发 build-only workflow：\`.github/workflows/build-panther-x2-g5-a2-mdio-phy-dtb-only.yml\`，commit \`75495c3226b5faf21f192bee2e7bda5ec7e4b246\`；审计报告：[G5-A2 MDIO/RTL8211F 最小启用候选设计审计](./PANTHER-X2-PROJECT-A-G5-A2-MDIO-PHY-CANDIDATE-PLAN-20261130.md)。workflow 复用已独立审计的 G5-A1 DTB-only artifact run \`46379061043\` / artifact \`15358250798\`，仅将 MDIO 和 PHY 两节点 status 从 disabled 改为 okay，要求完整 FDT 节点/属性语义差异恰为两项；Image/config 原样复用，不重编内核。Workflow 已提交但尚未运行；candidate DTB/artifact 不存在。无 Panther 访问、无 TF/eMMC 写入、无硬件授权。

G5-A2 实机前仍需单独复核 G5-A1 已记录的 eMMC VMMC 与 PHY \`vcc_3v3\` 共用 RK809 SWITCH_REG1 风险、eMMC/regulator 前后只读观察及 STOP 条件，并取得明确授权。原 G0–G10 阶段编号/顺序不变；G6-A interface open/DMA、G6-B ABCD 单帧、G7 对端 pcap E6 均完整保留。


### 2026-11-30 G5-A2 PREPARE-ONLY runtime image workflow added

A manual-only workflow \`.github/workflows/package-panther-x2-g5-a2-tf-image.yml\` has been committed to \`project-a-g5-a1-safety\` and registered identically on default branch \`main\` so GitHub Actions exposes workflow_dispatch. Feature branch correction commit \`514d23ab48844efebe5feadf4ac1a74de3e974da\`; main registration commit \`b97fd03262e165f8e35b9c290ca763c720840274\`. Both branch copies have identical blob SHA \`2b5f92117a6c4191f15df21f32d304bcf6342329\`.

The workflow will reuse the independently audited G5-A2 DTB-only artifact (run \`46395415951\` / artifact \`15364309957\`), G5-A1 DTB-only baseline (run \`46379061043\` / artifact \`15358250798\`), and frozen G4-P1 boot support (run \`46274025751\`). It verifies input hashes/manifests and exact two-status FDT delta, then builds a runner-local SU08G-geometry PREPARE-ONLY image with G5-A1 Image/config, G5-A2 DTB, and G4-P1 frozen RAM initramfs/boot chain. It does not access physical media or Panther. The package scope is limited to MDIO registration, PHY address 0 enumeration/ID, and RTL8211F driver probe/bind; PHY reset GPIO pulse, PME clear and PHY interrupt disable/ack are documented expected side effects. PHY config_init, MAC-PHY attach, link negotiation, DMA and traffic remain deferred.

Provenance correction: G4-P1 boot-support DTB is the pre-G5-A1 frozen baseline (GMAC parent disabled), not the G5-A1 candidate DTB. It is checked against its own frozen hash; actual boot payload uses the G5-A2 candidate. An invalid direct comparison was removed before workflow registration.

Workflow source committed and branch copies verified identical; **not yet dispatched**. Runtime package artifact does not yet exist. No TF/eMMC writes or Panther access. Package must be independently audited before any separate explicit hardware authorization. Original G0–G10 stages and all G6/G7/ABCD requirements remain unchanged.


---

## 2026-11-30 G5-A2 实机运行验证完成

G5-A2 PREPARE-ONLY artifact `15369083237` 已由用户烧录至 SU08G 并启动。内核为 Linux 6.18.63+（#1 SMP Mon Nov 30 05:51:10 UTC 2026）。实机 sysfs 证据确认 MDIO device `stmmac-0:00`、PHY ID `0x001cc916`、RTL8211F driver binding；`eth0` 保持 DOWN（`flags=0x1002`）。`vcc_3v3` 状态为 enabled；eMMC DF4032 与 SU08G 均被枚举；`/proc/mounts` 仅有 RAM rootfs、proc、sysfs。

G5-A2 四项验收全部 PASS。后续复核确认先前上传的启动日志附件实际属于 G4-P1，不是本轮 G5-A2；误命名的 G5-A2 原始日志副本已删除。G5-A2 原始 UART 日志 NOT AVAILABLE / NOT ARCHIVED；本轮结论以 `/proc/version`、MDIO/PHY sysfs、regulator sysfs、eth0 flags 和 `/proc/mounts` 结果为依据。G5-A2 专项报告 §12.3 已纠正日志归属。

**严格边界：** 未执行 interface UP、PHY config_init/attach、link negotiation、DMA 启动、TX/RX、DHCP 或 ABCD 发送。125MHz 外部时钟来源/波形仍 UNKNOWN；G6 尚未开始。下一步先回读原 G0–G10 硬件准入计划，逐项核对 G6 的准入、STOP 与回退条件；不改变原 G6/G7/ABCD 顺序和职责。未授权不得进行新的接口开启或硬件操作。


### 2026-11-30 G5-A2 PHYCR2 单点只读诊断补丁（用户已授权）

用户明确批准仅在 RTL8211F-CG `rtl8211f_probe()` 中增加一次 PHYCR2 数据只读读取和日志。已在独立分支 `project-a-g5-a2-phycr2-readonly` 建立隔离实现，不放入 G5-A1 的 `patches/6.18.63/` 目录，避免既有 G5-A1 自动 patch-series workflow 误拾取。

- 固定源：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`。
- 补丁：`patches/6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch`。
- 修改范围：仅 `drivers/net/phy/realtek/realtek_main.c` 的 RTL8211F-CG `rtl8211f_probe()`；在现有 PME 清理成功后调用 `phy_read_paged(phydev, RTL8211F_PHYCR_PAGE, RTL8211F_PHYCR2)`，记录完整 16-bit 值。
- 失败行为：使用独立 `phycr2` 局部变量；读取失败只 `dev_warn()`，成功 `dev_info()`；原有 `ret` 和 probe 返回行为不变。
- 物理副作用边界：不写 PHYCR2 数据寄存器、不发起 PHY reset、不修改 config_init/CLKOUT/RXC/EEE、不启动 MAC/link/DMA。paged helper 会在 MDIO bus lock 下进行 page selector 选择/恢复管理写事务。
- 专用 workflow：`.github/workflows/g5-a2-phycr2-object-build.yml`，先编译固定源码的 baseline `realtek_main.o`，再应用单点补丁编译 patched object，检查 source diff 仅 10 insertions/0 deletions、返回码不被覆盖，并比较两份对象及输出哈希。
- **当前验证状态：** workflow run #9（46417215449）PASS；baseline/patched ARM64 object SHA256 分别为 `e9965b7f…74023fa` 与 `b1afd19b…2045884`。完整诊断内核 run #3（46419429461）PASS，Image SHA256 `add5acfe…bf05158`；PREPARE-ONLY image run `46426180640` / artifact `15382675131` PASS，且已完成下载后独立 Artifact/镜像审计（详见本路线图末尾 2026-11-30 G5 收尾记录）。G5-A2 实机被动 PHYCR2 readback=`0x0023` 已完成；G6-A 仍 HOLD / NOT AUTHORIZED。
- 后续准入：CI PASS 后先审查源码差异、编译对象和日志语义；再单独设计 PREPARE-ONLY image 与独立 artifact 审计。物理设备启动/读取仍需另行明确授权。本次授权不包含写 SU08G/eMMC 或启动诊断镜像。
- 原 G0–G10 顺序、G6-A/G6-B/G7 和 ABCD 单帧责任不变；G6-A 继续 HOLD / NOT AUTHORIZED。

详见 [G5-A2 PHYCR2 只读诊断补丁与对象构建门](PANTHER-X2-PROJECT-A-G5-A2-PHYCR2-READONLY-DIAGNOSTIC-BUILD-20261130.md)。


### 2026-11-30 G5-A2 实机 PHYCR2 只读诊断收尾

本节以 [G5-A2 PHYCR2 实机诊断与 G5 收尾记录](PANTHER-X2-PROJECT-A-G5-A2-PHYCR2-READONLY-DIAGNOSTIC-BUILD-20261130.md) 为详细证据源。实机运行时 DT 的 GMAC/MDIO/PHY 三节点均为 okay；GMAC 绑定 rk_gmac-dwmac，eth0 已注册且保持 DOWN（operstate=down、flags=0x1002）；RTL8211F probe 日志给出 post-reset PHYCR2=0x0023。这只证明本轮被动 probe/readback 范围通过，不证明 carrier、PHY attach/config_init、link negotiation、DMA、TX/RX 或网络连通性。carrier 文件读取报 Invalid argument，eth0/phydev 链接不存在，均按未解释观察记录。启动横幅及 shell prompt 仍标为 G4-P1，与运行时 DT 不一致；复用旧文案只是推测，不能用标签判定实际 DTB 身份。

PREPARE-ONLY run 46426180640 / artifact 15382675131 的 workflow 内检查及下载后独立 ZIP/镜像审计均 PASS（限定范围）。G5-A2 实机被动诊断和 G5 交付审计均 COMPLETE；G6-A 仍 HOLD / NOT AUTHORIZED，尚未开始。未进行接口开启、DMA、TX/RX、DHCP 或 ABCD。原 G0–G10 顺序和 G6/G7/ABCD 责任不变。


### 2026-11-30 G5 PREPARE-ONLY Artifact 独立审计完成

G5-A2 PREPARE-ONLY Artifact 下载后的独立审计已完成，ZIP/GitHub digest、包内哈希、gzip/raw image、GPT 主备 CRC、ext4 关键文件读取，以及实际镜像内诊断 Image、G5-A2 DTB、G4-P1 frozen initramfs、boot scripts 和 U-Boot 来源一致性均通过。实际镜像 DTB 的 GMAC/MDIO/PHY 节点状态均为 okay；boot.cmd/boot.scr 的 G4-P1 标签和“GMAC remains disabled”是复用脚本中的陈旧提示，不是设备树修改。未运行完整 e2fsck，未逐字节读回实体 SU08G。详细哈希和审计边界见 G5-A2 实机诊断报告中的“PREPARE-ONLY Artifact 下载后独立审计”章节。G5 收尾 COMPLETE（限定范围）；G6-A 仍 HOLD / NOT AUTHORIZED。


### 2026-12-01 G6-A 完整 SU08G PREPARE-ONLY 镜像授权与构建

用户已授权仅在 GitHub Actions 生成完整 G6-A PREPARE-ONLY SU08G 镜像。新 workflow `.github/workflows/package-panther-x2-g6-a-tf-image.yml` 复用已审计 G5-A2 Image/DTB、G4-P1 U-Boot/boot scripts 和 G6-A uInitrd；除 uInitrd 外不改变启动组件及分区布局。Workflow 校验所有来源工件、SHA256、DTB 精确两项语义差异、GPT/ext4、U-Boot raw LBA 和文件读回。

Workflow 创建提交 `e134dd8c5d854ec8afb0b7d0aa6fbe2963437e37`；修正 G5-A2 DTB artifact 名称提交 `10b6d3e5d1872e3429348915c3ef631b4ba20e88`。初始 run `46534009292` 因来源 DTB artifact 名称误写失败；修正后的 run `46534055875` SUCCESS，artifact `15434125053`。下载后独立审计 PASS：ZIP SHA256 `9d7d9d4bfb342173a59638c8333d10c7d1258e95c138bcd266d799d8cb77adf0`，raw image 7,948,206,080 bytes，SHA256 `1e719605e23e7283a2073a6c489f43720b89f550ed9c7a2d02762a83201e495c`；GPT CRC、ext4 superblock、U-Boot raw LBA 16384 byte compare、内部 19 项哈希通过。G6-A PREPARE-ONLY 镜像准备阶段 COMPLETE（限定范围）。**当前授权仍不包含实体 SU08G 写入或启动。** G6-A 实机 interface open 尚未执行；G6-B、ABCD 单帧和 G7 原顺序/责任不变。


### 2026-12-02 3E 实机启动、G6-A initramfs 修复与重新打包

3E SU08G PREPARE-ONLY 镜像（旧 Actions run `46811157954` / artifact `15571426348`）已由用户烧录并在 Panther X2 实机启动。Linux 6.18.63、Panther X2 DTB、4 CPU/4 GiB RAM 正常启动；DDR LPDDR4 双 CS training 完成。Linux 枚举 `mmcblk0=DF4032 eMMC`、`mmcblk1=SU08G TF`，SU08G 的 p1/p2 均出现。自动进入 3E/BL-01 失败根因是旧 initramfs 存在 `test -> busybox`，但缺少 `[ -> busybox`，而 `/init` 调用 `[ ... ]`，导致条件判断报错并产生“SU08G 未识别”的假阴性；不是 MMC/TF 枚举故障。

源脚本已修正：`scripts/panther-x2-g6-a-initramfs/init` 将条件判断统一改为 POSIX `test`。源代码修正提交 `1c0cab5cce1c548faec59de594f749799bc21ed1`。G6-A workflow 随后恢复并修正 manifest 生成逻辑，最终提交 `a7545f9e70f10ace79cd1f86c94f5dddae4c333f`。构建 run `46814038253` SUCCESS，artifact `15573325915`；ZIP SHA256 `f69bcf2317e5e8f61e1963d576ed181a833a4e3fe8f08efb50348fc6c7b2b90f`，uInitrd SHA256 `96407a4dd9dccf7683740a2538d30e0804e6d10bef0048155f70fdd3655bacde`。下载后独立核验：8 项文件 SHA256 全部通过；cpio 中 `/init` 与源文件逐字节一致、`bin/test -> busybox` 存在、`bin/[ ` 不存在，BusyBox applet 清单含 ash/ip/sleep/test。以上只证明工件构建与内容审计通过，不等于实机 BL-01 通过。

完整 3E package workflow 已更新为使用 G6-A run `46814038253` / artifact `15573325915`，并增加 cpio 源文件一致性、test symlink 与无 `[` 依赖门禁；提交 `eef0bd48c9fd741b44ed1b6b14e45cf7884647c8`。最终门禁版本完整 3E package run `46815847577` 尚待执行/完成；过渡 run `46815788669` 早于最后一轮门禁强化，不作为最终候选。

**当前状态：** 修正版 G6-A initramfs 构建和下载后审计 COMPLETE；完整 3E 镜像待构建与独立审计；Panther 实机 BL-01 NOT TESTED。没有烧录 TF、访问或写入 eMMC、硬件启动；没有发包、DHCP、ARP 或 IP 配置。旧 artifact `15571426348` 不得复用。详见 [3E BL-01 initramfs 缺陷与修正报告](../2026-12/PANTHER-X2-PROJECT-A-3E-BL01-INITRAMFS-DEFECT-20261202.md)。


## 2026-12-02 3E 自动启动与 BL-01 实机验收完成

用户提供修正版 3E 包在 Panther X2 + SU08G 上的完整 UART / BL-01 输出。当前阶段状态更新如下：

- **3E 自动启动：实机 PASS。** 内核启动后识别 SU08G 为 `mmcblk1`，自动挂载 `/dev/mmcblk1p2`（3E_DATA，RW），找到 `/lib/ld-linux-aarch64.so.1`，进入 ARM64 工具环境并自动运行 BL-01。
- **BL-01：实机 PASS。** `eth0` administrative UP；PHY symlink 指向 `stmmac-0:00`，PHY ID `0x001cc916`，驱动为 RTL8211F；carrier 成功建立，速度 1000Mb/s、Full Duplex；EEE status 为 enabled-active。
- **本轮不包含网络流量验证。** 未配置 IP、DHCP、ARP，未发送测试帧。不能将本次 PASS 扩大解释为 TX/RX 数据路径、DMA 长时稳定性、对端捕获或网络连通性通过。
- **EEE off 对照未执行。** 当前只确立默认 EEE enabled-active 的基线。
- eMMC DF4032 被内核枚举，但本轮日志中没有 eMMC 挂载或写入证据；3E_DATA 明确挂载自 SU08G 的 `mmcblk1p2`。SN64G 未参与。
- DDR LPDDR4 双 CS training、1560MHz 最终频率、4 GiB RAM、4 CPU 启动均有本轮日志证据。此处作为启动环境记录，不构成额外 DDR 压力/稳定性测试。

### 阶段推进

3E 自动入口与 BL-01 基线门已关闭，不重复执行。后续回到既有 G6/G7/ABCD 顺序：先回读原准入条件与 STOP/回退边界，再设计下一项最小验证。不要跳到 DHCP、ARP 或持续流量；不要把 BL-01 的 link-up 误作 TX 发送证明。任何新的硬件操作仍需遵守项目原有单项授权边界。

详细日志证据、验收表及限制见 [3E BL-01 实机验收报告](../2026-12/PANTHER-X2-PROJECT-A-3E-BL01-INITRAMFS-DEFECT-20261202.md)。


## 2026-12-06 N87 READY/WAIT 基线包

已从 `project-a-3e-bl-2-n8-5-2` 建立独立分支 `project-a-n87-ready-baseline`，不覆盖 BL-2。N87 采用用户确认的方案 1：上电自动进入 N8-7 诊断 READY/WAIT，执行 console-only 只读检查并等待人工指令。SU08G 的 3E_DATA 通过 ext4 `ro,noload` 挂载。**本段最初的 RAM bind mount 与禁止 interface UP/DOWN 描述已被后续修订取代，不再作为现行策略。** 现行方案见下方 Debian 用户空间过渡记录：BusyBox 仅用于 RAM 引导/救援；Debian util-linux 管理 chroot 内 /run、/tmp；仅在 N87 检查中请求 eth0 administrative UP。仍禁止 IP/DHCP/ARP、EEE 修改、PHY/MDIO/GRF/CRU/PMIC/MMIO 写入、N8-7 one-shot probe 注册/执行及任何 TX 帧。eMMC 不挂载、不访问。

- N87 专项报告：[N87 READY/WAIT 基线包](../2026-12/PANTHER-X2-PROJECT-A-N87-READY-WAIT-PACKAGE-20261206.md)。
- 构建工作流：`.github/workflows/build-panther-x2-3e-package.yml`（N87 分支版本）。
- CI run：47601688653；当前报告写入时仍在运行，最终状态以后续 Actions 结果为准。
- 已有 N7/P2/P3 descriptor writeback/reclaim 与 N8-5 MAC MMC 计数证据不重复；这些证据仍不证明 RGMII/MDI 物理发送或对端接收。
- 本次仅构建 PREPARE-ONLY 镜像；没有烧写 SU08G、没有启动 Panther、没有访问 eMMC。


N87 CI 最终结果更新（2026-12-06）：Run 47601688653 已成功，Artifact ID 15967885180，Artifact ZIP SHA256 为 `8112680f5cb099faaa8ff795d36ac837c7e715416202cc97eb9dee42eac3bc34`；压缩 raw 镜像 SHA256 为 `f3e5953ee02b4ae145d3324a65a50dba38c1d167338edc9d12503d00ce3097e1`；3E_DATA 可用容量 6,518,611,968 bytes。e2fsck、内部 SHA256SUMS、gzip 完整性检查均通过。报告详见 `docs/reports/2026-12/PANTHER-X2-PROJECT-A-N87-READY-WAIT-PACKAGE-20261206.md`。本结论只代表云端包构建通过，尚无实机启动验收。


N87 follow-up correction (2026-12-06): startup log review found BusyBox mount --bind incompatibility in 3E entry. Replaced bind mounts with direct devtmpfs/proc/sysfs and RAM tmpfs mounts inside chroot. N87 now requests eth0 administrative UP solely for carrier/link observation; no IP/DHCP/ARP/test frame, EEE/PHY/MMIO write, or one-shot probe. This is a package-definition change only; awaiting CI and hardware verification.

N87 correction and CI acceptance (2026-12-06): the original 3E entry failed because the frozen BusyBox mount parser rejected mount --bind. The corrected branch mounts devtmpfs/procfs/sysfs directly and uses RAM tmpfs for /run and /tmp inside the chroot. N87 requests eth0 administrative UP only after registration, then reports ip link, operstate, carrier, PHY association and read-only ethtool/EEE state. No IP/DHCP/ARP/test frame, EEE/PHY/MDIO/GRF/CRU/PMIC/MMIO write, or N8-7 probe execution. Corrected package CI run 47604530720 passed at commit 31bfab002bafe8b656c4a99dbaa52e3597ad3d3c; artifact 15969120913; ZIP SHA256 4f98a8a5a26073a88f9f7f7f59d4bcb41fd2756bc6d84f57499fe6e36e78382e. PREPARE-ONLY only: image not written to SU08G and not booted; 3E entry, eth0 admin-UP, carrier and PHY/link status are unverified on hardware.


## 2026-12-06 N87 Debian 诊断用户空间过渡与 CI 验收

最新实机日志中，Linux 6.18.63、Panther X2 型号识别、4 CPU、SU08G TF、GMAC 驱动及 RTL8211F PHY 均有正向启动证据；3E_DATA 以 ext4 `ro,noload` 成功只读挂载。随后 BusyBox tmpfs mount 拒绝 `nosuid`，导致 N87 Debian 工具入口未执行。因此本次启动没有执行 eth0 admin-UP，也没有 carrier/PHY/EEE 运行态结果。

N87 工具包本来就包含 Debian Bookworm ARM64 完整离线 rootfs（bash、util-linux、iproute2、ethtool 等），无需再造第二套发行版。已完成以下架构调整：

- BusyBox 静态 initramfs 保留为 RAM 早期引导和救援 shell。
- BusyBox 只执行 devtmpfs、procfs、sysfs 的直接挂载，不使用 bind mount。
- 进入 Debian chroot 后，由 Debian `/usr/bin/mount` 创建 /run、/tmp 的 RAM tmpfs。
- Debian rootfs 的 mount 程序和 /run、/tmp 目录纳入 CI 检查。
- U-Boot banner 与 Linux N87 策略统一：eth0 administrative UP 仅在 N87 诊断阶段执行。
- 继续保持 3E_DATA `ro,noload`；不启动网络管理服务，不配置 IP/DHCP/ARP，不发测试帧，不执行 N8-7 one-shot，不写 EEE/PHY/MDIO/GRF/CRU/PMIC/MMIO，不访问 eMMC。

CI run [47606277384](https://github.com/njosd/panther-x2-armbian/actions/runs/47606277384)（run #74）于 2026-12-06 SUCCESS，提交 `ec137cbeaf9e7e5efcaaf295f587d2c0e33e9929`。Artifact `panther-x2-project-a-n87-SU08G-PREPARE-ONLY`，ID `15968878621`，ZIP 93,064,315 bytes，GitHub SHA-256 digest `3964876b5d6bb2b01098ca28060bdf70db498d3c7c2ce369c6af9e1afe08201c`，有效期至 2027-01-05 04:12:26 UTC。18 个主要 workflow steps 均成功。

**验收边界：** 目前仅云端构建、包结构及静态检查通过；Debian chroot 在 Panther 实机上的启动、/run 与 /tmp 挂载、eth0 admin-UP、carrier/PHY/EEE 观察仍待实机验证。没有写入 SU08G，也没有触碰 eMMC。Artifact 为 PREPARE-ONLY，任何物理介质写入须另行获得明确授权。详见 [N87 专项报告](../2026-12/PANTHER-X2-PROJECT-A-N87-READY-WAIT-PACKAGE-20261206.md)。
