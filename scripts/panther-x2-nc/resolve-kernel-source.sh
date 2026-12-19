#!/usr/bin/env bash
set -Eeuo pipefail

readonly SOURCE_URL="https://github.com/unifreq/linux-6.1.y.git"
readonly SOURCE_BRANCH="main"
readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REJECTED_FILE="${SCRIPT_DIR}/../../config/panther-x2-npu-excluded-kernel-versions.txt"

usage() {
  echo "Usage: $0 <latest|manual> <final-number-or-empty> <work-dir> <output-file>" >&2
  exit 2
}

error() {
  local message="$1"
  echo "错误：${message}" >&2
  exit "${2:-1}"
}

[[ $# -eq 4 ]] || usage
mode="$1"
number="$2"
work_dir="$3"
output_file="$4"

case "$mode" in
  latest)
    requested_version="latest"
    ;;
  manual)
    [[ "$number" =~ ^(0|[1-9][0-9]*)$ ]] || error "请输入有效的版本数字；这里只能填写 6.1. 后面的数字。" 2
    requested_version="6.1.${number}"
    if [[ -f "$REJECTED_FILE" ]]; then
      while IFS= read -r rejected || [[ -n "$rejected" ]]; do
        rejected="${rejected%%#*}"
        rejected="$(printf '%s' "$rejected" | tr -d '[:space:]')"
        [[ -z "$rejected" ]] && continue
        [[ "$requested_version" == "$rejected" ]] && error "版本 ${requested_version} 属于项目明确排除的候选版本，不能用于本次构建。" 2
      done < "$REJECTED_FILE"
    fi
    ;;
  *)
    error "版本选择模式无效，请选择“最新”或“手动指定版本”。" 2
    ;;
esac

mkdir -p "$work_dir" "$(dirname -- "$output_file")"
repo_dir="${work_dir%/}/linux-6.1.y"

if [[ ! -d "$repo_dir/.git" ]]; then
  rm -rf "$repo_dir"
  if ! GIT_TERMINAL_PROMPT=0 git clone --filter=blob:none --no-checkout --single-branch --branch "$SOURCE_BRANCH" "$SOURCE_URL" "$repo_dir"; then
    error "暂时无法验证版本来源，请稍后重试。"
  fi
fi

actual_remote="$(git -C "$repo_dir" remote get-url origin 2>/dev/null || true)"
[[ "$actual_remote" == "$SOURCE_URL" ]] || error "源码仓库地址与固定的通用 Linux 6.1.y 仓库不一致，已停止构建。"

if ! GIT_TERMINAL_PROMPT=0 git -C "$repo_dir" fetch --filter=blob:none origin "$SOURCE_BRANCH"; then
  error "暂时无法验证版本来源，请稍后重试。"
fi

head_commit="$(git -C "$repo_dir" rev-parse "refs/remotes/origin/$SOURCE_BRANCH")"

read_kernel_version() {
  local commit="$1"
  git -C "$repo_dir" show "${commit}:Makefile" 2>/dev/null | awk -F= '
    function trim(value) {
      sub(/^[[:space:]]+/, "", value)
      sub(/[[:space:]]+$/, "", value)
      return value
    }
    /^[[:space:]]*VERSION[[:space:]]*=/     { major=trim($2) }
    /^[[:space:]]*PATCHLEVEL[[:space:]]*=/  { minor=trim($2) }
    /^[[:space:]]*SUBLEVEL[[:space:]]*=/    { sublevel=trim($2) }
    /^[[:space:]]*EXTRAVERSION[[:space:]]*=/ { extra=trim($2) }
    END {
      if (major ~ /^[0-9]+$/ && minor ~ /^[0-9]+$/ && sublevel ~ /^[0-9]+$/) {
        printf "%s.%s.%s|%s", major, minor, sublevel, extra
      }
    }'
}

if [[ "$mode" == "latest" ]]; then
  selected_commit="$head_commit"
  metadata="$(read_kernel_version "$selected_commit")"
  [[ "$metadata" == 6.1.*'|' ]] || error "固定源码仓库当前 HEAD 不是有效的通用 Linux 6.1.y 版本，已停止构建。"
  selected_version="${metadata%%|*}"
else
  selected_commit=""
  while IFS= read -r candidate; do
    [[ -z "$candidate" ]] && continue
    metadata="$(read_kernel_version "$candidate")"
    if [[ "$metadata" == "${requested_version}|" ]]; then
      selected_commit="$candidate"
      break
    fi
  done < <(git -C "$repo_dir" log --format='%H' "refs/remotes/origin/$SOURCE_BRANCH" -- Makefile)

  [[ -n "$selected_commit" ]] || error "未找到对应的通用 Linux 6.1.y 版本，请检查版本号。" 2
  selected_version="$requested_version"
fi

# Final independent verification against the selected commit's own Makefile.
final_metadata="$(read_kernel_version "$selected_commit")"
[[ "$final_metadata" == "${selected_version}|" ]] || error "源码实际版本与指定版本不一致，已停止构建。"
git -C "$repo_dir" merge-base --is-ancestor "$selected_commit" "refs/remotes/origin/$SOURCE_BRANCH" || error "指定源码提交不属于固定仓库 main 分支历史，已停止构建。"

commit_subject="$(git -C "$repo_dir" show -s --format='%s' "$selected_commit")"
commit_date="$(git -C "$repo_dir" show -s --format='%cI' "$selected_commit")"

{
  printf 'kernel_version=%s\n' "$selected_version"
  printf 'kernel_source_repository=%s\n' "$SOURCE_URL"
  printf 'kernel_source_branch=%s\n' "$SOURCE_BRANCH"
  printf 'kernel_source_commit=%s\n' "$selected_commit"
  printf 'kernel_source_commit_subject=%q\n' "$commit_subject"
  printf 'kernel_source_commit_date=%s\n' "$commit_date"
  printf 'kernel_source_dir=%s\n' "$repo_dir"
} > "$output_file"

printf '通用 Linux 6.1.y 版本验证通过：%s\n' "$selected_version"
printf '源码仓库：%s\n' "$SOURCE_URL"
printf '源码提交：%s\n' "$selected_commit"
printf '提交说明：%s\n' "$commit_subject"
