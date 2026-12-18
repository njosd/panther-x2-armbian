#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
RESOLVER="$ROOT/scripts/panther-x2-npu/resolve-kernel-source.sh"
ARMBIAN_DIR="$1"
VERSION_MODE="$2"
VERSION_NUMBER="$3"
DTS_CHOICE="$4"
UBOOT_VARIANT="$5"
MANIFEST="$6"

readonly ARMBIAN_REPO="https://github.com/armbian/build"
readonly ARMBIAN_COMMIT="3f3849bf50bfadff94d0d488eb968bdaf970dc72"
readonly DTS_PATH="arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts"
readonly DTS_A_COMMIT="c3c74d9402655c1e32aeed2276b937aa27cb067d"
readonly DTS_A_BLOB="5d0ce802558c20ee5d142197a4cb24313bd8277d"

[[ -d "$ARMBIAN_DIR/.git" ]] || { echo "Armbian source checkout is missing" >&2; exit 1; }
[[ "$(git -C "$ARMBIAN_DIR" rev-parse HEAD)" == "$ARMBIAN_COMMIT" ]] || { echo "Armbian source commit mismatch" >&2; exit 1; }

mkdir -p "$(dirname -- "$MANIFEST")"
resolver_output="$(mktemp)"
trap 'rm -f "$resolver_output"' EXIT
bash "$RESOLVER" "$VERSION_MODE" "$VERSION_NUMBER" "$RUNNER_TEMP/panther-kernel-resolver" "$resolver_output"
# shellcheck disable=SC1090
source "$resolver_output"

# The Armbian build is relaunched inside Docker. Embed the resolved identifiers
# into its board config instead of depending on custom host environment variables.
board_config="$ARMBIAN_DIR/config/boards/panther-x2.conf"
grep -q '__PANTHER_KERNEL_COMMIT__' "$board_config"
grep -q '__PANTHER_UBOOT_VARIANT__' "$board_config"
sed -i "s/__PANTHER_KERNEL_COMMIT__/$kernel_source_commit/g" "$board_config"
sed -i "s/__PANTHER_UBOOT_VARIANT__/$UBOOT_VARIANT/g" "$board_config"

# Install the Panther-specific systemd .link rule as an Armbian native
# extension. The hook runs during final rootfs tweaks inside Armbian's build
# container, so the rule is present in the actual image, not just on the host.
eth0_extension_src="$ROOT/scripts/panther-x2-npu/armbian/panther-x2-eth0.sh"
eth0_extension_dst="$ARMBIAN_DIR/userpatches/extensions/panther-x2-eth0.sh"
[[ -s "$eth0_extension_src" ]] || { echo "Panther X2 eth0 Armbian extension is missing" >&2; exit 1; }
grep -Fq 'enable_extension "panther-x2-eth0"' "$board_config" || {
  echo "Panther X2 board config does not enable its eth0 extension" >&2
  exit 1
}
bash -n "$eth0_extension_src"
mkdir -p "$(dirname "$eth0_extension_dst")"
install -m 0644 "$eth0_extension_src" "$eth0_extension_dst"
grep -Fq 'Path=platform-fe010000.ethernet' "$eth0_extension_src"
grep -Fq 'Name=eth0' "$eth0_extension_src"


kernel_source_dir="$kernel_source_dir"
git -C "$kernel_source_dir" checkout --detach "$kernel_source_commit"
git -C "$kernel_source_dir" cat-file -e "${kernel_source_commit}:${DTS_PATH}" || {
  echo "Selected generic Linux source does not contain the Panther X2 DTS: ${DTS_PATH}" >&2
  exit 1
}

# Bootstrap host build dependencies from resilient, isolated Ubuntu mirrors.
# Third-party runner sources cannot block this step; failed Ubuntu mirrors are
# tried in sequence, and dependency installation is mandatory.
apt_result="$RUNNER_TEMP/panther-apt-mirror.env"
PANTHER_APT_RESULT_FILE="$apt_result" bash "$ROOT/scripts/panther-x2-npu/install-build-dependencies.sh"
# shellcheck disable=SC1090
source "$apt_result"

