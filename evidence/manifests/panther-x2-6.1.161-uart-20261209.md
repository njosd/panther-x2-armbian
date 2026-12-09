# Panther X2 Linux 6.1.161 UART evidence manifest

- Evidence file: [2026-12-09-panther-x2-6.1.161-uart-redacted.log](../uart/2026-12-09-panther-x2-6.1.161-uart-redacted.log)
- Evidence type: user-provided UART boot transcript, archived from the conversation upload.
- Capture date: 2026-12-09 (UTC build timestamp is recorded in the log).
- Board: Panther X2 / RK3566; 4 GiB RAM.
- Test medium: SU08G TF; Debian 12 Bookworm; 3E_DATA ext4 root; eMMC not mounted by initramfs.
- Console: ttyS2; 1500000 baud is the build/test console setting recorded for this screening series.
- Kernel: 6.1.161+.
- Kernel source: `unifreq/linux-6.1.y` @ `362ddb1ab2ee7e66f24b95e5a85070a3447a6a05`.
- Config source: `ophub/kernel` @ `bb8963e789d1be07ac41ed25a8f04de96768dc18`; path `kernel-config/release/general/config-6.1`.
- Final config SHA-256: `558d9e02522904e83e01927e817f1da0b479be1c4436c8cd68ee11c5a898d022`.
- DTS source blob: `5d0ce802558c20ee5d142197a4cb24313bd8277d`; DTB SHA-256: `b689bd45d298961b0d49cabbdb32fdccb03b4ac6c9f3175ea0158a49b14011ec`.
- Runtime FDT SHA-256: `898b32c190d91957014a3a3886d5025ff326db3041c617151789d1dcb3aa43ff`.
- Hardware result: kernel/userspace boot PASS; onboard Ethernet 1Gbps/Full; DHCPv4 PASS; multi-user.target and ttyS2 automatic login reached.
- Kernel profile: `ethernet-screening-no-modules`. Config resolution had modules enabled, but modules were not built, installed, or packaged; this test validates the built-in Ethernet path only.
- Build provenance: GitHub Actions run `48237034061`; artifact `16253029092` (`panther-x2-linux-6.1.161-SU08G-Etcher-PREPARE-ONLY`). PREPARE-ONLY image uses the existing eMMC SPL and boots the test system from TF; it is not a self-contained bootloader image.

## Privacy review

Replaced all private LAN IPv4 addresses with `<LAN-IP>`, all Ethernet MAC addresses with `<REDACTED-MAC>`, the test hostname with `<HOSTNAME>`, and the login account label with `<USER>`. Filesystem UUIDs, if present, are replaced with `<REDACTED-UUID>`. DHCP broadcast `255.255.255.255`, protocol/driver details, timestamps, source commits, public hashes, kernel messages and event order are retained.

- Redacted file size: 53,822 characters.
- Redacted file SHA-256: `3d9bf769a4b58f1a8a24655f6faa35db1569036f51a0544dd08bbf0acea15c0a`.
- Original unredacted source: retained only in the user's private conversation/source; it is not included in this repository.
- No image write, device operation, or build workflow was run for this archive task.
