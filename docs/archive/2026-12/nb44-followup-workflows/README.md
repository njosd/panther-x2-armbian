# NB #44 Follow-up Workflow Archive

Status: ARCHIVED / DEPRECATED (2026-12-19)

These workflow definitions were follow-up experiments around the completed NB #44 Linux 6.1.194 baseline. They are preserved for historical audit only and are not part of the current NC build, do not define NC inputs, and must not be reactivated as a prerequisite or parent pipeline.

- `package-panther-x2-npu-tf-image.yml`: assembled a 6.1.194 NPU TF image by downloading the NB #44 base image and several separately generated artifacts. This is the old split-artifact experiment; NC now builds independently from its pinned source inputs.
- `test-rknpu-nb-6.1.194.yml`: old NB-specific 6.1.194 real-config/modpost experiment.
- `test-rknpu-pr3-l2-6.1.194.yml`: old RKNPU PR #3 L2 test tied to the NB #44 6.1.194 headers Artifact and an earlier driver commit. It is not ABI evidence for NC 6.1.195.
- `validate-panther-x2-npu-6.1.195-kernel-module-only.yml`: default-branch registration stub pointing to a superseded workflow branch; no longer a supported entry point.
- `validate-panther-real-kernel-source-snapshot.yml`: research-only S1/S2 source snapshot experiment pinned to the NB #44 6.1.194 kernel commit; its technique may inform future NC recovery work, but the NB #44 source snapshot is not an NC input.

## Preservation rules

- The original YAML is retained verbatim here for provenance.
- The active workflow files were removed from `.github/workflows/` so they cannot be accidentally dispatched or triggered.
- Git history retains the original paths and commits.
- No NB #44 success evidence is deleted.
- No archived Run, Artifact, cache, Kernel config, headers, Module.symvers, or NPU package is imported into NC.
- NC remains an independent Armbian-native workflow with its own scripts, tests, fixed source pins, and final image provenance.


## Run inventory

Complete GitHub Actions run-number / Run ID / branch / conclusion / commit inventory for the archived follow-up families is in `NB-44-FOLLOWUP-RUN-INVENTORY.md`.

The inventory includes:
- NB base build workflow runs #1–83 (83 total records; #44 is the accepted baseline and #45–83 are follow-up attempts);
- NB NPU RootFS workflow runs #1–57 (57);
- NB 6.1.194 RKNPU module/L2 workflow runs #1–188 (188);
- PR #3 L2 workflow runs #1–2;
- legacy NPU TF image packaging runs #1–16;
- superseded 6.1.195 module-only workflow runs #1–4;
- kernel-source snapshot validation run #1.

The NB #44 success baseline and its image/DEB/audit Artifact IDs are called out separately. Later successful NB artifacts remain historical NB outputs only; failed/cancelled experiments are not NC dependencies and must not be rerun to reconstruct an NC build input.


## Historical patch/config references retained in place

- `config/panther-x2-6.1.194.config`
- `patches/rknpu/0001-*.patch` through `0004-*.patch`
- `scripts/rknpu/apply-nb-6.1-gem-compat.py`

These files remain at their original paths because the historical NB #44 / 6.1.194 audit reports cite them. Their directories now contain README notices marking them HISTORICAL / DEPRECATED for active builds. They are not referenced by the current NB base-system workflow or NC 6.1.195 workflow and must not be copied into NC. Relocation requires updating the historical report references in the same reviewed change.
