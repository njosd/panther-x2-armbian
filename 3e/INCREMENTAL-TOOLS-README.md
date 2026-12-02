# 3E incremental tools

This is an additive extension of the frozen SU08G 3E package. The base kernel,
DTB, U-Boot, initramfs, PANTHER_BOOT partition and existing Debian ARM64
environment are reused without rebuilding. Only files under /3e on partition
3E_DATA are added.

## New tools

- `/3e/tools/panther-abcd-tx`: existing statically linked AArch64 one-frame
  EtherType 0x88b5 sender. It requires an explicit already-UP interface and
  sends exactly one 64-byte broadcast Ethernet frame. It does not configure
  the interface or prove wire delivery.
- `/3e/tools/verify-pcap.py`: classic-PCAP verifier for exactly one matching
  ABCD frame, run ID, sequence, broadcast destination and SHA-256 payload.
- `/3e/tools/3e-toolbox.sh`: command inventory, bounded read-only evidence
  snapshot, SHA-256, tar.gz pack/unpack helpers, archive extraction and PCAP
  verification wrapper.

## Examples

```sh
/3e/tools/3e-toolbox.sh inventory
/3e/tools/3e-toolbox.sh snapshot N8EEEON01
/3e/tools/3e-toolbox.sh pcap /3e/evidence/N8EEEON01.pcap 01020304 1
/3e/tools/3e-toolbox.sh pack /3e/archive/run.tar.gz /3e/evidence
/3e/tools/3e-toolbox.sh unpack /3e/archive/run.tar.gz /3e/tmp/restore
```

The snapshot command only reads current state and writes a timestamped report
under /3e/evidence. It does not change link, EEE, IP configuration, routes,
PHY registers, driver state or MMIO. The sender is a separate active test and
must only be run when the relevant experiment is explicitly authorized.

The pre-existing 3E rootfs already contains the general-purpose shell, file,
archive, compression, network diagnostics, tracing, device-tree, binary
inspection, process and Python utilities listed in
`INCREMENTAL-TOOLS-MANIFEST.txt`. This extension does not reinstall them.


Incremental workflow validation trigger: this revision is intentionally committed alongside the workflow path filter so GitHub Actions can run the PREPARE-ONLY extension automatically.
