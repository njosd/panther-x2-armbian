# 3E BL-2 — tool baseline

BL-2 inherits the complete offline ARM64 Debian tool environment from 3E BL-1
and adds N8-5 sender, UART helpers and common binary/evidence utilities. BL-2
is the default tools baseline for subsequent Project A test packages.

## UART tools
- panther-uart-terminal.py: Mac interactive terminal; revised version is not yet hardware-validated.
- uart-autoboot-interrupt.py: reconstructed from recorded operation, not byte-identical source.
- uart-file-transfer.py: ASCII-framed stop-and-wait transfer, per-chunk ACK, size and SHA-256 validation, safe basename and atomic rename. Manual only; max 64 MiB, 48-byte chunks. Not yet validated on Panther UART. Test harmless files first.

## N8-5 sender
n85-tx-once --self-test is offline. --check-only opens AF_PACKET but sends nothing. --send-once transmits exactly one frame and requires explicit operator authorization. No mode runs automatically.

## General tool groups
- Network: iproute2, ethtool, tcpdump, trace-cmd, strace, iperf3
- Binary/filesystem: file, xxd, hexdump, od, sha256sum, readelf, objdump, nm, e2fsprogs, util-linux, archive tools
- Board inventory: dtc/fdtget/fdtput, mmc-utils, lsusb, lspci, DRM modetest
- Scripting: Python 3 and pyserial

The UART transfer helper does not flash media and must not be used to overwrite boot files or write eMMC.
