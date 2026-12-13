# Panther X2 acceleration CI — independent 6.1.194 audit

This workflow is intentionally independent of NB #42. It does not build or flash an image and does not touch eMMC/TF devices.

## Fixed inputs
- Kernel: unifreq/linux-6.1.y @ 617de09a01778f2dd32faab2a3dc2630bded7eeb (Linux 6.1.194)
- RKNPU: w568w/rknpu-module @ a8792fe6b633f90cf2c6808267cac327537ab4cf (0.9.8)
- RGA: in-tree drivers/media/platform/rockchip/rga
- Target board DTS: arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts

## Audit findings
### RGA
- Kconfig symbol is CONFIG_VIDEO_ROCKCHIP_RGA (not CONFIG_ROCKCHIP_RGA).
- It depends on VIDEO_DEV, V4L_MEM2MEM_DRIVERS and ARCH_ROCKCHIP (or COMPILE_TEST); selects VIDEOBUF2_DMA_SG and V4L2_MEM2MEM_DEV.
- Makefile builds rockchip-rga.o from rga.o, rga-hw.o and rga-buf.o.
- The RK3566 SoC include chain reaches rk356x-base.dtsi, where rga@fdeb0000 is defined with compatible rockchip,rk3568-rga / rockchip,rk3288-rga, IRQ SPI 90, ACLK_RGA/HCLK_RGA/CLK_RGA_CORE, core/axi/ahb resets and RK3568_PD_RGA power domain.
- The Panther board DTS itself does not override &rga. Therefore the inherited SoC node status and complete resource definition must be checked in the compiled Panther DTB. The CI must assert that it resolves to enabled before claiming board readiness.
- The RGA node is SoC-level; do not copy a vendor &rk_rga fragment into the mainline tree.

### RKNPU
- Candidate is an out-of-tree DRM module, not an in-tree driver.
- CONFIG_ROCKCHIP_RKNPU_DRM_GEM, DEBUG_FS and FENCE are Kbuild feature defines; they are not kernel .config symbols.
- Devfreq implementation is optional. Disable both src/rknpu_devfreq.o in the object list and compile with RKNPU_NO_DEVFREQ so the header stubs and object list agree.
- Do not assume the module's IOMMU helper is compatible merely because the platform has IOMMU APIs. Keep the NPU IOMMU DT node disabled in this first compile target; runtime DMA correctness remains a hardware gate.
- No claim of successful NPU execution or RKNN Runtime compatibility is made by CI compilation.

## CI gates
1. Verify exact kernel Makefile version and source commit.
2. Build a baseline ARM64 kernel configuration and enable RGA prerequisites and CONFIG_VIDEO_ROCKCHIP_RGA=m.
3. Build the kernel modules and Panther X2 DTB with that exact configuration.
4. Compile RKNPU 0.9.8 against the exact prepared kernel build tree with Devfreq omitted.
5. Compile the RK3566 RKNPU overlay, merge it with the built Panther X2 DTB and decompile the result.
6. Assert RGA node/resource references and NPU node presence; verify the NPU IOMMU node remains disabled.
7. Upload modules, DTB/DTBO, merged DTB, config, Module.symvers, build logs and provenance report.

Passing this workflow means compile/static integration passed only. It does not mean the drivers have probed or hardware has executed work.
