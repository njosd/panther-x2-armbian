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

# Verify the pinned Armbian package-list entry without dereferencing Git symlinks
# as if their link text were package names. Noble's CLI list is a symlink to
# config/cli/common/main/packages in the pinned Armbian source.
PACKAGE_RELATIVE="config/cli/noble/main/packages"
PACKAGE_LIST="$ARMBIAN_DIR/$PACKAGE_RELATIVE"
[ -s "$PACKAGE_LIST" ] || fail "pinned Armbian Noble CLI package list is missing"
PACKAGE_ENTRY="$(git -C "$ARMBIAN_DIR" ls-tree "$EXPECTED_COMMIT" -- "$PACKAGE_RELATIVE")"
[ -n "$PACKAGE_ENTRY" ] || fail "pinned Armbian package-list entry is missing from Git tree"
read -r PACKAGE_MODE PACKAGE_TYPE EXPECTED_PACKAGE_BLOB PACKAGE_ENTRY_PATH <<< "$PACKAGE_ENTRY"
[ "$PACKAGE_ENTRY_PATH" = "$PACKAGE_RELATIVE" ] || fail "unexpected Armbian package-list tree entry"
case "$PACKAGE_MODE" in
  120000)
    EXPECTED_LINK_TARGET="$(git -C "$ARMBIAN_DIR" show "$EXPECTED_COMMIT:$PACKAGE_RELATIVE")"
    [ -L "$PACKAGE_LIST" ] || fail "pinned Armbian package list must remain a symbolic link"
    ACTUAL_LINK_TARGET="$(readlink "$PACKAGE_LIST")"
    [ "$ACTUAL_LINK_TARGET" = "$EXPECTED_LINK_TARGET" ] || fail "Armbian package-list symlink target differs from pinned source"
    PACKAGE_CONTENT="$(realpath "$PACKAGE_LIST")"
    case "$PACKAGE_CONTENT" in
      "$ARMBIAN_DIR"/*) ;;
      *) fail "Armbian package-list symlink resolves outside the pinned checkout" ;;
    esac
    PACKAGE_CONTENT_RELATIVE="${PACKAGE_CONTENT#"$ARMBIAN_DIR"/}"
    EXPECTED_CONTENT_BLOB="$(git -C "$ARMBIAN_DIR" rev-parse "$EXPECTED_COMMIT:$PACKAGE_CONTENT_RELATIVE")"
    ACTUAL_CONTENT_BLOB="$(git -C "$ARMBIAN_DIR" hash-object "$PACKAGE_CONTENT")"
    [ "$ACTUAL_CONTENT_BLOB" = "$EXPECTED_CONTENT_BLOB" ] || fail "Armbian package-list symlink target content differs from pinned source"
    echo "Verified Armbian package-list symlink: $PACKAGE_RELATIVE -> $ACTUAL_LINK_TARGET"
    echo "Verified package-list content blob: $ACTUAL_CONTENT_BLOB"
    ;;
  100644|100755)
    PACKAGE_CONTENT="$PACKAGE_LIST"
    RAW_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" hash-object "$PACKAGE_CONTENT")"
    if [ "$RAW_PACKAGE_BLOB" != "$EXPECTED_PACKAGE_BLOB" ]; then
      echo "NOTICE: Armbian regular package-list bytes differ from the pinned commit; restoring canonical upstream file." >&2
      echo "Expected commit blob: $EXPECTED_PACKAGE_BLOB" >&2
      echo "Raw working-tree blob: $RAW_PACKAGE_BLOB" >&2
      git -C "$ARMBIAN_DIR" show "$EXPECTED_COMMIT:$PACKAGE_RELATIVE" > "$PACKAGE_LIST"
    fi
    RESTORED_PACKAGE_BLOB="$(git -C "$ARMBIAN_DIR" hash-object "$PACKAGE_CONTENT")"
    [ "$RESTORED_PACKAGE_BLOB" = "$EXPECTED_PACKAGE_BLOB" ] || fail "could not restore exact pinned Armbian CLI package list"
    ;;
  *)
    fail "unsupported Armbian package-list Git mode: $PACKAGE_MODE"
    ;;
esac
PACKAGE_LIST_SHA256="$(sha256sum "$PACKAGE_CONTENT" | awk '{print $1}')"
BOARD_CONFIG_SHA256="$(sha256sum "$BOARD_CONFIG_SRC" | awk '{print $1}')"

# The Armbian post-tweaks extension writes the fully configured rootfs here.
sudo rm -rf "$OUT_ROOTFS"
sudo install -d -m 0755 "$OUT_ROOTFS"

# Require the previously built upstream rootfs archive. This packaging-only
# change must never silently fall back to reinstalling the complete userspace.
ROOTFS_CACHE="$ARMBIAN_DIR/cache/rootfs"
[ -d "$ROOTFS_CACHE" ] || fail "Armbian rootfs cache is missing; refusing a full userspace rebuild"
mapfile -t CACHED_ROOTFS_ARCHIVES < <(find "$ROOTFS_CACHE" -maxdepth 1 -type f -name 'rootfs-arm64-noble-cli_*.tar.zst' -print | sort)
[ "${#CACHED_ROOTFS_ARCHIVES[@]}" -eq 1 ] || fail "expected exactly one prebuilt Noble CLI rootfs cache archive; refusing a full userspace rebuild"
ROOTFS_ARCHIVE="${CACHED_ROOTFS_ARCHIVES[0]}"
tar --zstd -tf "$ROOTFS_ARCHIVE" >/dev/null || fail "prebuilt Armbian rootfs cache archive failed integrity check"
ROOTFS_CACHE_SHA256_BEFORE="$(sha256sum "$ROOTFS_ARCHIVE" | awk '{print $1}')"
echo "Reusing verified Armbian Noble ARM64 CLI rootfs cache: ${ROOTFS_ARCHIVE##*/}"
echo "Cached rootfs SHA-256: $ROOTFS_CACHE_SHA256_BEFORE"
echo "Only Armbian final tweaks/export, Panther validation, and image assembly will run."
echo "BUILD_MINIMAL=no selects Armbian's default NetworkManager + Netplan stack."
echo "Root password, console autologin, first-login and first-run remain upstream defaults."
echo "No package removals or package-list overrides are applied."
echo "APT cache isolation: disable Armbian host-side .deb/list cache for this diagnostic build."
echo "This prevents host-side apt lists from being copied into the target rootfs."
echo "Runner memory before Armbian build:"
grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo
echo "Runner filesystem capacity before Armbian build:"
df -h "$ARMBIAN_DIR" | tail -n 1

