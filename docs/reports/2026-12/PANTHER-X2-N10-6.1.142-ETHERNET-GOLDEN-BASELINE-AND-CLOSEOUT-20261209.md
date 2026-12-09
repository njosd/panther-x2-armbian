# Panther X2 N10 — Linux 6.1.142 wired-network golden baseline and closeout

Date: 2026-12-09  
Status: **CLOSED — hardware acceptance PASS**  
Track: N10 independent kernel-version screening; not part of Project A N8/N9 work.

## 1. Result

N10 successfully produced and hardware-booted a single SU08G Etcher image for Linux 6.1.142. The test reached Debian 12 userspace, enumerated the onboard RTL8211F Ethernet interface, established a 1Gbps/Full link, completed DHCPv4, printed the startup provenance/status summary, and reached a root shell through ttyS2 automatic login.

**N10 is closed. Linux 6.1.142 is recorded as a new Panther X2 wired-network golden baseline for this test environment.**

The acceptance result is based on the user's 2026-12-09 UART log, not merely the successful CI build.

## 2. Hardware acceptance matrix

| Check | Result | Evidence |
|---|---|---|
| Kernel boots | PASS | Linux 6.1.142+; machine model Panther X2 |
| SU08G TF detected | PASS | Linux identifies mmcblk1 as SU08G |
| 3E_DATA root partition | PASS | mmcblk1p2 mounted as ext4 |
| switch_root to Debian | PASS | Debian GNU/Linux 12 (Bookworm) starts |
| systemd userspace | PASS | systemd 252.39-1~deb12u2 reaches multi-user.target |
| Ethernet enumeration | PASS | end0, RTL8211F Gigabit Ethernet |
| Physical link | PASS | Kernel log: Link is Up, 1Gbps/Full, flow control rx/tx |
| DHCPv4 | PASS | DHCPOFFER, DHCPACK, bound; dhcp_result=SUCCESS |
| Startup provenance summary | PASS | PANTHER X2 N10 BOOT STATUS block printed |
| ttyS2 root automatic login | PASS | `root (automatic login)`; root shell prompt reached |
| eMMC mounted by N10 initramfs | NO | Summary states eMMC was not mounted |

The DHCP lease and gateway addresses and Ethernet MAC are intentionally omitted from this public report and redacted in the evidence excerpt.

## 3. Build identity and reproducibility record

### GitHub Actions

- Workflow run: [48225239489](https://github.com/njosd/panther-x2-armbian/actions/runs/48225239489)
- Job: 148035195901
- Build recipe commit: `dac59e294bc62bff9c09fcec92a084966a188b48`
- Result: build and artifact upload succeeded
- Kernel cache: hit; existing Linux 6.1.142 Image and Panther X2 DTB reused; kernel compilation skipped
- DTS selection: `current-version-default`
- Artifact: [panther-x2-n10-6.1.142-SU08G-Etcher-PREPARE-ONLY](https://github.com/njosd/panther-x2-armbian/actions/runs/48225239489/artifacts/16248235453)
- Artifact ID: `16248235453`
- Compressed Etcher artifact SHA-256: `f4ab30fde8b305aebee0294b562df448a49a2a4234aae58bc914c654f85723a3`
- Artifact size: 133,694,535 bytes

### Kernel and device-tree inputs

- Kernel source: `https://github.com/unifreq/linux-6.1.y.git`
- Kernel source commit: `23d903e9acb6e411a65609b9d93493a6e72e3286`
- Runtime kernel release: `6.1.142+`
- Kernel Image SHA-256: `0a8f1fc77dfd951ac390923eb7d3339e2ca911416b0841d00ecd7fd4c21bff45`
- DTB: `dtb/rockchip/rk3566-panther-x2.dtb`
- DTB SHA-256: `b689bd45d298961b0d49cabbdb32fdccb03b4ac6c9f3175ea0158a49b14011ec`
- Runtime FDT SHA-256: `a3536f2e5ff713d739d406c2a967bb613b71cede46d2d9995dbf078eb35393d7`
- DTS source Git blob: `5d0ce802558c20ee5d142197a4cb24313bd8277d`

### Configuration provenance

- Config repository: `ophub/kernel`
- Config commit: `bb8963e789d1be07ac41ed25a8f04de96768dc18`
- Config path: `kernel-config/release/general/config-6.1`
- Config template SHA-256: `159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27`
- Final kernel config SHA-256: `6305f368ea74472b37ee0919b73a267081749b4844fc1bf8cd8efb84d3af9483`
- Compiler: aarch64-linux-gnu-gcc 13.3.0
- Kernel profile: `ethernet-screening-no-modules`
- Modules: enabled in config resolution; no modules built, installed, or packaged.

## 4. Runtime details

- Board: Panther X2 / RK3566 / 4 GiB RAM
- Boot/test medium: SU08G TF
- Root filesystem: Debian GNU/Linux 12 Bookworm ARM64, partition `3E_DATA`, ext4
- Ethernet interface: `end0`
- PHY: RTL8211F Gigabit Ethernet
- Link event: 1Gbps/Full, flow control rx/tx
- DHCP: successful lease from the LAN DHCP server
- Console: `ttyS2`, 1500000 baud, 8N1
- Login: root automatic login on ttyS2 for this test image

The image has an empty root password and serial automatic login. This is a test convenience only and is not a production security configuration.

## 5. Historical summary discrepancy and subsequent correction

The original N10 UART log records the kernel link-up event at 1Gbps/Full before DHCP succeeds. However, the N10 summary printed:

`Link : down / -1Mbps / unknown`

while DHCP was SUCCESS and the IPv4 lease was present. This was caused by sampling sysfs link attributes immediately after bringing the interface up, before PHY negotiation had settled; Linux may report `operstate=down` and `speed=-1` during that interval.

**Correction committed for subsequent N10-derived images (including N11):**
- The initial link sample is retained only as a diagnostic record.
- The final summary now refreshes link state after the DHCP attempt, allowing time for PHY negotiation.
- `carrier=1` is treated as link up; `carrier=0` as link down.
- Negative, zero, missing, or non-numeric speed values are rendered as `unknown`, never as a bogus Mbps value.
- Speed/duplex are suppressed when carrier is down or the interface does not report an up state.

The historical N10 UART evidence is intentionally unchanged. This correction does not require rebuilding or repeating N10 acceptance; it prevents the known presentation defect from being carried into N11.

## 6. Safety and scope

- The test booted from SU08G TF.
- The N10 initramfs mounted the TF `3E_DATA` partition and did not mount eMMC.
- SN64G was not part of this test.
- No throughput, ping, EEE tuning, PHY experiments, packet injection, or external network performance claim is made.
- This is a basic wired link + DHCP acceptance, not a claim of long-term stability or full TCP/UDP qualification.

## 7. Closeout and next stage

N10 acceptance is complete. Retain Linux 6.1.142 and this image identity as a golden reference; do not rebuild or repeat the same N10 acceptance without a concrete evidence gap.

Next: **N11** will reuse the N10 packaging and acceptance workflow to screen the final candidate version in the known-good network version range. N11 is a separate screening stage. Its candidate version has not been fixed in this closeout record; version selection must follow the already established candidate range and evidence, rather than being guessed here. Each N11 attempt should produce one Etcher image and one consolidated hardware result, with no duplicate concurrent image builds.
