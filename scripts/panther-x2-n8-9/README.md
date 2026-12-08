# Panther X2 Project A — N8-9 Ethernet/TF comparison build

Status: **A/B Etcher PREPARE-ONLY images built and uploaded.** Run `47857108001` completed all jobs successfully. A general Linux 6.1.134 and B RK35xx BSP Linux 6.1.99 both built the kernel Image and Panther X2 DTB, passed static DTB PHY binding and TF image-layout checks, and produced uploaded Etcher images. The B-only Mali disable retry fix in commit `55c0f4a172f3f40460506515c536ab32ecf9eaeb` is validated: the cache-restored B build passed configuration checks and completed packaging. No TF flashing, hardware boot, or physical Ethernet test has occurred.

## Purpose and strict scope

A/B are diagnostic comparison images, not production releases or complete BSP ports. The only functional targets are:

1. Boot the existing Panther X2 boot chain and Linux kernel from the SU08G TF card.
2. Mount/read the TF 3E_DATA partition.
3. Bring up and diagnose the onboard GMAC1 + RTL8211F Ethernet path.
4. Verify PHY binding, link/speed/duplex, DHCP, gateway/DNS reachability, and bidirectional TCP/UDP traffic.
5. Capture complete UART boot logs.

USB, Wi-Fi, Bluetooth, display/audio/video, GPU/NPU and all other non-network peripherals are out of scope. Do not port, repair or test them. The existing eMMC SPL is only a boot prerequisite; N8-9 never writes eMMC. Leave the 64GB SN64G card untouched; use only SU08G for this test.

## Fixed kernel sources

- A — general 6.1.134: `unifreq/linux-6.1.y@c3c74d9402655c1e32aeed2276b937aa27cb067d`
- B — first complete RK35xx BSP import, 6.1.99: `unifreq/linux-6.1.y-rockchip@e1ae5c80f59ecd3f7cdd285c35110d21d42923d8`
- Shared historical config source: `ophub/kernel@bb8963e789d1be07ac41ed25a8f04de96768dc18`
  - A: `kernel-config/release/general/config-6.1`
  - B: `kernel-config/release/rk35xx/config-6.1`
- Both config templates identify Arm GNU Toolchain 14.2.Rel1 / GCC 14.2.1.
- Official toolchain asset metadata: `ophub/kernel` release tag `toolchain`, size 152,227,388 bytes, SHA-256 `47aeefc02b0ee39f6d4d1812110952975542d365872a7474b5306924bca4faa1`. CI must download and independently verify this digest before use.

## Minimal DTS preparation

`prepare-bsp-dts.py <general-source-root> <bsp-source-root>` copies the pinned Panther X2 DTS from A into B, removes only the general-only `usb_host0_xhci` overlay (USB is out of scope), and adds the Panther DTB to the BSP Rockchip DTS Makefile.

The script does not adapt USB or any other peripheral. It preserves the board's GMAC1/RGMII/PHY, SDHCI/mmc0 TF and UART2 definitions from the pinned DTS. It edits source checkout files only and never accesses hardware. The kernel build must compile the DTB and the artifact manifest must record its hash. Runtime validation is limited to Ethernet and TF; UART is used for logs.

## Interactive test environment

- `Dockerfile` builds the ARM64 Bookworm 3E_DATA tool environment from Debian snapshot `20261201T000000Z`.
- Required network tools: `iproute2`, `ethtool`, `tcpdump`, `iperf3`, `isc-dhcp-client`, `iputils-ping`, `bind9-dnsutils`.
- `initramfs/init` reuses the existing static BusyBox applet set and calls `3e/enter-3e.sh --interactive` after mounting the SU08G TF 3E_DATA partition.
- It does not mount eMMC, automatically raise eth0, change EEE, configure IP, send ARP/ping, or emit test frames. User manually starts each network test.
- The G6-A old uInitrd and BL-01 automatic startup are not reused. Build one shared N8-9 interactive uInitrd and one shared 3E_DATA tool rootfs for A/B.

## Etcher image boot chain

The image uses the existing mixed boot chain:

1. Existing eMMC user-area LBA64 SPL (read-only prerequisite; never written by N8-9).
2. TF LBA16384 JP-TvBox U-Boot proper, SHA-256 `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`.
3. TF PANTHER_BOOT kernel Image, uInitrd and Panther X2 DTB.

The Etcher image depends on the existing eMMC SPL and is not a standalone bootloader image. Use SU08G only; leave SN64G and eMMC untouched.

## CI preparation scripts

