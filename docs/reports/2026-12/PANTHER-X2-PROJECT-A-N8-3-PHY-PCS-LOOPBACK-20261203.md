# Panther X2 Project A — N8-3 RTL8211F PHY PCS loopback helper (2026-12-03)

## Decision

N8-3 is implemented as a copy-only overlay for the existing 3E_DATA environment. It does not require rebuilding the complete SU08G image. The user can add the overlay files to the existing 3E_DATA partition while preserving the current boot payload and evidence.

## Confirmed 3E integration points

- The existing 3E image boots a RAM initramfs, mounts SU08G 3E_DATA read-write, enters the offline ARM64 Debian rootfs, and starts the 3E shell.
- The existing 3E Dockerfile installs `kmod`, `python3`, `iproute2`, and `ethtool`; the environment already includes the basic facilities needed for loading an external helper and sending a raw Ethernet frame.
- The 3E baseline already identifies PHY ID `0x001cc916` and driver `RTL8211F Gigabit Ethernet`.
- The helper is delivered under `3e/n8-3/`; it is not added to the automatic startup script.

## Frozen kernel provenance

- G5-A2 kernel build run: `46799140824`.
- Kernel source: `unifreq/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`.
- Kernel config SHA-256: `aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`.
- Exact source patch set is retrieved from G5-A2 definition commit `39d4344a9c94b0150cc8c55179cd37989d8cef77` and checked against the G5-A2 `SOURCE-LOCK.txt`.
- The frozen G5-A2 artifact contains Image, vmlinux, System.map and config, but not a prepared external-module build tree or Module.symvers. The N8-3 workflow therefore recreates the exact patched kernel build and generates a genuine Module.symvers by building kernel modules. It does not reuse the known-incomplete published headers archive.
- `CONFIG_MODULES=y`, `CONFIG_MODULE_UNLOAD=y`; `CONFIG_MODVERSIONS` is disabled in the frozen config.

## Helper behavior

- Loads inert; no automatic PHY state change.
- Verifies the expected PHY ID and driver before enabling.
- Requires interface UP, carrier present, autoneg enabled and 1000Mbps Full Duplex.
- Calls phylib `phy_loopback(phydev, true, SPEED_1000)`; no raw MDIO writes.
- Reads BMCR back to verify loopback bit 14 and BMSR link status.
- Disable uses phylib `phy_loopback(phydev, false, 0)`, with a generic phylib cleanup fallback only if activation failed before phylib committed its loopback state.
- Verifies BMCR loopback bit clear, autoneg bit restored, phylib loopback state clear, and original speed/duplex/autoneg values.
- Pins the module while enabled or while cleanup is incomplete, preventing an ordinary unload before restoration.
- The Python AF_PACKET probe sends exactly one 64-byte Ethernet frame and counts only an exact matching `PACKET_HOST` receive. `PACKET_OUTGOING` is discarded.

## Build and hardware status

- Repository changes: helper source, single-frame probe, guarded runner, CI build workflow and this report.
- CI build result: pending.
- Runtime module load: not performed.
- PHY PCS loopback: not enabled.
- Test frames: none sent.
- TF/eMMC writes: none.
- No hardware access or network-service changes were performed.

## Next controlled step

Complete the CI build and strict modpost audit. If the artifact passes, deliver the copy-only overlay. Hardware execution remains a separate step requiring explicit confirmation because it briefly interrupts Ethernet link and writes the PHY BMCR loopback control bit through phylib.
