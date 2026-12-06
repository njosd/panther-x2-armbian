# Panther X2 Project A — N87 READY/WAIT baseline

## Purpose

N87 is the next PREPARE-ONLY startup baseline after BL-2. It boots automatically into a read-only diagnostic environment and waits for an explicit operator command. It does not automatically execute the N8-7 one-shot probe or send a frame.

## Startup behavior

1. U-Boot loads the frozen Linux 6.18.63 Image, audited G5-A2 Panther X2 DTB and N87 RAM initramfs from the SU08G TF card.
2. The RAM initramfs mounts procfs, sysfs and devtmpfs in RAM.
3. It identifies the TF by MMC product name SU08G, not by a guessed mmcblk index.
4. It mounts the SU08G 3E_DATA partition with ext4 options `ro,noload`.
5. It enters the offline ARM64 3E environment through a read-only chroot and runs `/3e/boot-n87-ready.sh`.
6. It prints `N87_STATE=READY_WAIT` and opens an interactive shell for explicit operator instructions.

## Automatic startup is strictly read-only

- `eth0` is administratively brought UP for link-state observation only. No IP address, DHCP, ARP, ping, or test packet is configured or sent.
- No IP address configuration, DHCP, ARP, ping, or test packet.
- No `ethtool --set-eee` or other EEE change.
- No MDIO/PHY, GRF, CRU, PMIC, or arbitrary MMIO write.
- No N8-7 probe registration/trigger and no one-shot sampling.
- No N85 sender invocation and no `N87M` frame.
- No evidence files are created on 3E_DATA; automatic report is console-only.
- eMMC is never mounted or accessed by the N87 startup script.

Bringing `eth0` administratively UP may initiate normal PHY auto-negotiation and link pulses. This is intentional for link observation; it does not configure an IP address or send an Ethernet test frame. `LOWER_UP`/`carrier=1` is still required to confirm carrier.

## What READY means

READY means the kernel, DTB, RAM initramfs and offline tools have reached the diagnostic shell and the read-only status snapshot has completed. It does **not** mean physical TX, RGMII, PHY MDI, or end-to-end delivery has passed.

The already verified TX software evidence remains bounded at descriptor writeback/reclaim plus MAC MMC aggregate accounting. N87 does not repeat those tests. The next N8-7 one-shot action remains a separate proposal requiring explicit authorization.

## Runtime write policy

The BusyBox initramfs is retained only as the minimal RAM bootstrap and rescue shell. It mounts `/dev`, `/proc`, and `/sys` directly into the Debian rootfs without bind mounts. After entering the ARM64 Debian Bookworm chroot, Debian's full util-linux `/usr/bin/mount` creates fresh RAM-backed tmpfs mounts for `/run` and `/tmp`. The chroot sets `HOME=/tmp` and disables persistent shell history (`HISTFILE=/dev/null`). The 3E_DATA backing filesystem remains read-only; runtime filesystems are RAM-backed. This deliberately keeps BusyBox out of the normal diagnostic userspace path.

## Validation status

- Package build: pending CI.
- Static initramfs script checks: required in CI.
- Read-only image filesystem verification: required in CI.
- Panther hardware boot: not performed.
- SU08G physical write: not performed.
- eMMC access: none.
- Automatic TX/probe: prohibited.

## Manual operation

At the N87 shell, do not launch a TX sender or any probe unless a later, explicit test instruction authorizes that action. The READY shell is a waiting point, not an automatic test runner.
