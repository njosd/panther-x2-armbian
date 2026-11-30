# Project A: 6.1.116 golden vs 6.18.63 STMMAC ordinary TX-path comparison

Date: 2026-11-30

## Scope and evidence anchors

Strictly limited to the normal small, linear skb TX path used by the planned one-frame 64-byte ABCD test, plus completion/reclaim. No hardware or runtime tests were performed.

- Golden source: `unifreq/linux-6.1.y@5eb841b59d6ead6e264163785a634e78f0253c8e` (6.1.116).
- Target source: `ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f` (6.18.63).
- 6.1.65 and 6.1.116 Rockchip glue commonality, Panther DTB equivalence, and 6.1.65 successful real network baseline are already established by the cited G0 reports. This comparison does not repeat those audits.

## 1. Ordinary linear skb: DMA mapping and descriptor handoff

Both versions' non-jumbo, non-fragment path:
- maps `skb->data` with `dma_map_single(..., DMA_TO_DEVICE)`;
- checks `dma_mapping_error()`;
- writes the returned DMA address to the first TX descriptor;
- records mapped length and mapping metadata for later unmap;
- prepares a first/last descriptor with the packet length and checksum insertion setting;
- sets the first descriptor OWN only after descriptor preparation;
- submits the skb to netdev TX accounting and flushes the TX descriptor/tail pointer.

The DWMAC4 descriptor helper still uses the same DES2 buffer length and DES3 packet length/FIRST/LAST/OWN fields. The first-descriptor OWN publication still has `dma_wmb()` before writing DES3. The explicit `stmmac_set_tx_owner()` operation is also unchanged.

### Real source-order differences

6.1.116:
- prepares/advances queue bookkeeping before mapping the linear head;
- maps the linear head after fragment processing;
- calls the two-argument `stmmac_enable_dma_transmission()`;
- calls `skb_tx_timestamp()` before enabling DMA transmission.

6.18.63:
- maps/prepares the linear head before fragment processing and before advancing `cur_tx`;
- sets first descriptor OWN after all descriptors for the skb are populated;
- calls the queue-aware `stmmac_enable_dma_transmission(..., queue)`;
- calls `skb_tx_timestamp()` after the DMA-transmission enable call.

For the intended one-frame linear skb (`nr_frags=0`, non-GSO, non-jumbo), these changes do not remove the DMA map, mapping-error check, descriptor address/length, first-descriptor OWN handoff, or tail-pointer flush. The 6.18 ordering avoids advancing `cur_tx` before the head DMA mapping succeeds, which is a safer failure ordering than the older code. No unconditional failure mechanism for an ordinary mapped packet was identified here.

The queue-aware enable callback change is not, by itself, a Panther regression: the existing B2-0 DWMAC4 audit records that Panther's DWMAC4 DMA ops do not register the generic `enable_dma_transmission` callback; DWMAC4 uses its own start/stop and tail-pointer operations. This conclusion is limited to that callback path and should be revisited only if the final 6.18 platform data selects a different DMA ops implementation.

## 2. Descriptor completion and reclaim

The 6.1.116 and 6.18.63 `stmmac_tx_clean()` paths retain the same functional order:
1. inspect the current descriptor status;
2. stop reclaim while DMA OWN remains set;
3. execute `dma_rmb()` after observing OWN cleared;
4. account the last-segment TX status;
5. unmap the saved DMA mapping using `DMA_TO_DEVICE`;
6. clean/release the descriptor;
7. release the skb and advance `dirty_tx`;
8. wake a stopped queue when sufficient descriptors are available.

6.18 reorganizes statistics into per-queue synchronized counters and adds XSK metadata completion handling. Those changes do not alter the ordinary skb's OWN test, DMA read barrier, unmap, or descriptor release order.

## 3. Completion interrupt/coalescing: a real behavior difference, not a proven TX blocker

6.18 adds `!netdev_xmit_more()` to the decision for setting the TX interrupt-on-completion bit. This is a batching-aware policy change. For a standalone single-frame submission, it tends to request completion promptly rather than waiting only for the frame threshold. The existing four-version D3-4 audit also records the TX coalescing timer default change from 1000 us to 5000 us and its changed arm/NAPI conditions.

