# Panther X2 Project A — G4-P0 PREPARE-ONLY artifact offline review

Date: 2026-11-29

## 1. Scope and decision

Reviewed the exact GitHub Actions artifact from run **46260215060**, job **141337931337**, workflow `.github/workflows/package-panther-x2-g4-p0-runtime.yml`, run commit `3f8e820fc75a51db4abbfb7ffaa3a11e6a2c82f8`.

**Decision: offline package integrity and structural checks PASS; physical TF write and hardware boot remain NOT AUTHORIZED.**

This review downloaded the exact artifact ZIP from GitHub, verified its SHA-256 against GitHub's artifact metadata, extracted its contents, checked every entry in the internal SHA256SUMS, inspected the runtime scripts/manifests/initramfs, decompressed the image to verify its size and GPT geometry, and independently hashed the raw U-Boot proper bytes at the declared offset.

## 2. Artifact identity and provenance

- Workflow run: `46260215060` (run number 3), conclusion success.
- Job: `141337931337`.
- Artifact: `panther-x2-project-a-g4-p0-runtime-PREPARE-ONLY`.
- Artifact ID: `15309568796`.
- GitHub-reported ZIP size: `26,370,670` bytes.
- GitHub artifact digest: `sha256:aafcd0f5d418fed18b791846d60eac8fb14eaab42c1482d498d82bfe6a54a58d`.
- Independently downloaded ZIP SHA-256: `aafcd0f5d418fed18b791846d60eac8fb14eaab42c1482d498d82bfe6a54a58d` — MATCH.
- Artifact expiry shown by GitHub: 2026-12-29.
- G4-P0 build input run: `46257195677`.
- G4-P0 build artifact: `panther-x2-g4-p0-iodomain-binding-only-build`.
- Frozen B1 support run: `45328201244`; artifact ID `14890817693`.

## 3. Package contents and internal hashes

The ZIP contains 20 files, including:
- runner-produced compressed full TF image;
- `boot/Image`, `boot/uInitrd`, `boot/boot.scr`, Panther X2 DTB;
- source `boot.cmd`, `init`, static BusyBox, JP-TvBox U-Boot proper;
- kernel config, build/runtime manifests, TF file hash inventory and SHA256SUMS.

All 15 entries listed in `output/SHA256SUMS` passed `sha256sum --check`. The ZIP digest matches GitHub's API digest. The G4-P0 Image, DTB, config, BusyBox and U-Boot hashes match the values recorded in FROZEN-INPUTS/RUNTIME-MANIFEST and the upstream build artifact contract.

Key values:
- Linux Image SHA-256: `92b4321d4e2a5ec6d8461a07b78209de3e0d4de9873fda900baa5e68bff1ca9e`.
- DTB SHA-256: `c967aff4bb99748828fdf083a8e1701b915966e47c6828375399bef5e0048ff8`.
- kernel.config SHA-256: `c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`.
- BusyBox SHA-256: `2d77cb64f5ab5ca33efae040083abe31912ab02677dd21c1b79ade6ed0e98b15`.
- JP-TvBox U-Boot proper SHA-256: `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`.
- initramfs cpio.gz SHA-256: `24ec18605a77944c5b17953a213c03c2802f23923768378b441ec2d62f4f51c0`.
- compressed TF image SHA-256: `592d3a8cbc5a933fe506bd701dbf595236e4fa553d1107ce1cea9ca8429e5437`.
- raw TF image SHA-256, as recorded in the package manifest: `6745a8f2e48919dd6649e1a1bf8a792515094df408376a56f4225b2f050cbd57`.

**Correction to the preceding chat response:** the raw image SHA-256 previously transcribed there was incorrect. The authoritative value is the 64-hex value above, independently confirmed against `tf-image-sha256.txt` and `RUNTIME-MANIFEST.txt`. The compressed image SHA-256 was correctly transcribed.

## 4. Image structure and U-Boot placement

The compressed Zstandard frame reports decompressed size **7,948,206,080 bytes**, matching the frozen SU08G capacity (15,523,840 sectors × 512 bytes).

