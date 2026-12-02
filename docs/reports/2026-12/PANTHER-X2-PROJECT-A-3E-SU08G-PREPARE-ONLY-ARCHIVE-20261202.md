# Panther X2 Project-A 3E SU08G PREPARE-ONLY Package Archive — 2026-12-02

## Status

**BUILD / PACKAGE: PASS. PREPARE-ONLY. HARDWARE ACCEPTANCE: NOT PERFORMED.**

This record freezes the exact 3E package produced by GitHub Actions. It does not authorize or record a physical-media write, Panther X2 boot, eMMC access, or network/active diagnostics.

## GitHub Actions provenance

- Repository: `njosd/panther-x2-armbian`
- Workflow run: [46791955429](https://github.com/njosd/panther-x2-armbian/actions/runs/46791955429)
- Run head branch: `project-a-3e-test-package`
- Run head commit: `679395fa76e1c3ed3b1fb53ebbf6c10f183a0241`
- Job: `143156687368` — Build offline ARM64 tools and PREPARE-ONLY SU08G image
- Job conclusion: `success`
- Artifact: `panther-x2-project-a-3e-SU08G-PREPARE-ONLY`
- Artifact ID: `15562980122`
- Artifact size: `77,493,611` bytes
- Artifact digest (ZIP SHA-256): `21a4f0cc5285dea2045caba1258c976d71eff08f98599f9df2964d68640e0b16`
- Artifact created: `2026-12-02T02:07:55Z`
- Actions artifact expiry reported by GitHub: `2027-01-01T02:07:52Z`

The job's substantive steps all completed successfully, including frozen G6-A baseline retrieval and verification, ARM64 offline tool environment, two-partition SU08G image creation, filesystem/payload/capacity checks, manifest/checksum generation, and artifact upload.

## Downloaded ZIP verification

The artifact ZIP was downloaded and inspected. Its local byte count and SHA-256 matched GitHub's artifact metadata exactly.

ZIP contents (10 files):

| File | Bytes |
|---|---:|
| `3E-TF-IMAGE-MANIFEST.txt` | 899 |
| `CAPACITY-REPORT.txt` | 42 |
| `JP-TvBox-u-boot.itb` | 1,464,832 |
| `SHA256SUMS` | 824 |
| `boot-fsck.txt` | 296 |
| `data-fsck-final.txt` | 296 |
| `data-fsck.txt` | 296 |
| `panther-x2-project-a-3e-SU08G-PREPARE-ONLY.img.gz` | 111,664,150 |
| `tf-image-gzip-sha256.txt` | 128 |
| `tf-image-raw-sha256.txt` | 125 |

## Frozen checksums

| Object | SHA-256 |
|---|---|
| Artifact ZIP | `21a4f0cc5285dea2045caba1258c976d71eff08f98599f9df2964d68640e0b16` |
| Compressed raw image (.img.gz) | `ef2b2445d56cb727f71640b0c56fc366ebd3782d4f61931a2bb7188e4101660c` |
| Expanded raw image (.img) | `b5ffb32afa3afe9d6de52c36ea62cb4fda1ca592532500ad84e44f40e8a1054f` |
| Embedded JP-TvBox U-Boot | `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce` |

The ZIP's internal `SHA256SUMS` was inspected and includes checksums for all ten package members. The manifest records `status=PASS_PREPARE_ONLY`, Linux `6.18.63`, source commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`, Debian Bookworm snapshot `20261201T000000Z`, two ext4 partitions (`PANTHER_BOOT` and `3E_DATA`), and `6,562,496,512` bytes available in the data partition.

## Explicit safety boundary

The embedded manifest states:

- `physical_media_writes=none`
- `hardware_access=none`
- `hardware_boot=not_performed`
- `eMMC_access=none`

Accordingly, the following remain **NOT DONE**:

- No write to SU08G or SN64G.
- No Panther X2 boot for this 3E package.
- No eMMC access or modification.
- No network test or active hardware diagnosis.
- No claim of runtime, boot, or network acceptance.

## Retention and archival note

The exact ZIP was independently downloaded and checksum-verified during this archival review. GitHub currently retains the Actions artifact until the expiry timestamp above. The repository record preserves provenance, file inventory, manifest facts, and all relevant hashes; it does **not** pretend that the binary ZIP itself has been committed to Git history. The Actions artifact should be downloaded to durable user-controlled storage before expiry if long-term binary retention is required.

## Freeze declaration

This report freezes the 3E package identity by its Actions run, artifact ID, ZIP digest, compressed-image digest, and raw-image digest. Do not rebuild or silently replace this package under the same identity. Any later package must receive a new run/artifact identity and a separate review.

**Final classification: PREPARE-ONLY PACKAGE FROZEN; SU08G PHYSICAL ACCEPTANCE PENDING SEPARATE AUTHORIZATION.**
