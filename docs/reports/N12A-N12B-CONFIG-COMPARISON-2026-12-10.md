# N12A / N12B 首轮对照记录（2026-12-10）

## 本阶段目标

本阶段只做配置组合筛选，不开展 PMIC、MMC、Ethernet 或 PHY 的根因追查。

对照目标：在相同 Panther X2、SU08G TF、内核源码版本、DTS 选择、U-Boot、基础镜像、Debian rootfs、initramfs、启动参数和打包流程下，仅改变内核配置来源，观察哪套组合能够完成启动、TF 识别、网口初始化及 DHCP。

N12A 作为已完成实机测试的基线；下一轮运行 N12B。两轮结束后先比较现象，不预设结论。

## 固定的共同输入

- Kernel repository：`unifreq/linux-6.18.y`
- Kernel version：`6.18.67`
- Exact source commit：`116c075440db2f06884aa105a3246ae2b7d6aa87`
- Compiler：GCC 13.3.0
- DTS choice：`auto`
- 6.18.67 默认 Panther X2 DTS blob：`a0a08476f45fb2d602fd7312def6f587f33fb91e`
- DTS comparison against A-version：`DIFFERENT`；auto 实际选择 6.18.67 自带 DTS。
- A-version DTS blob（仅作比较基准）：`5d0ce802558c20ee5d142197a4cb24313bd8277d`
- Frozen SU08G base image gzip SHA256：`5e449c88dc4f6d4dc8c74d5ae112504b9f96c085ea1b68cfe9d4f7363e9e72bb`
- U-Boot proper SHA256：`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`
- Debian Bookworm ARM64 rootfs snapshot：`20261201T000000Z`
- Shared N10 boot.cmd、initramfs init、静态 BusyBox、DHCP 网络服务及镜像布局沿用现有 N12 流程。
- 当前 N12 packer 不构建、不安装、不打包可选内核模块；N12A 与 N12B 均遵循此规则。
- 每次 workflow 只产出一个 Etcher 镜像；N12A/N12B 不并发运行。

## N12A：已完成构建与实机首测

### 配置来源

- Config repository：`ophub/kernel`
- Config commit：`bb8963e789d1be07ac41ed25a8f04de96768dc18`
- Config path：`kernel-config/release/general/config-6.1`
- Config blob：`bfa1f06a8bfc2f680df59366b348ccdb43fcf356`
- Template SHA256：`159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27`
- 该模板为 6.1 系列配置，经 6.18.67 的 `make olddefconfig` 转换。

### 构建结果（已验证）

- GitHub Actions run：48446264747
- Job：148810595756
- Kernel release：`6.18.67+`
- Build profile：N12A
- DTS comparison：DIFFERENT
- Selected DTS：current-version-default
- Etcher image gzip SHA256：`388ede8ec06fa123715e36e58840bf56eccaf6f90d6c2e6a7718b19a7aaa08f6`
- Artifact：`panther-x2-n12a-6.18.67-SU08G-Etcher-PREPARE-ONLY`
- Artifact ID：16355712197
- Actions run：https://github.com/njosd/panther-x2-armbian/actions/runs/48446264747
- Artifact：https://github.com/njosd/panther-x2-armbian/actions/runs/48446264747/artifacts/16355712197
- 构建、镜像校验和打包检查通过；manifest 标记 `hardware_boot=NOT_RUN`，之后才进行实机测试。

### 实机现象（已验证）

