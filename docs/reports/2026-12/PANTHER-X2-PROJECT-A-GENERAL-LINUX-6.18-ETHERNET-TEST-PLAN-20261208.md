# Panther X2 Project A — General Linux 6.18 LTS Ethernet validation build plan

- Date: 2026-12-08
- Status: **RUNTIME TEST EXECUTED ON 6.18.7X PACKAGE / DHCP FAIL / PACKAGE IDENTITY AUDIT PENDING**
- Purpose: build one Etcher-ready SU08G test image using the non-RK35xx-BSP Linux 6.18.y kernel line, then test Panther X2 onboard Ethernet.
- This is a new validation task. It does not reopen N8-9 BSP A/B testing and does not replace N9's read-only TX root-cause work.

## 1. User decision and scope

The user has chosen to pause the Rockchip RK35xx BSP kernel route and first test a conventional/general Linux 6.18.y kernel.

Only the following are in scope:
1. Boot Panther X2 from the existing approved SU08G TF test card using the already-audited mixed boot chain.
2. Read the SU08G TF data partition.
3. Bring up the onboard GMAC1 + RGMII + RTL8211F wired Ethernet path.
4. Check PHY binding, link/speed/duplex, DHCP, gateway reachability, and bidirectional traffic.
5. Capture complete UART logs and preserve the image/build manifest.

Explicitly out of scope: BSP kernel source, Wi-Fi/SDIO wireless, Bluetooth, USB, GPU/NPU, display/audio/video, eMMC installation, production deployment, and unrelated peripheral adaptation.

Safety constraints:
- Build/package only; no physical media writes, Panther hardware access, flashing, or booting is performed by CI.
- Use SU08G only if the user later chooses to flash. Never touch SN64G or eMMC.
- No automatic network tests at boot; DHCP, ping, tcpdump, and iperf3 are manually invoked by the user after boot.
- No kernel/DTB driver patches unless the static build audit proves a required Panther Ethernet/TF support gap and the user approves the change.
- Do not mix this test image with N8-5/N8-7 diagnostic probes or B-native BSP artifacts.

## 2. Kernel source target

Selected source family: `unifreq/linux-6.18.y`, the general/non-`-rockchip` kernel line already used by the project's 6.18.63 work.

Frozen source commit observed on 2026-12-08:
- Repository: `https://github.com/unifreq/linux-6.18.y`
- Commit: `2d5847180c2c39d8b4a1b1b73a75a266e24b5ca2`
- Commit date: `2026-12-08T07:57:06Z`
- The source Makefile at this commit declares `VERSION=6`, `PATCHLEVEL=18`, `SUBLEVEL=67`; expected base kernel version is **6.18.67**.
- This is not `unifreq/linux-6.18.y-rockchip` and not the RK35xx BSP source line.

The upstream kernel.org release index identifies 6.18 as an LTS line and lists 6.18.67 as the current 6.18 longterm release on 2026-12-06. Source: https://www.kernel.org/

Historical comparison reference:
- Previously audited general source: `unifreq/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`, Linux 6.18.63.
- That historical source and its diagnostic artifacts are reference material only; they are not to be copied as the new kernel payload.

## 3. Panther X2 board support

The frozen 6.18.67 general source contains:
`arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`

The inspected DTS identifies `model = "Panther X2"`, `compatible = "panther,x2", "rockchip,rk3566"`, GMAC1 with `phy-mode = "rgmii"`, an MDIO PHY at address 0, and the board's TF/eMMC aliases. This is a static source inspection only; DTB compilation and runtime binding remain unverified for this frozen commit.

The test must use the native Panther X2 DTS from the selected general source unless compilation reveals a concrete issue. Do not import the BSP DTS or apply the N8-9 B-only DTS preparation script.

Wireless/BT nodes and drivers are outside the test objective. The final DTB/config must be reviewed to ensure they are not accidentally made part of the validation scope; do not spend time porting or repairing them.

## 4. Reuse boundary from prior project work

