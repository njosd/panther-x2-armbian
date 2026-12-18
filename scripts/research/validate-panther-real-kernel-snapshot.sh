#!/usr/bin/env bash
set -Eeuo pipefail

# Real-source snapshot validation for the current Panther X2 NB #44 kernel.
# This reproduces the NB resolver's full-history, blob:none source-cache profile,
# then exercises the pinned Armbian native worktree/checkout and gitball-cache paths.
readonly FRAMEWORK_COMMIT="3f3849bf50bfadff94d0d488eb968bdaf970dc72"
readonly SOURCE_URL="https://github.com/unifreq/linux-6.1.y.git"
readonly SOURCE_BRANCH="main"
readonly SOURCE_COMMIT="617de09a01778f2dd32faab2a3dc2630bded7eeb"
readonly EXPECTED_KERNEL_VERSION="6.1.194"
readonly DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
readonly EXPECTED_DTS_BLOB="5d0ce802558c20ee5d142197a4cb24313bd8277d"
readonly FRAMEWORK_DIR="${FRAMEWORK_DIR:?FRAMEWORK_DIR is required}"
readonly ARTIFACT_DIR="${ARTIFACT_DIR:?ARTIFACT_DIR is required}"
readonly STAGE="${1:?usage: validate-panther-real-kernel-snapshot.sh s1|s2}"

[[ "$STAGE" == "s1" || "$STAGE" == "s2" ]] || {
  echo "Invalid stage: $STAGE" >&2
  exit 2
}

# Load the exact pinned Armbian implementations under test.
source "$FRAMEWORK_DIR/lib/functions/general/git.sh"
source "$FRAMEWORK_DIR/lib/functions/general/git-oras-tree.sh"
source "$FRAMEWORK_DIR/lib/functions/compilation/kernel-git.sh"

# Minimal adapters for Framework logging/host wrappers. Git/worktree/ref parsing,
# fetch_from_repo(), kernel_prepare_git(), and gitball cache logic remain native.
display_alert() { :; }
run_host_command_logged_raw() { "$@"; }
run_host_command_logged() {
  if [[ "$#" -eq 4 && "$1" == "echo" && "$3" == ">" ]]; then
    printf '%s\n' "$2" > "$4"
  else
    "$@"
  fi
}
exit_with_error() {
  printf 'Framework fatal: %s %s\n' "${1:-unknown}" "${2:-}" >&2
  exit 1
}
git_ensure_safe_directory() { :; }

# Fail closed if Framework attempts a remote fetch fallback or ORAS download.
improved_git_fetch() {
  echo "UNEXPECTED_NETWORK_FETCH: $*" >&2
  return 97
}
git_oras_tree_download_gitball() {
  echo "UNEXPECTED_ORAS_DOWNLOAD: $*" >&2
  return 98
}

export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_TERMINAL_PROMPT=0
export GIT_NO_REPLACE_OBJECTS=1
OFFLINE_WORK="no" # Deliberately not yes: Framework OFFLINE_WORK skips exact-SHA resolution.
MAINLINE_KERNEL_SOURCE=""
MAINLINE_FIRMWARE_SOURCE=""
GITHUB_SOURCE="https://github.com"

case_dir="$ARTIFACT_DIR/real-source"
tree="$case_dir/git-tree"
SRC="$case_dir/armbian-src"
LINUXSOURCEDIR="linux-kernel-worktree/6.1__rockchip64__arm64"
KERNEL_MAJOR_MINOR="6.1"
kernel_git_bare_tree="$tree"
kernel_work_dir="$SRC/cache/sources/$LINUXSOURCEDIR"
bare_tree_done_marker_file=".git/armbian-bare-tree-done"

