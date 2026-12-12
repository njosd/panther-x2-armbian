#!/usr/bin/env bash
# Install host-side build dependencies using isolated Ubuntu mirrors.
# A broken third-party runner source must not block this build bootstrap.
set -Eeuo pipefail

readonly PACKAGES=(
  build-essential bc bison flex libssl-dev libelf-dev libncurses-dev
  python3 python3-pip rsync
)
readonly SUITES=(noble noble-updates noble-backports noble-security)
readonly COMPONENTS="main universe restricted multiverse"
readonly MIRRORS=(
  "https://azure.archive.ubuntu.com/ubuntu"
  "https://archive.ubuntu.com/ubuntu"
  "https://mirrors.edge.kernel.org/ubuntu"
)

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
source_list="$tmp_dir/ubuntu.sources.list"
lists_dir="$tmp_dir/lists"
archives_dir="$tmp_dir/archives"
mkdir -p "$lists_dir/partial" "$archives_dir/partial"
chmod -R a+rwx "$lists_dir" "$archives_dir"

arch="$(dpkg --print-architecture)"
selected_mirror=""

for mirror in "${MIRRORS[@]}"; do
  # Never mix stale or partial package indexes from two different mirrors.
  rm -rf "$lists_dir"
  mkdir -p "$lists_dir/partial"
  chmod -R a+rwx "$lists_dir"
  : > "$source_list"
  for suite in "${SUITES[@]}"; do
    printf 'deb [arch=%s] %s %s %s\\n' "$arch" "$mirror" "$suite" "$COMPONENTS" >> "$source_list"
  done

  echo "Checking Ubuntu APT mirror: $mirror"
  if ! sudo apt-get \\
    -o "Dir::Etc::sourcelist=$source_list" \\
    -o "Dir::Etc::sourceparts=-" \\
    -o "Dir::State::lists=$lists_dir" \\
    -o "Dir::Cache::archives=$archives_dir" \\
    -o "Acquire::Retries=2" \\
    -o "Acquire::https::Timeout=20" \\
    -o "Acquire::http::Timeout=20" \\
    update; then
    echo "WARNING: Ubuntu APT index refresh failed; trying the next mirror: $mirror" >&2
    continue
  fi

  if sudo apt-get \\
    -o "Dir::Etc::sourcelist=$source_list" \\
    -o "Dir::Etc::sourceparts=-" \\
    -o "Dir::State::lists=$lists_dir" \\
    -o "Dir::Cache::archives=$archives_dir" \\
    -o "Acquire::Retries=2" \\
    -o "Acquire::https::Timeout=20" \\
    -o "Acquire::http::Timeout=20" \\
    install -y --no-install-recommends "${PACKAGES[@]}"; then
    selected_mirror="$mirror"
    echo "Ubuntu APT mirror selected and build dependencies installed: $selected_mirror"
    break
  fi
  echo "WARNING: Required package installation failed; trying the next mirror: $mirror" >&2
done

if [[ -z "$selected_mirror" ]]; then
  echo "ERROR: No configured Ubuntu Noble APT mirror could refresh indexes and install all required build dependencies." >&2
  exit 1
fi

# The isolated source list excludes all third-party runner repositories,
# including packages.microsoft.com. Signature and package verification remain
# enabled; no apt error is ignored and dependencies are never skipped.

echo "Build dependencies installed from $selected_mirror"
if [[ -n "${PANTHER_APT_RESULT_FILE:-}" ]]; then
  printf 'apt_mirror=%s\n' "$selected_mirror" > "$PANTHER_APT_RESULT_FILE"
fi
