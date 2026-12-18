# Panther X2 Project C — Plan and Implementation Rules

Status: **ARCHITECTURE BASELINE APPROVED / SOURCE AUDIT AND MIGRATION PLANNING**
Last updated: 2026-12-18

This document is the authoritative plan and implementation rule set for Project C. It supersedes conflicting packaging assumptions in earlier NA implementation notes. Historical reports remain evidence of what was previously built or tested; they do not override the rules below.

## 1. Project C objective

Make Panther X2 a normally integrated Armbian board target.

**Core principle: do not make Armbian adapt to a custom Panther workflow; adapt Panther X2 board support to Armbian.**

Use Armbian's own build framework, image generation, boot integration, installation and upgrade mechanisms wherever the pinned Armbian source provides them. Add only the board-specific support genuinely required by Panther X2 hardware.

The intended lifecycle is:

1. Build a standard Armbian image for Panther X2.
2. Flash the image to TF or USB and boot from that medium, subject to the hardware boot-chain capabilities.
3. Run the unmodified Armbian `armbian-install` flow to install the system to eMMC.
4. Remove TF/USB and boot independently from eMMC.
5. Use Armbian's native kernel and U-Boot package/update mechanisms for subsequent maintenance, including the applicable U-Boot update path (verify the actual command/package mechanism in the pinned source; do not assume a command name).

Target kernel line for Panther X2: **Linux 6.1.y only**. The current driver-migration compile baseline remains NB 6.1.194. The final delivery baseline must be 6.1.195 or later to satisfy the Dirty Wrap security floor recorded in Section 10. Do not include Linux 6.18 in the current build, migration, or delivery plan: prior Panther X2 tests did not establish working network connectivity on 6.18. Reopen 6.18 only through a separately approved future investigation.

## 2. Mandatory Armbian-native integration

### 2.1 Build and image generation

- The official Armbian build framework and its native `compile.sh build` image pipeline are the intended and sole final image-generation path.
- Extend the existing NA workflow in place; do not create a parallel second packaging workflow.
- Keep useful, already established workflow controls: kernel version, exact source commit, DTS selection, provenance, checksum validation, and exact-identity cache reuse.
- The Armbian build pipeline must own rootfs integration, bootloader integration, partition-table creation, filesystem creation, image assembly and image metadata.
- The existing custom `pack-image.sh` must not remain the final image packer. Retire it from the production image-generation path; retain it only as historical/reference material until its replacement is validated.
- Do not use a rootfs-only Armbian build followed by a custom raw-image assembly as the final architecture.

### 2.2 Board identity and standard naming

- Define Panther X2 using Armbian's standard board configuration, family configuration and extension conventions for the pinned Armbian revision.
- Use standard Armbian board identifiers, package names, boot-component names, kernel/DTB naming, configuration keys and metadata conventions.
- Do not introduce private aliases, special package names, nonstandard manifests or custom command interfaces where an Armbian-native equivalent exists.
- The exact filenames, directory paths, variable names, package naming and hook signatures must be taken from the repository's pinned Armbian commit. Do not infer them from a different release or hard-code paths based on memory.
- System paths and locations for kernel images, DTBs, overlays, boot scripts, U-Boot components, modules and configuration must follow the conventions expected by the corresponding Armbian scripts and packages.

### 2.3 Boot chain and boot media

- The generated image must contain the complete Panther X2 boot chain required for a cold boot from the intended medium, including the applicable DDR initialization, SPL, ATF and U-Boot components.
- The TF image must not depend on an SPL pre-existing in eMMC.
- TF and USB boot support must follow Armbian/U-Boot device-discovery conventions. Do not hard-code `mmc 1`, a TF-only device number, a fixed partition number, or another transient device enumeration in boot scripts or environment.
- Distinguish USB cold boot (ROM/SPL/U-Boot can start from USB) from loading Linux from USB after U-Boot has already started. These are separate capabilities and must be evaluated separately against the Panther X2 hardware boot ROM, U-Boot and Armbian support.
- Boot scripts must use the standard variables and discovery flow provided by the pinned Armbian/U-Boot integration, with root filesystem discovery using the native UUID/PARTUUID mechanism.
- Do not create a private boot layout, raw-sector convention or bootloader offset. Any platform-specific raw writes must be implemented only through the standard Armbian board/platform hook and must be grounded in the pinned platform source and Panther X2 hardware requirements.

### 2.4 Installation and upgrades

- Panther X2 board support must make the stock `armbian-install` correctly identify and install the system to eMMC.
- Implement or adapt the platform bootloader-install hook (for example, `write_uboot_platform()`) only where the pinned Armbian family/platform code requires a board-specific implementation.
- Installation must use Armbian's standard partition planning and boot-component installation behavior. Do not modify the installer core to accommodate a custom image layout.
- The resulting eMMC installation must boot independently after TF/USB is removed.
- Preserve Armbian's native U-Boot package and upgrade path wherever possible. Verify the actual package scripts and update mechanism in the pinned source before documenting a command or claiming support.
- Do not add a custom installer, custom updater, private partition scheme or separate bootloader maintenance mechanism unless source-level evidence proves the native mechanism cannot support a required hardware operation.