# Add temporary, read-only lifecycle probes to the pinned Armbian cleanup path.
# Exact-anchor checks make this fail closed if upstream source has changed.
python3 - "$ARMBIAN_DIR" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
image = root / "lib/functions/main/rootfs-image.sh"
trap = root / "lib/functions/rootfs/trap-rootfs.sh"

def replace_once(path, old, new, label):
    data = path.read_text()
    count = data.count(old)
    if count != 1:
        raise SystemExit(f"ERROR: expected one {label} anchor in {path}, found {count}")
    path.write_text(data.replace(old, new, 1))

replace_once(
    image,
    '\t# Completely and recursively unmount the directory. --> This will remove the tmpfs mount too <--\n\tumount_chroot_recursive "${SDCARD}" "SDCARD rootfs finished"',
    '\t# Panther read-only probe immediately before Armbian removes SDCARD.\n\tpanther_rootfs_export_diag "before-sdcard-removal" "" "${SRC}/../../work/rootfs"\n'
    '\t# Completely and recursively unmount the directory. --> This will remove the tmpfs mount too <--\n\tumount_chroot_recursive "${SDCARD}" "SDCARD rootfs finished"',
    "before SDCARD removal"
)
replace_once(
    image,
    '\t[[ -d "${SDCARD}" ]] && rm -rf --one-file-system "${SDCARD}"\n\n\t# Run the cleanup handler.',
    '\t[[ -d "${SDCARD}" ]] && rm -rf --one-file-system "${SDCARD}"\n'
    '\tpanther_rootfs_export_diag "after-sdcard-removal-before-handler" "" "${SRC}/../../work/rootfs"\n\n'
    '\t# Run the cleanup handler.',
    "after SDCARD removal"
)
replace_once(
    image,
    '\texecute_and_remove_cleanup_handler trap_handler_cleanup_rootfs_and_image\n\n\treturn 0',
    '\texecute_and_remove_cleanup_handler trap_handler_cleanup_rootfs_and_image\n'
    '\tpanther_rootfs_export_diag "after-cleanup-handler" "" "${SRC}/../../work/rootfs"\n\n'
    '\treturn 0',
    "after cleanup handler"
)
replace_once(
    trap,
    '\tdisplay_alert "Cleanup for rootfs and image" "trap_handler_cleanup_rootfs_and_image" "cleanup"\n',
    '\tdisplay_alert "Cleanup for rootfs and image" "trap_handler_cleanup_rootfs_and_image" "cleanup"\n'
    '\tpanther_rootfs_export_diag "cleanup-handler-enter" "" "${SRC}/../../work/rootfs"\n',
    "cleanup handler entry"
)
replace_once(
    trap,
    '\t[[ -f "${SDCARD}".raw ]] && rm -f "${SDCARD}".raw\n\n\treturn 0',
    '\t[[ -f "${SDCARD}".raw ]] && rm -f "${SDCARD}".raw\n'
    '\tpanther_rootfs_export_diag "cleanup-handler-exit" "" "${SRC}/../../work/rootfs"\n\n'
    '\treturn 0',
    "cleanup handler exit"
)
PY

