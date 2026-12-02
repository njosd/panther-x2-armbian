# Panther X2 Project A — 3E Test Package

This package is a PREPARE-ONLY, offline ARM64 diagnostics environment for the
Panther X2 and the 8 GB SU08G TF card. Its startup path automatically reaches
the verified 3E-BL-01 baseline when the SU08G card and a live Ethernet link
partner are present.

## Frozen inputs

- Reuse the successful G6-A SU08G image from workflow run 46534055875 for
  the frozen U-Boot proper and base boot layout.
- The packaged uInitrd is replaced with the separately rebuilt automatic-
  startup G6-A initramfs artifact.
- Use the verified G5-A2 full-build Linux 6.18.63 Image and matching
  kernel.config, including the PHYCR2 diagnostic and generic PHY runtime-PM
  guard.
- Use the separately audited G5-A2 Panther X2 DTB, with the MDIO and PHY
  nodes enabled.
- Do not import G6-B's ABCD sender or G6-B trace controller.
- No eMMC access or physical TF write is performed by packaging.

## TF layout

- PANTHER_BOOT: 512 MiB ext4, starts at LBA 32768. Contains the boot payload
  and a scope notice.
- 3E_DATA: remaining card space, ext4. Contains the ARM64 Debian tool
  environment, startup scripts, profiles, reference manifests, and the
  evidence, archive and tmp directories.

The 8 GB card is 7,948,206,080 bytes. Actual filesystem free space is recorded
in the build manifest.

## Automatic startup

The G6-A RAM initramfs now performs the following sequence automatically:

1. Mount procfs, sysfs and devtmpfs in RAM.
2. Identify the TF card by its MMC product name SU08G, rather than blindly
   assuming that an arbitrary mmcblk device is the target.
3. Mount that card's second partition (3E_DATA) read-write so baseline
   evidence can be appended. The eMMC is never mounted.
4. Enter the offline ARM64 3E environment and run /3e/boot-baseline.sh.
5. Open eth0, wait up to 45 seconds for carrier, verify PHY association,
   1000Mbps/Full negotiation and EEE enabled/active, then enter the interactive
   3E shell.

If the SU08G card, partition, 3E files or link partner is unavailable, startup
reports the reason and falls back to the RAM initramfs shell. It does not claim
a successful baseline when checks fail.

The baseline may set eth0 administratively UP and, only if EEE is reported
disabled, request EEE enabled. It does not assign an IP address, run DHCP,
send ARP, generate test frames, run iperf, register probes, write PHY
registers, or access arbitrary MMIO. Ethernet auto-negotiation is required to
establish the link.

## Evidence and data policy

- Each boot creates a new timestamped report under
  /evidence/baseline/3E-BL-01-*.txt.
- Existing evidence is not deleted or overwritten.
- archive is reserved for reviewed snapshots; tmp/3e is temporary space.
- Check free space before large trace or packet captures.
- The data partition is mounted read-write for append-only evidence output.
- No package installation or network download is required on Panther.

The only implemented manual profile is
/3e/profiles/platform-readonly.sh. Other orange profile names are not
advertised until their executable scripts are actually included.

## Scope

This is a startup baseline and evidence environment, not an automatic TX test
suite. EEE/TX comparisons, packet transmission and bounded tracing remain
separate manually authorized orange-region experiments.
