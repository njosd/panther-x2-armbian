# Project A: Golden comparison addendum — DWMAC4 layout, queue 0 and DMA reset semantics (6.1.116 vs 6.18.63)

Date: 2026-11-30

## Scope

This is a focused continuation of the ordinary TX-path comparison. It answers only:
1. whether 6.18's DWMAC4 register-address abstraction changes Panther's DMA/MTL register offsets;
2. which TX queue/channel Panther uses for the ordinary packet;
3. what differs in the DMA initialization/reset sequence that could prevent the first TX.

Fixed source endpoints:
- Golden 6.1.116: `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e`.
- Target 6.18.63: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.

No build or hardware test was performed.

## 1. DWMAC4 register address abstraction: not a Panther regression

6.18's `dwmac4_dma_init_tx_chan()`, channel init and tail-pointer helpers obtain `priv->plat->dwmac4_addrs` and pass it to the new address macros.

The helper behavior is explicit:
- when the pointer is non-NULL, use platform-provided base/stride;
- when NULL, use the standard DWMAC4 fixed base and stride.

The Rockchip Panther `dwmac-rk.c` path does not assign a custom `dwmac4_addrs`. Platform data is allocated zero-initialized, so the pointer remains NULL unless a platform explicitly sets it. This matches the previously completed 6.1.116→6.1.174 and four-version D3-3 audits.

**Conclusion:** Panther uses the default DWMAC4 register layout in 6.18. The new address abstraction does not move TX channel 0 registers. Do not treat it as a root-cause candidate or write a workaround for it.

## 2. Queue/channel mapping: queue 0 → DMA channel 0

The already completed Panther DTS / queue-parser audit establishes one RX queue and one TX queue, with no custom MTL queue topology for Panther. The first/default TX queue is queue 0; the ordinary skb's queue mapping therefore resolves to TX queue 0. The TX queue/channel setup iterates the queue index and passes it as the DMA channel index. With one queue, this is DMA channel 0.

6.18 retains the queue-index-to-channel-index behavior for the default single-queue case. No new mapping indirection is introduced for Panther's ordinary packet path.

**Conclusion:** For the planned ABCD test, the relevant path is TX queue 0 and DWMAC4 DMA channel 0. Additional queue/channel audit is unnecessary unless the final G5/G6 DTB changes the MTL configuration.

## 3. Panther DMA configuration inputs remain the golden values

The already verified Panther DTS input, also preserved by the 6.18 source parser, is:
- no `snps,pbl`, `snps,txpbl`, or `snps,rxpbl`: default PBL = 8, TX/RX override = 0;
- no `snps,no-pbl-x8`: PBLx8 enabled;
- no `snps,fixed-burst` or `snps,aal`: both disabled;
- `snps,mixed-burst` enabled;
- AXI BLEN = <0 0 0 0 16 8 4>, read outstanding = 8, write outstanding = 4.

Thus TX channel 0 receives TX PBL 8 via the PBL fallback, OSP is set, and PBLx8 is enabled. DMA system-bus mixed-burst is enabled; fixed-burst and AAL are not. This input set is the same as the golden Panther DTS.

The exact runtime DMA hardware address capability and selected DMA mask remain unverified. The code path is unchanged: it uses the reported hardware/host width, attempts `dma_set_mask_and_coherent()`, falls back to 32-bit if needed, and enables EAME only when the wider mask succeeds and the architecture supports 64-bit DMA address types. Do not infer EAME/high descriptor-base programming from RK3566 being ARM64 alone.

## 4. A real 6.1.116 → 6.18 DMA-init difference: 1500 ms pre-reset delay removed

Golden 6.1.116 `stmmac_init_dma_engine()`:
1. validates DMA configuration;
2. calls `msleep(1500)`;
3. issues DWMAC4 software reset;
4. if reset polling fails, returns the error and aborts DMA initialization;
5. configures DMA bus mode/AXI, channels, RX rings and TX rings.

6.18.63:
1. runs `stmmac_prereset_configure()` (for Panther this is the platform PHY-interface selection callback; not a delay);
2. issues the same DWMAC4 software reset;
3. on reset polling failure, logs a warning that throughput will be reduced, then explicitly sets `ret = 0` and continues with DMA configuration and channel/ring programming;
4. no longer performs the golden `msleep(1500)` before reset.

