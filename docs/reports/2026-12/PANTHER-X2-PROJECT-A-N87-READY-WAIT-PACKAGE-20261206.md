# Panther X2 Project A — N87 READY/WAIT baseline package

- Date: 2026-12-06
- Branch: `project-a-n87-ready-baseline`
- Base branch: `project-a-3e-bl-2-n8-5-2`
- Base commit: `22125a9cfd78d375b47b0c90762ed9c8fa4a86fd`
- Scope: PREPARE-ONLY package; no Panther hardware access

## Decision

The N87 baseline uses option 1: power-on automatically reaches an N8-7 diagnostic READY/WAIT environment, performs read-only checks, and waits for an explicit operator command. It does not execute the N8-7 one-shot probe and does not send a test frame automatically.

## Reused inputs

- Frozen G6-A SU08G base image and JP-TvBox U-Boot proper.
- G5-A2 full-build Linux 6.18.63 kernel and kernel configuration.
- Independently audited G5-A2 Panther X2 DTB.
- Existing G6-A static BusyBox 1.37.0 as the RAM initramfs base.
- Existing offline ARM64 Debian tools and UART helper set.
- Existing N8-5 passive-observation kernel artifact as the current kernel overlay; no new kernel compilation is requested for this READY/WAIT baseline.

Artifact source run IDs are pinned in `.github/workflows/build-panther-x2-3e-package.yml`. The build must re-verify artifact digests and all kernel/DTB manifests before packaging.

## N87 startup chain

1. U-Boot loads Image, uInitrd and the Panther DTB from the SU08G TF boot partition.
2. N87 RAM `/init` mounts procfs, sysfs and devtmpfs in RAM.
3. It identifies the TF card by MMC product name `SU08G`; it does not assume a device number.
4. It mounts the second partition using ext4 `ro,noload`.
5. It enters the ARM64 3E tools environment through `3e/enter-n87.sh`.
6. `3e/boot-n87-ready.sh` prints a console-only snapshot and the terminal marker `N87_STATE=READY_WAIT`.
7. An interactive shell remains available for explicit operator commands.

The 3E_DATA filesystem remains read-only throughout automatic startup. The chroot mounts devtmpfs, procfs and sysfs directly at its mount points, plus RAM-backed tmpfs for /run and /tmp; it does not use BusyBox mount --bind. Interactive shell history and temporary files remain in RAM.

## Automatic action prohibitions

- `ip link set dev eth0 up` is requested only after `eth0` is confirmed registered, for administrative-UP/link observation.
- No IP address assignment, DHCP, ARP, ping, or test packet.
- No `ethtool --set-eee`; no EEE setting changes.
- No MDIO/PHY, GRF, CRU, PMIC, or arbitrary MMIO writes.
- No N8-7 probe registration or execution.
- No N85 sender invocation; no `N87M` frame.
- No persistent evidence files or filesystem writes.
- No eMMC mount or access.

Kernel-native device probing and ordinary driver initialization still occur as part of Linux boot. N87 userspace then requests administrative UP for `eth0` only. It reports the command result, `ip -details link`, sysfs `operstate`/`carrier`/MAC address, PHY association (when exposed), and read-only `ethtool`/EEE queries. A successful administrative-UP request does not prove physical carrier: `LOWER_UP` or `carrier=1` is required. If `eth0` is not registered, or UP fails, that condition is printed; the script still reaches its READY/WAIT marker if the diagnostic script itself continues. Therefore `N87_STATE=READY_WAIT` means the interactive diagnostic environment is available, not that Ethernet link is PASS.

## Evidence boundary retained

The existing TX evidence is not repeated. N7/P2/P3 evidence establishes the software path through descriptor writeback/reclaim; N8-5 additionally records MAC MMC aggregate TX accounting. These do not establish RGMII electrical output, PHY MDI transmission, or successful peer reception. N87 is only a safe waiting baseline with an administrative-UP request for link observation; it does not change those evidence classifications.

The N8-7 one-shot instrumentation remains a separate proposed action. It is not built or triggered by this package.

## CI and hardware status

- Initial N87 package workflow: `47600943507` (superseded; not the accepted package build).
- Physical TF write: not performed.
- Panther hardware boot: not performed.
- eMMC access: none.
- N8-7 one-shot probe: not built, not registered, not executed.
- TX test frame: none.

CI success validates package construction and static checks only. It is not hardware boot acceptance.


## Final CI artifact verification (2026-12-06)

