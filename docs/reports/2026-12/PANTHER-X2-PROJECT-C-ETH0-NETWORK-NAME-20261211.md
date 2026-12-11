<a href=" 文件。
3. 在 SU08G TF 启动新镜像。
4. 验证接口名为 `eth0`、`ID_PATH=platform-fe010000.ethernet`、千兆链路和 DHCP 正常；确认不存在重复的 `end0` 板载接口。
5. 若新镜像不能正常命名或联网，保留原 193 镜像作为回退，不对 eMMC 作任何操作。

在上述实机验证完成前，不能将 eth0 命名标记为已验证，也不能把新镜像用于 eMMC 迁移。
"><a href=" 规则：

文件：`/etc/systemd/network/10-panther-x2-eth0.link`

```ini
[Match]
Path=platform-fe010000.ethernet
Type=ether

[Link]
Name=eth0
```

systemd 官方文档定义 `Path=` 匹配 udev 属性 `ID_PATH`，且 link 文件按文件名排序，首个匹配文件生效。10- 前缀早于发行版默认的 99-default.link，因此该规则优先匹配目标设备；匹配条件同时限定平台路径和 Ethernet 类型。参考：[systemd.link 官方文档](https://freedesktop.org/software/systemd/man/latest/systemd.link.html)。

## 3. 已修改的仓库文件

- `scripts/panther-x2-na/armbian/10-panther-x2-eth0.link`：新增固定命名规则。
- `scripts/panther-x2-na/armbian/panther-rootfs-export.sh`：Armbian 最终 rootfs 导出时，将规则安装到 `etc/systemd/network/`，并校验路径和名称。
- `scripts/panther-x2-na/build-armbian-rootfs.sh`：将规则列为必需文件，校验 Path/Type/Name，并写入 rootfs manifest。
- `scripts/panther-x2-na/pack-image.sh`：打包前后校验规则存在且内容正确，并将命名方案写入镜像 manifest。
- `.github/workflows/build-panther-x2-na.yml`：检查规则文件；验证 rootfs manifest；将新规则、导出扩展和 rootfs 构建脚本纳入 Armbian rootfs cache key，避免恢复不含规则的旧缓存。

## 4. 保持不变的部分

- 不修改 Linux kernel、DTS、U-Boot 或驱动。
- 不改变 Armbian 原版 NetworkManager、Netplan、DHCP 和默认服务。
- 不写入或修改当前运行中的 6.1.193 TF 系统。
- 不创建新的 workflow，不创建第二套打包程序。
- 继续使用唯一 NA workflow，仍然生成一个 Etcher 镜像 artifact。

## 5. 待完成验证

1. 运行唯一 NA workflow，输入仍为 kernel 6.1.193 和原 commit `0be2604739501bcf7f73769528fc0fcd4f499e71`，DTS 选择仍为 `current_default`。
2. 构建完成后检查 rootfs/image manifest 和打包镜像中的 "># 项目 C：板载网卡固定命名 eth0

日期：2026-12-11  
状态：**构建脚本已修改；新镜像尚未构建；实机 eth0 尚未验证**

## 1. 实机依据

用户在 6.1.193 / Armbian Noble 实机上执行：

```text
ID_NET_NAMING_SCHEME=v255
ID_NET_NAME_ONBOARD=end0
ID_PATH=platform-fe010000.ethernet
ID_NET_NAME=end0
```

此前已确认：
- 设备树 aliases/ethernet0 指向 `/ethernet@fe010000`。
- 实际设备平台路径为 `fe010000.ethernet`。
- 物理网卡当前名为 `end0`，驱动为 `st_gmac`。
- 当前系统由 systemd/udev 的默认可预测命名规则生成 `end0`，不是驱动故障。

## 2. 选定实现

只对该板载网卡应用 systemd </a></a>