verify_target_blobs() {
  python3 - "$tree" "$SOURCE_COMMIT" <<'PY'
import subprocess
import sys

repo, commit = sys.argv[1:]
raw = subprocess.check_output(
    ["git", "-C", repo, "ls-tree", "-r", "-z", commit],
)
oids = []
for record in raw.split(b"\0"):
    if not record:
        continue
    metadata = record.split(b"\t", 1)[0].split()
    if len(metadata) >= 3 and metadata[1] == b"blob":
        oids.append(metadata[2])

if not oids:
    raise SystemExit("No blobs found in the target commit tree")

checked = subprocess.run(
    ["git", "-C", repo, "cat-file", "--batch-check=%(objectname) %(objecttype)"],
    input=b"\n".join(oids) + b"\n",
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    check=True,
)
lines = checked.stdout.splitlines()
if len(lines) != len(oids):
    raise SystemExit(
        f"Blob object check count mismatch: expected={len(oids)} actual={len(lines)}"
    )
missing = [line.decode("ascii", "replace") for line in lines if not line.endswith(b" blob")]
if missing:
    raise SystemExit(
        f"Target tree has {len(missing)} missing/non-blob objects; first={missing[0]}"
    )
print(len(oids))
PY
}

assert_framework_pin() {
  actual="$(git -C "$FRAMEWORK_DIR" rev-parse HEAD)"
  [[ "$actual" == "$FRAMEWORK_COMMIT" ]] || {
    echo "Framework pin mismatch: expected=$FRAMEWORK_COMMIT actual=$actual" >&2
    exit 1
  }
}

assert_framework_pin

if [[ "$STAGE" == "s1" ]]; then
  rm -rf "$case_dir"
  mkdir -p "$case_dir" "$SRC" "$ARTIFACT_DIR"

  # Match scripts/panther-x2-nb/resolve-kernel-source.sh:
  # complete main-branch history, blob:none partial clone, no checkout at clone time.
  git clone --quiet --filter=blob:none --no-checkout \
    --single-branch --branch "$SOURCE_BRANCH" "$SOURCE_URL" "$tree"
  git -C "$tree" fetch --quiet --filter=blob:none origin "$SOURCE_BRANCH"

  [[ "$(git -C "$tree" rev-parse --is-shallow-repository)" == "false" ]]
  [[ "$(git -C "$tree" config --get remote.origin.promisor)" == "true" ]]
  [[ "$(git -C "$tree" config --get remote.origin.partialclonefilter)" == "blob:none" ]]
  git -C "$tree" cat-file -e "${SOURCE_COMMIT}^{commit}"
  git -C "$tree" merge-base --is-ancestor "$SOURCE_COMMIT" "refs/remotes/origin/$SOURCE_BRANCH"

  # Armbian's native kernel_prepare_git() asks the cache for its "master" worktree.
  # Point that initial branch at the exact Panther NB #44 source commit.
  git -C "$tree" branch -f master "$SOURCE_COMMIT"
  touch "$tree/$bare_tree_done_marker_file"

  KERNELSOURCE="$SOURCE_URL"
  KERNELBRANCH="commit:$SOURCE_COMMIT"
  KERNEL_GIT_SHA1="$SOURCE_COMMIT"
  checked_out_revision=""
  checked_out_revision_ts=""

  # Native pinned Framework checkout; no kernel patches/config/build are invoked.
  kernel_prepare_git

  [[ "$checked_out_revision" == "$SOURCE_COMMIT" ]] || {
    echo "S1 exact checkout mismatch: expected=$SOURCE_COMMIT actual=$checked_out_revision" >&2
    exit 1
  }
  [[ "$(git -C "$kernel_work_dir" rev-parse HEAD)" == "$SOURCE_COMMIT" ]]
  [[ -z "$(git -C "$kernel_work_dir" status --porcelain)" ]]
  git -C "$kernel_work_dir" diff --quiet
  git -C "$kernel_work_dir" diff --cached --quiet

  kernel_version="$(
    git -C "$tree" show "$SOURCE_COMMIT:Makefile" |
      awk -F= '
        /^[[:space:]]*VERSION[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); major=$2 }
        /^[[:space:]]*PATCHLEVEL[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); minor=$2 }
        /^[[:space:]]*SUBLEVEL[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); sublevel=$2 }
        END { printf "%s.%s.%s", major, minor, sublevel }
      '
  )"
  [[ "$kernel_version" == "$EXPECTED_KERNEL_VERSION" ]] || {
    echo "Kernel version mismatch: expected=$EXPECTED_KERNEL_VERSION actual=$kernel_version" >&2
    exit 1
  }

  dts_blob="$(git -C "$tree" rev-parse "$SOURCE_COMMIT:$DTS_PATH")"
  [[ "$dts_blob" == "$EXPECTED_DTS_BLOB" ]] || {
    echo "Panther DTS blob mismatch: expected=$EXPECTED_DTS_BLOB actual=$dts_blob" >&2
    exit 1
  }

  target_blob_count="$(verify_target_blobs)"
  history_commit_count="$(git -C "$tree" rev-list --count "$SOURCE_COMMIT")"
  commit_date="$(git -C "$tree" show -s --format=%cI "$SOURCE_COMMIT")"
  commit_subject="$(git -C "$tree" show -s --format=%s "$SOURCE_COMMIT")"
  shallow="false"

  # Remove only the disposable linked worktree; retain the source cache's .git.
  git -C "$kernel_work_dir" worktree remove --force "$kernel_work_dir"
  [[ ! -e "$kernel_work_dir" ]]
  [[ "$(git -C "$tree" worktree list --porcelain | grep -c '^worktree ')" -eq 1 ]]
  [[ -f "$tree/$bare_tree_done_marker_file" ]]
  git -C "$tree" cat-file -e "${SOURCE_COMMIT}^{commit}"

  mkdir -p "$ARTIFACT_DIR"
  tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
    -cf "$ARTIFACT_DIR/git-metadata.tar" -C "$tree" .git
  archive_sha256="$(sha256sum "$ARTIFACT_DIR/git-metadata.tar" | awk '{print $1}')"

  cat > "$ARTIFACT_DIR/manifest.env" <<EOF
