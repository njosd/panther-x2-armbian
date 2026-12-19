# NB #44 Follow-up NPU Implementation Archive

Status: ARCHIVED / DEPRECATED (2026-12-19).

This directory preserves NPU-related scripts and tests accumulated in the NB #44 follow-up experiments. These files are historical source material only; they are not the NB #44 successful base-system build implementation and are not inputs to NC.

## Why archived

- NB #44 was the completed Linux 6.1.194 base-system baseline.
- The NPU package/extension work that followed NB #44 was exploratory and had multiple failed or incomplete attempts.
- The older scripts/panther-x2-npu/ implementation was superseded by the independent NC implementation.
- Some old package callback/full-extension tests depended on NB #44 6.1.194 headers or artifacts. They must not be copied into NC as compatibility requirements or ABI evidence.

## Contents

- scripts/panther-x2-nb/: NPU extension, package builder, and Debian control files from the NB follow-up experiments.
- scripts/panther-x2-npu/: earlier duplicated/branched Armbian/NPU candidate implementation.
- tests/panther-x2-nb/: NPU package, extension, cache, and RootFS experiments associated with the NB follow-up work.

## Workflow history

The complete NB #44 baseline and post-#44 workflow run disposition, including Run IDs, commit identities, failed/cancelled stages, and Artifact IDs/expiry checks, is recorded in [NB-44-FOLLOWUP-RUN-LEDGER-20261219.md](NB-44-FOLLOWUP-RUN-LEDGER-20261219.md).

## Current replacement

The active NC system integration lives only in scripts/panther-x2-nc/ and tests/panther-x2-nc/. It uses independent 6.1.195 inputs, system-owned Panther X2 DTS files, its own provenance/cache identity, and the current Armbian-native Stage A / Stage B packaging hooks.

Do not revive these archived files as NC dependencies. Useful technical findings may be independently revalidated and reimplemented in NC, but old Run IDs, Artifacts, 6.1.194 headers, Module.symvers, cache entries, and failed-run code are not inherited.
