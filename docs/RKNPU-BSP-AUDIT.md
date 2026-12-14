# RK3566 / Panther X2 RKNPU 驱动来源审计

更新日期：2026-11-14

## 1. 当前 6.18.63 包的直接证据

检查来源：Actions run [43543451274](https://github.com/njosd/panther-x2-armbian/actions/runs/43543451274)，artifact id `14093500129`。

- modules 归档完整文件清单中没有 `rknpu.ko` 或其他可识别的 Rockchip RKNPU 模块。
- DTB 反编译文本中没有 `npu@fde40000`、`rknpu` 或 NPU IOMMU 设备节点。
- DTB 中存在 PMIC `vdd_npu` 电源轨、`qos_npu` QoS 节点及 NPU pin group 相关信息。这些只是板级/SoC资源描述，不能证明 NPU 驱动已启用。
- DTB 含有 `__symbols__` 节点，并导出 `cru`、`scmi_clk`、`power`、`qos_npu`、`vdd_npu` 等符号。这使标准 phandle overlay 在技术上有进一步验证的基础，但不代表现有 overlay 已能直接应用。

**结论：当前 Ophub 6.18.63 Panther X2 DTB 和模块包没有形成可用 RKNPU 的完整证据链。**

## 2. 找到的独立驱动候选

候选仓库：[w568w/rknpu-module](https://github.com/w568w/rknpu-module)

固定审计快照：commit `a8792fe6b633f90cf2c6808267cac327537ab4cf`

相关文件：
- `src/rknpu_drv.c`：RKNPU DRM 驱动主体
- `Kbuild`：独立模块构建定义
- `dkms.conf`：DKMS 自动重建配置
- `dts/rk3566-rknpu-overlay.dts`：RK3566 NPU 设备树 overlay
- `PLAN.md`：移植工作记录和已知兼容性问题

该仓库 README 声称驱动来自 `rockchip-linux/kernel`，并记录在 Orange Pi 3B v1.1（RK3566）上使用 6.19.3 / 7.0.0-rc7 测试。**这不是 Panther X2 实机验证，也不是 Ophub 6.18.63 兼容性证明。**

### 2.1 迁移成本与风险

该候选并非简单复制一个 `.ko` 即可：
- README 的实测内核为 6.19.x / 7.0.0-rc7；6.18.63 尚未验证。
- PLAN 记录了 DRM GEM、IOMMU、devfreq 及 Rockchip 私有头文件/API 兼容工作。
- 候选方案采用 out-of-tree 模块，具备独立维护、DKMS 重建的结构优势；但每次 Ophub 内核更新仍须重新编译和回归验证。
- 仓库记录 RK3566 IOMMU v2 页表地址高于 4GB 的已知问题，当前方案选择禁用 NPU IOMMU、使用 non-IOMMU 模式。该 workaround 对 Panther X2 是否稳定尚未验证。
- overlay 提供 NPU 节点、供电域、OPP 表和禁用状态的 NPU IOMMU 节点。Panther X2 的 DTB 已包含 overlay 所需的多个符号，但仍需实际编译、合并/应用检查，不能直接部署。

### 2.2 与 Panther X2 的适配判断

积极因素：
- SoC 同为 RK3566。
- Panther X2 DTB 已包含 `vdd_npu` regulator 和 `qos_npu`。
- Panther X2 DTB 存在 `__symbols__`，overlay phandle 方式值得优先验证。
- 驱动代码包含 `rockchip,rk3568-rknpu` / `rockchip,rknpu` 等兼容字符串。

未解决因素：
- Panther X2 DTB 缺少 NPU 设备节点及 NPU IOMMU 节点。
- 设备树中的 SCMI 时钟、CRU 时钟、power domain、IRQ、OPP/电压与实际 Panther X2 硬件的对应关系仍需核实。
- 驱动在 6.18.63 的编译兼容性未知。
- non-IOMMU 模式的性能、稳定性和内存行为未知。
- RKNN 用户态 runtime 与驱动版本匹配关系尚未验证。

## 3. 与 Immich 的实际价值

即使 RKNPU 最终成功，也不能直接推断 Immich 会自动使用它。Immich 的机器学习推理需要兼容的执行后端、模型格式和运行时；RKNN 是独立适配工作，不是启用内核模块后即可自动加速。

项目的主线策略仍然成立：
1. 先完成可稳定启动、联网、SSH 管理的 Armbian Server。
2. RGA/VDEC 属于独立的图像/视频加速验证方向。
3. RKNPU/RKNN 作为后续可选研究，不作为首版系统或 Immich 常驻服务的阻塞条件。
4. 首次大批量导入和机器学习任务仍可临时调用局域网其他机器算力。

## 4. 下一步最小验证计划（仅静态/CI，不操作 9.6）

1. 固定候选驱动仓库 commit 和文件 SHA，继续检查其源码依赖与 GPL 许可来源。
2. 在 GitHub Actions 的临时 ARM64 交叉编译环境中，以 Ophub 6.18.63 对应 headers/config 为目标，尝试编译候选模块；只产出 CI artifact，不安装、不加载。
3. 单独编译 RK3566 overlay，并对 Panther X2 DTB 做离线 overlay 合并/反编译检查，核实符号、phandle、IRQ、时钟、power domain 和 regulator 引用。
4. 只有静态检查和 CI 编译通过后，才讨论是否在独立 TF 启动环境做可回滚实机验证；不触碰 eMMC 和现有 9.6 系统。

## 5. 状态

| 项目 | 状态 |
|---|---|
| 当前 6.18.63 包含 RKNPU 模块 | 未发现 |
| 当前 Panther X2 DTB 含 NPU 设备节点 | 未发现 |
| Panther X2 DTB 有 NPU 电源/QoS相关描述 | 已确认 |
| Panther X2 DTB 含 overlay 符号表 | 已确认 |
| 独立 RK3566 RKNPU 模块候选 | 已找到 |
| 候选在 RK3566 Orange Pi 3B 的测试记录 | 上游仓库自述，未独立复核 |
| 候选兼容 Ophub 6.18.63 | 未验证 |
| 候选适配 Panther X2 | 未验证 |
| Immich 能直接调用 RKNN | 未验证 |
| 安装/加载/修改 Panther X2 | 未进行 |


## 6.1.194 NB 内核的 IOMMU 关键复核（2026-12-13）

本节基于当前 NB #44 实际使用的精确内核源码快照复核，不以 w568w 项目的主线内核测试结论代替。

- NB 内核仓库：`unifreq/linux-6.1.y`
- 精确源码 commit：`617de09a01778f2dd32faab2a3dc2630bded7eeb`
- 文件：`drivers/iommu/rockchip-iommu.c`
- 文件 Blob SHA：`f7705f01638a19a5473e59fef07b18f7fd244074`

### 已确认的源码事实

该精确源码中的 RK3568 IOMMU v2（RK3566 使用的兼容实现）页表分配路径明确使用：

```c
page_table = (u32 *)get_zeroed_page(GFP_ATOMIC | GFP_DMA32);
...
rk_domain->dt = (u32 *)get_zeroed_page(GFP_KERNEL | GFP_DMA32);
```

同一文件将 `rockchip,rk3568-iommu` 绑定到 `iommu_data_ops_v2`，其 IOMMU DMA mask 为 40-bit。页表本身通过 `GFP_DMA32` 分配，确保其 CPU 物理页位于 4 GiB 以下；这正是 w568w README 所描述的主线 IOMMU v2 页表高地址风险所针对的关键环节。

### 对既有结论的修正

w568w/rknpu-module README 声称其所测试的主线内核中，RK3566 IOMMU v2 页表可能被分配到 4 GiB 以上，因此其 overlay 选择禁用 IOMMU。该说明针对其测试的 6.19.x / 7.0.0 环境，不能直接外推到 NB 6.1.194。

**当前 NB 6.1.194 精确源码已经在 IOMMU v2 的 DTE 和页表分配处使用 GFP_DMA32。因此，不能因为 w568w 项目禁用了 IOMMU，就在 Panther X2 上照搬禁用策略。** 这也不等于已经证明 Panther NPU IOMMU 可以正常工作：仍需确认实际 DT 节点绑定、DMA mask、IOMMU group/domain、设备关联、驱动 DMA 路径以及运行时映射行为。

### 对 Panther 设备树和驱动适配的影响

1. 暂不接受 w568w overlay 中 `status = "disabled"` 的 NPU IOMMU 设置作为 Panther 的默认方案。
2. 优先以 NB 精确内核源码为基准，审计 Panther X2 的 NPU/IOMMU 设备节点、IRQ、时钟、reset、power-domain、regulator 和 OPP。
3. 将 IOMMU 保留为待验证选项；若后续发现 NB 内核的其他 IOMMU/DMA 路径仍有地址约束问题，再针对具体代码和日志评估修复。
4. 不使用 `mem=3840M` 作为当前方案，也不为绕过未经证实的问题牺牲可用内存。

### 当前状态更新

| 项目 | 状态 |
|---|---|
| NB #44 精确内核源码中的 RK3568 IOMMU v2 页表分配 | 已静态确认使用 GFP_DMA32 |
| w568w 主线内核 IOMMU workaround 可直接用于 NB 6.1.194 | 不成立，不能直接外推 |
| Panther X2 NPU IOMMU 实际绑定与 DMA 映射 | 待验证 |
| 是否禁用 Panther NPU IOMMU | 暂不决定；不照搬社区 overlay |
| 设备端安装、加载或 DTB 修改 | 未进行 |



## 6.1.194 RKNPU out-of-tree API 静态复核（2026-12-13）

本轮以审计快照 `w568w/rknpu-module` commit `a8792fe6b633f90cf2c6808267cac327537ab4cf` 为对象，并对照 NB 精确内核源码 commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`。本节是源码静态对照，不是新一轮编译结果。

### 已确认的 6.1 编译阻塞点：devfreq governor 头文件

候选驱动的 `Kbuild`（Blob SHA `24b62ccf697abc1e17df35482f695d6c7c278fa4`）无条件把 `src/rknpu_devfreq.o` 链入 `rknpu.o`。

该快照的 `src/rknpu_devfreq.c`（Blob SHA `b9fbed1ceef4e3ef811039f965d716d63d39d771`）包含：

```c
#include <linux/devfreq-governor.h>
...
static struct devfreq_governor devfreq_rknpu_ondemand = { ... };
```

但 NB 6.1.194 内核源码中：
- `include/linux/devfreq-governor.h` 不存在（按该路径读取返回 NOT_FOUND）；
- `struct devfreq_governor` 的定义位于 `drivers/devfreq/governor.h`，该文件明确标注为 devfreq governors 的内部头文件，而非对外驱动 API；
- `include/linux/devfreq.h` 仅前向声明 `struct devfreq_governor`，不足以在模块源码中定义该结构体实例。

因此，**该候选快照按现有 Kbuild 在 NB 6.1.194 上编译时，devfreq 源文件存在确定的头文件/API 阻塞**。这属于候选源码对 6.19+ 主线环境的适配残留，不是缺少普通内核 headers 或 `Module.symvers` 就能解决的问题。

建议第一版驱动包暂不引入自定义 devfreq governor：从 Kbuild 排除 `rknpu_devfreq.o`，并在驱动接口层提供明确的 no-DVFS 实现（锁/解锁及 init/remove/runtime suspend/resume 等接口按调用点完整处理）。不能只删对象文件而留下未定义符号。NPU 固定频率/时钟控制及电压安全策略必须另行审计；在 OPP/电压配置未核实前，不尝试手动拉高频率。

### DRM PRIME API：当前未发现这两处签名不兼容

候选 `src/rknpu_gem.c` 使用：
- `drm_prime_pages_to_sg(drm, pages, nr_pages)`
- `drm_prime_sg_to_page_array(sgt, pages, max_pages)`

NB 6.1.194 的 `include/drm/drm_prime.h`（Blob SHA `2a1d01e5b56b8c626e558c828a4c01252f3b0365`）明确声明了上述同样的函数签名。因此，这两处不能被笼统列为 NB 6.1 的 API 不兼容原因。仍需结合完整编译日志检查 GEM 其他接口、符号导出和配置依赖。

### Rockchip 私有 IOMMU 头文件兼容层

候选快照提供 `src/include/compat/soc/rockchip/rockchip_iommu.h`（Blob SHA `75510929c68c5826157fc23e7f34238521dbff6a`），以标准 `iommu_group_get()/iommu_group_put()` 判断设备是否加入 IOMMU group，并将 vendor enable/disable 控制封装为空操作。NB 6.1.194 源码树没有 `include/soc/rockchip/rockchip_iommu.h`，因此构建必须确保 compat include path 优先且该 stub 被实际采用。

这只是编译兼容层，不等于证明 NPU IOMMU 的 attach、DMA 映射、地址宽度和运行时行为正确。前述 NB IOMMU v2 页表 GFP_DMA32 结论仍然有效，但不能替代 NPU 设备绑定和 DMA 路径验证。

### 本轮结论与边界

| 检查项 | 结论 |
|---|---|
| w568w Kbuild 是否编入 devfreq 对象 | 已确认：无条件编入 |
| devfreq governor 头文件是否存在于 NB 6.1 公共 include | 不存在 |
| devfreq governor 结构定义是否为公共 API | 否，位于 drivers/devfreq 内部头 |
| 两个 DRM PRIME 函数签名 | 与 NB 6.1.194 一致 |
| IOMMU compat stub 是否存在 | 已确认；仍需检查 include 顺序和运行时语义 |
| 完整 6.1.194 模块构建是否通过 | 未通过/未完成；本节只定位静态阻塞，不替代构建日志 |
| Panther X2 设备端安装、加载、DTB 修改 | 未进行 |

**下一步只应在临时 CI 中做一次有针对性的编译修正验证：先禁用自定义 devfreq governor 路径并补齐 no-DVFS 接口，再根据编译器首个真实错误逐项处理。** 不触碰 192.168.9.6 实机，不重建 NB 基础镜像。


## NB 6.1.194 CI 首轮编译错误与第二轮兼容补丁（2026-12-13）

首轮 Actions run：`49094347301`，job：`151017815727`。本次是固定源码快照的 ARM64 API smoke build，不涉及 Panther X2 实机。

### 首轮实际编译结果

以下步骤已成功：
- checkout 项目审计仓库；
- checkout NB 内核精确 commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`；
- checkout w568w 驱动精确 commit `a8792fe6b633f90cf2c6808267cac327537ab4cf`；
- 应用 no-DVFS 补丁；
- ARM64 defconfig、`olddefconfig`、`prepare` 和 `modules_prepare`。

编译在 `src/rknpu_drv.o` 阶段失败，日志确认两个 6.1 API 差异：

1. 候选使用 `hrtimer_setup()`，NB 6.1.194 的 `include/linux/hrtimer.h` 没有该接口。6.1 兼容写法为 `hrtimer_init()` 后设置 `timer.function`。
2. 候选 `rknpu_remove()` 返回 `void`，NB 6.1.194 的 `struct platform_driver.remove` 回调类型为 `int (*)(struct platform_device *)`。6.1 兼容写法应返回 `int`，完成清理后返回 0。

这两个问题与 devfreq governor 阻塞不同，属于驱动主体源码对目标内核 API 的版本适配。

### 已提交的第二轮补丁

新增：`patches/rknpu/0002-fix-linux-6.1-hrtimer-platform-remove.patch`

- 将 `hrtimer_setup()` 改为 6.1 的 `hrtimer_init()` + `timer.function` 初始化。
- 将 `rknpu_remove()` 改为 `int` 返回类型，清理结束返回 0。
- 原 no-DVFS 补丁保持不变。
- Actions workflow 已更新为按顺序应用 0001、0002 两个补丁，并在日志中输出 Kbuild 与驱动源码差异。

### 状态与边界

| 项目 | 状态 |
|---|---|
| 首轮 NB 6.1.194 API smoke build | 失败，已定位 2 个源码 API 差异 |
| 0001 no-DVFS 补丁 | 已提交并保留 |
| 0002 hrtimer / platform remove 补丁 | 已提交 |
| CI workflow 应用两个补丁 | 已更新 |
| 第二轮编译 | 待手动 workflow_dispatch |
| modpost / 未解析符号检查 | 待第二轮结果 |
| `rknpu.ko` 可安装/可加载 | 未验证 |
| Panther X2 NPU 节点、IOMMU、时钟、电源与运行时 | 未验证 |
| 192.168.9.6 实机改动 | 未进行 |

第二轮仍是临时 CI 编译检查，不代表 NB #44 完整配置验证。workflow 的 `KBUILD_MODPOST_WARN=1` 仍允许未解析符号以 warning 形式出现，因此即使模块生成，也必须单独审查全部 modpost warning。不得据此安装或加载到 Panther X2。


## Run #2–#4：0002 补丁格式错误及修复（2026-12-13）

连续三次手动运行（Run IDs `49094740826`、`49095002534`、`49095203743`）均未进入内核配置或模块编译阶段，失败原因相同：`git apply` 报 `corrupt patch`。复核发现旧补丁中的 hunk 行号错误，且混入了明显不属于固定候选源码（1800 行）的行号/上下文，因此不能继续沿用。

本次重新从固定上游文件生成补丁：
- 候选仓库：`w568w/rknpu-module`
- 固定 commit：`a8792fe6b633f90cf2c6808267cac327537ab4cf`
- 原始文件：`src/rknpu_drv.c`（1800 行）
- timer 修改位置：原文件第 843–844 行
- remove 回调签名：第 1657 行
- 清理结束位置：第 1716–1717 行

新补丁只包含三处精确改动：
1. `hrtimer_setup()` 改为 `hrtimer_init()` 并设置 `timer.function`；
2. `rknpu_remove()` 返回类型由 `void` 改为 `int`；
3. 清理完成后返回 0。

新补丁使用与原始文件匹配的准确 hunk 行号和计数。CI workflow 调整为先 checkout 固定候选源码、执行 `git apply --check`，检查通过后才应用补丁；依赖安装和 NB 内核 checkout 放在补丁检查之后，避免无效补丁再次消耗完整构建准备时间。

**当前状态：补丁已按固定源码内容重新生成并提交；仍需由下一次 Actions 运行实际验证 `git apply --check` 和完整编译。** 在 CI 通过前，不声称补丁已在 runner 上成功应用，也没有新的编译兼容性结论。未操作 Panther X2 实机。


## Run #5：0002 补丁 hunk 计数错误（2026-12-13）

Run ID `49095517445`（commit `3dccb0e580e75c849d336d45a36969a616163126`）仍在补丁预检阶段失败，错误仍为 `corrupt patch at line 13`。日志确认：
- 固定候选源码 checkout 成功；
- 0001 no-devfreq 补丁检查和应用成功；
- 0002 在 `git apply --check` 阶段失败；
- 依赖安装、NB 内核 checkout、模块编译均未执行；没有 artifact。

复核本次提交的 0002 后，发现第一段 timer hunk 的旧/新行数都应为 7（两行替换为两行），此前误写成新行数 8。这是本次补丁格式错误的直接原因。已将 hunk header 修正为 `@@ -840,7 +840,7 @@`，并将单行签名替换的 header 简化为标准 `@@ -1657 +1657 @@`。

修正补丁已单独提交。**尚未在 CI runner 上验证修正版**；下一次 Actions 应首先确认两个补丁均通过 `git apply --check`。此前“已按准确 hunk 计数生成”的表述不成立，现以本节记录为准。没有触碰 Panther X2 实机。


## Run #6：再次确认 0002 首段 hunk 计数与零上下文问题（2026-12-13）

Run ID `49095686324` 仍在 `git apply --check` 阶段失败，未进入 NB 内核准备或模块编译。复核固定候选源码 `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf` 后，确认此前对 hunk 的计数仍有误：

- 第一段 hunk 的函数声明位于 `@@ ... @@` 的 section heading，不属于 hunk body；body 实际为 6 行旧内容、6 行新内容。
- hunk body 从函数左花括号所在行开始，因此首段起始行应为 841，而不是 840。
- 第二段原补丁只有单行替换、没有上下文。为避免零上下文补丁的应用限制，现加入前后真实上下文。
- 第三段保留清理末尾上下文，增加 `return 0;`。

本次修正后的补丁已在临时合成上下文夹具上通过 `git apply --check`。该检查只验证 unified-diff 格式和已核对片段，不等于对完整上游文件的真实应用验证；最终仍以新的 Actions runner 对固定上游完整源码执行 `git apply --check` 为准。

修正提交：`f24bb6155961118646ddb6ce01763501f2f61344`。

| 项目 | 状态 |
|---|---|
| Run #6 补丁预检 | 失败，仍未编译 |
| 0002 首段 hunk body 计数 | 已纠正为 6/6 |
| 首段 hunk 起始行 | 已调整为 841 |
| 第二段零上下文 | 已补充上下文 |
| 临时夹具 `git apply --check` | 已通过 |
| 完整上游文件 `git apply --check` | 待下一轮 CI 验证 |
| NB 6.1.194 模块编译 | 尚未开始 |
| Panther X2 实机操作 | 未进行 |


## Run #7：补丁全部通过，首次进入 NB 6.1.194 模块编译（2026-12-13）

Run ID `49096225540`，Job ID `151023735263`，workflow head commit `032150cfea261f5b027b4c9bee6d02630e8678d4`。

### 已验证通过

- 固定候选源码 checkout：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`。
- 0001 no-devfreq 补丁 `git apply --check` 和应用成功。
- 0002 hrtimer/platform remove 补丁 `git apply --check` 和应用成功。
- `git diff --check` 成功。
- NB 内核源码固定 checkout：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- ARM64 API-check 配置生成、内核 prepare 成功。
- 模块编译开始；`src/rknpu_drv.o` 成功编译。

### 首个真实编译阻塞：`src/rknpu_gem.c`

NB 6.1.194 编译在 `src/rknpu_gem.o` 失败，报错集中在 MM/VMA API 差异：

1. 第 1024 行：`vm_flags_set(vma, VM_MIXEDMAP)` 隐式声明。NB 6.1.194 没有该 helper。
2. 第 1189 行：`vm_flags_clear(vma, VM_PFNMAP)` 隐式声明。NB 6.1.194 没有该 helper。
3. 第 1313 行：传给 `vmf_insert_mixed()` 的第三个参数是 `unsigned long` PFN，但 NB 6.1.194 函数原型要求 `pfn_t`。
4. 第 1314 行的“control reaches end of non-void function”是前述类型错误导致的连带诊断，不应作为独立根因处理。

NB 6.1.194 的固定源码头文件 `include/linux/mm.h` 确认：
`vmf_insert_mixed(struct vm_area_struct *, unsigned long, pfn_t)`。
同一内核树的 `include/linux/pfn_t.h` 提供 `__pfn_to_pfn_t(unsigned long, u64)`；内核代码也存在将 PFN 转为 `pfn_t` 后调用 `vmf_insert_mixed()` 的用法。

### 下一轮修复方向（尚未提交）

- 对 Linux 6.1 兼容路径，评估将 `vm_flags_set/clear` 转为该版本支持的 `vma->vm_flags |= / &= ~` 操作；需结合该内核版本的 VMA 锁定/修改约束确认，不能盲目全局替换。
- `vmf_insert_mixed()` 参数应按 NB 6.1.194 的 `pfn_t` API 正确构造。由于此处 PFN 来源是 `page_to_pfn(rknpu_obj->pages[page_offset])`，必须先确认语义应使用的 PFN 标志，再修改；不能只为消除编译错误随意强转。
- 将兼容逻辑限制在版本条件或 compat helper 中，避免破坏 w568w 原本面向较新内核的构建路径。
- 先做固定源码静态对照和最小补丁，再由 CI 复测；不触发实机操作。

### 当前结果

| 检查项 | 结果 |
|---|---|
| 两个补丁预检与应用 | 通过 |
| NB 6.1.194 内核 prepare | 通过 |
| `rknpu_drv.o` | 编译通过 |
| `rknpu_gem.o` | 编译失败（上述 3 个 API 差异） |
| `.ko` | 未生成可用模块 |
| modpost / 最终链接 | 尚未到达 |
| Artifact | 已上传编译日志和 API-check config；不能视为模块产物 |
| Panther X2 实机 | 未操作 |

本轮重要进展：之前补丁反复失败的问题已经结束，CI 首次真正进入模块编译。当前阻塞已从补丁格式转为具体的 6.1 MM/VMA API 兼容。Run #7 结果：`https://github.com/njosd/panther-x2-armbian/actions/runs/49096225540`。


## NB 6.1.194 GEM API 兼容处理准备（2026-12-13）

Run #7 后已完成固定源码与 NB 6.1.194 头文件的静态对照，并将一个确定性转换脚本接入手动 CI workflow；尚未触发下一轮 workflow。

固定源码：
- `w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`
- `src/rknpu_gem.c` blob：`9e7bc04a48298e1bb619e6c0bb5dd59e7839358a`

NB 内核：
- `unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- `include/linux/mm.h` blob：`279c121ef6b3c7f4e9ef9b8412840279620edaf0`
- `include/linux/pfn_t.h` blob：`2d9148221e9a6ab7b37a6d50b0a03e02907ac42f`
- `include/linux/mm_types.h` blob：`690e0ea004a58560895674981d37931bb94644f9`

静态确认：
1. NB 6.1.194 的 `vmf_insert_mixed()` 第三个参数确为 `pfn_t`。
2. NB 6.1.194 提供 `__pfn_to_pfn_t(unsigned long, u64)`，且候选源码在旧内核分支已有 `__pfn_to_pfn_t(pfn, PFN_DEV)` 用法。兼容转换沿用候选自身既有的 PFN 标志约定，不使用裸强转。
3. NB 6.1.194 的 `struct vm_area_struct` 包含可写的 `vm_flags` 字段；候选源码的两个 `vm_flags_set/clear` 调用改由版本兼容宏包装：6.3 及更新内核继续调用 helpers，NB 6.1 路径访问 `vma->vm_flags`。
4. 为显式声明 `__pfn_to_pfn_t`，转换脚本增加 `<linux/pfn_t.h>` include。

本次新增：
- `scripts/rknpu/apply-nb-6.1-gem-compat.py`：对固定候选源码执行五处唯一匹配替换；任何预期片段缺失或重复都会立即失败，避免静默改错文件。
- workflow 在两个既有补丁成功应用后执行该脚本，再运行 `git diff --check` 并输出 `rknpu_gem.c` 差异。

状态边界：
- 静态 API 对照：已完成。
- 转换脚本和 workflow 更新：已提交。
- 脚本在真实 runner 上执行：待下一轮手动 CI。
- GEM 对象编译、完整模块链接/modpost：待验证。
- 驱动加载、DMA/IOMMU 行为、NPU 运行：未验证。
- Panther X2 实机：未操作。

本处理不禁用 IOMMU、不改变 OPP/电压/时钟，也不修改内核源码或设备配置。PFN 标志语义目前依据候选源码自身旧版本分支既有用法保持一致；运行时正确性仍须后续设备验证，编译成功不能替代该验证。


## Run #8：GEM 编译通过并生成模块文件（2026-12-13）

Run ID：`49096695453`；Job ID：`151025252324`；Run #8；head commit：`50aa41b02dd0dd0ec6d4eb8878246832d0bfb7b6`。

### 本轮验证结果

- 两个既有补丁均通过 `git apply --check` 并成功应用。
- GEM 兼容转换脚本成功执行，`git diff --check` 通过。
- 固定 NB 内核源码 checkout 成功，ARM64 API-check 配置及 `prepare modules_prepare` 成功。
- 以下全部对象编译成功：
  - `src/rknpu_drv.o`
  - `src/rknpu_gem.o`
  - `src/rknpu_fence.o`
  - `src/rknpu_job.o`
  - `src/rknpu_reset.o`
  - `src/rknpu_iommu.o`
  - `src/rknpu_debugger.o`
- `rknpu.o` 链接成功。
- `rknpu.mod.o` 编译成功。
- 最终生成 `rknpu/rknpu.ko`，Actions artifact 已包含该文件。

### modpost 警告的准确解释

日志明确出现：
- `Module.symvers is missing`；
- 大量 undefined symbol warning（例如 DRM、regulator、workqueue、platform driver 等符号）；
- workflow 使用 `KBUILD_MODPOST_WARN=1`，因此未解析符号作为 warning 处理，构建继续并生成 `.ko`。

这是因为本轮只执行了内核 `defconfig + olddefconfig + prepare modules_prepare`，没有完整构建内核以生成与该配置匹配的 `Module.symvers`。因此本轮证明了驱动源文件与 NB 6.1.194 头文件/API 的编译兼容性及模块对象链接路径可走通；**不证明符号依赖已解析，也不证明该 `.ko` 可在 NB #44 上正常加载**。不能将这些 warning 视为已解决，也不能据此判定驱动存在这些符号的真实 ABI 问题。

### 本轮产物

- Artifact：`rknpu-nb-6.1.194-api-check`
- Artifact ID：`16668992388`
- Artifact ZIP SHA256：`eb6855de0a1c9504b43c384ede86264982ac8b952793b54abe1bbf646c79080a`
- 内容：编译日志、API-check config、`rknpu/rknpu.ko`
- 保留期至：2027-01-12（GitHub Actions 显示）

### 状态边界

| 检查项 | 结果 |
|---|---|
| 两个补丁应用 | 通过 |
| GEM 兼容转换脚本 | 通过 |
| 所有 RKNPU C 对象 | 编译通过 |
| `rknpu.o` / `rknpu.mod.o` | 链接/编译通过 |
| `rknpu.ko` 文件生成 | 已生成 |
| modpost 符号解析 | 未验证；因缺少 Module.symvers 有大量 warning |
| NB #44 实际内核配置匹配 | 未验证；本轮使用 API-check defconfig |
| 模块安装/加载 | 未验证 |
| Panther X2 NPU、DMA/IOMMU 运行 | 未验证 |
| Panther X2 实机改动 | 未进行 |

### 下一步建议

下一阶段不再继续盲目修改 GEM 源码。应先取得 NB #44 当前运行内核对应的准确配置、构建版本和 `Module.symvers`（优先从该内核构建产物或匹配的 headers/build tree 获取），再做严格 modpost 检查。若只能取得配置而没有匹配的 `Module.symvers`，就不能把 modpost warning 清零当作可靠目标。随后再审查驱动依赖符号、模块版本信息和 NB #44 内核配置差异。

本轮只是 CI 编译验证；没有安装软件、修改系统、加载模块或操作 Panther X2 实机。


## Run #16：NB 6.1.194 实际配置 strict modpost 通过（2026-12-13）

Run ID：`49107788568`；Job ID：`151060319942`；workflow head commit：`5907d12f21b594cd700c12dbd08d3f279853b2e3`。

### 固定输入

- RKNPU 候选：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`。
- NB 内核：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- 内核配置输入：仓库 `config/panther-x2-6.1.194.config`，来源为 NB #44 实机配置。
- 目标 kernel release：`6.1.194-legacy-rockchip64`。
- 构建环境：GitHub Actions Ubuntu 24.04 / ARM64 cross compile。

### 本轮修正与验证结果

此前 0003 namespace patch 连续因 hunk 格式及行号匹配失败。最终 workflow 不再使用该 diff，而是对固定候选源码执行唯一匹配替换：要求 `MODULE_IMPORT_NS("DMA_BUF");` 恰好出现一次，再改为 NB 6.1 宏所需的 `MODULE_IMPORT_NS(DMA_BUF);`；匹配数量不符即失败。

Run #16 日志确认以下步骤全部成功：

- 固定 RKNPU 源码 checkout 和兼容修改；
- 0001 no-devfreq、0002 hrtimer/platform remove 补丁应用；
- GEM 6.1 API 兼容脚本执行及 `git diff --check`；
- MHI/NSS 定向兼容补丁应用，保留普通 MHI 源码，不强制启用 QSDK NSS；
- 以 Panther X2 实际配置为输入执行 `olddefconfig`；
- 完整构建 NB 内核 `Image modules`，生成 `Module.symvers`；
- 编译 RKNPU 模块并执行 strict modpost；
- 未发现 unresolved symbol / modpost error；
- 模块 vermagic 与目标 `6.1.194-legacy-rockchip64` 一致。

### 产物

- Artifact：`rknpu-nb-6.1.194-real-config-modpost`
- Artifact ID：`16674577808`
- Artifact ZIP SHA256：`4d68f42a53267844c6277dcaaeacb4cbba67a2d272f67d73adfbb41de9cde98b`
- 内容：构建日志、olddefconfig 后配置、内核 `Module.symvers`、`rknpu/rknpu.ko`。

### 结论与边界

**已验证：** 固定候选源码经过仓库中记录的 NB 6.1 兼容修改后，能够针对 NB #44 实际配置完成内核构建、RKNPU 模块构建和 strict modpost；模块 vermagic 对应目标 kernel release。

**仍未验证：** 模块能否在 Panther X2 加载；设备树 overlay 的资源映射是否正确；NPU regulator、clock、reset、power-domain、IRQ、OPP、IOMMU attach/DMA 映射是否匹配；RKNN Runtime 与驱动 ABI 是否匹配；实际推理、稳定性和性能；Immich 是否能使用 RKNN 后端。

本次是 CI 交叉构建，不是实机测试。没有在 192.168.9.6 安装、加载或卸载模块，没有修改 DTB、U-Boot、时钟、电压、OPP 或 IOMMU。

### 下一步

先保持驱动与基础镜像分离。下一阶段进行静态设备树 overlay 审计：固定候选 overlay 与 Panther X2 当前 NB DTB，离线检查符号解析、phandle、regulator、clock、reset、power-domain、IRQ、OPP 和 IOMMU 引用；只生成审计结果，不合并/部署到实机。完成该审计后，再决定独立 Debian 驱动包的安装脚本是否应包含 overlay，以及如何做到默认不自动启用硬件节点、可卸载和回退。


## RK3566 候选 Overlay 对 NB #44 Panther X2 DTB 的静态预审（2026-12-13）

本轮只做源码/构建产物静态对照，没有编译、合并或部署 overlay。

### 固定输入

- 候选 overlay：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf/dts/rk3566-rknpu-overlay.dts`，Blob SHA：`263a8c351e58d01050b0d926544f18986750ee4d`。
- NB 内核/DTS：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- Panther X2 板级 DTS：`arch/arm64/boot/dts/rockchip/rk3566-panther-x2.dts`，Blob SHA：`5d0ce802558c20ee5d142197a4cb24313bd8277d`。
- 继承 SoC DTS：`rk3566.dtsi` → `rk3566-base.dtsi` / `rk3568.dtsi` / `rk356x-base.dtsi`。
- 从 NB #44 构建 artifact `16656840085` 提取 DTB 包中的 `rk3566-panther-x2.dtb`；SHA256：`56512436e5b4edd12534133f7a7464bcf0ea8a9bc1ac4bccd542ab1a56ce1d37`。

### 已确认的基础 DTB 条件

- Panther X2 基础 DTS 已定义 `vdd_npu`、`power`、`cru`、`scmi_clk` 和 `qos_npu` 标签；提取的 NB #44 DTB 字符串表中也能看到 `__symbols__`、上述符号名及对应节点路径信息。
- 基础 DTS 的 PMIC `DCDC_REG4`（`vdd_npu`）已经声明 `regulator-always-on` 和 `regulator-boot-on`。候选 overlay 再追加 `regulator-always-on` 是冗余设置，不是当前缺失项。
- NB #44 Panther X2 基础 DTB 中未发现候选 NPU 节点 `npu@fde40000` 的字符串证据；板级 DTS 本身也没有定义该 NPU 设备节点。
- NB #44 的 SoC DTS 在 `rk3568.dtsi` 中定义 PIPE power domain；候选 overlay 试图新增 NPU power-domain 子节点。是否符合该内核 Rockchip power-domain provider 的实际绑定与时钟依赖，仍须结合完整节点和驱动代码确认。

### 候选 Overlay 的阻塞项 / 风险项

1. **SCMI clock 宏疑似缺失 include：** overlay 使用 `SCMI_CLK_NPU`，但当前文件显式 include 的 clock header 只有 `<dt-bindings/clock/rk3568-cru.h>`；该头文件定义 CRU NPU clocks/reset IDs，不定义 `SCMI_CLK_NPU`。当前 overlay 没有显式 include 提供该 SCMI ID 的头文件，不能认定可直接预处理/编译。应先定位 NB 6.1.194 中 SCMI NPU clock ID 的权威定义及正确 include，不能猜数值补宏。
2. **IOMMU 被候选 overlay 明确禁用：** overlay 注释为 non-IOMMU mode，并将 `iommu@fde4b000` 设为 `status = "disabled"`。这与前述 NB 6.1.194 IOMMU v2 页表使用 `GFP_DMA32` 的源码证据及“暂不禁用 IOMMU”的项目决策不一致。不得原样采用；也不能仅把 status 改成 okay，必须先审计 IOMMU node 的 clocks、interrupt、power-domain、`#iommu-cells`、NPU 的 `iommus` 引用及驱动 DMA 路径。
3. **OPP/电压/固定时钟未经板级验证：** overlay 定义 200–800 MHz OPP、850–925 mV 电压，并把 `CLK_NPU` assigned rate 固定为 600 MHz。现有 Panther DTS 只证明 PMIC 有可调的 `vdd_npu` 电源轨，不证明这些频率、电压档位和 SCMI/CRU 时钟组合适用于 Panther X2。暂不采纳、不提高频率，也不生成可部署 overlay。
4. **NPU power-domain 时钟与 QoS：** 候选新增 PD_NPU，并引用 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE` 与 `qos_npu`。标签存在不等于 domain 时序/时钟组合正确；需对照 NB 6.1.194 power-domain 驱动和 RK3566/RK3568 官方 DTS 绑定确认。
5. **Regulator always-on 不构成候选 overlay 的必要修复：** Panther X2 原始板级 DTS 已设置该属性，不应把候选 README 对其他板子的说明直接当作 Panther 缺陷。

### 当前判断

- 基础 DTB 具备 overlay symbols 及多个必要 phandle 标签：已确认。
- 候选 overlay 可以直接用于 Panther X2：未成立；至少 SCMI clock 宏 include 尚未闭环，IOMMU 默认策略与项目决策冲突。
- 候选 OPP、电压、assigned clock rate 和 NPU power-domain 配置适用于 Panther X2：未验证。
- overlay 编译、合并及合并后 DTB 检查：尚未执行。
- 实机 DTB 修改、overlay 加载、驱动加载：未进行。

**下一步只做源码级依赖闭环：定位 NB 6.1.194 的 SCMI NPU clock ID 定义/供应关系，核对 NPU 与 IOMMU 的官方设备树绑定和驱动资源要求，再形成 Panther 专用 overlay 草案。** 在这些信息确认前，不修改候选 overlay 的 IOMMU、OPP、电压或时钟数值，也不做实机操作。


### SCMI clock 宏的进一步核实（2026-12-13，补充）

对上一节第 1 项进一步核对后，需精确修正表述：

- 候选 overlay 已 include `<dt-bindings/clock/rk3568-cru.h>`，因此问题不是漏写这个头文件。
- NB 精确内核 commit `617de09a01778f2dd32faab2a3dc2630bded7eeb` 的同名头文件 Blob SHA `d29890865150d3c6e371e3fd589116db91c7764e` 中，**没有** `SCMI_CLK_NPU` 定义；只有 CRU clock/reset IDs。
- 上游 2025-11 的 RK3568 SCMI clock IDs 补丁将 `SCMI_CLK_CPU=0`、`SCMI_CLK_GPU=1`、`SCMI_CLK_NPU=2` 加入同一个 `rk3568-cru.h`，并说明 ID 对应 TF-A 的 RK3568 SCMI clock table。该定义没有进入本次 NB 固定内核源码快照。
- 因此，候选 overlay 在 NB #44 当前源码头文件上会遇到未定义宏；不能误判为只要保留现有 include 就能通过。虽有上游补丁提供 SCMI NPU ID=2 的来源证据，但 Panther X2 当前 TF-A/SCMI firmware 是否实际暴露 NPU clock 仍未验证。不得仅为通过编译就在 overlay 中硬编码 2。

这项应列为明确的源码构建阻塞 + 固件能力待验证，而不是单纯 include 缺失。


## 2026-12-13 SCMI NPU 初始化与 NB genpd 上电路径复核

本节继续使用固定源码快照做静态审计；不代表 Panther X2 已完成 NPU 实机测试。

### 固定源码

- NB 内核：`unifreq/linux-6.1.y@617de09a01778f2dd32faab2a3dc2630bded7eeb`
- NB `drivers/soc/rockchip/pm_domains.c`：本轮读取的固定 commit 文件。
- NB `drivers/clk/rockchip/clk-rk3568.c`：Blob SHA `25cf960793648f5861246a9b2b2613b85fa32c43`。
- Rockchip TF-A 参考实现：`ARM-software/arm-trusted-firmware@87cc230066271910096e025cf07376dba6c361d8`。
- TF-A RK3568 SCMI clock 文件：`plat/rockchip/rk3568/drivers/scmi/rk3568_clk.c`，Blob SHA `48a1d7e2287866ac3d66a4ddf9f3ce3e879df82e`。
- 候选驱动：`w568w/rknpu-module@a8792fe6b633f90cf2c6808267cac327537ab4cf`。
- 候选 overlay：`dts/rk3566-rknpu-overlay.dts`，Blob SHA `263a8c351e58d01050b0d926544f18986750ee4d`。

### 1. SCMI NPU enable 与 set_rate 的硬件效果不同

固定 TF-A 参考实现中：

- `clk_scmi_npu_set_status()` 直接返回 0，没有写 NPU CRU/GRF 寄存器。
- `clk_scmi_npu_set_rate()` 调用 `clk_npu_set_rate()`。
- `clk_npu_set_rate()` 会写 `CRU_BASE + RK3568_CLK_SEL(7)`，设置 NPU 时钟源、分频和 bit 15 mux；需要时还会写 NPU PVTPLL 配置寄存器。
- Linux NB 6.1.194 的 `CLK_NPU` mux 同样位于 `RK3568_CLKSEL_CON(7)` bit 15。

因此在这份 TF-A 参考实现中，SCMI enable/disable 本身不触及时钟 mux；SCMI set_rate 则会触及与 Linux CRU `CLK_NPU` 相同的硬件寄存器字段。不能把 SCMI enable 和 set_rate 混为一谈。

**适用边界：** 这份 TF-A 源码是可读的 Rockchip RK3568 参考实现，不是 Panther X2 当前 BL31 的已确认源码。Panther 历史 JP 启动日志记录 BL31 `v2.3-167-g81e0b993a-dirty`（2021-09-06）；当前运行时 SCMI 日志显示 Rockchip SCMI protocol v2.0、firmware version `0x0`，但该信息不能唯一识别 BL31 构建或证明其 NPU clock callbacks 与上述源码完全相同。

### 2. 当前候选驱动没有显式的上电 SCMI rate 初始化

固定候选 `src/rknpu_drv.c` 的 `rknpu_power_on()` 顺序包含 regulator、`clk_bulk_prepare_enable()`、genpd/runtime PM 和状态初始化；没有显式调用 `clk_set_rate()`。

固定候选 `src/rknpu_devfreq.c` 的 rate 修改路径位于 devfreq target，通过 `dev_pm_opp_set_rate()` 实现。devfreq 初始化主要注册 OPP/devfreq 配置，不等同于在每次上电时强制执行一次 SCMI NPU rate 设置。

本项目 NB 6.1 构建通过 `RKNPU_NO_DEVFREQ` 排除了候选 devfreq 对象。因此当前构建没有已确认的驱动路径会在 NPU 上电时主动触发 SCMI NPU `set_rate`。

### 3. NB RK3568 genpd 的 NPU 上电过程存在错误被忽略的风险

NB 固定 `drivers/soc/rockchip/pm_domains.c` 中 RK3568 NPU domain 定义为：

```c
[RK3568_PD_NPU] = DOMAIN_RK3568("npu", BIT(1), BIT(2), false),
```

`rockchip_pd_power()` 的上电路径是：

1. 临时 enable power-domain 节点 clocks；
2. 调用 `rockchip_do_pmu_set_power_domain(pd, true)`；
3. 调用 `rockchip_pmu_set_idle_request(pd, false)`，请求 NPU NIU 离开 idle；
4. 恢复 QoS；
5. 关闭临时 clocks。

`rockchip_pmu_set_idle_request()` 会等待 ACK 和 idle 状态，超时窗口各为 10ms，并返回错误码。但 `rockchip_pd_power()` 没有检查该返回值；`rockchip_do_pmu_set_power_domain()` 本身也是 void，电源域状态轮询失败不会向上返回错误。随后 `rockchip_pd_power()` 仍返回 0。

这意味着：如果 NPU bus de-idle 失败，genpd 上层仍可能收到 power-on 成功。驱动随后执行 NPU 状态寄存器访问时，存在设备不可访问甚至同步外部 abort 的风险。此风险是由 NB 源码错误处理路径直接支持的静态判断，不是 Panther 实机已发生的故障。

### 4. 候选 overlay 的 assigned-clock-rate 不能替代 SCMI rate 初始化

候选 overlay 声明：

```dts
assigned-clocks = <&cru CLK_NPU>;
assigned-clock-rates = <600000000>;
```

NB CRU `CLK_NPU` 是 `RK3568_CLKSEL_CON(7)` bit 15 的 mux，父项为 `clk_npu_pre_ndft` 与 `npu_pvtpll_out`。该属性由 Linux CRU CCF 路径处理，不是 SCMI clock ID 2 的 `set_rate` 调用。

因此不能把 overlay 的 CRU assigned rate 当成 TF-A `clk_npu_set_rate()` 已执行的证据。社区 RK3568 NPU 调查项目也报告 CRU-only assigned-clock 设置不足以触发其观察到的 NPU bus de-idle；该报告属于独立平台经验，需在 Panther 固件上验证后才能外推。

### 5. 当前风险判断和后续边界

| 项目 | 状态 |
|---|---|
| TF-A 参考实现中 SCMI NPU enable 为 no-op | 已由固定参考源码确认 |
| TF-A 参考实现中 SCMI NPU set_rate 会写 CLKSEL_CON7 / PVTPLL | 已由固定参考源码确认 |
| Panther 当前 BL31 与该 TF-A 源码完全一致 | 未验证 |
| Panther SCMI provider 暴露 NPU clock ID 2 | 运行时存在 `clk_scmi_npu`，但固件实现细节未闭环 |
| 候选驱动上电时主动调用 SCMI set_rate | 固定候选源码未发现 |
| NB genpd NPU 上电会请求退出 idle | 已由固定 NB 源码确认 |
| NB genpd 对 idle-request / power transition 错误完整上报 | 否；相关返回/超时错误存在被忽略路径 |
| Panther NPU bus de-idle 是否会失败 | 未验证 |
| 驱动加载、DTB 修改、寄存器写入或实机推理 | 未进行 |

**阶段结论：** 当前 NB 6.1.194 模块 strict modpost 通过只证明构建链完整，不足以支持实机加载。相比继续微调 clocks 列表，下一优先级应是闭环 Panther 当前 BL31 的 SCMI NPU `set_status/set_rate` 实现身份，并判断是否需要受控的一次性 NPU 初始化步骤，且必须保证不与 Linux CRU 同时争用 CLKSEL_CON7。未完成该审计前，不最终化 overlay，不加载模块，不修改 OPP、电压或时钟。


## 2026-12-13 补充：当前启动链 BL31 身份证据收敛

本轮重新检查仓库已有启动证据和 bootloader 来源记录，未执行实机操作。

### 新增交叉证据

1. 2026-12-05 Panther X2 / Linux 6.18.63 G5-A2 UART 记录：
   - SPL：`U-Boot SPL 2017.09-armbian (Apr 23 2023 - 13:08:07)`
   - SPL 对 FIT 中 `atf-1` 的校验摘要前缀：`5938a9cdfc...`，结果 `+ OK`
   - BL31 banner：`v2.3-167-g81e0b993a-dirty`
   - BL31 build time：2021-09-06 11:20:08
   - U-Boot proper：`U-Boot 2017.09-armbian (Nov 12 2023 - 15:05:14 +0000)`
2. 2026-12-09 的 6.1.160 / 6.1.161 UART 记录也打印相同 BL31 banner 和相同 `atf-1` SHA256 前缀 `5938a9cdfc...`。
3. 2026-12-04 / 12-05 的 6.18.63 记录也重复出现相同 BL31 banner 和 `atf-1` SHA256 前缀。
4. 既有 eMMC 原始用户区审计已验证：
   - LBA 16384 的 1,431,552 bytes 数据 SHA-256：`3a662accda44a1efcb7822972f701dc95ef07a81830f7679440de04d916ab0af`
   - Git Blob SHA-1：`04cd10bddd4e823d2ea495ee95b264cb2bce1f4c`
   - 与 Ophub `u-boot/rockchip/panther-x2/u-boot.itb` 固定资产逐字节一致。
5. 该 ITB 的既有 FIT 解析记录确认默认配置包含 `firmware = "atf-1"`，因此 BL31 属于该 FIT 的 firmware payload。
6. 既有启动来源分析还记录 U-Boot SRAM source ID 为 `0x02`（对应 eMMC），与 eMMC LBA 64 / LBA 16384 的启动布局证据相互支持。

### 结论强度

**高置信度支持：** 当前反复启动所报告的 BL31 是 2021-09-06 构建的 `v2.3-167-g81e0b993a-dirty`；启动日志中的 `atf-1` 校验摘要前缀与既有 FIT 启动证据一致；eMMC LBA 16384 存在已知 Ophub Panther X2 ITB 的逐字节镜像。

**尚未达到密码学闭环：**
- 当前日志只保留 `atf-1` SHA-256 的前缀 `5938a9cdfc...`，没有完整摘要。
- 尚未从已验证 ITB 二进制中独立提取 `atf-1` payload，计算完整 SHA-256，并与具体 rkbin/TF-A BL31 文件逐字节比较。
- BL31 banner 的 git describe 字符串和日期不是源码仓库 commit 的完整证明；`-dirty` 表明构建树存在未提交改动。
- 尚未找到这份 2021 BL31 对应的确切源码仓库、commit、未提交 diff 或构建配置。

因此，不需要为了“找 BL31 版本”再次向实机索取普通启动日志。剩余工作应转为**离线二进制溯源**：从固定 Ophub ITB / 对应 rkbin 历史资产提取 atf-1，计算完整摘要，再定位二进制来源。若无法恢复源码和 dirty diff，最终只能把固件身份锁定到二进制及 banner，不能声称已确认 SCMI callback 与某份公开 TF-A 源码完全相同。

### 对 RKNPU 决策的影响

- 当前 BL31 banner 与新构建候选（例如 rkbin `rk3568_bl31_v1.44.elf`）不是同一版本系列；不能把候选 v1.44 的 SCMI 行为直接当成当前固件行为。
- 仍不能从版本字符串推断当前固件具体实现了哪种 `clk_scmi_npu_set_rate()` 行为。
- 下一步先完成 ITB 内 `atf-1` payload 的离线提取和历史二进制来源比对；在此之前不需要执行实机固件读取、不写 eMMC、不加载 RKNPU、不改 overlay。


## 2026-12-13 补充：活动 TF FIT 中 BL31 二进制已提取并完成 SHA-256 闭环

### 1. 纠正启动介质归属

前一轮把 eMMC LBA 16384 中的 Ophub `u-boot.itb` 与当前活动 BL31 启动链联系起来，证据不足，应予纠正：

- eMMC LBA 16384 的 1,431,552-byte Ophub ITB 是已归档的独立启动资产；其与 Ophub 来源文件逐字节一致。
- 当前用于 Panther X2 TF 启动测试的启动资产是 JP-TvBox `u-boot.itb`，路径：
  `docs/research-assets/bootloader/panther-x2/JP-TvBox-U-Boot/u-boot.itb`
- JP-TvBox FIT 大小 1,464,832 bytes，SHA-256：
  `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`
- 当前 TF 启动日志的 `atf-1` 检查摘要前缀为 `5938a9cdfc...`；下述 JP FIT 的 atf-1 实际 payload SHA-256 与该前缀吻合。
- 因此，当前 BL31 应归属到活动 TF 的 JP-TvBox FIT。eMMC Ophub ITB 仅作为另一份归档启动资产，不再用它证明当前启动来源。

### 2. 活动 TF FIT 的 atf-1 提取结果

通过 GitHub Actions 对固定 JP-TvBox FIT 做离线解析和 payload 提取：
- Workflow run：`49118995629`
- Job：`151095720259`
- Artifact ID：`16677618473`
- Artifact ZIP SHA-256：`1864b332b83b5a1cada8fcd9494f7fcf27a960068159dbff0eddbebbae9f1760`
- FIT FDT totalsize：`0x9ef`
- 外部数据基址：`0xa00`
- `atf-1` data-offset：`0x12e800`
- 实际 payload 偏移：`0x12f200`
- payload 大小：`0x26000`（155,648 bytes）
- 实际 payload SHA-256：
  `5938a9cdfc82a91694095542f0234a9d624767d04890af9993c5d617ceee64e9`
- 实际计算值与 FIT `/images/atf-1/hash/value` 完全一致：**已验证**。

这把启动日志中的 12 位摘要前缀提升为完整的、经 FIT 内部哈希验证的 BL31 payload SHA-256。

### 3. 二进制内部字符串证据

提取出的 `atf-1.bin` 被 `file` 识别为 raw data（不是可直接读取符号表的 ELF）。字符串扫描发现：
- `v2.3():v2.3-167-g81e0b993a-dirty:xsf`
- `clk_scmi_cpu`
- `clk_scmi_gpu`
- `clk_scmi_npu`
- `clk_scmi_ddr`
- `rockchip_sip_svc`
- `rockchip_plat_sip_handler`
- `post_set_rate`
- `pmu_bus_idle_req`
- `SCMI payload too big` / `SCMI channel bad status`

**已验证：** 当前活动 BL31 二进制包含 Rockchip SCMI 服务相关代码/数据及名为 `clk_scmi_npu` 的字符串。该结果证明 NPU SCMI clock 名称存在于活动固件中，不再只是从 Linux provider 侧推断。

**尚未由字符串本身证明：**
- clock ID 2 的 `describe_rates/get_rate/set_rate/set_status` callback 的确切函数地址和调用路径；
- `set_status` 是否为 no-op；
- `set_rate` 是否会写 CRU CLKSEL_CON7、GRF NPU PVTPLL；
- 是否存在单独的 NPU bus de-idle 动作。

二进制是 raw image，当前无原始 ELF 符号表或对应源码树。仅凭字符串不能把 callback 行为定案。

### 4. 与公开 Rockchip 源码参考的关系

找到 Rockchip 作者 Shengfei Xu（`xsf@rock-chips.com`）于 2024-09-29 提交的 RK3568 SCMI clock/reset 支持 patch：
- 仓库镜像：`maskedeken/openwrt`
- 固定 commit：`6dfde443b7a98a12bb6ab6cb769e665f478c804d`
- 文件：`package/boot/arm-trusted-firmware-rockchip/patches/001-feat-rk3568-support-SCMI-for.patch`
- 源码文件新增：`plat/rockchip/rk3568/drivers/scmi/rk3568_clk.c`

该 patch 的 NPU SCMI 代码明确写出：
- `clk_scmi_npu_set_status()` 直接 `return 0`；
- `clk_scmi_npu_set_rate()` 调用 `clk_npu_set_rate()`；
- `clk_npu_set_rate()` 写 CRU `RK3568_CLK_SEL(7)`，并在 PVTPLL 路径写 `GRF_BASE + RK3568_NPU_PVTPLL_CON0`。

源码链接：
`https://github.com/maskedeken/openwrt/blob/6dfde443b7a98a12bb6ab6cb769e665f478c804d/package/boot/arm-trusted-firmware-rockchip/patches/001-feat-rk3568-support-SCMI-for.patch`

**适用边界非常重要：**
- 该公开 patch 日期为 2024-09-29，而活动 BL31 banner 报告构建于 2021-09-06。
- banner 的 `xsf` 与 patch 作者邮箱用户名相同，是来源线索，不是源码身份或代码相同的证明。
- 活动二进制确实含 `clk_scmi_npu`，但没有证据证明 2021 binary 与 2024 patch 的函数实现逐字节/语义相同。
- 因此 2024 patch 仍只能作为强相关 Rockchip RK3568 参考实现，不能升级为 Panther 当前 BL31 callback 的已验证事实。

### 5. 当前阶段判断

| 项目 | 状态 |
|---|---|
| 当前活动 TF FIT 的归属 | JP-TvBox FIT，已由固定资产与启动日志摘要交叉确认 |
| 活动 BL31 payload 完整 SHA-256 | 已验证：`5938a9cdfc82a91694095542f0234a9d624767d04890af9993c5d617ceee64e9` |
| 活动 BL31 banner / build date | 已验证：`v2.3-167-g81e0b993a-dirty` / 2021-09-06 |
| 活动 BL31 内含 SCMI / clk_scmi_npu 字符串 | 已验证 |
| 精确 TF-A 仓库、commit、dirty diff | 未找到 |
| NPU SCMI ID 2 callback 行为 | 尚未从当前 binary 闭环 |
| 当前 BL31 的 NPU set_rate 是否写 CLKSEL_CON7 / PVTPLL | 未验证 |
| 当前 BL31 是否包含 NPU bus de-idle 代码 | 未验证 |

### 6. 下一步

优先继续活动 BL31 的离线静态逆向：
1. 用 AArch64 反汇编和字符串引用，定位 SCMI clock table、clock ID 2 结构及 callback 函数指针。
2. 追踪 callback 的寄存器访问目标，区分 `set_status`、`set_rate` 与 PMU bus idle 处理。
3. 若反汇编仍不足以确定 callback 语义，再尝试按完整 payload SHA-256 在公开 rkbin / Rockchip 历史固件资产中寻找相同二进制或对应源码。
4. 不触发 SCMI `CLOCK_CONFIG_SET` 写操作；不在当前系统上测试 rate change；不加载 RKNPU、不修改 DTB/overlay/时钟/电压/IOMMU。


### 7. 活动 BL31 AArch64 反汇编：发现 NPU rate-set 候选路径（尚未完成 SCMI 表映射）

对已校验的 raw `atf-1.bin` 做了只读 AArch64 反汇编，按 BL31 load address `0x40000` 还原虚拟地址。没有修改固件或在实机执行代码。

观察到一组与 RK3568 NPU clock programming 高度吻合的函数：

- 候选 rate-set 核心位于 BL31 VA `0x5e2d4`。
- 函数读取一个 9 项、每项 0x20 bytes 的 rate/config table，并按输入 rate 选择配置。
- PVTPLL 路径访问 GRF 地址 `0xfdc60740`，即 RK3568 NPU PVTPLL control register 地址。
- 同一函数写 CRU 地址 `0xfdd2011c`，即 RK3568 CRU `CLKSEL_CON(7)` 所在寄存器。
- wrapper 位于 `0x5e3a8`：设置第二参数为 0，调用 `0x5e2d4`；成功后将传入 rate 保存到 BL31 runtime data 地址 `0x77038`。
- 邻近存在两个简单返回 0 的函数（`0x5e3d8`、`0x5e3e0`），但尚未证明哪个对应 NPU `set_status` 或其他 callback。

这与 Rockchip 2024 SCMI patch 中的 NPU rate path（写 `RK3568_CLK_SEL(7)` 和 `GRF_BASE + 0x740`）在硬件寄存器目标上吻合。它显著提高了“活动 BL31 内含 NPU rate programming 实现”的置信度。

**当前最强结论：** 活动 BL31 不只是包含 `clk_scmi_npu` 字符串；其机器码还包含一条高度吻合 NPU PVTPLL/CRU NPU clock selector 的 rate-set 路径，且存在调用该路径并保存 rate 的 wrapper。

**仍未完全闭环的点：**
- 尚未从 SCMI clock table 的结构/初始化代码证明 `clock_id=2` 的 `set_rate` 函数指针就是 `0x5e3a8`。
- 尚未定位并确认 NPU `get_rate` 和 `set_status` callback。
- 尚未证明 `pmu_bus_idle_req` 的该调用路径专用于 NPU，还是通用 PMU bus-idle 服务。
- 因此不能把候选 wrapper 的语义直接写成“SCMI ID 2 callback 已最终确认”，也不能据此断言 bus de-idle 已成功。

下一步应围绕 `0x5e3a8`、`0x5e2d4` 和 SCMI clock describe/config 路径继续静态追踪函数指针/clock ID 映射；保持不发起 SCMI 写操作、不加载模块、不改 DTB。


### 8. 活动 BL31 NPU 时钟路径的进一步调用关联（2026-12-13）

继续对同一份已验证 SHA-256 的活动 TF BL31 payload 做离线反汇编，没有执行固件代码，也没有对设备发送 SCMI 写请求。

#### 新增观察

1. 0x5e2d4 的 NPU rate-set 核心以第一个参数作为目标频率，并以第二个参数选择配置路径；其代码会按频率匹配 9 项、每项 0x20 bytes 的配置表，随后操作 CRU 0xfdd2011c 和 NPU PVTPLL GRF 0xfdc60740。
2. BL31 VA 0x5e510 的调用序列明确构造：
   - x0 = 0x05f5e100，即 100,000,000；
   - w1 = 2；
   - 先调用 0x5e3e8，再调用 0x5e2d4。

   这说明 BL31 内部初始化/配置路径会以第二参数 2 调用 NPU rate-set 核心。但进一步检查发现，同一调用序列也以相同第二参数 2 调用 GPU rate-set 路径 0x5e3e8，因此该参数不能解释为 SCMI clock ID；更可能是 rate-set 的模式/配置参数。此处不构成 clock ID 2 的关联证据，也不能证明 SCMI framework 的 clock descriptor 中 set_rate 函数指针最终登记为 0x5e3a8。
3. 0x5e3a8 包装 0x5e2d4，将第二参数置 0，并在成功后把传入频率保存到 runtime data 0x77038。与之相邻的 0x5e234 / 0x5e4bc 分别包装其他时钟配置路径，并保存到 0x77028 / 0x77030。
4. 0x5e3d8 与 0x5e3e0 仍只是简单返回 0 的函数。当前没有足够的调用表或 descriptor 证据将它们分别命名为 NPU enable、disable 或 get_rate callback。
5. 字符串 pmu_bus_idle_req 位于 BL31 VA 0x64414；已有代码引用该字符串并读取 PMU 状态寄存器，但当前尚未建立它与 NPU clock ID 2 或 NPU power-on 路径之间的专属调用关系。

#### 结论更新

- **已确认：** 活动 BL31 中存在直接写 NPU PVTPLL/CRU CLKSEL_CON7 的 rate-set 机器码路径。
- **已确认：** BL31 内部初始化代码以 100 MHz 调用 NPU rate-set 核心，第二参数为 2；同一第二参数也用于 GPU rate-set 路径，不能将其解释为 SCMI clock ID。
- **仍未确认：** SCMI clock descriptor 中 ID 2 的 set_rate/get_rate/set_status 函数指针映射；0x5e3d8/0x5e3e0 的具体 callback 身份；PMU bus-idle 代码是否由 NPU 专属路径调用。
- **运行时未验证：** 当前固件是否在 Linux 请求 CLOCK_CONFIG_SET 时执行相同路径、NPU bus 是否成功 de-idle，以及设置时钟后 NPU 是否可安全访问。

下一步继续从 SCMI clock descriptor 初始化/注册处恢复函数指针关系。如果无法从剥离符号的 raw BL31 中可靠恢复，则停止对 callback 名称做推断，转为设计只读运行时检查；不通过写时钟配置来验证。


#### 重要勘误：第二参数 2 不是 SCMI clock ID

在继续追踪 0x5e510 的调用者 0x5d088 后，对 0x5e510 的第二参数语义作出修正：该函数先以 100 MHz、第二参数 2 调用 GPU 配置函数 0x5e3e8，再以相同参数调用 NPU 配置函数 0x5e2d4。由于两个不同硬件时钟配置函数都收到相同的第二参数，不能把它解释成 SCMI clock ID 2。当前只能确认 BL31 初始化路径会设置 GPU/NPU 的相关 PLL/时钟配置；SCMI clock descriptor 的 ID 到 callback 映射仍未恢复。

因此，上一段中“参数 ID 2 与 NPU rate-set 路径关联”的说法已撤回。保留的可靠结论只有：NPU rate-set 机器码确实写入 NPU PVTPLL 和 CRU CLKSEL_CON7；0x5e510 的初始化路径会以 100 MHz 调用它。

### 9. SCMI clock 名称引用与 callback 注册表追踪（2026-12-13）

继续对活动 BL31 raw payload 的反汇编和数据区引用进行离线检查。

- `clk_scmi_cpu`、`clk_scmi_gpu`、`clk_scmi_npu`、`clk_scmi_ddr` 字符串连续位于 BL31 VA `0x64520` 附近；字符串存在已由 payload 内容确认。
- 检查了反汇编中对其所在 `0x64000` 数据页的地址构造。现有可见引用主要落在通用日志/错误处理、平台服务和其他固件路径；尚未找到一段可可靠识别为 SCMI clock descriptor 数组初始化、并明确将 NPU clock ID 与 `0x5e3a8` 等函数地址绑定的代码。
- `0x5e510` 是内部时钟初始化/配置路径：它以 100 MHz 调用 GPU 配置函数 `0x5e3e8`，再以 100 MHz 调用 NPU 配置核心 `0x5e2d4`；两次调用使用相同第二参数 2。因此该参数是两条配置路径共用的参数，不能解释为 SCMI clock ID。
- `0x5e3a8` 仍是 NPU rate-set 核心的包装函数；`0x5e3d8` 和 `0x5e3e0` 仍只是返回 0 的短函数。没有 callback 注册表映射前，不对它们赋予 SCMI `get_rate/set_status` 等语义。

**阶段性边界：** 当前已证明活动 BL31 含 NPU 时钟寄存器编程实现，并能定位其内部初始化调用；但剥离符号的 raw image 尚不足以恢复 SCMI clock descriptor 的 ID/callback 映射。继续在相邻代码中猜测回调名称不会增加可靠性。下一步应优先尝试寻找与完整 BL31 SHA-256 完全匹配的公开固件/源码构建产物；若无匹配，则转为只读运行时观测，不发送 SCMI CLOCK_CONFIG_SET，不做频率或电源状态写操作。


### 10. 按 BL31 SHA / banner 搜索公开来源（2026-12-13）

对完整活动 BL31 SHA-256 `5938a9cdfc82a91694095542f0234a9d624767d04890af9993c5d617ceee64e9` 及 banner `v2.3-167-g81e0b993a-dirty:xsf` 做公开网页检索：

- 未找到完整 SHA-256 的公开精确匹配，也未找到可对应此 payload 的 TF-A 源码 commit / 构建 recipe。
- 相同 banner 与启动日志摘要前缀 `5938a9cdfc...` 出现在多个 RK3566 板卡的公开启动记录中，包括 Quartz64、Radxa ROCK 3C 和其他 RK3566 设备。这说明该 BL31 build 可能被多个厂商/镜像复用，但不能据此确定 Panther 当前 payload 的具体源码来源。
- 公开记录中相同 banner 的出现，只能作为固件版本复用的旁证；不能代替完整 payload 哈希匹配，也不能用于推断 SCMI NPU callback 注册关系。

**结论：** 通过公开 banner 搜索暂未恢复精确源码。当前应保留前述静态分析边界，不将 2024 年公开 RK3568 SCMI patch 当作活动 2021 BL31 的精确源码。

### 11. 活动 FIT 的 SCMI NPU 描述表与 callback 已闭环（2026-12-14）

本节更新并取代第 7–10 节中“尚未找到 SCMI clock descriptor / callback 注册表映射”的阶段性结论。此前章节保留为历史分析记录。

完整审计报告：[`PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md`](PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)。

本次对当前 TF 实际使用的 JP-TvBox FIT 所有 external payload 完整提取并校验 FIT 内嵌 SHA-256。FIT SHA-256 为 `a1ae35a8522e4353611042e62c3b7b7eaa7e4b6955bae5e5c4f8499500dbfdce`；全部 payload 校验通过。审计 workflow run `49186127667`，artifact `16705518264`。

关键数据在 `atf-2`（load address `0x68000`），不是只看 `atf-1` 的字符串段。该数据段含四个连续 SCMI 时钟描述记录，顺序为 CPU、GPU、NPU、DDR。第三条记录的名称指针为 `0x64539`（`clk_scmi_npu`），ops pointer 为 `0x68078`，rate table pointer 为 `0x681a0`，rate count 为 12。按 Linux SCMI provider 的固件枚举索引机制，NPU 对应 clock ID 2；与实机 CLOCK_RATE_GET 请求负载 `02000000` 完全一致。

NPU ops pointer `0x68078` 的三个函数指针依次为：

- `0x5e29c`：读取 CRU `0xfdd2011c` 并计算返回频率，对应 get_rate。
- `0x5e3a8`：调用 `0x5e2d4` NPU rate-set 核心，对应 set_rate。
- `0x5e3d8`：仅返回 0，无寄存器访问，对应 set_status。

callback 顺序与 Rockchip 公开 SCMI ops 参考实现的 get_rate / set_rate / set_status 顺序一致；函数行为也与各自职责吻合。公开补丁只作为结构/语义旁证，不视为当前活动 BL31 的精确源码来源。

`0x5e2d4` 的机器码写入 NPU PVTPLL GRF `0xfdc60740` 和 CRU `0xfdd2011c`。因此活动 BL31 的 NPU set_rate 实现已静态闭环。相反，NPU set_status callback 是 no-op success：SCMI enable/disable 返回成功不等于硬件时钟门控状态已改变。NPU 电源域和本地 CRU clocks 仍须由 Linux genpd/CCF 独立控制与验证。

NPU/GPU 共享的 12 项频率描述表为 100 MHz 至 1.2 GHz。实机 NPU CLOCK_RATE_GET 已成功返回 594 MHz。当前仍未发送 RATE_SET / CONFIG_SET，未加载模块、应用 overlay 或修改设备状态；因此 NPU 频率切换、genpd/bus de-idle、寄存器访问和推理能力仍未验证。


### 12. NPU local CRU / genpd / candidate driver path audit（2026-12-14）

详细记录：[`PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`](PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)。

新增源码核对结论：

1. SCMI `clk_scmi_npu` 与本地 CRU `CLK_NPU`、`ACLK_NPU`、`HCLK_NPU` 是不同 clock objects。NB 6.1.194 中 `CLK_NPU` 是 mux，`ACLK_NPU` / `HCLK_NPU` 是本地 gate；NPU power-domain 使用 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE` 临时 clocks。
2. SCMI NPU `set_status` callback 为 no-op success，不代表本地 CRU gates 或 genpd 无法控制；必须分开审计 SCMI secure clock、本地 CCF clock tree 和 PMU power domain。
3. candidate overlay 使用 NPU power-domain ID 6，与 NB `rk3568_pm_domains[]` 的 `RK3568_PD_NPU` 项对应；其 domain clock 列表也与 NB genpd 机制匹配。
4. NB genpd 的 `rockchip_pd_power()` 会启用临时 clocks、操作 PMU power bit、请求 NIU exit-idle、恢复 QoS。但它忽略 `rockchip_pmu_set_idle_request()` 返回值；底层 `rockchip_do_pmu_set_power_domain()` 也是 void，内部状态轮询失败不会传回上层。因此 genpd power_on 可能在硬件转换失败时仍返回 0。不能仅凭 `pm_runtime_get_sync()` 成功或 runtime_status=active 认定 NPU 电源域真实可用。
5. candidate driver 的 power_on 顺序为 regulator -> bulk prepare/enable device clocks -> runtime PM/genpd；genpd 同时会把 device clocks 加入 PM clock framework，形成 CCF 引用计数的多份引用。
6. candidate overlay 的 `SCMI_CLK_NPU` 在其自身 include 和 NB 6.1.194 binding headers 中没有定义，overlay 文档给出的 cpp 命令也没有传入该宏。正确 SCMI index 已确认是 2，但当前 overlay 存在未定义宏的离线编译风险，尚未修改源文件。
7. `CLK_NPU` 的第二个 parent 名称是 `npu_pvtpll_out`，在该 NB kernel tree 中未找到同名 clock provider；SCMI clock 实际注册名为 `clk_scmi_npu`。当前不能假设两者自动连接，需要只读确认运行时 parent/alias。

**当前下一步：** 先只读检查当前运行系统的 `clk_npu` parent 与 NPU PMU power/status/idle/ack 状态；再离线修复并编译验证 overlay 的 SCMI index 定义和 clock parent 关系。继续不加载模块、不应用 overlay、不发送 NPU RATE_SET / CONFIG_SET。


### 13. Panther X2 live CCF / PMU read-only result（2026-12-14）

实机检查记录见 [`PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`](PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md) 第 9 节。

- `clk_npu` 当前 parent = `clk_npu_pre_ndft`；`clk_npu_pre_ndft` parent = `clk_npu_src`；`clk_npu_src` parent = `npll`。当前报告的核心时钟路径为 NPLL -> `clk_npu_src` -> `clk_npu_pre_ndft` -> `clk_npu`。
- `clk_npu_pvtpll` 虽出现在 `clk_npu_pre_ndft` 子节点下，但不是当前 `clk_npu` 的 parent。不得据此称当前 NPU 已使用 PVTPLL。
- `clk_npu` 报告 600 MHz；`clk_scmi_npu` 报告 594 MHz。相关 NPU clock prepare/enable 计数均为 0。
- PMU debugfs 只找到 `dummy-power-management@0x00000000fdd90000`（name=nodev），没有读到真实 NPU PMU power/status/NIU idle/ACK 寄存器值。
- 因此尚无实机证据证明 NPU 电源域已上电、NIU 已退出 idle 或 NPU 可执行计算。

下一步只读核对 live DT 的 CRU clock provider 输出/alias 与 candidate overlay 的 `npu_pvtpll_out` parent 引用是否匹配；不加载模块、不应用 overlay、不直接读写 PMU 物理地址，也不发送 SCMI RATE_SET / CONFIG_SET。


### 14. NPU PVTPLL parent name discrepancy in NB CCF source（2026-12-14）

固定 NB 6.1.194 的 `drivers/clk/rockchip/clk-rk3568.c` 中：

- `clk_npu` mux 的第二个 parent 名称是 `npu_pvtpll_out`。
- 同一 clock table 实际注册的本地 PVTPLL gate 名称是 `clk_npu_pvtpll`，parent 为 `clk_npu_pre_ndft`。
- 未在该文件找到 `npu_pvtpll_out` 对应 provider。
- SCMI provider 暴露的名称是 `clk_scmi_npu`，也不是 `npu_pvtpll_out`。

实机当前选择第一个 parent（`clk_npu_pre_ndft`），所以该疑点没有影响当前 CCF parent 查询；但 candidate overlay / 其他 DTS 是否定义 alias 或额外 provider 尚未确认。部署前须查明该名称来源，不可把 `clk_npu_pvtpll`、`clk_scmi_npu` 与 `npu_pvtpll_out` 当作同一时钟。