- SU08G TF 上的 SPL/U-Boot 正常运行，能够读取 boot.scr、Image、uInitrd 和 Panther X2 DTB。
- Linux 6.18.67+ 启动，识别 Panther X2、4 CPU、4GB RAM，并进入 initramfs 的 `/init`。
- initramfs 报错：`SU08G TF card not detected`，进入 BusyBox shell。
- `/sys/class/mmc_host/` 为空；没有 `/sys/block/mmc*` 或 `mmcblk*`。
- 平台设备 `fe2b0000.mmc`、`fe2c0000.mmc`、`fe310000.mmc` 可见，但没有形成可用 MMC host/block device。
- dmesg 有多个 MMC 控制器等待 PMIC regulator supplier 的 deferred-probe 信息。
- I2C 日志发现 `fan53555-regulator 0-001c`，但目前没有确认 RK809/RK8xx PMIC 在 0x20 成功注册。
- Ethernet 平台设备 `fe010000.ethernet` 存在；`rk_gmac-dwmac` 平台驱动已注册，但该设备没有 driver symlink，且存在 `waiting_for_supplier`。
- Ethernet deferred probe 等待 `/i2c@fdd40000/pmic@20/regulators/SWITCH_REG1`。
- 网络接口只有 `ip6tnl0`、`lo`、`sit0`，没有 eth0。
- 因为网卡尚未完成 probe，本轮没有进入 PHY/链路/DHCP/TX 验证阶段。
- 以上现象不能解释为 GMAC TX 故障；历史 GMAC TX 专项排查仍保持归档，不重启。

### 尚未确认

- N12A 最终 `.config` 中 RK8xx PMIC/MFD、regulator、I2C、MMC 相关选项的实际值。
- RK809/RK8xx 在 I2C 0x20 的设备注册与驱动绑定状态。
- N12A 失败是否由配置迁移导致，或与 DTS/驱动/依赖组合有关。当前不做根因判断。

## N12B：构建与实机首测已完成

### 配置来源

- Config repository：`ophub/kernel`
- Config commit：`2af535ce9b9bccd4da311e220a68c1f6ac0458b5`
- Config path：`kernel-config/release/stable/config-6.18`
- Config blob：`4cd6cd3da416e751c42e129c4981cc94996b7d42`
- 配置文件通过固定 Git blob SHA-1 校验：`4cd6cd3da416e751c42e129c4981cc94996b7d42`。
- 构建脚本现场计算配置文件 SHA256，并写入 `KERNEL-MANIFEST.txt`；不再把此前错误的固定 SHA256 常量作为内容校验依据。
- 这是与 6.18 系列配套的配置模板。

### 对照运行参数

- Kernel version：`6.18.67`
- Kernel commit：`116c075440db2f06884aa105a3246ae2b7d6aa87`
- DTS choice：`auto`
- 其余共同输入与 N12A 相同。
- N12B workflow：`.github/workflows/build-panther-x2-n12b.yml`
- N12B build script：`scripts/panther-x2-n12b/build-kernel.sh`
- N12B pack script：`scripts/panther-x2-n12b/pack-image.sh`

### 构建结果（已验证）

- GitHub Actions run：48454569391
- Job：148839127422
- Workflow：成功完成（所有 14 个主要步骤均成功）。
- Kernel release：`6.18.67+`
- Build profile：N12B
- Kernel source commit：`116c075440db2f06884aa105a3246ae2b7d6aa87`
- Config commit：`2af535ce9b9bccd4da311e220a68c1f6ac0458b5`
- Config Git blob SHA-1：`4cd6cd3da416e751c42e129c4981cc94996b7d42`
- DTS comparison：`DIFFERENT`
- Selected DTS：`current-version-default`，blob `a0a08476f45fb2d602fd7312def6f587f33fb91e`
- Etcher image gzip SHA256：`7957be51e8d055b281139b79906c7df2f1d96f176855f3c4bc5a53e2bd32c420`
- Artifact：`panther-x2-n12b-6.18.67-SU08G-Etcher-PREPARE-ONLY`
- Artifact ID：`16359113588`
- Artifact ZIP size：`135509532` bytes
- Artifact ZIP SHA256：`3c3c1501160dc16c822cddbf00789d253976d3f5a4cf39ac4cdcd5b2f3981a1f`
- Artifact：https://github.com/njosd/panther-x2-armbian/actions/runs/48454569391/artifacts/16359113588
- Actions run：https://github.com/njosd/panther-x2-armbian/actions/runs/48454569391
- 镜像打包、gzip、文件系统检查及 TF SPL 空白区检查通过；manifest 标记 `hardware_boot=NOT_RUN`。构建成功不等于实机启动成功。

### 实机对照记录表