SNAPSHOT_FRAMEWORK_COMMIT=$FRAMEWORK_COMMIT
SNAPSHOT_SOURCE_URL=$SOURCE_URL
SNAPSHOT_SOURCE_BRANCH=$SOURCE_BRANCH
SNAPSHOT_SOURCE_COMMIT=$SOURCE_COMMIT
SNAPSHOT_KERNEL_VERSION=$kernel_version
SNAPSHOT_COMMIT_DATE=$commit_date
SNAPSHOT_DTS_PATH=$DTS_PATH
SNAPSHOT_DTS_BLOB=$dts_blob
SNAPSHOT_SHALLOW=$shallow
SNAPSHOT_PARTIAL_CLONE_FILTER=blob:none
SNAPSHOT_HISTORY_COMMIT_COUNT=$history_commit_count
SNAPSHOT_TARGET_BLOB_COUNT=$target_blob_count
SNAPSHOT_ARCHIVE_SHA256=$archive_sha256
EOF

  # The Artifact carries only the deterministic .git tar and manifest, not a
  # second uncompressed copy of the source object database.
  rm -rf "$case_dir"

  echo "REAL_SOURCE_S1_PASS source=$SOURCE_URL commit=$SOURCE_COMMIT version=$kernel_version shallow=$shallow partial_filter=blob:none history_commits=$history_commit_count target_blobs=$target_blob_count archive_sha256=$archive_sha256"
  exit 0
fi

manifest="$ARTIFACT_DIR/manifest.env"
archive="$ARTIFACT_DIR/git-metadata.tar"
[[ -s "$manifest" && -s "$archive" ]]
# Generated by this workflow; not external user input.
source "$manifest"

[[ "$SNAPSHOT_FRAMEWORK_COMMIT" == "$FRAMEWORK_COMMIT" ]]
[[ "$SNAPSHOT_SOURCE_URL" == "$SOURCE_URL" ]]
[[ "$SNAPSHOT_SOURCE_BRANCH" == "$SOURCE_BRANCH" ]]
[[ "$SNAPSHOT_SOURCE_COMMIT" == "$SOURCE_COMMIT" ]]
[[ "$SNAPSHOT_KERNEL_VERSION" == "$EXPECTED_KERNEL_VERSION" ]]
[[ "$SNAPSHOT_DTS_BLOB" == "$EXPECTED_DTS_BLOB" ]]
[[ "$SNAPSHOT_SHALLOW" == "false" ]]
[[ "$SNAPSHOT_PARTIAL_CLONE_FILTER" == "blob:none" ]]
actual_archive_sha256="$(sha256sum "$archive" | awk '{print $1}')"
[[ "$actual_archive_sha256" == "$SNAPSHOT_ARCHIVE_SHA256" ]]

