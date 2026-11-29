# Panther X2 Project-A G2 stock-runtime final static admission review (2026-11-29)

## Scope and boundary

Read-only review of the fixed Project-A source revision `0c7247bc617ff4a005a174a565e8a656f635ea06` and Linux source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`.

Reviewed:
- `.github/workflows/build-panther-x2-g2-stock-runtime.yml`
- `.github/workflows/package-panther-x2-g2-stock-runtime.yml`
- `scripts/panther-x2-g2/g2-stock-runtime.fragment`
- `scripts/panther-x2-g2-stock-runtime/init`
- Linux `drivers/mfd/rk8xx-core.c`, `drivers/mfd/rk8xx-i2c.c`, `drivers/rtc/rtc-rk808.c`, and `drivers/input/misc/rk805-pwrkey.c`

No workflow was dispatched. No artifact was built in this review. No device, PMIC, TF or eMMC was accessed or modified.

## 1. Frozen workflow inputs: existence confirmed

The build workflow's default R1 input is run `45611898629`; GitHub reports its `b2-1-r1-network-core` artifact ID `15023630465`, 210,059,326 bytes, not expired.

The package workflow's fixed B1 input is run `45328201244`; GitHub reports `panther-x2-b1-clean-ram-prepare-only` artifact ID `14890817693`, 220,412,608 bytes, not expired. Its separate `b1-busybox` artifact also exists.

This verifies artifact existence/retention only. It does not verify artifact contents afresh or prove either workflow has run successfully.

## 2. Build-only candidate isolation: static review

The candidate build workflow:
- pins Linux 6.18.63 source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`;
- downloads and hashes the frozen R1 config/DTB, then modifies only a working DTB copy;
- enables RK8xx I2C/MFD, RTC and PWRKEY built-in dependencies;
- explicitly rejects `CONFIG_REGULATOR_RK808`, RTC HCTOSYS/SYSTOHC, GMAC/STMMAC, MDIO/PHY, Bluetooth and wireless options;
- verifies required built-in objects/symbols and checks that GMAC1, MDIO and RTL8211F remain disabled;
- uploads the formal candidate only after the full job succeeds, with diagnostics-only upload on failure.

The package workflow independently rechecks the G2/B1 SHA256 inventories, Kconfig boundaries, DTB status, storage/USB/UART boundaries and final image structure. It assembles an image on the hosted runner and labels it PREPARE-ONLY; it contains no physical-media write step.

Static workflow review: **PASS WITH THE G2-PROBE WARNINGS BELOW**. This is not a build result.

## 3. Important PMIC lifecycle finding: orderly shutdown is itself a write path

The exact pinned Linux source has:

- `rk8xx_i2c_driver.shutdown = rk8xx_i2c_shutdown` in `drivers/mfd/rk8xx-i2c.c`;
- `rk8xx_i2c_shutdown()` unconditionally calls `rk8xx_shutdown()`;
- for RK809/RK817, `rk8xx_shutdown()` performs `regmap_update_bits()` on `RK817_SYS_CFG(3)`, applying `RK817_SLPPIN_FUNC_MSK` / `SLPPIN_DN_FUN`.

This shutdown callback is not conditional on whether the DT system-power-controller property was present. Therefore a normal kernel shutdown/reboot after successful PMIC binding can add a PMIC write even if the initramfs itself never calls a poweroff utility.

Separately, Panther's RK809 DT node carries the vendor-prefixed `rockchip,system-power-controller` property (the 6.18 driver accepts both vendor-prefixed and standard property names). Once the enabled node probes, `rk8xx_probe()` registers power-off and, for RK809, restart sys-off handlers. Registration itself does not write the poweroff/restart command registers; invoking those handlers does.

The PM driver also has suspend/resume callbacks:
- suspend: RK817_SYS_CFG(3), selecting `SLPPIN_SLP_FUN`;
- resume: RK817_SYS_CFG(3), selecting `SLPPIN_NULL_FUN`.

### Operational consequence

For a future separately authorized G2-PROBE session:
- do not invoke `poweroff`, `halt`, `reboot`, `shutdown`, suspend, hibernate, or any service that requests those transitions;
- do not treat exiting PID 1's interactive shell as a safe shutdown procedure;
- keep the serial console available and use an explicitly reviewed external power-removal procedure after evidence capture;
- after an abnormal stop, treat PMIC state as UNKNOWN until a fresh, explicitly authorized read-only assessment. Do not assume that a cold power cycle restores every PMIC register.

This is a software lifecycle constraint, not a recommendation to abruptly cut power during normal persistent-storage operation. The candidate's intended RAM-only root and absence of persistent mounts reduce filesystem exposure but do not establish PMIC register rollback.

## 4. Probe-time side effects remain expected

Enabling the RK809 node causes the MFD transport/core probe to execute. The core:
1. creates the regmap IRQ chip (including IRQ mask/status/ACK handling);
2. applies the RK817/RK809 pre-init table through `regmap_update_bits()`;
3. creates MFD child devices;
4. registers sys-off handlers when the system-power-controller property is present.

RTC and PWRKEY child drivers can then bind. RTC probe has its own control/status writes and alarm IRQ lifecycle. PWRKEY requests the PMIC child IRQ resources. The G2 fragment deliberately omits the RK808 regulator provider, so regulator registration/constraints are deferred to G3; this does not make the MFD probe read-only.

The G2 candidate is therefore an **intentional PMIC write/probe candidate**, not a passive diagnostic image.

## 5. Gate decision

| Gate | Decision | Reason |
|---|---|---|
| G0 Golden-first source audit | CONDITIONAL PASS | 6.1.65 original DTB binary member has archive identity/hash, but full binary extraction/re-diff is still missing |
| G2 workflow static review | PASS | Inputs, isolation assertions, artifact gating and packaging steps are internally consistent in source |
| G2 build candidate | NOT RUN | No new build run/artifact verified in this review |
| G2 package candidate | NOT RUN | No new PREPARE-ONLY image generated in this review |
| G2-PROBE | HOLD / NOT AUTHORIZED | PMIC writes are expected; lifecycle and recovery constraints require final preflight and separate explicit user authorization |

## 6. Next controlled step

The next software-only step is to finish a concise G2-PROBE admission checklist from the exact write inventory, including:
- each probe-time write/read/ACK category and trigger;
- RTC and PWRKEY child binding outcomes expected;
- proof that regulator provider remains absent;
- proof that no GMAC/MDIO/PHY device binds;
- forbidden system transitions and the externally controlled stop procedure;
- required pre/post observations and explicit UNKNOWN states.

Only after that checklist is reviewed should the independent build-only workflow be run. Build and package success still do not authorize writing SU08G or booting the candidate.
