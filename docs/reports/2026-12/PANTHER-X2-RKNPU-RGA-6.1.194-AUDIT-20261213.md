# Panther X2 RKNPU 0.9.8 + RGA — Linux 6.1.194 integration audit

Date: 2026-12-13
Branch: `accel/rknpu-rga-6.1.194-ci`
Status: source/API audit advanced; isolated compile workflow committed; CI result pending.

## Scope and protection boundary

- Target kernel: generic Linux 6.1.194, not Rockchip Vendor BSP.
- Kernel repository: `unifreq/linux-6.1.y`
- Kernel commit: `617de09a01778f2dd32faab2a3dc2630bded7eeb`
- RKNPU repository: `w568w/rknpu-module`
- RKNPU version: 0.9.8
- RKNPU commit: `a8792fe6b633f90cf2c6808267cac327537ab4cf`
- RGA: the in-tree driver in the exact Linux 6.1.194 source.
- Board DTS: `arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`

This work is isolated from NB #42. No NB #42 files or commits are changed. No device was contacted, no software was installed, no system configuration was changed, and no TF/eMMC image was created or written.

## 1. RGA source, Kconfig and DTS

### Driver integration confirmed

The exact 6.1.194 source contains:
- `drivers/media/platform/rockchip/rga/Kconfig`
- `drivers/media/platform/rockchip/rga/Makefile`
- `rga.c`, `rga-hw.c`, and `rga-buf.c`

The correct symbol is `CONFIG_VIDEO_ROCKCHIP_RGA` (not `CONFIG_ROCKCHIP_RGA`). It depends on:
- `VIDEO_DEV`
- `V4L_MEM2MEM_DRIVERS`
- `ARCH_ROCKCHIP || COMPILE_TEST`

It selects:
- `VIDEOBUF2_DMA_SG`
- `V4L2_MEM2MEM_DEV`

The Makefile builds `rockchip-rga.o` from `rga.o rga-hw.o rga-buf.o`. The driver is a V4L2 memory-to-memory device; it is not a DRM RGA interface.

### RK3566 SoC node and resource dependencies confirmed

The Panther DTS includes `rk3566.dtsi`, which includes `rk3566-base.dtsi`, which includes `rk356x-base.dtsi`. The latter defines the inherited node:

- node: `rga@fdeb0000`
- compatible: `rockchip,rk3568-rga`, `rockchip,rk3288-rga`
- register: `0xfdeb0000`, size `0x180`
- interrupt: GIC SPI 90, level high
- clocks: `ACLK_RGA`, `HCLK_RGA`, `CLK_RGA_CORE`
- resets: `SRST_RGA_CORE`, `SRST_A_RGA`, `SRST_H_RGA`
- power domain: `RK3568_PD_RGA`

The base SoC node has no explicit `status` property; under Device Tree semantics it is enabled by default. The Panther board DTS does not override it. The independent CI overlay explicitly sets `&rga { status = "okay"; }` and verifies the merged node and resources. This avoids incorrectly transplanting the Vendor-DTS label `&rk_rga` into the mainline tree; the mainline label is `&rga`.

### RGA conclusion

Source-level integration is confirmed. Whether the Panther X2 board wiring, clock/power sequencing and actual RGA operation are correct remains a hardware validation item. Kernel build and DTB checks do not prove a successful probe or pixel-processing workload.

## 2. RKNPU 0.9.8 API and build dependencies

### Build structure

The candidate is an out-of-tree DRM module. Its upstream Kbuild object list includes:
- `rknpu_drv.o`
- `rknpu_gem.o`
- `rknpu_fence.o`
- `rknpu_job.o`
- `rknpu_reset.o`
- `rknpu_iommu.o`
- `rknpu_debugger.o`
- `rknpu_devfreq.o`

Its Kbuild feature defines include `CONFIG_ROCKCHIP_RKNPU_DRM_GEM`, `CONFIG_ROCKCHIP_RKNPU_DEBUG_FS`, and `CONFIG_ROCKCHIP_RKNPU_FENCE`. These are compile-time defines for the external module; they are not Linux kernel .config symbols.

### API checks against the pinned 6.1.194 source

The following interfaces/declarations were located in the exact target kernel source:
- DRM GEM and PRIME interfaces, including `drm_prime_pages_to_sg()`; the target declaration uses the three-argument form used by this candidate's GEM path.
- DRM device allocation/registration interfaces used by the module.
- runtime PM interfaces including `pm_runtime_resume_and_get()`.
- standard DMA mapping interfaces `dma_map_sg()` and `dma_unmap_sg()`.
- standard clock bulk, regulator, reset-controller, IRQ, fence and workqueue interfaces.

These source checks narrow the compatibility risks, but only the exact Kbuild/module compile and modpost can establish whether all used declarations, types, exports and symbol versions are compatible. The CI is configured to compile against the same kernel build output and `Module.symvers`.

### Devfreq boundary

