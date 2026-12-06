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
- [x] Compile and run static ARM64 sender frame self-test under QEMU (CI run 47612117872: success).
- [ ] Kernel diagnostic patch and build workflow.
- [x] iMac capture helper and exact classic-pcap verifier added.
- [ ] SU08G package build.
- [ ] Explicit operator authorization for physical write and one-shot test.

## G7 iMac capture procedure

On the iMac, identify the wired interface with `ifconfig` (commonly `en0`, but do not assume). Start capture before the Panther one-shot send:

```sh
chmod +x scripts/panther-x2-n8-7-tx-once/imac-capture.sh
scripts/panther-x2-n8-7-tx-once/imac-capture.sh en0 ./n87-imac-en0.pcap
```

Stop tcpdump with Ctrl-C after the one-shot attempt. Verify the saved classic pcap:

```sh
python3 scripts/panther-x2-n8-7-tx-once/verify-imac-pcap.py ./n87-imac-en0.pcap
shasum -a 256 ./n87-imac-en0.pcap
```

The verifier requires Ethernet linktype, snaplen >= 1514, exactly one frame matching EtherType `0x88b5`, marker `N87M`, sequence 1, and captured/original frame length 1514. A PASS proves receipt of that exact frame at the iMac capture interface; zero or multiple matches are NOT PROVEN. The capture helper intentionally uses a broad EtherType filter so a malformed marker or sequence remains available for inspection.

## Sender CI evidence

Workflow: https://github.com/njosd/panther-x2-armbian/actions/runs/47612117872

Result: completed / success. The job cross-compiled the static ARM64 sender with warnings-as-errors, checked that no ELF interpreter is required, and ran the sender's no-send self-test under QEMU. This is tool-contract evidence only, not Panther hardware TX evidence.

## Remaining implementation boundary

The N8-7 kernel probe patch and kernel-image build are still pending. Do not flash SU08G or run `--send-once` until the kernel patch/build artifact and matching sender artifact are reviewed together. eMMC and SN64G remain out of scope.

## Kernel source audit follow-up

A fixed-commit source audit has been recorded at:
`docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-7-KERNEL-PROBE-SOURCE-AUDIT-20261206.md`

The audit confirms the exact G1/G2/G3 insertion points and descriptor lifecycle, including the skb pointer residing only on the final descriptor. It also confirms that the DW MAC4 tail-pointer callback is void and performs a direct MMIO write; no callback return value is available. G4 implementation must therefore use an explicit target-packet association and must not rely on a global one-shot flag that could be consumed by another queue or concurrent packet.

## First kernel patch slice

Added `patches/6.18.63-n8-7/0001-net-stmmac-n87-marker-g1-g3.patch`.

This is intentionally a first slice, not the complete N8-7 diagnostic:
- G1 conditionally identifies only the exact 1514-byte marker frame, using `skb_copy_bits()`.
- G3 logs completion only when the matching skb is associated with the last descriptor, after OWN is clear and `dma_rmb()` has run.
- Non-matching traffic is silent; no descriptor, DMA, PHY, MAC, queue, or register state is modified.
- G2 detailed DMA/descriptor telemetry and G4 post-tail register snapshot are not yet implemented.
- G5 remains software-counter/UNKNOWN only; G6 reuses existing link evidence; G7 helper is implemented.

The sender workflow now also checks that this patch applies to the pinned Linux commit `aee4e352a15d636cbc484f56819c6e59474dfd9f`. This is a patch-application gate, not a kernel compile. Wait for the workflow result before treating the patch as validated.
