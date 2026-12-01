# G6-B N3 tracefs runtime audit — event formats and probe visibility

- Date: 2026-12-01
- Target: Panther X2, G6-B RAM-only initramfs, Linux 6.18.63+
- Scope: user-supplied runtime output; temporary tracefs mount, metadata reads, and unmount only
- Status: **N3 COMPLETE** for tracefs mountability, event-format inspection, candidate symbol visibility, and cleanup. **N4 remains HOLD** pending separate authorization to register probes/events.

## 1. Event format verification

The user mounted tracefs at `/sys/kernel/tracing` and read the format files for all seven planned events. All seven were present and their runtime field layouts were readable:

| Event | Runtime fields relevant to G6-B |
|---|---|
| `net:net_dev_queue` | `skbaddr`, `len`, dynamic `name`, `net_cookie` |
| `net:net_dev_start_xmit` | dynamic `name`, `queue_mapping`, `skbaddr`, `protocol`, `ip_summed`, `len`, `data_len`, VLAN/GSO/header metadata, `net_cookie` |
| `net:net_dev_xmit` | `skbaddr`, `len`, signed `rc`, dynamic `name`, `net_cookie` |
| `dma:dma_map_phys` | dynamic `device`, `phys_addr`, `dma_addr`, `size`, `dir`, `attrs` |
| `dma:dma_unmap_phys` | dynamic `device`, `addr`, `size`, `dir`, `attrs` |
| `skb:consume_skb` | `skbaddr`, `location` |
| `skb:kfree_skb` | `skbaddr`, `location`, `rx_sk`, `protocol`, `reason` |

The runtime formats agree with the planned correlation fields from the fixed 6.18.63 source audit. In particular, `net_dev_start_xmit` and `net_dev_xmit` both expose `skbaddr`, allowing the same skb to be followed across the ndo_start_xmit call boundary.

Important limits:
- DMA map/unmap events do not expose `skbaddr`; correlate only with a strictly isolated single-frame window, device, PID/time, size, DMA address and descriptor evidence. Do not claim a direct skb-to-DMA pointer relationship from these events alone.
- `net_dev_xmit.rc` reports the driver callback return code, not physical transmission success.
- `consume_skb` / `kfree_skb` report skb lifecycle, not remote reception.
- `dma_map_phys` reports a mapping event/result; it does not prove the MAC fetched the descriptor.

## 2. Runtime function-symbol visibility

The user read `/proc/kallsyms`; these exact symbols were present:

| Symbol | Runtime type | Result |
|---|---|---|
| `stmmac_xmit` | `t` | present |
| `dwmac4_set_tx_owner` | `t` | present |
| `dwmac4_wrback_get_tx_status` | `t` | present |
| `dwmac4_set_tx_tail_ptr` | `T` | present |
| `dwmac4_dma_start_tx` | `T` | present |
| `stmmac_tx_clean` exact name | — | no exact match in supplied output |

The absent exact `stmmac_tx_clean` match is not proof that the implementation is absent. The bound G5-A2 build records the optimized symbol `stmmac_tx_clean.constprop.0`; it is conditional/secondary for this first pass and should only be added if completion/reclaim evidence requires it.

The observed runtime symbols are consistent with the G5-A2 vmlinux/System.map lineage already bound to the G6-B candidate Image. This increases confidence in symbol-name selection but does not establish kprobe registration success.

## 3. Runtime tracing interface limitations

- `/sys/kernel/tracing/kprobe_events` exists (mode `0640`).
- `/sys/kernel/tracing/available_filter_functions` does not exist.
- `/sys/kernel/btf/vmlinux` does not exist.
- The shell lacks the `[` applet; the attempted `[ -r ... ]` check failed with `[: not found`. This is an initramfs applet limitation, not a kernel tracing failure.
- Function-filter enumeration is unavailable in this runtime; this does not prove that kprobe event registration is impossible.
- BTF is unavailable at that path; the existing same-build DWARF5/vmlinux evidence remains the source for structure offsets and function ABI.

The presence of `kprobe_events` is only evidence that the control interface is exposed. It does not prove that the parser accepts the proposed definitions, that target functions pass kprobe blacklist checks, or that probes fire.

## 4. Cleanup and safety result

The user successfully unmounted tracefs. Final `/proc/mounts` contained only rootfs, proc, and sysfs. No tracefs/debugfs mount remained.

No trace event was enabled, no kprobe was registered, no interface state changed, no packet was sent, and no persistent filesystem or block device was accessed.

## 5. N4 static probe set — retain the already audited minimum

Reuse the exact same-build candidate definitions in the existing N2 golden/community crosscheck report §15. Do not expand the first pass:

1. `stmmac_xmit` entry: skb pointer, net_device pointer, skb len/data_len/data pointer, using the already bound G5-A2 DWARF offsets.
2. `dwmac4_set_tx_owner` return: descriptor pointer and DES0–DES3 after software sets OWN.
3. `dwmac4_set_tx_tail_ptr` return: priv, ioaddr, tail_ptr, channel parameters.
4. `dwmac4_wrback_get_tx_status` return: descriptor pointer, DES3, and return status.

Seven static events remain the first-pass set: the three net events, two DMA map/unmap events, and two skb lifecycle events.

Do not initially add `stmmac_tx_clean.constprop.0`, `dma_map_page_attrs`, `dwmac4_dma_start_tx`, IRQ/NAPI, FBE, debugfs descriptor snapshots, function tracer, or extra userspace tracing tools. Add a conditional point only if the first-pass same-frame trace demonstrates a specific evidence gap.

The proposed event definitions are documented in §15 of `2026-12-01-N2-golden-and-community-crosscheck.md`; they are design text only and must not be copied/executed until N4 is separately authorized.

## 6. Node transition

- N3: **COMPLETE** — tracefs mountability, all seven event formats, candidate kallsyms visibility, kprobe control-file presence, and clean unmount are verified.
- N4: **HOLD** — next action is a separately authorized no-send probe registration/parser/output/cleanup test. It must not bring eth0 up/down, send packets, or trigger hardware loopback.
- N5/N6/N7 remain NOT STARTED or HOLD per the implementation plan. No sender execution or packet transmission authorization is implied by N3 completion.

