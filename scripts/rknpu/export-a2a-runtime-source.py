#!/usr/bin/env python3
"""Export the exact A2a-synthesized RKNPU runtime source used by CI."""
from __future__ import annotations
import argparse
import hashlib
import re
from pathlib import Path

JOB_FUNCTIONS = (
    "rknpu_job_alloc", "rknpu_job_free", "rknpu_job_cleanup",
    "rknpu_job_cleanup_work", "rknpu_job_schedule", "rknpu_job_next",
    "rknpu_job_commit", "rknpu_job_done", "rknpu_job_abort",
    "rknpu_job_timeout_clean", "rknpu_job_wait", "rknpu_submit",
    "rknpu_irq_handler",
)
RESET_FUNCTIONS = ("rknpu_recovery_begin", "rknpu_recovery_finish", "rknpu_soft_reset")
DEVICE_FUNCTIONS = ("rknpu_remove",)
GEM_FUNCTIONS = ("rknpu_gem_free_object", "rknpu_gem_object_destroy")

def extract_function(source: str, name: str) -> str:
    pattern = r"(?m)^[\w\s*]+\b" + re.escape(name) + r"\s*\([^;]*?\)\s*\{"
    match = re.search(pattern, source)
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
    parser.add_argument("--job", type=Path, required=True)
    parser.add_argument("--reset", type=Path, required=True)
    parser.add_argument("--device", type=Path, required=True)
    parser.add_argument("--gem", type=Path, required=True)
    parser.add_argument("--job-header", type=Path, required=True)
    parser.add_argument("--device-header", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    job = args.job.read_text()
    reset = args.reset.read_text()
    device = args.device.read_text()
    gem = args.gem.read_text()
    sections = [
        "A2a synthesized source snapshot; generated after patches 0001-0006 and A2a transformations.",
        f"job.c sha256: {hashlib.sha256(job.encode()).hexdigest()}",
        f"reset.c sha256: {hashlib.sha256(reset.encode()).hexdigest()}",
        f"drv.c sha256: {hashlib.sha256(device.encode()).hexdigest()}",
        f"gem.c sha256: {hashlib.sha256(gem.encode()).hexdigest()}",
        "", "===== JOB HEADER =====", args.job_header.read_text(),
        "===== DEVICE HEADER =====", args.device_header.read_text(),
    ]
    for name in JOB_FUNCTIONS:
        sections.extend(["", f"===== {name} =====", extract_function(job, name)])
    for name in RESET_FUNCTIONS:
        sections.extend(["", f"===== {name} =====", extract_function(reset, name)])
    for name in DEVICE_FUNCTIONS:
        sections.extend(["", f"===== {name} =====", extract_function(device, name)])
    for name in GEM_FUNCTIONS:
        sections.extend(["", f"===== {name} =====", extract_function(gem, name)])
    args.output.write_text("\n".join(sections) + "\n")
    print(args.output.read_text())
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
