#!/usr/bin/env bash
set -euo pipefail

ARMBIAN_DIR="${1:?usage: build-armbian-rootfs.sh ARMBIAN_DIR OUTPUT_ROOTFS_DIR EXPECTED_COMMIT REPO_ROOT}"
OUT_ROOTFS="${2:?missing output rootfs directory}"
EXPECTED_COMMIT="${3:?missing pinned Armbian commit}"
REPO_ROOT="${4:?missing repository root}"

fail() { echo "ERROR: $*" >&2; exit 1; }
ARMBIAN_DIR="$(realpath "$ARMBIAN_DIR")"
OUT_ROOTFS="$(realpath -m "$OUT_ROOTFS")"
REPO_ROOT="$(realpath "$REPO_ROOT")"

[ -d "$ARMBIAN_DIR/.git" ] || fail "Armbian build checkout is missing"
[ "$(git -C "$ARMBIAN_DIR" rev-parse HEAD)" = "$EXPECTED_COMMIT" ] || fail "Armbian source commit mismatch"
case "$OUT_ROOTFS" in "$REPO_ROOT/work/rootfs") ;; *) fail "output path must be exactly $REPO_ROOT/work/rootfs" ;; esac

BOARD_CONFIG_SRC="$REPO_ROOT/scripts/panther-x2-na/armbian/panther-x2.conf"
BOARD_CONFIG_DST="$ARMBIAN_DIR/config/boards/panther-x2.conf"
[ -s "$BOARD_CONFIG_SRC" ] || fail "Panther X2 Armbian board config is missing"
[ ! -e "$BOARD_CONFIG_DST" ] || fail "unexpected upstream panther-x2.conf already exists"
install -m 0644 "$BOARD_CONFIG_SRC" "$BOARD_CONFIG_DST"

ROOTFS_EXPORT_EXTENSION_SRC="$REPO_ROOT/scripts/panther-x2-na/armbian/panther-rootfs-export.sh"
ROOTFS_EXPORT_EXTENSION_DST="$ARMBIAN_DIR/userpatches/extensions/panther-rootfs-export.sh"
[ -s "$ROOTFS_EXPORT_EXTENSION_SRC" ] || fail "Panther final rootfs export extension is missing"
mkdir -p "$(dirname "$ROOTFS_EXPORT_EXTENSION_DST")"
install -m 0644 "$ROOTFS_EXPORT_EXTENSION_SRC" "$ROOTFS_EXPORT_EXTENSION_DST"

# The Armbian checkout must build from the exact package list in the pinned commit.
# Diagnose any checkout/index/filter discrepancy, then restore the canonical pinned
# bytes into this disposable build checkout before invoking compile.sh.
PACKAGE_RELATIVE="config/cli/noble/main/packages"
PACKAGE_LIST="$ARMBIAN_DIR/$PACKAGE_RELATIVE"
[ -s "$PACKAGE_LIST" ] || fail "pinned Armbian Noble CLI package list is missing"
EXPECTED_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" rev-parse "$EXPECTED_COMMIT:$PACKAGE_RELATIVE")"
INDEX_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" rev-parse ":$PACKAGE_RELATIVE")"
RAW_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" hash-object "$PACKAGE_LIST")"
FILTERED_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" hash-object --path="$PACKAGE_RELATIVE" "$PACKAGE_LIST")"
if [ "$RAW_PACKAGE_BLOB" != "$EXPECTED_PACKAGE_BLOB" ]; then
  echo "NOTICE: Armbian checkout package bytes differ from the pinned commit; restoring canonical upstream file." >&2
  echo "Expected commit blob: $EXPECTED_PACKAGE_BLOB" >&2
  echo "Index blob: $INDEX_PACKAGE_BLOB" >&2
  echo "Raw working-tree blob: $RAW_PACKAGE_BLOB" >&2
  echo "Path-filtered working-tree blob: $FILTERED_PACKAGE_BLOB" >&2
  echo "Git attributes:" >&2
  git -C "$ARMBIAN_DIR" check-attr -a -- "$PACKAGE_RELATIVE" >&2 || true
  echo "Git status:" >&2
  git -C "$ARMBIAN_DIR" status --short -- "$PACKAGE_RELATIVE" >&2 || true
  git -C "$ARMBIAN_DIR" show "$EXPECTED_COMMIT:$PACKAGE_RELATIVE" > "$PACKAGE_LIST"
