#!/usr/bin/env bash
set -Eeuo pipefail

readonly MODEL_ZOO_COMMIT="837db8e992815ff8647eadb709f07067f4bc3a71"
readonly ONNX_COMMIT="8e893eb39b131f6d3970be6ebd525327d3df34ea"
readonly ONNX_SHA256="c0c3f76d93fa3fd6580652a45618618a220fced18babf65774ed169de0432ad5"
readonly ONNX_SIZE="13964571"
readonly ONNX_URL="https://media.githubusercontent.com/media/onnx/models/${ONNX_COMMIT}/vision/classification/mobilenet/model/mobilenetv2-12.onnx"
readonly ONNX_LICENSE_URL="https://raw.githubusercontent.com/onnx/models/${ONNX_COMMIT}/LICENSE"
readonly LICENSE_URL="https://github.com/airockchip/rknn-toolkit2/blob/2c723177a94fac65cbc036d722907ddbc91980cf/LICENSE"
readonly ACCEPT_TEXT="I ACCEPT THE ROCKCHIP RKNN SDK LICENSE FOR MY OWN USE"

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
WORK="${1:-$PWD/panther-x2-mobilenetv2-int8}"
[[ "$(uname -s)" == "Linux" && "$(uname -m)" == "x86_64" ]] || {
  echo "Run this conversion helper on a Linux x86_64 machine, not Panther X2." >&2
  exit 1
}
command -v curl >/dev/null 2>&1 || { echo "curl is required." >&2; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "sha256sum is required." >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "python3 is required." >&2; exit 1; }
[[ -t 0 ]] || { echo "Interactive SDK license acceptance is required; refusing to proceed." >&2; exit 1; }

cat <<EOF
This conversion uses Rockchip RKNN Toolkit2 2.5.0 on a Linux x86_64 host.

Read the complete SDK license before proceeding:
${LICENSE_URL}

The license says not to download, install or use the SDK until you have
carefully read and accepted it. Toolkit2 must already be installed locally.
The model source is ONNX Model Zoo at commit ${ONNX_COMMIT}; RKNN Model Zoo
reference conversion is v2.5.0 at commit ${MODEL_ZOO_COMMIT}.

Type this exact sentence to continue:
${ACCEPT_TEXT}
EOF
printf '\nAcceptance: '
IFS= read -r answer
[[ "$answer" == "$ACCEPT_TEXT" ]] || { echo "License not accepted; stopping." >&2; exit 1; }

mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"
ONNX="$WORK/mobilenetv2-12.onnx"
CAL_DIR="$WORK/calibration"
DATASET="$WORK/calibration-dataset.txt"
OUTPUT="$WORK/mobilenetv2-12-rk3566-int8.rknn"

if [[ ! -s "$ONNX" ]]; then
  curl --fail --location --silent --show-error --retry 3 "$ONNX_URL" -o "$ONNX"
fi
actual_size="$(stat -c %s "$ONNX")"
actual_sha="$(sha256sum "$ONNX" | awk '{print $1}')"
[[ "$actual_size" == "$ONNX_SIZE" ]] || { echo "ONNX size mismatch: $actual_size" >&2; exit 1; }
[[ "$actual_sha" == "$ONNX_SHA256" ]] || { echo "ONNX SHA256 mismatch: $actual_sha" >&2; exit 1; }
[[ ! -e "$OUTPUT" ]] || { echo "Refusing to overwrite existing model: $OUTPUT" >&2; exit 1; }
curl --fail --location --silent --show-error --retry 3 "$ONNX_LICENSE_URL" -o "$WORK/ONNX-LICENSE.txt"
grep -Fq 'Apache License' "$WORK/ONNX-LICENSE.txt" || { echo "Pinned ONNX license file did not match Apache License 2.0." >&2; exit 1; }

# Create a small deterministic synthetic calibration set. It is suitable only
# for a runtime/driver execution smoke test, not accuracy evaluation.
python3 - "$CAL_DIR" "$DATASET" <<'PY'
import pathlib, struct, sys, zlib
out = pathlib.Path(sys.argv[1])
dataset = pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
paths = []
w = h = 224
for n in range(12):
    rows = []
    for y in range(h):
        row = bytearray([0])
        for x in range(w):
            if n % 3 == 0:
                rgb = ((x + n * 13) % 256, (y * 2 + n * 7) % 256, (x + y + n * 19) % 256)
            elif n % 3 == 1:
                v = 255 if ((x // (8 + n % 4) + y // (8 + n % 4)) & 1) else 0
                rgb = (v, (v + n * 11) % 256, 255 - v)
            else:
                rgb = ((n * 23) % 256, (x * y + n) % 256, (x * 3 + y * 5) % 256)
            row.extend(rgb)
        rows.append(bytes(row))
    raw = b"".join(rows)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    path = out / f"cal-{n:02d}.png"
    path.write_bytes(png)
    paths.append(str(path.resolve()))
dataset.write_text("\n".join(paths) + "\n", encoding="utf-8")
PY

python3 "$ROOT/convert-mobilenetv2-int8.py" --onnx "$ONNX" --dataset "$DATASET" --output "$OUTPUT"
{
  echo "Model: $OUTPUT"
  echo "Model Zoo version: 2.5.0"
  echo "Model Zoo commit: $MODEL_ZOO_COMMIT"
  echo "ONNX repository commit: $ONNX_COMMIT"
  echo "ONNX size: $actual_size"
  echo "ONNX SHA256: $actual_sha"
  echo "ONNX license: Apache License 2.0; saved as $WORK/ONNX-LICENSE.txt"
  echo "ONNX license SHA256: $(sha256sum "$WORK/ONNX-LICENSE.txt" | awk '{print $1}')"
  echo "Calibration: 12 deterministic synthetic RGB PNGs; smoke-only, not accuracy-grade"
  echo "RKNN model size: $(stat -c %s "$OUTPUT")"
  echo "RKNN model SHA256: $(sha256sum "$OUTPUT" | awk '{print $1}')"
  echo "Generated UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$WORK/MODEL-MANIFEST.txt"
cat "$WORK/MODEL-MANIFEST.txt"
echo "Copy the .rknn file to Panther X2 and run:"
echo "  bash /root/panther-x2-npu/run-rknn-smoke-test.sh /path/to/mobilenetv2-12-rk3566-int8.rknn"
