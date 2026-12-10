# Panther X2 NA packaging-flow correction — 2026-12-10

Status: **SOURCE CHANGES COMMITTED / FIRST CI ATTEMPT FAILED AT TOOLCHAIN-VERSION OUTPUT / PARSER FIX COMMITTED**

Scope: correct the existing NA default-function workflow in place. No additional workflow was created. No GitHub Actions build was dispatched. No physical TF, eMMC, SN64G or Panther X2 device was accessed or modified.

## 1. Decisions carried into the implementation

- Preserve the existing single NA workflow and one-image output model.
- Keep the target kernel version and exact source commit as workflow inputs.
- Keep the version-default ARM64 defconfig. The only explicit Kconfig adjustment is built-in ext4 support required by the generated root filesystem.
- Build and package the full configured module set. No hardware driver exclusion or hardware-pruning patch is applied.
- If the target-version Panther X2 DTS differs from the known A-version DTS, select either target-version default or A-version DTS through a workflow input. If identical, use the target-version DTS automatically.
- Build a clean Debian ARM64 root filesystem; do not copy or inherit the old test root filesystem.
- Create the GPT, filesystems and raw image from scratch using the already-audited SU08G geometry and boot-chain locations.
- Preserve the known existing boot-chain prerequisite: existing eMMC SPL, TF U-Boot proper at LBA 16384, then TF PANTHER_BOOT partition. The resulting TF image is not a standalone bootloader image.

## 2. Files changed

| File | Change |
|---|---|
| `.github/workflows/build-panther-x2-na.yml` | Parameterized kernel version/commit and DTS choice; exact kernel payload cache restore/save; downloads and verifies only the U-Boot input needed by packaging; no longer uses the frozen test raw image as the image base; one Etcher artifact remains. |
| `scripts/panther-x2-na/build-kernel.sh` | Native ARM64 defconfig retained; ext4 enabled for root mount; full modules and DTBs built and installed; removed the PCIe MHI exclusion patch; DTS comparison/selection and source/config provenance recorded. |
| `scripts/panther-x2-na/pack-image.sh` | Replaced clone-and-overwrite packaging with independent raw image/GPT/filesystem creation; formats new PANTHER_BOOT and PANTHER_ROOT ext4 partitions; installs clean rootfs, kernel, DTB, modules and boot script; verifies U-Boot placement, GPT, labels and filesystems. |
| `scripts/panther-x2-na/rootfs/Dockerfile` | Pins the Debian Bookworm slim OCI image-index digest and uses matching dated Debian main and security snapshots. |

`scripts/panther-x2-na/boot.cmd` remains unchanged. Its existing root label and TF boot-device selection match the newly generated image layout.

## 3. Independently generated image layout

The packer uses the previously audited SU08G target geometry; it does not copy the previous image:

- Raw image size: 7,948,206,080 bytes.
- LBA 64–16383: left empty for the existing eMMC-SPL boot arrangement.
- LBA 16384: verified JP-TvBox U-Boot proper, 2,861 sectors / 1,464,832 bytes.
- PANTHER_BOOT: LBA 32768–1081343, 512 MiB ext4.
- PANTHER_ROOT: starts at LBA 1081344 and extends to the final usable GPT sector, ext4.
- Root boot argument: `root=LABEL=PANTHER_ROOT`.

U-Boot proper SHA-256 remains pinned to:
`a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`.

The eMMC SPL is an existing device prerequisite and is not included in, checked by, or written by this TF image build. The historical SPL hash in older audit records is not represented as a current-device verification.

The partition geometry and boot-chain placement are grounded in the N8-9 static audit report dated 2026-12-07. This implementation reproduces those locations while generating the GPT and both filesystems anew.

## 4. Hardware-support policy

The former NA kernel builder edited `drivers/pci/Makefile` to exclude `drivers/pci/pcie_mhi` and described that as proof the board lacked the corresponding hardware. That exclusion has been removed.

The corrected build does not deliberately remove Wi-Fi, Bluetooth, USB, PCIe, Ethernet, PHY, MMC, or other hardware support. The source tree's native ARM64 defconfig is retained, with ext4 enabled for the root filesystem. The complete configured module set is built, installed and packaged.

If a driver causes a genuine source/build dependency failure (including the previously observed MHI/NSS dependency), the build is expected to stop and expose that failure. It must be investigated as a build/source dependency; it must not be hidden by reclassifying the driver as absent hardware.

## 5. Recovery and artifact behavior

- The workflow still uses the existing shared single-image concurrency group.
- Kernel payload cache identity includes requested version, exact source commit, DTS choice, cross-compiler version, binutils version and the kernel builder script hash.
- The reused kernel source workspace is cleaned with `git clean -fdx` after checking out the exact commit, so generated and untracked state from a prior build cannot leak into a different build.
- Kernel release checks require an exact version boundary (exact version or a version suffix), preventing prefix collisions such as 6.1.19 matching 6.1.193.
- A cache is reused only after manifest identity and payload checksums match.
- A cache miss builds the requested kernel once; a packaging retry can reuse the exact kernel payload.
- The workflow produces exactly one compressed Etcher image plus image/kernel manifests and the U-Boot readback copy.

The old shared artifact is still downloaded as the source container for the verified U-Boot file. Its `base.img.gz` is deliberately ignored and is not used to create the new raw image.

## 6. Validation status and remaining gates

### Source changes committed

