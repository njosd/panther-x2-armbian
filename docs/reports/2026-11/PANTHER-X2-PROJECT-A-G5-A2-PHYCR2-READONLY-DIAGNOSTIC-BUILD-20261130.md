# G5-A2 PHYCR2 read-only diagnostic patch and object-build gate (2026-11-30)

## Authorization and scope

The user explicitly authorized one narrowly scoped diagnostic change:

- Read the RTL8211F-CG PHYCR2 register after the existing successful PME-event clear in `rtl8211f_probe()`.
- Log the complete 16-bit value, or log a read error.
- Do not change PHY configuration, reset behavior, link state, probe success/failure behavior, MAC state, DMA, or packet path.

This work is isolated on branch `project-a-g5-a2-phycr2-readonly`. It is deliberately outside `patches/6.18.63/` so the existing G5-A1 ordered patch-series workflows cannot accidentally pick it up.

## Fixed source and patch

- Repository: `ophub/linux-6.18.y`
- Fixed source commit: `aee4e352a15d636cbc484f56819c6e59474dfd9ff`
- File: `drivers/net/phy/realtek/realtek_main.c`
- Patch: `patches/6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch`

The change is restricted to the `rtl8211f_probe()` function:
1. Add a separate local `int phycr2`.
2. After the existing PME-event clear succeeds, call `phy_read_paged(phydev, RTL8211F_PHYCR_PAGE, RTL8211F_PHYCR2)`.
3. On a negative result, emit `dev_warn()`; otherwise emit `dev_info()` with the full 16-bit value.
4. Preserve the existing `ret` variable and final return path unchanged.

The PHYCR2 data register is not written. The page helper may perform page-selector management writes while it holds the MDIO bus lock and restores the prior page. The observation is post-reset / pre-`config_init()`, because the G5-A2 reset is executed during MDIO bus registration before the PHY driver's probe.

The target PHY match is the RTL8211F-CG ID `0x001cc916`; the RTL8211F-VD match uses a separate probe path and is not modified.

## Build-only verification design

Workflow: `.github/workflows/g5-a2-phycr2-object-build.yml`

The workflow:
- checks out the exact fixed kernel source commit;
- configures ARM64 with PHYLIB and REALTEK_PHY enabled;
- compiles the unmodified `realtek_main.o` as a baseline;
- checks and applies only the isolated diagnostic patch;
- asserts the source diff touches only `drivers/net/phy/realtek/realtek_main.c`, with 11 insertions and no deletions;
- asserts the diagnostic call does not overwrite the probe return code;
- compiles the patched `realtek_main.o`;
- compares baseline and patched object files and publishes both objects, hashes, source diff and verdict.

This is a single-translation-unit cross-build gate, not a full kernel build, not a DTB build, and not a runtime test. Earlier workflow attempts exposed and corrected CI harness issues (a shortened source SHA, patch hunk counts, and a shell assertion); the final run #9 completed all build and audit steps successfully. No compiler error remained.

## Current status

- Patch file committed to the isolated branch.
- Dedicated workflow committed to the isolated branch.
- Workflow run #9: **PASS** — run ID `46417215449`, job ID `141843456211`, commit `fe72c5517239adb6a3a3913f0451ef9a5eaee581`.
- GitHub artifact: `g5-a2-phycr2-readonly-object-build-evidence`, artifact ID `15376472936`, ZIP SHA-256 `367fb015257af8ef2ac779ae01703a11d8cbca114c4fb0f619ee712b0263f71b`.
- Baseline ARM64 `realtek_main.o` SHA-256: `e9965b7f8b4ae1a7afc2f5b52680468e46e401ddd75dd4b3feaa450d074023fa`.
- Patched ARM64 `realtek_main.o` SHA-256: `b1afd19b50aa854043e09e8683b49687c4cd7dce8b855b8dc3eca316d2045884`.
- Both objects are ELF64 AArch64 relocatable objects; the hashes differ.
- The downloaded artifact ZIP was independently re-hashed locally: size `164,437` bytes; SHA-256 `367fb015257af8ef2ac779ae01703a11d8cbca114c4fb0f619ee712b0263f71b`, matching GitHub artifact metadata.
- The ZIP contains 10 expected files. Independent extraction confirmed `BUILD-VERDICT.txt`, `source-diff-numstat.txt`, source diff, ARM64 object file types and both object SHA-256 values.
- The captured build config explicitly has `CONFIG_NET=y`, `CONFIG_NETDEVICES=y`, `CONFIG_MDIO_BUS=y`, `CONFIG_PHYLIB=y`, and `CONFIG_REALTEK_PHY=y`.
- Ordered patch applicability, `git diff --check`, exact single-file / 11-insertion / 0-deletion source-scope assertion, diagnostic log assertions, and baseline/patched object compilation all PASS.
- No source was applied to a Panther runtime image.
- No full kernel or DTB build has been claimed.
- No hardware was accessed.
- No TF/eMMC was written.
- No PHY register was read on the physical device.
- No interface open, DMA, TX/RX, DHCP or G6-A operation occurred.

## Acceptance criteria before considering a test image

1. Workflow must pass patch applicability and source-scope assertions.
2. Baseline and patched ARM64 object compilation must both pass.
3. The two object files must differ.
4. The generated source diff and object hashes must be reviewed.
5. A separate PREPARE-ONLY package and artifact audit must be completed before any request to flash SU08G.
6. Physical boot/run requires a separate explicit authorization. This authorization does not grant permission to flash or boot.

G6-A remains HOLD / NOT AUTHORIZED.
