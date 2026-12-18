# RKNPU PR #3 L2 — standalone Armbian kernel-only workflow

Date: 2026-12-18  
Status: **WORKFLOW IMPLEMENTED / STATIC VALIDATION PENDING**  
Supersedes the integration-location decision in `RKNPU-PR3-L2-ARMBIAN-NATIVE-KBUILD-DECISION-20261218.md`.

## User direction

The NB workflow must remain untouched. L2 is implemented as a separate, manually dispatched workflow with its own Armbian checkout and isolated `userpatches` integration. It does not call, trigger, edit, or depend on a successful NB image workflow run.

## New files

- `.github/workflows/test-rknpu-pr3-l2-armbian-kernel-only.yml`
- `scripts/panther-x2-l2/armbian/panther-x2-rknpu-l2.sh`

The existing NB workflow file is not modified.

## Execution model

1. Check out the pinned Armbian framework commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72`.
2. Reuse the existing Panther X2 board configuration and source-preparation scripts, selecting generic Linux 6.1.194 and asserting that the resolved kernel commit is exactly `617de09a01778f2dd32faab2a3dc2630bded7eeb`.
3. Disable the optional NPU image/package extension. Stage the exact RKNPU driver commit `c8209d42f7d35ffda13980ac871acce70d01db3c` into this isolated Armbian checkout.
4. Enable a dedicated Armbian extension in the copied Panther X2 board config.
5. Invoke only `./compile.sh kernel BOARD=panther-x2 BRANCH=legacy RELEASE=noble KERNEL_CONFIGURE=no`. No `build` command, rootfs, flashable image, or NB artifact download is involved.
6. The extension implements Armbian's `pre_package_kernel_headers` hook. It verifies the completed Kbuild tree and then invokes Armbian's own `run_kernel_make_long_running "M=<driver>" modules` wrapper. This intentionally reuses Armbian's actual ARCH, LOCALVERSION, compiler prefix/LLVM selection and sanitized build environment instead of manually reconstructing compiler arguments.
7. The hook validates ELF64/AArch64 and exact kernel vermagic, then exports the module, kernel config, Module.symvers, build log and provenance under `output/rknpu-pr3-l2/`.
8. The workflow requires a PASS evidence report after the Armbian kernel command. If the hook did not execute (for example, if the headers hook was skipped), the workflow fails closed.

## Scope boundaries

- L2 is external module Kbuild/modpost and module identity only.
- DT overlay compilation/composition (L3) is excluded.
- No changes to NB workflow, NB artifacts, production image target, Panther X2 device, storage, or services.
- The old headers-package extraction/manual `modules_prepare` workflow remains historical and is not the active L2 path.

## Static validation still required before dispatch

- YAML parse and shell syntax checks.
- Confirm the extension is loaded by Armbian's pinned extension loader from `userpatches/extensions`.
- Confirm the copied board config's `enable_extension` entry is processed for `compile.sh kernel`.
- Confirm the exact hook call occurs after Armbian's kernel build/install targets and before headers packaging (confirmed in pinned `kernel-debs.sh` / `kernel.sh`).
- Confirm the staged `userpatches/panther-x2-rknpu-module` path is visible inside Armbian's build container as `${SRC}/userpatches/...`.
- Confirm `readelf` and `modinfo` are available in the pinned build environment.
- Do not dispatch until these static checks pass.

## Expected outcome

A single independently runnable Actions workflow that builds only the pinned Armbian kernel, compiles the exact RKNPU PR #3 external module from the completed native Kbuild tree, and emits auditable L2 evidence without involving NB.
