# Panther X2 NA：回归原版 Armbian 镜像流程

日期：2026-12-11  
状态：**已在独立分支整理代码；尚未运行 CI；未合并 main；未进行设备测试。**

分支：`na-upstream-armbian-image`  
基线：`6ce1bfa40f6937af5c495981bfbae910e860cf81`

## 目标

最终系统的软件使用体验应尽可能等同于固定版本的原版 Armbian。项目只负责 Panther X2 必要的板级适配，以及确有硬件依据的驱动/软件裁剪。

不在最终系统中加入项目自定义服务、网络配置、登录提示、诊断程序、构建清单或额外管理工具。

## 已核实的原版 Armbian 镜像布局

固定 Armbian build commit：

`3f3849bf50bfadff94d0d488eb968bdaf970dc72`

NA workflow run `48678900594` 的日志证明，Armbian 的 `./compile.sh build` 已经完整生成镜像，原始文件为：

`Armbian-unofficial_26.11.0-trunk_Panther-x2_noble_current_generic.img`

日志中的镜像结构：

- GPT 分区表。
- 只有一个根分区。
- 分区 1 从 LBA 32768 开始。
- 根文件系统为 ext4。
- `/boot` 位于根分区内。
- 原版镜像生成了约 2.41 GiB 的完整镜像。
- Armbian 原版首次启动扩容流程保留在根文件系统内。

此前项目自行创建了独立 PANTHER_BOOT 与 PANTHER_ROOT 分区、重新格式化 ext3/ext4、复制 rootfs、改写 fstab 和 hostname。这些步骤并非当前 Armbian 镜像布局所必需，应取消。

## 新流程

1. 从固定 commit 检出 Armbian build。
2. 仅安装 Panther X2 board config，不启用自定义 rootfs extension。
3. 调用 Armbian 原版 `./compile.sh build`，由 Armbian 自己完成 rootfs 初始化、软件包安装、首次登录配置、网络默认设置、分区和镜像生成。
4. 内核独立构建，沿用目标内核版本的 ARM64 defconfig，只增加原版 Armbian ext4 根分区所必需的内建 ext4 支持；仅排除 vendor tree 中无对应板载硬件的 Quectel Qualcomm PCIe-MHI 蜂窝调制解调器驱动，保留通用 PCI/PCIe 支持。
5. 在 Armbian 原始镜像副本上写入已经固定校验的 U-Boot proper，并替换 Panther X2 必需的 Image、DTB 和 boot.scr。
6. 将内核模块安装到对应的 `/lib/modules/<release>`。
7. 构建来源、内核配置和校验信息作为镜像外部 artifact 上传，不写入最终系统。

## 保留的 Panther X2 适配

- Panther X2 / RK3566 board identity。
- `ttyS2:1500000` 串口参数。
- Panther X2 对应 DTB。
- 项目指定的内核源码版本与 commit。
- 已验证的 U-Boot proper，写入 TF 镜像 LBA 16384。
- 已有 eMMC SPL 仍是启动链前置条件；TF 镜像不包含 SPL。
- 内核内建 ext4 支持，以便直接挂载 Armbian 原版 ext4 根分区。

## 已移除的额外干预

- 自定义 `panther-rootfs-export` Armbian extension。
- 单独的 rootfs 导出脚本及其 marker/package-list 完整性检查。
- 自行创建 GPT、格式化根文件系统和复制 rootfs 的镜像打包流程。
- 将 rootfs/kernel manifest 写入最终系统。
- 手工修改 hostname、hosts 和 fstab。
- 为构建诊断而强制关闭 Armbian APT cache 的环境变量。
- 与 Panther X2 无关的 PCIe MHI / QCA NSS 源码补丁；改为仅从 PCI 构建列表排除 Quectel PCIe-MHI 蜂窝调制解调器驱动，不影响通用 PCI/PCIe。

MHI/NSS 补丁原本是为了处理上游 vendor driver 对外部 QSDK NSS callback 的错误依赖；它不是 Panther X2 硬件适配。新流程不再改写该驱动源码。如果原生 defconfig 的完整模块构建再次遇到此依赖，应把它作为上游源码/配置兼容问题单独分析，而不是在镜像中夹带项目补丁。

## 软件裁剪原则

当前不额外裁剪 Armbian 软件包，不关闭 Wi-Fi、Bluetooth、USB、通用 PCI/PCIe 或其他硬件支持。内核 vendor tree 中有一个 Quectel Qualcomm PCIe-MHI 蜂窝调制解调器驱动，它不是 PCIe 控制器或通用 PCIe 支持；当前 Panther X2 板载硬件清单没有对应的 Quectel MHI 调制解调器，因此只从构建列表排除这一专用驱动。若后续确认存在对应设备，再恢复。其他裁剪必须有明确硬件证据。不能仅因为当前暂时不用某功能就删除其支持。

## 缓存和 workflow

- 继续使用原有单一 NA workflow 和 single-image concurrency group。
- Armbian rootfs cache 使用原生 cache 目录。
- 新 rootfs cache key 增加兼容 restore prefix，尝试复用此前相同 Armbian commit 的缓存。
- 内核缓存仍按版本、准确源码 commit、DTS 选择、工具链版本和构建脚本哈希区分。
- 最终 artifact 是一个原版 Armbian 镜像副本经必要硬件适配后的 `.img`，不再手工压缩/重建 rootfs。
- 不启动并行 workflow，不触碰设备。

## 当前代码变更状态

已在分支 `na-upstream-armbian-image` 修改：

- `.github/workflows/build-panther-x2-na.yml`：改为完整调用 Armbian 原版镜像构建，然后进行必要的内核/启动组件适配。
- `scripts/panther-x2-na/armbian/panther-x2.conf`：移除 rootfs export extension，仅保留板级身份和启动相关硬件信息。
- `scripts/panther-x2-na/build-kernel.sh`：移除 MHI/NSS 补丁；保留 ARM64 defconfig，启用内建 ext4，并仅排除 Quectel PCIe-MHI 蜂窝调制解调器驱动。
- `scripts/panther-x2-na/adapt-armbian-image.sh`：改为适配 Armbian 原始镜像副本，不再新建分区或复制 rootfs。
- 删除 `build-armbian-rootfs.sh`、`panther-rootfs-export.sh`、旧 `boot.cmd` 和 MHI/NSS patch。

## 尚未验证

- [ ] 新 workflow YAML 和 shell 脚本在 Runner 上通过语法检查。
- [ ] Armbian rootfs cache 是否能从旧 key 前缀恢复。
- [ ] 完整 Armbian image 构建及输出文件定位。
- [ ] 新内核启用内建 ext4 后完成 Image、DTB、模块构建。
- [ ] 在原版 Armbian 镜像上写入 U-Boot proper 并替换启动组件。
- [ ] 生成唯一 Etcher `.img` artifact 并核对外部校验信息。

没有启动新 workflow，没有声称新镜像已生成，也没有进行 TF/eMMC 写入或硬件启动、网络验证。

## 旧报告说明

`PANTHER-X2-NA-PACKAGING-CORRECTION-20261210.md` 与 `PANTHER-X2-NA-ARMBIAN-ROOTFS-RESTORATION-20261210.md` 记录的是旧的独立 rootfs 导出/手工打包阶段。其镜像布局、ext3 选择、rootfs export 和 manifest 注入方案均已被本报告所述方案取代，不应作为当前 NA 构建实施依据。
