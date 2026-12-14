# Panther X2 RKNPU Overlay Offline Audit — 2026-12-14

## Scope

This is an offline Device Tree validation record for the Panther X2 / NB 6.1.194 baseline.

- No overlay was applied to Panther X2.
- No RKNPU module was installed or loaded.
- No device, clock, regulator, reset, power-domain, IOMMU, bootloader, or system configuration was changed.
- This validates DTBO compilation and structural merge only. It does not prove hardware operation.

## Fixed inputs

| Input | Identity |
|---|---|
| NB kernel/DTS source | `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb` |
| NB #44 build artifact | `16656840085` |
| Panther X2 base DTB | `rk3566-panther-x2.dtb` |
| Base DTB SHA-256 | `56512436e5b4edd12534133f7a7464bcf0ea8a9bc1ac4bccd542ab1a56ce1d37` |
| RKNPU source candidate | `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf` |
| Validation overlay | `docs/research-assets/rknpu/panther-x2-nb-6.1.194-npu-iommu-validation-overlay.dts` |
| Overlay source SHA-256 | `11c959622eba06c47192e1778de5a59ffeff2dfd5008d52649513d595d744243` |

The base DTB was extracted from the fixed NB #44 artifact and its SHA-256 was checked in CI before compilation.

## Validation overlay design

The validation-only overlay deliberately differs from the upstream candidate:

1. SCMI NPU clock ID is written as numeric `2`, matching the Panther runtime SCMI CLOCK_RATE_GET trace.
2. The NPU IOMMU is enabled using the NB 6.1.194 compatible string `rockchip,rk3568-iommu`.
3. The NPU node includes `iommus = <&rknpu_mmu>`.
4. The NPU power domain is added as ID 6, with `ACLK_NPU_PRE`, `HCLK_NPU_PRE`, `PCLK_NPU_PRE`, and `qos_npu`.
5. The NPU supply references the existing `vdd_npu` regulator.
6. No OPP table, voltage values, `assigned-clock-rates`, `memory-region`, or new reserved-memory carveout is added.

The base DTB already contains `vdd_npu` with `regulator-always-on` and `regulator-boot-on`; the overlay does not need to add either property.

The base DTB also contains `/reserved-memory/rknpu` as an inactive placeholder: `status = "disabled"`, no `reg` property, and no `memory-region` reference from the NPU node. It remains unchanged and disabled in the merged tree. Its `size` property is not an active reserved physical range while the node is disabled and has no `reg`.

## CI result

- Workflow run: [49191026775](https://github.com/njosd/panther-x2-armbian/actions/runs/49191026775)
- Job: `151325958608`
- Conclusion: **success**
- Output artifact ID: `16708517051`
- Artifact SHA-256: `ef89386627a2a96d3290ce08ec7452c640ac35e6b098f8ab53cebc6677b45165`

### Output hashes

| Output | SHA-256 |
|---|---|
| Compiled DTBO | `ca6d3c032559af8a6d88ab8a41b1955510f8bf366c2a97fc4416d2d566f710c5` |
| Merged Panther X2 DTB | `a6925444d6b8af25d32a666b65a0e543a1866e661cc999eedd4d3b345454e92f` |

The merged DTB size is 112,852 bytes.

### Checks passed

- Overlay preprocessing and DTBO compilation completed.
- `fdtoverlay` merged the DTBO into the exact NB #44 Panther X2 DTB.
- NPU and IOMMU nodes both exist and have `status = "okay"`.
- NPU compatible list is `rockchip,rk3568-rknpu`, `rockchip,rknpu`.
- NPU clock names are `scmi_clk`, `clk`, `aclk`, `hclk`.
- NPU `iommus` phandle equals the IOMMU node phandle.
- IOMMU compatible is `rockchip,rk3568-iommu`.
- NPU power-domain ID is 6.
- Existing NPU regulator remains always-on and boot-on.
- No OPP table or assigned clock rate is added.
- The base disabled `rknpu` reserved-memory placeholder remains disabled, without `reg` or an NPU `memory-region` reference.
- The merged DTB was decompiled successfully; the decompile log is empty.

### DTC warnings

The standalone plugin overlay compile reports `reg_format`, `avoid_default_addr_size`, and `interrupts_property` context warnings. At standalone DTBO compile time, dtc does not have the target nodes' inherited `#address-cells`, `#size-cells`, or `interrupt-parent` context. The DTBO was generated, `fdtoverlay` applied it successfully to the fixed base DTB, and the complete merged DTB decompiled without warnings. The warnings are retained in the CI artifact rather than suppressed.

## Additional static IOMMU / runtime-PM review

The fixed NB 6.1.194 Rockchip IOMMU driver has a runtime-PM dependency link in `rk_iommu_probe_device()`: it calls `device_link_add(npu_dev, iommu_dev, DL_FLAG_STATELESS | DL_FLAG_PM_RUNTIME)`. This ties the NPU consumer's runtime-PM lifecycle to the IOMMU supplier. The IOMMU runtime-resume callback invokes `rk_iommu_enable()`, which enables the IOMMU clocks, configures the page-table base, invalidates cache, enables interrupts/paging, and performs hardware register operations.

The candidate RKNPU driver obtains the IOMMU group and initializes domain 0 from `iommu_get_domain_for_dev()`. The helper currently does not check whether that returned domain pointer is NULL, and the probe path does not check the helper's return value. This is a static robustness point to verify in runtime logs; it is not evidence that the NB IOMMU integration is broken.

The runtime-PM device link is a positive source-level compatibility result. It does not replace physical verification of the IOMMU attach, clocking, page-table DMA, and fault handling paths.

The candidate driver's RK356x configuration uses a 32-bit DMA mask, one NPU core, and `nbuf_size = 0`; it does not require the optional NBUF carveout for this RK3566 path. The IOMMU driver uses a 40-bit DMA mask for the IOMMU device, while the NPU DMA aperture remains 32-bit. The candidate GEM path uses the standard DMA mapping API for scatter-gather buffers. These are source-level configuration facts, not runtime DMA proof.

## Remaining unverified

This result does **not** prove:

- NPU power-domain hardware transition or NIU idle exit.
- NPU clock/reset/IRQ operation under load.
- IOMMU probe, attach, DMA mapping, or sustained DMA correctness on the physical board.
- RKNPU module probe/load success on Panther X2.
- RKNN Runtime ABI compatibility or actual inference.
- Long-term stability, power, thermal behavior, or performance.
- Immich/RKNN integration.

Static source review also shows that loading the candidate module is not a passive test: its probe path calls `rknpu_power_on()` and later `rknpu_power_off()`. Applying this overlay enables the IOMMU device node, which allows the built-in IOMMU driver to probe. Any physical test therefore requires a separate, explicitly authorized, recoverable TF-only plan.

## Conclusion

**The validation overlay is structurally compilable and mergeable against the exact NB 6.1.194 Panther X2 base DTB.** This closes the offline DTBO compile/merge question. It does not authorize deployment or hardware activation.
