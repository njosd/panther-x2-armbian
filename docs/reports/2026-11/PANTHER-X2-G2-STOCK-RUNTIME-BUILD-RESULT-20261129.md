# Panther X2 Project-A G2 Stock Runtime Build Result — 2026-11-29

## Result

**G2 build-only: PASS. PREPARE-ONLY packaging: not yet run. Hardware access and boot authorization: none.**

- Repository: `njosd/panther-x2-armbian`
- Source revision: `c3c286943b170b829263d9298ede7eba40dc7d49`
- Workflow run: `46228139304`
- Job: `141237704764` — `Build stock RK8xx MFD, RTC and PWRKEY candidate; no probe`
- Job conclusion: `success`
- Artifact: `panther-x2-g2-stock-runtime-candidate-build-only`
- Artifact ID: `15297477384`
- Artifact size: `209875845` bytes
- Artifact ZIP SHA-256: `d35bbb36d0eace96854568d63354c481dd8f5cd6cf280baa150d2aab3d0bdcea`
- Artifact URL: https://github.com/njosd/panther-x2-armbian/actions/runs/46228139304/artifacts/15297477384
- Retention expiry: 2026-12-29

## Input provenance

- R1 workflow run: `45611898629`
- R1 artifact: `b2-1-r1-network-core`, ID `15023630465`
- R1 artifact ZIP SHA-256, verified after download: `80bd2d33d0e85d8fd4c10fdd33a60c159393db3a45ae5f6e95dd0bf490cc656c`
- R1 kernel config SHA-256: `480645537537abdadc9e2e07f404b85c1bc9411232df04ecb284c5270d2af23a`
- R1 DTB SHA-256: `7aa4e8a15469bfdda828dcdaf4f4bfea546df378a0ebb040e0ef6df68585179d`
- Kernel source: `ophub/linux-6.18.y`
- Pinned source commit: `aee4e352a15d636cbc484f56819c6e59474dfd9f`
- R1 compatibility patch SHA-256: `1cc7a7da5f6998c716f65ecd8b8cdabbc8b070447ebab1818237cad1900175ab`
- G2 config fragment SHA-256: `28b20b10866571123243e8c0d4f557db6930624f3c493f0d0473ec9856cb6d1b`

## Build and isolation evidence

The successful job completed all build and candidate-verification steps:

- Linux ARM64 `Image` was produced and identified as a valid little-endian ARM64 kernel image.
- Required built-in objects were present: Rockchip I2C, GPIO, pinctrl, RK8xx core/I2C, RK808 RTC and RK805 PWRKEY.
- Probe symbols were checked in the objects and linked `vmlinux`.
- RK809 DT node status: `okay`.
- GMAC1, MDIO and RTL8211F PHY DT statuses: `disabled`.
- `CONFIG_REGULATOR_RK808`, `CONFIG_RTC_HCTOSYS`, `CONFIG_RTC_SYSTOHC` are not set.
- Manifest explicitly records this as build-only, with no hardware probe or PMIC access.

Selected hashes from the build log:

| Item | SHA-256 |
|---|---|
| kernel config | `2e30ea96a0ad67e6d1ca53c45aafdc1b65cdffe2693bcbe0a9c21f28fee6c9b6` |
| Image | `2f08c095aa85d4572a45934bfe731c4dcba231b777a66124e603a342693f4c7e` |
| vmlinux | `70082022b26d16e35f07066789e3222d35c09b60a8a84491301ee9f58dbacb81` |
| G2 DTB | `b45a35e2d9c783df33fcdfd91ecac702915bd1601a64505d2a4d751ed6e5fbeb` |
| rk8xx-core.o | `ae37b1ae3b36bee6ea5bf36dfc6dfb95dcae05aa276707a3d83931e6bdd71241` |
| rk8xx-i2c.o | `7d0bcdf82e54acfd0b8a7eb2d6e534a492e0e00888e034f1b876082222a82306` |
| rtc-rk808.o | `a8d16eafa4722d47eab30f1749977f31d1efdc5a9b8917798620b2457288d5dc` |
| rk805-pwrkey.o | `ba86eda2cc6548a09127b03a23624b108581059189fde1a7b506ececf5543de3` |

## Non-fatal warnings

- Kconfig emitted redundant/redefined fragment warnings. The reported redefinitions include intentionally enabling `CONFIG_MFD_RK8XX_I2C` and disabling `CONFIG_RTC_HCTOSYS` / `CONFIG_RTC_SYSTOHC` inherited from R1. The final config gates and built-in object/symbol checks passed.
- Incremental kernel cache save reported that another job may be creating the same cache key. This did not fail the build or artifact upload, but cache persistence was not confirmed.
- GitHub Actions reported Node.js 20 deprecation notices for cache/download actions. These did not affect this run.

## Next controlled step

The next step is the existing manual workflow:

`.github/workflows/package-panther-x2-g2-stock-runtime.yml`

Input:
- `g2_run_id=46228139304`

That workflow downloads the immutable G2 build artifact and frozen B1 boot-support artifact, verifies their internal SHA256 inventories and boundaries, then assembles and audits a PREPARE-ONLY image on the GitHub runner. Its `dd` operation writes only into the runner-local image file; the workflow declares no physical hardware access and no physical media writes.

The package workflow must be reviewed after it completes, including the final manifest and image hashes. **Do not write the image to SU08G, touch eMMC, boot the candidate, or authorize PMIC probing as a consequence of this build PASS.** G2-PROBE remains HOLD / NOT AUTHORIZED pending separate review and explicit authorization. PMIC shutdown/suspend lifecycle risks remain mandatory constraints. The external emergency-stop action is now defined as removing the sole DC input (user-confirmed; USB-UART back-power absent). Post-stop PMIC state must be marked UNKNOWN and reviewed before any repeat session.