These differences can change completion/reclaim timing and observability. They do not change the initial DMA address, descriptor payload length, OWN handoff, or tail-pointer kick. No historical evidence currently shows a Panther TX ring stuck because completion was delayed, so this remains a secondary completion-timing item, not a root-cause claim.

## 4. DWMAC4 TX channel initialization

The compared `dwmac4_dma_init_tx_chan()` implementations both:
- read the TX channel control register;
- program TX PBL;
- set OSP;
- program the upper DMA base address when 64-bit addressing/EAME is enabled;
- program the lower TX descriptor-ring base address.

6.18 expresses the PBL field with `FIELD_PREP()` and routes register offsets through the newer `dwmac4_addrs` abstraction. The functional fields are equivalent at the helper level. A final Panther-specific proof that the 6.18 platform data selects the default register-offset path is still required before calling the entire DMA register map equivalent; do not infer this solely from the 6.1.174 report.

## 5. Findings classification

### No TX-root-cause regression found in this pass
- Ordinary linear skb still uses DMA API mapping in `DMA_TO_DEVICE` direction and checks mapping failure.
- DWMAC4 descriptor address/length/FIRST/LAST/OWN encoding and OWN publication barrier remain present.
- TX completion still observes OWN, applies `dma_rmb()`, unmaps and releases in the same functional order.
- 6.18's source-order changes improve mapping-failure bookkeeping and do not omit the ordinary TX handoff.
- Statistics layout changes do not affect packet handoff.

### Real but conditional/secondary differences
- `netdev_xmit_more()`-aware interrupt-on-completion selection and TX coalescing timing changes can affect completion latency.
- 6.18 DWMAC4 DMA register-offset abstraction needs Panther default-path confirmation.
- Non-linear skb/fragment ordering changed, but the planned ABCD frame is deliberately linear and fragment-free.
- GSO/TSO dispatch differs, but the planned 64-byte test frame is non-GSO.

### Not established
- No 6.18.63 runtime GMAC probe, netdev open, DMA init, or TX attempt has occurred.
- No evidence yet shows whether DMA obtains bus access and fetches the descriptor on Panther.
- No evidence yet distinguishes DMA completion from MAC/RGMII/PHY/line-side transmission.
- Therefore no 6.18 TX root cause has been established.

## 6. Project-A next step

Do not expand Patch A/B into a broad robustness rewrite based on generic concerns. First finish the narrow Panther-specific comparison of:
1. 6.18 DWMAC4 register-offset selection/default path and DMA address width against the final 6.18 config/platform data;
2. TX queue/channel mapping and DMA channel 0 initialization values that are actually used by Panther;
3. exact first-open DMA start path only to the extent needed to interpret the later ABCD trace.

Then proceed with the existing gated sequence. When authorized G5-A1 is executed, keep it probe-only. G6-A (interface open/DMA init) and G6-B (one 64-byte frame) remain separate gates. The ABCD acceptance still requires an independent peer capture; driver counters or descriptor completion alone do not prove line-side TX.

## 7. Reused reports (do not repeat)

- `PANTHER-X2-B2-0-DIRECTION-3-STMMAC-DWMAC4-DMA-AUDIT-20261125.md`
- `PANTHER-X2-B2-0-DIRECTION-3-D3-4-TX-DESCRIPTOR-REMAINING-BRANCHES-20261125.md`
- `PANTHER-X2-B2-1-TX-ABCD-END-TO-END-DATA-PATH-TRACE-PROTOCOL-20261125.md`
- `PANTHER-X2-STABLE-116-174-STMMAC-TX-CORE-DIFF-20261119.md`
- `PANTHER-X2-STMMAC-TX-DMA-MAPPING-DESCRIPTOR-OWNERSHIP-116-VS-174-20261119.md`
- `PANTHER-X2-GOLDEN-DTB-CROSSCHECK-6.1.65-6.1.116-20261120.md`
- `PANTHER-X2-G0-GOLDEN-65-116-PMIC-PHY-SOURCE-COMMONALITY-20261127.md`

## 8. Safety

Read-only source comparison only. No build, flash, reboot, hardware register access, GMAC enable, interface open, DMA start, packet transmission, or Project-B retest was performed.
