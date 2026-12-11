# 项目 C：NA 镜像重新打包时复用 Armbian rootfs 缓存

日期：2026-12-11  
状态：**仓库修改已提交；新 workflow 尚未运行验证**

## 1. 背景

板载网卡固定命名 `eth0` 只需要在最终 rootfs 中增加 systemd `.link` 文件，不需要改变 Armbian 的软件包集合、内核或设备树。此前 workflow 将 `panther-rootfs-export.sh`、`10-panther-x2-eth0.link` 和 rootfs 构建脚本内容纳入 Armbian rootfs cache key，导致这些打包层小改动也会产生新缓存键，可能无法命中已生成的 Noble CLI rootfs 缓存。

## 2. 本次修改

### Workflow

文件：`.github/workflows/build-panther-x2-na.yml`

- Armbian rootfs 缓存键改为稳定标识：`panther-x2-na-armbian-rootfs-<ARMBIAN_BUILD_COMMIT>-noble-cli-v1`。
- 增加同一 Armbian commit 前缀的 `restore-keys`，以便恢复此前按脚本哈希保存的缓存。
- 保存成功恢复/导出的缓存到稳定键，后续只需精确命中。
- 将步骤名称改为“Export Panther rootfs from cached Armbian Noble CLI base”，不再把此阶段描述为重新构建完整用户空间。
- workflow 检查 rootfs manifest 中的缓存复用标记。

### Rootfs 导出脚本

文件：`scripts/panther-x2-na/build-armbian-rootfs.sh`

- 运行 Armbian 流程前，要求存在且仅存在一个 Noble CLI rootfs 缓存归档。
- 先执行归档完整性检查并记录 SHA-256。
- 缓存缺失或损坏时立即失败，禁止自动退回完整用户空间构建。
- Armbian 最终导出完成后再次检查缓存归档路径、完整性和 SHA-256；若缓存归档发生变化，则失败停止。
- rootfs manifest 记录缓存归档 SHA-256 与复用状态。

## 3. 不变项

- 不修改 kernel 6.1.193、kernel commit、DTS、U-Boot、Armbian 软件包选择或默认服务。
- 保留 Armbian 原版 Noble CLI、NetworkManager、Netplan、DHCP、首次登录及首次运行行为。
- 不新增 workflow，不创建第二套打包程序。
- 继续复用现有 kernel payload 缓存，最终仍只生成一个 Etcher 镜像 artifact。
- 不对 Panther X2 TF/eMMC 执行任何写入操作。

## 4. 验证要求

下一次 workflow 运行时，必须确认：

1. rootfs cache restore 命中精确键或同一 Armbian commit 的旧缓存前缀。
2. 日志显示复用已校验的 Noble CLI rootfs 缓存。
3. 没有执行完整软件包安装/重新生成 rootfs 缓存；缓存归档 SHA-256 前后相同。
4. kernel payload 仍命中 6.1.193 对应缓存。
5. rootfs manifest 存在 `network_interface_name=eth0`、正确的 `.link` 规则和缓存复用标记。
6. 最终仍只有一个 Etcher 镜像 artifact。

如果 cache restore 没有命中，脚本会在 Armbian build 前失败，不会继续完整用户空间构建。已启动的旧 workflow 不会自动采用本次提交；如旧 run 仍在执行，应先取消，再从最新 `main` 启动唯一 NA workflow。