- `buildenv/Dockerfile` builds one AMD64 kernel build environment using the fixed Debian Bookworm snapshot and verifies the Arm GNU Toolchain tarball SHA before extraction.
- `buildenv/buildenv-info.sh` records compiler and host-tool versions.
- `Dockerfile` builds the ARM64 3E_DATA tool rootfs with the manually invoked DHCP/ping/DNS tools.
- `prepare-common.sh` reuses the historical static BusyBox binary, replaces the old BL-01 `/init` with the N8-9 interactive init, creates one shared uInitrd and compresses the 3E_DATA rootfs.
- `build-kernel.sh A|B ...` checks out the exact source/config commits, applies the B DTS mapping only for sample B, normalizes config with the pinned compiler, builds only kernel Image and Panther DTB; all required GMAC/RTL8211F and MMC/TF drivers are built into the kernels, so no modules are packaged. For B only, the out-of-scope Mali Bifrost/Midgard kernel drivers are disabled because the pinned config requests an embedded CSF firmware blob that is absent from the source checkout; this does not change the Ethernet/TF test scope.
- `pack-image.sh A|B ...` packages the sample into the frozen SU08G Etcher raw-image layout, checks the final DTB, filesystem/GPT, U-Boot proper and empty TF SPL region, and emits image hashes.

CI status for run `47857108001`: all five jobs completed successfully (static syntax, shared inputs, A build/package, B build/package; buildenv-only job was correctly skipped because the shared build environment was already available). A artifact `panther-x2-n8-9-A-linux-6.1.134-Etcher-PREPARE-ONLY` uploaded as artifact ID `16078420647`. B artifact `panther-x2-n8-9-B-linux-6.1.99-RK35xx-Etcher-PREPARE-ONLY` uploaded as artifact ID `16076743390`. B kernel release: `6.1.99-n8-9-b`; B DTB PHY binding passed; B image raw SHA-256 `14ce7bc2476b49edf55ba0703c97cfdf34589a471bfc4cbd6659382c1c7cabe8`; compressed SHA-256 `c3448b65ef0f3af41af2a30923b2090edcdbeec454e369773885b406e3539170`. The log also shows `drivers/rknpu/built-in.a` compiled, which is build evidence only, not NPU runtime validation. Commit `55c0f4a172f3f40460506515c536ab32ecf9eaeb` is validated against the cache-restored B build. No TF write, hardware boot or physical Ethernet test has occurred.

## Build policy

- One dedicated workflow dispatch for N8-9.
- Build common 3E_DATA and interactive initramfs once.
- Build A once, upload its Etcher raw image, then build B once. Do not run parallel full builds.
- A/B images need only kernel Image, Panther DTB, shared interactive initramfs/3E_DATA, boot scripts, manifests and SHA-256. No kernel modules are built or packaged.
- Do not add optional peripheral firmware, modules, or tests merely to make either image feature-complete.
- No TF flashing or real-device test is performed by CI. User flashes SU08G and performs the controlled Ethernet comparison.
- Do not trigger the workflow until host/container dependencies, action SHAs, final configs, minimal DTS patch and artifact inputs are frozen.


## 2026-12-08 实机基线与错误 B 历史样本归档（状态更新）

本节覆盖上方较早的 PREPARE-ONLY / 未实机测试状态说明；历史构建记录保留，不删除。

- A 实机基础网络报告：[N8-9 A / Linux 6.1.134 实机网络基线](../../docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-A-6.1.134-ETHERNET-BASELINE-20261208.md)。已核实 SU08G 卡上 A 文件身份；实机 RTL8211F 1Gbps Full、DHCP DORA、网关 Ping 5/5。仅基础有线网络 PASS。
- 错误 B 独立历史档案：[N8-9 错误 B 样本历史基线档案](../../docs/reports/2026-12/PANTHER-X2-PROJECT-A-N8-9-WRONG-B-HISTORICAL-BASELINE-20261208.md)。Artifact ID `16125971989`，记录 ZIP、压缩镜像、原始镜像、Image、DTB、uInitrd、boot.scr 哈希，以及源码/配置/DTS/启动链和 A/B 差异。
- 错误 B Manifest 的 `project=Panther-X2-Project-A-N8-9` 是历史打包元数据错误，按原样记录，不代表 B 实际内核来自 A。
- **B 实机证据边界：**现存 B Manifest 标记 `hardware_boot=NOT_RUN`，而历史 SU08G 文件哈希对应 A。故本档案不把 A 的实机网络日志转记为 B PASS；B Artifact 构建身份已确认，B 的独立实机身份/网络证据待闭环。
- 三方对照原则：保留 A 与错误 B 的共同项和差异项，不把任何一类提前定性为根因；待正确 B 独立归档后，再比较 A / 错误 B / 正确 B 的源码、配置、Image、DTB、启动资产、运行态和网络结果。
- 本次只新增文档归档与索引，不触发构建、不刷写 TF、不操作 eMMC，也不重复 A 已完成的实机采集。
