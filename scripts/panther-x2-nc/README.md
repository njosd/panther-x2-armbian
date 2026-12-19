# NC system integration scripts

This directory contains the independent Panther X2 NC Armbian build and NPU system-integration implementation.

- Fixed NC inputs are declared by the NC workflow and extension.
- Kernel, Framework, NPU driver, and board DTS identities are recorded in the NC artifact identity/provenance.
- NC does not call scripts/panther-x2-nb/ or scripts/panther-x2-npu/.
- Stable helpers shared with NB live under scripts/common/ and have explicit input/output contracts.
- Do not copy NB #44 outputs, caches, 6.1.194 headers, Module.symvers, or failed-run artifacts into this directory.
- The NPU driver source remains pinned to the separate rknpu-module repository; Panther X2 board DTS source is owned by config/armbian/dts/panther-x2/.
