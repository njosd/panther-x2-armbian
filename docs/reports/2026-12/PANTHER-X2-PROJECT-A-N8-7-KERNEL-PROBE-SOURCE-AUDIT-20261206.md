# N8-7 kernel probe source audit — fixed 6.18.63 source

- Date: 2026-12-06
- Kernel repository: `ophub/linux-6.18.y`
- Kernel commit: `aee4e352a15d636cbc484f56819c6e59474dfd9f`
- Scope: source-only audit; no kernel patch or hardware operation in this report.

## Verified source identities

| File | Blob SHA |
|---|---|
| `stmmac_main.c` | `d96ab66401ba90535c18674ac69e0c248ac14249` |
| `descs.h` | `0af819a98fdab582333b6ccf8eb2c1467ff3d810` |
| `dwmac4_descs.c` | `c6a8f8d73501504319da30cfe7b9b20f911fd222` |
| `dwmac4_dma.h` | `43b036d4e95bdde882ab79e57e7cf6e0b9cb2e39` |
| `dwmac4_lib.c` | `a0249715fafafdf8c93d1535a15b73daed1168cb` |
| `hwif.h` | `8ae95e91a36ab4ab54684891a6bec8449b920f30` |

## G1 — marker match

`stmmac_xmit()` is at line 4856. Its entry has the skb, queue mapping, `skb_headlen()`, and `skb_shinfo(skb)->nr_frags`. Use `skb_copy_bits(skb, 0, header, 22)` to avoid assuming that all marker bytes are linear. Match only:
- skb length exactly 1514;
- EtherType bytes 12–13 = `88 b5`;
- bytes 14–17 = `N87M`;
- bytes 18–21 = `00 00 00 01`.

The probe should be read-only and should not alter skb contents, checksum/offload state, or queue selection. GSO takes a separate path before the normal descriptor setup; a GSO skb with this marker must be reported as a separate path rather than silently treated as normal G2 evidence.

## G2 — mapping and descriptor lifecycle

In `stmmac_xmit()`:
- linear mapping is at lines 4932–4935; the returned DMA address is valid only after `dma_mapping_error()` is false;
- fragment mappings are at lines 4983–4986;
- `stmmac_set_tx_dma_last_segment()` is called for the final descriptor;
- the skb pointer is stored only at `tx_q->tx_skbuff[entry]` for the final descriptor (line 5001);
- `cur_tx` advances at line 5037;
- first-descriptor ownership is handed over at line 5065.

The base descriptor is `struct dma_desc { __le32 des0, des1, des2, des3; }`. Do not decode a generic OWN bit by guessing descriptor format: this path may use enhanced/alternate descriptor modes. Prefer the existing descriptor status/owner helpers and record their returned status/descriptor words where their semantics are known. The probe must record first and last ring indices and fragment count so a multi-descriptor skb cannot be mistaken for a one-descriptor packet.

## G3 — completion and reclaim

`stmmac_tx_clean()` is at line 2861. It reads descriptor status, exits if `tx_dma_own` remains set, increments the completion count, then executes `dma_rmb()` at line 2906. The skb pointer is loaded from the current descriptor slot before this check. Only the last segment has the skb pointer, and the existing code only processes frame completion when `!(status & tx_not_ls)`.

Therefore the N8-7 completion event must be emitted only when:
1. the current slot contains the matching N87 skb;
2. OWN is clear according to the existing status helper;
3. `dma_rmb()` has executed;
4. this is the last segment (`tx_not_ls` clear).

Record the returned status and error classification before unmap/free. Do not retain the skb pointer after this point.

## G4 — immediate post-tail snapshot

The actual DW MAC4 TX tail write is in `dwmac4_set_tx_tail_ptr()` in `dwmac4_lib.c`:
`writel(tail_ptr, ioaddr + DMA_CHAN_TX_END_ADDR(dwmac4_addrs, chan))`.

The function is `void`; there is no callback return code to inspect. Register definitions confirmed:
- `GMAC_DEBUG` offset `0x114`;
- `GMAC_DEBUG_TPESTS` bit 16;
- `GMAC_DEBUG_TFCSTS_MASK` bits 18:17;
- `MTL_CHAN_TX_DEBUG(addrs, q)` uses the platform's `dwmac4_addrs`;
- `DMA_CHAN_TX_CONTROL(addrs, q)` uses the same platform address override.

The most maintainable way to associate a single snapshot with the marker is to pass an explicit probe boolean through the normal TX flush/tail-update call path, or to take the snapshot immediately after that target skb's flush returns. Do not add a global “next tail write” flag: it can be consumed by another queue or concurrent packet. If the snapshot is placed after the callback returns in the target skb's synchronous xmit path, document that it is immediately post-write but not instruction-adjacent to the MMIO write. No delay or polling loop is justified.

## G5/G6/G7

- G5 must not read reset-on-read MMC counters to manufacture a delta. If no already-accumulated software counter provides the requested distinction, preserve UNKNOWN.
- G6 reuses the established 1Gbps/Full link evidence; no MDIO access in the packet path.
- G7 helper and verifier are now present in the N8-7 branch. The verifier accepts classic Ethernet pcap only and requires exactly one exact 1514-byte marker frame.

## Implementation guardrails

- Do not instrument TSO/GSO as though it were the normal single-skb descriptor path.
- Do not read DMA channel status registers whose semantics are not documented as passive status.
- Do not alter PHY, MDIO, EEE, GRF, CRU, pinctrl, clock, queue, DMA or MAC configuration.
- Keep probes conditional on the exact N87 marker; do not add continuous tracing.
- Kernel patch must be checked against this exact source commit and compiled in CI before any media image is prepared.
