#!/usr/bin/env bash
# User-authorized RKNN Runtime v2.5.0 acquisition and local installation.
# No proprietary Runtime binary is stored in this repository or CI artifacts.
set -Eeuo pipefail

readonly VERSION="2.5.0"
readonly COMMIT="2c723177a94fac65cbc036d722907ddbc91980cf"
readonly LICENSE_URL="https://github.com/airockchip/rknn-toolkit2/blob/${COMMIT}/LICENSE"
readonly BASE_URL="https://raw.githubusercontent.com/airockchip/rknn-toolkit2/${COMMIT}/rknpu2/runtime/Linux/librknn_api/aarch64"
readonly PREFIX="/usr/local/lib/panther-x2-rknn-runtime-${VERSION}"
readonly CONF="/etc/ld.so.conf.d/panther-x2-rknn-runtime-${VERSION}.conf"
readonly LOCK="/run/lock/panther-x2-rknn-runtime.lock"
readonly ACCEPT_TEXT="I ACCEPT THE ROCKCHIP RKNN SDK LICENSE FOR MY OWN USE"

declare -A EXPECTED_BLOB_SHA1=(
  [librknnrt.so]="1893dd0025a39b4c466f1bdfe99d5ab88e33a5ce"
  [librknnmrt.so]="ca08e584e934781d9a2cdcc13339bf977e3e0fe3"
)

usage() {
  cat <<'EOF'
Usage:
  acquire-rknn-runtime.sh install
  acquire-rknn-runtime.sh status
  acquire-rknn-runtime.sh uninstall

install   Show the upstream license, require typed acceptance, download and
          verify the pinned ARM64 libraries, then install them locally.
status    Report whether this exact pinned Runtime is installed and verified.
uninstall Remove only files that still match this install's recorded hashes.

This script does not install the NPU kernel driver or enable any DT overlay.
EOF
}

