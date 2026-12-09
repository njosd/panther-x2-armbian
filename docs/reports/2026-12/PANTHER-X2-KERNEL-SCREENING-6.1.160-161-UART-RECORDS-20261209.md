# Panther X2 kernel screening — Linux 6.1.160 / 6.1.161 UART records

Date: 2026-12-09  
Scope: archive user-provided boot logs after privacy review; no new device test or build.

## Hardware screening results

| Kernel | Kernel source commit | Config SHA-256 | DTS source blob | Ethernet | DHCPv4 | Boot/userspace |
|---|---|---|---|---|---|---|
| 6.1.160+ | `e329a16684894999cd305f06a7154b0a81f01a5d` | `d912292b27c5c4a06d1b2fc1d8cf8ca86b5abaf0856aff9ed958a0ab8c83e0ae` | `5d0ce802558c20ee5d142197a4cb24313bd8277d` | 1Gbps/Full | PASS | Debian 12; multi-user.target; ttyS2 automatic login |
| 6.1.161+ | `362ddb1ab2ee7e66f24b95e5a85070a3447a6a05` | `558d9e02522904e83e01927e817f1da0b479be1c4436c8cd68ee11c5a898d022` | `5d0ce802558c20ee5d142197a4cb24313bd8277d` | 1Gbps/Full | PASS | Debian 12; multi-user.target; ttyS2 automatic login |

Both sessions used Panther X2 / RK3566, 4 GiB RAM, SU08G TF, Debian 12 Bookworm, ext4 3E_DATA root, and did not mount eMMC from the initramfs. The device-tree source blob is identical in these two builds and matches the A-version DTS identity recorded for this screening series.

## Evidence files

- Linux 6.1.160: [redacted UART log](../../evidence/uart/2026-12-09-panther-x2-6.1.160-uart-redacted.log); [manifest](../../evidence/manifests/panther-x2-6.1.160-uart-20261209.md).
- Linux 6.1.161: [redacted UART log](../../evidence/uart/2026-12-09-panther-x2-6.1.161-uart-redacted.log); [manifest](../../evidence/manifests/panther-x2-6.1.161-uart-20261209.md).
- Existing Linux 6.1.142 golden-baseline report and UART evidence remain the prior reference; no duplicate 6.1.142 log is added here.

## Interpretation and limits

- **Verified:** both supplied UART sessions show kernel boot, Debian userspace, onboard Ethernet link at 1Gbps/Full, successful DHCPv4 exchange, multi-user.target, and serial-console login.
- **Verified:** 6.1.160 and 6.1.161 use the same DTS source blob; their runtime FDT hashes differ.
- **Verified:** 6.1.161 used profile `ethernet-screening-no-modules`; despite modules being enabled during config resolution, modules were not built, installed, or packaged. The result validates the built-in Ethernet path only.
- **Not established:** long-duration stability, throughput, full TCP/UDP qualification, module loading, NPU/RKNN, or production suitability.
- The 6.1.160 log reports the same screening profile; this record does not claim module packaging was tested.
- These records are not evidence about 6.1.65, 6.1.116, 6.1.174, or 6.12.81. Those versions must retain their own existing evidence status; no missing raw logs are reconstructed from summaries.

## Safety

This was a documentation-only archive operation. No device was contacted, no storage was written, no system configuration was changed, and no GitHub Actions build workflow was intentionally triggered.
