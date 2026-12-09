# Panther X2 N10 UART evidence manifest

- Evidence file: `evidence/uart/2026-12-09-panther-x2-n10-6.1.142-uart-redacted-excerpt.log`
- Evidence type: user-provided hardware UART boot session; curated excerpt, not the full raw transcript
- Capture date: 2026-12-09
- Board: Panther X2 / RK3566 / 4 GiB RAM
- Test medium: SU08G TF; root partition label 3E_DATA
- Serial: ttyS2, 1500000 baud, 8N1
- Tested image: N10 Linux 6.1.142 SU08G Etcher PREPARE-ONLY artifact from Actions run [48225239489](https://github.com/njosd/panther-x2-armbian/actions/runs/48225239489)
- Image artifact SHA-256: `f4ab30fde8b305aebee0294b562df448a49a2a4234aae58bc914c654f85723a3`
- Redacted excerpt SHA-256: `4f1093f73a7725b255de98fbc131e562494d6397a8d4108d16e7a28d4c113c9c`
- Redactions: Ethernet MAC, assigned LAN IPv4 address, gateway IPv4 address. Broadcast address `255.255.255.255` retained as a protocol constant.
- Scope: kernel boot, TF rootfs mount and switch_root, Debian/systemd startup, RTL8211F link, DHCP, startup status summary, ttyS2 root automatic login
- Note: the kernel log reports link up at 1Gbps/Full, while the later summary line reports down/-1Mbps/unknown. Both observations are preserved; the summary field is inconsistent and must not override the kernel link event.
- Original complete transcript remains in the user's private conversation/storage; only this redacted excerpt is committed.
