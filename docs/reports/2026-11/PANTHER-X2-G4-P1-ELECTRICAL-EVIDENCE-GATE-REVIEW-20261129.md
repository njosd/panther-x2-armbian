# Panther X2 Project A — G4-P1 electrical evidence gate review

Date: 2026-11-29

## 1. Purpose and scope

Consolidate existing G0.6/G0.7, G4-P-R, G4-P0 design and G4-P0 first-runtime evidence to determine whether a real IO-domain supply/selector experiment can be admitted.

This is a host-side, read-only evidence review. No hardware access, build, device command, register access, power transition or media write was performed.

## 2. Current confirmed supply mapping

The fixed Linux 6.18.63 source and Panther X2 DTS establish the software-described mapping:

| IO-domain index | Supply | DTS regulator | SoC domain | Existing DTS / use context |
|---:|---|---|---|---|
| 0 | pmuio1 | vcc3v3_pmu / RK809 LDO_REG6 | PMUIO1 | DTS describes 3.3 V, always-on/boot-on |
| 1 | pmuio2 | vcc3v3_pmu / RK809 LDO_REG6 | PMUIO2 | UART2 M0 and I2C0 use PMUIO2 |
| 2 | vccio1 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO1 | Software mapping only; physical consumer topology not established |
| 3 | vccio2 | vcc_1v8 / RK809 DCDC_REG5 | VCCIO2 | DTS mapping |
| 4 | vccio3 | vccio_sd / RK809 LDO_REG5 | VCCIO3 | DTS mapping |
| 5 | vccio4 | vcc_1v8 / RK809 DCDC_REG5 | VCCIO4 | DTS mapping |
| 6 | vccio5 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO5 | GMAC1 M0 uses VCCIO5; GMAC1 PHY supply also references vcc_3v3 |
| 7 | vccio6 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO6 | Software mapping only |
| 8 | vccio7 | vcc_3v3 / RK809 SWITCH_REG1 | VCCIO7 | Software mapping only |

SoC-domain attribution is based on the Rockchip RK3568 Hardware Design Guide and the Panther DTS pin groups. It does not establish PCB copper connectivity or measured rail voltage.

## 3. SWITCH_REG1: golden-baseline inference and the actual software blocker

Existing G4-P-R runtime observation on the G3 provider environment established:

- RK809 regulator provider was bound.
- The framework reported SWITCH_REG1 / vcc_3v3 state as enabled.
- Its regulator class entry had no microvolts, min_microvolts or max_microvolts attributes.
- Its reported num_users was 0 at that observation time.

The absence of `microvolts`, `min_microvolts` and `max_microvolts` sysfs attributes is a limitation of the SWITCH_REG1 regulator's exposed telemetry. It does **not** establish that the regulator core's `regulator_get_voltage()` API will fail.

### 3.1 The missed upstream-supply chain (decisive correction)

Exact-source inspection at the two golden source endpoints and fixed 6.18.63 endpoint establishes:

1. RK809 SWITCH_REG1's descriptor uses `supply_name = "vcc9"` and `rk817_switch_ops`. The ops have enable/disable/is_enabled and suspend callbacks, but no voltage getter/selector/list operation.
2. In the Panther X2 DTS, the RK809 PMIC parent node has `vcc9-supply = <&vcc3v3_sys>`.
3. `vcc3v3_sys` is a `regulator-fixed` provider with `regulator-min-microvolt = <3300000>` and `regulator-max-microvolt = <3300000>`.
4. The RK809 regulator driver sets `config.dev = &client->dev` (the PMIC I2C client device), so the PMIC-level `vcc9-supply` property is in the regulator provider's OF context. The descriptor's `supply_name = "vcc9"` matches that property.
5. Linux regulator core `regulator_get_voltage_rdev()` falls back to `regulator_get_voltage_rdev(rdev->supply->rdev)` when the regulator has no direct voltage operation but has an upstream supply. It therefore resolves SWITCH_REG1 through vcc9 to the fixed 3.3V `vcc3v3_sys` provider.

This explains how the IO-domain consumer can obtain a 3,300,000 uV software voltage for `vcc_3v3` despite the absence of a SWITCH_REG1 `microvolts` sysfs attribute. The reported value is inherited from the upstream supply declaration; it is not a direct measurement of SWITCH_REG1 output voltage.

### 3.2 Golden-source comparison

The exact 6.1.65 candidate endpoint `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc` and exact 6.1.116 endpoint `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e` return identical Git blob identities for:
- `drivers/regulator/rk808-regulator.c`: `127dc2e2e6903bfc92c2a1abad12a720c7f26626`
- `drivers/soc/rockchip/io-domain.c`: `6619256c2d1180f2a24e5c1a595bafe1d2c65c16`

The Panther DTS blob is also identical at both endpoints: `1e3153c392d8de617f72b3133eaeddf45569bde8`. The regulator-core blobs differ between the two 6.1 endpoints, but both implement the same upstream-supply fallback described above. Fixed 6.18.63 retains the same relevant descriptor supply name, PMIC-level `vcc9-supply`, fixed 3.3V upstream provider, and regulator-core fallback semantics.

Therefore the previously asserted “SWITCH_REG1 has no voltage getter, so index 2 necessarily fails” was incorrect. It considered only direct ops and sysfs telemetry, and missed the registered upstream supply chain. The claimed deterministic partial-write-then-failure at index 2 is **not supported** by the full DTS + regulator descriptor + regulator-core path and is withdrawn.

Evidence interpretation:
- **Verified software intent:** SWITCH_REG1 is a switch whose upstream supply is described as fixed 3.3V; the regulator core propagates that upstream voltage for voltage queries.
- **Verified golden-source consistency:** 6.1.65 and 6.1.116 use identical RK809 regulator, IO-domain and Panther DTS blobs for these paths; fixed 6.18.63 retains the relevant supply-chain semantics.
- **Not claimed:** direct measurement of the physical SWITCH_REG1 output, ripple, transient response or margin. This is not a blocker to the software-source comparison.

The remaining G4-P full-mapping safety questions are the exact set and ordering of selector writes, their return-value handling, regulator notifier side effects, and whether unrelated consumers can be kept out of the experiment. They must be audited before any consumer probe; the absence of a direct SWITCH_REG1 voltage getter is no longer a blocker.

## 4. G4-P0 status after physical runtime

G4-P0 is now complete for its narrow purpose:

- G3-derived DTB delta: IO-domain child enabled and all nine supply properties removed; no other DTB changes found.
- Kernel config delta: only CONFIG_ROCKCHIP_IODOMAIN=y.
- Physical boot on SU08G reached RAM initramfs shell.
- IO-domain child platform device was created and rockchip-iodomain driver binding was evidenced by the driver-directory symlink.
- The no-selector-transaction conclusion remains a source-path expectation for this exact no-supply DTB, not a runtime MMIO trace.
- G4-P0 did not measure rails, activate GMAC/PHY or test TX.

No repeat G4-P0 boot is justified.

## 5. Safer experiment design implications

The RK809 SWITCH_REG1 voltage query can resolve through its declared upstream vcc9 supply to the fixed 3.3V vcc3v3_sys provider. Do not add a duplicate fixed-regulator alias for vcc_3v3 merely to work around the missing direct getter; that would obscure the existing provider chain and may create conflicting supply descriptions.

The same review found that fixed-regulator does not eliminate PMUGRF selector writes. For example, PMUIO2 (index 1) and VCCIO5 (index 6) can lead to selector writes. PMUIO1 (index 0) has no selector write in the RK3568 implementation, but still requires a correct physical rail description and a deliberate consumer-isolation design. No such experiment is authorized by this review.

A future staged design must:
1. Avoid stock RK809 MFD/regulator activation if the goal is to avoid inherited PMIC probe writes.
2. Provide only verified rails required by the one target domain.
3. Leave every unrelated supply property absent and ensure no unrelated consumer can probe.
4. Predict the exact IO-domain index sequence and every selector transaction before building.
5. Independently audit the final DTB/config diff and prepare a PREPARE-ONLY artifact.
6. Obtain separate explicit authorization before any physical boot/probe.

## 6. Gate decision

**G4-P1 host-side supply-chain and first selector-source audit: PASS. G4-P selector runtime remains BLOCKED pending bounded-design review and separate authorization. G4-P full mapping remains NO-GO.**

Blocking evidence:
- The RK3568 handler ignores regmap_write return values, and probe failure does not roll back selectors already written. A successful bind is not sufficient evidence that each transaction succeeded.
- No verified PMUGRF VSEL readback interface; do not use debugfs/devmem or trigger selector writes merely to obtain a reading.
- Shared eMMC/GMAC1/IO-domain references to SWITCH_REG1 require a bounded consumer/order review. GMAC1 remains disabled in the current planned stage.
- Exact physical rail voltage/ripple has not been directly measured; retain this as an evidence limitation, not as a blocker to software-source comparison.

The G4-P0 success does not waive any of these blockers.

## 7. Next actionable input

The selector-only source audit is now recorded in §10: the complete 14-write sequence, voltage inputs, ignored return values, notifier path and lack of rollback are documented. The next useful work is a bounded-design review: determine whether a narrowly scoped selector candidate can avoid changing unrelated banks/consumers, whether any further software-only evidence can establish the required preconditions, and what evidence would be needed to prove transaction success without an unsafe read/write experiment. Do not trigger the consumer to discover these facts.

Existing user-supplied board photos have already been reviewed; do not request duplicate board-wide photos. A new image is useful only if it exposes a specific unreadable component marking or trace needed after a netlist-based review.

Until such evidence arrives, retain G4-P0 as the completed binding-only checkpoint and continue host-side research only. Do not rebuild, boot, probe, measure at guessed points, or touch SN64G/eMMC.


## 8. Sequence correction and current G4-P1 work order (2026-11-29)

This report is the G4-P1 gate review, not a statement that the project is still waiting to perform G4-P0. G4-P0 is complete for its binding-only objective; its physical runtime PASS is recorded in the dedicated first-runtime report.

User-confirmed board-level supply boundary:
- DC input is the sole external supply source for the Panther X2 board.
- USB-UART does not back-power the board.
- The user states that all board power rails ultimately derive from the DC input. Therefore, identifying whether there are alternate external power sources is closed and must not be reopened as a G4-P1 blocker.

The newly supplied board photographs identify the DC-input area and visible converter-stage components (including inductors marked 6R8 and 4R7), but do not by themselves identify the converter outputs or connect them to named RK809/IO-domain rails. No original H1GW_V04 schematic/netlist is available according to the user; do not make obtaining one the default next action or request duplicate board photos.

Revised G4-P1 host-side work order:
1. Treat the fixed Linux 6.18.63 Panther DTS and exact G4-P0 DTB as the current board software description.
2. Cross-check the nine IO-domain supply mappings against both golden baselines (6.1.65 and 6.1.116), including RK809 regulator descriptors, regulator constraints, supply phandles, pin groups/domain attribution, and the relevant IO-domain driver implementation.
3. Use the working golden integration evidence to infer the intended and operational 3.3V domain: GMAC1 M0/VCCIO5 and PHY supply share SWITCH_REG1/vcc_3v3. Clearly label this as golden-software/integration inference, not a meter measurement.
4. Use the completed selector table and shared-consumer topology to assess a narrowly scoped G4-P1 design, accounting for ignored regmap_write errors, no rollback, notifier callbacks and eMMC's shared SWITCH_REG1 consumer. Do not activate the full nine-supply mapping.
5. Only after the host-side comparison is complete, decide whether the available evidence supports a safe next experiment or whether a specific independent electrical fact remains essential.

Status interpretation:
- Current project phase: G4-P1 bounded selector-design review after completed supply-chain and selector-source audit.
- G4-P0: COMPLETE / PASS for binding-only runtime objective; no repeat required.
- G4-P1 selector runtime: BLOCKED pending a separately reviewed bounded design and separate explicit authorization.
- G4-P full nine-supply mapping: NO-GO.
- No build, physical probe, selector transaction, PMIC operation, or media write is authorized by this addendum.


## 9. 2026-11-29 correction: RK809 SWITCH_REG1 upstream voltage resolution

The earlier G4-P1 statement that SWITCH_REG1 voltage lookup must fail was wrong and is withdrawn.

Verified exact software chain:
`RK809 SWITCH_REG1 descriptor supply_name="vcc9"`
→ Panther PMIC node `vcc9-supply = <&vcc3v3_sys>`
→ fixed regulator `vcc3v3_sys = 3,300,000 uV`
→ regulator core upstream-supply fallback in `regulator_get_voltage_rdev()`.

The RK809 regulator driver's `config.dev = &client->dev` places the PMIC parent node in the regulator OF context. The `vcc9-supply` phandle is therefore the matching upstream input for the SWITCH_REG1 descriptor. The regulator core recursively returns the upstream regulator voltage when SWITCH_REG1 has no direct voltage operation.

Golden source endpoints 6.1.65 and 6.1.116 have identical RK809 regulator driver, IO-domain driver and Panther DTS Git blob identities for the inspected files. The relevant 6.18.63 paths preserve the same supply chain and fallback semantics.

Consequences:
- No deterministic index-2 voltage-query failure is established.
- The previously claimed partial-write-then-failure at index 2 is withdrawn.
- Missing SWITCH_REG1 sysfs microvolts attributes do not prove the regulator API cannot return a voltage.
- This software result is a propagated 3.3V upstream declaration, not a direct physical rail measurement.
- No runtime selector probe is authorized by this correction. G4-P remains gated on selector write ordering, write-return handling, notifier and consumer-side-effect review.


## 10. Selector write audit after voltage-chain correction

