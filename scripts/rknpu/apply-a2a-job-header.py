#!/usr/bin/env python3
"""Apply A2a job lifetime completion field to the pinned RKNPU job header."""

from __future__ import annotations

import argparse
from pathlib import Path

INCLUDE_ANCHOR = "#include <linux/irq.h>\n"
WORK_ANCHOR = "\tstruct work_struct cleanup_work;\n"
INCLUDE_NEW = INCLUDE_ANCHOR + "#include <linux/completion.h>\n"
WORK_NEW = WORK_ANCHOR + "\tstruct completion schedule_done;\n"

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("header", type=Path)
    args = parser.parse_args()

    text = args.header.read_text()
    if text.count(INCLUDE_ANCHOR) != 1:
        raise SystemExit("expected exactly one linux/irq.h include anchor")
    if text.count(WORK_ANCHOR) != 1:
        raise SystemExit("expected exactly one cleanup_work field anchor")
    if "#include <linux/completion.h>" in text:
        raise SystemExit("completion header already included")
    if "struct completion schedule_done;" in text:
        raise SystemExit("schedule_done field already exists")

    if args.check:
        print("A2a job-header anchors matched exactly once.")
        return 0

    text = text.replace(INCLUDE_ANCHOR, INCLUDE_NEW, 1)
    text = text.replace(WORK_ANCHOR, WORK_NEW, 1)
    args.header.write_text(text)
    print("Applied A2a job-header completion field.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