- Successful package run: [47601688653](https://github.com/njosd/panther-x2-armbian/actions/runs/47601688653), commit `d9d7c3cc7fc22d76748d508d2188ef29ea6c05f6`.
- Artifact: `panther-x2-project-a-n87-SU08G-PREPARE-ONLY`, artifact ID `15967885180`, ZIP size 93,043,977 bytes.
- GitHub artifact ZIP SHA256: `8112680f5cb099faaa8ff795d36ac837c7e715416202cc97eb9dee42eac3bc34`.
- Compressed raw image: `panther-x2-project-a-n87-SU08G-PREPARE-ONLY.img.gz`.
- Compressed image SHA256: `f3e5953ee02b4ae145d3324a65a50dba38c1d167338edc9d12503d00ce3097e1`.
- Raw image SHA256 (recorded by CI after full decompression comparison): `04927d880ebfa98bd0505c422b4039862085da8981a8c883fb737519c6f0f75e`.
- 3E_DATA free capacity: `6518611968` bytes (about 6.07 GiB), exceeding the 4 GiB minimum.
- Both ext4 filesystems passed `e2fsck -fn`; package internal `SHA256SUMS` passed; gzip integrity passed on the downloaded artifact.
- Artifact archive was downloaded and independently checked in the ChatGPT runtime; ZIP digest matches GitHub's artifact digest.
- This validates package construction only. No physical TF write, Panther boot, eMMC access, network frame, or N8-7 one-shot execution occurred.


## N87 follow-up correction and accepted CI package (2026-12-06)

The 2026-12-06 startup log showed the original 3E entry failing on BusyBox bind-mount parsing (Unknown parameter 'bind'), followed by failure to mount /tmp and return from the 3E environment. The first READY/WAIT package therefore was not an accepted runtime baseline.

The corrected package definition:
- Replaces mount --bind with direct devtmpfs/procfs/sysfs mounts and RAM tmpfs mounts for /run and /tmp inside the chroot.
- Requests ip link set dev eth0 up only if eth0 is registered.
- Prints eth0_admin_up, detailed link state, sysfs operstate, carrier, MAC address, PHY association if available, and read-only ethtool/EEE status.
- Does not configure IP, start DHCP, use ARP/ping, send test frames, write EEE/PHY/MDIO/GRF/CRU/PMIC/MMIO settings, or register/execute the N8-7 one-shot probe.

Accepted corrected CI run: https://github.com/njosd/panther-x2-armbian/actions/runs/47604530720, commit 31bfab002bafe8b656c4a99dbaa52e3597ad3d3c, conclusion success. Artifact: panther-x2-project-a-n87-SU08G-PREPARE-ONLY, ID 15969120913, ZIP size 88.7 MiB, GitHub artifact ZIP SHA256 4f98a8a5a26073a88f9f7f7f59d4bcb41fd2756bc6d84f57499fe6e36e78382e, expiry 2027-01-05.

**Evidence status:** cloud build and its static/package checks passed. The corrected image has not yet been written to SU08G or booted on Panther X2. The 3E mount correction, actual interactive shell entry, eth0 administrative-UP result, carrier, PHY attachment, link speed/duplex and EEE status therefore remain unverified on hardware. Do not treat the CI result or the READY/WAIT marker as proof of Ethernet link.


## Debian diagnostic userspace transition (2026-12-06)

The latest Panther boot log provides these positive platform observations: Linux 6.18.63 reached the Panther X2 model, four CPUs came online, the SU08G TF was identified, the G5-A2 GMAC driver probed, and the RTL8211F PHY was identified. The 3E_DATA ext4 partition mounted read-only with `ro,noload`. The N87 tools entry then stopped because the BusyBox tmpfs mount rejected the `nosuid` option (`tmpfs: Unknown parameter 'nosuid'`). Consequently, the Debian diagnostic script did not run and `ip link set dev eth0 up` was not executed; no eth0 admin-UP, carrier, PHY link-state or EEE runtime result was obtained in this boot.

The repository already builds a Debian Bookworm ARM64 offline rootfs (including bash, util-linux, iproute2, ethtool and other diagnostic tools). Therefore this revision does not introduce a second rootfs or enlarge the package with another distribution. It makes the environment boundary explicit:

- BusyBox remains in the static RAM initramfs for early boot, basic mounts and rescue shell only.
- BusyBox performs only the simple devtmpfs, procfs and sysfs mounts into the Debian rootfs; no bind mounts are used.
- After chroot, Debian's `/usr/bin/mount` (util-linux) creates fresh tmpfs mounts for `/run` and `/tmp`, with explicit mode options and no `nosuid,nodev` compatibility dependency.
- The Debian rootfs is checked in CI for the util-linux mount binary and both mountpoint directories.
- The U-Boot startup banner now accurately states that eth0 administrative UP is requested only inside the Debian N87 checks. The Linux initramfs banner and N87 README retain the same policy.
- 3E_DATA remains mounted `ro,noload`; HOME and shell history remain in RAM. No IP, DHCP, ARP, ping, test frame, EEE/PHY/MDIO/GRF/CRU/PMIC/MMIO write, N8-7 probe or eMMC access is introduced.

This is a userspace transition, not a change to the kernel, DTB, N8-5 overlay or network test scope. The next CI build must prove the Debian mount executable and script policy are packaged correctly. CI cannot prove actual Panther chroot/mount operation; that remains pending a separately authorized SU08G write and hardware boot. No physical media was written for this revision.


### Debian userspace transition — CI acceptance

The updated package build completed successfully:

- GitHub Actions run: [47606277384](https://github.com/njosd/panther-x2-armbian/actions/runs/47606277384)
- Run number: 74; conclusion: `success`
- Build commit: `ec137cbeaf9e7e5efcaaf295f587d2c0e33e9929`
- Artifact: `panther-x2-project-a-n87-SU08G-PREPARE-ONLY`
- Artifact ID: `15968878621`
- ZIP size: 93,064,315 bytes
- GitHub artifact SHA-256 digest: `3964876b5d6bb2b01098ca28060bdf70db498d3c7c2ce369c6af9e1afe08201c`
- Artifact expiry: 2027-01-05 04:12:26 UTC

All 18 substantive workflow steps completed successfully, including the Debian ARM64 offline rootfs build, package assembly, filesystem/payload verification, manifest/checksum generation and artifact upload. The CI checks establish that the Debian util-linux mount executable and /run and /tmp mountpoints are present, and that the N87 entry script uses Debian util-linux for those tmpfs mounts without BusyBox bind-mount or nosuid/nodev dependence.

Acceptance boundary: this is a successful cloud build and static/package verification only. It does not establish that the Debian chroot and runtime mounts work on Panther X2 hardware, nor that eth0 admin-UP/carrier/PHY/EEE observations succeed. No TF/eMMC media was written by this work. The artifact is PREPARE-ONLY and must be explicitly authorized before any physical media write.