Reusable, subject to checksum verification:
- N8-9 SU08G Etcher raw-image/GPT/ext4 layout and packaging checks.
- Audited JP-TvBox U-Boot proper artifact and its SHA-256: `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`.
- Existing mixed boot-chain assumptions: current device eMMC SPL prerequisite + TF LBA16384 U-Boot proper + TF PANTHER_BOOT payload. CI must not write eMMC.
- Existing interactive 3E environment and manual network test approach, after verifying exact artifact identity and ensuring it does not auto-configure or transmit at boot.
- Arm GNU Toolchain 15.3.Rel1 / GCC 15.3 is selected for this validation build. Official `ophub/kernel` release `toolchain` x86_64 → AArch64 GNU/Linux asset: `arm-gnu-toolchain-15.3.rel1-x86_64-aarch64-none-linux-gnu.tar.xz`, size 159,671,488 bytes, SHA-256 `8020be7aa1013704756158400cb5ba438d6f09b2909795d13617b9e7bac53286`. The previous N8-9 GCC 14.2.1 asset is not used for this build.

Not reusable as final payload:
- N8-5/N8-7 diagnostic kernel Image and probe patches.
- 6.1.134 or 6.1.99 kernels/configs.
- BSP DTS or BSP-specific patches.
- Historical 6.18.63 uInitrd unless its exact startup behavior and checksum are re-audited against the current manual-only test boundary.

### Configuration seed candidate inspected on 2026-12-08

A broad 6.18.67 ARM64 configuration exists at `ophub/kernel` path `kernel-config/release/stable/config-6.18`.
- Repository tree commit: `2af535ce9b9bccd4da311e220a68c1f6ac0458b5`
- Config blob SHA: `4cd6cd3da416e751c42e129c4981cc94996b7d42`
- File header identifies Linux/arm64 6.18.67.
- Static inspection confirms `CONFIG_ARM64=y`, `CONFIG_ARCH_ROCKCHIP=y`, `CONFIG_MMC_DW_ROCKCHIP=y`, `CONFIG_STMMAC_ETH=y`, `CONFIG_DWMAC_ROCKCHIP=y`, `CONFIG_REALTEK_PHY=y`, `CONFIG_EXT4_FS=y`, and `CONFIG_BLK_DEV_INITRD=y`.
- This is a **candidate seed only**, not yet proven compatible with the selected `unifreq/linux-6.18.y` commit. GCC 15.3.Rel1 is now selected to align with the seed's generation toolchain family.
- Additional static inspection confirms `CONFIG_NET=y`, `CONFIG_PACKET=y`, `CONFIG_INET=y`, `CONFIG_MMC=y`, `CONFIG_MMC_BLOCK=y`, `CONFIG_MMC_SDHCI=y`, `CONFIG_MMC_SDHCI_PLTFM=y`, `CONFIG_MMC_SDHCI_OF_DWCMSHC=y`, `CONFIG_MMC_DW=y`, `CONFIG_MMC_DW_PLTFM=y`, `CONFIG_MMC_DW_ROCKCHIP=y`, `CONFIG_PHYLINK=y`, `CONFIG_PHYLIB=y`, `CONFIG_MDIO_BUS=y`, `CONFIG_OF_MDIO=y`, `CONFIG_SERIAL_8250=y`, `CONFIG_SERIAL_8250_CONSOLE=y`, `CONFIG_PROC_FS=y`, `CONFIG_SYSFS=y`, and `CONFIG_TMPFS=y`. `CONFIG_MDIO=m` is also present; this must be reconciled with the selected source's Kconfig dependency graph during `olddefconfig` and runtime boot strategy.
- Next check: normalize against the exact frozen kernel source using GCC 15.3.Rel1, inspect the complete config diff and confirm the Panther Ethernet/TF dependency chain. If normalization drops a required option or reveals a source/config incompatibility, stop and adjust minimally rather than switching to BSP.

## 5. Build input gates — do not start the full build until all pass

