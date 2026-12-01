# G6-B N5 sender and frame-correlation preparation

- Date: 2026-12-01
- Branch: `project-g6-b-tx-diagnostics`
- Result: **COMPLETE — source reuse, static build, CPIO inclusion, QEMU self-test and PREPARE-ONLY packaging verified**
- Runtime transmission: **NOT PERFORMED**
- Device/storage access: none in this N5 work

## 1. Existing sender reused without redesign

N5 reuses the G0.5 source `scripts/panther-abcd-tx/panther-abcd-tx.c`; no sender source modification was made.

The sender contract, confirmed by source review:
- Explicit mandatory `--interface`, `--run-id` (exactly 8 hex characters), and `--sequence` (uint64; decimal or `0x` accepted).
- Reads only `/sys/class/net/<iface>/ifindex`, `address`, and `flags`.
- Refuses administratively DOWN and loopback interfaces.
- Does not bring an interface up/down, change MAC/IP/routes, or start/stop services.
- Sends exactly one AF_PACKET/SOCK_RAW Ethernet-II broadcast frame; no loop/retry option exists.
- Reports source/destination MAC, EtherType, run ID, sequence, digest, complete frame hex, sendto return and errno.
- `boundary_A=PASS` means exactly 64 bytes were accepted by `sendto()`; `wire_delivery=NOT_VERIFIED` is always printed after that. This is not a physical TX claim.

## 2. Frozen frame and correlation format

| Field | Size | Encoding/value |
|---|---:|---|
| Destination MAC | 6 B | `ff:ff:ff:ff:ff:ff` |
| Source MAC | 6 B | Actual selected interface MAC |
| EtherType | 2 B | `0x88b5` |
| Magic | 4 B | ASCII `ABCD` |
| run_id | 4 B | User-supplied 8-hex-character unique run identifier |
| sequence | 8 B | Unsigned 64-bit big-endian |
| payload_len | 2 B | Big-endian 32 (digest size) |
| SHA-256 digest | 32 B | SHA-256 of the preceding 18 payload bytes |

Ethernet header 14 B + payload 50 B = **64 B**, excluding FCS. For a future one-frame N7 run, use a fresh run_id and sequence `1`; freeze the exact values in that run's operation record. Do not reuse a run_id across attempts.

## 3. G6-B initramfs inclusion and verification

GitHub Actions run [46612114431](https://github.com/njosd/panther-x2-armbian/actions/runs/46612114431):
- Built the sender using static AArch64 cross-compilation with `-static -O2 -Wall -Wextra -Werror -D_FORTIFY_SOURCE=2`.
- Checked ELF architecture is AArch64 and no PT_INTERP is present.
- Ran QEMU `--self-test`.
- Assembled the RAM-only CPIO/uInitrd.
- Extracted the generated CPIO; `cmp` verified the exact sender at `/bin/panther-abcd-tx` equals the just-built output.
- Ran QEMU `--self-test` again using the sender extracted from CPIO.
- Recorded sender and source hashes in `SHA256SUMS`.

Artifacts:
- Initramfs artifact ID: `15468551902`
- Artifact SHA-256: `ecae4c2cf54d96046db22ff12f973da79bfec562924a13e381bdfeb1f6cf2838`
- Sender ELF SHA-256: `e0f29848bd4bb8378e3925ac1214731dff987a0b3d5fc2d8fe1fe6fe657bc9f9`
- Sender source SHA-256: `7aeea423d9eefcb7837f3323f65bd1273cb869815c746d2941d18729a901845d`

The Etcher PREPARE-ONLY packaging workflow [46630546461](https://github.com/njosd/panther-x2-armbian/actions/runs/46630546461) downloaded and SHA-verified that initramfs artifact. Its logs verified the G6-B manifest's one-frame sender contract, presence of the sender/controller/self-test outputs, and the explicit requirement for separate confirmation before runtime sending. Etcher artifact ID `15478507555`; ZIP SHA-256 `a715fdd60e3ddecd5fdef03f468aad2f56eb604c209ed3e908b366ce7d7dd5c1`.

These are CI/artifact checks only. They do not prove that this Etcher image was written to SU08G or booted on Panther.

## 4. Peer capture and offline verification contract

macOS capture helper: `scripts/panther-abcd-tx/capture-abcd-macos.sh`.
- Requires explicit capture interface and a new output path; refuses an existing file.
- Uses `tcpdump -i IFACE -nn -s 0 -U -w FILE 'ether proto 0x88b5'`.
- Does not change interface, IP, route or services.
- Capture is not yet confirmed running on iMac.

Offline verifier: `scripts/panther-abcd-tx/verify-pcap.py`.
- Supports classic pcap with microsecond or nanosecond timestamps, both byte orders, Ethernet linktype 1.
- Does not support pcapng.
- Requires exactly one 0x88b5 frame in the capture; checks no capture truncation, frame length, broadcast destination, ABCD magic, expected run_id, sequence, optional source MAC and payload digest.
- PASS proves a unique matching frame exists in that pcap. It is physical-path evidence only if the pcap was captured on an independent peer at the relevant LAN observation point.

## 5. Golden baseline / prior-work reuse boundary

N5 changes no kernel, driver, DTB, MAC/PHY setup or network configuration. The 6.1.65 and 6.1.116 golden baseline TX results are not modified or re-tested here. Project B's completed GMAC investigation remains closed and is not repeated. N5 only freezes a deterministic userspace frame and its independent pcap correlation path; it does not make a new claim about driver/hardware behavior.

## 6. Remaining gates

- N6: confirm iMac's actual capture interface, MAC, link state, tcpdump availability and same-L2/VLAN/switch-port observability.
- N7: only after N6 is ready, separately authorize the trace collection and exactly one Panther sender invocation. Before invocation, re-check the intended interface, link/carrier and G6-B runtime baseline. No retry or repeat frame without a new review/authorization.
- No SU08G write, sender invocation, packet transmission, interface transition, tracefs/debugfs operation or persistent storage write occurred during N5.
