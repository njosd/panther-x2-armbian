# N8-9 前置：6.1.65 → 6.1.116 内核升级渠道只读溯源

- 日期：2026-12-07
- 范围：仓库与公开源码静态审计；未访问 Panther X2 实机，未运行升级程序，未修改设备。
- 目的：解释 6.1.65 升级到 6.1.116 时为何没有自动切换到 RK35xx BSP，并为 N8-9 版本对照补充发布渠道维度。

## 1. 结论摘要

**已验证：Ophub 的内核更新工具按设备当前配置的发布渠道更新，不会仅因设备 SoC 是 RK3566 或存在更新的 RK35xx BSP，就自动从通用内核渠道迁移到 BSP。**

更新工具从 `/etc/ophub-release` 读取 `KERNEL_REPO`、`KERNEL_TAGS` 等字段；`KERNEL_TAGS` 用于选择对应的 GitHub Release 标签。脚本对当前配置的渠道查询版本，并在该渠道内下载内核。脚本支持通过显式 `-u/--kernel_Usage` 参数覆盖渠道；没有该参数时沿用系统记录的渠道。

这能解释为什么 6.1.65 → 6.1.116 可保持通用内核系列，而不会自动切换 RK35xx BSP。

## 2. 源码机制证据

审计对象：Ophub `amlogic-s9xxx-armbian` 仓库中的 `build-armbian/armbian-files/common-files/usr/sbin/armbian-update`，固定审计 ref：

- Repo: `ophub/amlogic-s9xxx-armbian`
- Commit: `eb99c3c6f8f6780e280d5e90ed03c932725164cc`
- 文件：[armbian-update](https://github.com/ophub/amlogic-s9xxx-armbian/blob/eb99c3c6f8f6780e280d5e90ed03c932725164cc/build-armbian/armbian-files/common-files/usr/sbin/armbian-update)

关键逻辑：

1. `init_var()` 读取当前 `uname -r`，并加载 `/etc/ophub-release`。
2. 从 release 文件取得 `KERNEL_REPO` 和 `KERNEL_TAGS`。
3. 未指定仓库时，默认使用 `ophub/kernel`。
4. `-u/--kernel_Usage` 可以显式覆盖 `KERNEL_TAGS`；未指定时保留 release 文件原值。
5. `query_version()` 根据 `KERNEL_TAGS` 查询相应 Release 资源。
6. 安装目标由所选渠道和用户指定版本共同决定，不会自动比较“通用内核”与“BSP 内核”哪个更适合当前 SoC。

因此，渠道是更新选择的前置条件，内核版本号不是跨渠道迁移策略。

## 3. Panther 黄金基线记录

仓库既有证据：

- 6.1.65 原始镜像审计记录 `KERNEL_REPO=ophub/kernel`、`KERNEL_TAGS=stable`，后缀为 `-ophub`。见 [6.1.65 原始镜像审计](PANTHER-X2-PROJECT-A-6.1.65-ORIGINAL-IMAGE-AUDIT-20261123.md)。
- 6.1.116 历史系统记录包含 `KERNEL_REPO=ophub/kernel`、`KERNEL_TAGS=6.1.y`、`KERNEL_VERSION=6.1.116`、`FDTFILE=rk3566-panther-x2.dtb`。另一份历史审计保存 `KERNEL_TAGS=stable`。这两种 tag 记录存在差异，可能对应不同时间点或字段规范化；目前不能据此还原每次升级时的确切 tag。
- 6.1.116 的 kernel release 后缀为 `-ophub`，源码候选属于 `unifreq/linux-6.1.y` 通用系列。
- 6.1.174 构建来源记录明确指向 `ophub/linux-6.1.y-rockchip`、`rk35xx` 配置和 `kernel_rk35xx` 发布渠道，属于不同产品线。

相关本仓库证据：
- [6.1.65 原始镜像审计](PANTHER-X2-PROJECT-A-6.1.65-ORIGINAL-IMAGE-AUDIT-20261123.md)
- [原始软件镜像来源审计](PANTHER-X2-ORIGINAL-SOFTWARE-IMAGE-PROVENANCE-20261120.md)
- [6.1.116 / 6.1.174 网络核心多版本审计](PANTHER-X2-B2-0-DIRECTION-2-NETWORK-CORE-MULTIVERSION-DIFF-PROGRESS-20261124.md)
- [N8-8 软件差异审查](../2026-12/PANTHER-X2-PROJECT-A-N8-8-MAC-PHY-TX-SOFTWARE-DIFF-REVIEW-20261207.md)

## 4. 证据等级与限制

### 已验证

- 更新脚本使用设备 release metadata 中的渠道字段选择发布渠道。
- 脚本提供显式渠道覆盖参数；默认流程沿用当前配置。
- 6.1.65 和 6.1.116 均属于 Ophub 通用内核系列，而 6.1.174 属于 RK35xx BSP 发布体系。
- 因此，正常沿用通用渠道升级不会自动迁移到 BSP。

### 尚未验证

- 6.1.65 → 6.1.116 每次实际执行的命令、下载 URL、安装包哈希及脚本版本。
- 升级前后 `/etc/ophub-release` 的逐次内容变化。
- 6.1.116 历史记录中 `KERNEL_TAGS=stable` 与 `6.1.y` 两种值各自对应的准确时间点。

### 不作出的推断

- 不声称当年用户执行过某条特定 `armbian-update` 命令。
- 不声称仅凭 SoC 型号就应当默认选择 RK35xx BSP。
- 不把通用内核升级与切换 BSP 混称为连续版本升级。
- 不把当前公开脚本版本等同于 2023 年实际运行的脚本版本。

## 5. 对 N8-9 的实验设计影响

N8-9 的 A/B 样本必须记录的不只是 kernel release，还包括：

- 源码仓库、分支、commit；
- 发布渠道 / kernel usage；
- 内核配置来源与 patch stack；
- Panther DTS 来源及兼容性补齐；
- Image、modules、DTB、U-Boot/SPL 的来源；
- 安装/启动路径及 manifest。

本次溯源不改变 N8-9 当前候选版本，也不替代 6.1.134 与 6.1.99 的 DTS / config / buildability 审计。升级渠道溯源与 BSP 源码边界对照是两条独立证据线。

## 6. 后续最小工作

1. 继续 N8-9：完成 6.1.99 BSP 快照的 Panther DTS 兼容性审计、config/patch/build 输入核验。
2. 若历史升级日志或 `boot-before-6.1.116.tar.gz` 可从既有附件恢复，再补齐逐次升级链；不为此访问或修改 Panther 实机。
3. 不重复运行升级工具，不在任何设备上切换内核渠道。
