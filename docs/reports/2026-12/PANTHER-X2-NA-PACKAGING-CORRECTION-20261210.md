# Panther X2 NA — return to the native Armbian image pipeline

Date: 2026-12-11  
Status: source changes prepared on branch `na/armbian-native-image-flow`; no workflow dispatched and no hardware touched.

## Decision

Use the complete image produced by the pinned Armbian Build Framework as the image base. Do not export its rootfs, create a second GPT, format replacement filesystems, or copy a separately assembled rootfs into a new image.

The final system must retain Armbian's own userspace, package selection, accounts, first-login/first-run behavior, networking, services, fstab, hostname and filesystem-resize behavior. Panther-specific changes are limited to the kernel/DTB/modules and the boot script/U-Boot placement needed by the existing Panther X2 boot chain. The boot script is based on Armbian's pinned rk35xx script, with only the absent initramfs load removed and a Panther DTB fallback added.

## Evidence from Armbian commit and run 48678900594

- Armbian commit: `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
- The full `./compile.sh build` completed and generated `Armbian-unofficial_26.11.0-trunk_Panther-x2_noble_current_generic.img` (about 2.41 GiB).
- The image partition table in the build log shows one root partition beginning at LBA 32768.
- Armbian formatted that partition as ext4 and generated the root `/etc/fstab` entry from its UUID.
- The image stores `/boot` inside that same root partition.
- Armbian's own `armbian-resize-filesystem.service` expands the last root partition and filesystem on first boot when the target card is larger.
- The known U-Boot proper location is LBA 16384, before the Armbian root partition. The existing eMMC SPL remains a device prerequisite and is not included in this TF image.

The previous failure occurred after Armbian had completed its image. It was caused by our separate rootfs-export/check path, not by the native Armbian image build.

## New image flow

1. Run the pinned Armbian `./compile.sh build` with the Panther X2 board identity, Noble ARM64 standard CLI profile, and Armbian's native ext4 image creation.
2. Keep `KERNELSOURCE=none` and `BOOTCONFIG=none` so Armbian does not build a second kernel or bootloader.
3. Build the requested kernel source commit and Panther X2 DTB separately.
4. Preserve the native ARM64 defconfig and enable built-in `CONFIG_EXT4_FS=y`, because the native Armbian root partition is ext4. Assert that MMC-DW/Rockchip, MMC block, GPT parsing and devtmpfs remain built-in; these static checks ensure the kernel can mount the TF root directly without an initramfs. No TF boot or DHCP runtime test is part of the workflow.
5. Write the already verified U-Boot proper to LBA 16384.
6. Mount the Armbian image's existing root partition and replace only `/boot/Image`, the Panther X2 DTB, `/boot/boot.cmd`/`boot.scr`, and the matching `/lib/modules/<kernel-release>` tree.
7. Keep Armbian's `/etc/fstab` unchanged. The adapted upstream rk35xx boot script prefers the partition PARTUUID discovered by U-Boot (as Armbian's own script does), falls back to the filesystem UUID from Armbian's unchanged `/etc/fstab` if PARTUUID lookup is unavailable, and imports `/boot/armbianEnv.txt` for supported boot parameters. Do not rewrite fstab, hostname, package lists, services or other userspace files.
8. Compress the adapted native image into one Etcher artifact. Keep build provenance outside the image.

## Removed from the active flow

- The Panther rootfs export Armbian extension.
- The separate rootfs export/build script and its first-login marker checks.
- The custom GPT/filesystem/rootfs recreation path.
- In-image Panther build manifests and package inventories.
- Manual hostname, hosts and fstab rewriting.
- Special APT cache isolation.

## Retained

- The single NA workflow and its concurrency guard.
- Exact kernel version/commit and DTS selection.
- Armbian rootfs cache reuse.
- Exact kernel payload cache reuse.
- Panther X2 board identity, UART and DTB selection.
- The verified existing U-Boot proper input.
- External build records alongside the Etcher image.
- The existing narrow MHI/NSS source guard patch: it prevents a vendor driver from inferring an unavailable out-of-tree QSDK callback from generic Qualcomm pinctrl selections. It adds no userspace package or service; it remains a documented kernel-source deviation.

## Driver pruning status

No broad driver or userspace-package pruning is applied in this revision. The build retains the upstream ARM64 defconfig apart from the required built-in ext4 option. Additional pruning will be limited to hardware support proven absent from Panther X2; it will not be used as a general image-minimization exercise.

## Validation status

- [x] Static Armbian source/log evidence supports using the native image as the base.
- [x] The native image's root partition and ext4 filesystem are identified.
- [x] The U-Boot LBA does not overlap the Armbian root partition.
- [ ] Shell syntax and workflow YAML validation on the revised branch.
- [ ] One controlled GitHub Actions build.
- [ ] Kernel compile, module install and image adaptation.
- [ ] Etcher image review.
- [ ] Hardware validation remains a separate user-authorized step; no automatic TF/DHCP test is added.

No workflow has been dispatched. No Panther X2 device, TF card, eMMC or running service has been accessed or modified.
