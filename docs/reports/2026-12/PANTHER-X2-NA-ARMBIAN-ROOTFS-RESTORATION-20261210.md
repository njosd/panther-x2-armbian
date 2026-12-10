# Panther X2 NA：恢复原版 Armbian 根文件系统

日期：2026-12-10  
状态：构建流程代码已修正；尚未运行新构建，尚未进行新镜像硬件验证。

## 结论

此前 NA 流程使用 `debian:bookworm-slim` 自行拼装用户空间。这与项目要求不符：它遗漏了 Armbian 的原生账户、首次登录、首次启动服务、默认网络管理、默认软件包和维护工具。

新的 NA 根文件系统阶段改为直接使用固定版本的 Armbian Build Framework，生成 Panther X2 专用 board identity 下的完整 Noble ARM64 标准 CLI 用户空间。没有自行重写 Armbian 首次登录，也没有用 Debian slim 替代。

## 固定来源

- Armbian Build Framework：`https://github.com/armbian/build`
- 固定 commit：`3f3849bf50bfadff94d0d488eb968bdaf970dc72`
- 默认 CLI 软件包清单：该 commit 的 `config/cli/noble/main/packages`，构建脚本会校验其内容未被修改。
- Panther X2 board config：`scripts/panther-x2-na/armbian/panther-x2.conf`
- 构建入口：`scripts/panther-x2-na/build-armbian-rootfs.sh`

## 保留的 Armbian 默认行为

以下设置不在 Panther X2 board config 中覆盖：

- `ROOTPWD`：沿用 Armbian 默认初始 root 密码策略（默认值 1234，首次登录必须修改）。
- `CONSOLE_AUTOLOGIN=yes`：沿用 Armbian 默认串口 root 自动登录。
- `BUILD_MINIMAL=no`：使用 Armbian 标准 CLI，而非 minimal。
- 网络栈：Armbian 在 `BUILD_MINIMAL=no` 时默认选择 NetworkManager + Netplan；默认配置让 NetworkManager 管理所有设备并在有 carrier 时使用 DHCP。
- Armbian 的 first-login marker、登录 hook、`armbian-firstlogin`、`armbian-firstrun.service` 和首次启动密钥生成流程。
- 默认账户、用户创建向导、服务启用状态、软件包及系统维护工具。

首次串口登录时，Armbian 默认脚本会提示按 Enter 开始初始化，随后要求设置 root 密码，并按原版流程引导创建普通用户。root 账户仍保留。这里不跳过用户创建向导，因为那会偏离原版默认行为。

## Panther X2 必需适配

- `BOARD=panther-x2`，`BOARDFAMILY=rk35xx`，SoC 为 RK3566。
- 串口控制台为 `ttyS2:1500000`。
- Armbian 阶段设置 `KERNELSOURCE=none`、`BOOTCONFIG=none`，只是不重复构建内核和 U-Boot；NA 仍使用单独构建并已在设备上启动的内核、现有 U-Boot proper。
- 最终 root 分区为 ext3，因为当前 6.1.193 原生 ARM64 defconfig 提供 `CONFIG_EXT3_FS=y`，没有默认启用 ext4。Armbian 用户空间本身不因此裁减。
- 最终镜像只改写 `/etc/fstab` 中的 root、boot 分区来源，并移除 Armbian rootfs cache 为 initramfs 构建准备的虚拟 `/usr` 挂载项；其余 fstab 项保留。
- 保留 Armbian 默认 `/etc/hosts` 内容，只更新 Panther X2 主机名映射。

## 软件裁减规则

本次不从 Armbian 默认 CLI 软件包清单中删除任何软件，也不设置 `EXTRAWIFI=no`、不更改网络栈、不关闭默认服务。

当前设备日志曾枚举出 SDIO host/card（Linux mmc2），尚不足以证明无线硬件不存在。因此不能仅凭“当前不使用 Wi-Fi”删除无线相关软件或固件。后续只有在硬件证据确认某项软件对应的硬件不存在时，才建立有来源、有理由的裁减项。

## 构建前检查

构建脚本会在打包前检查：

- Armbian source commit 和默认 CLI package list 未偏离固定来源；
- first-login marker、profile hook、Armbian first-login 程序及 first-run service 存在；
- 串口 root autologin、securetty、NetworkManager、Netplan 和 systemd-resolved 保持预期状态；
- root 账户有可用的初始密码；
- 完整安装包清单被保存为 `ROOTFS-PACKAGES.txt`，根文件系统来源和哈希写入 `ROOTFS-MANIFEST.txt`。


## CI 第 11 次运行记录与修正