1. **Source identity:** checkout exact commit `2d5847180c2c39d8b4a1b1b73a75a266e24b5ca2`; assert Makefile version is 6.18.67 and repository is the general line.
2. **Config strategy (not constrained by N8-9):** this is a controlled compatibility test, not a production-minimal kernel. N8-9 config is not a constraint or mandatory starting point. Prefer a known-good broad ARM64/Rockchip 6.18 config as the seed, then run `olddefconfig` against the frozen source/toolchain and make only a small, documented set of Panther test-specific adjustments. Do not aggressively strip unrelated drivers; retain broad defaults when they do not undermine test control. Save seed provenance/SHA, config-diff, and final normalized `.config` SHA.
3. **Required options:** verify ARM64/RK3566, initramfs, ext4, MMC/SDHCI/DWCMSHC TF, STMMAC/platform, Rockchip DWMAC, phylink/PHYLIB, MDIO, and Realtek PHY support. Prefer built-in (`=y`) for components required before or during early boot; modules are acceptable for non-early components only if the test initramfs can load them reliably.
4. **DTS:** compile the native Panther X2 DTB from this exact source commit; inspect the resulting DTB's model, GMAC1, MDIO PHY address 0, RGMII, TF controller, and UART2 console properties.
5. **Toolchain/build environment:** pin the container/base image, GCC toolchain digest, build dependencies, action SHAs, and all external artifact identities.
6. **Boot/test payload:** re-verify base SU08G image, U-Boot proper, interactive initramfs, and 3E_DATA tool archive by their recorded hashes. Confirm no automatic DHCP, interface-up, EEE changes, or packet transmission.
7. **Manifest:** record source commit, kernel release, config source/hash, final config hash, DTB/Image/initramfs/U-Boot hashes, build toolchain, rootfs snapshot, image layout, and explicit no-hardware/no-media-write assertions.

If a gate fails, stop at that gate and fix only that input. Do not launch multiple competing builds.

## 6. Single-build and artifact policy

After the above gates are frozen, run one dedicated build/package workflow:
- One general 6.18.67 kernel Image and native Panther X2 DTB build.
- Reuse only checksum-verified common boot/test assets.
- Package one SU08G Etcher-ready compressed raw image.
- Verify GPT, filesystem, boot payload, U-Boot placement/readback, compressed-image integrity, and all SHA-256 values.
- Upload one artifact set with a unique name such as `panther-x2-general-linux-6.18.67-SU08G-Etcher-PREPARE-ONLY`.
- If a job fails, resume/re-run only the failed job or step where supported; do not rebuild successful components unnecessarily.

CI result is PREPARE-ONLY. It is not evidence of hardware boot or Ethernet success. The user separately decides whether to flash SU08G and perform the runtime test.

## 7. Runtime acceptance sequence

After the user authorizes and performs the SU08G test:
1. Capture full UART boot log; confirm kernel release exactly identifies the general 6.18.67 build.
2. Confirm TF data partition is readable and interactive shell is available.
3. Inspect eth0 driver, PHY binding, link state, negotiated speed/duplex, and counters without changing settings.
4. Manually run DHCP; record DORA result and assigned route.
5. Ping gateway and DNS resolver.
6. Run controlled bidirectional TCP and UDP tests with the iMac peer, preserving peer-side packet capture.
7. Record PASS/FAIL/NOT TESTED independently for boot, TF, link, DHCP, gateway, DNS, TCP, UDP, and stability.

A successful PHY link alone is not a successful Ethernet test. Driver/MAC counters alone do not prove physical delivery; peer-side capture and bidirectional traffic are required.

## 8. Current status

**TARGET FROZEN / BUILD INPUT AUDIT IN PROGRESS**

Verified from repository/source metadata:
- General source repository and exact commit identified.
- Source Makefile declares Linux 6.18.67.
- Native Panther X2 DTS exists in that source tree and includes the GMAC1/RGMII/MDIO board description.
- Project has prior 6.18.63 general-kernel and N8-9 Etcher packaging history to reuse selectively.
- A broad 6.18.67 ARM64 config seed has been found; static review confirms the core Ethernet, Realtek PHY, MDIO bus, MMC/SDHCI/DWCMSHC, Rockchip DWC-MMC, ext4, initramfs, serial console, and userspace filesystem options are enabled. GCC 15.3.Rel1 is selected and its asset SHA is recorded.

Not yet verified:
- Compatibility of the inspected Ophub stable 6.18.67 config seed with the selected `unifreq/linux-6.18.y` source.
- Normalized config against the frozen source, complete dependency/config-diff audit, and final config hash.
- DTB compile result and binary property checks.
- Current boot/test artifact hashes and behavior.
- Dedicated workflow syntax and complete input pinning.
- Etcher image build, artifact upload, hardware boot, or physical Ethernet.

