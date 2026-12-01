# G6-B D1：内核补丁与构建集成入口审计

- 日期：2026-12-01
- 审计分支：`project-g6-b-tx-diagnostics`
- 审计 HEAD：`7e8ae5dd3e3f4203361304c877b658b76efc9b81`
- 固定 Linux 源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 状态：仓库集成方式已核实；尚未创建 D1 内核补丁或构建 workflow
- 范围：只读 GitHub 仓库/工作流审计；没有访问 Panther 或修改设备

## 1. 仓库现有补丁组织（已验证）

当前仓库有两组 6.18.63 补丁：

- `patches/6.18.63/0001..0004-*.patch`：G5-A1 的固定四补丁基线序列。
- `patches/6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch`：G5-A2 单独增加的 PHYCR2 只读诊断补丁。

G5-A1 full-kernel workflow 的源码流程为：
1. 从 `ophub/linux-6.18.y` 固定 commit `aee4e352a15d636cbc484f56819c6e59474dfd9f` 拉取 Linux 6.18.63；
2. 按文件名顺序执行 `git apply --check` 与 `git apply`，应用 `patches/6.18.63/000*.patch`；
3. 从冻结的 G4-P1 kernel.config 合并 `scripts/panther-x2-g5-a1/g5-a1-stmmac-network.fragment`；
4. 执行 `olddefconfig`，构建 ARM64 Image、System.map、vmlinux。

G5-A2 full-kernel workflow 复用相同固定源码、G5-A1 四补丁和冻结配置，再额外应用 G5-A2 的 PHYCR2 patch。该 workflow 的 push trigger 只监听 `project-a-g5-a2-phycr2-readonly` 分支。

## 2. G6-B 当前构建入口（已验证）

G6-B 分支当前有：
- `.github/workflows/build-panther-x2-g6-b-initramfs.yml`：只构建 ARM64 静态 BusyBox、G6-B sender/ABCD sender、trace controller、RAM initramfs/uInitrd；没有 checkout Linux kernel source，也没有应用 kernel patch 或构建 Image。
- `.github/workflows/package-panther-x2-g6-b-tf-image.yml`：负责 PREPARE-ONLY TF 镜像封装，不是内核源码编译入口。
- G5-A1/G5-A2 kernel build workflows 虽存在于仓库，但 push trigger 分别绑定各自历史分支；在 G6-B 分支提交 D1 patch 不会自动触发它们。

因此，不能把 D1 kernel patch 放进 G6-B initramfs workflow 后宣称已集成内核。当前 G6-B 分支没有自己的 D1 kernel build workflow。

## 3. 配置门（已验证）

G5-A1/G5-A2 full-kernel workflow 的配置来自冻结 G4-P1 kernel.config + G5-A1 网络 fragment，并经 `olddefconfig` 归一化。已审阅的 G5-A1 网络 fragment/workflow没有显式启用 `CONFIG_STMMAC_SELFTESTS`。

上游 6.18.63：
- `CONFIG_STMMAC_SELFTESTS` 是 bool，依赖 `INET`，默认 n；
- `stmmac_selftests.o` 仅在该配置启用时进入 STMMAC Makefile 对象列表。

故不能假设当前 G6-B Image 含有 `stmmac_test_mac_loopback()`。D1 诊断构建必须显式确认最终 `.config` 中：
- `CONFIG_INET=y`
- `CONFIG_STMMAC_SELFTESTS=y`

这只控制代码编译，不应加入任何启动自动执行路径。

## 4. 推荐的 D1 集成形态（设计建议，尚未实现）

为避免改变 G5-A1/G5-A2 已验证基线，建议：

1. 新增隔离目录 `patches/6.18.63-g6-b/`，D1 patch 不混入 `patches/6.18.63/0001..0004`，也不修改 G5-A2 PHYCR2 patch。
2. 新增 G6-B 专用 kernel diagnostic workflow，push trigger 仅监听 `project-g6-b-tx-diagnostics` 分支及该目录/专用配置/workflow。
3. workflow 固定同一 Linux source commit，先应用 G5-A1 四补丁，再应用 G5-A2 PHYCR2 patch（以与当前 G6-B Image 的 G5-A2 源码状态保持一致），最后应用独立 D1 patch。
4. 使用与 G6-B 当前运行 Image 同一来源的冻结配置作为基线；仅追加 D1 所需配置，并运行 `olddefconfig`。必须输出 config diff 和 manifest，证明除明确列出的 D1 选项外没有意外配置漂移。
5. 首轮只构建/上传 kernel Image、vmlinux、System.map、最终 .config、patch applicability/diff、构建日志和 SHA256。不得自动打包 Etcher 镜像，不写 SU08G，不触发设备操作。
6. 构建完成后单独核对 D1 符号/代码是否进入 Image，并确认未改变 DTB、bootargs、initramfs 或现有 G6-B trace 工具。

这是一条独立的诊断内核构建链，不是现有 G6-B PREPARE-ONLY initramfs workflow 的扩展。

## 5. 本轮结论

### 已验证
- 固定 6.18.63 source commit 与 G5-A1 四补丁基线序列。
- G5-A2 在四补丁之后额外应用 PHYCR2 诊断 patch。
- G5-A1/G5-A2 的 kernel workflow 配置来源与应用方式。
- G6-B 当前 initramfs workflow 不构建 kernel；G5-A1/G5-A2 workflows 的触发分支不是 G6-B。
- 当前 G5-A1 配置流程没有显式启用 `CONFIG_STMMAC_SELFTESTS`。

### 未验证
- 当前运行 G6-B Image 的最终 .config 是否包含 `CONFIG_STMMAC_SELFTESTS`（不能从已有构建配置推断为启用）。
- 新的 G6-B D1 kernel workflow 能否成功复现当前 G6-B kernel 构建来源。
- D1 patch 的 apply、对象编译、完整 Image 构建和运行时行为。

### 未执行
- 没有新增/修改内核补丁。
- 没有新增 kernel workflow。
- 没有启动任何 kernel build。
- 没有烧录、启动或操作 Panther。
- 没有接口状态变化、tracefs/debugfs mount、探针注册或数据包发送。

## 6. 下一步

先完成 D1 preflight 设计，再单独实现 `patches/6.18.63-g6-b/` 中的最小源码补丁与 G6-B kernel diagnostic workflow。实现前需要精确核对固定源码中的 `struct stmmac_ops`、DWMAC4 ops 表、debugfs 初始化/退出位置、runtime-PM 调用约定，以及 `CONFIG_STMMAC_SELFTESTS` 的跨文件 glue。第一轮 CI 仅做 patch applicability、目标对象编译和最终配置断言；完整 Image 构建单独触发。所有 CI 都是云端构建，不构成设备操作授权。