Fixed source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`. The relevant `rk3568_iodomain_write()` implementation has the same selector algorithm at both golden source endpoints; the 6.1.65 and 6.1.116 `io-domain.c` files are the same Git blob (`6619256c2d1180f2a24e5c1a595bafe1d2c65c16`).

The current Panther DTS software voltage inputs resolve as follows:

| index | supply | regulator | software voltage used by selector | selector action |
|---:|---|---|---:|---|
| 0 | pmuio1 | vcc3v3_pmu / LDO_REG6 | 3.3V | none |
| 1 | pmuio2 | vcc3v3_pmu / LDO_REG6 | 3.3V | PMU_GRF IO_VSEL2 |
| 2 | vccio1 | vcc_3v3 / SWITCH_REG1 → vcc9 → vcc3v3_sys | 3.3V inherited upstream | GRF IO_VSEL0 + IO_VSEL1 |
| 3 | vccio2 | vcc_1v8 / DCDC_REG5 | 1.8V | none |
| 4 | vccio3 | vccio_sd / LDO_REG5 | runtime provider observation 3.3V; DTS constraint range 1.8–3.3V | GRF IO_VSEL0 + IO_VSEL1 |
| 5 | vccio4 | vcc_1v8 / DCDC_REG5 | 1.8V | GRF IO_VSEL0 + IO_VSEL1 |
| 6 | vccio5 | vcc_3v3 / SWITCH_REG1 → vcc9 → vcc3v3_sys | 3.3V inherited upstream | GRF IO_VSEL0 + IO_VSEL1 |
| 7 | vccio6 | vcc_3v3 / SWITCH_REG1 → vcc9 → vcc3v3_sys | 3.3V inherited upstream | GRF IO_VSEL0 + IO_VSEL1 |
| 8 | vccio7 | vcc_3v3 / SWITCH_REG1 → vcc9 → vcc3v3_sys | 3.3V inherited upstream | GRF IO_VSEL0 + IO_VSEL1 |

For the current DTS voltage values, the exact high-word-mask writes generated by the 6.18.63 RK3568 handler are:

| order | register | value |
|---:|---|---:|
| 1 | PMU_GRF IO_VSEL2 (0x0148) | `0x00020000` |
| 2 | PMU_GRF IO_VSEL2 (0x0148) | `0x00200020` |
| 3 | GRF IO_VSEL0 (0x0140) | `0x00020000` |
| 4 | GRF IO_VSEL1 (0x0144) | `0x00020002` |
| 5 | GRF IO_VSEL0 (0x0140) | `0x00080000` |
| 6 | GRF IO_VSEL1 (0x0144) | `0x00080008` |
| 7 | GRF IO_VSEL0 (0x0140) | `0x00100010` |
| 8 | GRF IO_VSEL1 (0x0144) | `0x00100000` |
| 9 | GRF IO_VSEL0 (0x0140) | `0x00200000` |
| 10 | GRF IO_VSEL1 (0x0144) | `0x00200020` |
| 11 | GRF IO_VSEL0 (0x0140) | `0x00400000` |
| 12 | GRF IO_VSEL1 (0x0144) | `0x00400040` |
| 13 | GRF IO_VSEL0 (0x0140) | `0x00800000` |
| 14 | GRF IO_VSEL1 (0x0144) | `0x00800080` |

Important implementation properties:
- Index 0 and index 3 do not write selectors.
- Index 1 writes VSEL2; indices 2, 4, 5, 6, 7 and 8 write VSEL0/VSEL1.
- The RK3568 handler calls `regmap_write()` but discards both return values and returns 0. Thus a successful IO-domain probe/bind does not prove any of these 14 writes succeeded.
- The notifier callback reuses the same handler for PRE_VOLTAGE_CHANGE, VOLTAGE_CHANGE and ABORT_VOLTAGE_CHANGE. Because the RK3568 handler returns 0 even if a regmap write fails, PRE_VOLTAGE_CHANGE cannot veto a failed selector transaction through the current return path.
- Probe writes each domain before registering that regulator's notifier. A later failure jumps to reverse notifier-unregister cleanup, but does not restore selector registers already written. Therefore partial selector side effects remain possible on failures after earlier indices, but the specific previously alleged index-2 voltage-read failure is withdrawn.
- The current Panther DTS also makes eMMC `vmmc-supply` reference the same `vcc_3v3` SWITCH_REG1 provider used by the IO-domain/GMAC1 references. GMAC1 remains disabled in the planned isolated stage, but eMMC is an active shared consumer in the normal board DT. The IO-domain driver only obtains regulator handles and registers notifiers; it does not itself call regulator_enable/disable in this probe loop. Shared-consumer ordering and notifier interactions still require explicit review.

Status after this audit:
- SWITCH_REG1 upstream voltage resolution: **PASS-STATIC**.
- Exact selector write list and order: **PASS-STATIC**.
- Error propagation for RK3568 selector writes: **DEFECT CONFIRMED** (return values ignored).
- Selector transaction success/readback at runtime: **NOT VERIFIED**.
- Rollback of prior selector writes on later probe failure: **NOT IMPLEMENTED**.
- G4-P full mapping: remains **NO-GO** pending a bounded design that addresses ignored write errors, partial side effects, shared eMMC consumer, and evidence/authorization boundaries. No probe or register access is authorized by this audit.


## 11. Golden-baseline-first bounded-design result

This section applies the project rule: when a 6.18 behavior or hardware interpretation is uncertain, inspect the known-working 6.1.65 and 6.1.116 software first; do not invent a new electrical model or ask for unavailable original schematics as the default.

### 11.1 Exact golden comparison

At both golden endpoints:
- `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc` (6.1.65)
- `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e` (6.1.116)

The following files have identical Git blob identities:
- Panther X2 board DTS: `1e3153c392d8de617f72b3133eaeddf45569bde8`
- RK3568 IO-domain driver: `6619256c2d1180f2a24e5c1a595bafe1d2c65c16`
- RK809 regulator driver: `127dc2e2e6903bfc92c2a1abad12a720c7f26626`

The exact 6.18.63 Panther DTS retains the same relevant supply declarations and values:
- PMUIO1/2 → RK809 LDO_REG6 `vcc3v3_pmu`, 3.3V;
- VCCIO1/5/6/7 → RK809 SWITCH_REG1 `vcc_3v3`, whose vcc9 input resolves to fixed `vcc3v3_sys` 3.3V;
- VCCIO2/4 → `vcc_1v8`, 1.8V;
- VCCIO3 → `vccio_sd`, whose DTS range is 1.8–3.3V and whose G3 provider runtime observation reported 3.3V.

The 6.18.63 `rk3568_iodomain_write()` selector algorithm is the same as the golden implementation for the relevant indices. The 6.18.63 DTS and the frozen G4-P0 DTB differ only at `/syscon@fdc20000/io-domains`: G4-P0 changes status from okay to disabled and removes its nine supply properties. No other DTB node/property difference was recorded in the frozen-input audit.

### 11.2 What the golden operation proves—and does not prove

The archived 6.1.116 runtime evidence establishes a working Panther wired-network integration, including GMAC/RTL8211F link at 1Gbps Full. Both golden kernels use the exact same IO-domain driver and board DTS topology. This is strong system-level evidence that the unmodified golden software/DT configuration is a valid reference and that the 6.18 supply topology should not be redesigned speculatively.

However, the existing archived evidence explicitly does **not** contain an isolated IO-domain probe trace, PMUGRF selector readback, or measured VCCIO rail voltage. Therefore it does not prove which selector writes occurred on that particular boot or independently verify the resulting selector state. The inherited ignored-`regmap_write()`-return and no-rollback behavior is present in the working golden code too; it is a pre-existing limitation, not a 6.18 regression. Do not silently patch only 6.18 and thereby diverge from the known-working baseline without evidence that the divergence is needed.

### 11.3 Bounded design decision

The safest software candidate is not a custom partial supply map and not a guessed fixed-regulator alias. It is a controlled restoration of the exact golden `&pmu_io_domains` node: `status = "okay"` plus the same nine supply phandles and ordering already present in the 6.18.63 source DTS and both golden DTS blobs. This is a single DT-node delta from the frozen G4-P0 isolation DTB.

That candidate is **not yet authorized for runtime**. Before any candidate build or probe, the review must establish:
1. the final candidate DTB diff is exactly that one node and no unrelated node changes;
2. GMAC1/MDIO/PHY remain disabled, so this phase does not become an Ethernet test;
3. the current eMMC/shared SWITCH_REG1 consumer and MMC host behavior are explicitly understood; no mount or filesystem write is introduced;
4. the runtime objective is limited to observing the IO-domain driver bind and any available non-invasive evidence; it must not claim selector write success without readback/trace evidence;
5. a failure/stop/recovery boundary is agreed before physical execution.

The existing golden driver behavior should remain unchanged in this candidate unless a separate source-level defect-fix experiment is proposed and reviewed. No PMUGRF devmem/debugfs access, no manual selector write, no regulator force operation, no poweroff/reboot/suspend, and no GMAC TX test are authorized by this source audit.

Current decision: **G4-P1 bounded DT candidate design = SOURCE-ALIGNED / REVIEWABLE; runtime = HOLD pending exact diff review and separate user authorization. G4-P full mapping is not a new electrical experiment; it is the golden DT mapping restored under a controlled isolated runtime boundary.**


## 12. Shared-consumer and candidate-boundary audit (2026-11-29)

### 12.1 Correct interpretation of the G4-P0 → G4-P1 DTB delta

The archived G4-P0 artifact audit establishes the exact isolation delta:
- G4-P0 kept `/syscon@fdc20000/io-domains` enabled but removed all nine supply phandles.
- The only node-level changes were status and those nine properties.
- G4-P0 did not change the Panther board's other nodes or the kernel configuration beyond enabling `CONFIG_ROCKCHIP_IODOMAIN=y`.

Therefore the proposed G4-P1 DT candidate is not a hand-authored partial map. It is the exact inverse of that isolation delta: restore the original nine supply phandles and the original node status from the frozen 6.18.63 board DTS / golden DT. The expected DTB delta relative to G4-P0 is exactly those 10 property changes in that one node. This remains a specification for a future build-only candidate, not a claim that such a candidate has been built or tested.

### 12.2 eMMC is an active shared consumer, not merely a theoretical reference

The Panther DTS defines:
- `&sdhci` (8-bit, non-removable eMMC host) with `vmmc-supply = <&vcc_3v3>` and `vqmmc-supply = <&vcc_1v8>`;
- `&pmu_io_domains` VCCIO1/5/6/7 with `vcc_3v3` (SWITCH_REG1);
- GMAC1 PHY supply with `vcc_3v3`, while GMAC1 remains disabled in the isolated Project A stage.

Thus eMMC and the IO-domain consumer share the same regulator provider. Restoring the full IO-domain supply map does not itself call `regulator_enable()` in the IO-domain probe loop: it obtains optional regulator handles, calls `regulator_get_voltage()`, performs the SoC-specific selector write, and registers a voltage-change notifier. The eMMC host independently consumes the same regulator through the MMC supply path. Its exact probe timing relative to IO-domain probe is not guaranteed by DTS source order; the host driver is marked `PROBE_PREFER_ASYNCHRONOUS`, so do not assume a deterministic order from node order alone.

Consequences:
- The eMMC shared-consumer relationship cannot be described as “isolated” merely because no filesystem is mounted by initramfs.
- The G4-P1 runtime plan must retain the already-established rule that the system boots from the SU08G TF/U-Boot path into RAM; eMMC is not a root filesystem or target storage device in this experiment.
- Before any runtime authorization, inspect the exact MMC host/consumer behavior in the final kernel config and boot log plan, and decide whether eMMC host enumeration should be explicitly disabled in the candidate DTB for the selector-only stage. Such a disable would be an additional DTB delta and must be separately justified and audited; it must not be silently folded into the “single-node inverse delta” claim.
- Do not remove or alter the eMMC regulator phandle as a shortcut. That would no longer reproduce the golden board description.

### 12.3 Reconcile the earlier “avoid RK809 MFD/regulator activation” note

The earlier §5 recommendation to avoid stock RK809 MFD/regulator activation applies only to a different experiment whose objective is to avoid inherited RK809 PMIC probe writes. It is incompatible with the current golden-aligned full IO-domain supply-map candidate, because the candidate needs the actual RK809 regulator providers for the nine declared supplies. G3/G4-P0 already exercised the RK809 provider path; the proposed G4-P1 candidate does not introduce a new RK809 driver implementation.

Do not combine these two objectives. For the current G4-P1 question, keep the golden RK809 provider path unchanged and explicitly account for its already-reviewed probe side effects. If the project later chooses a PMIC-write-free experiment, that must be a separate candidate with a separate objective and provider design.

### 12.4 Candidate status and next gate

- Golden-aligned nine-supply DT node: source identity and intended delta are established.
- eMMC shared SWITCH_REG1 consumer: confirmed in DTS; runtime probe ordering is not established.
- GMAC1/MDIO/PHY: remain disabled for this stage.
- eMMC enumeration / regulator enable interaction: not yet runtime-verified.
- G4-P1 candidate build: not started.
- Physical TF write / boot / selector probe: not authorized.

The next host-side task is to inspect whether the eMMC host can be excluded for the selector-only candidate without changing any other functional dependency, and to determine the minimal auditable DTB delta if exclusion is justified. If exclusion is not safe or would compromise the board's boot/runtime context, stop and document that the full golden map necessarily coexists with an active shared eMMC consumer; do not claim consumer isolation.


### 12.5 Golden-baseline MMC regulator behavior (confirmed)

The shared-consumer concern was checked against both golden kernels rather than inferred from 6.18 alone.

Exact 6.1.65 and 6.1.116 source results:
- `drivers/mmc/host/dw_mmc-rockchip.c` is identical at both endpoints (blob `b07190ba4b7acbcb67d0b6bd87956828a2add33f`). The platform driver uses `PROBE_PREFER_ASYNCHRONOUS`.
- `drivers/mmc/core/regulator.c` differs between the two endpoints, but both implementations call `devm_regulator_get_optional(dev, "vmmc")` and `devm_regulator_get_optional(dev, "vqmmc")`; the 6.1.116 version's relevant behavior is also present in 6.18.63.
- In the MMC host `set_ios()` path, `MMC_POWER_UP` calls `mmc_regulator_set_ocr()` for VMMC. The MMC regulator helper may call `regulator_set_voltage()` and then `regulator_enable()` when the host changes power state. `MMC_POWER_OFF` can call the corresponding regulator disable path.
- `dw_mci_register` obtains the regulator handles before `mmc_add_host()`; adding the host starts the MMC core's card-detection/initialization flow. Thus “no filesystem mount” does not mean the eMMC regulator consumer remains inactive.

Panther's board DTS maps the non-removable 8-bit `&sdhci` host to `vmmc-supply = <&vcc_3v3>` and `vqmmc-supply = <&vcc_1v8>`. This is the same RK809 SWITCH_REG1 provider used by the IO-domain's VCCIO1/5/6/7 supply references. The golden board DTS is identical at 6.1.65 and 6.1.116.

Interpretation:
- **Verified:** the eMMC host has a VMMC regulator consumer; MMC core power transitions can actively operate that regulator. Its host probe is asynchronous-preferred.
- **Not established:** exact relative runtime ordering between IO-domain probe and eMMC host probe on the Panther boot; DTS source order does not establish that ordering.
- **Not established:** whether the eMMC host reaches MMC_POWER_UP during the proposed RAM-only G4-P1 boot, or whether VMMC regulator state changes in that session. Existing G4-P0 runtime report explicitly did not inspect block-device enumeration.
- **Not acceptable:** treating “no mount” as proof that the eMMC regulator is untouched.

### 12.6 Candidate isolation decision

For a selector-focused G4-P1 experiment, the eMMC host should not be left as an uncontrolled concurrent SWITCH_REG1 consumer. Since Project A boots the kernel and initramfs from SU08G TF via U-Boot and does not use eMMC as its kernel/rootfs source, the next candidate design should evaluate disabling only the Panther `&sdhci` eMMC host node while restoring the exact golden `&pmu_io_domains` nine-supply mapping. The TF `&sdmmc0` host must remain enabled; SDIO/Wi-Fi remains disabled according to the existing Project A boundary.

This creates a deliberate two-node DTB delta relative to G4-P0:
1. Restore the exact original `&pmu_io_domains` node (status and nine supply properties).
2. Disable `&sdhci` only, to remove the eMMC MMC-core consumer from this experiment.

This is a proposed isolation candidate, not yet validated against the final compiled DTB or boot artifact. Before build-only, inspect the resolved `&sdhci` node's compatible, status, aliases, dependencies and any board boot dependency; prove the active TF controller remains enabled and that no eMMC-backed initramfs/kernel/rootfs path exists. Compare this exact two-node candidate against both golden DTS versions and record the intentional eMMC-host disable as a test-only deviation, not as a new golden configuration.

No candidate build, TF write, boot, regulator operation or selector transaction is authorized by this source audit.


## 13. eMMC host / TF host dependency audit (source-only, 2026-11-29)

### 13.1 Controller identity from the exact 6.18.63 DTS

The Panther board DTS includes `rk3566.dtsi` and declares aliases:
- Linux `mmc0 = &sdhci` (eMMC);
- Linux `mmc1 = &sdmmc0` (TF/SD);
- Linux `mmc2 = &sdmmc1` (SDIO).

The inherited RK356x base DTSI defines:
- `sdhci: mmc@fe310000`, compatible `rockchip,rk3568-dwcmshc`, initially disabled;
- `sdmmc0: mmc@fe2b0000`, compatible `rockchip,rk3568-dw-mshc` / `rockchip,rk3288-dw-mshc`, initially disabled;
- `sdmmc1: mmc@fe2c0000`, a separate SDIO-capable controller, initially disabled.

The Panther board DTS explicitly enables both `&sdhci` and `&sdmmc0`. It configures `&sdhci` as 8-bit, non-removable, with VMMC=`vcc_3v3` and VQMMC=`vcc_1v8`; `&sdmmc0` is 4-bit removable SD/TF with `broken-cd`, pinctrl for SDMMC0, and VQMMC=`vccio_sd`. This confirms the board's intended Linux-controller distinction: eMMC is SDHCI at FE310000; TF is SDMMC0 at FE2B0000. Do not confuse Linux aliases with U-Boot's `mmc 1:1` numbering.

### 13.2 Impact of disabling only `&sdhci`

At source level, changing only `&sdhci { status = "disabled"; } ` leaves `&sdmmc0` status and all its TF pinctrl/supply properties unchanged. The TF controller is a distinct MMIO controller with its own clocks, interrupt and reset. No DTS phandle dependency from `&sdmmc0` to `&sdhci` was found in the board-node definitions reviewed.

The existing boot chain is U-Boot proper on TF → kernel Image/initrd/DTB from TF → RAM initramfs. The G4-P0 runtime report confirms the tested kernel/initramfs booted and IO-domain driver bound, but its captured evidence does not provide a Linux MMC enumeration transcript. Thus the boot-chain source and physical test history support that eMMC is not the Linux kernel/rootfs source for this experiment, but the exact Linux-side TF enumeration under the proposed modified DTB remains to be verified in a future controlled runtime.

### 13.3 Alias and bootloader caveat

Disabling `&sdhci` removes Linux's eMMC host node, but it does not alter U-Boot proper, its environment, or the already completed pre-kernel reads. The board DTS aliases are Linux device aliases and do not define U-Boot's internal MMC numbering. The frozen U-Boot boot path must therefore remain unchanged. No evidence in this source audit supports changing U-Boot environment or MMC numbering.

### 13.4 Candidate DT delta and gate

The proposed candidate DTB delta relative to G4-P0 is now specified as:
1. Restore the original `&pmu_io_domains` status and all nine supply phandles, byte-for-byte matching the 6.18.63 source DTS and both golden DTS endpoints.
2. Set only the Panther board's `&sdhci` status to `disabled` to remove the Linux eMMC host/VMMC consumer during this selector-focused experiment.
3. Preserve `&sdmmc0` status=`okay`, its SD/TF pinctrl and `vccio_sd` supply, and preserve the existing disabled state of `&sdmmc1`, GMAC1, MDIO1 and RTL8211F PHY.

This is a source-level two-node candidate definition. The final compiled DTB must be decompiled and compared against the frozen G4-P0 DTB; acceptance requires that only the listed properties differ. The build must also verify the final DTB still contains enabled SDMMC0 and disabled SDHCI. No candidate build has been run, no physical TF write has occurred, and no runtime probe is authorized by this audit.

Status:
- Controller identity and separation: **PASS-STATIC**.
- TF node remains enabled in candidate definition: **PASS-STATIC**.
- No eMMC kernel/rootfs dependency in the established boot chain: **PASS for known boot chain**.
- Linux TF enumeration under candidate DTB: **NOT YET VERIFIED**.
- Exact compiled candidate DTB delta: **NOT YET VERIFIED**.
- G4-P1 build-only: **NOT STARTED**.
- Physical boot / selector writes: **NOT AUTHORIZED**.


## 14. Correction: preserve eMMC during the first G4-P1 mixed-boot candidate

The previous §12.6 and §13.4 proposal to disable the Linux `&sdhci` node in the first G4-P1 candidate is withdrawn. It prematurely introduced an additional boot-environment variable before validating the intended mixed-boot configuration.

The established Panther boot chain is:
1. Boot ROM loads/executes the SPL from eMMC.
2. The existing SPL chain loads the TF-resident JP-TvBox U-Boot proper.
3. U-Boot proper loads Image, uInitrd and DTB from the TF.
4. Linux starts the RAM initramfs.

Therefore eMMC is part of the actual boot chain even though the Linux kernel/initramfs are loaded from TF. A Linux DT `&sdhci { status = "disabled"; }` property would not retroactively affect the already completed Boot ROM/SPL/U-Boot reads, but it would change Linux's eMMC host initialization and remove a device that is part of the known-good mixed-boot environment. That is an unnecessary variable for the first G4-P1 validation and must not be applied at this point.

### 14.1 Revised first candidate

The first G4-P1 candidate shall:
- restore the exact golden `&pmu_io_domains` status and nine supply phandles;
- preserve `&sdhci` enabled exactly as in the known-good Panther DTS;- preserve `&sdmmc0` enabled for TF;
- preserve `&sdmmc1`, GMAC1, MDIO1 and RTL8211F PHY disabled according to the current project isolation boundary;
- leave U-Boot, SPL, boot order, bootargs and initramfs unchanged.

This is a one-node DT restoration relative to G4-P0, not the previously proposed two-node change. It deliberately retains the shared eMMC SWITCH_REG1 consumer. The MMC regulator audit remains relevant: eMMC may perform VMMC regulator operations during Linux host/card initialization, and the relative ordering versus IO-domain probe is not yet established. The first test must observe and document this real mixed-boot interaction rather than suppress it in advance.

### 14.2 Staged isolation policy

Do not disable eMMC at the beginning. First establish the golden-aligned IO-domain behavior under the existing mixed-boot configuration and collect the available evidence (boot log, MMC host/card enumeration, IO-domain bind/probe result, regulator state observations that are already exposed without forcing state, and any safe selector evidence specifically authorized for that phase).

Only if this first stage reveals a concrete eMMC/VMMC interaction that prevents an interpretable result may a later, separately reviewed candidate consider changing Linux `&sdhci` status. Such a later candidate must preserve the eMMC SPL → TF U-Boot chain and must be treated as a distinct experiment with a new DTB diff and explicit authorization. No runtime unbind, regulator force, manual register write, or power sequencing is implied.

### 14.3 Corrected gate

- First candidate DT delta: restore `&pmu_io_domains` only; keep eMMC and TF hosts enabled as in the known-good DTS.
- eMMC/VMMC shared-consumer interaction: known source-level behavior, runtime ordering/outcome not yet observed.
- Candidate build-only: not started.
- Physical TF write / boot / selector transaction: not authorized.

This correction supersedes the eMMC-disable recommendation in §§12.6 and 13.4. Those sections remain as historical reasoning explaining why the shared consumer was identified, but their proposed first-candidate disable action is withdrawn.


## 15. Build workflow reuse audit after preserving mixed boot (2026-11-29)

### 15.1 Existing G4-P0 workflow facts

The current `.github/workflows/build-panther-x2-g4-p0-iodomain.yml`:
- pins Linux 6.18.63 at `aee4e352a15d636cbc484f56819c6e59474dfd9`;
- downloads the frozen G3 provider artifact from run `45984035650`, artifact `15192123549`;
- verifies G3 Image/config/DTB/manifests and the inherited RK809 provider config;
- restores the reusable G3 kernel object cache;
- merges the G4-P0 Kconfig fragment and builds the kernel Image;
- saves the expensive G4-P0 kernel object cache and uploads a kernel checkpoint;
- starts the G4-P0 DTB from the G3 artifact DTB, sets IO-domain status to okay, then deletes all nine IO-domain supply properties;
- audits the resulting G4-P0 DTB and uploads the build-only artifact.

The G4-P0 package workflow consumes that build artifact plus the frozen B1 boot-support artifact and creates a runner-local PREPARE-ONLY image. It preserves the established mixed boot description in TEST-INFO: existing eMMC SPL → TF JP-TvBox U-Boot proper → TF Image/uInitrd/DTB → RAM initramfs. No physical media is written by either workflow.

### 15.2 Reuse strategy for the corrected first G4-P1 candidate

A full kernel rebuild is not needed for the current first candidate because:
- the G4-P0 kernel config already has `CONFIG_ROCKCHIP_IODOMAIN=y` and the required provider/RTC/PWRKEY dependencies;
- the kernel Image and all kernel objects are independent of the DTB supply-property restoration;
- the first G4-P1 candidate changes only the IO-domain DT node and intentionally preserves the enabled eMMC and TF hosts.

Preferred build-only path:
1. Reuse the verified G4-P0 kernel Image, kernel.config, vmlinux/System.map if needed, and build provenance from the frozen successful G4-P0 artifact/checkpoint.
2. Reuse the original Panther DTB from the frozen G3 provider artifact (run `45984035650`, artifact `15192123549`), not the stripped G4-P0 DTB, because G4-P0 deliberately deleted the nine supply phandles.
3. Verify the G3 source DTB's IO-domain compatible and all nine original supply phandles against the pinned 6.18.63 Panther DTS and golden 6.1.65/6.1.116 DTS before transformation.
4. Change only `/syscon@fdc20000/io-domains/status` from the G3 isolation value to `okay`; retain all nine original supply properties byte-for-byte as phandle values. Do not alter `&sdhci`, `&sdmmc0`, U-Boot, bootargs, initramfs or any other DT node.
5. Decompile G4-P0 and candidate DTBs and prove the complete semantic diff is limited to the nine restored supply properties plus the IO-domain status transition. Separately compare candidate against the pinned source DTS and both golden DTS versions for the IO-domain and MMC host nodes.6. Upload a build-only DT candidate artifact with complete provenance and hashes. No kernel compile, no physical TF write, no boot and no selector runtime action.

The package stage, if later required, should reuse the same verified G4-P0 kernel Image and frozen B1 boot-support inputs, substitute only the audited candidate DTB, and remain explicitly PREPARE-ONLY. Its manifest must continue to state that eMMC SPL is retained and Linux `&sdhci` and `&sdmmc0` are both enabled.

### 15.3 Critical source-DTB precondition

The G4-P0 build workflow verifies that the G3 DTB has IO-domain status disabled, but its current script conditionally deletes the nine supply properties without asserting that all nine existed before deletion. Therefore the fact that the G4-P0 DTB lacks the supplies does not, by itself, prove that the G3 artifact DTB contains all nine correct golden phandles.

Before authoring/running a G4-P1 workflow, add explicit pre-transform assertions on the frozen G3 artifact DTB:
- each of the nine supply properties must exist;
- each phandle must resolve to the expected RK809 regulator node/name;
- the values must match the pinned source DTS / golden DTS semantic mapping;
- `&sdhci` and `&sdmmc0` must both be enabled in the G3 input DTB.

If any assertion fails, stop and reconstruct the DTB from the pinned source DTS in a separate reviewed step. Do not silently guess phandle values or copy them from a different board DTB.

### 15.4 Current gate

- G4-P0 kernel Image/config artifact reuse: **AVAILABLE / source workflow supports reuse**.
- G3 original DTB artifact: **AVAILABLE**, but nine-supply presence/value assertions are **NOT YET EXECUTED**.
- Corrected G4-P1 candidate DTB: **NOT BUILT**.
- eMMC and TF host preservation in candidate: required; not yet verified in a candidate artifact.
- Physical media write / hardware boot / selector transaction: **NOT AUTHORIZED**.


## 16. Direct G3 artifact DTB inspection (2026-11-29)

The frozen G3 artifact `panther-x2-g3-rk809-regulator-provider-build-only` (run `45984035650`, artifact `15192123549`) was downloaded and inspected directly, rather than inferred from its report.

Artifact ZIP SHA256 (GitHub artifact digest): `f7eb3922cb75da5802d1660c4756627c8500aa93d51dcca8ca8d26017adeee90`.
Embedded DTB: `output/dtb/rockchip/rk3566-panther-x2.dtb`, 116,294 bytes, SHA256 `9364c6d7aadddb8520388418e8db570e0b4020a38c5ceb8acbd2343165bb5209`.

### 16.1 What is actually present in the G3 DTB

A direct FDT structure parse confirms the IO-domain node contains all nine expected supply properties:
- `pmuio1-supply` → phandle `0x18` → RK809 `LDO_REG6`
- `pmuio2-supply` → phandle `0x18` → RK809 `LDO_REG6`
- `vccio1-supply` → phandle `0x19` → RK809 `SWITCH_REG1`
- `vccio2-supply` → phandle `0x1a` → RK809 `DCDC_REG5`
- `vccio3-supply` → phandle `0x1b` → RK809 `LDO_REG5`
- `vccio4-supply` → phandle `0x1a` → RK809 `DCDC_REG5`
- `vccio5-supply` → phandle `0x19` → RK809 `SWITCH_REG1`
- `vccio6-supply` → phandle `0x19` → RK809 `SWITCH_REG1`
- `vccio7-supply` → phandle `0x19` → RK809 `SWITCH_REG1`

All nine phandles resolve to the expected regulator nodes. Their mapping matches the pinned 6.18.63 Panther DTS. The node compatible is `rockchip,rk3568-pmu-io-voltage-domain`; its status in G3 is `disabled`.

### 16.2 Critical correction: G3 is more isolated than the desired G4-P1 mixed-boot candidate

The embedded G3 manifest and DTB both explicitly show:
- `emmc_sdhci=disabled`, `tf_sdmmc0=disabled`, `sdio_sdmmc1=disabled`;- DTB `&sdhci` status=`disabled`;- DTB `&sdmmc0` status=`disabled`;- DTB `&sdmmc1` status=`disabled`.

Therefore the earlier §15 assumption that the frozen G3 artifact DTB already has eMMC and TF hosts enabled is false. The original G3 DTB is a provider-only isolation input, not a ready-to-use mixed-boot DTB. This also means G4-P0, which derives its DTB from G3, cannot be assumed to preserve the known-good Linux eMMC/TF host statuses.

### 16.3 Corrected candidate transformation

The G4-P1 first candidate must preserve the known mixed-boot arrangement, while changing only what is necessary relative to the frozen G4-P0 DTB:
1. Restore `/syscon@fdc20000/io-domains` status to `okay` and retain the nine verified supply phandles exactly as above.
2. Set Panther `&sdhci` status to `okay` (eMMC Linux host).
3. Set Panther `&sdmmc0` status to `okay` (TF Linux host).
4. Keep `&sdmmc1`, GMAC1, MDIO1 and RTL8211F PHY disabled.

This is a three-node semantic delta relative to G4-P0/G3-derived isolation, not the previously claimed one-node restoration. It is still not a kernel rebuild: the existing kernel Image/config can be reused, but the DTB must be reconstructed/audited with these three node states.

The first candidate deliberately retains the mixed-boot eMMC Linux host. It does not suppress the shared VMMC consumer; runtime ordering and interaction remain observations to collect, not assumptions to preemptively remove.

### 16.4 Verification boundary

- G3 artifact nine supply properties: **DIRECTLY VERIFIED**.
- All nine phandle targets resolve to RK809 regulators: **DIRECTLY VERIFIED**.
- Supply mapping matches pinned 6.18.63 Panther DTS: **VERIFIED**.
- G3 eMMC/TF host nodes disabled: **DIRECTLY VERIFIED**.
- G4-P0 eMMC/TF status: **must inspect its exact artifact DTB before finalizing the delta**; do not infer solely from G3 manifest.
- Corrected mixed-boot G4-P1 DTB: **not yet built**.
- Kernel rebuild: **not required for this DT-only change**.
- Physical TF write / boot / selector transaction: **not authorized**.


### 16.5 Direct G4-P0 artifact confirmation

The exact G4-P0 build artifact was also downloaded and parsed directly:
- Run `46257195677`, artifact `15309164787`.
- DTB size: 116,146 bytes.
- DTB SHA256: `c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8`.
- `/mmc@fe310000` (`&sdhci`, eMMC) status: `disabled`.
- `/mmc@fe2b0000` (`&sdmmc0`, TF) status: `disabled`.
- `/mmc@fe2c0000` (`&sdmmc1`, SDIO) status: `disabled`.
- `/syscon@fdc20000/io-domains` status: `okay`; all nine supply properties absent.

This confirms that both frozen G3 and G4-P0 DTBs intentionally disable the Linux eMMC and TF hosts. The known G4-P0 mixed boot succeeded using eMMC SPL and TF U-Boot/kernel loading before Linux DT-controlled host drivers were initialized; it does not demonstrate Linux-side eMMC/TF host operation.

### 16.6 Final first-candidate DTB delta relative to G4-P0

To preserve the user's required mixed-boot configuration through Linux handoff, the first G4-P1 candidate must make the following three-node semantic changes relative to the exact G4-P0 DTB:

1. `/syscon@fdc20000/io-domains`: restore the nine verified G3/golden supply phandles; retain `status = "okay"`.
2. `/mmc@fe310000` (`&sdhci`, eMMC): set `status = "okay"`.
3. `/mmc@fe2b0000` (`&sdmmc0`, TF): set `status = "okay"`.

Keep `/mmc@fe2c0000` (`&sdmmc1`, SDIO) disabled; keep GMAC1/MDIO1/RTL8211F PHY disabled; preserve all other G3/G4-P0 isolation settings. The G3 DTB supplies all original nine phandle values, while G4-P0 provides the matching kernel Image/config. The candidate must be generated from the exact G4-P0 DTB (restore nine properties and enable two MMC hosts) or from the G3 DTB with an independently proven exact equivalent set of node states. Preferred approach is G4-P0 DTB as the base to minimize provenance ambiguity.

This intentionally reintroduces Linux eMMC and TF host initialization while retaining the already-established eMMC SPL → TF U-Boot proper → TF kernel/initramfs mixed boot. eMMC's VMMC regulator interaction is not suppressed; it is part of the real target configuration and must be captured in the next authorized runtime observation.

The compiled DTB acceptance diff must show only:
- nine IO-domain supply-property additions;
- eMMC `&sdhci` status `disabled` → `okay`;
- TF `&sdmmc0` status `disabled` → `okay`.

No other node/property/config/Image change is allowed. This is a DTB-only candidate; reuse G4-P0 Image and kernel.config. No build has yet been run for this corrected candidate.


## 17. G4-P1 DTB-only workflow authored (2026-11-29)

Workflow added:
`.github/workflows/build-panther-x2-g4-p1-dtb-only.yml`
Commit: `e1282b650875c22f667cf8b4ee9b049e1713c1cf`.

The workflow is manual-dispatch only and is designed to:
- download frozen G3 artifact `15192123549` for the verified nine IO-domain supply phandles;
- download G4-P0 artifact from run `46257195677`, artifact `15309164787`, as the exact DTB/Image/config base;
- verify both input SHA256SUMS;
- assert G3 IO-domain compatible/status and G4-P0 IO-domain/MMC node starting states;
- restore all nine supply properties using the exact G3 phandle values;
- set Linux eMMC `/mmc@fe310000` and TF `/mmc@fe2b0000` status to okay;
- retain SDIO `/mmc@fe2c0000`, GMAC1, MDIO1 and PHY disabled;
- compare decompiled G4-P0 and candidate DTBs, requiring exactly 13 changed text lines (nine added supply properties and two status replacements, each represented by removal/addition);
- reuse G4-P0 Image and kernel.config without a kernel build;
- upload a DTB-only build artifact, explicitly stating no hardware access, physical writes, boot authorization or runtime probe authorization.

Important status distinction: the workflow file is authored and committed, but has NOT been dispatched or executed. Its shell/Python audits, actual CI artifact downloads, and generated DTB diff remain unverified until a manual workflow run completes. No physical TF write, hardware boot, PMIC access or selector transaction has occurred or been authorized.

Potential audit hardening before first dispatch: inspect the phandle-target resolution script against the actual decompiled G3 DTB structure and validate the workflow YAML/action inputs with a workflow linter or GitHub's workflow parser. Do not treat workflow creation as build PASS.


## 18. G4-P1 workflow hardening and frozen-input recheck (2026-11-29)

### 18.1 Phandle resolver hardening

The original workflow's phandle-target resolver used a regular expression over decompiled DTS text. That was too fragile for nested node structure and did not independently assert the regulator node names. It has been replaced with a brace-aware node-stack parser.

For each of the nine IO-domain supply properties, the updated audit now:
- reads the phandle from the frozen G3 DTB and candidate DTB;
- requires the numeric phandle to remain identical;
- resolves the phandle independently in both DTBs;
- requires the target node basename to match the expected RK809 regulator: LDO_REG6, SWITCH_REG1 or DCDC_REG5.

Workflow hardening commit: `b7f4d21a1f3a0f4941f0957e5d044105b725e98b`.

### 18.2 Frozen G4-P0 artifact recheck

The exact G4-P0 artifact `15309164787` was downloaded again and inspected:
- ZIP size: 211,542,164 bytes.
- ZIP SHA256: `ca49bf801968738fcb93a52abb95330743e4099b551ca72997b5d9376ba14c82`.
- Contains `output/Image`, `output/kernel.config`, `output/dtb/rockchip/rk3566-panther-x2.dtb`, and `output/SHA256SUMS` at the exact paths consumed by the G4-P1 workflow.
- Embedded G4-P0 DTB SHA256 remains `c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8`.
- Embedded manifest explicitly records build-only, no hardware access, no PMIC register access and no physical media writes.

This confirms the G4-P0 artifact layout and key DTB identity match the workflow's declared inputs. The previously inspected G3 artifact remains the source for the nine verified phandles.

### 18.3 Remaining validation boundary

- Workflow source and phandle audit: **HARDENED / STATIC REVIEWED**.
- G3/G4-P0 artifact existence and G4-P0 file paths: **DIRECTLY VERIFIED**.
- Full workflow execution on GitHub Actions: **NOT YET RUN**.
- Candidate DTB and exact 13-line semantic diff: **NOT YET GENERATED / VERIFIED**.
- Physical TF write, boot, selector transaction: **NOT AUTHORIZED**.

The workflow remains manual-dispatch only. Do not mark G4-P1 build PASS until an Actions run completes and the uploaded artifact, hashes, supply target map, MMC statuses and full DTB diff have all been independently checked.


## 19. G4-P1 DTB-only workflow execution and artifact audit (2026-11-29)

### 19.1 Actions execution

- Run: `46271031596`
- Job: `141371764095`
- Job conclusion: **SUCCESS**
- Checkout commit: `8df9dbd47748bccf955f50a37de33ac706f4dcc0`
- All seven substantive steps completed: checkout, tool installation, G3 artifact download, G4-P0 artifact download, candidate construction/audit, artifact upload.
- Artifact: `panther-x2-g4-p1-mixed-boot-dtb-only-build`
- Artifact ID: `15314067627`
- ZIP size: 12,216,148 bytes
- GitHub artifact SHA256: `e4813b197d04f3b4e7e162131d8a3d3d4f568d4a99781ad6f20e88757ffcb862`
- Retention expiry: 2026-12-29.

### 19.2 Independent downloaded artifact verification

The artifact ZIP was downloaded and unpacked independently. It contains exactly nine files: manifest, supply phandle map, reused Image, SHA256SUMS, candidate DTB, kernel.config, full G4-P0/G4-P1 decompiled DTS files and the unified DTB diff.

All five files covered by the output SHA256SUMS verified successfully.

Key hashes:
- Candidate DTB: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`
- Reused Image: `92b4321d4e2a5ec6d8461a07b78209de3e0d4de9873fda900baa5e68bff1ca9e`
- Reused kernel.config: `c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`