rm -rf "$tree" "$SRC/cache/sources"
mkdir -p "$tree" "$SRC"
tar -xf "$archive" -C "$tree"
[[ -d "$tree/.git" ]]
[[ -f "$tree/$bare_tree_done_marker_file" ]]
git -C "$tree" cat-file -e "${SOURCE_COMMIT}^{commit}"
[[ "$(git -C "$tree" rev-parse --is-shallow-repository)" == "false" ]]
[[ "$(git -C "$tree" config --get remote.origin.promisor)" == "true" ]]
[[ "$(git -C "$tree" config --get remote.origin.partialclonefilter)" == "blob:none" ]]

# Disable both the source URL and promisor origin before checking objects.
# Any missing target blob therefore fails locally rather than reaching the network.
git -C "$tree" remote set-url origin "file:///nonexistent/panther-x2-kernel.git"
target_blob_count="$(verify_target_blobs)"
[[ "$target_blob_count" == "$SNAPSHOT_TARGET_BLOB_COUNT" ]]

# The actual Armbian gitball preparation function must accept the restored cache
# marker without attempting an ORAS download.
git_oras_tree_prepare_from_gitball \
  "Kernel" "$tree" "$bare_tree_done_marker_file" \
  "unused://must-not-download" "$SRC/cache/git-bundles/kernel" \
  "unused.git.tar" "$SRC/cache/sources/linux-kernel-worktree"

KERNELSOURCE="file:///nonexistent/panther-x2-kernel.git"
KERNELBRANCH="commit:$SOURCE_COMMIT"
KERNEL_GIT_SHA1="$SOURCE_COMMIT"
checked_out_revision=""
checked_out_revision_ts=""

# Native checkout from the restored local object database; network fallback is fatal.
kernel_prepare_git

[[ "$checked_out_revision" == "$SOURCE_COMMIT" ]] || {
  echo "S2 exact checkout mismatch: expected=$SOURCE_COMMIT actual=$checked_out_revision" >&2
  exit 1
}
[[ "$(git -C "$kernel_work_dir" rev-parse HEAD)" == "$SOURCE_COMMIT" ]]
[[ -z "$(git -C "$kernel_work_dir" status --porcelain)" ]]
git -C "$kernel_work_dir" diff --quiet
git -C "$kernel_work_dir" diff --cached --quiet
[[ "$(git -C "$tree" rev-parse --is-shallow-repository)" == "false" ]]
[[ -f "$tree/$bare_tree_done_marker_file" ]]
[[ "$(git -C "$tree" worktree list --porcelain | grep -c '^worktree ')" -eq 2 ]]

restored_dts_blob="$(git -C "$tree" rev-parse "$SOURCE_COMMIT:$DTS_PATH")"
[[ "$restored_dts_blob" == "$SNAPSHOT_DTS_BLOB" ]]
restored_history_commit_count="$(git -C "$tree" rev-list --count "refs/heads/master")"
[[ "$restored_history_commit_count" == "$SNAPSHOT_HISTORY_COMMIT_COUNT" ]]

printf 'RESULT=REAL_SOURCE_S2_PASS\nSOURCE_COMMIT=%s\nKERNEL_VERSION=%s\nSHALLOW=%s\nPARTIAL_CLONE_FILTER=%s\nTARGET_BLOB_COUNT=%s\nARCHIVE_SHA256=%s\n' \
  "$SOURCE_COMMIT" "$EXPECTED_KERNEL_VERSION" "$SNAPSHOT_SHALLOW" "$SNAPSHOT_PARTIAL_CLONE_FILTER" \
  "$target_blob_count" "$actual_archive_sha256" > "$ARTIFACT_DIR/s2-result.env"

echo "REAL_SOURCE_S2_PASS source=$SOURCE_URL commit=$SOURCE_COMMIT version=$EXPECTED_KERNEL_VERSION shallow=$SNAPSHOT_SHALLOW partial_filter=blob:none target_blobs=$target_blob_count archive_sha256=$actual_archive_sha256"
