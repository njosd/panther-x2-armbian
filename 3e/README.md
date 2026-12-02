# Panther X2 Project A — 3E Test Package

This package is a PREPARE-ONLY, offline ARM64 diagnostics environment for the
Panther X2 and the 8 GB SU08G TF card.

## Frozen inputs

- Reuse the successful G6-A SU08G image from workflow run `46534055875`.
- Reuse only the G6-A RAM initramfs and JP-TvBox U-Boot proper from the frozen
  G6-A image. Do not reuse its old Linux Image or Panther DTB.
- Use the verified G5-A2 full-build Linux 6.18.63 Image and matching
  `kernel.config`, including the PHYCR2 diagnostic and generic PHY runtime-PM
  guard. These are checked against the G5-A2 build manifest, checksums and
  compiled-symbol/string evidence.
- Use the separately audited G5-A2 Panther X2 DTB, with the MDIO and PHY
  nodes enabled. Verify its exact SHA256 and source-manifest provenance.
- Do not import G6-B's ABCD sender or G6-B trace controller.
- Reuse the frozen JP-TvBox U-Boot proper. Regenerate only boot.cmd/boot.scr
  from the tracked 3E source to correct stale G4-P1/G6-A labels; the load
  addresses and boot order remain unchanged.
- No eMMC access, physical TF write or hardware boot is performed by packaging.

## TF layout

- `PANTHER_BOOT`: 512 MiB ext4, starts at LBA 32768. Contains only the frozen
  boot payload and a 3E scope notice.
- `3E_DATA`: remaining card space, ext4. Contains an ARM64 Debian tool
  environment, tool inventory, profiles, reference manifests, and the
  `evidence`, `archive` and `tmp` directories.

The 8 GB card is 7,948,206,080 bytes. Actual filesystem free space is recorded
in the build manifest; capacity is not inferred from the nominal card label.

## Runtime use

After separately authorized TF flashing and boot, the frozen G6-A initramfs
remains the initial RAM environment; the running Linux kernel and DTB are G5-A2. First verify the device mapping with `cat /proc/partitions`. On the Panther X2
board used for this project, `mmcblk0` is the eMMC and `mmcblk1` is the SU08G
TF card; therefore the 3E_DATA partition is `/dev/mmcblk1p2`. **Do not use
`/dev/mmcblk0p2`**, which points to the eMMC on this board.

Mount the second TF partition manually:

```sh
cat /proc/partitions
mkdir -p /mnt/3e
mount -t ext4 /dev/mmcblk1p2 /mnt/3e
/mnt/3e/3e/enter-3e.sh /mnt/3e
```

The offline tool environment includes USB, MMC, DRM/KMS and device-tree
inspection tools (including `lsusb`, `mmc`, `modetest`, `dtc` and `fdtget`).
A manually invoked, read-only snapshot is available at
`/3e/profiles/platform-readonly.sh`; it records boot warnings, live DTB,
DRM connector inventory, USB topology and platform sysfs state. It does not
open network interfaces, issue MMC commands, write registers or change display modes.

`mmc-utils` includes write-capable maintenance commands. In this stage, keep it
for inspection capability only; do not use commands that change boot partitions,
write-protection, partition layout, cache, sanitize state or other eMMC settings.
The included platform snapshot deliberately does not invoke `mmc`.
See [BOOT-WARNINGS.md](BOOT-WARNINGS.md) for the evidence-based classification
of boot warnings and the fixes/limitations. These tools do not run automatically.

The helper bind-mounts `/dev`, `/proc` and `/sys` inside the ARM64 tool
environment and enters it. It does not start any diagnostic profile or change
network settings. Exit the shell to return to the RAM initramfs.

## Data policy

- All profiles are read-only by default.
- Evidence is stored under `/evidence/<task>/<run-id>/`.
- Archives are stored under `/archive/`; temporary files under `/tmp/3e/`.
- No automatic deletion or overwrite of prior evidence.
- Before large trace or packet captures, check free space with `df -h`.
- Runtime tools are present offline; no package installation or network
  download is required on Panther.

## Scope

The boot payload is G5-A2 patched Linux plus the independently audited G5-A2 DTB,
with only the frozen G6-A initramfs and U-Boot reused. This is a tool and
evidence environment, not a new TX test suite. It does not
repeat completed green tests and does not automatically transmit packets,
run iperf, register probes, change EEE, write PHY registers, or access/write
arbitrary MMIO.
