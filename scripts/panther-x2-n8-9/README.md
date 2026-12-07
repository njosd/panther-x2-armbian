# Panther X2 Project A — N8-9 build preparation

Status: **preparation only; no kernel build or Etcher image has been produced by this directory yet.**

## Fixed kernel sources

- A — general 6.1.134: `unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d`
- B — first complete RK35xx BSP import, 6.1.99: `unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8`
- Shared historical config source: `ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`
  - A: `kernel-config/release/general/config-6.1`
  - B: `kernel-config/release/rk35xx/config-6.1`
- Both config templates identify Arm GNU Toolchain 14.2.Rel1 / GCC 14.2.1.
- Official toolchain asset metadata: `ophub/kernel` release tag `toolchain`, size 152,227,388 bytes, SHA-256 `47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`. CI must download and independently verify this digest before use.

## Source preparation

`prepare-bsp-dts.py <general-source-root> <bsp-source-root>` copies the pinned Panther X2 DTS from A into B, maps the original `usb_host0_xhci@0xfcc00000` host override to B's `usbdrd30` / `usbdrd_dwc3@0xfcc00000` parent/child nodes, preserves USB2PHY0 references, and adds the Panther DTB to the B Rockchip DTS Makefile.

The script validates the BSP RK3566 DWC3 PHY0/high-speed definitions before editing. It only changes source checkout files; it does not access hardware. It does **not** run dtc. The resulting DTB must be built by the eventual kernel workflow and its merged `status`, `dr_mode`, `phys`, `clocks`, and `maximum-speed` properties must be checked.

The shared EHCI/OHCI → USB2PHY1 provider concern exists in the 6.1.65 golden tree and both N8-9 source lines. Do not patch only B for this network comparison; record the final merged DTB state and leave runtime USB enumeration unverified.

## Interactive test environment

- `Dockerfile` builds the ARM64 Bookworm 3E_DATA tool environment from Debian snapshot `20261201T000000Z`.
- It adds `isc-dhcp-client`, `iputils-ping`, `bind9-dnsutils`, `netcat-openbsd`; existing tools include `iproute2`, `ethtool`, `tcpdump`, `iperf3`, `kmod`, and device-tree utilities.
- `initramfs/init` reuses the existing static BusyBox applet set and calls `3e/enter-3e.sh --interactive` after mounting the SU08G TF 3E_DATA partition.
- It does not mount eMMC, automatically raise eth0, change EEE, configure IP, send ARP/ping, or emit test frames.
- The G6-A old uInitrd and BL-01 automatic startup are not reused. Build one shared N8-9 interactive uInitrd and one shared 3E_DATA tool rootfs for A/B.

## Etcher image boot chain

The prepared-only image is designed for the previously audited mixed boot chain (the current eMMC SPL is not re-read by CI):

1. existing eMMC user-area LBA64 SPL (read-only prerequisite; never written by N8-9; SHA below is a historical backup-audit reference, not re-read during N8-9 packaging);
2. TF LBA16384 JP-TvBox U-Boot proper, SHA-256 `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`;
3. TF PANTHER_BOOT kernel Image, uInitrd and Panther X2 DTB.

The Etcher image is dependent on the existing eMMC SPL and must not be described as a fully standalone bootloader image. The recorded eMMC SPL SHA is a historical backup-audit reference only; runtime/current-device identity remains unverified in N8-9. Use SU08G only; leave SN64G and eMMC untouched.

## Build policy

- One dedicated workflow dispatch for N8-9.
- Build common 3E_DATA and interactive initramfs once.
- Build A once, then B once (sequential jobs; no parallel full builds).
- Upload A's Etcher raw image before starting B, so a B failure does not discard A's result.
- Each image includes its own kernel release, config, modules, DTB, source manifest and SHA-256.
- No TF flashing or real-device test is performed by CI. User flashes SU08G and performs the controlled runtime test.
- Do not trigger the workflow until host/container dependencies, action SHAs, final configs, DTS patch and artifact inputs are frozen.