After decompression, independent raw-image inspection confirmed:
- GPT signature `EFI PART`.
- Primary GPT current LBA 1; backup GPT LBA 15,523,839.
- First/last usable LBAs: 34 / 15,523,806.
- Partition entry array: 128 entries × 128 bytes.
- Partition 1: start LBA 32,768; end LBA 15,523,806.
- Partition name: `PANTHER_BOOT`.
- Partition-array CRC computed independently: `0xf9cd1023`, matching the GPT header field.
- JP-TvBox U-Boot proper starts at raw LBA 16,384 (8 MiB); bytes read back from that offset hash to the frozen U-Boot SHA-256.

This verifies the primary GPT fields, partition table CRC, declared partition geometry and U-Boot raw-area payload. It does not independently verify the backup GPT header CRC or mount the ext4 filesystem in this review environment; the Actions job log records its own read-only mount/file/hash verification and ext4 `e2fsck -fn` check.

## 5. Boot/runtime payload review

- `uInitrd` is a U-Boot legacy AArch64 gzip RAMDisk image; `mkimage -l` reports 495,840-byte payload.
- `boot.scr` is a U-Boot ARM script image; `mkimage -l` reports a 1,502-byte script payload.
- Initramfs listing contains static AArch64 BusyBox, `/init`, and only the expected small applet symlinks. Kernel config has `CONFIG_DEVTMPFS=y`, `CONFIG_DEVTMPFS_MOUNT=y`, `CONFIG_PROC_FS=y`, `CONFIG_SYSFS=y`, `CONFIG_BLK_DEV_INITRD=y`, `CONFIG_RD_GZIP=y`, and `CONFIG_SERIAL_8250_CONSOLE=y`.
- `boot.cmd` preserves the declared existing chain: eMMC SPL → TF JP-TvBox U-Boot proper → TF Image/uInitrd/DTB → RAM initramfs. It loads from TF `mmc 1:1`, uses the frozen addresses, does not save U-Boot environment, and has no automatic fallback/reset path.
- `/init` mounts procfs and sysfs only, reports model/command line/IO-domain node/PMUGRF syscon/platform devices/driver/mounts/dmesg, then enters an interactive shell. It does not mount persistent filesystems, access block-device write interfaces, read PMUGRF selector registers, or issue PMIC/regulator control operations.
- The init script explicitly discloses inherited RK809 MFD/IRQ/RTC/PWRKEY/regulator probe side effects and PMIC register writes. Therefore this is not a read-only hardware session even though the user-space observation script is passive.
- G4-P0 design remains: IO-domain node enabled, all nine supply properties absent; PMUGRF MMIO mapping/regmap creation expected; no selector transactions by the IO-domain driver expected. This remains a source/design conclusion, not runtime evidence.
- GMAC1/MDIO/PHY remain disabled. No Ethernet TX or ABCD test is part of this package.

## 6. Remaining limitations and admission status

The offline review establishes package identity, hash integrity, primary GPT layout, U-Boot placement and static payload boundaries. It does **not** establish:
- physical SU08G write success or media identity;
- successful Panther X2 boot using this exact artifact;
- runtime IO-domain platform device/driver binding;
- absence of all system-wide PMUGRF accesses;
- electrical rail state or PMIC state after boot;
- GMAC/TX functionality.

The package is now eligible for the next admission-review step, not for automatic flashing. Before any hardware session, separately confirm the physical target is SU08G only, SN64G/eMMC are untouched, UART capture is ready, the sole-DC/no-USB-UART-backpower stop topology is still valid, and obtain a new explicit authorization naming this exact artifact and one G4-P0 session.

**Disposition:**
- G4-P0 build-only: PASS.
- PREPARE-ONLY packaging workflow: PASS.
- Artifact ZIP and internal hashes: PASS.
- Primary GPT / partition geometry / U-Boot placement: PASS.
- Static boot/initramfs review: PASS.
- Physical TF write: NOT PERFORMED.
- Panther hardware boot/runtime: NOT AUTHORIZED / NOT PERFORMED.
- G4-P full nine-supply mapping: NO-GO.
- GMAC1/MDIO/PHY and ABCD: out of scope for G4-P0.
