#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
INSTALLER="$ROOT/scripts/panther-x2-nb/install-build-dependencies.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"

cat > "$TMP/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
cat > "$TMP/bin/apt-get" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
source_list=""
operation=""
for arg in "$@"; do
  case "$arg" in
    Dir::Etc::sourcelist=*) source_list="${arg#*=}" ;;
    update|install) operation="$arg" ;;
  esac
done
[[ -n "$source_list" && -n "$operation" ]]
mirror="$(head -n 1 "$source_list" | awk '{print $3}')"
printf '%s %s\n' "$operation" "$mirror" >> "$APT_TEST_LOG"
if [[ "$operation" == update && ";$APT_TEST_FAIL_MIRRORS;" == *";$mirror;"* ]]; then
  exit 100
fi
if [[ "$operation" == install && ";${APT_TEST_FAIL_INSTALL_MIRRORS:-};" == *";$mirror;"* ]]; then
  exit 100
fi
EOF
chmod +x "$TMP/bin/sudo" "$TMP/bin/apt-get"

export PATH="$TMP/bin:$PATH"
export APT_TEST_LOG="$TMP/calls.log"

# First mirror fails; the next mirror succeeds and is used for installation.
export APT_TEST_FAIL_MIRRORS="https://azure.archive.ubuntu.com/ubuntu"
bash "$INSTALLER" >"$TMP/fallback.out" 2>&1
grep -Fq "WARNING: Ubuntu APT mirror failed" "$TMP/fallback.out"
grep -Fq "install https://archive.ubuntu.com/ubuntu" "$APT_TEST_LOG"
[[ "$(grep -c '^update ' "$APT_TEST_LOG")" -eq 2 ]]

# If index refresh works but package installation fails on a mirror, try the
# next mirror rather than stopping after update.
: > "$APT_TEST_LOG"
export APT_TEST_FAIL_MIRRORS=""
export APT_TEST_FAIL_INSTALL_MIRRORS="https://azure.archive.ubuntu.com/ubuntu"
bash "$INSTALLER" >"$TMP/install-fallback.out" 2>&1
grep -Fq "Required package installation failed" "$TMP/install-fallback.out"
grep -Fq "install https://archive.ubuntu.com/ubuntu" "$APT_TEST_LOG"
[[ "$(grep -c '^update ' "$APT_TEST_LOG")" -eq 2 ]]

# When every configured mirror fails, the helper must stop rather than
# pretending dependencies were installed.
: > "$APT_TEST_LOG"
export APT_TEST_FAIL_INSTALL_MIRRORS=""
export APT_TEST_FAIL_MIRRORS="https://azure.archive.ubuntu.com/ubuntu;https://archive.ubuntu.com/ubuntu;https://mirrors.edge.kernel.org/ubuntu"
if bash "$INSTALLER" >"$TMP/all-failed.out" 2>&1; then
  echo "Expected all-mirrors-failed case to exit non-zero" >&2
  exit 1
fi
grep -Fq "All configured Ubuntu Noble APT mirrors failed" "$TMP/all-failed.out"
! grep -q '^install ' "$APT_TEST_LOG"

echo "Panther X2 NB APT mirror fallback tests passed."