## 3. Preserve proven Panther X2 hardware configuration

Armbian-native structure does **not** mean blindly replacing proven Panther X2 settings with Armbian defaults.

All existing NA parameters and hardware settings with real-device validation evidence must be inventoried and preserved as evidence. If the corresponding Armbian default differs, the setting is **pending review** until the difference is understood.

Classify each setting:

1. **Verified and matching:** the Panther-tested value and pinned Armbian default agree; carry it forward.
2. **Verified but different:** retain the Panther-tested value as the current evidence-backed candidate; investigate the reason and impact of the Armbian default difference. Do not silently replace either value. Mark the final choice pending until justified.
3. **Not hardware-verified:** prefer the pinned Armbian default unless a documented hardware requirement indicates otherwise; validate when necessary.
4. **Unknown or conflicting evidence:** mark unresolved. Do not present it as verified.

Apply this rule especially to:

- Panther X2 DTS and board-specific nodes;
- DDR initialization, SPL, ATF and U-Boot configuration;
- UART mapping, console device and baud rate;
- TF/eMMC/USB controller and boot-device configuration;
- kernel version, exact source commit and kernel configuration;
- boot arguments, root filesystem discovery and filesystem support;
- power, regulator, reset, pinctrl and PHY settings;
- enabled hardware drivers and module configuration.

A difference in a default configuration is not, by itself, evidence that the Panther-tested value is wrong. Conversely, a prior test result must retain its exact scope and conditions; do not generalize a limited test into a broader hardware claim.

## 4. Required configuration-difference register

Before changing the existing NA build into the native Armbian image pipeline, create or update a register comparing the current NA configuration with the exact pinned Armbian revision.

For every relevant item record:

- configuration item and source file;
- current NA value;
- evidence and conditions for any Panther X2 hardware validation;
- pinned Armbian default value;
- exact source location for the Armbian default;
- whether the values match;
- technical explanation of any difference;
- decision: carry forward / use Armbian default / board-specific override / pending;
- required validation and its status.

At minimum include board identity, family, U-Boot build target, boot chain, DTS, kernel config, boot arguments, console, MMC/USB, rootfs layout, boot paths, package names, installer hook and U-Boot update hook.

No unresolved, hardware-relevant difference may be silently normalized during migration.

## 5. Source-of-truth and evidence rules

- Pin and record the exact Armbian build-framework commit used by the existing workflow.
- Perform source audits against that exact commit, not against a moving branch or a different release.
- Verify the actual board configuration, RK35xx family configuration, Rockchip common include, U-Boot build recipe, image-generation functions, boot scripts, BSP packages, installer and update hooks.
- Use upstream documentation for orientation only; source at the pinned commit is authoritative for implementation details.
- Distinguish **source-confirmed**, **CI-verified**, **hardware-verified**, **pending** and **inferred** conclusions.
- Never claim that a feature is supported merely because a generic Armbian board supports it.

## 6. Implementation sequence

1. **Freeze the baseline:** identify the exact Armbian commit, current NA inputs, known-good Panther configuration values and evidence.
2. **Static source audit:** trace the pinned Armbian native board-build path from board selection through U-Boot, kernel/DTB, rootfs, image assembly, boot scripts, installer and package updates.
3. **Configuration comparison:** complete the difference register and resolve or explicitly mark every material discrepancy.
4. **Board integration design:** define the minimum Panther X2 board/family configuration, required U-Boot target and any necessary platform hooks using upstream conventions.
5. **Migrate the existing workflow:** retain its proven input controls and reproducibility features while handing final image generation to Armbian's native pipeline. Do not create a second workflow.
6. **Static and CI validation:** validate board recognition, build targets, artifact names/paths, boot-chain completeness, image layout, package integration and generated metadata without writing to physical devices.
7. **Artifact review:** inspect the complete image and manifests. Keep artifacts prepare-only until explicitly authorized for a hardware test.
8. **Controlled hardware validation:** only after explicit user authorization, test TF/USB boot, installation to eMMC, independent eMMC boot and native update behavior. No device write or system change is authorized by this plan itself.

## 7. Scope and safety constraints

