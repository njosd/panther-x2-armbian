# G4-P1 VCCIO3 selector input — evidence provenance and conditional payload

Date: 2026-11-30

## Purpose

This addendum tightens the provenance of the VCCIO3 (IO-domain index 4) voltage input used in the G4-P1 14-write selector calculation. It is a host-side evidence reconciliation only. It does not repeat IO-domain testing or access Panther hardware.

## Existing evidence

1. G4-PR read-only runtime observation (2026-11-27), §3–4:
   - IO-domain index 4 / `vccio3` resolves to RK809 regulator class `regulator.14`, name `vccio_sd`.
   - At that G4-PR runtime observation, `state=enabled`, `num_users=1`, and `microvolts=3300000`.
   - The report explicitly limits `microvolts` to a regulator-framework/driver software-reported value, not a physical rail measurement.
2. G4-P1 runtime report (2026-11-29), §28:
   - The same `vccio_sd` provider identity is resolved and reports `state=enabled`.
   - That G4-P1 shell observation did not read `microvolts` for this provider.
3. G4-P1 source/selector audit, §10:
   - Uses the earlier G4-PR 3.3V provider observation as the VCCIO3 software-voltage input.
   - The DTS constraint permits 1.8–3.3V; the constraint range alone does not select the runtime voltage.

## Consequence for selector payloads

For RK3568 IO-domain index 4, the selector bit is `index - 1 = 3`:
- 3.3V input (the G4-PR observed software value): IO_VSEL0 bit 3 := 0, IO_VSEL1 bit 3 := 1.
  - IO_VSEL0 payload: `0x00080000`.
  - IO_VSEL1 payload: `0x00080008`.
- 1.8V input (alternative allowed by the DTS range): IO_VSEL0 bit 3 := 1, IO_VSEL1 bit 3 := 0.
  - IO_VSEL0 payload: `0x00080008`.
  - IO_VSEL1 payload: `0x00080000`.

All other selector writes in the current 14-write table are independent of this VCCIO3 conditional, assuming their previously audited provider inputs remain unchanged.

## Correct evidence wording

- **PASS-RUNTIME (G4-PR, 2026-11-27):** `vccio_sd` software-reported voltage was 3,300,000 µV in that observation.
- **PASS-RUNTIME (G4-P1, 2026-11-29):** the same provider was resolved and reported enabled.
- **NOT DIRECTLY OBSERVED IN G4-P1:** `vccio_sd` microvolts at the time of the G4-P1 probe.
- **SUPPORTED WORKING INPUT, NOT SAME-BOOT READBACK:** the 3.3V value used in the G4-P1 14-write reconstruction is supported by the prior G4-PR observation and unchanged provider/DTS identity, but it is not a direct G4-P1 voltage read.
- **NOT VERIFIED:** physical VCCIO3 rail voltage, actual VCCIO3 selector latch state, and individual transaction success.

The G4-P1 probe's successful binding proves that the software voltage-query path did not abort on this supply; it does not by itself distinguish 1.8V from 3.3V because both are within the accepted range and lead to different selector payloads.

## Status impact

This qualification does not change:
- G4-P1 first boot / RAM initramfs / IO-domain binding / nine-supply resolution / eMMC and TF enumeration: COMPLETE as previously recorded.
- The fact that the driver automatically executed the selector write callback during probe.
- The unresolved status of individual write success, selector readback, physical voltage, and board-level electrical state.
- The prohibition on repeating G4-P1 merely to reproduce existing evidence, direct register access, regulator control, GMAC/MDIO/PHY activation, or eMMC modification.

No new runtime test is proposed. If a later authorized observation is independently justified, it must be a distinct, narrowly scoped read-only objective—not a repeat of G4-P1.

## Sources

- `docs/reports/2026-11/PANTHER-X2-G4-PR-REGULATOR-READONLY-RUNTIME-OBSERVATION-20261127.md`, §§3–5.
- `docs/reports/2026-11/PANTHER-X2-G4-P1-ELECTRICAL-EVIDENCE-GATE-REVIEW-20261129.md`, §§10, 27–31.
- Fixed source `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`, `drivers/soc/rockchip/io-domain.c`.
