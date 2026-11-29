# Panther X2 Project-A G2-PROBE admission checklist (updated 2026-11-29)

## Status

**G2 build-only: PASS. PREPARE-ONLY packaging: PASS. G2-PROBE: BOOTED; runtime observation completed; external-stop/recovery record pending.**

This checklist now includes the first G2 hardware runtime observation on the dedicated SU08G TF. The candidate was written to SU08G and booted with explicit user authorization. No eMMC write was performed. The runtime result is recorded in `PANTHER-X2-G2-STOCK-PMIC-RUNTIME-RESULT-20261129.md`.

Fixed Linux source: `ophub/linux-6.18.y` commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`.

Related reports:
- `PANTHER-X2-G2-STOCK-RUNTIME-FINAL-STATIC-ADMISSION-REVIEW-20261129.md`
- `PANTHER-X2-G2-STOCK-RUNTIME-BUILD-RESULT-20261129.md`
- `PANTHER-X2-G2-PREPARE-ONLY-PACKAGING-RESULT-20261129.md`

## 1. Frozen candidate identity

### G2 build-only

- Workflow run: `46228139304`
- Job: `141237704764` — success
- Artifact: `panther-x2-g2-stock-runtime-candidate-build-only`
- Artifact ID: `15297477384`
- Artifact ZIP SHA-256: `d35bbb36d0eace96854568d63354c481dd8f5cd6cf280baa150d2aab3d0bdcea`
- Kernel Image SHA-256: `2f08c095aa85d4572a45934bfe731c4dcba231b777a66124e603a342693f4c7e`
- Kernel config SHA-256: `2e30ea96a0ad67e6d1ca53c45aafdc1b65cdffe2693bcbe0a9c21f28fee6c9b6`
- G2 DTB SHA-256: `b45a35e2d9c783df33fcdfd91ecac702915bd1601a64505d2a4d751ed6e5fbeb`

### PREPARE-ONLY package

- Workflow run: `46230663621`
- Job: `141245499017` — success
- Artifact: `panther-x2-project-a-g2-stock-runtime-PREPARE-ONLY`
- Artifact ID: `15297363674`
- Artifact ZIP SHA-256: `62dead5d3f394e8ea3b56885baff2de32f07e5011a67c0a8263361138296f87a`
- Uncompressed image SHA-256: `ef4e6240a626beb8b40d9a971c162e52c50a604775737f4588e485acbb6a4415`
- Compressed image SHA-256: `3f688313d700ca5294e1df7f94c43b97b586fc0ec2677dbfddf71ce8ab2ed187`
- Exact image size: `7948206080` bytes; 512-byte sectors; 15,523,840 sectors.
- Target geometry is for dedicated SU08G nominal 8 GB TF only.
- Frozen static BusyBox SHA-256: `2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`
- uInitrd SHA-256: `d1a9a14235ebe62d39552065c0be1001f3cab44a133308a74f5cdb988b969581`
- boot.scr SHA-256: `7b1a60101653719ea1cec406485ddd3c7f6c111ca530362c81c1b8064fe15169`
- JP-TvBox U-Boot proper SHA-256: `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`

Artifact retention expiry reported by GitHub: 2026-12-29. Recheck availability and hashes if the candidate is used after download or re-packaging.

## 2. Preconditions before any future authorization request

- [x] G2 build workflow completed successfully from pinned source and frozen R1 artifact.
- [x] Formal G2 build artifact SHA256 inventory verified by package workflow.
- [x] Independent PREPARE-ONLY packaging workflow completed successfully.
- [x] Final runtime image, Image, DTB, uInitrd, boot.scr, boot.cmd, BusyBox and U-Boot hashes recorded.
- [x] Candidate DTB checked: RK809 node `okay`; GMAC1/MDIO/RTL8211F disabled; SDIO/Wi-Fi disabled; TF/eMMC and USB host boundary checked.
- [x] Final Kconfig checked: RK8xx MFD/I2C, RTC and PWRKEY built-in; `CONFIG_REGULATOR_RK808`, RTC HCTOSYS/SYSTOHC, GMAC/MDIO/PHY and USB NIC drivers absent.
- [x] User reports SU08G was read, written and inserted for this authorized G2 session. SN64G and eMMC remained out of scope; no eMMC write was performed.
- [x] UART connected and complete boot/runtime output supplied by user. Capture storage location was not independently established in this conversation.
- [x] User-confirmed hardware conditions: DC input is the Panther X2 board's sole power source; USB-UART does not back-power the board. These are user confirmations, not independently measured by this review.
- [x] External emergency-stop source identified from user-confirmed topology: remove the sole DC input supply. USB-UART back-power is user-confirmed absent. This defines the external stop action; it does not claim a measured discharge time or immediate PMIC state reset.
- [x] Define the administrative post-stop rule: preserve the final UART log and stop timestamp; after external DC removal or any abnormal termination, mark PMIC state UNKNOWN, do not invoke another PMIC transition, and do not automatically re-run G2. Any later probe requires a fresh review and separate explicit authorization. This rule does not claim that PMIC state has been electrically verified or reset.
- [x] Exact frozen candidate and single G2 boot/probe session explicitly authorized by user in chat.
- [x] Separate explicit user authorization obtained before G2 boot. Authorization was limited to this single G2 session; it does not authorize retries or G3.

Any changed input hash, DTB status, config option, boot chain, target media or physical power arrangement invalidates the corresponding review and requires re-review.

## 3. Probe-time side-effect inventory

| Stage | Source behavior | Expected effect / evidence | Risk handling |
|---|---|---|---|
| I2C client bind | OF compatible selects RK809 variant; regmap initialized | I2C regmap access begins; this path does not independently reread silicon ID | Record exact driver bind and error status |
| MFD IRQ setup | `devm_regmap_add_irq_chip()` | IRQ mask/status reads, conditional ACK, mask-register RMW and parent IRQ setup | Not read-only; no manual register restoration |
| MFD pre-init | `rk817_pre_init_reg[]` applied by `regmap_update_bits()` | RTC_STOP, codec setup, GPIO IRQ polarity, thermal thresholds and related register updates | Partial failure may leave earlier writes in place |
| MFD child creation | RK809/RK817 cell table instantiated | clkout, regulator, PWRKEY, RTC, codec and charger child devices are created as MFD devices | A child device existing does not prove its driver bound |
| RTC child bind | RTC probe updates RTC control then writes RTC status mask | RTC_STOP cleared, READSEL selected, RTC status W1C bits acknowledged; alarm IRQ requested | This is a PMIC write. Alarm IRQ can later write RTC status ACK |
| PWRKEY child bind | Requests fall/rise IRQs and registers input device | IRQ requests and input device appear; IRQ framework may program/unmask IRQ state | Observe only; do not press/hold power key as a test |
| Regulator child | MFD cell exists, but `CONFIG_REGULATOR_RK808` is intentionally absent | No RK809 regulator provider/descriptor should register | Verify no regulator provider appears; do not infer from absence of consumer only |
| Sys-off registration | Panther DT has `rockchip,system-power-controller`; 6.18 accepts this property | Power-off and RK809 restart handlers registered | Registration alone does not invoke them; invoking them is forbidden |
| Shutdown callback | I2C driver's shutdown callback calls `rk8xx_shutdown()` | RK809 writes `RK817_SYS_CFG(3)` sleep-pin function bits | Normal kernel shutdown/reboot is forbidden during the probe |
| Suspend/resume | PM callbacks write `RK817_SYS_CFG(3)` | Sleep-pin function changes | Suspend/hibernate forbidden |

The candidate is an intentional PMIC probe/write candidate, not a passive read-only diagnostic.

## 4. Stop and recovery constraints

Forbidden during any future G2-PROBE session:
- `poweroff`, `halt`, `reboot`, `shutdown`, kernel restart, suspend or hibernate;
- exiting PID 1's interactive shell as an assumed safe stop;
- triggering the physical board button or PMIC power key as a stop test;
- regulator operations or manual PMIC writes;
- automatic retry, unbind/rebind, module reload, register restore scripts, or continuing to G3 after partial failure.

Reason: `rk8xx_i2c_driver.shutdown` invokes `rk8xx_shutdown()` unconditionally for a bound RK809; this writes `RK817_SYS_CFG(3)`. Suspend/resume callbacks also write that register.

### External stop action and post-stop state

User-confirmed hardware conditions:
- DC input is the Panther X2 board's sole power source.
- The USB-UART adapter does not back-power the board.

These are user-reported hardware confirmations. They close the alternate-supply-path question for this review. The external emergency-stop action for a G2 RAM-only session is therefore to remove the sole DC input supply. No other power connector, button, pad or shorting point is involved or prescribed.

This defines how external power is removed; it does not claim a measured capacitor-discharge interval, that every rail reaches 0 V instantaneously, or that all PMIC retained state is cleared. Those are post-stop electrical/recovery observations, not prerequisites for identifying the external stop action. Do not spend further effort tracing each DC-derived rail for source identification.

The board button is documented as a SARADC Channel 0 Loader-mode button, separate from the RK809 PWRKEY Linux input path. It must not be treated as a power switch or a safe shutdown control.

After an externally stopped or abnormal session:
1. Preserve the complete UART capture, final visible console state and stop timestamp.
2. Record that the sole DC input was removed externally (or record the actual abnormal termination if different).
3. Mark PMIC state **UNKNOWN**. Do not claim that all PMIC registers or retained state were restored.
4. Do not automatically re-run G2, issue PMIC writes, or proceed to G3. A later session requires a separate review and explicit authorization.

This is an administrative containment rule, not a measured discharge procedure. No specific wait interval or PMIC-clear behavior is claimed.

This is not blanket advice to abruptly remove power from a normally operating system. The candidate is RAM-only and `/init` does not mount persistent filesystems, but PMIC hardware state is a separate concern.



### Previously uploaded user PCB photos — retrospective review (2026-11-21)

The user had already supplied the actual Panther X2 / BROWAN H1GW V04 board images in the 2026-11-21 project conversation. Do not ask the user to upload the same board-wide images again.

Recorded observations from that photo review:
- Front/top image: PCB marking `BROWAN_H1GW_V04`, date `2021/10/28`, and additional silkscreen `D1217 1701W KLT`; DC input is at the right side, SoC heatsink near the center, TF/SD area toward the upper-right, and USB connectors are visible. A four-pin header is marked `GND/SDA/SCL/VCC`; the VCC direction/function was not established and it is not treated as an alternate power input, consistent with the user's confirmation that DC is the sole supply.
- Back image: central-left SoC BGA fanout, vias, passive networks and test/position pads were visible. No clearly identifiable large active power-switch IC, eMMC-specific load switch, reset controller or boot-source selector could be established from appearance alone. Internal-layer connectivity could not be traced.
- Front-side close-up: the upper of two independent packages near the SoC was identified from its marking as SanDisk `SDINADF4-32G` (32GB eMMC 5.0); the lower nearby IC remains unidentified. A visible `2R2` inductor and adjacent controller IC with multiple capacitors form a plausible DC-DC converter cluster. Its controller marking, input/output rails, power-good/enable signals and downstream load remain unverified; it cannot yet be tied to RK809 input or any named DTS rail.
- The photo review did not establish the DC jack's downstream power path, PMIC input rail, regulator topology, capacitor discharge time, or which rails remain energized after DC removal.

Evidence status:
- The user now confirms DC input is the sole board power source and USB-UART back-power is absent. These confirmations close the question of alternate external supply paths.
- The already-uploaded photos are still useful visual evidence, but do not justify inferring electrical connectivity or residual-power behavior.
- No need to repeat whole-board photography. Any further image review should be limited to already uploaded close-ups if available; do not ask for a duplicate upload. A new close-up should only be requested if a specific component marking or trace is unreadable and the missing detail materially affects the conclusion.


### Additional user-uploaded close-up review (IMG_2449.jpeg, 2026-11-29)

The newly supplied close-up is an Ethernet-area image, not a DC-DC/2R2 power-converter close-up.

Directly visible:
- PCB silkscreen `H1GW_V04` and date fragment `10/28`.
- `ETH` silkscreen beside a multi-pin IC. Its package marking includes a logo-like graphic and faint characters, but the full part number is not reliably legible; do not assign an exact model from this image.
- A second square IC and a row of passive components are visible nearby.
- A white board connector and several test/component pads are visible.
- The edge of the SoC heatsink appears at the opposite side of the image.

This image does not show a clearly readable `2R2` inductor or the DC-input power-conversion path. It must not be used to identify the DC-DC controller or infer power-rail connectivity. The earlier priority to identify the controller next to `2R2` remains dependent on the separate, previously uploaded power-area close-up, not this Ethernet image.


### DC-input power-stage close-up review (user upload, 2026-11-29)

The newly uploaded image `IMG_92CCC0C7-B38B-44DD-B129-A52800D677C1.jpeg` clearly covers the DC jack and nearby power-conversion area. After rotation/cropping, the following markings/components are legible:
- DC input jack, with nearby diode marked `SS34`.
- One electrolytic capacitor marked `100 25V VT` near the DC-input region.
- Two distinct power inductors marked `6R8` and `4R7`.
- Each inductor is adjacent to a small multi-pin controller IC and surrounding passive components.
- Two additional electrolytic capacitors are marked `100 10V VT`, one near each inductor region.

Assessment:
- The layout strongly supports at least two switching-converter stages in the DC-input power area.
- The exact controller IC part numbers are not readable in this image.
- The exact input/output nets, output voltages, enable/power-good signals, and downstream loads are not established by visual proximity. These details are not required to establish the board-level supply-source boundary for G2.
- All board power-conversion stages derive their input from the single DC input, as confirmed by the user. Do not spend G2 admission effort mapping each converter output to individual loads unless a later test specifically requires it.
- The `SS34` marking identifies the visible diode package marking; its exact circuit role/orientation is not established from this photograph alone.

This image materially advances the visual power-stage inventory. It does not validate DC-removal discharge behavior or PMIC retained-state behavior. No physical test is authorized by this photo review.

### Power-topology evidence review (2026-11-29)

Read-only review of the existing P2 board report and G0 RK809/regulator reports, plus a targeted public search for H1GW V04 schematics, did not locate a board-revision-matched schematic, PCB netlist, BOM or traceable power-tree document.

Evidence boundaries:
- The user confirms DC input is the board's sole external power source and confirms USB-UART does not back-power the board. These are user-reported hardware conditions, not independently measured by this review.
- Existing top-side H1GW V04 imagery shows the DC input and some power components, but cannot establish the DC jack path, PMIC input rail, regulator enable dependencies, capacitor discharge behavior or residual rail timing.
- Existing Panther DTS describes a software regulator topology: `vcc3v3_pmu` maps to RK809 LDO_REG6 (DTS says 3.3 V, always-on/boot-on); `vcc_3v3` maps to RK809 SWITCH_REG1 and is referenced by VCCIO5 and GMAC1 PHY supply. These phandles and constraints are software intent, not proof of PCB wiring or measured voltage.
- G0 static review found RK809 MFD pre-init writes but no direct SWITCH_REG1 enable/selector entry in that pre-init table. Stock regulator registration/constraint application is a separate stage with potential rail side effects.
- G2 deliberately omits `CONFIG_REGULATOR_RK808`; therefore the G2 candidate does not include the RK809 regulator provider probe/constraint application path. This narrows G2's software-side rail-control surface, but does not prove board power behavior after DC removal or rollback of PMIC state.

Current conclusion:
- Alternate external supply path: user-confirmed absent.
- DC is the sole supply and disconnecting DC is the external power-cut action: **USER-CONFIRMED**.
- Exact post-cut discharge time / PMIC retained-state behavior: **NOT VERIFIED**; not a reason to continue mapping individual DC-derived rails.
- No connector, button, test pad, shorting point or wait interval is prescribed by this review.

## 5. Additional runtime boundaries

- Boot chain: existing eMMC SPL -> TF JP-TvBox U-Boot proper -> TF Image/uInitrd/DTB -> RAM initramfs.
- The existing eMMC SPL must be read to start this chain; no eMMC write is part of the PREPARE-ONLY package or authorized by this checklist.
- Kernel block/MMC and USB host support remains enabled; TF/eMMC and USB host devices may enumerate.
- `/init` mounts procfs/sysfs only and does not mount persistent filesystems. This reduces filesystem risk but does not prove that block devices will not enumerate.
- `CONFIG_DEVTMPFS_MOUNT=y` provides automatic devtmpfs mounting; the init script does not mount devtmpfs itself.
- GMAC1/MDIO/RTL8211F and USB network adapters are excluded. No physical Ethernet TX is tested.
- No network validation, NPU validation, or Immich workload is part of G2.

## 6. Stop conditions and required evidence

Do not proceed further with PMIC observation if any of the following occurs:
- I2C controller, RK809 parent IRQ, regmap, MFD core or either expected child fails to bind;
- unexpected child driver, regulator provider, GMAC, MDIO, PHY or USB network adapter appears;
- kernel warning, lockup, repeated IRQ storm, unexplained reset, unexpected rail/power behavior or serial-console loss occurs;
- persistent media is unexpectedly mounted or any write activity to persistent media is observed;
- observed state differs from the frozen candidate's expected DTB/Kconfig/runtime boundary.

Minimum evidence:
- Before boot: target-media identity, candidate SHA256 manifest, boot chain/U-Boot environment, power source topology, UART readiness and capture location.
- During boot: complete UART log; I2C controller and RK809 MFD bind result; RTC/PWRKEY child bind; IRQ observations through approved non-destructive interfaces; regulator provider absence; GMAC/MDIO/PHY and USB NIC absence; mount table and block-device enumeration.
- Before stop: final UART log/timestamp, process and mount state, explicit record of whether probe completed or failed partway.
- After stop: exact externally applied power-removal method and board behavior; PMIC state marked UNKNOWN.

## 7. First hardware runtime observation (2026-11-29)

See `PANTHER-X2-G2-STOCK-PMIC-RUNTIME-RESULT-20261129.md` for the complete transcript-derived report. Summary:

- G2 kernel 6.18.63 booted from the SU08G TF boot chain into the RAM initramfs interactive shell.
- I2C device `0-0020` exists; its `driver` symlink resolves to `rk8xx-i2c`.
- MFD children `rk808-rtc.5.auto`, `rk805-pwrkey.4.auto`, and `rk808-regulator.3.auto` were created.
- RTC class `rtc0` and input `input0/event0` are registered under the PMIC child path.
- RK809 regulator child has no `driver` symlink; regulator class contains only fixed rails, dummy, and FAN53555 at I2C address `0-001c`, with no RK809 provider.
- GMAC1 DT `status` reads `disabled`. No physical Ethernet activation/TX was performed.
- `/proc/partitions` showed only `ram0`; `/proc/mounts` showed rootfs, proc and sysfs only. No persistent filesystem was mounted.
- The original `/init` diagnostics were partly invalid because the static BusyBox image lacks the `[` applet. Reported `node absent` / `class unavailable` messages from those failed tests are false negatives and must not be used as hardware conclusions. Fix the diagnostic script/applet in a later build before relying on its conditional checks.
- `/sys/class/regulator` is not empty: regulator entries exist for `vcc3v3-sys-regulator`, `vbus-regulator`, FAN53555 (`0-001c`) and dummy. The RK809 regulator provider specifically remained absent as intended.
- The PMIC was probed and register writes were expected/occurred by design. No RTC read/write test, PWRKEY press test, suspend, shutdown, reboot, manual PMIC write or regulator operation was performed.
- External DC removal and post-stop observation have not yet been reported. Until then, this session's PMIC retained state is not characterized.

## 8. Gate result

| Item | Result |
|---|---|
| Software side-effect inventory | STATICALLY REVIEWED |
| G2 build-only | PASS |
| PREPARE-ONLY package | PASS |
| Image integrity / GPT / read-only filesystem verification | PASS; end-of-partition alignment caution retained in packaging report |
| RTC/PWRKEY probe behavior | RUNTIME REGISTERED: RTC0 and PWRKEY input child observed; no functional time/key test |
| RK809 regulator exclusion | RUNTIME PASS: child device exists but no driver binding; no RK809 regulator provider in regulator class |
| GMAC isolation | RUNTIME PASS for GMAC1 DT status `disabled`; no physical TX performed. MDIO/PHY child status/bind not independently fully enumerated in supplied output |
| Alternate supply paths | USER-CONFIRMED: DC is sole supply; USB-UART back-power absent |
| External emergency-stop action (remove sole DC input) | USER-CONFIRMED / DEFINED |
| Post-stop administrative containment rule | DEFINED; preserve log, mark PMIC UNKNOWN, no automatic retry |
| Actual discharge timing / PMIC retained-state clearance | NOT VERIFIED; no claim of reset or restoration |
| SU08G physical write | COMPLETED for this authorized G2 session (user-reported) |
| G2 candidate boot | COMPLETED: booted to interactive RAM shell |
| RK809/RTC/PWRKEY hardware probe | COMPLETED for one session; runtime observations recorded |

**Decision: G2 runtime observation completed; session closure pending external DC removal and recovery record.** Do not repeat the probe, retry the boot, or proceed to G3. The user-confirmed external stop is removal of the sole DC input. After DC removal, record observed behavior and mark PMIC state UNKNOWN; no automatic repeat. The `/init` diagnostic script must be corrected in a subsequent artifact before its conditional checks are trusted. eMMC remains untouched.
