# Panther X2 Project A — G4-P0 runtime admission review

Date: 2026-11-29

## 1. Decision

**Static admission review: CONDITIONAL DESIGN PASS; physical boot authorization: NOT GRANTED.**

G4-P0 build-only is PASS (Actions run 46255955206 / job 141328285867; artifact ID 15308592315). This review does not authorize writing SU08G, booting Panther X2, or performing any runtime probe.

G4-P full nine-supply mapping remains **NO-GO**. GMAC1/MDIO/PHY remain disabled and outside this stage.

## 2. Exact candidate boundary

Pinned kernel source: ophub/linux-6.18.y commit aee4e352a15d636cbc484f56819c6e59474dfd9f (Linux 6.18.63).

G4-P0 delta from the frozen G3 provider candidate:

- CONFIG_MFD_SYSCON=y
- CONFIG_REGMAP=y
- CONFIG_REGMAP_MMIO=y
- CONFIG_ROCKCHIP_IODOMAIN=y
- /syscon@fdc20000/io-domains/status = okay
- All nine supply properties absent: pmuio1-supply, pmuio2-supply, vccio1-supply ... vccio7-supply.

All other G3 isolation boundaries must remain unchanged, including GMAC1/MDIO/PHY disabled, RAM initramfs, no persistent filesystem mount, and no storage writes from the init script.

Candidate artifact:
- Name: panther-x2-g4-p0-iodomain-binding-only-build
- ID: 15308592315
- Artifact SHA256: 5e9c62de3d2b79a5338fdca392995d13e0ed4aa3357c1cac46d8ec065587ffef
- Image SHA256: c903a7a3a4125e956b2ed18ad29d63892dda2e48fd1a00db1eb2dbbb8a10a6c8
- DTB SHA256: c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8
- kernel.config SHA256: c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2

The artifact and all its internal manifest hashes must be rechecked after download, before any later physical session. Artifact expiry reported by GitHub is 2026-12-29; do not assume it remains available afterward.

## 3. Inherited G3 runtime effects — not read-only

A G4-P0 boot repeats the inherited G3 kernel startup and probe paths. G3's prior successful runtime observation is evidence about that earlier session, not a guarantee that a later boot has no side effects.

Inherited paths include:

- RK809 I2C client bind and regmap initialization.
- RK8xx IRQ-chip setup, including IRQ/status/mask register accesses and possible acknowledgements/mask updates.
- RK809 MFD pre-init register table writes.
- MFD child creation.
- RTC child probe and its control/status register operations.
- PWRKEY child IRQ/input registration.
- RK809 regulator provider probe/bind and regulator-core registration/constraint processing.

Therefore a G4-P0 session is not a passive read-only observation. Do not perform manual PMIC register writes, regulator enable/disable/set-voltage operations, RTC set-time/alarm operations, physical PWRKEY actuation, suspend/hibernate, reboot, shutdown, or poweroff as part of this stage.

Previously observed G3 facts remain historical: RK809 parent/MFD bound; RTC and PWRKEY interfaces registered; RK809 regulator provider bound in G3; GMAC1 disabled; RAM initramfs remained active. They must not be presented as new G4-P0 runtime evidence until a separately authorized session is performed.

## 4. G4-P0-specific runtime effects and non-effects

Expected if the exact candidate boots and probe succeeds:

1. OF platform population creates the IO-domain child platform device because its status is okay.
2. rockchip-iodomain binds and enters probe.
3. syscon_node_to_regmap() obtains the PMUGRF syscon regmap. In this configuration that may create an ioremap mapping and regmap object for the PMUGRF resource.
4. The driver iterates its nine optional supply names. Because all nine supply properties are absent, devm_regulator_get_optional() returns -ENODEV for each; the driver skips each entry.
5. With no configured supply and no RK3568 PMU .init callback, the IO-domain driver does not call regulator_get_voltage(), register supply notifiers, or call iod->write().

Important boundary: **PMUGRF mapping/regmap creation is expected; absence of IO-domain selector register read/write transactions is the design guarantee.** Do not describe this as “no MMIO access” or “no hardware side effects.”

