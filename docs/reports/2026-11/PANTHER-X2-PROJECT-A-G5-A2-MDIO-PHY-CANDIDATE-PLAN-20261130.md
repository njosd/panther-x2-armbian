# Project A G5-A2：MDIO / RTL8211F 最小启用候选设计审计

日期：2026-11-30  
状态：固定源码审计完成；DTB-only workflow 已提交；未触发构建、未生成候选 DTB、未进行硬件操作。

## 1. 本轮范围

固定目标源码：\`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f\`。  
输入基线：已独立审计的 G5-A1 DTB-only artifact，Actions run \`46379061043\` / artifact \`15358250798\`；DTB SHA256 \`31a47eae8a5a09df6959884224f0fddfbc2906a08f9b0d402aabbdddd6de20a0\`。

只做固定源码、既有报告和候选 workflow 审计。没有写内核源码、没有构建 Image、没有访问 Panther、没有 MDIO/PHY 操作、没有写 TF/eMMC。

## 2. 阶段边界的精确澄清

原 G0–G10 计划对 G5-A2 的职责是 MDIO bus、PHY address 0、RTL8211F ID 与 driver bind。不能把“PHY attach”“PHY config_init”“link negotiation”统称为一个动作。

固定 6.18.63 的实际分层：

1. GMAC platform probe 进入 STMMAC core probe。
2. \`stmmac_mdio_register()\` 调用 \`of_mdiobus_register()\`。
3. MDIO bus reset callback 执行（\`needs_reset\` 已由 MDIO firmware node 路径设置）。
4. \`of_mdiobus_register()\` 读取 PHY ID 并枚举设备树 PHY 节点，创建 MDIO PHY device。
5. PHY driver core match \`0x001cc916\`，绑定普通 RTL8211F driver，并运行 \`rtl8211f_probe()\`。
6. PHYLIB 随后运行 \`phy_disable_interrupts()\`，RTL8211F \`config_intr()\` 将中断使能寄存器清零并读取/确认中断状态。
7. STMMAC netdev 注册完成；保持接口 DOWN 时，不进入 \`stmmac_init_phy()\` / \`phylink_fwnode_phy_connect()\` 的 MAC-PHY attach 路径。
8. RTL8211F \`config_init()\` 与完整 PHY attach / phylink start / link state machine 在接口 open 生命周期，留给后续阶段，不纳入 G5-A2。

因此本阶段准确验收目标是：**MDIO bus 注册、PHY address 0 枚举、PHY ID 识别、RTL8211F driver probe/bind，并记录 PHYLIB 默认禁用 PHY interrupts 的结果**。不能宣称已完成 MAC-PHY attach、PHY config_init、link negotiation 或 carrier UP。

## 3. 已确认的预期副作用

### 3.1 MDIO bus reset callback 与板级 PHY reset GPIO

固定源码 \`stmmac_mdio_reset()\` 使用：

\`devm_gpiod_get_optional(priv->device, "snps,reset", GPIOD_OUT_LOW)\`

GPIO lookup 对该 con_id 会匹配旧式设备树属性 \`snps,reset-gpio\`。Panther 已有的属性是 GPIO3_PA1、active-low，reset delays \`<0 20000 100000>\` 微秒。

正常 callback 顺序：
- 获取 reset GPIO descriptor，初始逻辑输出为 deassert；
- delay[0] 若非零则先等待；
- 逻辑置位 assert reset，等待 20ms；
- 逻辑清零 deassert reset，等待 100ms；
- GMAC4 路径不会执行旧式非-GMAC4 dummy MII address write。

这是 G5-A2 的真实 GPIO 电气副作用，不是只读检查。已有板级属性和黄金基线资料支持其配置意图，但未证明当前板卡 reset pin 波形或实际电气连线。

### 3.2 RTL8211F probe 与 PHYLIB interrupt setup

固定 \`realtek_main.c\` 的普通 RTL8211F-CG 精确匹配 ID 为 \`0x001cc916\`。

\`rtl8211f_probe()\` 调用 \`rtl821x_probe()\` 后，会执行：

- Page \`0xd8a\` / register \`0x10\` 写 0，清除 PME event registers。

随后 PHYLIB \`phy_probe()\` 调用 \`phy_disable_interrupts()\`；RTL8211F \`config_intr()\` 在 interrupt disabled 状态下：
- Page \`0xa42\` / register \`0x12\` 写 0，禁用 PHY link interrupt；
- 读取 Page \`0xa43\` / register \`0x1d\`，ack/清除 pending interrupt status。

这些是内核正常 probe 产生的 PHY 寄存器写入。它们不是用户手工写寄存器，但也不是只读 PHY-ID 检查。当前设备树未声明 PHY IRQ 或 wakeup-source，仍应记录这些默认 probe 写入，不应把它们误判为链路协商。

### 3.3 G5-A2 不会自动执行的动作

按固定源码调用顺序，保持 \`eth0\` DOWN 时不应进入：
- \`stmmac_init_phy()\` / \`phylink_fwnode_phy_connect()\`；
- \`phy_init_hw()\` / RTL8211F \`config_init()\`；
- RTL8211F RGMII delay、ALDPS、CLKOUT、EEE 配置初始化；
- phylink start / autonegotiation；
- interface open、DMA ring/init/start、TX/RX。

G5-A2 绝不能执行 \`ip link set eth0 up\`、ethtool link setting、PHY 手工 MDIO 写入、suspend/resume 或 unbind/rebind。

## 4. 最小 DTB delta

只从独立审计通过的 G5-A1 DTB 生成，不重新编译内核，不重建 boot chain。

唯一允许的两项语义变化：

| 节点 | G5-A1 | G5-A2 候选 |
|---|---|---|
| \`/ethernet@fe010000\` | okay | 保持 okay |
| \`/ethernet@fe010000/mdio\` | disabled | okay |
| \`/ethernet@fe010000/mdio/ethernet-phy@0\` | disabled | okay |

必须保持不变：
- MDIO compatible \`snps,dwmac-mdio\`；
- PHY compatible \`ethernet-phy-ieee802.3-c22\`，地址 \`reg=<0>\`；
- GMAC \`phy-handle\`、\`phy-supply\`；
- \`snps,reset-gpio\`、active-low 语义和 \`snps,reset-delays-us=<0 20000 100000>\`；
- RGMII/input clock、assigned clocks、pinctrl、GRF、TX/RX delay；
- 其他所有 FDT node/property；
- 不新增 fixed-link，不移除 phy-handle。

候选审计必须对完整 FDT node/property 集合做二进制语义比较，严格要求只有 MDIO 和 PHY 两个 status 从 disabled 变为 okay。Image 和 kernel.config 必须与 G5-A1 工件逐字节一致。

## 5. 已提交的 build-only workflow

新增：
\`.github/workflows/build-panther-x2-g5-a2-mdio-phy-dtb-only.yml\`

workflow commit：\`75495c3226b5faf21f192bee2e7bda5ec7e4b246\`。

特点：
- 仅 workflow_dispatch 手动触发；
- 输入固定 G5-A1 DTB-only run ID，默认 \`46379061043\`；
- 下载已审计 G5-A1 artifact；
- 校验其 SHA256SUMS、Image/config/DTB provenance 与 manifest；
- 仅改 MDIO、PHY 两个 status；
- 以自包含 FDT parser 比较全部节点和属性，拒绝任何额外变化；
- 输出 DTB、Image/config、反编译 diff、manifest、SHA256SUMS；
- 不访问 Panther，不写任何物理介质，不触发硬件动作。

workflow 文件已重新读取核对；但它尚未被 dispatch。**workflow source committed ≠ workflow PASS**。

## 6. G5-A2 实机前置条件和 STOP

即使 DTB-only candidate 构建通过，也不能直接刷卡或启动。此前 G5-A1 共享供电审计指出 eMMC VMMC 与 PHY \`vcc_3v3\` 共用 RK809 SWITCH_REG1，真实 consumer reference/lifetime 尚未实测。

G5-A2 实机准入需另行复核：
- 精确候选 Image/DTB/initramfs/boot package provenance 与独立审计；
- eMMC 仍枚举、身份与状态基线；
- \`vcc_3v3\` 状态和可用 consumer 信息前后对照；不可见就标 UNAVAILABLE，不为取得计数而挂载 debugfs 或访问 PMIC；
- PHY reset GPIO provider 已绑定且无 deferred/error；
- 单次 probe 观察方案与失败停止条件；
- 用户对 SU08G 写入及 G5-A2 实机启动的单独明确授权。

立即 STOP：eMMC 消失/异常、regulator 关闭或报错、GPIO/reset 获取失败、MDIO/PHY probe 失败、kernel warning/oops/panic、netdev 意外 UP、DMA/packet activity 意外发生，或任何持久存储异常。停止后不在同一会话中重试、unbind/rebind 或 power cycle。

## 7. 状态与后续

- G5-A1：probe-only runtime PASS；原状态不改变。
- G5-A2 静态源码调用链与副作用审计：PASS。
- G5-A2 DTB-only workflow：已提交，NOT RUN。
- G5-A2 candidate DTB/artifact：NOT BUILT / NOT AVAILABLE。
- G5-A2 hardware: NOT AUTHORIZED / NOT PERFORMED。
- G6-A interface open/DMA、G6-B ABCD 单帧、G7 独立 peer pcap E6 均按原路线保留，未提前执行。

下一步：由用户在 GitHub Actions 手动运行该 workflow；检查通过后再独立审核 artifact。此 workflow 不打包可启动 TF image，不会写卡。之后才准备单独 PREPARE-ONLY runtime package，并重新审查 G5-A2 实机准入。


## 8. 2026-11-30 DTB-only workflow 执行与 artifact 独立核验

GitHub Actions run \`46395415951\` / job \`141768084175\`，workflow_dispatch，branch \`project-a-g5-a1-safety\`，head SHA \`dba35f76b0d4d005ca547f235e4bee938915931b\`，结论 SUCCESS。输入冻结 G5-A1 artifact \`15358250798\`，输出 artifact \`15364309957\`（\`panther-x2-g5-a2-mdio-phy-dtb-only\`，约 12.5 MB）。

独立下载 G5-A1 与 G5-A2 两份 ZIP 后复核：
- 两份 artifact 各自 SHA256SUMS 全部通过；
- G5-A1 base DTB SHA256 仍为 \`31a47eae8a5a09df6959884224f0fddfbc2906a08f9b0d402aabbdddd6de20a0\`；
- G5-A2 candidate DTB SHA256：\`5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0\`；
- Image 与 kernel.config 与 G5-A1 artifact 逐字节一致（cmp PASS）；SHA256 分别为 \`97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7\` 和 \`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045\`；
- artifact 内反编译 DTS diff 仅两处：MDIO status disabled→okay、PHY address 0 status disabled→okay；未见其他 DTS 差异；
- candidate manifest 的 source provenance、phy-handle、phy-supply、reset GPIO/delays、RGMII/clock/pinctrl、no fixed-link 均与设计要求相符。

因此：**G5-A2 DTB-only candidate build 与 artifact 独立审计 PASS。** 该 ZIP 只包含 Image、kernel.config、DTB、manifest、diff 和哈希文件；不是可启动 TF 镜像，也没有 initramfs/boot package。不能用于写卡或启动。

状态更新：
- G5-A2 DTB-only workflow：PASS，run \`46395415951\`。
- G5-A2 candidate DTB：已生成并独立审计 PASS。
- G5-A2 runtime package：NOT BUILT。
- G5-A2 hardware：NOT AUTHORIZED / NOT PERFORMED。
- Panther 设备访问、TF/eMMC 写入、eth0 UP、MDIO/PHY 实际 probe：均未发生。

下一步不应直接制作可启动镜像。先完成 G5-A2 实机前共享供电与 PHY reset GPIO 的准入复核，尤其确认 RK809 SWITCH_REG1 / eMMC VMMC / PHY vcc_3v3 的现有运行态与安全观察方式；只有准入清单和单次 probe STOP 条件审定后，才准备 PREPARE-ONLY runtime package 并另行请求实机授权。原 G0–G10 顺序及 G6/G7/ABCD 职责不变。


## 9. 2026-11-30 G5-A2 hardware-entry prerequisite re-evaluation

This section reuses the completed G5-A1 runtime and R2 GPIO-provider evidence. It does not repeat a device boot or request new hardware commands.

### 9.1 Shared RK809 SWITCH_REG1 / eMMC VMMC / PHY vcc_3v3

The G5-A1 runtime report confirms, in the same boot:
- eMMC DF4032 remained enumerated as \`mmcblk0\` (29.1 GiB); SU08G remained \`mmcblk1\`.
- RK809 \`vcc_3v3\` appeared as \`regulator.19\` and reported \`state=enabled\`.
- G5-A1 GMAC1 platform probe completed, the DWMAC4 hardware was identified, and \`eth0\` registered DOWN.
- The G5-A1 source path calls Rockchip \`rk_phy_powerup()\` during platform probe; that path invokes \`regulator_enable()\` on the GMAC PHY supply. Thus G5-A1 exercised acquisition of the GMAC consumer reference while the eMMC host/card remained enumerated in the same session.

This is stronger than the earlier G4-P1-only observation: it provides a successful real probe with the second software consumer path active and no observed immediate eMMC disappearance. It does **not** expose the eMMC consumer \`enable_count\`, aggregate provider \`use_count\`, a regulator transition trace, or physical SWITCH_REG1 output voltage. No physical voltage claim is made.

G5-A2's added actions are MDIO bus registration/reset and PHY ID/driver probe. The candidate DTB does not change \`phy-supply\`, and the G5-A2 MDIO/PHY enumeration path does not add a second PHY-supply enable/disable operation beyond the G5-A1 glue reference already acquired. Therefore the missing reference count is retained as an evidence limitation, but is **not by itself a reason to repeat G4-P1 or block the narrowly scoped G5-A2 ID/probe test**.

During any separately authorized G5-A2 session, retain passive pre/post checks that the eMMC DF4032 remains present and \`vcc_3v3\` remains enabled. If either changes unexpectedly, STOP immediately. Do not use regulator control, PMIC writes, debugfs internals, or direct MMIO to obtain a reference count.

### 9.2 GPIO3_PA1 reset path

Existing R2 runtime evidence confirms:
- GPIO0–GPIO4 are all bound to \`rockchip-gpio\` and registered as 32-line gpiochips.
- GPIO3's platform device is \`fe760000.gpio\`; its gpiochip base is 608, with 32 lines.
- G5-A1's GMAC platform device supplier inventory includes \`supplier:platform:fe760000.gpio\`, confirming the GPIO3 provider dependency is present for the GMAC node.
- The fixed Panther DTB declares the PHY reset as GPIO3_PA1, active-low, with reset delays \`<0 20000 100000>\`.

Static/source interpretation:
- PA1 is GPIO3 line 1 (gpiochip base + 1 = global legacy GPIO number 609, if a legacy number is ever displayed; the test must use the descriptor path, not a hard-coded legacy GPIO number).
- The MDIO reset callback requests the descriptor using the \`snps,reset\` connection ID and \`GPIOD_OUT_LOW\`; legacy DT property lookup matches \`snps,reset-gpio\`.
- Because the DT flags are active-low, logical low at descriptor acquisition means physical deasserted/high. The callback then asserts reset (logical 1 → physical low) for 20 ms, deasserts (logical 0 → physical high), and waits 100 ms.
- This is a deliberate, brief physical reset pulse to the external RTL8211F; it is not a passive read-only operation.

Not established by existing evidence:
- GPIO3 line 1's live consumer/ownership state before MDIO registration;
- actual PA1 pad voltage or reset waveform;
- board-level electrical connection from the SoC pad to the PHY reset pin;
- measured PHY reset recovery behavior.

No GPIO debugfs interface is mounted or required. Do not export, request, toggle, or read PA1 manually. Let the single kernel MDIO reset callback own the line. A GPIO request/deferred-probe error, unexpected line ownership conflict, or reset-related kernel error is an immediate STOP; no manual GPIO recovery attempt in the same session.

### 9.3 Which remaining unknowns are and are not G5-A2 blockers

| Item | Existing evidence | G5-A2 disposition |
|---|---|---|
| RK809 \`vcc_3v3\` provider | bound and enabled in G5-A1 runtime | reuse; passive monitor only |
| eMMC under GMAC PHY-supply reference | remained enumerated during successful G5-A1 GMAC probe | no repeat; monitor for unexpected loss |
| regulator consumer count | not exposed/captured | record unavailable; not a blocker for ID-only G5-A2 |
| GPIO3 provider | runtime driver bound, gpiochip registered | PASS as provider readiness |
| GPIO3_PA1 ownership | not observed | runtime request result is the bounded test; STOP on conflict |
| reset pulse electrical waveform | not measured | retain as unverified; no manual probing in G5-A2 |
| MDIO / PHY ID / RTL8211F driver | not yet tested on 6.18.63 | this is the actual G5-A2 acceptance objective |
| 125 MHz external clock physical waveform | not measured; RTL8211F CLKOUT remains only a candidate source | not required to claim MDIO ID/driver-probe PASS; remains a prerequisite to later MAC link/data-path qualification |
| PHY config_init / MAC-PHY attach / link negotiation | deliberately deferred | must not occur in G5-A2 |

The 125 MHz clock source and waveform remain UNKNOWN. This does not invalidate an MDIO-management-only probe result, but no later G6 interface-open/DMA or G7 traffic stage may infer clock validity from a successful PHY ID read. Revisit the clock evidence before those later functional stages as required by the unchanged master roadmap.

### 9.4 G5-A2 runtime session STOP list

If separately authorized, one boot/session only; do not retry in the same session:
1. eMMC DF4032 disappears, reports I/O error, or changes identity/state unexpectedly.
2. \`vcc_3v3\` becomes disabled, reports an error, or has an unexplained state transition.
3. GPIO3 provider is absent, reset GPIO request fails/deferred, or kernel reports reset/pinctrl/regmap errors.
4. MDIO bus registration fails, PHY address 0 is absent, PHY ID differs from \`0x001cc916\`, or RTL8211F driver probe/bind fails.
5. Kernel warning/oops/panic, unexpected PHY power/configuration activity beyond the audited probe path, or unexpected netdev state change.
6. \`eth0\` becomes UP, DMA starts, packet counters/activity appear, or any packet transmission is observed.
7. Any persistent storage mount/write or unexplained media state change.

Expected success boundary remains: MDIO bus registered; PHY address 0 enumerated; ID \`0x001cc916\` read; RTL8211F driver probe/bind completed; \`eth0\` remains DOWN; no PHY \`config_init\`, MAC-PHY attach, link negotiation, DMA or packet traffic.

### 9.5 Entry decision

**Static G5-A2 prerequisite review: PASS WITH EXPLICIT UNVERIFIED ELECTRICAL ITEMS.**

The already observed G5-A1 shared-supply probe and R2 GPIO-provider registration are sufficient to proceed to a PREPARE-ONLY G5-A2 runtime package. They do not authorize writing SU08G or booting the candidate. The separate hardware session still requires a fresh, explicit user authorization after the package is built and independently audited.

No device command, hardware access, reset pulse, MDIO transaction, TF/eMMC write, or interface activation occurred during this re-evaluation.


## 10. G5-A2 PREPARE-ONLY runtime image workflow

Added \`.github/workflows/package-panther-x2-g5-a2-tf-image.yml\`.

- Feature-branch commit: \`514d23ab48844efebe5feadf4ac1a74de3e974da\` (correction to the initial workflow commit \`ebb8979711abc98393a74d461a001c988ee28b10\)).
- Default-branch registration commit: \`b97fd03262e165f8e35b9c290ca763c720840274\`.
- Workflow file content is identical on \`main\` and \`project-a-g5-a1-safety\` (blob \`2b5f92117a6c4191f15df21f32d304bcf6342329\`).
- Manual \`workflow_dispatch\`; no automatic build on push.
- Downloads the independently audited G5-A2 DTB-only artifact (run \`46395415951\` / artifact \`15364309957\`), G5-A1 DTB baseline (run \`46379061043\` / artifact \`15358250798\`), and frozen G4-P1 runtime support (run \`46274025751\`).
- Rechecks artifact manifests/checksums, exact kernel Image/config hashes, G5-A2 DTB hash, and exact two-property FDT semantic delta.
- Reuses G5-A1 Image/config unchanged, G5-A2 DTB, and G4-P1 frozen uInitrd/boot script/boot.cmd/JP-TvBox U-Boot support. It constructs only a CI runner-local SU08G-geometry disk image and compressed raw image artifact; no physical media is accessed.
- Package manifest explicitly limits intended runtime to MDIO registration, PHY address 0 enumeration/ID and RTL8211F probe/bind. It records the expected reset GPIO pulse, PME clear and PHY interrupt disable/ack; it explicitly defers PHY config_init, MAC-PHY attach, link negotiation, DMA, TX/RX and DHCP.
- Artifact is labeled PREPARE-ONLY; manifest states hardware_boot=not_performed and flash_authorization=not_granted.

Important provenance distinction: the frozen G4-P1 boot-support DTB is the pre-G5-A1 baseline (\`f61ec741...\`), with GMAC parent disabled. It is checked against its own frozen hash, but is **not** byte-compared to the G5-A1/G5-A2 candidate DTB, which intentionally enables GMAC parent and MDIO/PHY. The actual boot payload uses the G5-A2 candidate DTB. An initially added invalid cross-generation comparison was removed before the workflow was registered on \`main\`.

Current status: workflow source committed and branch copies verified identical; **workflow not yet dispatched**, package artifact not built, no TF/eMMC write and no Panther hardware access. After manual dispatch, inspect job logs and independently audit the complete image artifact before requesting separate explicit hardware authorization.


## 11. G5-A2 full PREPARE-ONLY image build and independent artifact audit (2026-11-30)

### 11.1 Workflow execution

- Workflow run: \`46399570051\`; job: \`141782218920\`.
- Branch: \`project-a-g5-a1-safety\`; workflow head commit: \`0dbb1869b067d6ddfbff29ad06d5c25e728a8b11\`.
- Run conclusion: \`success\`; all 11 substantive steps completed successfully.
- Artifact: \`panther-x2-g5-a2-SU08G-Etcher-image-PREPARE-ONLY\`, ID \`15369083237\`, uploaded ZIP size 14,746,195 bytes.
- Artifact ZIP SHA256: \`6a03c6a8a4c3ee5fee681326393b5459f5949a33381e9fe6da7461f76d17baed\`; independently downloaded ZIP hash matched the GitHub artifact digest exactly.
- Compressed raw image: \`panther-x2-project-a-g5-a2-SU08G-PREPARE-ONLY.img.gz\`; size 48,609,205 bytes; SHA256 \`70c314cd78e63edb06e78f12be3e9b955190f720f74dc24346fb7e4c3264d331\`.
- Decompressed raw image size: 7,948,206,080 bytes; SHA256 \`6658f5c01c581b8c9e05e9d554e01aec6d7fa64aa4462aed302765ca47f1f40c\`.

### 11.2 Independent artifact checks

The downloaded artifact ZIP was inspected independently (not relying only on the workflow's own success status):

- Artifact ZIP digest matched GitHub's reported artifact digest.
- All 17 entries covered by the artifact \`SHA256SUMS\` passed \`sha256sum --check\`.
- Gzip integrity check passed; compressed image hash matched the manifest.
- Full 7,948,206,080-byte decompression and independent SHA256 calculation matched the raw-image manifest.
- Protective MBR signature/type verified (\`55 aa\`, type \`0xee\`).
- Primary and backup GPT header signatures, CRC32 values, reciprocal current/backup LBAs, and partition-entry-array CRC32 values verified. Both partition-entry arrays were byte-identical.
- GPT partition verified as \`PANTHER_BOOT\`, start LBA 32768, end LBA 15523806, matching the frozen SU08G image geometry.
- ext4 superblock magic \`0xef53\`, 4096-byte block size, and 1,936,379-block filesystem geometry verified.
- Raw U-Boot region at LBA 16384 (8 MiB) independently hashed to the frozen JP-TvBox U-Boot SHA256 \`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce\`.
- G5-A1 to G5-A2 textual DTS diff contains only the two intended status changes: MDIO \`disabled -> okay\`, PHY address 0 \`disabled -> okay\`.
- Kernel Image/config hashes match the frozen G5-A1 inputs. Kernel config contains \`CONFIG_STMMAC_ETH=y\`, \`CONFIG_PHYLIB=y\`, and \`CONFIG_REALTEK_PHY=y\`; \`CONFIG_STMMAC_SELFTESTS\` is absent/unset (not built/enabled).
- Workflow logs show pre-U-Boot \`e2fsck -fn\` completed all five passes without filesystem errors; the final image read-only/no-replay mount and boot-payload comparisons completed successfully. \`sgdisk -v\` reported no GPT problems, with only the known non-2048-sector-aligned partition-end caution.

### 11.3 Conclusion and boundary

**PASS — G5-A2 PREPARE-ONLY image package integrity and structural audit.** The artifact is internally consistent and suitable to retain as the candidate for the next separately authorized runtime validation.

This is not a runtime PASS: no Panther hardware was accessed, no TF/eMMC was written, and no boot was attempted. PHY address/ID detection and RTL8211F driver binding remain NOT VERIFIED on hardware. No interface UP, PHY config_init, MAC-PHY attach, link negotiation, DMA, TX/RX, or DHCP was performed. The expected MDIO/PHY probe side effects remain the scope to review before any physical boot.

No physical-media write or hardware authorization is granted by this artifact audit. G5-A2 remains a narrowly bounded preparation for G5-A2 runtime verification; original G0–G10 sequencing and all G6/G7/ABCD tests remain unchanged.

## 12. G5-A2 实机运行验证（2026-11-30）

本节更新 §11.3 的 PREPARE-ONLY 阶段状态：§11.3 记录的是实机启动前的状态；本节记录随后用户在 SU08G 上完成烧录、启动后的实机证据。原始会话记录逐字保存于 [G5-A2 runtime session transcript](./PANTHER-X2-PROJECT-A-G5-A2-RUNTIME-SESSION-RAW-20261130.log)。

### 12.1 启动资产与日志归属

- 用户确认将 G5-A2 PREPARE-ONLY 镜像烧录至 SU08G 并插卡启动。
- 对应构建来源：Actions run `46399570051` / job `141782218920` / artifact `15369083237`；ZIP SHA256 `6a03c6a8a4c3ee5fee681326393b5459f5949a33381e9fe6da7461f76d17baed`；压缩镜像 SHA256 `70c314cd78e63edb06e78f12be3e9b955190f720f74dc24346fb7e4c3264d331`；解压 raw image SHA256 `6658f5c01c581b8c9e05e9d554e01aec6d7fa64aa4462aed302765ca47f1f40c`。
- 包内实际 boot payload 使用 G5-A2 DTB，SHA256 `5f78520e7948e3c13a9e500c021d72f1e3a80558cac4a0fb524de2801af284f0`；复用的 Image SHA256 `97219737708f01ac5e5ff4f4690415891923802c55cc0a2eacb68eb3cbf9f7d7`。
- 实机内核 banner：Linux `6.18.63+`，`#1 SMP Mon Nov 30 05:51:10 UTC 2026`。这与冻结的 G5-A1/G5-A2 Image 构建输入一致。没有对已烧录 TF 做逐字节回读，因此不把运行时 banner 表述为介质 hash readback。
- UART 中 boot script 与 initramfs 的提示文字仍标记 G4-P1，并写有 GMAC/MDIO/PHY disabled。这些是 G5-A2 workflow 复用 G4-P1 frozen boot support 时遗留的标签，不是当前 DTB 状态的权威证据；不得仅凭这些文字将本次运行归类为 G4-P1。反过来，日志中的 GMAC probe 行也不能单独证明 MDIO/PHY 已注册；MDIO/PHY 的结论以本轮 sysfs 输出为准。
- UART 日志确认内核启动、Panther X2 识别及 `fe010000.ethernet` 的 DWMAC4/5 硬件探测、RGMII interface、TX/RX delay 和 32/32-bit DMA host/device width。它没有单独给出 PHY ID/driver binding 的决定性证据。

