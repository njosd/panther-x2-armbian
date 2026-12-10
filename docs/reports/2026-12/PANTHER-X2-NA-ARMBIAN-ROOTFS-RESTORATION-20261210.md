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

复核固定 Armbian commit `3f3849bf50bfadff94d0d488eb968bdaf970dc72` 后，确认需要区分两种产物：

- `rootfs` artifact 命令生成的是基础 rootfs 缓存。它完成 mmdebstrap、CLI 软件包安装和基础初始化，但不执行完整镜像阶段的 `install_distribution_specific`、`install_distribution_agnostic`、最终服务启用、首次登录和 root 密码配置。因此不能直接拿它作为 NA 最终根文件系统。
- 完整默认 `./compile.sh` 镜像流程会先使用/生成基础缓存，再执行发行版专用与通用配置。最终根文件系统在镜像组装前已经完成 Armbian 默认初始化。

最终方案因此显式调用 `./compile.sh build`，保留 Armbian 正常默认镜像流程（通过 `KERNELSOURCE=none`、`BOOTCONFIG=none` 不构建内核和 U-Boot），并设置 `PREFER_DOCKER=no`，让 Armbian 使用 Runner 原路径通过 sudo 运行，确保导出扩展能够定位同一工作区。另增加一个仅用于导出的 Panther 扩展：
- board config 启用 `panther-rootfs-export`。
- 扩展实现固定源码提供的 `post_post_debootstrap_tweaks` hook。该 hook 位于 `post_debootstrap_tweaks()` 末尾，Armbian 源码注释明确说明这是 rootfs 被复制到最终介质前最后一次修改的机会。
- hook 从 `$SDCARD` 导出已完成 Armbian distro-specific、distro-agnostic、customization、APT 清理及 post-tweaks 的根文件系统到仓库的 `work/rootfs`。
- 导出时排除构建机挂载的 `/dev`、`/proc`、`/sys`、`/run`、`/tmp` 内容，重建空的运行时挂载点，并从导出副本中移除 Armbian 临时部署的 QEMU 用户态二进制。
- 根文件系统缓存实际路径是 `$SRC/cache/rootfs`，归档命名为 `rootfs-arm64-noble-cli_*.tar.zst`。workflow 的缓存恢复/保存路径已统一到 `work/armbian-build/cache/rootfs`；这只缓存基础层，最终 rootfs 仍由完整镜像流程配置后导出。

依据固定源码：
- `lib/functions/cli/commands.sh`：`rootfs` 是独立 artifact 命令。
- `lib/functions/artifacts/artifact-rootfs.sh`：rootfs artifact 输出目录为 `cache/rootfs`。
- `lib/functions/rootfs/rootfs-create.sh`：基础 rootfs cache 只进行 mmdebstrap、CLI 包安装和基础处理。
- `lib/functions/main/rootfs-image.sh`：完整镜像阶段在基础缓存之后执行 `install_distribution_specific`、`install_distribution_agnostic`、customize hooks、APT 清理和 post-tweaks。
- `lib/functions/rootfs/post-tweaks.sh`：`post_post_debootstrap_tweaks` 是最终介质复制前的最后扩展 hook。

本轮代码提交：
- `55ec04c`、`8e3070b`：曾尝试 rootfs artifact-only 路径及其缓存目录；源码复核后确认 artifact-only 不满足完整初始化要求，现已由下述方案取代。
- `909ae14`：在 Panther board config 启用最终 rootfs 导出扩展。
- `e5b4aa3`：增加导出扩展实现。
- `2c2767d`：恢复完整 Armbian 默认镜像配置流程，并在脚本中安装导出扩展。
- `4a64769`、`9dd45c3`：将扩展加入 shell 语法检查及 rootfs 缓存 key。
- `557f21f`：导出时重建空运行时挂载点。
- `2aecc25`：检查最终导出目录，并区分基础 rootfs cache 哈希与最终导出方式。
- `38da8c1`：将输出目录清理/创建移到编译前，避免清除 hook 刚导出的根文件系统。\n- `80c9b2c`：禁用 Armbian 默认 Docker 重启路径，保证扩展中的工作区路径计算正确。\n- `915b0d3`：显式使用 `compile.sh build`，避免依赖 undecided 默认命令推断。\n- `2947c9c`：在 workflow 前置检查中验证导出扩展确实被 board config 启用。\n- `f8d1355`：修正导出根文件系统中 `/run/lock` 的标准 sticky 权限。

导出扩展另通过本地模拟 SDCARD 目录做了功能测试：确认 Armbian release 文件和普通系统文件被复制，构建机伪文件系统内容被排除，QEMU 临时二进制不进入导出结果，且 `/tmp`、`/dev/shm` 权限为 1777。该测试不等同于 Armbian CI 实际执行。\n\n以上是固定源码级审查和代码修正，尚未由 GitHub Actions 实际执行验证。没有启动 workflow，也没有操作 Panther X2 设备。

## 验证状态

| 项目 | 状态 |
|---|---|
| 6.1.193 内核与旧精简根文件系统启动 | 已由用户实机验证 |
| 旧精简系统网络协商 | 已观察到千兆链路；DHCP 地址尚未在本次上下文确认 |
| Armbian 根文件系统构建脚本 | 已恢复完整 Armbian 默认镜像初始化流程，并在最终 post-tweaks hook 导出 rootfs；待 CI 验证 |
| Armbian 默认首次登录流程 | 源码行为已核查，待新镜像实机验证 |
| 完整 Armbian + 6.1.193 组合启动 | 未验证 |
| 新镜像 DHCP 获取地址 | 未验证 |
| 新镜像写入或部署 | 未执行 |

本次修改只更新现有 NA workflow，不新建并行 workflow，不触发 GitHub Actions，也不操作 Panther X2 设备。