The no-selector-transaction conclusion is conditional on the exact nine-property-free DTB and the audited Linux source commit. It does not establish that no other subsystem can ever access the PMUGRF address range; runtime system-wide MMIO bus tracing has not been performed.

## 5. Storage and network boundary

- Physical target, if separately authorized: dedicated SU08G 8 GB TF only.
- SN64G golden baseline: out of scope; do not insert or modify.
- eMMC: no writes; existing eMMC SPL is read by the boot chain. Do not alter eMMC partitions, boot areas, or user area.
- Boot chain remains existing eMMC SPL -> TF JP-TvBox U-Boot proper -> TF kernel/DTB/initrd -> RAM initramfs.
- Linux may enumerate enabled MMC/block devices; do not equate “no persistent mount” with “no block-device enumeration.”
- Do not mount persistent filesystems or run fsck, partitioning, formatting, image-writing, or block-device write tests.
- GMAC1/MDIO/PHY and all Ethernet TX remain disabled/not tested. No ABCD packet test.
- Wi-Fi/BT remain excluded.

## 6. Stop conditions

If a later separately authorized session is ever considered, stop further observation immediately on any of the following:

- Candidate identity/hash mismatch, unexpected boot chain, wrong media, or unexpected DTB/config state.
- Kernel panic, lockup, repeated unexpected warnings, IRQ storm, unexplained reset, or serial-console loss.
- IO-domain child fails to bind, unexpected supply appears, or any evidence suggests regulator voltage query or selector transaction occurred.
- Any unexpected PMIC/regulator behavior, unexpected power/rail behavior, or an operation would require manual register or regulator intervention.
- GMAC/MDIO/PHY becomes enabled or appears unexpectedly.
- Persistent filesystem mount or any persistent-media write activity.
- Any need to reboot, poweroff, suspend, hibernate, actuate the physical key, or repeat the probe to continue diagnosis.

Do not “repair” an unexpected state in-session by writing registers, unbinding/rebinding, module reload, retry, or a second boot. Preserve logs and stop.

## 7. External stop and recovery

The previously confirmed physical arrangement for G2 was: board DC input is the sole power source; USB-UART does not back-power the board; removal of the sole DC input is the external stop action. This is user-confirmed for that prior session and should be reconfirmed before any future session if the wiring has changed.

Do not claim a known discharge time or guaranteed PMIC reset. After external DC removal, retained PMIC/rail state is UNKNOWN unless independently established. No automatic retry or immediate second probe.

## 8. Preconditions still required before requesting authorization

- [ ] Re-download the exact artifact and verify its ZIP digest and internal SHA256SUMS.
- [ ] Confirm only SU08G is present as target media; SN64G remains untouched.
- [ ] Confirm no eMMC write path or persistent filesystem mount is introduced by the exact boot package/initramfs.
- [ ] Confirm UART capture and external DC stop are ready; reconfirm sole-DC/no-USB-UART-backpower topology.
- [ ] Prepare a one-session observation script limited to passive sysfs/procfs reads and UART output; no PMIC/regulator control interfaces.
- [ ] Predefine the expected IO-domain platform device/driver binding evidence and a clear stop response for missing/unexpected states.
- [ ] Obtain a new, explicit user authorization naming this exact G4-P0 artifact, SU08G target, one boot session, and the permitted observations.

No item in this checklist is an authorization by itself.

## 9. Current disposition

- G4-P0 static design: PASS.
- G4-P0 build-only: PASS.
- G4-P0 runtime admission: conditional design pass; operational preconditions remain unchecked.
- G4-P0 physical boot/probe: NOT AUTHORIZED / NOT PERFORMED.
- G4-P full mapping: NO-GO.
- GMAC1/MDIO/PHY and ABCD: not in this stage.
- TF/eMMC physical writes since this CI run: none.
- Panther hardware access since this CI run: none.

Next action: retain this as the admission-review draft and wait for a separate decision on whether to authorize a single G4-P0 session. Do not initiate hardware activity automatically.


## 10. Packaging prerequisite discovered during host-side review (2026-11-29)

