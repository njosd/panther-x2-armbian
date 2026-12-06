# Panther X2 Project A — N87 diagnostic package

This is a PREPARE-ONLY offline ARM64 diagnostic environment for the Panther X2 and SU08G TF card. Its automatic startup target is N87 READY/WAIT, not the previous BL-2 active baseline.

Read [N87-README.md](N87-README.md) for the authoritative startup and safety policy.

## Frozen inputs

- Reuse the successful G6-A SU08G base image and frozen U-Boot proper.
- Reuse the verified G5-A2 Linux 6.18.63 kernel/configuration and independently audited G5-A2 Panther X2 DTB.
- Reuse the existing offline ARM64 Debian tools and UART helpers.
- Keep N8-5 sender utilities available only for a separately authorized manual action; nothing invokes them automatically.
- Do not include or execute an N8-7 one-shot probe in this baseline package.

## Automatic startup

The N87 RAM initramfs identifies SU08G by MMC product name, mounts its 3E_DATA partition with ext4 `ro,noload`, runs console-only read-only checks, and enters an interactive diagnostic shell. It does not mount eMMC.

No interface state changes, IP configuration, DHCP, ARP, EEE changes, PHY/MDIO/MMIO writes, probe execution, or test-frame transmission are performed by automatic startup.

## Validation boundary

PREPARE-ONLY CI success proves package assembly and static checks only. It is not Panther hardware boot acceptance. No physical TF write or hardware boot is performed without separate authorization.
