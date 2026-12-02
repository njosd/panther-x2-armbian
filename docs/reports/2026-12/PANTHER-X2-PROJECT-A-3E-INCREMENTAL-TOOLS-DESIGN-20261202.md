# 3E Incremental Tool Extension — Design and Acceptance

## Base artifact (immutable)
- Source Actions run: 46822082317
- Source artifact ID: 15575948214
- Artifact: panther-x2-project-a-3e-SU08G-PREPARE-ONLY
- Base branch: project-a-3e-test-package
- Base artifact digest: sha256:2f896a7dc5d593ce656936ff1aaa73ff9ee2e47d73913f9eab0f2e8f32e8067c
- Base raw image SHA-256: read from the BL-1 artifact's tf-image-raw-sha256.txt and verified before editing

## Incremental strategy
The extension workflow downloads the exact BL-1 artifact (which already contains the verified automatic 3E startup) and the existing
ABCD sender artifact, then edits only partition 2 (3E_DATA) of a working copy.
It does not rebuild or replace U-Boot, Image, DTB, initramfs, partition table,
PANTHER_BOOT, or the existing ARM64 Debian tool environment. The frozen source
artifact remains untouched.

## Reused tools already present in the 3E Debian rootfs
The frozen 3E build log proves installation of:
bash, coreutils, findutils, grep, sed, gawk, diffutils, procps, psmisc,
util-linux, file, less, xxd, unzip, zip, xz, zstd, bzip2, gzip, tar,
iproute2, ethtool, tcpdump, trace-cmd, strace, iperf3,
device-tree-compiler, binutils, kmod, pciutils, usbutils, libdrm-tests,
mmc-utils, python3, and ca-certificates. The Docker build also generated
TOOL-INVENTORY.tsv and TOOL-PATHS.txt.

## Incremental additions
- Static AArch64 `panther-abcd-tx` sender: reused from Actions run 45941220581,
  artifact 15172507107. Expected ELF SHA-256:
  e0f29848bd4bb8378e3925ac1214731dff987a0b3d5fc2d8fe1fe6fe657bc9f9
- `verify-pcap.py`: reused from repository source and checked with its
  built-in self-test in CI.
- `3e-toolbox.sh`: read-only inventory, evidence snapshot, archive/hash and
  pcap-verification helper commands.
- Tool manifest, checksums, README and extension report.

## Required CI acceptance
1. Download the BL-1 base artifact (run 46822082317 / artifact 15575948214) and sender artifact by exact run ID.
2. Verify the BL-1 package SHA256SUMS, startup_baseline=3E-BL-01, auto-3E mount manifest and image hash before editing.
3. Verify the source sender hash before use.
4. Verify base image SHA-256 before modification.
5. Mount only the working copy's partition 2 and add files beneath /3e.
6. Run Python verifier self-test and static sender self-test under QEMU.
6. Verify the modified filesystem and confirm partition 1/kernel/DTB/initrd
   identities are unchanged.
8. Generate new raw/compressed image hashes and package manifest.
9. Confirm 8GB SU08G image size and filesystem free capacity.
10. Upload a new artifact name and record all identities.

## Safety boundary
PREPARE-ONLY. No physical TF/eMMC access, no Panther boot, no network tests,
no changes to network services, no hardware register access, no device writes.
CI verification is not Panther runtime verification.