The successful G4-P0 build-only artifact is **not a bootable TF package**. Inspection of the exact current G4-P0 workflow and artifact contract shows it uploads build outputs and audit logs (Image, System.map, vmlinux, kernel.config, DTB, manifests and SHA256 inventory), but does not produce a G4-P0 initramfs, uInitrd, boot.scr, complete SU08G image, or a bootable PREPARE-ONLY package.

The existing G2 PREPARE-ONLY packaging workflow is a useful audited template. It downloads frozen kernel and B1 boot-support artifacts, reuses the exact static BusyBox and JP-TvBox U-Boot proper, builds an initramfs, generates boot.scr, creates a runner-local image using the frozen SU08G geometry, verifies the image read-only, and uploads the result. However, it is G2-specific and must not be reused unchanged: it currently requires G2 config/manifest assertions and uses the G2 init script and G2 labels.

Required next controlled step: design a separate G4-P0 PREPARE-ONLY packaging workflow that consumes the exact successful G4-P0 build artifact plus the frozen B1 support artifact. Reuse the same BusyBox binary and JP-TvBox U-Boot proper by exact SHA256; do not rebuild them. Create a dedicated G4-P0 init script with explicit banner and passive evidence collection, ash -n validation, and applet-presence assertions. It must not expose PMIC/regulator control commands, mount persistent filesystems, write block devices, or change bootargs/boot chain. Its only additional runtime evidence should read the IO-domain node status, platform-device/driver binding, and syscon parent identity through sysfs/device tree; it must not read PMUGRF selector registers.

The packaging workflow must recheck the G4-P0 build artifact's internal SHA256SUMS and exact DTB/Kconfig invariants, verify B1 BusyBox and U-Boot hashes, assemble the TF image only on the GitHub runner, retain exact frozen SU08G geometry, run read-only image verification, and upload a PREPARE-ONLY artifact with complete manifest and SHA256SUMS. No physical TF write is part of packaging.

Update the admission checklist accordingly: the item “re-download exact artifact” means the eventual G4-P0 PREPARE-ONLY package (and its linked build artifact/provenance), not the current build-only artifact alone. Until that package exists and passes independent verification, the operational admission checklist cannot be completed and no hardware authorization should be requested.

Status correction:
- G4-P0 build-only artifact: exists and passes.
- G4-P0 bootable PREPARE-ONLY package: DOES NOT YET EXIST.
- G4-P0 initramfs/boot script packaging: NOT YET IMPLEMENTED.
- Hardware boot: NOT AUTHORIZED / NOT PERFORMED.


## 11. G4-P0 PREPARE-ONLY packaging implementation draft (2026-11-29)

Added a dedicated runtime init script and boot script:
- scripts/panther-x2-g4-p0-runtime/init (commit bcb80a6f)
- scripts/panther-x2-g4-p0-runtime/boot.cmd (commit b4e19f77)

Added workflow draft:
- .github/workflows/package-panther-x2-g4-p0-runtime.yml (commit f08b6bc0)

The workflow is workflow_dispatch-only and accepts a G4-P0 build run ID. It downloads the G4-P0 build-only artifact and frozen B1 support artifact, verifies internal SHA256SUMS, key Kconfig/DTB boundaries, frozen BusyBox and JP-TvBox U-Boot hashes, builds a RAM initramfs using the existing BusyBox (no rebuild), creates the U-Boot script, assembles a runner-local image using the exact SU08G geometry and U-Boot raw-LBA placement, performs read-only image checks, and uploads a PREPARE-ONLY artifact. It does not write any physical media or access Panther hardware.

The dedicated init script reports kernel/cmdline/model, IO-domain DT node and status, PMUGRF parent syscon device, platform-device and rockchip-iodomain driver listings, mounts, and recent dmesg. It does not read PMUGRF selector registers and contains no regulator/PMIC control operation. Inherited RK809 probe/PMIC register writes remain explicitly disclosed.

**Implementation status: draft committed; not yet executed by GitHub Actions.** The workflow has not yet been validated by a real runner, so package output, artifact hashes, YAML/runtime behavior, and initramfs checks remain unverified. Do not treat the draft commits as a successful PREPARE-ONLY package. No hardware boot authorization is granted.
