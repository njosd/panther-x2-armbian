# Panther X2 Project-A G2 PREPARE-ONLY Packaging Result — 2026-11-29

## Result

**PREPARE-ONLY packaging: PASS. Physical media write: none. Hardware boot/probe authorization: not granted.**

- Repository: `njosd/panther-x2-armbian`
- Packaging workflow run: `46230663621`
- Job: `141245499017` — `Assemble and audit stock RK809 G2 RAM runtime (no hardware access)`
- Job conclusion: `success`
- Packaging status emitted by workflow: `PASS_PREPARE_ONLY`
- Artifact: `panther-x2-project-a-g2-stock-runtime-PREPARE-ONLY`
- Artifact ID: `15297363674`
- Artifact size: `224078192` bytes
- Artifact ZIP SHA-256: `62dead5d3f394e8ea3b56885baff2de32f07e5011a67c0a8263361138296f87a`
- Artifact URL: https://github.com/njosd/panther-x2-armbian/actions/runs/46230663621/artifacts/15297363674
- Retention expiry: 2026-12-29
- Workflow source revision: `8282f0a4edb30c7cac98beda445f202903a45b5a`

## Image inventory

- Uncompressed image: `panther-x2-project-a-g2-stock-runtime-PREPARE-ONLY.img`
- Exact image capacity: `7948206080` bytes
- Sector size: `512` bytes
- Total sectors: `15523840`
- Uncompressed image SHA-256: `ef4e6240a626beb8b40d9a971c162e52c50a604775737f4588e485acbb6a4415`
- Compressed image: `panther-x2-project-a-g2-stock-runtime-PREPARE-ONLY.img.zst`
- Compressed image SHA-256: `3f688313d700ca5294e1df7f94c43b97b586fc0ec2677dbfddf71ce8ab2ed187`
- zstd integrity test: passed; decompressed size reported as 7,948,206,080 bytes.

## Frozen inputs and payload hashes

- G2 Image SHA-256: `2f08c095aa85d4572a45934bfe731c4dcba231b777a66124e603a342693f4c7e`
- G2 config SHA-256: `2e30ea96a0ad67e6d1ca53c45aafdc1b65cdffe2693bcbe0a9c21f28fee6c9b6`
- G2 DTB SHA-256: `b45a35e2d9c783df33fcdfd91ecac702915bd1601a64505d2a4d751ed6e5fbeb`
- Frozen B1 artifact ID: `14890817693`
- B1 artifact SHA-256: `9274e557ea5b62b6c2fc086d5aa3fd9a502215ff0070870ae36a9d6dfcfd4b9c`
- Static BusyBox 1.37.0 SHA-256: `2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`
- BusyBox config SHA-256: `d83e928e5ffaf33e58acd7c106e730d23d745e7b1237759d4868aa18037302d6`
- initramfs cpio.gz SHA-256: `00c8f390a671176dd26d4649141b065589fa133edff72db52082fe9cf6509ed6`
- uInitrd SHA-256: `d1a9a14235ebe62d39552065c0be1001f3cab44a133308a74f5cdb988b969581`
- boot.scr SHA-256: `7b1a60101653719ea1cec406485ddd3c7f6c111ca530362c81c1b8064fe15169`
- JP-TvBox U-Boot proper SHA-256: `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`

## Packaging checks observed in the successful job

1. Downloaded frozen G2 kernel and B1 boot-support artifacts; downloaded frozen B1 BusyBox and JP-TvBox U-Boot proper.
2. Verified immutable inputs, config and DTB boundaries.
3. Built RAM initramfs with frozen static BusyBox.
4. Generated U-Boot script and image on the GitHub runner.
5. Created GPT image with exact SU08G geometry:
   - PANTHER_BOOT starts at LBA 32768.
   - PANTHER_BOOT ends at LBA 15523806.
   - Backup GPT header is at final LBA 15523839.
6. Wrote JP-TvBox U-Boot proper into the runner-local image at raw LBA 16384 (8 MiB offset), then verified its readback SHA-256.
7. Mounted the image partition read-only for final verification; checked Image, uInitrd, boot.scr, boot.cmd, TEST-INFO and DTB presence; rechecked G2 Image/DTB/uInitrd hashes; generated file inventory.
8. Ran `sgdisk -v`, `zstd -t`, and full artifact `SHA256SUMS` verification; all passed.
9. Uploaded the PREPARE-ONLY artifact. Workflow explicitly recorded `physical_media_writes=none`.

## Geometry note

`sgdisk` emitted a caution that the partition end is not aligned to a 2048-sector boundary. It also reported **no GPT problems** and 32,734 free sectors (about 16 MiB) within the partition. The chosen last usable LBA is `15523806`, leaving the final 33 sectors for the backup GPT structures. This is a layout/alignment caution, not a reported GPT integrity failure; preserve this note for any later image-layout review rather than silently changing the frozen geometry.

## Runtime and safety boundary

The runtime manifest records:

- RK809 MFD, RTC and PWRKEY built-in; RK809 DT node `okay`.
- Booting this image will execute PMIC probe and PMIC register writes.
- GMAC1, MDIO and RTL8211F disabled; physical Ethernet TX not performed.
- Network core and AF_PACKET enabled, but no physical network device expected.
- BLOCK/MMC/USB host support remains enabled from frozen B1/R1; TF/eMMC and USB host can enumerate.
- RAM initramfs; `/init` does not mount persistent filesystems.
- Boot chain: existing eMMC SPL -> TF JP-TvBox U-Boot proper -> TF Image/uInitrd/DTB -> RAM initramfs.
- Image has not been written to physical TF/eMMC and is not authorized for boot.

**G2-PROBE remains HOLD / NOT AUTHORIZED.** Do not write this image to SU08G, do not touch eMMC, and do not boot it yet. The known RK8xx shutdown/suspend register-write lifecycle and the external stop action is defined as removal of the sole DC input (user-confirmed); post-stop PMIC state/recovery remains a separate review item. Explicit authorization is still required before any physical write or boot.
