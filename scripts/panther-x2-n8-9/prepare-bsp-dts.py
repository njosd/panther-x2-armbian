#!/usr/bin/env python3
"""Create the minimal Panther X2 board-DTS adaptation for the 6.1.99 RK35xx BSP tree.

Arguments:
  prepare-bsp-dts.py <general-source-root> <bsp-source-root>

This only edits the checked-out source trees used by CI. It never accesses a device.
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


def extract_block(text: str, label: str) -> tuple[int, int, str]:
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
                return match.start(), end, text[match.start():end]
    raise RuntimeError(f"unterminated &{label} block")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: prepare-bsp-dts.py <general-source-root> <bsp-source-root>")

    general = Path(sys.argv[1]).resolve()
    bsp = Path(sys.argv[2]).resolve()

    rel_board = Path("arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts")
    rel_makefile = Path("arch/arm64/boot/dts/rockchip/Makefile")
    rel_rk356x = Path("arch/arm64/boot/dts/rockchip/rk356x.dtsi")
    rel_rk3566 = Path("arch/arm64/boot/dts/rockchip/rk3566.dtsi")

    source_board = general / rel_board
    target_board = bsp / rel_board
    target_makefile = bsp / rel_makefile
    rk356x = (bsp / rel_rk356x).read_text()
    rk3566 = (bsp / rel_rk3566).read_text()

    require(source_board.is_file(), f"general Panther DTS missing: {source_board}")
    require(not target_board.exists(), f"BSP target DTS already exists; refusing to overwrite: {target_board}")
    require(target_makefile.is_file(), f"BSP Rockchip DTS Makefile missing: {target_makefile}")

    # Prove the BSP's RK3566 DWC3 node is the USB2-only equivalent at the same MMIO address.
    require(re.search(r"usbdrd30\s*:\s*usbdrd\s*\{", rk356x) is not None,
            "BSP rk356x.dtsi lacks usbdrd30 parent")
    require(re.search(r"usbdrd_dwc3\s*:\s*usb@fcc00000", rk356x) is not None,
            "BSP usbdrd_dwc3 is not at the original 0xfcc00000 controller address")
    require(re.search(r"&usbdrd_dwc3\s*\{[\s\S]*?phys\s*=\s*<\s*&u2phy0_otg\s*>", rk3566) is not None,
            "BSP rk3566.dtsi does not connect usbdrd_dwc3 to u2phy0_otg")
    require(re.search(r"&usbdrd_dwc3\s*\{[\s\S]*?maximum-speed\s*=\s*\"high-speed\"", rk3566) is not None,
            "BSP rk3566.dtsi does not constrain usbdrd_dwc3 to high-speed")

    board_text = source_board.read_text()
    start, end, original_usb = extract_block(board_text, "usb_host0_xhci")
    require('dr_mode = "host";' in original_usb, "original Panther DWC3 node is not configured as host")
    require('status = "okay";' in original_usb, "original Panther DWC3 node is not enabled")
    require(board_text.count("&usb_host0_xhci") == 1, "expected exactly one usb_host0_xhci reference")

    bsp_usb = '''&usbdrd30 {
        status = "okay";
};

&usbdrd_dwc3 {
        dr_mode = "host";
        status = "okay";
};'''

    adapted = board_text[:start] + bsp_usb + board_text[end:]
    require("&usb_host0_xhci" not in adapted, "unresolved general-only USB label remains")
    require("&usbdrd30" in adapted and "&usbdrd_dwc3" in adapted,
            "BSP DWC3 parent/child overrides were not inserted")
    require("&usbhost30" not in adapted and "&usbhost_dwc3" not in adapted,
            "OTG1 host controller must not be enabled by this adaptation")
    require("&usb2phy0" in adapted and "&u2phy0_host" in adapted and "&u2phy0_otg" in adapted,
            "original USB2 PHY0 board configuration was unexpectedly lost")

    target_board.parent.mkdir(parents=True, exist_ok=True)
    target_board.write_text(adapted)

    makefile_text = target_makefile.read_text()
    dtb_line = "dtb-$(CONFIG_ARCH_ROCKCHIP) += rk3566-panther-x2.dtb"
    require("rk3566-panther-x2.dtb" not in makefile_text,
            "Panther X2 DTB Makefile entry already exists; refusing duplicate")
    if not makefile_text.endswith("\n"):
        makefile_text += "\n"
    target_makefile.write_text(makefile_text + dtb_line + "\n")

    manifest = bsp / "N8-9-DTS-ADAPTATION.txt"
    manifest.write_text(
        "status=SOURCE_TREE_PATCHED_NOT_YET_DTC_VERIFIED\n"
        "source_board_repo=unifreq/linux-6.1.y\n"
        "target_board_repo=unifreq/linux-6.1.y-rockchip\n"
        "usb_mapping=usb_host0_xhci@0xfcc00000 -> usbdrd30/usbdrd_dwc3@0xfcc00000\n"
        "usb2_phy=u2phy0_otg / usb2phy0\n"
        "maximum_speed=high-speed\n"
        "dr_mode=host\n"
        "otg1_usbhost30=not_enabled\n"
        f"source_board_sha256={sha256(source_board)}\n"
        f"adapted_board_sha256={sha256(target_board)}\n"
        f"adapted_makefile_sha256={sha256(target_makefile)}\n"
    )

    print("N8-9 BSP Panther DTS adaptation: PASS (source edits only)")
    print(f"board_dts={target_board}")
    print(f"board_sha256={sha256(target_board)}")
    print(f"makefile_sha256={sha256(target_makefile)}")
    print("DTC_COMPILE=NOT_RUN")


if __name__ == "__main__":
    main()