- [x] Existing NA workflow updated in place; no parallel workflow added.
- [x] Kernel version and exact source commit parameterized.
- [x] DTS selection added.
- [x] Native defconfig and complete configured module build retained.
- [x] Explicit PCIe MHI exclusion removed.
- [x] Rootfs base image digest pinned; Debian main, updates and security snapshots included.
- [x] Compiler and binutils versions recorded in the kernel manifest and both versions included in the cache key.
- [x] Reused source workspace cleaned between exact-source builds; kernel release identity boundary tightened.
- [x] Kernel build manifest copied into the generated root filesystem at `/etc/panther-x2-build-manifest`.
- [x] Packer no longer clones or mutates the frozen test raw image.
- [x] New GPT and ext4 filesystems created from scratch in the packer.
- [x] Existing boot-chain locations and U-Boot identity retained.

### Not yet validated

- [x] Shell syntax gate passed in workflow run #7 at commit `d6f3699f23239b275cb5f9120ba304359b96f887`.
- [x] Docker ARM64 rootfs build using the pinned base and Debian snapshots passed in workflow run #7.
- [ ] Kernel compile, DTB compile, full modules build and modules_install.
- [ ] Privileged loop-device partition/format/mount packaging on GitHub-hosted runner.
- [ ] Complete Etcher image generation, gzip integrity and image checksums.
- [ ] Hardware boot, TF detection, root mount, Ethernet link and DHCP.

**No build result or hardware success is claimed.** The next safe step is a source/static validation pass, followed by one controlled NA workflow run. The generated artifact must remain PREPARE-ONLY until its contents are reviewed and the user explicitly authorizes a device test.

## 7. CI run #7 result and correction — 2026-12-10

Workflow run #7 (`48541915612`) was executed against commit
`d6f3699f23239b275cb5f9120ba304359b96f887`.

Verified results:
- Input validation and shell syntax passed.
- Build tools installation passed.
- ARM64 rootfs build passed, including checks for systemd, systemd-networkd, wired network configuration and init symlink.
- U-Boot proper download and SHA-256/size verification passed.
- The job then failed at **Record cross-toolchain identity**, before kernel payload cache restore or kernel compilation.

Root cause:
- The workflow parsed `aarch64-linux-gnu-ld --version` with `awk '{print $NF}'` across every output line.
- The final line's last field was `Inc.`, which is not a valid single-line GitHub Actions output value; GitHub rejected it with `Invalid format 'Inc.'`.
- This is a workflow output-parsing defect, not a compiler, kernel-source, DTS, or hardware failure.

Correction committed in:
`604a722a7aea03245ee62c3e6150ca345d70a1ee`

The workflow now extracts only the first version line, validates the result as a dotted numeric version, and then writes the single-line output. No kernel configuration, DTS selection, driver set, rootfs, image layout, or packaging behavior was changed.

Remaining gates: rerun the corrected workflow, then verify kernel compile, full module build/install, image assembly, gzip integrity and checksums. Hardware boot and network behavior remain untested. The corrected workflow has not yet been run.


## 8. CI run #8 result and MHI/NSS dependency correction — 2026-12-10

Workflow run #8 ([48543282591](https://github.com/njosd/panther-x2-armbian/actions/runs/48543282591)) used the corrected toolchain parser at commit
`3adb824910fd30ab01f2e7d4d0dad6b31a63ac03`.

Verified results:
- Toolchain identity parsing passed.
- The exact-source kernel payload cache had no reusable payload; the requested kernel build started.
- Native ARM64 defconfig completed.
- The build compiled the vendor `pcie_mhi` module, including `devices/mhi_netdev_quectel.o`.
- MODPOST failed because `pcie_mhi.ko` referenced undefined `rmnet_nss_callbacks`.
- Image assembly and artifact upload were skipped; no Etcher image was produced.

Root cause confirmed from source:
- The exact 6.1.193 source commit's ARM64 defconfig enables `CONFIG_ARCH_QCOM=y` and `CONFIG_PINCTRL_IPQ8074=y`.
- `mhi_netdev_quectel.c` treated Qualcomm IPQ pinctrl selections as proof that the external QSDK `rmnet-nss` provider existed, and consequently defined `CONFIG_QCA_NSS_DRV` itself.
- The callback is declared as an external symbol and the kernel source contains no provider implementation. The vendor source comments identify the provider as an out-of-tree QSDK component.
- This is an invalid coupling between SoC pinctrl configuration and optional vendor NSS integration. It is not evidence that Panther X2 lacks PCIe/MHI hardware.

Correction committed:
- Added `scripts/panther-x2-na/patches/0001-pcie-mhi-make-qca-nss-integration-explicit.patch`.
- The patch retains the MHI driver and its normal network-device path, but makes QCA NSS integration opt-in through an externally supplied `CONFIG_QCA_NSS_DRV`; it no longer infers NSS availability from IPQ pinctrl symbols.
- Updated `build-kernel.sh` to apply and verify the patch against the exact kernel source, record its SHA-256 in the kernel manifest, and save relevant Qualcomm platform config selections to the build log.
- This does not remove the MHI driver or prune a hardware driver. It disables only an optional integration whose provider is absent from this source build.

### Current validation gates
- [x] Toolchain identity parser passed in run #8.
- [x] Exact kernel source checkout and native ARM64 defconfig completed in run #8.
- [x] Root cause identified from the exact source and defconfig.
- [x] Explicit NSS opt-in patch and reproducible application step committed.
- [ ] Verify patch application and compile/MODPOST with the corrected source build.
- [ ] Full modules_install and image assembly.
- [ ] Etcher image integrity and manifest review.
- [ ] Hardware boot and network validation remain untested.

Run #8 did not produce an image. The new source patch has not yet been exercised by CI. Hardware support remains unpruned; no device write or hardware test is authorized by this correction.


Follow-up consistency update: the single existing workflow's kernel payload cache key now hashes both
`build-kernel.sh` and all NA patch files. This prevents a source-patch change from reusing a payload built with a different patch set.
