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
