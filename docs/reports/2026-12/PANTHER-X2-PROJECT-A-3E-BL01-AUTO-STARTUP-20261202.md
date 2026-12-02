# Panther X2 Project A — 3E-BL-01 automatic startup baseline

Date: 2026-12-02

## Status

**Hardware baseline: manually verified. Automatic startup packaging: PREPARE-ONLY build in progress. Automatic boot acceptance: NOT PERFORMED.**

This report distinguishes the successful interactive hardware observation from the new automatic-startup image, which has not yet been written to TF or booted.

## Manually verified hardware baseline

On Panther X2 with Linux 6.18.63+ and the G5-A2 DTB:

- MAC driver: st_gmac at fe010000.ethernet.
- MDIO device: stmmac-0:00, PHY address 0.
- PHY ID: 0x001cc916.
- PHY driver: RTL8211F Gigabit Ethernet.
- eth0 acquired its phydev sysfs link after being brought administratively UP.
- Kernel reported Link is Up - 1Gbps/Full.
- ethtool reported Speed 1000Mb/s, Duplex Full, Link detected yes.
- sysfs carrier was 1.
- EEE was supported and reported enabled - active; local and partner advertised 100baseT/Full and 1000baseT/Full.
- ethtool --phy-statistics returned no stats available; this does not invalidate the link baseline.

No IP address, DHCP, ARP or test-frame transmission was part of this baseline observation.

## Automatic startup design now packaged

The new G6-A RAM initramfs /init:

1. Mounts procfs, sysfs and devtmpfs in RAM.
2. Identifies the TF card by the MMC product name SU08G, rather than assuming an arbitrary mmcblk number.
3. Mounts the SU08G second partition (3E_DATA) read-write to append timestamped evidence. It does not mount eMMC.
4. Enters the offline ARM64 3E environment.
5. Runs 3e/boot-baseline.sh automatically.
6. Raises eth0, waits up to 45 seconds for carrier, verifies the RTL8211F PHY ID/driver, 1000Mbps/Full link and EEE enabled/active, then opens the interactive 3E shell.

If the card, data partition, tools or link partner is unavailable, the initramfs reports the failure and falls back to its RAM shell. A missing link is recorded as INCOMPLETE, not PASS.

The baseline script requests EEE enabled only if the reported state is disabled. It does not assign an IP address, run DHCP, send ARP, transmit test frames, run iperf, register probes, write PHY registers or access arbitrary MMIO.

Each startup report is written to /evidence/baseline/ using a timestamp plus process ID. Existing evidence is not overwritten.

## G6-A initramfs artifact provenance

- Source branch: project-a-g6-a-initramfs-ip-tool
- Source commit: 066996e91b0684ab8008eb8131a557a1601616a9
- Workflow run: 46808174535 (success)
- Artifact: panther-x2-g6-a-initramfs-ip-PREPARE-ONLY
- Artifact ID: 15570071510
- Artifact ZIP SHA-256: c606b2bd767ff191c5b85dbe4365089d83a8fb2cb2e95eba39bdb356a3504bfc
- uInitrd SHA-256: 1f76ec90802f2781e2d2f5bd2b592bc81c4149b3d1e1bf7a2731b617d27355d2

The 3E package workflow replaces the old base-image uInitrd with this automatic-startup initramfs while retaining the frozen G6-A U-Boot proper and the verified G5-A2 Linux Image/DTB inputs.

## Safety boundary

- PREPARE-ONLY only; no physical TF write.
- No Panther hardware boot using the new image yet.
- No eMMC mount or access.
- No IP configuration, DHCP, ARP or test-frame transmission during automatic startup.
- No orange-region EEE/TX comparison is run automatically.
- The automatic startup path remains unverified on hardware until the new package is separately flashed and booted with authorization.
