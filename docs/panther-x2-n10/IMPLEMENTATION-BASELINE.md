# Panther X2 kernel screening — shared implementation baseline

Status: **CLOSED — CI build PASS and hardware acceptance PASS (2026-12-09).** Linux 6.1.142 is a Panther X2 wired-network golden baseline. See [N10 closeout report](../reports/2026-12/PANTHER-X2-N10-6.1.142-ETHERNET-GOLDEN-BASELINE-AND-CLOSEOUT-20261209.md).

## Scope

The N10 implementation has been generalized into a parameterized kernel-screening pipeline. Linux 6.1.142 remains the first hardware-validated golden baseline; later versions are supplied as a version plus exact source commit. The shared pipeline checks only:

- kernel boot;
- SU08G TF detection and root filesystem startup;
- onboard wired Ethernet device enumeration;
- automatic DHCP attempt and resulting IPv4 address.

No throughput tests, ping, EEE/PHY experiments, packet injection, or hardware modifications are in scope. The generated Etcher artifact was labeled PREPARE-ONLY; after the user independently wrote it to SU08G and booted the board, the hardware acceptance was completed and closed.

## Fixed kernel configuration

All versions use the same external configuration template. The build copies the template to the kernel source tree and runs `make olddefconfig`; it does not use per-version defaults and does not manually add, remove, or force individual driver options. Missing or disabled options remain as resolved and are preserved in the final `.config`.

Pinned candidate template (source identity audited previously; no separate user confirmation of this exact file was recorded):

- Repository: `ophub/kernel`
- Commit: `bb8963e789d1be07ac41ed25a8f04de96768dc18`
- Path: `kernel-config/release/general/config-6.1`
- Git blob: `bfa1f06a8bfc2f680df59366b348ccdb43fcf356`
- SHA256: `159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27`

The build verifies both blob identity and SHA256 before using this candidate. No Kconfig override or required-driver assertion is present.

## First validated kernel source

- Repository: `unifreq/linux-6.1.y`
- Version: `6.1.142`
- Commit: `23d903e9acb6e411a65609b9d93493a6e72e3286`
- Commit subject: `up to 6.1.142`

The generalized workflow accepts `kernel_version` and a full `kernel_commit` as required inputs. The build verifies that the Kbuild release begins with the requested version and records the exact commit.

The source repository is a conventional Linux kernel tree; its README directs builders to the normal kernel build documentation. The implementation uses Kbuild directly. The cross-compiler is supplied by the Ubuntu Actions runner's unpinned `gcc-aarch64-linux-gnu` package and its actual version is recorded in the manifest; no custom toolchain archive or version pin is introduced.

## Device tree selection

A-version reference:

- Base kernel: 6.1.134
- Source commit: `c3c74d9402655c1e32aeed2276b937aa27cb067d`
- File: `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`
- Git blob: `5d0ce802558c20ee5d142197a4cb24313bd8277d`

For every target kernel independently, the build:
1. Locates the Panther X2 DTS in that target commit.
2. Compares its Git blob with the A-version DTS blob.
3. If identical, automatically uses the target version's own default DTS.
4. If different, honors the workflow choice: A-version DTS or target-version default DTS.
5. Stops if either required DTS is absent; it does not silently fall back.

For 6.1.142 the DTS was found identical to A-version, so the target-version default was selected automatically. Every later target commit is independently compared against the same A-version DTS blob; the choice is only used when they differ.

## Runtime environment and boot

N10 does not reuse the N8-9 interactive initramfs. It builds a normal Debian Bookworm ARM64 userspace (including systemd-udev for module/device discovery) and a small static BusyBox initramfs. The initramfs identifies the SU08G TF card by MMC product name, mounts its `3E_DATA` partition, and switches root to Debian `/sbin/init`. It does not mount eMMC.

A systemd oneshot service enumerates physical network interfaces (no `eth0` assumption), records interface name/MAC/state, brings each candidate up, and runs a bounded DHCP attempt. A failed DHCP attempt is logged and does not prevent the normal boot sequence from continuing.

Build provenance is copied into `/etc/n10-build-manifest` and emitted by the network service. Runtime kernel release, device-tree model, DTB path, and live FDT hash (when exposed by the kernel) are reported separately. The service logs to the journal and console; the rootfs creates persistent journal storage.

## Build and packaging implementation

- Workflow: `.github/workflows/build-panther-x2-n10.yml`
- Kernel build: `scripts/panther-x2-n10/build-kernel.sh`
- Image packaging: `scripts/panther-x2-n10/pack-image.sh`
- Rootfs: `scripts/panther-x2-n10/rootfs/Dockerfile`
- Runtime network service: `scripts/panther-x2-n10/rootfs/panther-x2-network.service` and `panther-x2-network.sh`
- Initramfs: `scripts/panther-x2-n10/initramfs/init`
- U-Boot script: `scripts/panther-x2-n10/boot.cmd`