# Generate the exact ARM64 defconfig from the selected kernel source version.
make -C "$kernel_source_dir" ARCH=arm64 defconfig

# Panther X2 has no onboard Wi-Fi or PCIe modem requirement. In this kernel
# source ATH11K_PCI explicitly selects MHI_BUS, so disabling MHI_BUS alone is
# insufficient: olddefconfig would silently turn it back on. Disable the
# Qualcomm ath11k WLAN family first, then the MHI/WWAN stack it would pull in.
# Keep generic PCI/PCIe support and all unrelated in-tree network drivers.
"$kernel_source_dir/scripts/config" --file "$kernel_source_dir/.config" \
  --disable ATH11K \
  --disable ATH11K_AHB \
  --disable ATH11K_PCI \
  --disable MHI_BUS \
  --disable MHI_BUS_DEBUG \
  --disable MHI_BUS_PCI_GENERIC \
  --disable WWAN \
  --disable MHI_WWAN_CTRL \
  --disable MHI_WWAN_MBIM

# Enable the in-tree RK356x RGA V4L2 mem2mem driver as a kernel module.
# Keep this change limited to the RGA prerequisites already validated against
# the selected exact generic Linux 6.1.y source; re-resolve and verify this config on every selected release. Do not add vendor RGA sources/overlays.
"$kernel_source_dir/scripts/config" --file "$kernel_source_dir/.config" \
  --enable MODULES \
  --enable ARCH_ROCKCHIP \
  --enable OF_OVERLAY \
  --enable DRM \
  --enable VIDEO_DEV \
  --enable V4L_MEM2MEM_DRIVERS \
  --module VIDEO_ROCKCHIP_RGA


make -C "$kernel_source_dir" ARCH=arm64 olddefconfig

# Required in-tree prerequisites for the pinned RKNPU PR #3 driver and
# the Panther X2 IOMMU/OPP device-tree layers. Resolve against this exact
# kernel source before Armbian receives the generated config.
"$kernel_source_dir/scripts/config" --file "$kernel_source_dir/.config" \
  --enable IOMMU_SUPPORT \
  --enable OF_IOMMU \
  --enable IOMMU_DMA \
  --enable ROCKCHIP_IOMMU \
  --enable PM_GENERIC_DOMAINS_OF \
  --enable PM_OPP \
  --enable PM_DEVFREQ \
  --enable DMA_SHARED_BUFFER \
  --module DRM_GEM_SHMEM_HELPER
make -C "$kernel_source_dir" ARCH=arm64 olddefconfig

for symbol in IOMMU_SUPPORT OF_IOMMU IOMMU_DMA ROCKCHIP_IOMMU PM_GENERIC_DOMAINS_OF PM_OPP PM_DEVFREQ DMA_SHARED_BUFFER; do
  grep -qx "CONFIG_${symbol}=y" "$kernel_source_dir/.config" || {
    echo "Required NPU kernel config did not resolve to y: CONFIG_${symbol}" >&2
    exit 1
  }
done
grep -qx 'CONFIG_DRM_GEM_SHMEM_HELPER=m' "$kernel_source_dir/.config" || {
  echo "Required NPU kernel config did not resolve to m: CONFIG_DRM_GEM_SHMEM_HELPER" >&2
  exit 1
}


for symbol in ATH11K ATH11K_AHB ATH11K_PCI MHI_BUS MHI_BUS_DEBUG MHI_BUS_PCI_GENERIC WWAN MHI_WWAN_CTRL MHI_WWAN_MBIM; do
  if grep -qE "^CONFIG_${symbol}=(y|m)$" "$kernel_source_dir/.config"; then
    echo "Unexpected enabled WLAN/MHI option: CONFIG_${symbol}" >&2
    exit 1
  fi
done

for symbol in MODULES ARCH_ROCKCHIP OF_OVERLAY DRM V4L_MEM2MEM_DRIVERS; do
  grep -qx "CONFIG_${symbol}=y" "$kernel_source_dir/.config" || {
    echo "Required RGA prerequisite is not enabled: CONFIG_${symbol}" >&2
    exit 1
  }