fi
RESTORED_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" hash-object "$PACKAGE_LIST")"
[ "$RESTORED_PACKAGE_BLOB" = "$EXPECTED_PACKAGE_BLOB" ] || fail "could not restore exact pinned Armbian CLI package list"
PACKAGE_LIST_SHA256="$(sha256sum "$PACKAGE_LIST" | awk '{print $1}')"
BOARD_CONFIG_SHA256="$(sha256sum "$BOARD_CONFIG_SRC" | awk '{print $1}')"

# The Armbian post-tweaks extension writes the fully configured rootfs here.
sudo rm -rf "$OUT_ROOTFS"
sudo install -d -m 0755 "$OUT_ROOTFS"

echo "Building upstream Armbian Noble ARM64 standard CLI userspace."
echo "BUILD_MINIMAL=no selects Armbian's default NetworkManager + Netplan stack."
echo "Root password, console autologin, first-login and first-run remain upstream defaults."
echo "No package removals or package-list overrides are applied."
(
  cd "$ARMBIAN_DIR"
  # Use Armbian's normal image pipeline so distro-specific and
  # distro-agnostic defaults, first-login, networking and first-run setup
  # are applied. The Panther extension exports SDCARD after final tweaks.
  # Kernel and U-Boot are supplied separately by the NA build.
  ./compile.sh build \
    PREFER_DOCKER=no \
    RELEASE=noble \
    BOARD=panther-x2 \
    BRANCH=current \
    BUILD_MINIMAL=no \
    BUILD_DESKTOP=no \
    EXPERT=yes \
    KERNEL_CONFIGURE=no \
    KERNELSOURCE=none \
    BOOTCONFIG=none \
    ROOTFS_TYPE=ext4 \
    COMPRESS_OUTPUTIMAGE=sha \
    SHARE_LOG=yes
)

ROOTFS_CACHE="$ARMBIAN_DIR/cache/rootfs"
[ -d "$ROOTFS_CACHE" ] || fail "Armbian rootfs cache directory was not created"
mapfile -t ROOTFS_ARCHIVES < <(find "$ROOTFS_CACHE" -maxdepth 1 -type f -name 'rootfs-arm64-noble-cli_*.tar.zst' -print | sort)
[ "${#ROOTFS_ARCHIVES[@]}" -eq 1 ] || fail "expected exactly one Armbian rootfs archive, found ${#ROOTFS_ARCHIVES[@]}"
ROOTFS_ARCHIVE="${ROOTFS_ARCHIVES[0]}"
tar --zstd -tf "$ROOTFS_ARCHIVE" >/dev/null || fail "Armbian rootfs archive integrity check failed"
BASE_ROOTFS_CACHE_SHA256="$(sha256sum "$ROOTFS_ARCHIVE" | awk '{print $1}')"

[ -s "$OUT_ROOTFS/etc/armbian-release" ] || fail "Armbian final rootfs export hook did not populate the output directory"

# Verify upstream Armbian's first-boot and login lifecycle, not a local imitation.
for f in \
  etc/armbian-release \
  root/.not_logged_in_yet \
  etc/profile.d/armbian-check-first-login.sh \
  usr/lib/armbian/armbian-firstlogin \
  usr/lib/armbian/armbian-firstrun \
  lib/systemd/system/armbian-firstrun.service \
  etc/systemd/system/serial-getty@.service.d/override.conf \
  etc/netplan/00-default-use-network-manager.yaml \
  lib/systemd/system/NetworkManager.service \
  etc/fstab \
  etc/securetty \
  var/lib/dpkg/status; do
  [ -e "$OUT_ROOTFS/$f" ] || fail "required Armbian default file is missing: $f"