die() { echo "ERROR: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "Required command missing: $1"; }

git_blob_sha1() {
  python3 - "$1" <<'PY'
import hashlib, pathlib, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
header = b"blob " + str(len(data)).encode("ascii") + b"\0"
print(hashlib.sha1(header + data).hexdigest())
PY
}

verify_elf() {
  local file="$1" header
  header="$(readelf -h "$file")"
  grep -Eq 'Class:[[:space:]]+ELF64' <<<"$header" || die "$file is not ELF64"
  grep -Eq 'Machine:[[:space:]]+AArch64' <<<"$header" || die "$file is not AArch64"
}

show_license() {
  cat <<EOF
RKNN Runtime v${VERSION} is proprietary SDK software from Rockchip.

Read the complete upstream license before proceeding:
${LICENSE_URL}

The license explicitly says not to download, install or use the SDK until
you have carefully read and accepted the agreement. The agreement also
contains third-party software and export-control conditions. This helper
does not provide legal advice or grant rights beyond that agreement.

Pinned upstream source commit: ${COMMIT}
No network download will occur until you type this exact sentence:
${ACCEPT_TEXT}
EOF
}

do_install() {
  [[ "$(uname -m)" == "aarch64" ]] || die "This Runtime installer must run natively on AArch64; detected $(uname -m)"
  [[ -t 0 ]] || die "Interactive license acceptance requires a terminal; refusing non-interactive download"
  [[ ! -e "$PREFIX" ]] || die "Install path already exists; refusing to overwrite: $PREFIX"
  [[ ! -e "$CONF" ]] || die "Loader configuration already exists; refusing to overwrite: $CONF"

  need curl
  need python3
  need readelf
  need sha1sum
  need sha256sum
  need install
  need ldconfig
  need flock
  install -d -m 0755 /run/lock
  exec 9>"$LOCK"
  flock -n 9 || die "Another Runtime operation is in progress"

  show_license
  printf '\nType the exact acceptance sentence to continue: '
  local answer
  IFS= read -r answer
  [[ "$answer" == "$ACCEPT_TEXT" ]] || die "License was not accepted; no download performed"

  local work
  work="$(mktemp -d "${TMPDIR:-/var/tmp}/panther-rknn-runtime.XXXXXX")"
  trap 'rm -rf "$work"' EXIT

  local name url blob actual_blob
  for name in librknnrt.so librknnmrt.so; do
    url="${BASE_URL}/${name}"
    echo "Downloading pinned ${name} ..."
    curl --fail --location --silent --show-error --retry 3 "$url" -o "$work/$name"
    [[ -s "$work/$name" ]] || die "Downloaded file is empty: $name"
    actual_blob="$(git_blob_sha1 "$work/$name")"
    blob="${EXPECTED_BLOB_SHA1[$name]}"
    [[ "$actual_blob" == "$blob" ]] || die "Git blob SHA1 mismatch for $name: expected $blob, got $actual_blob"
    verify_elf "$work/$name"
  done

  {
    echo "RKNN Runtime version: $VERSION"
    echo "Upstream repository: https://github.com/airockchip/rknn-toolkit2"
    echo "Upstream commit: $COMMIT"
    echo "License: $LICENSE_URL"
    echo "Acquired UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    for name in librknnrt.so librknnmrt.so; do
      echo "File: $name"
      echo "Size: $(stat -c %s "$work/$name")"
      echo "Git blob SHA1: ${EXPECTED_BLOB_SHA1[$name]}"
      echo "SHA256: $(sha256sum "$work/$name" | awk '{print $1}')"
      echo "Source URL: ${BASE_URL}/${name}"
    done
  } > "$work/RUNTIME-MANIFEST.txt"

  install -d -m 0755 "$(dirname "$PREFIX")"
  install -d -m 0755 "$PREFIX"
  local installed_conf=false
  rollback_install() {
    rm -f "$CONF"
    rm -f "$PREFIX/librknnrt.so" "$PREFIX/librknnmrt.so" "$PREFIX/RUNTIME-MANIFEST.txt"
    rmdir "$PREFIX" 2>/dev/null || true
    ldconfig || true
  }
  if ! install -m 0644 "$work/librknnrt.so" "$PREFIX/librknnrt.so" ||
     ! install -m 0644 "$work/librknnmrt.so" "$PREFIX/librknnmrt.so" ||
     ! install -m 0644 "$work/RUNTIME-MANIFEST.txt" "$PREFIX/RUNTIME-MANIFEST.txt"; then
    rollback_install
    die "Could not install the Runtime files; rolled back newly created files"
  fi
  printf '%s\n' "$PREFIX" > "$work/loader.conf"
  if ! install -m 0644 "$work/loader.conf" "$CONF"; then
    rollback_install
    die "Could not install the loader configuration; rolled back"
  fi
  if ! ldconfig; then
    rollback_install
    die "ldconfig failed; rolled back"
  fi
  if ldd "$PREFIX/librknnrt.so" | grep -Fq 'not found' ||
     ldd "$PREFIX/librknnmrt.so" | grep -Fq 'not found'; then
    rollback_install
    die "Runtime has unresolved shared-library dependencies; rolled back"
  fi

  echo "Installed verified RKNN Runtime v${VERSION} at ${PREFIX}"
  echo "Manifest: ${PREFIX}/RUNTIME-MANIFEST.txt"
}

do_status() {
  if [[ ! -d "$PREFIX" || ! -s "$PREFIX/RUNTIME-MANIFEST.txt" || ! -s "$CONF" ]]; then
    echo "RKNN Runtime v${VERSION}: not installed by this helper"
    return 1
  fi
  local name actual expected
  for name in librknnrt.so librknnmrt.so; do
    [[ -f "$PREFIX/$name" && ! -L "$PREFIX/$name" ]] || die "Installed library is missing or is not a regular file: $name"
    actual="$(sha256sum "$PREFIX/$name" | awk '{print $1}')"
    expected="$(sed -n "s/^SHA256: //p" "$PREFIX/RUNTIME-MANIFEST.txt" | sed -n "$([[ "$name" == "librknnrt.so" ]] && echo 1p || echo 2p)")"
    [[ -n "$expected" && "$actual" == "$expected" ]] || die "Installed library hash differs from its manifest: $name"
  done
  echo "RKNN Runtime v${VERSION}: installed; recorded SHA256 values match"
  cat "$PREFIX/RUNTIME-MANIFEST.txt"
}

do_uninstall() {
  [[ "$(id -u)" -eq 0 ]] || die "Run uninstall as root"
  need sha256sum
  need ldconfig
  need flock
  exec 9>"$LOCK"
  flock -n 9 || die "Another Runtime operation is in progress"
  [[ -d "$PREFIX" && -s "$PREFIX/RUNTIME-MANIFEST.txt" ]] || die "No helper-managed Runtime installation found"
  [[ -s "$CONF" ]] || die "Loader configuration is missing; refusing partial uninstall"
  [[ "$(cat "$CONF")" == "$PREFIX" ]] || die "Loader configuration differs from the helper-managed value; refusing removal"

  local name actual expected
  [[ "$(find "$PREFIX" -mindepth 1 -maxdepth 1 -type f | wc -l)" -eq 3 ]] || die "Unexpected files or non-file entries in the Runtime directory; refusing removal"
  for name in librknnrt.so librknnmrt.so; do
    [[ -f "$PREFIX/$name" && ! -L "$PREFIX/$name" ]] || die "Library missing or not a regular file; refusing partial uninstall: $name"
    actual="$(sha256sum "$PREFIX/$name" | awk '{print $1}')"
    expected="$(sed -n "s/^SHA256: //p" "$PREFIX/RUNTIME-MANIFEST.txt" | sed -n "$([[ "$name" == "librknnrt.so" ]] && echo 1p || echo 2p)")"
    [[ -n "$expected" && "$actual" == "$expected" ]] || die "$name has changed since installation; preserving all files"
  done
  rm -f "$CONF" "$PREFIX/librknnrt.so" "$PREFIX/librknnmrt.so" "$PREFIX/RUNTIME-MANIFEST.txt"
  rmdir "$PREFIX" || die "Runtime files removed but install directory is not empty; inspect it manually"
  ldconfig
  echo "Removed helper-managed RKNN Runtime v${VERSION}"
}

case "${1:-}" in
  install) [[ "$(id -u)" -eq 0 ]] || die "Run install as root (for example: sudo $0 install)"; do_install ;;
  status) do_status ;;
  uninstall) do_uninstall ;;
  -h|--help|help) usage ;;
  *) usage >&2; exit 2 ;;
esac
