# Panther X2 N8-3 — RTL8211F PHY PCS internal loopback

## Scope

N8-3 is the next distinct test after N8-2 MAC internal loopback. It exercises:

`RK3566 DWMAC TX → RGMII TX → RTL8211F PCS loopback → RGMII RX → DWMAC RX/DMA`

It does not traverse the PHY analog MDI side, magnetics, cable, or switch. A PASS validates this digital path under the tested conditions; it does not certify the analog line-side path.

## Delivery model

This is a **copy-only overlay**, not a full TF image:

- Copy the packaged `3e/n8-3/` directory into the existing SU08G `3E_DATA` partition, preserving all other files.
- No full image rebuild or Etcher operation is required to add these files.
- The module is built against the frozen G5-A2 Linux 6.18.63+ kernel source, config and complete patch set.
- The module must pass strict Kbuild modpost using a genuine `Module.symvers` generated from that exact kernel build. Undefined-symbol warnings are not suppressed.
- No file in this overlay is automatically loaded or executed at boot.

## Safety and invocation

The module loads inert. Its default `enable` parameter is false. Only an explicit write to:

`/sys/module/panther_n8_3_phy_pcs/parameters/enable`

can request PHY loopback. The helper uses the Linux phylib `phy_loopback()` API and the generic phylib cleanup path. It does not issue raw MDIO writes and does not patch `st_gmac` or the RTL8211F driver.

Before running:

1. Use the 3E BL-1 environment and confirm kernel `6.18.63+`.
2. Pause ordinary network traffic. The loopback test temporarily changes PHY link behavior.
3. Keep the isolated no-L3 baseline: no IPv4 address and no route on `eth0`.
4. Confirm `eth0` has carrier, RTL8211F PHY ID `0x001cc916`, 1000Mbps Full Duplex and autonegotiation.
5. Run as root: `/3e/n8-3/run-n8-3.sh`.

The runner loads the helper, explicitly enables loopback, sends exactly one 64-byte Ethernet frame, accepts only an exact matching `PACKET_HOST` receive, explicitly disables loopback, checks the BMCR loopback/autoneg bits and phylib state, waits for the original 1000Mbps/Full link, and unloads the helper.

`PACKET_OUTGOING` is explicitly discarded and can never count as a successful receive. The frame uses EtherType `0x88B5`, the local MAC as source and destination, and a unique payload. The 64-byte length excludes the Ethernet FCS.

## Failure handling

- The module pins itself while loopback is enabled or restoration remains incomplete. A normal `rmmod` should therefore be refused until explicit disable succeeds.
- If the disable/readback step fails, stop. Do not force-unload the module, write MDIO registers manually, change RGMII delays, or run another loopback test.
- The runner's exit cleanup makes one more explicit disable request. If restoration still fails, it leaves the helper loaded and pinned for recovery.
- The runner does not configure IP, run DHCP, send ARP, run iperf, change EEE, reset the PHY, or modify storage.

## Evidence boundary

A successful CI build proves only that the helper was cross-compiled against the matching kernel build metadata and packaged. It does not prove runtime module loading or hardware loopback. No module is loaded and no PHY loopback is enabled during CI.
