# Panther X2 Linux 6.1.160 UART evidence manifest

- Evidence file: [2026-12-09-panther-x2-6.1.160-uart-redacted.log](../uart/2026-12-09-panther-x2-6.1.160-uart-redacted.log)
- Evidence type: user-provided UART boot transcript, archived from the conversation upload.
- Capture date: 2026-12-09 (UTC build timestamp is recorded in the log).
- Board: Panther X2 / RK3566; 4 GiB RAM.
- Test medium: SU08G TF; Debian 12 Bookworm; 3E_DATA ext4 root; eMMC not mounted by initramfs.
- Console: ttyS2; 1500000 baud is the build/test console setting recorded for this screening series.
- Kernel: 6.1.160+.
- Kernel source: `unifreq/linux-6.1.y` @ `e329a16684894999cd305f06a7154b0a81f01a5d`.
- Config source: `ophub/kernel` @ `bb8963e789d1be07ac41ed25a8f04de96768dc18`; path `kernel-config/release/general/config-6.1`.
- Final config SHA-256: `d912292b27c5c4a06d1b2fc1d8cf8ca86b5abaf0856aff9ed958a0ab8c83e0ae`.
- Config template SHA-256: `159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27`.
- DTS source blob: `5d0ce802558c20ee5d142197a4cb24313bd8277d`; DTB SHA-256: `b689bd45d298961b0d49cabbdb32fdccb03b4ac6c9f3175ea0158a49b14011ec`.
- Runtime FDT SHA-256: `a96dc5cbdab0e87c82f26c5060846f9c3b5aca826b5b20a08da0ae2555fd3e74`.
- Hardware result: kernel/userspace boot PASS; onboard Ethernet 1Gbps/Full; DHCPv4 PASS; multi-user.target and ttyS2 automatic login reached.
- Kernel profile: `ethernet-screening-no-modules`. This is a screening profile, not proof of a complete module-enabled distribution.

## Privacy review

Replaced all private LAN IPv4 addresses with `<LAN-IP>`, all Ethernet MAC addresses with `<REDACTED-MAC>`, the test hostname with `<HOSTNAME>`, and the login account label with `<USER>`. Filesystem UUIDs, if present, are replaced with `<REDACTED-UUID>`. DHCP broadcast `255.255.255.255`, protocol/driver details, timestamps, source commits, public hashes, kernel messages and event order are retained.

- Redacted file size: 54,150 characters.
- Redacted file SHA-256: `720110c140045f2882eade2ad713a8e164a9edeb83c11a5f66ebf04a4c00a0ac`.
- Original unredacted source: retained only in the user's private conversation/source; it is not included in this repository.
- No image write, device operation, or build workflow was run for this archive task.
