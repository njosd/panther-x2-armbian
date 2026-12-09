# Panther X2 N10 — implementation baseline

Status: implementation files prepared on branch `n10-6.1.142-first-build`; CI build not run; hardware boot not run.

## Scope

N10 is a single-version kernel screening image. The first run is Linux 6.1.142. It checks only:

- kernel boot;
- SU08G TF detection and root filesystem startup;
- onboard wired Ethernet device enumeration;
- automatic DHCP attempt and resulting IPv4 address.

No throughput tests, ping, EEE/PHY experiments, packet injection, or hardware modifications are in scope. The image is PREPARE-ONLY until the user separately authorizes flashing.

## Fixed kernel configuration

All versions use the same external configuration template. The build copies the template to the kernel source tree and runs `make olddefconfig`; it does not use per-version defaults and does not manually add, remove, or force individual driver options. Missing or disabled options remain as resolved and are preserved in the final `.config`.

Pinned candidate template (source identity audited previously; no separate user confirmation of this exact file was recorded):

- Repository: `ophub/kernel`
- Commit: `bb8963e789d1be07ac41ed25a8f04de96768dc18`
- Path: `kernel-config/release/general/config-6.1`
- Git blob: `bfa1f06a8bfc2f680df59366b348ccdb43fcf356`
- SHA256: `159848cc38de025c374235f82625f1ac1c6bfa8395010ddb59c752a785289f27`

The build verifies both blob identity and SHA256 before using this candidate. No Kconfig override or required-driver assertion is present.

## First kernel source

- Repository: `unifreq/linux-6.1.y`
- Commit: `23d903e9acb6e411a65609b9d93493a6e72e3286`
- Commit subject: `up to 6.1.142`
- Source branch recorded: `main` (the repository branch containing the pinned commit).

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

For 6.1.142 the DTS was already found identical to A-version, so the first run automatically uses the target version's default DTS. The workflow choice is therefore ignored for this first build.

## Runtime environment and boot

N10 does not reuse the N8-9 interactive initramfs. It builds a normal Debian Bookworm ARM64 userspace (including systemd-udev for module/device discovery) and a small static BusyBox initramfs. The initramfs identifies the SU08G TF card by MMC product name, mounts its `3E_DATA` partition, and switches root to Debian `/sbin/init`. It does not mount eMMC.

A systemd oneshot service enumerates physical network interfaces (no `eth0` assumption), records interface name/MAC/state, brings each candidate up, and runs a bounded DHCP attempt. A failed DHCP attempt is logged and does not prevent the normal boot sequence from continuing.

Build provenance is copied into `/etc/n10-build-manifest` and emitted by the network service. Runtime kernel release, device-tree model, DTB path, and live FDT hash (when exposed by the kernel) are reported separately. The service logs to the journal and console; the rootfs creates persistent journal storage.

## Build and packaging implementation

- Workflow: `.github/workflows/build-panther-x2-n10.yml`
- Kernel build: `scripts/panther-x2-n10/build-kernel.sh`
- Image packaging: `scripts/panther-x2-n10/pack-image.sh`
- Rootfs: `scripts/panther-x2-n10/rootfs/Dockerfile`
- Runtime network service: `scripts/panther-x2-n10/rootfs/n10-network.service` and `n10-network.sh`
- Initramfs: `scripts/panther-x2-n10/initramfs/init`
- U-Boot script: `scripts/panther-x2-n10/boot.cmd`

The workflow is one manual entry point, one serial job, one selected kernel version, and one Etcher image. It downloads the existing N8-9 shared artifact only for the frozen SU08G base image and U-Boot input, then verifies the individual file SHA256 values. It does not reuse the N8-9 diagnostic rootfs.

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

## Safety and acceptance

- No physical media is accessed by the workflow; only a generated image file is loop-mounted.
- The image remains PREPARE-ONLY; `hardware_boot=NOT_RUN`.
- SN64G and the Panther X2 eMMC are not touched.
- No hardware boot result may be marked PASS until the user independently writes the image to the intended SU08G card, boots Panther X2, and supplies serial/network evidence.

CI acceptance still required:
- shell syntax and workflow validation;
- source commit and config blob/hash checks;
- DTS compare/selection behavior;
- `olddefconfig` completion without manual config mutation;
- Debian ARM64 rootfs and initramfs construction;
- one-image packaging, partition/filesystem checks, and checksums.

The Actions workflow has not been dispatched. The GitHub connection available to this session can write repository objects but cannot start workflow runs; a user must start it from the repository's Actions page.