The unified DTS diff was independently inspected. It contains exactly:
- nine additions: `pmuio1/2-supply` and `vccio1..7-supply`, with values copied from G3;
- eMMC `/mmc@fe310000` status `disabled → okay`;
- TF `/mmc@fe2b0000` status `disabled → okay`.

No other DTS node/property changes appear in the diff. The SDIO host and GMAC-related disabled states remain untouched from G4-P0. The workflow log independently resolves all nine phandles to the intended regulator node names: LDO_REG6, SWITCH_REG1 and DCDC_REG5.

### 19.3 Workflow log caveat

The workflow completed successfully but emitted harmless GNU grep warnings because the loop pattern used `^+` in an extended regular expression. The full diff itself and the exact 13-line change count are correct, and all per-property checks still passed. Before reusing this workflow for later candidate generations, change the pattern to `^[+]` to remove warnings. This is a workflow hygiene fix, not a reason to invalidate this artifact.

### 19.4 Updated gate status

- G4-P1 DTB-only CI build: **PASS**.
- Candidate DTB and exact semantic delta: **PASS**.
- Kernel Image/config reuse: **PASS** (manifest and artifact hashes recorded).
- Physical TF write: **NOT DONE**.
- Panther boot / Linux MMC host initialization / PMIC runtime behavior: **NOT TESTED**.
- G4-P1 hardware boot and runtime probe: **NOT AUTHORIZED**.

