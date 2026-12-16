#!/usr/bin/env python3
"""Inventory RKNPU job, GEM, DRM and platform-remove lifetime paths.

This baseline mode deliberately inventories ownership-sensitive call sites; it
does not claim the pre-A2b driver is lifetime-safe. Strict ownership assertions
will be enabled together with the complete behavior patch.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

JOB_FUNCTIONS = (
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
DRIVER_FUNCTIONS = (
    "rknpu_probe",
    "rknpu_drm_probe",
    "rknpu_drm_remove",
    "rknpu_remove",
)
GEM_FUNCTIONS = (
    "rknpu_gem_free_object",
    "rknpu_gem_object_destroy",
)

def extract_function(source: str, name: str) -> str:
    match = re.search(
        r"(?m)^[\w\s*]+\b" + re.escape(name) + r"\s*\([^;]*?\)\s*\{",
        source,
    )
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

def inventory(label: str, source: str, names: tuple[str, ...]) -> None:
    bodies = {name: extract_function(source, name) for name in names}
    print(f"[{label}]")
    for name in names:
        body = bodies[name]
        calls = sorted(set(re.findall(
            r"\b(?:kfree|devm_kzalloc|rknpu_job_free|rknpu_job_cleanup|"
            r"schedule_work|cancel_work_sync|flush_work|flush_workqueue|"
            r"drm_dev_unregister|drm_dev_unplug|drm_dev_put|"
            r"rknpu_iommu_free_domains|iommu_domain_put|"
            r"rknpu_gem_object_destroy|rknpu_power_get)\s*\(",
            body,
        )))
        print(f"{name}: {', '.join(calls) if calls else '(no tracked calls)'}")

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("inventory",), default="inventory")
    parser.add_argument("--driver", type=Path, required=True)
    parser.add_argument("--gem", type=Path, required=True)
    parser.add_argument("source", type=Path, help="synthesized rknpu_job.c")
    args = parser.parse_args()

    job_source = args.source.read_text()
    driver_source = args.driver.read_text()
    gem_source = args.gem.read_text()

    print("RKNPU A2b lifecycle baseline inventory (NOT a safety pass)")
    inventory("job / submit / IRQ / timeout", job_source, JOB_FUNCTIONS)
    inventory("DRM / platform lifecycle", driver_source, DRIVER_FUNCTIONS)
    inventory("GEM finalizer", gem_source, GEM_FUNCTIONS)

    cleanup_calls = len(re.findall(
        r"schedule_work\s*\(\s*&[^;]*cleanup_work", job_source
    ))
    free_calls = len(re.findall(r"\brknpu_job_free\s*\(", job_source))
    print(f"job.c cleanup_work scheduling sites: {cleanup_calls}")
    print(f"job.c rknpu_job_free call sites: {free_calls}")
    print("A2b strict ownership checks remain pending the complete behavior patch.")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