done
awk -F= '$1=="CONFIG_VIDEO_DEV" && ($2=="y" || $2=="m"){ok=1} END{exit !ok}' "$kernel_source_dir/.config" || {
  echo "Required RGA prerequisite is not enabled: CONFIG_VIDEO_DEV" >&2
  exit 1
}
grep -qx 'CONFIG_VIDEO_ROCKCHIP_RGA=m' "$kernel_source_dir/.config" || {
  echo "CONFIG_VIDEO_ROCKCHIP_RGA did not resolve to module=m" >&2
  exit 1
}
grep -q 'VIDEO_ROCKCHIP_RGA' "$kernel_source_dir/drivers/media/platform/rockchip/rga/Kconfig"
grep -q 'rockchip-rga.o' "$kernel_source_dir/drivers/media/platform/rockchip/rga/Makefile"

mkdir -p "$ARMBIAN_DIR/userpatches/config/kernel"
cp "$kernel_source_dir/.config" "$ARMBIAN_DIR/userpatches/config/kernel/panther-x2-generic-6.1.config"

# The vendor pcie_mhi directory has no Kconfig symbol: its Makefile declares
# obj-m unconditionally. A host-side source edit is lost when Armbian obtains
# its kernel tree inside Docker, so carry this as a normal Armbian kernel patch.
kernel_patch_dir="$ARMBIAN_DIR/userpatches/kernel/panther-x2-generic-6.1"
mkdir -p "$kernel_patch_dir"
python3 - "$kernel_source_dir/drivers/pci/Makefile" "$kernel_patch_dir/0001-disable-vendor-pcie-mhi.patch" <<'PY'
import difflib
import pathlib
import re
import sys

source = pathlib.Path(sys.argv[1])
patch = pathlib.Path(sys.argv[2])
original = source.read_text()
pattern = re.compile(r"^obj-\$\(CONFIG_PCI\)\s*\+=\s*pcie_mhi/\s*$", re.M)
matches = list(pattern.finditer(original))
if len(matches) != 1:
    raise SystemExit(
        f"Expected exactly one vendor pcie_mhi registration, found {len(matches)}"
    )
modified = pattern.sub("", original)
diff = "".join(difflib.unified_diff(
    original.splitlines(keepends=True),
    modified.splitlines(keepends=True),
    fromfile="a/drivers/pci/Makefile",
    tofile="b/drivers/pci/Makefile",
))
if not diff:
    raise SystemExit("Failed to generate vendor pcie_mhi disable patch")
patch.write_text(diff)
PY

cat > "$kernel_patch_dir/README.md" <<'EOF'
# Panther X2 generic Linux 6.1.y patch set

No unrelated RK35xx/Vendor patch series are inherited.
The Qualcomm ath11k WLAN family, its PCIe MHI dependency, WWAN MHI drivers,
and the vendor pcie_mhi module are disabled for Panther X2.
The pcie_mhi directory is excluded by 0001-disable-vendor-pcie-mhi.patch.
Standard PCI/PCIe support and unrelated in-tree network drivers remain enabled.
EOF

default_dts_file="$(mktemp)"
dts_a_file="$(mktemp)"
trap 'rm -f "$resolver_output" "$default_dts_file" "$dts_a_file"' EXIT
git -C "$kernel_source_dir" show "${kernel_source_commit}:${DTS_PATH}" > "$default_dts_file"
default_dts_blob="$(git -C "$kernel_source_dir" rev-parse "${kernel_source_commit}:${DTS_PATH}")"
selected_dts_blob="$default_dts_blob"

case "$DTS_CHOICE" in
  kernel_default)
    ;;
  a_version)
    git -C "$kernel_source_dir" cat-file -e "${DTS_A_COMMIT}:${DTS_PATH}"
    git -C "$kernel_source_dir" show "${DTS_A_COMMIT}:${DTS_PATH}" > "$dts_a_file"
    actual_a_blob="$(git -C "$kernel_source_dir" hash-object "$dts_a_file")"
    [[ "$actual_a_blob" == "$DTS_A_BLOB" ]] || {
      echo "Pinned DTS A blob identity mismatch" >&2
      exit 1
    }
    selected_dts_blob="$DTS_A_BLOB"
    patch_file="$ARMBIAN_DIR/userpatches/kernel/panther-x2-generic-6.1/0001-panther-x2-dts-a-version.patch"
    if diff -u --label "a/${DTS_PATH}" --label "b/${DTS_PATH}" "$default_dts_file" "$dts_a_file" > "$patch_file"; then
      rm -f "$patch_file"
    else
      diff_status=$?
      [[ "$diff_status" -eq 1 ]] || { echo "Failed to generate DTS A patch" >&2; exit 1; }
    fi
    ;;
  *)
    echo "Invalid DTS choice: $DTS_CHOICE" >&2
    exit 2
    ;;
