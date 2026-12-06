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

The 3E_DATA filesystem remains read-only throughout automatic startup. The chroot binds /dev, /proc, /sys, /run and /tmp from RAM so interactive shell history and temporary files do not write to the TF filesystem.

## Automatic action prohibitions

- No `ip link set`; no interface administrative state changes.
- No IP address assignment, DHCP, ARP, ping, or test packet.
- No `ethtool --set-eee`; no EEE setting changes.
- No MDIO/PHY, GRF, CRU, PMIC, or arbitrary MMIO writes.
- No N8-7 probe registration or execution.
- No N85 sender invocation; no `N87M` frame.
- No persistent evidence files or filesystem writes.
- No eMMC mount or access.

Kernel-native device probing and ordinary driver initialization still occur as part of Linux boot; N87 userspace does not alter the network state. If eth0 remains DOWN and phydev sysfs is absent, this is reported as unavailable rather than treated as a failed boot.

## Evidence boundary retained

The existing TX evidence is not repeated. N7/P2/P3 evidence establishes the software path through descriptor writeback/reclaim; N8-5 additionally records MAC MMC aggregate TX accounting. These do not establish RGMII electrical output, PHY MDI transmission, or successful peer reception. N87 is only a safe waiting baseline and does not change those evidence classifications.

The N8-7 one-shot instrumentation remains a separate proposed action. It is not built or triggered by this package.

## CI and hardware status

- N87 package workflow: `47600943507` (run is in progress; N87 initramfs rebuild and sender self-test have passed, base payload validation is running).
- Physical TF write: not performed.
- Panther hardware boot: not performed.
- eMMC access: none.
- N8-7 one-shot probe: not built, not registered, not executed.
- TX test frame: none.

CI success, if obtained, validates package construction and static checks only. It is not hardware boot acceptance.
