# N8-7 diagnostic implementation — first implementation slice

- Date: 2026-12-06
- Implementation branch: `project-a-n87-n8-7-diagnostic`
- Parent branch: `project-a-n87-ready-baseline`
- Parent commit: `a9ece2ad4a0d51be3c828e48233b06be82c1743e`
- Kernel source: `ophub/linux-6.18.y` commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`

## Scope

This branch is isolated from both `main` and the N87 READY-WAIT branch. It adds the N8-7 sender contract and implementation notes; it does not alter a boot image, kernel, DTB, PHY, EEE, MDIO, GRF or CRU setting. No physical device was accessed.

The operator has clarified that the test window may pause non-test services and may end with a reboot or firmware reflash. Do not spend implementation effort on elaborate business-service preservation or rollback machinery. The only required media boundary remains SU08G only; do not touch eMMC or SN64G.

## One-frame contract

- Ethernet frame: 1514 bytes, excluding FCS.
- Destination: broadcast.
- EtherType: `0x88b5`.
- Payload marker: ASCII `N87M` at frame offsets 14–17.
- Sequence: `00 00 00 01` at offsets 18–21.
- Source MAC: eth0 MAC.
- Remaining payload: deterministic byte pattern, allowing exact pcap matching.
- Sender modes: `--self-test`, `--check-only`, `--send-once`; no default send, loop, retry or fallback transmission.
- Before sending, sender requires sysfs carrier=1, speed=1000, duplex=full.
- The iMac capture must already be running before `--send-once`.

## Probe placement — fixed source audit

1. G1: safely match EtherType, N87M and sequence in the linear skb head at `stmmac_xmit()` entry.
2. G2: log DMA map result, descriptor DMA address/length/control, OWN handoff and final tail address. A ndo return value alone is not proof of submission because some failure paths free the skb and still return NETDEV_TX_OK.
3. G4: immediately after the actual tail-pointer callback returns, snapshot:
   - `readl(ioaddr + MTL_CHAN_TX_DEBUG(priv->plat->dwmac4_addrs, 0))`
   - `readl(ioaddr + GMAC_DEBUG)`
   - `readl(ioaddr + DMA_CHAN_TX_CONTROL(priv->plat->dwmac4_addrs, 0))`
   Use Panther's platform address overrides; do not hardcode fallback offsets.
4. G3: in TX clean, after OWN is observed clear and `dma_rmb()`, correlate the still-live skb marker before unmap/free/reclaim. Do not retain a freed skb pointer.
5. G5: do not consume reset-on-read MMC counters for a diagnostic delta. Use already accumulated software counters if available; otherwise report UNKNOWN.
6. G6: reuse the existing N87 1Gbps/Full link-up observation; no MDIO read in the send path.
7. G7: iMac pcap must identify the exact marker/sequence and record capture interface, filter, drop count and pcap SHA256.

## Evidence interpretation

- G1 absent: sender/frame contract, AF_PACKET path or ndo entry mismatch.
- G1 present but G2 mapping/OWN/tail incomplete: software submission/descriptor path.
- G2 complete, G3 incomplete: DMA execution/completion/reclaim path.
- G2 complete and G3 complete, but G4 repeatedly indicates no TX protocol activity: MAC/MTL-to-GMAC transition is the next suspect; one instantaneous snapshot is contextual, not a standalone verdict.
- G4 shows GMII TX protocol activity but G7 sees no frame: narrow investigation to MAC-to-PHY interface / PHY transmit / link partner receive boundary; do not infer electrical failure from software status alone.
- G7 receives exact frame: end-to-end TX delivery proven for this one test frame.

## Current status

- [x] Isolated implementation branch created from the exact N87 READY-WAIT head.
- [x] Sender source added with fixed 1514-byte frame contract and single-send behavior.
- [ ] Compile and run host-side frame self-test.
- [ ] Kernel diagnostic patch and build workflow.
- [ ] iMac capture helper and test instructions.
- [ ] SU08G package build.
- [ ] Explicit operator authorization for physical write and one-shot test.
