#!/usr/bin/env python3
"""A2b lifecycle audit scaffolding for the pinned, synthesized RKNPU source.

This baseline mode deliberately inventories ownership-sensitive call sites; it
does not claim the pre-A2b driver is lifetime-safe. Strict ownership assertions
will be enabled together with the complete A2b behavior patch.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

FUNCTIONS = (
    "rknpu_job_alloc",
    "rknpu_job_free",
    "rknpu_job_cleanup",
    "rknpu_job_cleanup_work",
    "rknpu_job_schedule",
    "rknpu_job_next",
    "rknpu_job_done",
    "rknpu_job_abort",
    "rknpu_job_timeout_clean",
    "rknpu_job_wait",
    "rknpu_submit",
)

def extract_function(source: str, name: str) -> str:
    match = re.search(r"(?m)^[\\w\\s*]+\\b" + re.escape(name) + r"\\s*\\([^;]*?\\)\\s*\\{", source)
    if not match:
        raise ValueError(f"required function not found: {name}")
    start = source.find("{", match.start())
    depth = 0
    for pos in range(start, len(source)):
        if source[pos] == "{":
            depth += 1
        elif source[pos] == "}":
            depth -= 1
            if depth == 0:
                return source[match.start():pos + 1]
    raise ValueError(f"unterminated function: {name}")

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("inventory",), default="inventory")
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    source = args.source.read_text()
    bodies = {name: extract_function(source, name) for name in FUNCTIONS}

    print("A2b lifecycle baseline inventory (NOT a safety pass)")
    for name in FUNCTIONS:
        body = bodies[name]
        calls = sorted(set(re.findall(r"\\b(?:kfree|rknpu_job_free|rknpu_job_cleanup|schedule_work|cancel_work_sync|iommu_domain_put|wake_up_all|complete_all)\\s*\\(", body)))
        print(f"{name}: {', '.join(calls) if calls else '(no tracked calls)'}")

    cleanup_calls = len(re.findall(r"schedule_work\\s*\\(\\s*&[^;]*cleanup_work", source))
    free_calls = len(re.findall(r"\\brknpu_job_free\\s*\\(", source))
    print(f"source cleanup_work scheduling sites: {cleanup_calls}")
    print(f"source rknpu_job_free call sites: {free_calls}")
    print("A2b strict ownership checks remain intentionally pending the atomic behavior patch.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