done
[ -x "$OUT_ROOTFS/usr/lib/armbian/armbian-firstlogin" ] || fail "Armbian first-login program is not executable"
grep -Fq 'armbian-firstlogin' "$OUT_ROOTFS/etc/profile.d/armbian-check-first-login.sh" || fail "root login hook does not invoke Armbian first-login"
grep -Fq 'renderer: NetworkManager' "$OUT_ROOTFS/etc/netplan/00-default-use-network-manager.yaml" || fail "Armbian default NetworkManager renderer is missing"
grep -Fq -- '--autologin root' "$OUT_ROOTFS/etc/systemd/system/serial-getty@.service.d/override.conf" || fail "Armbian default serial root autologin is missing"
grep -Fxq 'ttyS2' "$OUT_ROOTFS/etc/securetty" || fail "Panther X2 serial console is not in securetty"
systemctl --root="$OUT_ROOTFS" is-enabled armbian-firstrun.service >/dev/null || fail "Armbian first-run service is not enabled"
systemctl --root="$OUT_ROOTFS" is-enabled NetworkManager.service >/dev/null || fail "Armbian default NetworkManager service is not enabled"
systemctl --root="$OUT_ROOTFS" is-enabled systemd-resolved.service >/dev/null || fail "Armbian default systemd-resolved service is not enabled"
awk -F: '$1 == "root" && length($2) > 0 && substr($2,1,1) != "!" && substr($2,1,1) != "*" { ok=1 } END { exit !ok }' "$OUT_ROOTFS/etc/shadow" || fail "Armbian default root password is absent or locked"

# Save a reviewable inventory of the complete installed package set.
sudo dpkg-query --admindir="$OUT_ROOTFS/var/lib/dpkg" \
  -W -f='${db:Status-Abbrev} ${binary:Package} ${Version}\n' \
  | awk '$1 == "ii" { sub(/^ii /, ""); print }' | sort \
  | sudo tee "$OUT_ROOTFS/ROOTFS-PACKAGES.txt" >/dev/null
ROOTFS_PACKAGES_SHA256="$(sha256sum "$OUT_ROOTFS/ROOTFS-PACKAGES.txt" | awk '{print $1}')"

sudo tee "$OUT_ROOTFS/ROOTFS-MANIFEST.txt" >/dev/null <<EOF
rootfs_distribution=Armbian
rootfs_release=noble
rootfs_architecture=arm64
rootfs_source_repository=https://github.com/armbian/build
rootfs_source_commit=$EXPECTED_COMMIT
rootfs_board=panther-x2
rootfs_board_family=rk35xx
rootfs_profile=standard-cli
build_minimal=no
build_desktop=no
kernel_source=none-provided-separately-by-NA
uboot_build=none-provided-separately-by-NA
networking_stack=NetworkManager
networking_stack_selection=Armbian-default-for-BUILD_MINIMAL-no
console_autologin=Armbian-default-CONSOLE_AUTOLOGIN-yes
first_login=upstream-Armbian-first-login-and-first-run
first_login_console_behavior=wait-for-Enter-then-set-root-password-and-create-default-user
root_password_policy=Armbian-upstream-default-1234-must-change-at-first-login
upstream_cli_package_list_sha256=$PACKAGE_LIST_SHA256
panther_x2_board_config_sha256=$BOARD_CONFIG_SHA256
armbian_base_rootfs_cache_sha256=$BASE_ROOTFS_CACHE_SHA256
rootfs_export_method=Armbian-post_post_debootstrap_tweaks-hook
installed_package_inventory_sha256=$ROOTFS_PACKAGES_SHA256
manual_package_installations=none
manual_package_removals=none
hardware_software_pruning=none-no-unsupported-package-confirmed
EOF
sudo chmod 0644 "$OUT_ROOTFS/ROOTFS-MANIFEST.txt" "$OUT_ROOTFS/ROOTFS-PACKAGES.txt"
sudo chown root:root "$OUT_ROOTFS/ROOTFS-MANIFEST.txt" "$OUT_ROOTFS/ROOTFS-PACKAGES.txt"
rm -f "$OUT_ROOTFS.upstream-packages"

echo "Armbian rootfs ready:"
cat "$OUT_ROOTFS/ROOTFS-MANIFEST.txt"
echo "Installed package count: $(wc -l < "$OUT_ROOTFS/ROOTFS-PACKAGES.txt")"
