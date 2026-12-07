#!/usr/bin/env python3
"""Prepare only the Panther X2 board DTS needed for N8-9 Ethernet/TF testing.

Usage: prepare-bsp-dts.py <general-source-root> <bsp-source-root>

The A DTS is copied into B. The sole general-only label that blocks B's DT
compilation is the USB xHCI overlay; USB is outside this test's scope, so that
overlay is omitted rather than ported. Ethernet, MMC/TF and UART board
definitions are retained unchanged. No hardware is accessed.
"""
from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def remove_block(text: str, label: str) -> tuple[str, str]:
    match = re.search(r"(?m)^\s*&" + re.escape(label) + r"\s*\{", text)
    if not match:
        raise RuntimeError(f"missing &{label} block")
    opening = text.find("{", match.start())
    depth = 0
    for pos in range(opening, len(text)):
        if text[pos] == "{":
            depth += 1
        elif text[pos] == "}":
            depth -= 1
            if depth == 0:
                end = pos + 1
                if end < len(text) and text[end] == ";":
                    end += 1
                return text[:match.start()] + text[end:], text[match.start():end]
    raise RuntimeError(f"unterminated &{label} block")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: prepare-bsp-dts.py <general-source-root> <bsp-source-root>")
    general, bsp = (Path(x).resolve() for x in sys.argv[1:])

    rel_board = Path("arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts")
    rel_makefile = Path("arch/arm64/boot/dts/rockchip/Makefile")
    source_board, target_board = general / rel_board, bsp / rel_board
    target_makefile = bsp / rel_makefile

    require(source_board.is_file(), f"general Panther DTS missing: {source_board}")
    require(not target_board.exists(), f"refusing to overwrite existing BSP DTS: {target_board}")
    require(target_makefile.is_file(), f"BSP DTS Makefile missing: {target_makefile}")

    board_text = source_board.read_text()
    require(board_text.count("&usb_host0_xhci") == 1,
            "expected exactly one general-only USB xHCI overlay")
    adapted, removed_usb = remove_block(board_text, "usb_host0_xhci")
    require("&usb_host0_xhci" not in adapted, "unresolved USB xHCI label remains")

    # Preserve the Ethernet, TF/MMC and UART board definitions byte-for-byte
    # within the copied DTS; this script makes no network/clock/pinctrl edits.
    for label in ("gmac1", "sdhci", "uart2"):
        require(re.search(r"&" + label + r"\s*\{", adapted) is not None,
                f"expected Panther board override &{label} is missing")

    target_board.parent.mkdir(parents=True, exist_ok=True)
    target_board.write_text(adapted)

    makefile_text = target_makefile.read_text()
    dtb_line = "dtb-$(CONFIG_ARCH_ROCKCHIP) += rk3566-panther-x2.dtb"
    require("rk3566-panther-x2.dtb" not in makefile_text,
            "Panther X2 DTB Makefile entry already exists")
    target_makefile.write_text(makefile_text.rstrip() + "\n" + dtb_line + "\n")

    manifest = bsp / "N8-9-DTS-ADAPTATION.txt"
    manifest.write_text(
        "status=SOURCE_TREE_PREPARED_NOT_DTC_VERIFIED\n"
        "scope=ETHERNET_TF_UART_ONLY\n"
        "source_board_repo=unifreq/linux-6.1.y\n"
        "target_board_repo=unifreq/linux-6.1.y-rockchip\n"
        "usb_xhci_overlay=omitted_out_of_scope_unresolved_general_label\n"
        "ethernet_sdhci_mmc0_tf_uart_overrides=preserved_from_pinned_general_board_dts\n"
        f"source_board_sha256={sha256(source_board)}\n"
        f"removed_usb_overlay_sha256={hashlib.sha256(removed_usb.encode()).hexdigest()}\n"
        f"adapted_board_sha256={sha256(target_board)}\n"
        f"adapted_makefile_sha256={sha256(target_makefile)}\n"
    )
    print("N8-9 BSP board DTS preparation: PASS (source edits only)")
    print(f"board_dts={target_board}")
    print(f"board_sha256={sha256(target_board)}")
    print(f"makefile_sha256={sha256(target_makefile)}")
    print("USB=OUT_OF_SCOPE; USB_XHCI_OVERLAY_OMITTED")
    print("DTC_COMPILE=NOT_RUN")


if __name__ == "__main__":
    main()