- 运行：NA workflow run #11，提交 `7e9e022e639a032041dcf4b1e6818a761a921ea2`。
- 失败步骤：`Build complete Armbian Noble ARM64 CLI root filesystem`。
- 失败位置：调用 `./compile.sh` 之前，包清单 `cmp` 校验报告从第 1 字节开始不一致。
- 结论边界：本次没有进入 Armbian rootfs 编译，也没有开始内核构建或镜像组装；日志没有保留 Runner 上两个文件的具体字节，因此不能据此认定上游包清单被修改，也不能确定差异的具体来源。
- 修正提交：`2b4492c67cd947573f26f3ebfc563fb015506601`。
- 修正内容：改用 Git 的路径感知 clean-filter 计算工作区文件的 blob ID，并与固定 commit 的 tree blob ID 比较；若仍不一致，输出两个 blob ID、工作区 SHA256 和 Git diff。这样避免单纯原始字节比较造成误报，同时仍会阻止真实内容变更。
- 尚未验证：修正后的校验是否通过，以及后续 Armbian rootfs、内核和镜像构建。没有触发新 workflow。


### 第二次 CI 校验结果与处理

- 第二次运行仍在 `./compile.sh` 前失败；固定包清单 blob 为 `c4f91f419db6cbbcd9827e67d8c876a0a17d72df`，工作区路径过滤 blob 为 `f8cfbad5a1ae34a7dfd4af7273f338274f35ff31`。
- 同一日志中的 Git diff 为空，说明单凭该输出还不能确定差异来自工作区内容、index 或属性过滤；不把原因武断归结为 CRLF。
- 修正提交：`0f1cc65db89b095fdf1eec3964f93949001aa5c1`。
- 新逻辑在 disposable Armbian build checkout 中记录 commit/index/raw/filtered blob、Git attributes 和 status；若工作区原始字节与固定 commit 不同，则从固定 commit 直接恢复该文件，再用 raw Git blob ID 验证必须与上游 blob 完全一致。只有验证通过才会进入 `./compile.sh`。
- 这不会修改仓库中的默认包清单，也不会删减或添加软件包；它确保实际参与 Armbian 构建的清单就是固定上游版本。
- 尚未由 GitHub Actions Runner 验证新逻辑；未触发构建。


## Armbian rootfs 构建路径复核（2026-12-11）

复核固定 Armbian commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 的 CLI 源码后，发现原调用方式还存在两个问题，已在仓库修正：

1. 原脚本调用 `./compile.sh` 默认命令，会进入 `cli_standard_build_run`，执行完整 Armbian image build，而本项目只需要 rootfs tarball。
2. Armbian rootfs artifact 的实际输出目录由 `artifact_rootfs_prepare_version()` 明确设为 `${SRC}/cache/rootfs`，不是 `${SRC}/build/cache/rootfs`。归档命名为 `rootfs-${ARCH}-${RELEASE}-${cache_type}_${version}.tar.zst`；本项目的标准 CLI 目标为 `rootfs-arm64-noble-cli_*.tar.zst`。

因此改为调用 Armbian 原生 `./compile.sh rootfs RELEASE=noble BOARD=panther-x2 BRANCH=current BUILD_MINIMAL=no BUILD_DESKTOP=no EXPERT=yes SHARE_LOG=yes`，只构建 rootfs artifact，不构建第二份完整 Armbian 镜像；缓存恢复/保存路径统一为 `work/armbian-build/cache/rootfs`，并只接受符合 ARM64 Noble CLI 命名的归档。

依据固定源码：
- `lib/functions/cli/commands.sh`：`rootfs` 命令映射到 artifact handler，`WHAT='rootfs'`。
- `lib/functions/artifacts/artifact-rootfs.sh`：rootfs artifact 需要 RELEASE/ARCH；BOARD 存在时会加载 board 与 family 配置；输出目录为 `cache/rootfs`。
- `lib/functions/main/build-packages.sh`：默认完整镜像构建会准备 U-Boot、kernel（若启用）及 firmware/BSP 等 artifact；本项目不需要走完整镜像命令。
- `lib/functions/artifacts/artifact-rootfs.sh` 的 rootfs build 实现直接调用 `create_new_rootfs_cache` 并生成 tarball。

本次提交：
- `55ec04c`：改用 Armbian rootfs artifact 命令，并修正归档查找目录和文件名。
- `8e3070b`：修正 workflow 的 rootfs 缓存恢复/保存目录。

以上是源码级审查和代码修正，尚未由 GitHub Actions 实际执行验证。没有启动 workflow，也没有操作 Panther X2 设备。

## 验证状态

| 项目 | 状态 |
|---|---|
| 6.1.193 内核与旧精简根文件系统启动 | 已由用户实机验证 |
| 旧精简系统网络协商 | 已观察到千兆链路；DHCP 地址尚未在本次上下文确认 |
| Armbian 根文件系统构建脚本 | 包清单恢复逻辑已更新；已改为 rootfs artifact 命令并修正缓存路径，待 CI 验证 |
| Armbian 默认首次登录流程 | 源码行为已核查，待新镜像实机验证 |
| 完整 Armbian + 6.1.193 组合启动 | 未验证 |
| 新镜像 DHCP 获取地址 | 未验证 |
| 新镜像写入或部署 | 未执行 |

本次修改只更新现有 NA workflow，不新建并行 workflow，不触发 GitHub Actions，也不操作 Panther X2 设备。
