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