### 12.2 实机身份与 G5-A2 验收

| 项目 | 实机结果 | 结论 |
|---|---|---|
| Kernel | Linux 6.18.63+，#1 SMP Mon Nov 30 05:51:10 UTC 2026 | PASS |
| eMMC | CID `450100444634303332010f37d8066500`；`mmcblk0` size `61071360` sectors | 与冻结 DF4032 基线一致 |
| TF | SU08G；CID `035344535530384780b16ad9b700c15f`；`mmcblk1` size `15523840` sectors | PASS |
| PHY supply provider | `/sys/class/regulator/regulator.19/name=vcc_3v3`；state `enabled` | PASS（状态观察，不等于物理电压测量） |
| MDIO device | `stmmac-0:00` | PASS |
| PHY address / ID | address 0；`phy_id=0x001cc916` | PASS |
| PHY driver | driver symlink 指向 `RTL8211F Gigabit Ethernet`；uevent 含 `DRIVER=RTL8211F Gigabit Ethernet` | PASS |
| modalias | 单独的 `modalias` sysfs 文件不存在；uevent 提供 `MODALIAS=of:Nethernet-phyT(null)Cethernet-phy-ieee802.3-c22` | 非阻塞观察项 |
| Ethernet interface | `eth0/operstate=down`；flags `0x1002`（IFF_UP 未置位） | PASS |
| mounts | 仅 `rootfs`、`proc`、`sysfs`；无持久化文件系统挂载 | PASS |