The DWMAC4 reset helper itself in 6.18 still sets the same software-reset bit and polls for it to clear with a 10 ms interval and 1 s timeout, matching 6.1.116. The 0.5 ms polling interval found in the actual 6.1.174-rk35xx/6.12.81 endpoints does **not** apply to this 6.18.63 source endpoint.

### Evidence classification

- **Confirmed source regression in error policy:** 6.1.116 aborts on DMA reset timeout; 6.18.63 continues into register/channel initialization after the same reset helper reports failure.
- **Confirmed source difference in timing:** the golden 1.5 s pre-reset delay is absent in 6.18.63.
- **Not established:** whether Panther requires that 1.5 s delay. The delay was introduced in the same historical commit as four PHY writes under a JL2xx1 PHY fix, while Panther uses RTL8211F. The commit message does not explain the delay's precise hardware rationale. It must not be blindly restored without correlating it to Panther's clock/reset/power-up timing.
- **Not established:** whether DMA reset ever times out on Panther 6.18, or whether continuing after timeout causes a real TX failure. No 6.18 DMA reset status/readback or runtime log exists yet.

The reset-error suppression is the stronger direct TX-path candidate because it has a concrete unsafe continuation mechanism: if reset does not complete, subsequent channel and descriptor-ring programming may occur while the DMA engine is not known to be reset. The missing delay is a separate timing candidate whose Panther applicability is unresolved.

## 5. Correct stage boundary

This reset sequence is in `stmmac_init_dma_engine()`, called from `stmmac_hw_setup()` during netdev open. It is **not** part of the earlier Rockchip glue probe/netdev registration stage.

Therefore:
- G5-A1 probe-only must not be represented as having tested DMA reset or TX DMA.
- The reset-timeout/error-policy difference belongs to G6-A (interface open / DMA initialization).
- The first G6-A session must preserve the raw kernel log and explicitly record the DMA reset outcome. A timeout/warning must be treated as a STOP condition, not accepted as a reduced-throughput success.
- Do not attempt G6-B packet TX if DMA reset did not demonstrably complete.
- G5-A1 and G6-A remain separate authorized gates; this report does not authorize opening the interface.

## 6. Impact on root-cause ranking

| Candidate | Evidence | Priority |
|---|---|---|
| DWMAC4 register-address abstraction | Panther pointer NULL → original offsets | Excluded |
| Queue/channel mapping | One TX queue, queue 0 → DMA channel 0 | Excluded unless DTB changes |
| PBL/AXI input drift | Panther inputs match golden; TX PBL=8, PBLx8=1, mixed burst=1 | Excluded as a source-config regression |
| DMA reset timeout is ignored in 6.18 | Direct source behavior differs from golden; runtime condition unknown | **High-priority G6-A observation** |
| 1500 ms pre-reset wait removed | Direct source difference; Panther-specific need unknown | Medium-priority timing candidate |
| DMA address width/EAME | Source logic same; hardware feature and runtime mask not captured | Evidence gap, not a demonstrated regression |

## 7. Reused evidence — do not repeat

- `PANTHER-X2-B2-0-DIRECTION-3-D3-3-DWMAC4-DMA-INIT-DIFF-20261125.md`: four-version reset, PBL/AXI/channel and DMA-width audit.
- `PANTHER-X2-B2-0-DIRECTION-3-STMMAC-DWMAC4-DMA-AUDIT-20261125.md`: completed D3-1–D3-8 boundaries.
- `PANTHER-X2-RK3566-GMAC-ROCKCHIP-GLUE-AND-DWMAC4-DMA-REGISTERS-116-VS-174-20261119.md`: Panther NULL address-table fallback and DTS topology.
- `PANTHER-X2-PROJECT-A-GOLDEN-116-VS-618-STMMAC-ORDINARY-TX-DIFF-20261130.md`: ordinary skb mapping, OWN/barrier, completion/reclaim.

## 8. Safety and status

Read-only source comparison only. No build, flash, reboot, register access, GMAC activation, netdev open, DMA start, or packet transmission occurred.

**Static result:** DWMAC4 layout, single queue/channel mapping and PBL/AXI inputs are not new Panther regressions. The most important newly isolated 6.18-vs-golden TX-init difference is reset-timeout suppression; the missing 1.5 s delay is a secondary timing candidate. Neither is a proven Panther runtime root cause.
