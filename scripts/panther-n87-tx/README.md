# N8-7 N87M one-shot sender and peer-capture tools

This directory contains the N8-7 test-frame sender, offline pcap verifier, and macOS capture fixture. These are separate from the legacy 64-byte ABCD/N85T tools.

## Fixed frame contract

One Ethernet-II frame, exactly 1514 bytes excluding FCS:

| Absolute frame bytes | Length | Value |
|---|---:|---|
| 0–5 | 6 | ff:ff:ff:ff:ff:ff broadcast destination |
| 6–11 | 6 | current MAC address read from the selected interface |
| 12–13 | 2 | EtherType 0x88b5 |
| 14–17 | 4 | ASCII N87M |
| 18–21 | 4 | 00 00 00 00 reserved |
| 22–25 | 4 | big-endian sequence 00 00 00 01 |
| 26–1513 | 1488 | deterministic filler: frame[i] = (i * 37 + 0xa5) & 0xff |

The C sender and Python verifier use the same byte offsets and filler formula. The kernel matcher checks only the first 26 bytes; it does not copy the 1514-byte skb.

## Sender

panther-n87-tx.c builds the frame and calls sendto() exactly once.

Safety properties:
- --interface is mandatory; there is no default interface.
- Reads only /sys/class/net/<iface>/{ifindex,address,flags}.
- Refuses an administratively DOWN interface and refuses loopback.
- Does not change interface flags, MAC/IP addresses, routes, or services.
- Contains one sendto() call, with no loop and no retry.
- A complete 1514-byte sendto() result means only boundary_A=PASS; it does not prove wire delivery.

Build artifact: panther-x2-project-a-n87-one-shot-tools-static-aarch64 (AArch64 static ELF).

Usage on the already-configured Panther interface:

    sudo ./panther-n87-tx-aarch64 --interface eth0

Run --self-test for offline frame-format validation. It does not open a socket or transmit.

## iMac capture

Start the capture before the Panther sender:

    bash capture-n87-macos.sh <macOS-interface> <new-output.pcap>

The script refuses to overwrite an existing file and does not alter network configuration. Its BPF filter matches EtherType, marker, reserved bytes, and sequence 1. tcpdump summary output on Ctrl-C includes capture/drop statistics; retain that terminal output with the pcap.

Do not guess the iMac interface name. Confirm the active Ethernet interface and same Layer-2/VLAN path before capture. No package installation is performed by this script.

## Offline pcap verification

    python3 verify-n87-pcap.py --pcap <capture.pcap> --source-mac <Panther-eth0-MAC>

The verifier supports classic pcap (microsecond/nanosecond, little/big endian), Ethernet link type, and requires exactly one complete N87M frame. It verifies:
- captured/original length equality and 1514-byte frame length;
- broadcast destination, EtherType, N87M marker, zero reserved bytes;
- sequence 1, optional expected source MAC;
- every deterministic filler byte;
- SHA-256 of the complete captured Ethernet frame.

Pcapng is not supported. --self-test creates and verifies a synthetic pcap offline.

## Trace collection and evidence interpretation

Enable both trace events before the one-shot attempt:
- stmmac_n87_tx: G1/G2/G3 and terminal drop/failure stages.
- stmmac_n87_g4: up to 20 G4 MMIO samples.

Stage values in stmmac_n87_tx:
1. G1 marker claimed after TX ring availability check.
2. Head DMA mapping.
3. Fragment DMA mapping.
4. Descriptor OWN handoff.
5. DMA-start callback rc, Tail callback rc, 64-bit Tail calculation, u32 argument, Tail register readback.
6. EST max-SDU drop before ring claim.
7. DMA mapping failure.
8. G3 OWN-clear completion after dma_rmb().
9. Driver reclaim after descriptor release.

G4 samples are read-only and are emitted after Tail flush returns but before the TX timer is armed. Each sample records ktime_get_ns() and the five register values. The 20 samples are a maximum burst, not a fixed 1µs periodic guarantee.

Before and after the attempt, preserve tracefs per-CPU ring-buffer entries/overrun/dropped statistics. If the trace buffer reports loss, absence of an event is inconclusive. Save the full trace, sender stdout/stderr, iMac tcpdump summary, pcap, and pcap SHA-256 as one evidence set.

## One-shot operating sequence

1. Confirm the intended Panther interface is already UP and the link is in its expected baseline state; do not reconfigure it as part of this tool.
2. Start iMac capture and confirm it is listening on the intended interface.
3. Enable both trace events and capture pre-test ring-buffer statistics.
4. Manually invoke the sender once on Panther.
5. Stop capture immediately after the attempt; collect post-test ring-buffer statistics and the full trace.
6. Run the offline pcap verifier and retain all outputs.
7. Do not repeat automatically. If the result is inconclusive, analyze the evidence and propose a separate minimal follow-up.

This directory does not install software, change network settings, touch storage, or execute a hardware test. The sender must only be invoked as part of the approved N8-7 one-shot sequence.
