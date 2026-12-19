# Panther X2 RKNPU board DTS inputs

Status: SYSTEM-OWNED SOURCE (staged 2026-12-19; NC consumer migration pending).

These three board-specific overlays are now copied into the system repository from the exact NPU driver pin used by the existing NC integration:

- Source repository: `njosd/rknpu-module`
- Source commit: `30c0facabe8a7bd44dfa821bdc9b034c53b8483a`

| File | Original Git blob SHA-1 | Source file SHA-256 |
|---|---|---|
| `rk3566-rknpu-overlay.dts` | `5c5183de4ae88cb1e85d28485c31ad977d4fe9e2` | `e8da211c6db335aff3294da96120ae17fb70e69755399e3df2cd7c40e8ef1418` |
| `rk3566-rknpu-iommu-overlay.dts` | `19d553813b6c10b4020373ef26d5d19b180f4dcf` | `ba66453d0eb5c5ded6b2f452bf718a3b07cd80787312041d3796b45c722643ee` |
| `rk3566-rknpu-opp-overlay.dts` | `94d53ff6e229d92257d06f64233d1b58a4567b5f` | `253c5b9b33622e82a903b08ed25a5df45bae9b2f6d9fb12879d842c494f05f5d` |

The overlay order is Base Resource -> IOMMU -> OPP/Devfreq. These files contain Panther X2-specific MMIO, IRQ, SCMI clock, reset, power-domain, regulator, IOMMU, and OPP properties; they are not generic RKNPU driver configuration.

The NC workflow has **not yet switched** to these system-owned copies. Until the extension, package builder, input identity, and regression tests are updated together, the existing NPU repository pin remains the active NC input and the original NPU repository files must not be removed.
