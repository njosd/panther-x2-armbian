# Panther X2 项目状态索引

更新日期：2026-12-13

## 当前唯一活动项目

- [项目 C：Armbian 常驻系统与家庭照片中心平台](project-c/README.md)

当前实机基线为 NB #44 / Linux 6.1.194：Armbian-native workflow 构建成功，镜像已写入 eMMC 并成功启动；基础有线网络验收通过。其后已安装 Docker Engine，Docker/containerd 数据位于 64GB TF；Sun-Panel 2.0.2 正式容器和 Portainer CE 2.45.5 已运行，Portainer 已连接本机 Docker。Armbian 原生 ZRAM 状态已只读核验，决策为保留现状。详见 [NB #44 实机验收报告](../docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md)、[Docker / TF 数据根目录报告](../docs/reports/2026-12/PANTHER-X2-DOCKER-TF-DATA-ROOT-BASELINE-20261213.md) 与 [ZRAM / Swap 评估报告](../docs/reports/2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)。NA / 6.1.193 保留为历史参考。

## 已关闭并归档

- [项目 A：最小系统与基础网络验证](project-a/README.md)
- [项目 B：历史 GMAC TX 专项调查](project-b/README.md)

项目 A、B 的原始报告、证据、源码分析、历史构建记录和分支均保留。归档表示不再作为当前执行路线，不表示删除历史资料，也不阻止项目 C 在有明确必要时引用既有结论。

## 当前仓库工作原则

- 只以项目 C 作为当前执行路线。
- 每个镜像只运行一个构建流程；沿用现有 NA workflow 的分步构建、缓存复用和单一 Etcher artifact。
- 先回读仓库现有文档和实机证据，再决定是否需要新增验证；不重复已完成的 Docker 安装、配置和正常启动检查。
- 不安装软件、不启停服务、不修改设备配置、不写 TF/eMMC，除非用户对具体操作另行明确授权；2026-12-13 Docker 安装和 64GB TF 清空/格式化已获得明确授权并完成。
- 当前 eMMC 运行 6.1.194；本轮 Docker 程序位于 eMMC、Docker/containerd 数据位于 64GB TF。旧 6.1.116 环境中的历史 Docker 数据是否仍存在或可恢复尚未验证，不作推断。
- 当前仍待验证重启后的 TF 自动挂载、TF 缺失负向保护、备份恢复和外置 SSD 迁移。
- 所有结论区分已验证、静态审计确认、待验证和推测。
