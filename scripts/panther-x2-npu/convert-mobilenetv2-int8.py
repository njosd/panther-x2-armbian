#!/usr/bin/env python3
"""Build a smoke-only RK3566 INT8 MobileNetV2 RKNN model with RKNN Toolkit2 2.5.0."""
import argparse
import importlib.metadata
import os
import platform
import sys

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--onnx", required=True)
    parser.add_argument("--dataset", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    if platform.system() != "Linux" or platform.machine() not in ("x86_64", "amd64"):
        raise SystemExit("Run this conversion on a Linux x86_64 host, not on Panther X2.")
    try:
        toolkit_version = importlib.metadata.version("rknn-toolkit2")
    except importlib.metadata.PackageNotFoundError:
        raise SystemExit("Install RKNN Toolkit2 2.5.0 on this host after accepting Rockchip's SDK license.")
    if toolkit_version != "2.5.0":
        raise SystemExit(f"Expected rknn-toolkit2 2.5.0, found {toolkit_version}.")
    for path in (args.onnx, args.dataset):
        if not os.path.isfile(path) or os.path.getsize(path) == 0:
            raise SystemExit(f"Required input is missing or empty: {path}")
    if os.path.exists(args.output):
        raise SystemExit(f"Refusing to overwrite existing output: {args.output}")

    from rknn.api import RKNN

    rknn = RKNN(verbose=True)
    try:
        ret = rknn.config(
            mean_values=[[255 * 0.485, 255 * 0.456, 255 * 0.406]],
            std_values=[[255 * 0.229, 255 * 0.224, 255 * 0.225]],
            target_platform="rk3566",
        )
        if ret != 0:
            raise RuntimeError(f"RKNN config failed: {ret}")
        ret = rknn.load_onnx(
            model=args.onnx,
            inputs=["input"],
            input_size_list=[[1, 3, 224, 224]],
        )
        if ret != 0:
            raise RuntimeError(f"ONNX load failed: {ret}")
        ret = rknn.build(do_quantization=True, dataset=args.dataset)
        if ret != 0:
            raise RuntimeError(f"INT8 quantization/build failed: {ret}")
        ret = rknn.export_rknn(args.output)
        if ret != 0:
            raise RuntimeError(f"RKNN export failed: {ret}")
    finally:
        rknn.release()

    if not os.path.isfile(args.output) or os.path.getsize(args.output) == 0:
        raise SystemExit("Toolkit reported success but no non-empty RKNN model was produced.")
    print(f"RKNN_MODEL={os.path.abspath(args.output)}")
    print(f"RKNN_MODEL_SIZE={os.path.getsize(args.output)}")

if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"MODEL_CONVERSION_FAILED: {exc}", file=sys.stderr)
        raise