| 检查项 | N12A（6.1 config） | N12B（6.18 config） |
|---|---|---|
| SPL/U-Boot 读取 TF 启动文件 | 通过 | 通过（最终从 mmc 1:1 读取启动文件） |
| Linux kernel 启动 | 通过，进入 initramfs | 通过，进入 Debian rootfs |
| initramfs 识别 SU08G TF | 失败，无 mmc host/block | 通过，识别为 mmcblk1 |
| MMC host/block device | 未出现 | 通过：mmc0 eMMC、mmc1 TF、mmc2 SDIO |
| RK809/RK8xx PMIC 注册 | 未确认；未见成功注册证据 | 通过：0-0020 出现 rk805-pwrkey，regulator 供应依赖不再阻塞 |
| Ethernet platform device | 存在 | 通过，fe010000.ethernet |
| GMAC driver bind/probe | 等待 PMIC supplier，未绑定 | 通过，rk_gmac-dwmac 绑定并完成初始化 |
| eth0 / 网络接口 | 未出现 | 通过，接口重命名为 end0 |
| DHCP | 未进入测试 | 失败：多次 DHCPDISCOVER，无 DHCPOFFER/IPv4 |
| 系统是否进入 Debian rootfs | 否 | 是 |

## N12B 测试纪律与比较方法

1. 先完成 N12B 构建并确认 manifest 中的内核 commit、配置 commit、配置 SHA、DTS 选择和基础镜像/U-Boot 输入。
2. 确认 N12B artifact 成功生成后，再写入 SU08G TF 实机测试；不触碰 64G SN64G，也不操作 eMMC。
3. 按表中相同项目记录现象。优先记录启动阶段、MMC、PMIC、Ethernet probe、接口、DHCP 结果。
4. N12B 期间不做额外配置修改、不打补丁、不更换 DTS、不同时启动其他 N12 构建。
5. 两轮完成后只做差异归纳：
   - 若 N12B 通过 MMC/PMIC/GMAC/DHCP，而 N12A 不通过，说明 6.18 配套配置组合更适合当前 6.18.67 测试环境；不立即推断单一根因。
   - 若两者表现相同，说明仅更换配置模板不足以改变当前现象；再决定是否需要第三种组合。
   - 若 N12B 在更早阶段失败，按实际差异记录，不临时扩大排查范围。

## 当前阶段结论

N12A 已证明 6.18.67 内核镜像可以经现有 U-Boot 启动并运行 initramfs，但当前配置组合未能完成 MMC host 初始化和 Ethernet probe。N12B 已完成构建，但尚未实机验证。下一步是执行 N12B 同版本、同 DTS、同打包输入的对照构建与实机测试；当前没有足够证据选定最终可用组合。


## N12B 第一次 Actions 尝试（2026-12-10）

- Run：48453327332
- Job：148834816669
- 触发方式：workflow_dispatch
- 结果：失败，未进入内核编译，未生成镜像。
- 已通过：输入与 shell 检查、冻结基础镜像/U-Boot 校验、Debian ARM64 rootfs 构建。
- 失败步骤：`Reuse exact N12B kernel payload or build requested commit`。
- 日志已显示：内核 commit、配置仓库/commit/path、DTS auto 输入均符合预期；下载的配置文件通过了固定 Git blob SHA-1 校验（否则会先报 `fixed config Git blob SHA mismatch`），但随后旧脚本中的固定 SHA256 常量校验失败，报错 `fixed config SHA256 mismatch`。
- 这属于构建脚本中的校验常量不一致，不是 N12B 内核编译错误，也不是设备运行结果。

### 已做的脚本修正

提交：`8af3056dc235467edefa97ae2c41a46d1792028e`

文件：`scripts/panther-x2-n12b/build-kernel.sh`

- 移除与实际下载内容不一致的硬编码 `CONFIG_SHA256_EXPECTED` 及其比较。
- 保留精确的配置 Git blob SHA-1 固定校验：`4cd6cd3da416e751c42e129c4981cc94996b7d42`。
- 继续计算实际下载配置的 SHA256，并写入 `KERNEL-MANIFEST.txt`；最终配置也继续记录 SHA256。
- 不改变 N12B 的内核版本、内核 commit、配置来源、DTS 选择、编译器、rootfs、initramfs 或镜像打包流程。

### 当前状态