No build was launched, no artifact was generated, no device was accessed, and no media was written in this phase.

## 9. Shared interactive environment audit (2026-12-08)

The previously uploaded N8-9 shared artifact was inspected read-only. The following findings apply to the payload bytes actually downloaded, not merely to its manifest:

- The initramfs `/init` mounts procfs, sysfs, and devtmpfs, then searches `/sys/block/mmcblk*/device/name` for the exact MMC product name `SU08G`. It selects partition 2 of that identified card and mounts it at `/mnt/3e`.
- This startup path does not assume a fixed Linux `mmcblkN` number. It does not mount eMMC, bring up eth0, change EEE, run DHCP, ping, ARP, or transmit test frames.
- The 3E entry script bind-mounts /dev, /proc, and /sys into the TF rootfs and starts an ARM64 Bash login shell through the rootfs dynamic loader and chroot. The inspected Debian `/etc/profile`, `/etc/bash.bashrc`, and `/root/.bashrc` contain no automatic network setup commands.
- The declared tools include `ip`, `ethtool`, `dhclient`, `ping`, `tcpdump`, `iperf3`, and `dig`. This audit confirms their paths are declared by the payload; final packaging must still verify each executable exists and is executable.
- The existing helper scripts carry N8-9 labels and are therefore not to be copied unchanged as the new test package's user-facing startup files. Their minimal mechanics may be reused after renaming and updating the scope banner.
- The old packer has a stale TF assertion: it expects `mmc0` to point to an SDHCI node with 8-bit, non-removable properties. The frozen 6.18.67 native Panther DTS instead maps `mmc0=sdhci (eMMC)`, `mmc1=sdmmc0 (TF)`, and `mmc2=sdmmc1 (SDIO)`. The new packer must verify the actual TF node `sdmmc0` and its controller properties, not the old N8-9 assertion.
- The frozen base image contains the two expected labeled partitions `PANTHER_BOOT` and `3E_DATA`; the old packer replaces only those filesystems inside a generated image file. The new packer must retain that image-file-only behavior and must never open a physical block device.

Audit boundary: static payload/script inspection only. No Panther hardware was accessed, no image was flashed, no physical media was written, and no kernel build was run.


## 10. Runtime result update — 6.18.7X test package (2026-12-08)

The earlier sections describe the frozen 6.18.67 source/build target and the pre-runtime audit state. A subsequent user-run hardware session tested a package labeled **6.18.7X**. Do not silently equate this package label with the frozen 6.18.67 source commit until its manifest and hashes are matched.

Observed on Panther X2 / SU08G:
- `ip link set dev eth0 up` succeeded.
- `rk_gmac-dwmac` initialized; RTL8211F PHY bound; RGMII mode configured.
- Link subsequently came up at 1Gbps/Full with RX/TX flow control.
- ISC DHCP Client 4.4.3-P1 ran with a one-shot limit and printed DHCPDISCOVER attempts, but ended with `No DHCPOFFERS received`; no lease was obtained.
- The TF rootfs EXT4 partition was mounted read-only with `ro,noload` to inspect existing DHCP tools. No software was installed and no persistent filesystem was intentionally modified.
- `dhclient-script` emitted a shell arithmetic-expansion compatibility error. This is a separate post-lease configuration issue and does not explain the absence of DHCPOFFER.

Runtime evidence and limitations are recorded in [N9 6.18.7X Ethernet/DHCP report](PANTHER-X2-PROJECT-A-N9-GENERAL-LINUX-6.18.7X-DHCP-FAIL-20261208.md).

**Current runtime result:** link-layer negotiation PASS; DHCP FAIL; address/route, gateway, DNS, TCP/UDP and sustained bidirectional networking NOT VERIFIED.

**Packaging identity remains unverified:** the session did not capture the exact kernel release/build commit, image manifest, workflow Run, Artifact identity, or SHA-256. Therefore the user’s conditional conclusion stands: if the package was correctly assembled, this is evidence that the tested conventional/general Linux 6.18+ package still does not provide working basic network communication on Panther X2. This single sample does not establish that every 6.18+ kernel is broken.

No additional probe or repeated DHCP run is authorized by this record. Any next step should first be a read-only identity/hash audit of the already-used image and existing build artifact; no rebuild or reflash is implied.