The candidate's `rknpu_devfreq.h` supplies no-op inline stubs when `RKNPU_NO_DEVFREQ` is defined or `CONFIG_PM_DEVFREQ` is absent. Merely defining `RKNPU_NO_DEVFREQ` is insufficient if `src/rknpu_devfreq.o` remains in the composite module object list.

The CI therefore performs both required changes to its temporary source copy:
1. removes `src/rknpu_devfreq.o` from the Kbuild object list;
2. adds `-DRKNPU_NO_DEVFREQ`.

The pinned upstream source is not modified. This baseline intentionally has no NPU DVFS/governor support. Static clock configuration and safe operating frequency/voltage still require board-specific validation.

### IOMMU boundary

The candidate's `rknpu_iommu.c` uses standard DMA SG map/unmap functions for the generic path. Its direct `struct iommu_group` layout access and domain-switch implementation are guarded by `CONFIG_IOMMU_API && CONFIG_NO_GKI && !CONFIG_ARM`; the standard ARM64 defconfig does not enable the vendor-specific `CONFIG_NO_GKI` branch. The repository also carries a mainline compatibility stub for Rockchip IOMMU enable/disable helpers.

For this first candidate:
- the NPU IOMMU DT node remains disabled;
- no vendor-private IOMMU structure layout is enabled by the CI config;
- compilation is still required to validate all conditional paths and symbols;
- DMA addressability, memory allocation, cache coherency and actual non-IOMMU execution remain hardware/runtime gates.

Disabling the DT IOMMU node does not by itself prove that DMA is safe or that the NPU can execute a model.

## 3. NPU overlay adaptation required for generic mainline 6.1

The upstream RK3566 overlay references `<&scmi_clk SCMI_CLK_NPU>`. In the pinned generic 6.1.194 tree, the included Rockchip CRU bindings expose `CLK_NPU`, `ACLK_NPU`, and `HCLK_NPU`; the upstream overlay's `SCMI_CLK_NPU` token is not defined by its included binding headers.

The independent CI makes a narrowly scoped temporary adaptation:
- replace the unresolved SCMI NPU clock reference with `<&cru CLK_NPU>`;
- retain the other mainline CRU NPU clocks, reset references, power-domain reference, `vdd_npu` supply and candidate OPP table;
- keep the NPU IOMMU node disabled;
- explicitly enable the inherited RGA node.

This is a compile/static integration candidate, not yet a proven hardware clock-tree/OPP configuration. In particular, the upstream OPP frequencies and voltage ranges have not been independently verified against Panther X2 board regulator limits, thermal behavior or silicon binning. Do not call the NPU operational based on this overlay alone.

## 4. Independent CI implementation

Workflow:
`.github/workflows/build-panther-x2-accel-6.1.194.yml`

It is designed to:
1. fetch the exact kernel and RKNPU commits and verify the kernel reports 6.1.194;
2. configure ARM64 kernel with RGA prerequisites, `CONFIG_VIDEO_ROCKCHIP_RGA=m`, DRM and overlay support;
3. compile kernel Image, modules and DTBs;
4. extract and identify the RGA module and Panther X2 DTB;
5. compile RKNPU 0.9.8 with the Devfreq object and implementation disabled;
6. compile the adapted combined RGA/RKNPU overlay;
7. merge the overlay into the Panther X2 DTB and statically inspect RGA/NPU/IOMMU nodes;
8. upload modules, DTBs, configuration, Module.symvers, provenance and logs.

The workflow creates no bootable image and has no physical-device write steps. It is independent of NB #42.

## 5. Validation levels and current status

| Layer | Current status |
|---|---|
| Exact Linux 6.1.194 source identity | Verified by pinned commit and Makefile version |
| RKNPU 0.9.8 source identity | Verified by pinned commit and driver version macro |
| RGA source/Kconfig/Makefile | Static source audit complete |
| RGA RK3566 SoC node and resource references | Static source audit complete |
| RKNPU API declarations | Major API dependencies checked; exact compile/modpost pending |
| Devfreq exclusion design | Defined; CI compile pending |
| IOMMU conditional-path review | Static review complete; runtime DMA behavior unknown |
| NPU overlay clock adaptation | Identified and implemented in CI temporary copy; compile/merge pending |
| RGA module build | CI pending |
| RKNPU module build | CI pending |
| Merged Panther X2 DTB static assertions | CI pending |
| Driver module load/probe | Not tested |
| RGA hardware workload | Not tested |
| RKNPU hardware execution / RKNN Runtime | Not tested |
| Immich or other userspace integration | Not tested |
| Independent TF image | Not created |

## 6. Explicit next gates

Do not create the TF image until:
- the independent CI passes;
- both modules have matching 6.1.194 vermagic and no unresolved symbols;
- the merged DTB assertions pass;
- the generated report clearly records the unresolved hardware-specific NPU OPP/DMA questions.

After those gates, the next step is to prepare a separate TF test image and conduct reversible, read-only-first hardware validation. NB #42 and eMMC remain untouched.