The workflow is one manual entry point, one serial job, parameterized by kernel version and exact source commit, and produces one Etcher image. The historical N10 workflow has been converted in place; no separate N11 workflow or packer exists. Artifact names and manifests are version-derived and no longer contain the N10 or 6.1.142 identity. It downloads the existing N8-9 shared artifact only for the frozen SU08G base image and U-Boot input, then verifies the individual file SHA256 values. It does not reuse the N8-9 diagnostic rootfs.

The packer borrows only the previously validated loop-device image assembly pattern. It does not reuse the 6.18 packer's kernel release, GMAC, PHY, or TF-controller assertions. It verifies image partition labels, preserved U-Boot bytes, empty TF SPL region, filesystem consistency, and final checksums.

## Build provenance and runtime evidence

The kernel manifest records:

- source repository, commit, branch/tag metadata, kernel release and build timestamp;
- fixed config repository, commit, path, Git blob identity and source SHA256;
- final `.config` SHA256;
- DTS selection, source blob SHA and compiled DTB SHA256;
- cross-compiler identity/version;
- hashes of Image and DTB.

The image manifest additionally records initramfs and image hashes. Build-time provenance and runtime observations are separate. Missing runtime values are reported as unavailable/unknown and do not crash the DHCP service.

## Final status and hardware acceptance

N10 is closed. The CI build completed and uploaded one Etcher PREPARE-ONLY artifact; the user then booted that image on Panther X2 from SU08G TF and supplied UART evidence.

Hardware acceptance PASS:
- Linux 6.1.142+ boots and identifies the board as Panther X2.
- SU08G is detected as mmcblk1; its mmcblk1p2 / 3E_DATA ext4 root partition mounts.
- Initramfs switches root to Debian GNU/Linux 12 Bookworm ARM64; systemd reaches multi-user.target.
- Onboard Ethernet enumerates as end0 with RTL8211F Gigabit Ethernet.
- Kernel logs link-up at 1Gbps/Full; DHCP receives DHCPOFFER and DHCPACK and records dhcp_result=SUCCESS.
- The startup provenance/status summary is printed.
- ttyS2 reaches root automatic login and a root shell prompt.

The original N10 summary's Link field reported down / -1Mbps / unknown despite the kernel log recording 1Gbps/Full link-up and DHCP success. This historical evidence is preserved. The shared runtime script has since been corrected: it refreshes link attributes after DHCP/PHY negotiation, uses carrier state where available, and converts invalid speed sentinels such as -1 to unknown. The generalized pipeline uses this corrected service for all subsequent version builds; N10 does not need to be rebuilt or retested.

Build identity:
- Actions run: [48225239489](https://github.com/njosd/panther-x2-armbian/actions/runs/48225239489)
- Build recipe commit: `dac59e294bc62bff9c09fcec92a084966a188b48`
- Etcher artifact: [panther-x2-n10-6.1.142-SU08G-Etcher-PREPARE-ONLY](https://github.com/njosd/panther-x2-armbian/actions/runs/48225239489/artifacts/16248235453)
- Compressed artifact SHA-256: `f4ab30fde8b305aebee0294b562df448a49a2a4234aae58bc914c654f85723a3`
- Kernel source: `unifreq/linux-6.1.y@23d903e9acb6e411a65609b9d93493a6e72e3286`
- Kernel Image SHA-256: `0a8f1fc77dfd951ac390923eb7d3339e2ca911416b0841d00ecd7fd4c21bff45`
- DTB SHA-256: `b689bd45d298961b0d49cabbdb32fdccb03b4ac6c9f3175ea0158a49b14011ec`

The redacted UART excerpt is archived under `evidence/uart/`; its evidence manifest is under `evidence/manifests/`. The original complete transcript remains private.

Safety:
- The image booted from SU08G TF. N10 initramfs did not mount eMMC.
- SN64G was not part of this test.
- The root password is empty and ttyS2 automatic login is enabled for test convenience only; this is not a production security configuration.
- No throughput, ping, EEE/PHY tuning, packet injection, or long-term stability claim is made.

## Generalized pipeline and next sample

The N10 single-version implementation has been converted in place into a reusable kernel-screening pipeline. Linux 6.1.160 and 6.1.161 both passed SU08G hardware boot, Debian 12 userspace, 1Gbps/Full Ethernet link and DHCPv4 screening; Linux 6.1.169 has now passed the same core hardware acceptance. See [6.1.160 / 6.1.161 evidence](../reports/2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.160-161-UART-RECORDS-20261209.md) and [6.1.169 acceptance](../reports/2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.169-UART-ACCEPTANCE-20261209.md). The next sample is Linux 6.1.170, exact source commit `6232b044c620fa86c9ced5c6634401f64f1b635a`; its Panther X2 DTS blob matches the A-version reference, so `current_default` is the correct selection. This is a new version sample through the same N10-derived workflow, not a separate N11 packer or build system. CI build and SU08G hardware acceptance for 6.1.170 remain pending.