esac

case "$UBOOT_VARIANT" in
  jp_tvbox|uboot_116) ;;
  *) echo "Invalid U-Boot choice: $UBOOT_VARIANT" >&2; exit 2 ;;
esac

export PANTHER_KERNEL_COMMIT="$kernel_source_commit"
export PANTHER_KERNEL_VERSION="$kernel_version"
export PANTHER_UBOOT_VARIANT="$UBOOT_VARIANT"
export PANTHER_DTS_CHOICE="$DTS_CHOICE"
{
  echo "PANTHER_KERNEL_COMMIT=$PANTHER_KERNEL_COMMIT"
  echo "PANTHER_KERNEL_VERSION=$PANTHER_KERNEL_VERSION"
  echo "PANTHER_UBOOT_VARIANT=$PANTHER_UBOOT_VARIANT"
  echo "PANTHER_DTS_CHOICE=$PANTHER_DTS_CHOICE"
} >> "${GITHUB_ENV:?GITHUB_ENV is not set}"

mkdir -p "$(dirname -- "$MANIFEST")"
cat > "$MANIFEST" <<EOF
Project: Panther X2 NPU
Armbian repository: ${ARMBIAN_REPO}
Armbian commit: ${ARMBIAN_COMMIT}
Armbian OS release: noble (Ubuntu 24.04 LTS)
Host build dependency APT mirror: ${apt_mirror}
Host build dependency sources: isolated Ubuntu Noble mirrors; third-party runner sources excluded
Kernel source repository: ${kernel_source_repository}
Kernel source branch: ${kernel_source_branch}
Kernel version: ${kernel_version}
Kernel source commit: ${kernel_source_commit}
Kernel source commit subject: ${kernel_source_commit_subject}
Kernel source commit date: ${kernel_source_commit_date}
Kernel configuration: generic ARM64 defconfig plus in-tree RGA module (CONFIG_VIDEO_ROCKCHIP_RGA=m)
Kernel compatibility patches: none\nRGA driver: in-tree drivers/media/platform/rockchip/rga; CONFIG_VIDEO_ROCKCHIP_RGA=m; no vendor source or DT overlay added
Kernel driver policy: ath11k WLAN, MHI/WWAN and vendor pcie_mhi disabled; standard PCI/PCIe and unrelated in-tree networking retained
Network interface naming: systemd .link rule maps verified platform-fe010000.ethernet onboard Ethernet to eth0; USB NICs unaffected
Network configuration: Armbian default NetworkManager, Netplan and DHCP unchanged
DTS choice: ${DTS_CHOICE}
DTS path: ${DTS_PATH}
DTS source blob SHA1: ${selected_dts_blob}
DTS A source commit: ${DTS_A_COMMIT}
DTS A expected blob SHA1: ${DTS_A_BLOB}
U-Boot choice: ${UBOOT_VARIANT}
U-Boot binary-asset repository: https://github.com/ophub/u-boot
U-Boot binary-asset commit: 6e70f41585f15c43f45fcae609adec1865e83eb5
U-Boot Armbian metadata anchor (not compiled): https://github.com/u-boot/u-boot
U-Boot metadata anchor commit: e092e3250270a1016c877da7bdd9384f14b1321e
EOF

{
  echo "kernel_version=$kernel_version"
  echo "kernel_source_commit=$kernel_source_commit"
  echo "dts_source_blob=$selected_dts_blob"
} >> "${GITHUB_OUTPUT:?GITHUB_OUTPUT is not set}"

echo "Prepared Armbian-native build inputs for Panther X2 NPU."