**G5-A2 四项验收全部实机 PASS：** MDIO bus 注册、PHY address 0 枚举、PHY ID `0x001cc916` 识别、RTL8211F driver probe/bind。接口保持 DOWN。没有执行 `ip link set eth0 up`、`ethtool`、手动 MDIO 读写或网络发送测试。

eMMC 与 TF 均被 Linux 枚举，但没有持久化文件系统挂载；本轮 shell 核验命令均为只读。该证据不应扩写成对整个启动链所有潜在 block write 的独立硬件 trace。

### 12.3 启动日志中的非阻塞观察项

以下信息均保留原文，不在 G5-A2 通过后顺手扩大修复范围：

- BL31 报告未提供 OP-TEE，并出现 `opteed_fast` runtime service 初始化错误；启动继续进入 U-Boot 和 Linux。
- U-Boot 报告 `failed to find reset-gpios property`、FIT/DTB 探测失败信息；随后成功从 TF 的 `mmc 1:1` 找到并执行 `/boot.scr`，最终启动 Linux。
- U-Boot FDT logo 路径出现 `FDT_ERR_BADOFFSET` / framebuffer logo reserve 提示。
- DRM 报告 `No available vop found`；本阶段没有显示输出验收目标。
- USB2 PHY 出现两次 `Runtime PM usage count underflow`。
- SCMI 报告一次 `Malformed reply`，随后继续报告 SCMI protocol 信息。
- SDHCI 在 HS200/HS400 模式下三次报告不能将时钟降至 52MHz 以下；eMMC 随后仍成功枚举为 DF4032。
- PSCI checker 的 CPU hotplug tests 报告 PASS；suspend tests 因各 CPU cpuidle unavailable 而未能启动。
- GMAC probe 有 `IRQ sfty not found` 信息；DWMAC4/5 ID/capability 读取及后续系统启动成功。

提供的日志中未见 kernel oops/panic。以上项目均作为后续可追踪观察项，不构成 G5-A2 的失败条件；除非后续阶段证据显示它们与目标路径存在直接因果关系，否则不修补、不重复测试。

### 12.4 阶段状态与边界

- G5-A1 probe-only：已 PASS。
- G5-A2 MDIO/PHY enumeration + ID + RTL8211F driver probe/bind：**实机 PASS / COMPLETE**。
- G5-A2 不证明 PHY `config_init`、MAC-PHY attach、link negotiation、carrier、DMA ring/IRQ、TX/RX、DHCP 或真实物理 TX。
- 125MHz 外部时钟来源/波形仍未验证；不能由 PHY ID 成功推断时钟有效。进入后续接口开启/DMA 阶段前，必须按原 G0–G10 计划复核此项及 G6 准入条件。
- G6 尚未开始；G6、G7 和 ABCD 同帧端到端证据链保持原名称、职责、顺序与验收边界，不因 G5-A2 PASS 而跳过或合并。
- 本次没有修改内核、DTB、驱动、Kconfig、workflow 或设备配置；没有写 eMMC，没有触碰 SN64G。

