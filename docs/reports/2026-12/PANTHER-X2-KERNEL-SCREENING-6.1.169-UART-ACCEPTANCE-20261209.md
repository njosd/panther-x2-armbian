# Panther X2 kernel screening — Linux 6.1.169 hardware acceptance

Date: 2026-12-09  
Scope: archive the user-provided SU08G UART boot session and record the next version candidate. No additional device operation was performed during this documentation step.

## Build identity

| Item | Verified value |
|---|---|
| Board | Panther X2 / RK3566 |
| Kernel | Linux 6.1.169+ |
| Source repository | `unifreq/linux-6.1.y` |
| Exact source commit | `6bfd4a956d896a21b0228d089a21e11b39df0d17` |
| Fixed config repository | `ophub/kernel` |
| Fixed config commit | `bb8963e789d1be07ac41ed25a8f04de96768dc18` |
| Fixed config path | `kernel-config/release/general/config-6.1` |
| Config template SHA-256 | `159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27` |
| Final .config SHA-256 | `a34ecaa44246acd387d53c918953ea717fddd58b99c56a1bd9d7fab7943a0016` |
| DTS selection | Target-version default; identical to A-version DTS |
| DTS Git blob | `5d0ce802558c20ee5d142197a4cb24313bd8277d` |
| Compiled DTB SHA-256 | `4c6710dab8f3b5c4e1e20689993bc41e9eb074289ecbdc3b3aa9c4ca73d75240` |
| Runtime FDT SHA-256 | `948bb47c7f00bdef6dad46c01bcd6346a518ac5372bb48c66ab5e90479a1d0b8` |
| Compiler | aarch64-linux-gnu-gcc 13.3.0 |
| Build timestamp | 2026-12-09T06:45:18Z |

The runtime startup summary reported the same kernel source commit, fixed configuration identity, DTS source blob, and DTB build hash as the build provenance.

## Hardware acceptance

| Test | UART evidence | Result |
|---|---|---|
| DDR | LPDDR4, 4 GiB; final DDR frequency 1560 MHz | PASS for initialization/recognition |
| CPU | Four Cortex-A55 CPUs brought online | PASS |
| U-Boot image loading | Kernel Image, initramfs and Panther X2 DTB loaded; checksum verified | PASS |
| Kernel | Linux 6.1.169+; machine model Panther X2 | PASS |
| TF | SU08G detected as mmcblk1; p2 mounted as ext4 root | PASS |
| eMMC | DF4032 detected as mmcblk0; not mounted by initramfs | PASS |
| Userspace | Debian GNU/Linux 12; systemd reached multi-user.target | PASS |
| Ethernet MAC | rk_gmac-dwmac at fe010000; RTL8211F Gigabit Ethernet PHY | PASS |
| Link | 1Gbps / Full Duplex; carrier=1 | PASS |
| DHCPv4 | DHCPDISCOVER → DHCPOFFER → DHCPREQUEST → DHCPACK; lease obtained | PASS |
| Runtime provenance | Version, source/config identity, DTS/DTB hashes and network state printed | PASS |
| Serial login | ttyS2 root automatic login reached shell prompt | PASS |

The network test completed on interface `end0`. The DHCP service reported `dhcp_result=SUCCESS`, `interface_link_status=up`, `speed_mbps=1000`, and `duplex=full`.

## Driver/module coverage

The build profile was `ethernet-screening-no-modules`. The runtime manifest reported modules enabled in configuration resolution, but modules were not built, installed, or packaged. This result therefore validates the built-in Ethernet driver path only; it does not validate external module loading or packaging.

## Boot messages that are not screening failures

- SPL printed an unknown raw ID / unrecognized JEDEC ID message, but continued through verified boot stages and successfully entered U-Boot.
- BL31 reported no OP-TEE payload; Linux nevertheless booted and reached userspace.
- U-Boot's initial automatic DTB scan reported no DTB, after which the explicit boot script loaded the intended Panther X2 DTB and Linux identified the correct board.
- The display-subsystem VOP probe error is outside this headless Ethernet screening scope.

These messages are retained as observations; this report does not assert they are harmless for every other workload.

## Conclusion and limits

**Verified PASS:** Linux 6.1.169 boots on Panther X2 from SU08G TF, starts Debian 12, detects the onboard RTL8211F Ethernet path, establishes a 1Gbps/Full link, and completes DHCPv4 successfully.

**Not tested:** long-duration stability, memory stress, sustained throughput, ping, broad TCP/UDP qualification, module loading, suspend/resume, NPU/RKNN, or production suitability. DDR training output confirms successful initialization in this boot, not long-term memory stability.

The complete UART transcript was supplied in the conversation. This report records its relevant evidence; a separate raw/redacted transcript file and transcript hash were not created in this documentation update.

## Next sample recommendation

Recommended next candidate: **Linux 6.1.170**.

- Exact source commit: `6232b044c620fa86c9ced5c6634401f64f1b635a`
- Commit subject: `up to 6.1.170`
- Panther X2 DTS Git blob at that commit: `5d0ce802558c20ee5d142197a4cb24313bd8277d`
- The target-version DTS blob matches the A-version reference, so the workflow should select `current_default` automatically.

Reason: 6.1.170 is the immediate next tagged version after the newly validated 6.1.169. Testing it preserves a one-version-at-a-time progression and avoids jumping over untested versions. This recommendation is based on sequential screening, not on treating 6.1.174 as a failure boundary. No 6.1.174-derived regression window is used.

Use the existing single N10-derived workflow; do not create another workflow or run parallel builds. Keep the existing fixed configuration and all shared packaging inputs unchanged. The user manually starts the workflow.

## Safety

This archive step did not contact the device, write any storage, modify device configuration, or trigger GitHub Actions.
