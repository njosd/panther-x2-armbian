# Panther X2 Project-A G2 Stock PMIC Runtime Result — 2026-11-29

## Result

**G2 single-session boot: PASS. RK809 parent/MFD bind: PASS. RTC/PWRKEY child registration: PASS. RK809 regulator-provider exclusion: PASS. GMAC1 DT disable state: PASS. RAM-only runtime boundary: PASS. Functional RTC accuracy and physical PWRKEY behavior: NOT TESTED. External-stop/post-stop PMIC state: PENDING.**

This report records the user's first authorized G2 runtime session on the dedicated SU08G TF. The kernel reached the interactive RAM initramfs shell. No eMMC write was performed. No physical Ethernet TX was attempted.

## Candidate identity

- Kernel: Linux 6.18.63+
- Build timestamp from UART: Sun Nov 29 05:28:56 UTC 2026
- Machine model: Panther X2
- Kernel source pinned for G2: `ophub/linux-6.18.y` commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`
- PREPARE-ONLY image SHA-256: `ef4e6240a626beb8b40d9a971c162e52c50a604775737f4588e485acbb6a4415`
- G2 Image SHA-256: `2f08c095aa85d4572a45934bfe731c4dcba231b777a66124e603a342693f4c7e`
- G2 DTB SHA-256: `b45a35e2d9c783df33fcdfd91ecac702915bd1601a64505d2a4d751ed6e5fbeb`

The user confirmed the SU08G card had been read, written and inserted; UART was connected and the board was powered for this explicitly authorized single session.

## Runtime observations

### Boot and platform

- U-Boot reported `PMIC: RK8090 (on=0x40, off=0x00)`.
- Linux 6.18.63+ booted on the Panther X2.
- Four CPUs came online; reported memory was approximately 4 GiB.
- Kernel reached `Run /init as init process` and an interactive shell prompt.
- No kernel panic or reboot was present in the supplied boot log.

### RK809 parent and MFD

Read-only sysfs inspection showed:

- I2C client `0-0020` exists.
- `/sys/bus/i2c/devices/0-0020/driver` resolves to `/sys/bus/i2c/drivers/rk8xx-i2c`.
- PMIC device tree node exists at `/sys/firmware/devicetree/base/i2c@fdd40000/pmic@20`.
- MFD child devices include:
  - `rk808-rtc.5.auto`
  - `rk805-pwrkey.4.auto`
  - `rk808-regulator.3.auto`
  - `rk817-codec.7.auto`
  - `rk808-clkout.2.auto`
  - `rk817-charger.8.auto`

This confirms the RK809 I2C parent driver bound and the MFD core created its child devices. Child creation alone does not imply each child driver bound.

### RTC and PWRKEY

- Boot log: `rk808-rtc ... registered as rtc0`.
- `/sys/class/rtc/rtc0` links into the RK809 RTC child.
- Boot log: `input: rk805 pwrkey ...`.
- `/sys/class/input/input0` and `event0` link into the RK809 PWRKEY child.

Conclusion: RTC and PWRKEY child drivers registered their kernel interfaces. This session did not test RTC time accuracy, alarm behavior, physical key actuation, or key-triggered power behavior.

### RK809 regulator exclusion

- MFD child `rk808-regulator.3.auto` exists.
- `/sys/bus/platform/devices/rk808-regulator.3.auto/driver` does not exist.
- Regulator class entries observed:
  - `regulator.0`: dummy
  - `regulator.1`: `vbus-regulator`
  - `regulator.2`: `vcc5v0-sys-regulator`
  - `regulator.3`: FAN53555 at I2C `0-001c`
  - `regulator.4`: `vcc3v3-sys-regulator`
- No regulator-class entry points to I2C client `0-0020` or its RK809 regulator child.

Conclusion: **RK809 regulator provider did not bind/register**, as intended. Do not misstate this as “there are no regulator providers”; other providers are present.

### GMAC isolation

- Runtime read of `/sys/firmware/devicetree/base/ethernet@fe010000/status` returned `disabled`.
- No physical Ethernet TX was attempted.
- The supplied output does not independently establish every MDIO/PHY child bind state; retain the static DTB/Kconfig checks for those subcomponents.

### RAM-only and storage boundary

- `/proc/partitions` showed only `ram0`.
- `/proc/mounts` showed `rootfs`, `proc` and `sysfs`; no persistent filesystem was mounted.
- Linux did not enumerate TF/eMMC block partitions in the supplied runtime output. U-Boot had loaded the kernel, DTB and initrd from TF before Linux started.
- No eMMC write was performed.

Conclusion: the observed Linux session remained in the RAM initramfs and did not mount persistent filesystems.

## Initramfs diagnostic defect

The boot log showed repeated errors such as:

```
/init: line 34: [: not found
/init: line 51: [: not found
/init: line 81: [: not found
/init: line 97: [: not found
/init: line 103: [: not found
/init: line 109: [: not found
```

The frozen static BusyBox does not provide the `[` applet. Therefore conditional checks in `/init` that rely on `[` did not execute correctly. Any subsequent script-generated claims such as “device-tree model unavailable”, “sysfs network class unavailable”, “RTC class unavailable”, “input class unavailable” or “I2C device bus unavailable” are invalid false negatives. The direct read-only sysfs checks performed manually later in the session supersede those script messages.

Action for a later candidate: fix the initramfs diagnostic script by including the required BusyBox applet or rewriting the tests using supported shell syntax, then add a build-time assertion that the script's required applets exist. Do not repeat the physical G2 probe merely to compensate for this script defect; the relevant runtime facts were obtained manually.

## Other boot warnings / observations

- USB2 PHY runtime PM usage-count underflow warning appeared twice before xHCI host initialization. Record for later USB-specific investigation; not a G2 PMIC pass/fail item.
- DRM reported no available VOP for the display subsystem. Consistent with the headless test scope; not a G2 PMIC blocker.
- ARM SCMI reported a malformed reply / SOC_ID not implemented. Record separately; not a G2 PMIC blocker.
- `psci_checker` reported CPU hotplug checks and suspend-test attempts; it did not report that the system actually entered suspend. Regardless, no intentional suspend/resume command was issued during this session.

## PMIC side-effect and session-stop boundary

G2 intentionally exercised RK809 probe and child registration, which includes PMIC register accesses/writes as established by the static source review. This was not a passive read-only PMIC test.

No manual PMIC register writes, regulator operations, RTC set-time operation, physical PWRKEY press, suspend, hibernate, reboot, shutdown or poweroff was performed.

The board's DC input is user-confirmed as its sole power source; USB-UART back-power is user-confirmed absent. The agreed external stop action is removal of the sole DC input. The user has not yet supplied the post-removal observation in the runtime evidence recorded here.

Until external stop and post-stop observation are recorded, PMIC retained state/recovery behavior remains **UNKNOWN / NOT VERIFIED**. Do not automatically repeat the probe, retry boot, or proceed to G3. After external stop, keep PMIC state marked UNKNOWN unless separately assessed.

## Result matrix

| Check | Result |
|---|---|
| Kernel boots to RAM initramfs shell | PASS |
| RK809 I2C parent binds to rk8xx-i2c | PASS |
| RK809 MFD children created | PASS |
| RTC child registers rtc0 | PASS |
| PWRKEY child registers input interface | PASS |
| RK809 regulator child driver absent | PASS |
| RK809 regulator provider absent from regulator class | PASS |
| Other regulator providers absent | NOT CLAIMED; several are present |
| GMAC1 DT status disabled | PASS |
| MDIO/PHY runtime state fully enumerated | NOT FULLY VERIFIED |
| Persistent filesystem mounted | NO |
| Linux TF/eMMC block enumeration | NOT OBSERVED |
| RTC accuracy/alarm functional test | NOT TESTED |
| Physical PWRKEY actuation test | NOT TESTED |
| Physical Ethernet TX | NOT TESTED |
| Initramfs conditional diagnostics | INVALID due missing `[` applet |
| Post-DC-cut PMIC state/recovery | PENDING / UNKNOWN |

## Session closure observation (user report, 2026-11-29)

- User reports that the sole DC input was removed.
- UART disconnected after DC removal.
- This matches the pre-agreed external stop action.
- No Linux shutdown/reboot/poweroff, suspend/hibernate, or physical board-button action was used for session stop, per the user's report.
- PMIC retained state and complete rail-discharge behavior remain **UNKNOWN / NOT VERIFIED**. UART disconnection alone does not prove complete discharge or PMIC reset.
- No automatic retry or second probe is authorized. Do not power the board back on as part of this session.

## Next step

1. Treat the single G2 hardware session as closed; retain PMIC state as UNKNOWN.
2. Update the initramfs diagnostic script and applet checks in a future build, without changing unrelated kernel/DTB variables.
3. Review the G2 report/checklist and only then decide the next controlled Project-A step. G3 and network TX remain out of scope until separately planned and authorized.