(
  cd "$ARMBIAN_DIR"
  # Use Armbian's normal image pipeline so distro-specific and
  # distro-agnostic defaults, first-login, networking and first-run setup
  # are applied. The Panther extension exports SDCARD after final tweaks.
  # Kernel and U-Boot are supplied separately by the NA build.
  # Disable only the optional host-side APT cache for this diagnostic run:
  # Armbian otherwise copies host-side package indexes into the chroot and
  # refreshes them there. The previous run failed reading one copied
  # Noble Backports InRelease file with getline/ENOMEM. Package selection,
  # upstream defaults, and the resulting installed userspace are unchanged.
  USE_LOCAL_APT_DEB_CACHE=no ./compile.sh build \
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

# The Armbian extension already records final export and cleanup state.
# Its shell function is not visible here because compile.sh runs in a subshell.

[ -d "$ROOTFS_CACHE" ] || fail "Armbian rootfs cache directory disappeared during export"
mapfile -t ROOTFS_ARCHIVES < <(find "$ROOTFS_CACHE" -maxdepth 1 -type f -name 'rootfs-arm64-noble-cli_*.tar.zst' -print | sort)
[ "${#ROOTFS_ARCHIVES[@]}" -eq 1 ] || fail "expected exactly one Armbian rootfs cache archive after export"
[ "${ROOTFS_ARCHIVES[0]}" = "$ROOTFS_ARCHIVE" ] || fail "Armbian rootfs cache archive identity changed during export"
tar --zstd -tf "$ROOTFS_ARCHIVE" >/dev/null || fail "Armbian rootfs cache archive integrity check failed after export"
BASE_ROOTFS_CACHE_SHA256="$(sha256sum "$ROOTFS_ARCHIVE" | awk '{print $1}')"
[ "$BASE_ROOTFS_CACHE_SHA256" = "$ROOTFS_CACHE_SHA256_BEFORE" ] || fail "Armbian rebuilt or modified the cached userspace archive; refusing to treat this as an incremental export"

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
  etc/systemd/network/10-panther-x2-eth0.link \
  lib/systemd/system/NetworkManager.service \
  etc/fstab \
  etc/securetty \
  var/lib/dpkg/status; do
  sudo test -e "$OUT_ROOTFS/$f" || fail "required Armbian default file is missing: $f"
done
[ -x "$OUT_ROOTFS/usr/lib/armbian/armbian-firstlogin" ] || fail "Armbian first-login program is not executable"
sudo grep -Fq 'armbian-firstlogin' "$OUT_ROOTFS/etc/profile.d/armbian-check-first-login.sh" || fail "root login hook does not invoke Armbian first-login"
sudo grep -Fq 'renderer: NetworkManager' "$OUT_ROOTFS/etc/netplan/00-default-use-network-manager.yaml" || fail "Armbian default NetworkManager renderer is missing"
sudo grep -Fxq 'Path=platform-fe010000.ethernet' "$OUT_ROOTFS/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 rule does not match the verified onboard Ethernet path"
sudo grep -Fxq 'Type=ether' "$OUT_ROOTFS/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 rule does not restrict matching to Ethernet"
sudo grep -Fxq 'Name=eth0' "$OUT_ROOTFS/etc/systemd/network/10-panther-x2-eth0.link" || fail "Panther X2 eth0 rule does not assign eth0"
sudo grep -Fq -- '--autologin root' "$OUT_ROOTFS/etc/systemd/system/serial-getty@.service.d/override.conf" || fail "Armbian default serial root autologin is missing"
sudo grep -Fxq 'ttyS2' "$OUT_ROOTFS/etc/securetty" || fail "Panther X2 serial console is not in securetty"
sudo systemctl --root="$OUT_ROOTFS" is-enabled armbian-firstrun.service >/dev/null || fail "Armbian first-run service is not enabled"
sudo systemctl --root="$OUT_ROOTFS" is-enabled NetworkManager.service >/dev/null || fail "Armbian default NetworkManager service is not enabled"
sudo systemctl --root="$OUT_ROOTFS" is-enabled systemd-resolved.service >/dev/null || fail "Armbian default systemd-resolved service is not enabled"
sudo awk -F: '$1 == "root" && length($2) > 0 && substr($2,1,1) != "!" && substr($2,1,1) != "*" { ok=1 } END { exit !ok }' "$OUT_ROOTFS/etc/shadow" || fail "Armbian default root password is absent or locked"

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
network_interface_name=eth0
network_interface_name_rule=systemd-link-Path-platform-fe010000.ethernet
network_interface_configuration=Armbian-default-NetworkManager-Netplan-DHCP-unchanged
console_autologin=Armbian-default-CONSOLE_AUTOLOGIN-yes
first_login=upstream-Armbian-first-login-and-first-run
first_login_console_behavior=wait-for-Enter-then-set-root-password-and-create-default-user
root_password_policy=Armbian-upstream-default-1234-must-change-at-first-login
upstream_cli_package_list_sha256=$PACKAGE_LIST_SHA256
panther_x2_board_config_sha256=$BOARD_CONFIG_SHA256
armbian_base_rootfs_cache_sha256=$BASE_ROOTFS_CACHE_SHA256
rootfs_cache_reuse=verified-existing-Armbian-Noble-CLI-cache-no-package-rebuild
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