The output is a DTB-only candidate artifact, not a flashable image. The next step is a separate read-only packaging/boot-chain compatibility review and an explicit physical test authorization gate. Do not write SU08G or start the board merely because this CI job passed.


## 20. G4-P1 boot-chain compatibility review (2026-11-29)

Scope: read-only comparison of the successful G4-P0 PREPARE-ONLY package contract, the checked-in G4-P0 `boot.cmd` and `init`, the G4-P0 packaging workflow, and the successful G4-P1 DTB-only artifact. No hardware access or media operation.

### 20.1 Boot chain compatibility

The checked-in G4-P0 boot script performs the following fixed sequence:
- sets the existing serial/earlycon/rdinit bootargs;
- selects `mmc 1`;
- loads `/Image` from `mmc 1:1` at `0x00280000`;
- loads `/uInitrd` from `mmc 1:1` at `0x0a200000`;
- loads `/dtb/rockchip/rk3566-panther-x2.dtb` from `mmc 1:1` at `0x0a100000`;
- invokes `booti 0x00280000 0x0a200000 0x0a100000`;
- on load/boot return, holds in a loop and does not save the U-Boot environment or perform an automatic reset/fallback.

The G4-P1 candidate preserves the same Image and kernel.config as G4-P0 and changes only the DTB. The DTB filename/path and load address are unchanged. The nine IO-domain properties and two Linux MMC host statuses do not change the U-Boot script parser, legacy uInitrd format, kernel Image format, or booti argument contract.

Thus the existing eMMC SPL → TF JP-TvBox U-Boot proper → TF Image/uInitrd/DTB → RAM initramfs chain is **statically compatible** with the G4-P1 DTB-only candidate. This is not evidence of a successful G4-P1 hardware boot.

### 20.2 Initramfs behavior and Linux MMC enablement

The existing G4-P0 `/init` mounts procfs and sysfs, prints device-tree/platform/driver/mount/dmesg observations, and enters an interactive shell. It does not mount persistent filesystems or issue block-device write operations.

G4-P1 changes Linux eMMC `&sdhci` and TF `&sdmmc0` from disabled to okay. Consequently, Linux may enumerate the eMMC and TF block devices and their partitions. The initramfs script itself still does not mount or write them. Enumeration is not equivalent to a block write; however, this candidate intentionally enables the Linux eMMC host and therefore does not claim that the kernel will never access eMMC. Driver initialization, card detection, partition scanning, and any host/controller side effects must be observed at runtime.

