# G5-A1 safety patch series — implementation status (2026-11-30)

## Branch

`project-a-g5-a1-safety`, based on main commit `ea977c2027e31746b8016ee369a48da80637c8d5`.

## Patch 1/4 — A1 NULL-safe Rockchip exit

File: `patches/6.18.63/0001-net-stmmac-rockchip-safe-gmac-exit.patch`

Drafted against the fixed target `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.

Changes:
- remove `dev_get_drvdata()` / `netdev_priv()` dependency from `rk_gmac_exit()`;
- use only the passed Rockchip `bsp_priv`;
- guard NULL private state;
- guard and clear non-devm integrated-PHY clock/reset handles after put;
- make final exit callback idempotent with an exit state bit.

Scope: fixes the early STMMAC core-probe failure window where the wrapper calls glue exit before netdev drvdata has been installed. No successful powerup order is changed.

## Not yet validated

- Patch has not been applied to a kernel worktree.
- No `git apply --check`, compiler, sparse, or kernel build has run.
- It is an intermediate series patch, not a standalone candidate for TF.
- A2/B/A3 are not yet implemented.
- No DTB has been changed or built.
- No artifact has been written to SU08G.
- No hardware probe or GMAC activation has occurred.

## Remaining series order

1. A1: NULL-safe exit callback (draft exists).
2. B: checked RK3568 GRF configuration transaction (interface selector + CON0 + CON1; snapshot, write, readback, rollback).
3. A2: explicit Rockchip clocks / PHY supply / glue runtime-PM ownership and reverse-order unwind, integrated with B transaction prepare/commit/rollback.
4. A3: STMMAC core PM probe-reference and enable-state accounting.

The implementation must preserve the Panther golden successful configuration and order: interface selector, CON0, CON1; CON0 precedes CON1. No blanket changes to other Rockchip SoCs.

## Gate

G5-A1 remains HOLD until all four patches are complete, mechanically applicable to the fixed source, build-checked, and the exact DTB/Image/initramfs artifacts are hashed and reviewed. Once those prerequisites pass, proceed directly to the already-authorized G5-A1 probe-only session. Do not add more broad source audits.
