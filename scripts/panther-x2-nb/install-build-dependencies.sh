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
  : > "$source_list"
  for suite in "${SUITES[@]}"; do
    printf 'deb [arch=%s] %s %s %s\n' "$arch" "$mirror" "$suite" "$COMPONENTS" >> "$source_list"
  done

  echo "Checking Ubuntu APT mirror: $mirror"
  if sudo apt-get \
    -o "Dir::Etc::sourcelist=$source_list" \
    -o "Dir::Etc::sourceparts=-" \
    -o "Dir::State::lists=$lists_dir" \
    -o "Dir::Cache::archives=$archives_dir" \
    -o "Acquire::Retries=2" \
    -o "Acquire::https::Timeout=20" \
    -o "Acquire::http::Timeout=20" \
    update; then
    selected_mirror="$mirror"
    echo "Ubuntu APT mirror selected: $selected_mirror"
    break
  fi
  echo "WARNING: Ubuntu APT mirror failed; trying the next mirror: $mirror" >&2
done

if [[ -z "$selected_mirror" ]]; then
  echo "ERROR: All configured Ubuntu Noble APT mirrors failed; build dependencies were not installed." >&2
  exit 1
fi

# Install using only the successfully refreshed Ubuntu indexes. Third-party
# sources (including packages.microsoft.com) are deliberately outside this
# isolated bootstrap and cannot turn an unrelated source outage into failure.
sudo apt-get \
  -o "Dir::Etc::sourcelist=$source_list" \
  -o "Dir::Etc::sourceparts=-" \
  -o "Dir::State::lists=$lists_dir" \
  -o "Dir::Cache::archives=$archives_dir" \
  -o "Acquire::Retries=2" \
  -o "Acquire::https::Timeout=20" \
  -o "Acquire::http::Timeout=20" \
  install -y --no-install-recommends "${PACKAGES[@]}"

echo "Build dependencies installed from $selected_mirror"
if [[ -n "${PANTHER_APT_RESULT_FILE:-}" ]]; then
  printf 'apt_mirror=%s\n' "$selected_mirror" > "$PANTHER_APT_RESULT_FILE"
fi
