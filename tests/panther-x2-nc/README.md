# NC regression tests

This directory contains tests for the independent NC build and system-integration path.

Coverage includes:
- 6.1.195 kernel source resolution and input validation;
- NPU extension staging and exact board-DTS SHA256 identity;
- NC artifact identity persistence, cache recovery, package mapping and RootFS installation hooks;
- Armbian native workflow safety, shell/YAML syntax, and repository-boundary checks.

These tests must not depend on NB #44 Run IDs, 6.1.194 headers/Module.symvers, NB Artifact IDs, or NB follow-up failed-run artifacts. Any test that requires those historical materials belongs in the NB archive, not here.

The package-callback/full-extension harnesses that consumed NB #44 6.1.194 materials were deliberately left in the historical NB test collection and are not NC regression inputs.