The existing `/init` text and `boot.cmd` banner identify G4-P0. They are descriptive labels, not boot-critical parameters. A G4-P1 package should use G4-P1-labelled copies for clear provenance, while preserving the functional commands, bootargs, addresses, stop loop, and initramfs observation behavior byte-for-byte except for those labels. No change to the eMMC SPL or TF U-Boot proper is indicated by the DTB-only delta.

### 20.3 Packaging gap

The G4-P1 DTB-only artifact contains:
- reused G4-P0 Image;
- reused G4-P0 kernel.config;
- G4-P1 DTB;
- supply phandle map, build manifest, SHA256SUMS and decompiled DTS/diff audit files.

It does **not** contain a complete TF PREPARE-ONLY image, `boot.scr`, `uInitrd`, JP-TvBox U-Boot proper, or the frozen B1 BusyBox support payload. The existing G4-P0 packaging workflow hard-codes the G4-P0 build artifact and G4-P0 runtime scripts, so it must not be reused unchanged: it would package the old G4-P0 DTB and misleading G4-P0 labels.

A separate G4-P1 PREPARE-ONLY packaging workflow is therefore required. It should consume the exact G4-P1 DTB-only artifact and frozen B1 boot-support artifact, reuse the same G4-P0 boot chain, BusyBox, initramfs behavior, image geometry and U-Boot raw offset, substitute only the G4-P1 DTB, and independently verify the final TF filesystem and image hashes. It must remain runner-local and explicitly record `physical_media_writes=none`.

### 20.4 Gate status

- Bootargs / load paths / load addresses / booti contract: **STATICALLY COMPATIBLE**.
- eMMC SPL and TF U-Boot proper: **unchanged; no new boot-stage binary required**.
- G4-P1 Image/config reuse: **DIRECTLY VERIFIED by G4-P1 artifact manifest and hashes**.
- G4-P1 DTB path and filename: **compatible with existing TF layout**.
- G4-P1 initramfs / full TF PREPARE-ONLY package: **NOT YET BUILT**.
- G4-P1 physical boot / Linux MMC enumeration / RK809 runtime behavior: **NOT TESTED**.
- SU08G physical write: **NOT DONE**; balenaEtcher remains the only permitted physical image-writing method.
- Hardware boot authorization: **NOT GRANTED**.

Next controlled action: author a separate G4-P1 PREPARE-ONLY packaging workflow and audit it statically before dispatch. Do not modify the G4-P0 package/workflow or reuse its output as a G4-P1 image.


## 21. G4-P1 PREPARE-ONLY packaging workflow authored (2026-11-29)

Added a separate packaging path; the G4-P0 package workflow is not reused or modified.

Files:
- `.github/workflows/package-panther-x2-g4-p1-runtime.yml`
- `scripts/panther-x2-g4-p1-runtime/boot.cmd`
- `scripts/panther-x2-g4-p1-runtime/init`

Commits:
- Workflow: `53731d420ca6f0bc8ad64a035e834f0677df16d1`, then artifact-name correction `8d38713b4030e839e15b43998f2b0465781a4018`.
- G4-P1 boot script: `c94f72aebaecdad8605bc7699f8f3d5fe1ec1a35`.
- G4-P1 init script: `82b20f6af777bbbcef6fcfed9b6ca5f07abd0acd`.

The new manual workflow accepts a G4-P1 build run ID, downloads the exact G4-P1 DTB-only artifact and frozen B1 boot-support artifact, verifies their internal SHA256SUMS and frozen BusyBox/U-Boot hashes, then assembles a runner-local SU08G-sized PREPARE-ONLY image. It reuses the existing eMMC SPL → TF JP-TvBox U-Boot proper chain, the same raw U-Boot offset, GPT/ext4 geometry, kernel Image, BusyBox and boot memory addresses. It substitutes the G4-P1 DTB and G4-P1-labelled boot/init scripts.

The G4-P1 init script remains RAM-only and does not mount persistent filesystems or write block devices. It explicitly reports Linux eMMC/TF host and block-device enumeration because G4-P1 enables both Linux MMC hosts; enumeration/partition scanning may occur and is not described as “no eMMC access”. The script adds observation of the expected MMC platform devices and `/sys/class/block`, while avoiding writes to PMIC/GRF, regulator controls, RTC, PWRKEY, or storage.

The package workflow checks:
- Panther X2 DTB model and IO-domain status okay;
- all nine IO-domain supply properties present;
- Linux eMMC `/mmc@fe310000` and TF `/mmc@fe2b0000` status okay;
- SDIO `/mmc@fe2c0000` and GMAC1 disabled;
- inherited RK809 probe/PMIC side effects disclosed;
- image capacity, GPT geometry, U-Boot raw LBA 16384, read-only filesystem verification, and output SHA256 inventory.

**Important:** the workflow and scripts are authored but have not yet been dispatched or executed. This is not a packaging PASS and produces no authorized physical write/boot. Static review must still validate the full workflow for stale paths, correct artifact identity, labels, and all DTB/config assertions before first dispatch.


## 22. G4-P1 package workflow static review corrections (2026-11-29)

Workflow update commit: `750958ed86d354df62a810cd4ad946283b68a63e`.

Corrections applied:
- Require the downloaded G4-P1 build manifest to identify candidate `G4-P1-mixed-boot-DTB-only`, frozen G4-P0 run `46257195677`, and G3 run `45984035650`. This supplements SHA256 checks with provenance assertions.
- Correct stale G4-P0-era "IO-domain binding-only" labels in the G4-P1 package's TEST-INFO and manifest to "mixed-boot IO-domain runtime".
- Mount the final ext4 partition for offline read-only inspection with `ro,noload`, preventing journal replay during the audit mount.

The workflow remains unexecuted. Additional pre-dispatch checks still required:
- Validate that the selected G4-P1 kernel config provides a usable initial console for the RAM initramfs (including devtmpfs/console node availability); the package workflow currently does not assert this explicitly.
- Confirm BusyBox/initramfs applet and /dev setup against the frozen B1 artifact, including interactive UART shell behavior.
- Check the final G4-P1 manifest and TEST-INFO strings for any remaining stale G4-P0 descriptions.
- Validate shell/YAML syntax and run the workflow only after these checks.

No physical media operation or hardware authorization is implied by these workflow edits.


## 23. G4-P1 initramfs console/devtmpfs audit and corrections (2026-11-29)

A focused review of the actual G4-P1 packaging workflow and init script found that the initramfs created an empty `/dev` directory but did not create `/dev/console` before the kernel executes `rdinit=/init`. The init script also did not explicitly mount devtmpfs. Therefore BusyBox applet presence and shell syntax checks alone were insufficient to establish a usable serial interactive shell.

Corrections committed:
- Workflow now requires `CONFIG_TTY=y`, `CONFIG_SERIAL_8250=y`, `CONFIG_SERIAL_8250_CONSOLE=y`, `CONFIG_DEVTMPFS=y`, and `CONFIG_DEVTMPFS_MOUNT=y` in the reused G4-P1 kernel config. This is an assertion only; it does not alter kernel configuration.
- G4-P1 initramfs assembly creates `/dev/console` (character device 5:1, mode 0600) and `/dev/null` (character device 1:3, mode 0666) before cpio creation. The extracted archive is checked to contain both character devices.
- G4-P1 `/init` explicitly attempts to mount devtmpfs on `/dev`, warning if that fails while preserving the pre-created console node.
- No new kernel build, DTB change, physical media operation, or hardware access was performed.

Commits:
- Kernel config gates: `7c3274b01dfdbeaf819aef8a453552df155fb2b8`.
- Explicit devtmpfs mount in init: `225be77c5d0fa0b05246a95613a9e2f1a8434568`.
- Pre-created console/null nodes and archive checks: `299a8c73800af4cc8497434714be0cdba1cf828e`.

Remaining verification:
- The new config assertions have not yet been run against the actual downloaded G4-P1 kernel.config in CI. They may fail if any required option is absent; that outcome must be investigated from the frozen config / golden baseline, not bypassed by weakening the check.
- The initramfs archive's character-device entries will be verified by the packaging workflow when run.
- Actual UART shell behavior remains unverified until a separately authorized hardware test.

G4-P1 packaging remains **NOT RUN / NOT PASS**.


## 24. Golden initramfs behavior reconciliation and packaging corrections (2026-11-29)

The previous review's proposed explicit `mount -t devtmpfs devtmpfs /dev` was withdrawn. Frozen B1/G4-P0 behavior relies on `CONFIG_DEVTMPFS=y` and `CONFIG_DEVTMPFS_MOUNT=y` for kernel-managed automatic mounting; the established `/init` mounts procfs and sysfs, not devtmpfs. G4-P1 now preserves that golden behavior rather than introducing a redundant mount attempt.
Golden baseline evidence from repository records:
- B1 kernel config fragment and verifier require `CONFIG_DEVTMPFS=y`, `CONFIG_DEVTMPFS_MOUNT=y`, `CONFIG_TTY=y`, `CONFIG_SERIAL_8250=y`, `CONFIG_SERIAL_8250_CONSOLE=y`, and serial platform/earlycon support.
- G4-P0 offline artifact review records the same devtmpfs and serial console config and confirms its init mounts procfs/sysfs only before entering the shell.
- G4-P0 build/package config requires `CONFIG_REGULATOR_RK808=y` in addition to the RK809 MFD/RTC/PWRKEY and IO-domain components; G4-P1 inherits this frozen config and package checks it.

Further corrections:
- The G4-P1 packaging runner now invokes `sudo mknod` for `/dev/console` (5:1) and `/dev/null` (1:3), since ordinary hosted-runner users do not necessarily have CAP_MKNOD. The cpio archive is still checked after extraction for both character devices.
- Removed the redundant explicit devtmpfs mount from G4-P1 `/init`; kernel auto-mount remains controlled by the frozen config.
- No kernel config, Image, DTB, SPL, U-Boot, or physical media was changed.

Commits:
- Device-node creation with runner privilege: `fa3bc2f554abe9be8a7495c035713acfcaf50d33`.
- Restore golden automatic devtmpfs behavior: `46ddf117dd0a89f0e791b2c52e7cdcfa14847732`.

The G4-P1 package workflow is still not executed. The actual G4-P1 kernel.config checks and cpio device-node checks will be decided by CI; the source baseline strongly supports the required boot-critical config, but the exact frozen G4-P1 artifact has not yet been downloaded and inspected in this review. No hardware authorization is implied.


## 25. First G4-P1 PREPARE-ONLY workflow attempt: isolated permission failure (2026-11-29)

Run: `46273615452`; job: `141379803670`; workflow revision: `28cf43376cf916dd731a140428bbb8ea0b3f9eb9`.

Outcome: failed in step "Build passive RAM initramfs and U-Boot script". All preceding input downloads, SHA256 verification, provenance checks, frozen config checks, DTB assertions, and initramfs assembly through uInitrd creation succeeded. The G4-P1 and B1 source artifacts were accepted and verified. Recorded source hashes:
- G4-P1 Image: `92b4321d4e2a5ec6d8461a07b78209de3e0d4de9873fda900baa5e68bff1ca9e`
- G4-P1 DTB: `f61ec7417c7443ecea01af726859d6f5fa225a6bfdc053549a3b3e10ed90816c`
- G4-P1 kernel.config: `c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`
- BusyBox: `2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`
- JP-TvBox U-Boot: `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`

Failure was solely during archive extraction for offline verification:
`cpio: dev/console: Cannot mknod: Operation not permitted`
`cpio: dev/null: Cannot mknod: Operation not permitted`

The archive had been created successfully after privileged `sudo mknod`; uInitrd was also created and its AArch64 ramdisk header verified. The subsequent extraction command used unprivileged `cpio -idm`, which could not recreate character devices. This is a runner permission issue in the verifier, not evidence of a kernel, DTB, PMIC, or Panther hardware failure.

Correction committed after this run:
- Workflow extraction now uses `sudo cpio -idm --quiet` so the archive's character device nodes can be faithfully materialized for verification.
- Commit: `e0b6fe393b70606e1ff84ec86f2e5b642fd3f107`.

The run did not reach image creation, GPT/ext4 checks, final SHA256 inventory, or artifact upload. It produced no distributable PREPARE-ONLY image. No physical media was touched. The corrected workflow has not yet been rerun; next action is a new workflow_dispatch on the updated main branch with the same G4-P1 input run ID `46271031596` and frozen B1 input. Only after a successful run should the complete image undergo offline audit. No SU08G write or hardware boot authorization is implied.


## 26. G4-P1 PREPARE-ONLY package successfully built and independently inspected (2026-11-29)