- Project C is an architecture, source-integration and controlled validation project, not permission for deployment.
- Do not install software, write TF/eMMC, change bootloader environment, alter device configuration, kernel or drivers, or start a physical-device test without explicit authorization.
- Do not disturb the known 64 GB SN64G comparison TF or ongoing storage tests.
- Keep the existing eMMC backup and prior evidence as historical safeguards; do not reopen unrelated protection investigations without a concrete need.
- Do not repeat completed tests or revive the closed Project B GMAC investigation.
- Work in small, reviewable steps. Prefer static source checks before CI, and CI before any hardware test.
- A failed build must expose the real failure; do not hide it by arbitrarily pruning hardware drivers or changing unrelated settings.

## 8. Acceptance criteria

Project C is complete only when all applicable criteria are demonstrated:

- [ ] The pinned Armbian build framework recognizes Panther X2 as a normal board target.
- [ ] The native Armbian build pipeline generates the complete image; no custom final image packer is required.
- [ ] The image contains the complete boot chain required for the claimed boot media and does not depend on an existing eMMC SPL.
- [ ] TF boot works; USB boot claims are limited to the separately verified capabilities (cold boot versus U-Boot-loaded Linux).
- [ ] No boot script or environment assumes a fixed TF/eMMC device number.
- [ ] Kernel, DTB, U-Boot components, configuration and packages use the pinned Armbian revision's expected names and locations.
- [ ] Stock `armbian-install` installs the system and bootloader correctly to eMMC.
- [ ] eMMC boots independently after removable media is removed.
- [ ] Native kernel and U-Boot package/update mechanisms work, with the actual update path documented from source and verified.
- [ ] Every previously hardware-verified Panther X2 parameter is either preserved or has an explicit, evidence-based disposition.
- [ ] All material differences from Armbian defaults are documented and resolved or clearly marked pending.
- [ ] No unsupported claim of CI or hardware success is made.

## 9. Relationship to earlier NA work

Earlier NA reports describe a custom raw-image packer, fixed SU08G geometry, fixed bootloader placement and an existing-eMMC-SPL prerequisite. Those are historical implementation facts, not the target architecture for Project C.

Do not extend those custom assumptions into the Armbian-native design. Re-evaluate each hardware-specific value against the pinned Armbian source and Panther X2 evidence. A value may remain only when the source audit and hardware requirements justify it through Armbian's standard board/platform integration points.

The existing NA workflow remains the migration starting point. Its reproducible inputs, source pinning, DTS selection, provenance, checksums and cache identity controls should be preserved where compatible with the native Armbian build pipeline.


## 10. Security release floor — Dirty Wrap (CVE-2026-145930), 2026-12-18

A newly disclosed kernel TLS (kTLS) local privilege-escalation vulnerability, CVE-2026-145930 ("Dirty Wrap"), has a public proof of concept. Upstream stable maintainers explicitly instructed users of the 6.1 series to upgrade. The upstream fixed release floors are:

| Kernel line | Minimum fixed stable release | Delivery rule |
|---|---:|---|
| 6.1.y | **6.1.195** | Any Panther image/package delivered on the 6.1 line must be based on 6.1.195 or a later 6.1.y stable release, or carry an independently verified backport of the exact fix. |
| 6.18.y | **6.18.68** | If the final product moves to 6.18, do not ship a pre-6.18.68 baseline; use 6.18.68 or a later stable release, or verify the exact backport. |

This is a security acceptance floor, not an instruction to change the current working branch immediately. Keep the current 6.1.194 evidence intact as historical build evidence. If 6.1 remains the selected final line, add 6.1.195 as a required upgrade/validation step before release. Linux 6.18 is currently out of scope for Panther X2 because network operation has not been demonstrated on this hardware. The 6.18 fixed-release floor below is retained only as historical security reference, not as an active project route.

The vulnerability is in kTLS (net/tls), not in the Panther-specific RKNPU driver. The upstream fix is small, but the 6.1.195 stable release also contains the normal accumulated stable fixes. Do not assume Panther is unaffected merely because kTLS is not part of the intended product workload; confirm the final kernel config/module availability and still meet the fixed-release floor.

Required validation when selecting 6.1.195:
1. Pin the exact upstream stable tag/commit and record the Armbian/NB source commit derived from it.
2. Rebase/apply Panther kernel and DTS changes onto that source with a minimal, reviewed diff.
3. Rebuild the exact NB kernel headers, kernel image and DTBs; do not reuse 6.1.194 artifacts as if they represented 6.1.195.
4. Rebuild the RKNPU module against the exact resulting headers, .config, and Module.symvers; preserve the current 6.1.194 build as a separate historical baseline.
5. Run the existing boot/network/storage and NPU compile gates applicable to the selected image. Physical-device tests still require explicit authorization.
6. Verify the final kernel actually boots at the fixed release and that the fix is present (upstream commit/backport identity); CI compilation alone is not sufficient.

Do not apply the temporary tls module-blocking workaround as a substitute for the fixed kernel in the final product. It can disable kTLS-dependent workloads and is only an interim mitigation where a fixed kernel cannot yet be deployed.

This requirement does not authorize device changes or deployment.