N12B 已在修正提交后重新构建成功，见 Run `48454569391`。本轮修正移除了构建脚本中错误的固定 SHA256 比较，保留精确配置 Git blob SHA-1 校验，并在 manifest 中记录实际计算的配置 SHA256。

复核时另发现 workflow 的 kernel cache 命中条件仍引用旧的错误 SHA256 常量，可能导致已经成功保存的 N12B kernel payload 无法命中缓存、下次重复编译。已在提交 `6e33d88ba4e6d25b3983019a7bfe006b10e18885` 修正为按固定 `config_git_blob_sha1` 校验缓存身份，不再依赖错误 SHA256 常量。该修正只影响缓存复用判断，不改变已生成镜像内容或构建参数。

N12B 实机结果仍为待测。

## N12B 实机首测结果（2026-12-10，用户提供完整启动日志）

### 已验证通过

- SU08G TF 启动成功；SPL/U-Boot 最终从 `mmc 1:1` 读取 `boot.scr`、内核、uInitrd 和 DTB。启动早期的 `no mmc device at slot 1`、`Failed to load DTB` 属于 U-Boot 首轮自动探测/加载信息，后续显式切换 `mmc1` 后成功读取启动文件，不是本轮 Linux 启动失败点。
- Linux `6.18.67+` 正常启动，进入 initramfs 并切换到 Debian 12 rootfs。
- PMIC：出现 `input: rk805 pwrkey ... 0-0020`，说明 I2C 0x20 的 RK805/RK809 系列设备已被内核识别并完成至少相关子设备注册；本轮不再出现 N12A 中 MMC/Ethernet 等设备等待 PMIC regulator supplier 的阻塞现象。
- MMC：`mmc0` 对应 `fe310000.mmc`，识别 eMMC `DF4032`（29.1 GiB）；`mmc1` 识别 SU08G TF（7.40 GiB，`mmcblk1`，分区 `p1 p2`）；`mmc2` 识别 SDIO card。initramfs 成功挂载 `/dev/mmcblk1p2` 并切换 rootfs。
- Ethernet：`rk_gmac-dwmac fe010000.ethernet` 成功 probe；接口从 `eth0` 重命名为 `end0`；PHY 识别为 `RTL8211F Gigabit Ethernet`（MDIO 地址 `00`）；MAC 为 `66:4b:0f:18:de:8b`；链路建立为 `1Gbps/Full`，最终 `carrier=1`。
- 系统进入 Debian `multi-user.target`，网络筛选服务完整执行并输出状态摘要。

### 未通过：DHCP

- DHCP 客户端为 ISC DHCP Client 4.4.3-P1。
- `end0` 发出 DHCPDISCOVER，日志记录在约 10.48s、13.57s、22.61s、40.62s 的发送尝试。
- 最终 `dhcp_result=FAILED`，`ipv4_addresses=none`；日志没有显示收到 DHCPOFFER、DHCPACK 或其他 DHCP 服务器响应。
- 链路为 1Gbps Full Duplex，不能将“链路已建立”直接等同于数据帧双向收发正常。

### 本轮结论边界

- 已证明：N12B 配置组合解决了 N12A 中 PMIC regulator 依赖阻塞、MMC 不枚举、GMAC 不绑定的问题；驱动、PHY、千兆链路均已建立。
- 已证明：DHCPDISCOVER 由客户端发起，且客户端没有收到可识别的 DHCP 响应。
- 尚未证明：DHCPDISCOVER 是否到达 hEX/上游 DHCP 服务器；也尚未证明服务器是否发出 DHCPOFFER、回包是否到达 Panther X2。
- 当前现象与历史“网络不通”表象相似，但不能仅凭这份启动日志断言是旧的 GMAC TX 故障。历史 Project B 的 TX 根因专项排查继续保持归档，不重启、不重复旧测试。

### 下一步（单一判别）

在 hEX 上针对本轮 MAC `66:4b:0f:18:de:8b` 观察 DHCP 流量：确认是否能看到该 MAC 发出的 DHCP Discover，以及是否有服务器发出的 Offer。这个观察可区分“Discover 未到达网关侧”和“Discover 已到达但响应未返回设备侧”，无需先改内核配置、DTS、驱动或网络服务。