Workflow run: `46274025751`; job: `141381092098`; source revision: `4376ed7b1d84733aba8f6d12c390b9a43d25dd71`.
- Job conclusion: success; all 10 substantive steps passed.
- Artifact: `panther-x2-project-a-g4-p1-runtime-PREPARE-ONLY`
- Artifact ID: `15314962736`
- Artifact ZIP size: 26,372,116 bytes
- Artifact ZIP SHA256: `c694aa6d38f2c0a469c1c304c174b8b79a6b327f16e9c3679805284dda6d46ff`
- Artifact expires: 2026-12-29.
- [Workflow run](https://github.com/njosd/panther-x2-armbian/actions/runs/46274025751)
- [Artifact](https://github.com/njosd/panther-x2-armbian/actions/runs/46274025751/artifacts/15314962736)

Independent local artifact inspection:
- Downloaded ZIP SHA256 matched the GitHub artifact digest.
- All 14 entries in artifact `SHA256SUMS` verified.
- Compressed image zstd integrity test passed; decompressed size exactly 7,948,206,080 bytes.
- Decompressed image SHA256: `f787cb61f51177977f0d5bee9538f44dc37e3440954f706e0dfd18ed18069fda`.
- Compressed image SHA256: `1d05862952165ec4f34c8252ae643aaa3fde253e13961e9d3bd56f075751a1d9`.
- GPT primary and backup signatures are present; primary header points to backup LBA 15,523,839; partition 1 is `PANTHER_BOOT`, LBA 32,768–15,523,806; capacity 15,523,840 sectors × 512 bytes.
- Alignment warning remains: partition end is not aligned to a 2048-sector boundary, with 32,734 free sectors after it. This geometry was intentionally preserved from the frozen image design and not silently changed.
- uInitrd header identifies AArch64 Linux RAMDisk, gzip compressed, data size 496,006 bytes, load/entry address 0.
- Actual frozen kernel.config independently confirms `DEVTMPFS=y`, `DEVTMPFS_MOUNT=y`, `TTY=y`, `SERIAL_8250=y`, `SERIAL_8250_CONSOLE=y`, `SERIAL_8250_DW=y`, `SERIAL_OF_PLATFORM=y`, `SERIAL_EARLYCON=y`, `MFD_RK8XX_I2C=y`, `REGULATOR_RK808=y`, `RTC_DRV_RK808=y`, `INPUT_RK805_PWRKEY=y`, and `ROCKCHIP_IODOMAIN=y`.

Manifest boundary:
- Linux eMMC and TF hosts are `okay`; SDIO and GMAC1/MDIO/PHY remain disabled.
- Init does not mount persistent filesystems.
- PMIC probe/register writes are expected; IO-domain selector transactions require runtime observation.
- Manifest records `physical_media_writes=none`, `hardware_access=none`, and `boot_authorization=not_granted`.

Status: G4-P1 full PREPARE-ONLY image creation and artifact integrity are PASS. This is not yet a physical-media write authorization or a G4-P1 hardware runtime PASS. Before any hardware boot, complete the separate admission review of image contents, exact SU08G identity, mixed eMMC-SPL/TF-U-Boot boot chain, PMIC effects, external stop/recovery method, and explicit user authorization. Do not disable the eMMC SPL source; Linux eMMC host remains enabled as required by the mixed-boot plan.


## 27. G4-P1 first physical runtime: IO-domain binding and storage enumeration (2026-11-29)

This addendum records the first G4-P1 real-board boot and the subsequent read-only shell inspection. It supersedes the pre-boot runtime status in earlier sections where those sections say that G4-P1 physical boot or MMC enumeration had not yet occurred. It does not waive the selector transaction safety gate.

### 27.1 Observed boot and IO-domain device

- G4-P1 successfully booted the 6.18.63 kernel into the RAM initramfs interactive UART shell.
- The DTB IO-domain node is present and `okay`; all nine supply properties are present.
- The platform device is `fdc20000.syscon:io-domains`, with compatible `rockchip,rk3568-pmu-io-voltage-domain`.
- Its sysfs `driver` symlink resolves to `/sys/bus/platform/drivers/rockchip-iodomain`.
- Its `uevent` reports `DRIVER=rockchip-iodomain`.
- Its device directory exposes regulator supplier devlinks and an I2C supplier devlink.

**Interpretation:** the platform driver is bound, which means the platform probe returned success. This is stronger than merely observing the DT node or platform device. It is not proof that every GRF selector write succeeded: the fixed RK3568 handler discards the return values from its `regmap_write()` calls and returns success regardless. Nor does binding prove physical rail voltages or selector readback.

### 27.2 Important probe-side-effect clarification

The fixed-source `drivers/soc/rockchip/io-domain.c` probe path:
1. obtains each declared optional regulator supply;
2. calls `regulator_get_voltage()`;
3. validates the returned software voltage;
4. invokes the SoC-specific IO-domain write callback for each acquired supply;
5. registers a regulator notifier.

For RK3568, the callback writes selector registers for indices 1, 2, 4, 5, 6, 7 and 8; indices 0 and 3 have no selector write in this implementation. The callback does not propagate `regmap_write()` failures. Therefore the successful driver binding establishes that the probe completed its software path, but not that the selector bus transactions completed successfully.

Consequently, although no manual GRF/PMIC write command was issued from the shell, **G4-P1 boot did invoke the IO-domain driver's automatic probe-time GRF selector write path**. This is expected driver behavior and must be included in the physical-runtime record. It is not evidence of an accidental manual write by the operator.

### 27.3 MMC enumeration
Read-only sysfs queries returned:
- `/sys/bus/mmc/devices/mmc0:0001/name` → `DF4032`
- `/sys/bus/mmc/devices/mmc0:0001/type` → `MMC`
- `/sys/bus/mmc/devices/mmc1:e624/name` → `SU08G`
- `/sys/bus/mmc/devices/mmc1:e624/type` → `SD`

This confirms Linux enumerated the eMMC and the intended SU08G TF card. The earlier boot log also showed their block devices and partitions.

### 27.4 Persistent storage boundary

`/proc/mounts` contained only:
- RAM `rootfs`;
- `proc`;
- `sysfs`.

No eMMC or TF filesystem was mounted by the initramfs. This confirms the intended no-persistent-filesystem-mount behavior. It does not mean the eMMC was untouched: its host was enabled, and card identification / block enumeration / partition scanning occurred. No persistent block write was observed in the supplied log or these read-only checks; this is not a hardware write-block guarantee.

### 27.5 Runtime status update

| Check | Result |
|---|---|
| G4-P1 kernel reaches interactive RAM initramfs | **PASS-RUNTIME** |
| IO-domain DT node and nine supply properties | **PASS-RUNTIME** |
| `rockchip-iodomain` platform driver binding / probe completion | **PASS-RUNTIME** |
| Regulator supplier links present | **OBSERVED**; individual voltage values not measured |
| Probe-time selector write path | **EXECUTED BY DRIVER**; individual transaction success not verified |
| Actual selector register values / physical rail voltages | **NOT VERIFIED** |
| eMMC and SU08G TF identification | **PASS-RUNTIME** |
| Persistent filesystem mounts | **NONE OBSERVED** |
| Persistent block writes | **NONE OBSERVED**; not a write-block guarantee |
| GMAC1 / MDIO / PHY and SDIO networking | **DISABLED; NOT TESTED** |
| Wired TX / DHCP / network acceptance | **NOT TESTED** |

### 27.6 Next gate

G4-P1's first-boot and basic enumeration objectives are complete. Do not repeat this boot merely to reproduce the same observations.

The next action remains host-side, read-only analysis: reconcile the runtime supplier devlinks with the nine DTS supply properties and regulator-provider identities, then inspect the captured boot log for IO-domain/regulator probe diagnostics (voltage-query errors, missing supplies, over-voltage warnings, or GRF errors). Do not manually bind/unbind the driver, access GRF/PMIC registers, use devmem/debugfs for selector probing, change regulator controls, or trigger another consumer probe.

G4-P1 is **PASS for first boot, IO-domain driver binding and MMC enumeration**, but **NOT PASS for selector transaction correctness or electrical voltage validation**. G4-P full mapping and any subsequent selector experiment remain gated on a separately reviewed bounded design and explicit authorization.


## 28. G4-P1 runtime regulator-provider identity and state (2026-11-29)

Follow-up read-only sysfs observations from the same G4-P1 RAM initramfs session resolve all four unique regulator supplier devlinks attached to `fdc20000.syscon:io-domains`.

Observed:
- I2C device `/sys/bus/i2c/devices/0-0020/name` → `rk809`.
- `regulator.9/name` → `vcc_1v8`; `state` → `enabled`.
- `regulator.14/name` → `vccio_sd`; `state` → `enabled`.
- `regulator.15/name` → `vcc3v3_pmu`; `state` → `enabled`.
- `regulator.19/name` → `vcc_3v3`; `state` → `enabled`.
- All four class devices resolve beneath the RK809 `rk808-regulator.3.auto` provider.

Reconciled nine-supply mapping (fixed Linux 6.18.63 RK3568 index order and Panther DTS):
| Index | IO-domain supply | Provider name | Runtime state |
|---:|---|---|---|
| 0 | pmuio1 | vcc3v3_pmu | enabled |
| 1 | pmuio2 | vcc3v3_pmu | enabled |
| 2 | vccio1 | vcc_3v3 | enabled |
| 3 | vccio2 | vcc_1v8 | enabled |
| 4 | vccio3 | vccio_sd | enabled |
| 5 | vccio4 | vcc_1v8 | enabled |
| 6 | vccio5 | vcc_3v3 | enabled |
| 7 | vccio6 | vcc_3v3 | enabled |
| 8 | vccio7 | vcc_3v3 | enabled |

Interpretation:
- All nine DTS supply references are resolved through four unique RK809 regulator providers in the live G4-P1 runtime.
- The provider identities and enabled states agree with the pre-existing static DTS/source mapping.
- Multiple IO domains intentionally share providers; nine supply properties do not represent nine independent rails.
- The `state=enabled` sysfs attribute is regulator-framework state, not a direct measurement of voltage at the regulator output or SoC pin.
- This query did not read `microvolts`, selector registers, or physical rail voltages. No selector readback or transaction-success evidence is added by this observation.

Updated gate:
- **PASS-RUNTIME:** all nine supply references resolve to the expected four RK809 provider identities; all four report enabled.
- **NOT VERIFIED:** actual rail voltages, ripple/transient behavior, PMUGRF selector readback, and individual `regmap_write()` transaction success.
- No further hardware boot is needed for this mapping result. Continue with host-side source/log reconciliation only; no manual bind/unbind, register access, regulator control, or network enablement.


## 29. G4-P1 boot-log reconciliation with IO-domain probe failure paths (2026-11-29)

Sources:
- User-provided complete G4-P1 boot log, captured 2026-11-29.
- Fixed source `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`, `drivers/soc/rockchip/io-domain.c`.

### 29.1 Log findings

The captured kernel log contains no IO-domain success banner. This is expected: the normal RK3568 IO-domain probe path in the fixed source does not emit a success-level message for each supply or for successful probe completion.

A focused search of the complete supplied log found none of these source-defined error strings:
- `couldn't find grf regmap`
- `couldn't get regulator`
- `Can't determine voltage`
- `is too high. May damage SoC`
- `regulator notifier request failed`
- `Couldn't write to GRF`
- `Voltage too high`

The log does show RK809 child activity (FAN53555 regulator detection, PWRKEY input registration and RTC registration), but these lines alone do not report IO-domain supply voltages.
### 29.2 Source-controlled interpretation
For this exact source:
- Missing GRF regmap, regulator-get errors other than `-EPROBE_DEFER`, negative `regulator_get_voltage()`, voltage above 3.6V, and notifier registration failure have explicit error/critical log sites.- A negative `regulator_get_voltage()` or voltage above 3.6V aborts probe.
- The observed bound driver symlink and `DRIVER=rockchip-iodomain` therefore provide the decisive evidence that probe returned success; the absence of those error strings is consistent with that result.
- The RK3568 callback `rk3568_iodomain_write()` calls `regmap_write()` for its selector transactions but ignores both return values and returns 0. Consequently the driver's outer probe cannot detect or log failures from those individual selector writes. Their absence from the log is not evidence that the writes succeeded.
- The normal initial probe path does not emit the per-supply `dev_dbg` messages used by the regulator notifier callback. No notifier event is evidenced by this boot log.

### 29.3 Other log messages kept separate

The log includes unrelated warnings/errors:
- DRM: no available VOP for display-subsystem.
- USB PHY: runtime-PM usage-count underflow (twice).
- SCMI: malformed reply and SOC_ID unsupported.
- eMMC: clock cannot be reduced below 52MHz in HS200/HS400 mode (three occurrences); eMMC nevertheless enumerated and entered HS200.

These do not identify an IO-domain regulator-get or probe failure and should not be conflated with the selector transaction result. They remain separate platform observations, not newly diagnosed here.

### 29.4 Gate update

- **PASS-RUNTIME:** RK809-backed regulator provider resolution and enabled states (see §28); IO-domain platform driver bound; probe returned success.
- **NO IO-domain probe error reported:** the complete supplied log contains none of the source-defined probe error strings listed above.
- **NOT VERIFIED:** actual regulator output voltage, SoC pin voltage, PMUGRF selector readback, and success of each individual GRF selector bus transaction.
- **No new device-side command is justified.** Continue host-side design review; do not repeat the boot, manually access GRF/PMIC, change regulator controls, or enable GMAC/PHY as part of this gate.


## 30. G4-P1 runtime reconciled with SWITCH_REG1 upstream supply and active eMMC consumer (2026-11-29)

This section reconciles the first physical G4-P1 boot with the fixed source/DTS chain and supersedes any earlier statement that the full mapping must fail at supply index 2. The earlier index-2 failure/partial-write prediction was already withdrawn in §9; this section records the runtime consistency evidence and clarifies the eMMC/VCCIO5 relationship.

### 30.1 Why SWITCH_REG1 voltage lookup succeeds

Fixed-source and board-DTS chain:
- RK809 `SWITCH_REG1` descriptor uses `supply_name = "vcc9"` and `rk817_switch_ops`; those ops have no direct voltage getter.
- The Panther RK809 PMIC node declares `vcc9-supply = <&vcc3v3_sys>`.
- `vcc3v3_sys` is a fixed regulator constrained to 3,300,000 uV.
- The RK809 regulator provider is registered in the PMIC I2C device's OF context; regulator core resolves the matching `vcc9-supply` and falls back to its upstream provider when SWITCH_REG1 has no direct voltage operation.

Therefore the IO-domain driver can obtain a software voltage of 3.3V for `vcc_3v3`. The absent SWITCH_REG1 sysfs `microvolts` attribute is not evidence of an API failure. The 3.3V is inherited from the upstream fixed-regulator declaration, not a direct measurement of SWITCH_REG1 output.

### 30.2 Runtime evidence consistent with the corrected chain

From the same G4-P1 RAM-initramfs session:
- `rockchip-iodomain` is bound to `fdc20000.syscon:io-domains`; probe returned success.
- All four unique RK809 regulator provider links were resolved; `vcc_3v3` is `regulator.19` and reported `state=enabled`.
- The boot log shows the eMMC SDHCI host/card initialization, eMMC identification and HS200 operation.
- The eMMC and IO-domain observations occurred in the same boot with the full nine-supply mapping present.

This runtime outcome is consistent with successful upstream voltage resolution for the SWITCH_REG1-backed IO-domain supplies. It contradicts the old prediction that the probe necessarily aborts at index 2.

### 30.3 eMMC and VCCIO5: shared regulator, distinct SoC IO-domain attribution

The board DTS defines:
- eMMC `&sdhci`: `vmmc-supply = <&vcc_3v3>` and `vqmmc-supply = <&vcc_1v8>`.
- IO-domain `vccio5-supply = <&vcc_3v3>`.
- GMAC1 `phy-supply = <&vcc_3v3>`, with GMAC1 disabled during this G4-P1 run.
- Rockchip RK3568 Hardware Design Guide plus Panther GMAC1 M0 pin groups attribute VCCIO5 to GMAC1 M0 / GPIO3.

Consequently:
- eMMC VMMC and the VCCIO5/GMAC1 PHY software supply references share the same RK809 SWITCH_REG1 provider (`vcc_3v3`).
- eMMC VQMMC is a separate 1.8V provider (`vcc_1v8`).
- This does **not** establish that eMMC signal pins belong to the VCCIO5 SoC bank. The available project evidence specifically attributes VCCIO5 to GMAC1 M0; eMMC's own signal-bank attribution is not asserted here.
- No board schematic/netlist has established physical PCB copper connectivity or direct voltage at the eMMC/PHY/SoC pins.

The eMMC host is an active shared consumer in this runtime, not isolated by the absence of filesystem mounts. The log's eMMC initialization/HS200 result confirms Linux host/card operation; it does not independently expose regulator enable_count or exact inter-driver probe ordering. The regulator state read was a point-in-time framework observation only.

### 30.4 Selector consequence and evidence boundary

For VCCIO5 (RK3568 IO-domain supply index 6), the fixed 6.18.63 handler calculates bit index 5 and, for the inherited 3.3V software value, issues:
- PMU GRF IO_VSEL0 offset `0x0140`, hiword-mask value `0x00200000`;
- PMU GRF IO_VSEL1 offset `0x0144`, hiword-mask value `0x00200020`.

These are selector writes for the VCCIO5 SoC IO domain. They do not enable SWITCH_REG1; they program the SoC's voltage-domain selection based on the regulator framework's reported voltage.

The complete probe's successful binding plus all nine resolved supplies establish software probe completion. They do not establish that each of the 14 individual `regmap_write()` transactions succeeded, because the RK3568 callback discards the return values. No selector readback, bus trace or physical rail measurement was obtained. The eMMC's concurrent use of the shared VMMC provider makes the shared-consumer behavior real, but does not itself prove a harmful conflict or identify exact probe ordering.

### 30.5 Updated status and next gate

- **PASS-RUNTIME:** full nine-supply IO-domain consumer bound and probe returned success in G4-P1.
- **PASS-RUNTIME:** eMMC host/card enumerated and reached HS200 in the same boot.
- **PASS-STATIC:** SWITCH_REG1 voltage fallback through `vcc9` to fixed 3.3V `vcc3v3_sys`; same relevant supply chain exists in both golden baselines.
- **PASS-STATIC:** eMMC VMMC shares SWITCH_REG1 with VCCIO5/GMAC1 PHY supply reference; eMMC VQMMC uses separate 1.8V `vcc_1v8`.
- **NOT VERIFIED:** actual selector register values, individual selector transaction success, physical VCC_3V3 rail voltage/stability, PCB copper topology, exact MMC/IO-domain probe ordering, and regulator enable reference counts.
- The G4-P1 physical boot already exercised the full mapping with the eMMC host enabled. Do not repeat the same boot or treat a second run as necessary to prove mapping/binding.
- Do not enable GMAC/MDIO/PHY, perform network tests, read/write GRF manually, alter regulator state, or change the eMMC node in the already-tested artifact. Any later experiment must have a distinct objective, exact DTB diff, and separate explicit authorization.

## 31. RK3568 IO_VSEL selector bit mapping and register-domain separation (2026-11-29)

This addendum completes the static selector-address audit from §10 and clarifies the distinction between IO-voltage selection and pin-function routing. It is based on the fixed source `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`, the existing Panther X2 DTS mapping, and the already-recorded golden-source comparison. No hardware register was read or written for this review.

### 31.1 Selector register and bit mapping

The RK3568 IO-domain callback uses three selector registers for the nine Panther supply indices:

| IO-domain index | Supply | Selector register(s) | Bit position |
|---:|---|---|---|
| 0 | pmuio1 | none | no selector write |
| 1 | pmuio2 | PMU_GRF IO_VSEL2 (`0x0148`) | bit 1 and bit 5, in two separate hiword-mask writes |
| 2 | vccio1 | GRF IO_VSEL0 (`0x0140`), IO_VSEL1 (`0x0144`) | bit 1 in each |
| 3 | vccio2 | none | no selector write |
| 4 | vccio3 | GRF IO_VSEL0, IO_VSEL1 | bit 3 in each |
| 5 | vccio4 | GRF IO_VSEL0, IO_VSEL1 | bit 4 in each |
| 6 | vccio5 | GRF IO_VSEL0, IO_VSEL1 | bit 5 in each |
| 7 | vccio6 | GRF IO_VSEL0, IO_VSEL1 | bit 6 in each |
| 8 | vccio7 | GRF IO_VSEL0, IO_VSEL1 | bit 7 in each |

For indices 2 and 4–8, the selector bit is calculated as `index - 1`. The 3.3V/1.8V selection is derived from the regulator framework voltage using the fixed-source threshold `uV > 1,980,000`. The current Panther DTS/provider chain supplies software voltage declarations for the fixed 1.8V and 3.3V providers; the `vccio_sd` value remains runtime/provider-dependent within its DTS constraint range and must not be inferred from the range alone.

The exact 14-write sequence and values for the current full mapping are already tabulated in §10. This section records the bit-level interpretation, not a second independent runtime observation.

### 31.2 Do not confuse IO_VSEL with GMAC1 route selection

The IO-domain selector registers at offsets `0x0140`, `0x0144` and `0x0148` configure voltage-selection fields for IO banks. They are distinct from the GRF route register at offset `0x0300` used for GMAC1 pin-route selection.

In particular:
- VCCIO5 selector bit 5 in IO_VSEL0/IO_VSEL1 is an IO-bank voltage-selection field.
- GMAC1 M0 pin routing is a separate GRF route/IOMUX concern.
- A selector write to VCCIO5 does not select GMAC1 M0, enable GMAC1, enable MDIO, power up the PHY, or establish link/TX operation.
- Conversely, evidence about the GMAC1 route field at `0x0300` does not establish the IO_VSEL0/1 selector state.

The existing Rockchip RK3568 domain attribution and Panther pin-group evidence associates VCCIO5 with GMAC1 M0/GPIO3. That association is a SoC/software mapping; it does not prove the board's physical copper routing or measured bank voltage.

### 31.3 Golden-baseline comparison and scope

The already-inspected 6.1.65 and 6.1.116 golden endpoints use identical IO-domain driver blobs and identical Panther DTS blobs for the relevant mapping. Their RK3568 selector algorithm therefore provides the same software mapping described above. The fixed 6.18.63 source retains that algorithm for these indices.

This comparison establishes source-level continuity; it does not provide runtime selector readback from either golden boot. No new golden hardware test is proposed or required.

### 31.4 Evidence and gate update

- **PASS-STATIC:** selector register offsets and index-to-bit mapping are identified from the fixed RK3568 handler.
- **PASS-STATIC:** IO_VSEL voltage-selection registers are distinct from the GMAC1 route register at `0x0300`.
- **PASS-STATIC:** the same relevant IO-domain implementation and Panther DTS mapping are present in both golden source endpoints.
- **NOT VERIFIED:** actual PMU_GRF/GRF selector register contents, individual `regmap_write()` transaction success, physical IO-bank voltage, PCB connectivity, and GMAC1 electrical/link/TX behavior.
- **UNCHANGED DEFECT:** the RK3568 callback ignores `regmap_write()` return values; driver binding cannot certify individual selector transaction success.
- **UNCHANGED SAFETY BOUNDARY:** no manual register access, new boot, consumer activation, GMAC1/MDIO/PHY enablement, media write, or eMMC change is authorized by this static audit.

G4-P1 remains complete for the already-observed full-map driver binding and MMC enumeration, but selector transaction correctness and electrical validation remain unverified. The full mapping is not being re-authorized or proposed for repetition.

## 32. GMAC1 M0 GPIO3 pin-group cross-check against fixed and golden DTS sources (2026-11-29)

This is a bounded source-level cross-check of the pin assignments associated with VCCIO5. It does not enable GMAC1 or test pin electrical behavior.

### 32.1 Exact DTS source comparison

The complete `arch/arm64/boot/dts/rockchip/rk3568-pinctrl.dtsi` file was fetched at these exact source endpoints:
- 6.18.63 fixed source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.
- 6.1.65 golden candidate: `unifreq/linux-6.1.y@4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`.
- 6.1.116 golden source: `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`.

The relevant GMAC1 M0 group definitions and pin ordering are identical at all three endpoints:

| DTS group | Pin order and function |
|---|---|
| `gmac1m0_miim` | GPIO3_PC4 MDC; GPIO3_PC5 MDIO |
| `gmac1m0_clkinout` | GPIO3_PC0 CLKINOUT |
| `gmac1m0_rx_bus2` | GPIO3_PB1 RXD0; GPIO3_PB2 RXD1; GPIO3_PB3 RXDV/CRS |
| `gmac1m0_tx_bus2` | GPIO3_PB5 TXD0; GPIO3_PB6 TXD1; GPIO3_PB7 TXEN |
| `gmac1m0_rgmii_clk` | GPIO3_PA7 RXCLK; GPIO3_PA6 TXCLK |
| `gmac1m0_rgmii_bus` | GPIO3_PA4 RXD2; GPIO3_PA5 RXD3; GPIO3_PA2 TXD2; GPIO3_PA3 TXD3 |

All these pin tuples use GPIO bank 3 and mux value 3 in the DTS. The group order above is also the exact order in the source file; it is relevant to the previously archived first-pin error-handling analysis, but does not establish that any runtime mux write failed.

### 32.2 Hardware Design Guide cross-check

Rockchip RK3568 Hardware Design Guide Rev V1.2 §2.3.12 / Figure 2-165 explicitly labels the GMAC1 M0 pin group as **VCCIO5 Domain**, with operating voltage 1.8V/3.3V. This independently supports the bank/domain attribution used by the Panther software mapping.

Caution: the text extraction of the guide's pin-assignment table appears to associate some PA3/PA5 signal rows differently from the exact Linux DTS pinctrl labels. The three exact Linux source endpoints agree with one another. This report therefore uses the DTS source for Linux pin-function labels and the guide's explicit Figure 2-165 domain label for the VCCIO5 attribution; it does not silently reconcile the extracted table discrepancy or claim that extracted text is a substitute for visual inspection of the original diagram.

### 32.3 Relationship to IO_VSEL

The cross-check strengthens the software-level relationship:
- IO-domain supply index 6 is `vccio5`, with Panther DTS supply `vcc_3v3`.
- The fixed RK3568 IO-domain handler maps index 6 to selector bit 5 in IO_VSEL0/IO_VSEL1.
- The hardware guide identifies the GMAC1 M0 group as VCCIO5.
- The pinctrl DTS places the GMAC1 M0 group on GPIO3 and uses mux value 3.

These are separate layers: regulator/IO-domain supply mapping, IO-bank voltage selector, and pin-function mux. A correct selector bit does not program the pin mux, and a pinctrl group declaration does not prove the physical selector state or electrical waveform.

### 32.4 Gate update

- **PASS-STATIC:** fixed 6.18.63, 6.1.65 and 6.1.116 source endpoints have identical relevant GMAC1 M0 pin-group assignments and ordering.
- **PASS-STATIC:** the Rockchip Hardware Design Guide identifies GMAC1 M0 as VCCIO5 domain.
- **PASS-STATIC:** the pin groups use GPIO3 pins and mux value 3 in all three inspected DTS source endpoints.
- **DOCUMENTATION CAVEAT:** extracted guide table text and DTS labels differ for some PA3/PA5 assignments; this discrepancy is explicitly retained rather than hidden.
- **NOT VERIFIED:** actual hardware IOMUX state, actual IO_VSEL register contents, physical VCCIO5 voltage, PCB connectivity, and RGMII waveform.
- **UNCHANGED SAFETY BOUNDARY:** no new boot, pinctrl activation, register read/write, GMAC1 enablement, PHY operation, or TX test is authorized by this source audit.

This closes the source-endpoint comparison for the relevant GMAC1 M0 pin groups. It does not change G4-P1's runtime evidence status or authorize the next hardware activation gate.

## 33. Regmap/MMIO write observability and safe evidence limits (2026-11-29)

This section audits the fixed 6.18.63 source path from the RK3568 IO-domain callback through syscon/regmap-MMIO. It determines what software-visible success and optional readback can establish. No hardware register was accessed during this source review.

### 33.1 Error propagation in the RK3568 IO-domain callback

The RK3568-specific `rk3568_iodomain_write()` issues two `regmap_write()` calls for each applicable supply index, but discards both return values and unconditionally returns 0 after the switch. The generic `rockchip_iodomain_write()` path does capture the return value, logs `Couldn't write to GRF`, and returns the error; that generic path is not the RK3568-specific callback selected for this SoC.

Consequences:
- Initial probe cannot fail because one of these RK3568 selector `regmap_write()` calls returned an error, because the callback does not propagate that error.
- The regulator notifier also cannot reject a PRE_VOLTAGE_CHANGE due to a selector write error when using this callback, because it receives the callback's unconditional 0.
- Absence of the generic `Couldn't write to GRF` message is not evidence that the RK3568-specific writes succeeded; that log is in the different generic callback.
- The probe's successful binding therefore does not certify all 14 initial selector write calls.

### 33.2 What the syscon MMIO regmap return value means

The fixed source's syscon path maps the GRF resource and constructs an MMIO regmap. For a 32-bit MMIO write, `regmap_mmio_write()` calls the configured MMIO write function (the normal little-endian path uses `writel()`) and returns 0 after the call, unless a software-side prerequisite such as clock enable fails.

The low-level `writel()` API is a void-returning MMIO accessor. It does not return a peripheral acknowledgement or a hardware-level write status. Thus, even if the RK3568 callback were corrected to propagate `regmap_write()` errors, a zero return from this syscon MMIO path would establish successful completion of the software accessor path, not independent confirmation that the selector latch changed as intended.

This is distinct from regmap transports such as I2C/SPI, where bus-transfer errors can be surfaced by the transport implementation. The Panther GRF/PMUGRF syscon path audited here is MMIO, not an I2C/SPI register transport.

### 33.3 Optional regmap debugfs readback: capabilities and limitations

The fixed source's regmap debugfs implementation creates a `registers` file with read-only mode by default. The code explicitly undefines `REGMAP_ALLOW_WRITE_DEBUGFS`; enabling write access would require modifying source. The `registers` read handler calls `regmap_read()` for each readable register, and the MMIO read path uses `readl()` and returns 0 after the accessor.

This provides a possible future, read-only software observation route **only if** the running kernel has debugfs and regmap debugfs enabled, the relevant syscon map is registered, the target offsets are readable, and the actual device exposes meaningful readback for those fields. None of those runtime availability/readback properties has been established for the current boot by this source audit.

Important limits:
- A readback matching the intended selector bits would be stronger evidence of the register's observed state at read time, but it would not prove the earlier write transaction was acknowledged or identify which actor established that state.
- A readback mismatch would be useful diagnostic evidence, but interpretation would require checking register semantics, hiword-mask behavior, reset defaults, other writers, and whether the register is genuinely readable.
- Reading through debugfs is still an actual hardware MMIO read; it is not a passive inspection of an existing log. It must not be run in the current environment without a separately reviewed, explicitly authorized test plan.
- Debugfs is optional and not a guaranteed production interface. Do not enable it, change kernel configuration, or modify the device tree merely to obtain this observation.
- The debugfs write path is disabled in this source by default and is explicitly documented as potentially dangerous; no debugfs write is proposed.

### 33.4 Evidence hierarchy and decision

| Observation | What it can establish | What it cannot establish |
|---|---|---|
| IO-domain driver bound / probe returned success | Probe did not fail through the errors it actually checks | RK3568 selector write return values or physical selector state |
| Absence of generic `Couldn't write to GRF` log | No such generic-path log was emitted | RK3568 callback write success |
| Regmap trace/log of a write, if configured | Software reached a regmap write instrumentation point | Hardware latch state or peripheral acknowledgement |
| `regmap_write()` return 0 on this MMIO map | Software MMIO accessor path returned success | Hardware acceptance/readback of the selector state |
| Read-only register readback, if safely authorized and available | Register value observed at the time of read | Historical write acknowledgement, physical rail voltage, or PCB connectivity |
| Independent voltage measurement | Physical rail voltage at the measurement point | Correct mux selection or actual signal integrity by itself |

### 33.5 Gate update

- **PASS-STATIC:** RK3568 callback discards both `regmap_write()` return values and returns 0.
- **PASS-STATIC:** syscon uses MMIO regmap; the normal 32-bit accessor uses `writel()`, which has no hardware acknowledgement return value.
- **PASS-STATIC:** fixed-source regmap debugfs register dump is read-only by default; write support is compiled out unless source is modified.
- **POSSIBLE FUTURE OBSERVATION, NOT YET AUTHORIZED:** read-only GRF/PMUGRF register readback may be considered only after checking actual debugfs/config availability, register read semantics, and a no-side-effect test plan.
- **NOT VERIFIED:** actual selector register values, any individual write's hardware acceptance, physical IO-bank voltage, and board-level electrical state.
- **UNCHANGED SAFETY BOUNDARY:** no debugfs access, direct MMIO/register read, register write, kernel/config change, reboot, GMAC1 activation, or storage modification is authorized by this audit.

**Conclusion:** There is no source-only mechanism in the current G4-P1 runtime evidence that can retroactively certify the selector writes. The safe next step is not to read registers immediately; first complete a static review of the RK3568 TRM register semantics and the actual DT resource/syscon mapping, then decide whether a narrowly scoped read-only observation is necessary and safe. G4-P1 remains unchanged and no physical validation gate is opened by §33.

## 34. TRM access-attribute clarification and selector readback feasibility (2026-11-29)

This section corrects an ambiguity in the initial reading of the RK3568 TRM register summary and records the resulting readback assessment. It is a document/source review only; no Panther hardware register was accessed.

### 34.1 Important correction: summary-column W means word width, not write-only

The RK3568 TRM Part 1 Rev 1.3 register summary lists PMU_GRF_IO_VSEL0/1/2 with `Size = W`. The note immediately below the summary defines size encodings: `B` = byte (8-bit) access, `HW` = half-word (16-bit) access, `W` = word (32-bit) access, and `DW` = double-word (64-bit) access.

Therefore, the summary's `W` does **not** mean write-only. The previous interim interpretation in the conversation that treated this column as an access permission was incorrect and is withdrawn.

The detailed register bit tables separately specify the access attributes:
- IO_VSEL0 fields include RW selector fields and RO reserved fields.
- IO_VSEL1 fields include RW IDDQ/selector fields and RO reserved fields.
- IO_VSEL2 fields include RW PMUIO2 control fields and RO reserved fields.

The Rockchip RK3566/RK3568 IO Domain Configuration Developer Guide V1.0.2 reproduces these detailed bit attributes and explicitly provides read commands and example values for addresses `0xFDC20140`, `0xFDC20144`, and `0xFDC20148`. This independently confirms that the vendor documentation intends these registers to be inspected by readback in the documented environment.

### 34.2 Address and semantic boundary

The vendor guide gives the PMU_GRF IO_VSEL register addresses as:
- IO_VSEL0: `0xFDC20140`
- IO_VSEL1: `0xFDC20144`
- IO_VSEL2: `0xFDC20148`

These correspond to PMU_GRF base `0xFDC20000` plus offsets `0x0140`, `0x0144`, and `0x0148`. They are PMU_GRF registers, not the separate main-GRF GMAC1 route register at offset `0x0300`.

The detailed field definitions support register readback as a documented observation method. A matching readback can establish the observed logical selector bits at the time of reading. It still cannot prove the physical rail voltage, PCB routing, voltage tolerance, or signal integrity.

### 34.3 Reconciliation of the two Rockchip documents

The apparent conflict arose from confusing the register summary's access width column with the detailed bit-level access-attribute column:
- TRM summary: `Size = W` means a 32-bit word access.
- Detailed register description: individual fields are marked `RW` or `RO`.
- Rockchip IO-domain guide: gives explicit read commands and sample values for all three registers.

There is no remaining basis to classify these registers as write-only solely from the summary table.

The guide is based on a Rockchip RK3566/RK3568 SDK Kernel 4.19 EVB workflow and its sample values belong to the EVB example, not Panther X2. The sample values must not be copied as expected Panther values.

### 34.4 Revised safe-observation assessment

A future narrowly scoped, read-only observation of these three 32-bit PMU_GRF addresses is technically plausible and vendor-documented. It is not automatically authorized or required. Before any live read, the test plan must still confirm:
1. The running Panther DTB maps the expected PMU_GRF syscon resource and the IO-domain driver's `grf` regmap resolves to that same PMU_GRF window.
2. The runtime exposes an already-enabled, read-only observation interface; no debugfs/configuration enablement or new kernel build is needed.
3. The exact read mechanism performs only aligned 32-bit reads at the three documented addresses, with no write, read-modify-write, or broad register dump.
4. The read is scheduled only after an explicit authorization and a review of the current boot's safety/operational constraints.

A debugfs register dump may enumerate many addresses and is therefore not automatically equivalent to the narrow three-address plan. If the only available interface performs a broad dump, do not use it for this purpose.

### 34.5 Gate update and correction to §33

- **CORRECTED:** §33's statement that the TRM summary marks IO_VSEL0/1/2 as write-only was based on a misreading of the `Size` column. `W` means 32-bit word access.
- **PASS-DOCUMENTATION:** detailed TRM fields are RW/RO, and Rockchip's IO-domain guide explicitly demonstrates read commands for all three addresses.
- **POSSIBLE FUTURE OBSERVATION:** narrow read-only 32-bit reads of `0xFDC20140`, `0xFDC20144`, and `0xFDC20148` are supported by vendor documentation, subject to runtime resource mapping and explicit authorization.
- **NOT VERIFIED:** Panther's live selector values, actual runtime read interface availability, physical rail voltages, and board-level electrical behavior.
- **UNCHANGED SAFETY BOUNDARY:** no live register read, debugfs activation, config change, reboot, GMAC1 enablement, or storage modification is authorized by this section.

This correction supersedes the interim W=write-only interpretation. It does not invalidate §33's separate conclusions about ignored `regmap_write()` return values and the absence of hardware acknowledgement from the MMIO write API.

## 35. PMU_GRF syscon resource and IO-domain parent-regmap path (2026-11-29)

This section verifies the static device-tree resource chain used by the fixed 6.18.63 IO-domain driver. It does not inspect a live device tree or perform MMIO.

### 35.1 SoC-level PMU_GRF resource

In fixed source `arch/arm64/boot/dts/rockchip/rk356x-base.dtsi`:
- `pmugrf: syscon@fdc20000` has compatible `rockchip,rk3568-pmugrf`, `syscon`, `simple-mfd`.
- Its resource is `reg = <0x0 0xfdc20000 0x0 0x10000>`.
- The child `pmu_io_domains: io-domains` has compatible `rockchip,rk3568-pmu-io-voltage-domain` and generic SoC default `status = "disabled"`.
- The separate main-GRF node is `grf: syscon@fdc60000`, resource `0xfdc60000 + 0x10000`; it is not the PMU_GRF window.

The PMU_GRF resource spans `0xFDC20000–0xFDC2FFFF`. Therefore the three IO_VSEL offsets `0x0140`, `0x0144`, and `0x0148` fall within this declared resource. Their absolute addresses are `0xFDC20140`, `0xFDC20144`, and `0xFDC20148`.

### 35.2 Panther board-level enablement and supply map

The fixed Panther board DTS `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts` extends `&pmu_io_domains` with the nine supply properties and sets `status = "okay"`. The same file declares the eMMC `&sdhci` node separately, with `vmmc-supply = <&vcc_3v3>` and `vqmmc-supply = <&vcc_1v8>`.

This confirms the source DTS layering:
1. The SoC DTSI defines the PMU_GRF syscon resource and its IO-domain child.
2. The Panther board DTS enables the child and supplies the nine regulator phandles.
3. The fixed G4-P1 runtime report records that the candidate DTB enabled this IO-domain node and that the driver bound.

The source DTS is not itself a byte-for-byte inspection of the G4-P1 runtime FDT. The runtime binding evidence is taken from the previously recorded G4-P1 boot, not inferred from this source comparison.

### 35.3 Driver parent and regmap resolution

The fixed `drivers/soc/rockchip/io-domain.c` probe first checks the platform device's parent. When the parent has an OF node, it calls `syscon_node_to_regmap(parent->of_node)`; it uses the legacy `rockchip,grf` phandle lookup only when that parent/OF-node path is absent.

Given the DTS nesting of `io-domains` beneath `pmugrf`, the intended parent node is the `pmugrf` syscon node at `0xFDC20000`. The resulting syscon regmap is therefore associated with the PMU_GRF resource, not the main GRF at `0xFDC60000`.

The `syscon_node_to_regmap()` path validates/creates the syscon regmap for the supplied syscon node; the MMIO map is created over the node's declared resource. The IO-domain callback's offsets `0x0140/0x0144/0x0148` are consequently relative to PMU_GRF base `0xFDC20000`.

### 35.4 Readback feasibility decision

The static resource chain is internally consistent:
- **PASS-STATIC:** PMU_GRF base and size are explicitly declared in the SoC DTSI.
- **PASS-STATIC:** all three IO_VSEL offsets lie within the PMU_GRF resource.
- **PASS-STATIC:** the IO-domain child is nested under the PMU_GRF syscon node.
- **PASS-STATIC:** the fixed driver uses the parent syscon node for regmap resolution in this binding.
- **PASS-STATIC:** Panther board DTS enables the child and provides the nine supplies.
- **NOT VERIFIED:** the exact live G4-P1 FDT bytes, live syscon resource mapping, runtime register interface availability, and actual selector register contents.
- **NOT VERIFIED:** physical IO-bank voltage, PCB connectivity, and signal integrity.

**Decision:** a future narrow read-only observation of the three PMU_GRF selector words is now supported by both the documented register semantics (§34) and the source-level address/parent mapping established here. The observation remains a separate, explicitly authorized hardware step. Do not use a broad debugfs dump, do not access main-GRF `0xFDC60000` for these selector values, and do not write any register.

No new boot, live FDT inspection, MMIO read/write, kernel/config change, GMAC1/MDIO/PHY enablement, or storage modification was performed or authorized by this static review.

## 36. Existing regmap debugfs interface is not a three-register narrow-read interface (2026-11-30)

This section checks whether the fixed kernel's existing regmap debugfs interface can safely read only IO_VSEL0/1/2 without reading a broad register window or changing kernel configuration. Static source review only; no target device access.

### 36.1 What the existing debugfs files do

In fixed source `drivers/base/regmap/regmap-debugfs.c`:
- The `registers` file's read handler calls `regmap_read_debugfs(map, 0, map->max_register, ...)`, i.e. the complete readable register span of that regmap, not a caller-selected register address.
- The `range` files are created for range nodes already present in the regmap's configured range tree. Their read handler uses the pre-existing `range_min` and `range_max`; userspace cannot supply arbitrary start/end offsets to this file.
- The `range` top-level file reports configured readable ranges; it is not a command interface for selecting a new range.
- The `access` file reports the regmap's access classification. It does not perform a hardware register read and cannot provide selector values.
- The `registers` file is mode 0400 in the fixed source because `REGMAP_ALLOW_WRITE_DEBUGFS` is explicitly undefined before the optional write implementation. The code comments state that write support would require direct source modification and can be dangerous.

Therefore, the stock regmap debugfs interface does not provide a safe, user-selectable three-address read operation. Reading its `registers` file would enumerate the full readable PMU_GRF regmap span and is rejected for this narrowly scoped task.

### 36.2 No source-authorized shortcut

The audited kernel source does not provide a dedicated IO-domain sysfs attribute that returns only IO_VSEL0/1/2. The regulator/IO-domain runtime evidence already recorded does not include selector readback.

A direct physical-memory reader such as `/dev/mem` or a `devmem` utility is not accepted as an automatic fallback: it bypasses the intended regmap ownership path, may be restricted by kernel policy, and has not been validated against the current runtime mapping. Installing a utility or enabling a new interface would violate the current no-install/no-config-change boundary.

### 36.3 Decision

- **PASS-STATIC:** stock regmap debugfs `registers` reads the complete readable map span.
- **PASS-STATIC:** `range` only exposes ranges preconfigured by the regmap; it is not an arbitrary address/length selector.
- **PASS-STATIC:** `access` reports permissions/classification, not register values.
- **PASS-STATIC:** write support is disabled in the fixed source unless the source is modified.
- **NO-GO for current interface:** do not read the PMU_GRF `registers` dump for this task.
- **NO-GO for workaround:** do not install/use devmem or access `/dev/mem` as a shortcut under the present constraints.
- **NOT VERIFIED:** whether this exact running image exposes debugfs, whether any configured PMU_GRF subrange happens to isolate the selector words, and the actual selector values.
- **UNCHANGED SAFETY BOUNDARY:** no live register read/write, debugfs mount or activation, utility installation, kernel/config modification, reboot, GMAC1 enablement, or storage modification was performed or authorized.

**Conclusion:** the existing stock interface does not meet the required three-address-only observation boundary. Do not perform a live read in the current setup. If selector readback later becomes necessary, it requires a separately reviewed and explicitly authorized mechanism that can issue exactly three aligned 32-bit reads through a controlled kernel-owned path; otherwise retain the selector state as unverified and proceed using the existing runtime evidence.
