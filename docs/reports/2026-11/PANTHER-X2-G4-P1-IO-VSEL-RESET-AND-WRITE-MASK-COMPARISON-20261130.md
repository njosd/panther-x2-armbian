# G4-P1 — IO_VSEL reset baseline versus Linux write-mask transactions

Date: 2026-11-30

## Scope

Host-side read-only comparison for fixed Linux 6.18.63 commit `aee4e352a15d636cbc484f56819c6e59474dfd9`, the already-audited Panther X2 G4-P1 supply map, and Rockchip RK3568 TRM Part 1 Rev. 1.1. No board access, build, boot, register access, regulator operation, or storage write occurred.

## TRM reset values

| Register | Offset | TRM reset value |
|---|---:|---:|
| PMU_GRF_IO_VSEL0 | 0x0140 | 0x00000000 |
| PMU_GRF_IO_VSEL1 | 0x0144 | 0x000000FF |
| PMU_GRF_IO_VSEL2 | 0x0148 | 0x00000030 |

The high half [31:16] is a per-bit write-enable mask for the corresponding low-half bit. A mask bit of 1 enables that low bit for this write; a mask bit of 0 leaves it unchanged. Therefore these Linux payloads are masked updates, not whole-register replacement values.

## Fixed-kernel target mapping

The fixed 6.18.63 RK3568 handler maps PMUIO2 (index 1) to IO_VSEL2 bits 1 and 5; VCCIO1/3/4/5/6/7 (indices 2/4/5/6/7/8) to matching bit positions 1/3/4/5/6/7 in IO_VSEL0 and IO_VSEL1. PMUIO1 (index 0) and VCCIO2 (index 3) do not write selectors.

Audited targets: PMUIO2=3.3V; VCCIO1=3.3V; VCCIO3=3.3V (provider runtime observation in G3); VCCIO4=1.8V; VCCIO5/6/7=3.3V.

## Exact ordered writes

| # | Register | Payload | Low-bit effect |
|---:|---|---:|---|
| 1 | IO_VSEL2 (0x0148) | 0x00020000 | bit 1 := 0 |
| 2 | IO_VSEL2 (0x0148) | 0x00200020 | bit 5 := 1 |
| 3 | IO_VSEL0 (0x0140) | 0x00020000 | bit 1 := 0 |
| 4 | IO_VSEL1 (0x0144) | 0x00020002 | bit 1 := 1 |
| 5 | IO_VSEL0 (0x0140) | 0x00080000 | bit 3 := 0 |
| 6 | IO_VSEL1 (0x0144) | 0x00080008 | bit 3 := 1 |
| 7 | IO_VSEL0 (0x0140) | 0x00100010 | bit 4 := 1 |
| 8 | IO_VSEL1 (0x0144) | 0x00100000 | bit 4 := 0 |
| 9 | IO_VSEL0 (0x0140) | 0x00200000 | bit 5 := 0 |
| 10 | IO_VSEL1 (0x0144) | 0x00200020 | bit 5 := 1 |
| 11 | IO_VSEL0 (0x0140) | 0x00400000 | bit 6 := 0 |
| 12 | IO_VSEL1 (0x0144) | 0x00400040 | bit 6 := 1 |
| 13 | IO_VSEL0 (0x0140) | 0x00800000 | bit 7 := 0 |
| 14 | IO_VSEL1 (0x0144) | 0x00800080 | bit 7 := 1 |

Combined write-enable masks: IO_VSEL0 = IO_VSEL1 = 0x00FA0000 (bits 1,3,4,5,6,7); IO_VSEL2 = 0x00220000 (bits 1,5).

## Reset-baseline comparison

If the registers started at the TRM reset values, only two targeted selector data bits differ from reset:
- IO_VSEL0[4]: 0 -> 1 (VCCIO4 1.8V selector).
- IO_VSEL1[4]: 1 -> 0 (VCCIO4 3.3V selector).

All other targeted selector bits have target values equal to their documented reset values. Under the additional hypothetical assumption that every unmasked low bit also retains reset state, the calculated post-write values would be IO_VSEL0=0x00000010, IO_VSEL1=0x000000EF, IO_VSEL2=0x00000030. These are mathematical reset-baseline outcomes, not Panther runtime measurements.

## Critical qualification

TRM reset values are not the Panther register snapshot at Linux entry. BootROM, U-Boot, or other preceding firmware may have modified the selectors. Thus a Linux write targeting a reset-matching value may still change the actual board state; conversely, VCCIO4 may already be configured to its target. Actual runtime changes cannot be calculated without a trustworthy pre-write snapshot.

Record three separate concepts:
- WRITE_REQUESTED: Linux issued a masked write.
- TARGET_DIFFERS_FROM_RESET: target data bit differs from TRM reset value.
- ACTUAL_RUNTIME_CHANGE: target differs from the actual value at Linux entry (currently unknown).

The fixed RK3568 handler ignores the return values of its regmap_write() calls and returns 0, so successful probe is not proof that all 14 writes succeeded. No readback or successful transaction evidence exists in this static audit.

## Status and next bounded investigation

- TRM reset values: PASS-STATIC.
- Fixed-kernel mapping and ordered payloads: PASS-STATIC.
- Reset-baseline delta: two selector data bits, both VCCIO4.
- Panther Linux-entry values: UNKNOWN / NOT VERIFIED.
- Runtime write success/readback: NOT VERIFIED.
- Runtime remains HOLD; no PMUGRF access, candidate boot, regulator forcing, GMAC/PHY activation, or TX test is authorized.

Next useful host-side-only investigation: inspect the exact U-Boot source/configuration used by the Panther boot path for RK3568 IO-domain handling and any writes to PMU_GRF_IO_VSEL0/1/2. This may establish whether that U-Boot build is capable of pre-programming these selectors, but absence of a code path will not prove that BootROM or other firmware left reset values unchanged.

## Sources

- Rockchip RK3568 TRM Part 1 Rev. 1.1, §3.3.1/§3.3.2, PMU_GRF register summary and bit definitions: https://rockchip.fr/Rockchip%20RK3568%20TRM%20V1.1%20Part1.pdf
- Fixed kernel source, `drivers/soc/rockchip/io-domain.c`: https://github.com/ophub/linux-6.18.y/blob/aee4e352a15d636cbc484f56819c6e59474dfd9/drivers/soc/rockchip/io-domain.c
- G4-P1 electrical evidence gate review, §§10–12: `docs/reports/2026-11/PANTHER-X2-G4-P1-ELECTRICAL-EVIDENCE-GATE-REVIEW-20261129.md`
