# Panther X2 Project A — G3 to G4-P0 frozen-input delta audit

Date: 2026-11-29

## 1. Scope

Read-only inspection of the original G4-P0 build artifact, including the generated G3 baseline and G4-P0 final DTS, Kconfig diff, audit outputs, and manifests. No rebuild and no Panther hardware access.

Source artifact:
- Workflow run: 46257195677
- Job: 141332585464
- Artifact: panther-x2-g4-p0-iodomain-binding-only-build
- Artifact ID: 15309164787
- G3 input run: 45984035650
- G3 input artifact: panther-x2-g3-rk809-regulator-provider-build-only
- G3 config SHA256: bfcadc0626f0a96b369e1475accf0efcedc9adaae8464ea85291c4afa12d9794
- G3 DTB SHA256: 9364c6d7aadddb8520388418e8db570e0b4020a38c5ceb8acbd2343165bb5209
- G4-P0 config SHA256: c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2
- G4-P0 DTB SHA256: c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8

## 2. DTB exact diff — PASS

The archived `logs/G4-P0-DTB.diff` contains exactly one changed node, `/syscon@fdc20000/io-domains`:

- `status`: `disabled` -> `okay`
- Deleted properties: `pmuio1-supply`, `pmuio2-supply`, `vccio1-supply`, `vccio2-supply`, `vccio3-supply`, `vccio4-supply`, `vccio5-supply`, `vccio6-supply`, `vccio7-supply`
- `compatible` and `phandle` unchanged.

No other DTB node/property difference appears in the full generated DTS diff. The diff is exactly 11 changed lines (one status removal, one status addition, nine supply-property removals).

The independent build audit records:
- model=Panther X2
- compatible=rockchip,rk3568-pmu-io-voltage-domain
- status=okay
- all_nine_supply_properties_absent=yes
- gmac1_status=disabled

## 3. Kernel config exact diff — PASS

The archived `logs/g4-p0-config-diff.txt` contains exactly one Kconfig change:

```diff
-# CONFIG_ROCKCHIP_IODOMAIN is not set
+CONFIG_ROCKCHIP_IODOMAIN=y
```

No other kernel.config line changed between the frozen G3 input and the G4-P0 output.

G3 inherited config and isolation gates were checked in CI. The G4-P0 build also required the RK809/I2C/RTC/PWRKEY/regulator support to remain enabled and explicitly required STMMAC, Rockchip DWMAC, MDIO, PHYLIB, Realtek PHY, Bluetooth and wireless stack options to remain disabled.

## 4. Combined result

**PASS — G4-P0 is a minimal delta from the frozen G3 candidate.**

Across DTB and kernel config, the only changes are:
1. Enable the IO-domain DT node.
2. Remove its nine supply properties.
3. Enable `CONFIG_ROCKCHIP_IODOMAIN=y`.

This matches the intended binding-only experiment. No unintended GMAC/MDIO/PHY activation or other DTB/Kconfig drift was found in these two frozen inputs.

This audit does not prove electrical rail state, selector transaction absence at runtime, or system-wide absence of PMUGRF access. The selector no-transaction statement remains a source-path expectation for the exact nine-supply-free DTB, not a runtime MMIO trace result.

## 5. Hardware boundary and next step

The G4-P0 runtime session already achieved boot, IO-domain platform-device creation and rockchip-iodomain driver binding. This audit adds confidence that the tested image was a tightly controlled G3-derived candidate.

G4-P full nine-supply mapping remains NO-GO. The SWITCH_REG1 readable-voltage issue and shared-rail/electrical uncertainty are unresolved. Do not rebuild or re-run G4-P0 merely to repeat this comparison. Next work should be a host-side evidence review of board rail topology and authoritative voltage/readability evidence for SWITCH_REG1, followed by a separately reviewed G4-P1 design proposal if safe. No hardware command or power transition is authorized by this report.
