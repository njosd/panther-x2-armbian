# Panther X2 RKNPU A2b CI Build Result — 2026-12-16

## Result

A2b candidate patch `0009-a2b-minimal-terminal-ownership.patch` was applied to the A2a-synthesized RKNPU source and passed the NB 6.1.194 ARM64 kernel/module CI build with strict modpost.

- Workflow run: [49812833603](https://github.com/njosd/panther-x2-armbian/actions/runs/49812833603)
- Branch: `work/rknpu-a2b-ci-20261216`
- Workflow commit: `f4edc62f8de2b0b06c6e5d870c3b31b9e3611d23`
- Run conclusion: `success`
- Kernel release/vermagic: `6.1.194-legacy-rockchip64 SMP preempt mod_unload aarch64`

## Verified in this run

1. A2a patches/source transformations applied successfully.
2. A2b patch decompression and SHA-256 verification passed; the decompressed patch matched:
   `2f81af8ebe79216772a81b409b596c259570783fa051167c7bf406a39668ba45`.
3. A2b patch applied cleanly to the synthesized driver source.
4. A2b lifecycle inventory step completed successfully.
5. The reusable NB 6.1.194 kernel build tree was restored and validated.
6. Exact NB kernel configuration was applied and the kernel build completed.
7. RKNPU source objects compiled, linked, and passed MODPOST.
8. The workflow's strict undefined-symbol/error check found no matching modpost undefined-symbol or error entries.
9. The resulting `rknpu.ko` exists and has the expected kernel vermagic.

## Build artifacts

Primary artifact: `rknpu-nb-6.1.194-real-config-modpost` (artifact ID `17009734467`).

- Artifact ZIP SHA-256: `540ac38d47b95c28be6eb53c55d13265b6a0a912e851e4fe6c86a0f4d19e8fce`
- `rknpu/rknpu.ko` SHA-256: `8b07c8378f7dc8b97f4931246398d0720b1e18a06721e00d8f04547962795c82`
- `rknpu-nb-6.1.194-build.log` SHA-256: `53aef908f8ecc44108053bc116a06c01aeba1575a951d8722b06559385e1d191`
- `kernel/Module.symvers` SHA-256: `4b669b067ccedc2108ac78990fed7db3f7a6d3332c23143b600a21f482014cb1`

The exact-source artifact is ID `17004739744`; its `rknpu_job.c` and `rknpu_reset.c` hashes are `f40bacb235aa544bce2ecd81bb59566a3736b604c44005d13e67f8596085e08c` and `469f93a28b2a4619cffa4a5c392e015b7711e1e87b4cce71a3a329a9b949f769`, respectively. These match the source hashes recorded in the synthesized-source snapshot. Some workflow step/artifact labels still say “A2a”; the source was exported after A2b application, so the content is A2b despite the stale labels.

## What this does not prove

- It is a compile/modpost result, not runtime validation on Panther X2.
- It does not prove IRQ/abort races, timeout recovery, IOMMU lifetime, fence behavior, or quarantine behavior under stress.
- It does not authorize installing the module, changing the running kernel/driver, flashing storage, or modifying the device.
- It does not establish that the A2b lifecycle implementation is semantically correct in all interleavings.

## Next validation boundary

Continue with a narrow source-level ownership/race review of the exact exported A2b source, focused only on:
- single terminal owner across IRQ completion and abort;
- list/active-slot/task-count detach accounting;
- one-shot IOMMU reference release;
- async cleanup versus synchronous waiter lifetime;
- IRQ-safe deferred release;
- reset-failure quarantine and timeout classification.

Do not expand into generic DRM lifetime or device-remove refactors without a demonstrated dependency. No Panther X2 device operation is part of this stage.
