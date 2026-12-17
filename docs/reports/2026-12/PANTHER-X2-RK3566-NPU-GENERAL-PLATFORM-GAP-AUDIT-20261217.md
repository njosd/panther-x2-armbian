# Panther X2 RK3566 NPU 通用平台差距审计（2026-12-17）

## 1. 审计目的与边界

本报告回答：现有 Panther X2（RK3566）距离可复用、可维护的通用 NPU 平台还有哪些差距；哪些差距需要通过 U-Boot/固件、设备树、Linux 平台层、RKNPU 驱动或 RKNN Runtime 补齐；按什么顺序推进。

本轮仅审查现有仓库文件、候选源码、历史报告、已知 Actions 记录和设备历史日志。未访问设备，未安装/加载模块，未应用 overlay，未修改 U-Boot、固件、内核或设备树，未发送 SCMI RATE_SET，未运行推理。

结论分为：
- **已验证**：有明确的历史实机记录或精确构建/CI 结果。
- **源码确认**：从指定版本源码/配置静态确认，尚不等同实机运行验证。
- **待验证**：当前缺少能闭环证明的证据。
- **风险线索**：发现可能影响正确性的实现方式，需针对性核实，不直接等同已确认缺陷。

审计对象：
- Panther NB #44 / Linux 6.1.194，内核源码 commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`。
- RKNPU driver 0.9.8，候选分支 `work/rknpu-a2b-a3-minimal-recovery-20261217`。
- Panther 候选设备树 overlay `dts/rk3566-rknpu-overlay.dts`。
- 未来目标 Linux 6.18：必须作为独立兼容性关卡，不能用 6.1.194 的编译结果替代。

## 2. 总体结论

**目前已有可工作的 RK3566 NPU 驱动/Runtime 历史基础，但还不能称为完整、标准化、可复用的平台支持。**

差距主要集中在：

1. **设备树闭环尚未完成**：NB #44 默认 Panther DTB 缺少 NPU device node、NPU OPP table 和 NPU power-domain 子节点。候选 overlay 已补充这些资源，但精确 NB #44 base DTB + overlay 的 Actions 验收尚无通过证据，且未在实机应用。
2. **IOMMU 选择有明确的历史技术依据，但需要把 DMA 路径审清楚**：驱动仓库 README 记录 RK3566 IOMMU v2 页表可能被分配到 4GB 以上而导致总线错误，因此当前采用 non-IOMMU。这个设计不是天然“不标准”；关键是 non-IOMMU 下 DMA mask、DMA mapping、cache sync 和 buffer lifetime 必须遵守 DMA API 语义。
3. **DMA 路径存在需要优先核实的静态风险点**：RK356x 配置声明 32-bit DMA mask；该 mask 明确传给 DRM fake device，但 probe 中未检索到对真实 platform device 显式调用 `dma_set_mask_and_coherent()` 的路径。另有 non-contiguous GEM sync 路径以 `sg_phys()` 作为 `dma_sync_single_range_*` 的 DMA handle。是否安全取决于该设备的 DMA ops/映射关系，不能仅凭当前代码断言正确。应作为下一轮最小定向审计重点。
4. **驱动生命周期候选已有精确 6.1.194 编译验收，但运行时尚未验收**：A1–A3 的编译证据不能证明真实 IRQ、reset、IOMMU、timeout 和恢复行为。
5. **RKNN Runtime 真实模型基础路径曾成功，但完整输入/输出语义不完整**：历史 MobileNet V1 推理均依赖 DRM NULL shim；INT8 量化参数、真实图片预处理、输出数值正确性和无 shim 原生初始化未完成。
6. **U-Boot 暂无升级依据**：现有启动链已能启动 Panther X2 并运行 Linux/NPU 历史验证环境；目前没有证据表明 U-Boot 阻止 NPU 节点枚举或 Runtime 使用。NPU 时钟控制的主要未决点落在 BL31/SCMI 与 Linux clock/power 描述，而不是已证明的 U-Boot 缺陷。应先保留当前 U-Boot，待固件/启动链证据指出具体限制后再评估升级。
7. **6.18 仍是未验收目标**：当前驱动候选和 overlay 的 NB #44 证据属于 6.1.194。未来 6.18 必须独立检查内核 API、DRM、DMA/IOMMU、devfreq、DT binding 和构建 ABI。

因此当前不应直接升级 U-Boot，也不应立即启用 IOMMU 或大改驱动。最近的高价值工作是完成 overlay 构建闭环，并针对 DMA mask/cache-sync 做一次范围受控的源码核对。

## 3. 分层差距矩阵

| 层次 | 当前证据/状态 | 判定 | 必要工作 |
|---|---|---|---|
| U-Boot/SPL | Panther 当前启动链已有可启动记录；未发现 NPU 相关启动失败证据 | **暂不需要升级；NPU 专项待验证** | 仅核实当前 U-Boot 版本、启动介质/DTB 传递、固件交接；若无具体阻断，不升级 |
| BL31/SCMI | 历史实机 CLOCK_RATE_GET 曾返回 594MHz；源码有 NPU RATE_SET 实现；未实际发送 RATE_SET；set_status callback 为 no-op success | **部分符合** | 审核固件 descriptor/index 与 overlay 一致性；未来授权后再做受控运行时验证 |
| NB #44 基础 DTB | 有 SCMI clock provider、PMU power controller、qos_npu、vdd_npu；缺 NPU node、OPP、NPU power-domain 子节点 | **不完整（源码确认）** | 使用候选 overlay 或等价板级 DTS 补齐 |
| 候选 overlay | 已声明 NPU reg/IRQ/clocks/resets/power-domain/OPP/regulator；SCMI NPU index=2；IOMMU 节点 disabled | **静态具备主要资源，编译与实机应用未闭环** | 先完成 exact-base DTB + overlay CI；检查 clocks/OPP/regulator/domain phandle 和最终合成 DT |
| Linux DMA/IOMMU | 当前选 non-IOMMU；README 记录 RK3566 IOMMU v2 页表 4GB 限制；驱动调用 DMA API，但部分 sync 地址语义需核查 | **部分符合，有高优先级待核实项** | 定向审查真实 device DMA mask、fake_dev、SG DMA address、cache sync、reserved memory 与错误释放 |
| RKNPU probe/资源生命周期 | 能读取 DT、获取 reset/clock/regulator、映射寄存器、注册 IRQ、power on；devfreq init 返回值未由 probe 检查 | **部分符合** | 不扩展重构；将 probe 成功与 devfreq 注册状态分开；核实设备资源绑定 |
| RKNPU A1–A3 | 候选代码已编译通过到已记录的特定提交；新提交应以对应 CI 精确确认 | **编译部分已验收，运行时未验收** | 保留当前冻结范围；不重开已收敛的 recovery 设计 |
| DRM/GEM | 使用 DMA API、SG table、vmap、DMA sync；non-contiguous 路径含 fake device 和 sg_phys 组合 | **需针对性核查** | 只处理可证明的 DMA API 语义错误，不做泛化重构 |
| RKNN Runtime | Runtime 2.3.2、driver 0.9.8；真实 MobileNet V1 基础推理曾成功但依赖 shim | **基础路径部分验证** | 完成无 shim 初始化、tensor 属性/量化参数、真实图像输入输出正确性 |
| 多应用复用 | 尚无第二个应用的共享验收记录 | **未验证** | Runtime/驱动稳定后用第二个独立 RKNN 模型或应用验证接口复用；不为 Immich 定制内核 API |
| Linux 6.18 | 无对应 Panther 精确构建和运行验收 | **未验证** | 6.1.194 阶段收敛后独立建立 6.18 CI/DT/driver gate |
| 正式交付 | NC 唯一 Armbian-native 构建入口的 ABI/包集成仍未完成 | **未完成** | 最后整合 driver、DT overlay、headers/config/symvers/provenance 和 Debian 包 |

## 4. 设备树与固件审计

### 4.1 NB #44 默认设备树

既有审查记录确认，NB #44 使用的 Panther 基础 DTS 经 `rk3566.dtsi` 等公共 DTSI 引入：
- SCMI clock provider；
- PMU power controller；
- `qos_npu`；
- NPU regulator `vdd_npu`（板级基础 DTS 已设置 `regulator-always-on`）。

但基础 DTS 没有：
- NPU device node；
- NPU OPP table；
- NPU power-domain 子节点。

所以默认 DTB 本身不足以让当前候选驱动按完整 NPU 资源集合 probe。模块编译成功不等于设备能成功绑定。

### 4.2 候选 overlay 内容

当前候选 `rk3566-rknpu-overlay.dts` 主要声明：
- NPU 地址 `0xfde40000`、大小 `0x10000`；
- SPI IRQ 151，level-high；
- clocks：SCMI NPU、CLK_NPU、ACLK_NPU、HCLK_NPU；
- clock-names：`scmi_clk`、`clk`、`aclk`、`hclk`；
- assigned local clock rate 600MHz；
- 两项 reset：`srst_a`、`srst_h`；
- NPU power domain；
- OPP：200/297/400/600/700/800MHz；
- `rknpu-supply = <&vdd_npu>`；
- IOMMU 节点存在但状态为 disabled。

基础 DTS 已有的 `vdd_npu` 被 overlay 再次设置 `regulator-always-on`，属于重复声明；并非基础树缺少 regulator。

SCMI NPU clock index 在候选 overlay 中定义为 2，依据是活动 BL31 SCMI descriptor 的 CPU=0、GPU=1、NPU=2、DDR=3 顺序。这个 index 应继续由固件源码证据维持，不要仅凭设备运行时读到的频率推断。

### 4.3 overlay 当前验收状态

Panther workflow 已加入：
- 构建精确 NB #44 Panther base DTB；
- 检查 `cru`、`power`、`vdd_npu`、`scmi_clk`、`qos_npu` symbols；
- 预处理并编译 overlay；
- 检查 `__fixups__`；
- 上传 base DTB、DTBO 和 SHA256。

但本轮检查的 PR #14 相关 Actions run 49980997906 在 `Prepare kernel host build tools` 步骤失败，错误为 headers package 中没有 `scripts/mod/modpost` 对应 make target。后续 module build 被跳过。该 run 没有完成 overlay 编译步骤，因此**不能作为 overlay 通过或失败的证据**。需要修复/调整 CI 的 host-tool 构建步骤后，才有资格判断 overlay 构建结果；不应重复已通过的旧模块构建。

### 4.4 U-Boot 是否升级

当前没有证据证明 U-Boot/SPL 是 NPU 支持缺失的原因：
- 现有启动链可以启动 Panther X2；
- NPU 设备节点缺失来自 NB #44 默认 DTS，而不是已证明的 U-Boot DT 传递错误；
- NPU SCMI clock 控制的待决事项集中在 BL31 descriptor/callback 与 Linux clock provider/OPP 使用关系；
- 尚未发现 U-Boot 对 NPU 资源初始化或 NPU 固件加载存在必需但缺失的环节。

结论：**先不升级 U-Boot**。在确认当前 U-Boot 版本、启动脚本实际选用的 DTB/overlay 机制，以及 BL31 交接信息之前，不应做版本升级试验。若后续发现 U-Boot 不能正确传递最终 DTB、不能加载必需固件或存在明确启动兼容性缺陷，再单独制定升级方案。

## 5. DMA / IOMMU / 内存管理审计

### 5.1 IOMMU 关闭的理由

驱动仓库 README 记录了 RK3566 IOMMU v2 的一个已知限制：IOMMU 页表可能分配在 4GB 以上，而对应硬件无法访问该区域；README 指向内核 `rockchip-iommu` 页表分配路径，并记录曾用 `mem=3840M` 作为规避方法。当前候选因此选择 IOMMU disabled、non-IOMMU DMA 模式。

这是一项具体的平台兼容性取舍，不应简单判定为“不符合 Linux 标准”。Linux DMA API 本身支持没有 IOMMU 的设备；关键在于设备 DMA 地址和 cache ownership 必须正确。

上述 4GB 限制目前属于驱动项目 README 记录的已知问题，本轮没有独立重现，也没有对 NB #44 内核 IOMMU 源码进行完整修复性审计。因此不能把它扩大为所有 RK3566 内核版本都必然存在的结论。

### 5.2 驱动源码观察

- RK356x 配置声明 `dma_mask = DMA_BIT_MASK(32)`。
- 该 mask 用于创建 DRM fake device 的 `platform_device_info.dma_mask`。
- 当前 probe 路径中未检索到对真实 RKNPU platform device 显式调用 `dma_set_mask_and_coherent()` 的代码；需要确认真实设备的 DMA mask 是否由父设备/平台总线正确继承或设置。
- GEM page path 将 pages 转成 SG table，并通过 `dma_map_sg()` / `dma_unmap_sg()` 包装函数进行映射和释放；使用首个 SG entry 的 `sg_dma_address()` 作为 buffer DMA address。
- 连续 buffer 使用 `dma_alloc_attrs()`，并通过 `dma_get_sgtable_attrs()` 取得 SG table。
- cache sync 对连续 buffer 使用 `dma_sync_single_range_for_device/cpu()`。
- non-contiguous sync 路径遍历 SG table，却将 `sg_phys(sg)` 传给 `dma_sync_single_range_for_device/cpu()`，设备参数为 fake_dev。DMA API 通常要求传入对应 device 的 DMA handle，而非未经证明可直接等同的 CPU physical address。

### 5.3 当前风险判断

这并不足以直接认定代码必然错误，因为 fake_dev 的 DMA ops、DMA offset、映射方式以及 non-IOMMU 下物理地址与 DMA 地址是否恒等，都需要结合具体平台配置确认。但它是一个比“是否启用 IOMMU”更值得优先核实的点。

下一轮只需要回答：
1. 真实 RKNPU device 的 DMA mask 在 NB #44 上最终是多少、由何处设置？
2. fake_dev 的 DMA ops 和 mask 是否与实际 NPU master 一致？
3. non-IOMMU non-contiguous buffer 的 `dma_map_sg`、SG DMA address、cache sync 和 unmap 是否在同一 device/同一 mapping 生命周期中闭合？
4. 若该模式依赖 identity DMA mapping，NB #44 的 DMA ranges/总线配置是否明确保证这一点？

未完成上述核对前，不应切换 IOMMU，也不应贸然改动 GEM 路径。

## 6. 驱动与 Runtime 状态

### 6.1 A1–A3

已有 NB #44 / Linux 6.1.194 精确 headers 编译记录，覆盖驱动候选的 reset/dispatch/IRQ/job cleanup 相关改动。PR #14 仍为 Draft。编译通过仅证明模块可构建、链接、modpost 和 vermagic 对齐，不代表设备运行时行为。

当前范围已经冻结，不重开已收敛的 reset/IRQ recovery 设计；除非出现新的、可复现的运行必经缺陷。

### 6.2 Runtime

历史设备环境：
- RKNPU driver 0.9.8；
- RKNN Runtime 2.3.2；
- MobileNet V1 RKNN 模型；
- 基础 INT8 NHWC 输入形状 1×224×224×3。

历史模型推理调用曾成功，但所有成功样本均通过 DRM NULL metadata shim。尚缺：
- 无 shim 原生 DRM/Runtime 初始化；
- input tensor 的 qnt_type、scale、zero_point 实际值；
- 与模型量化约定匹配的真实图片预处理；
- 输出 tensor 数值及预期分类/分数正确性对照；
- 长时间、多模型、多 Context、多进程和第二个应用复用验收。

Runtime 是统一 RKNN 接口层，不为 Immich 单独设计 NPU API。Immich 是未来首个应用验收对象；底层能力应能被其他兼容 RKNN 的应用复用。

## 7. U-Boot、设备树、驱动和 Runtime 的合理升级策略

### 不建议当前立即升级
- U-Boot：无已证明的 NPU 阻断缺陷。
- BL31：RATE_SET 尚未运行时验证，不能仅凭 callback 存在就升级固件。
- 内核：6.1.194 是当前候选验证基线；6.18 需要单独验收，不应为了版本新而直接切换。
- IOMMU：现有 RK3566 页表限制是关闭它的依据，先审 DMA API，不强制启用。

### 有明确理由时应完善
- DTS/overlay：默认 NPU node、OPP、power-domain 缺失，候选 overlay 是必要补齐方向；必须完成编译、合成与实机验证。
- DMA mask/cache sync：如定向审计证实与 DMA API 语义不符，应做最小通用修复。
- BL31/SCMI：如固件 index、rate set、clock enable/disable 与 Linux OPP 关系被证实不一致，再修复对应固件/描述。
- 6.18 适配：以实际编译/API/DT/runtime 失败为依据，维护独立补丁栈。

## 8. 建议的分阶段路线（按依赖顺序）

### 第 1 阶段：完成平台描述闭环（当前最高优先级）
1. 修复 PR #14 的 CI host-tool 构建问题，复用现有 NB #44 headers 和精确 kernel source，不重建完整内核。
2. 通过 base DTB + overlay 离线编译与 symbols/fixups 检查。
3. 对最终合成 DT 做静态核对：地址、IRQ、clocks、resets、power-domain、OPP、regulator、IOMMU status。
4. 核对 U-Boot 实际加载 DTB/overlay 的配置路径；仅确认现有启动机制，不改设备。

验收标准：有可复现的 base DTB、DTBO、合成关系、SHA256 和 CI 记录。该阶段不要求实机应用。

### 第 2 阶段：完成 DMA 通用性核对
1. 明确真实设备 DMA mask 与 fake_dev mask。
2. 审查 non-IOMMU SG DMA mapping/cache sync/unmap 的 device 与 address 语义。
3. 核对 reserved-memory 是否实际需要、是否有对应 DT 预留区；不要因为 non-IOMMU 就默认必须预留一大块内存。
4. 若找到确定缺陷，只修运行必经路径，随后用精确 NB #44 编译门禁验证。

验收标准：DMA mask、DMA address、cache ownership、map/unmap 生命周期均有明确且一致的设备语义；不以启用 IOMMU 作为验收目标。

### 第 3 阶段：驱动候选收敛
1. 保留已完成的 A1–A3 最小候选，不重复审计/编译已验收提交。
2. 对最新 debugger-path follow-up 使用正确 CI 结果确认，不把旧 run 的通过状态沿用到新 commit。
3. 将 probe、IRQ、reset、timeout、power、remove 的设备运行时验证留到获授权的集中实机阶段。

### 第 4 阶段：RKNN Runtime 通用验收
1. 无 shim 初始化与模型加载。
2. 读取并记录模型 input/output tensor attr，包括量化参数。
3. 使用官方 RKNN 模型/样本和其匹配预处理，验证真实输入与输出正确性。
4. 验证 Context 销毁重建、不同模型和第二个 Runtime 使用者。
5. 再把 Immich 作为第一个真实应用进行接入评估。

### 第 5 阶段：时钟、电源和性能
在基础推理稳定后，再审查 OPP/devfreq/SCMI RATE_SET 与本地 CCF 时钟关系。当前已知 devfreq 采样窗口/轮询周期不匹配、probe 忽略 devfreq init 返回值，但暂不为此扩大修改；先确保基础 NPU 平台闭环。

### 第 6 阶段：6.18 与 NC 正式交付
1. 以明确的 6.18 kernel source/config/Module.symvers 建立独立 CI。
2. 重新验证 driver API、DRM、DMA、overlay、Runtime ABI。
3. 将驱动与 overlay 纳入 NC 唯一 Armbian-native 构建入口，输出匹配的内核、模块、DTBO、headers/config/symvers/provenance 和 Debian 包。
4. 再安排安装升级回退与正式实机验收。

## 9. 当前不做事项

- 不升级 U-Boot，除非出现具体且可复现的启动链阻断证据。
- 不启用 IOMMU，不使用 `mem=3840M` 作为默认方案。
- 不发送 SCMI RATE_SET，不改 PLL/电压。
- 不重新打开已冻结的 A1–A3 recovery 设计。
- 不重复已通过的同一 commit 编译验收。
- 不安装/加载模块，不应用 overlay，不改系统配置，不重启设备。
- 不以 Immich 特定接口改造驱动或 Runtime。
- 不把 6.1.194 的结果标记为 6.18 已兼容。

## 10. 本轮审计结论

当前最短且可靠的推进顺序是：

**先把 NB #44 base DTB + NPU overlay 的 CI 编译闭环完成；随后只读核实真实 DMA mask 与 non-IOMMU cache-sync 语义；再进入 Runtime 无 shim、量化和真实输入输出验收。**

U-Boot 暂不升级；设备树确实需要补齐 NPU 节点资源，候选 overlay 是合理方向，但必须通过精确构建和后续实机验证。IOMMU 不是必须启用的“标准答案”，non-IOMMU 方案只要 DMA API 使用正确，也可以成为长期通用方案。

本报告不授权任何实机写操作或部署。


## 11. 2026-12-17 新增上游参考：RK356x NPU RFC v8（审计补充）

本轮审计发现 Linux 社区于 2026-12-17 发布了 RK3568 NPU 支持 RFC v8（13 patches，基于 Linux v7.4-rc4）。该系列由作者在 Radxa ROCK 3B（RK3568、8 GiB）上验证了 MobileNetV1 INT8 和 conv2d-cal INT8，并报告没有 BUS_ERROR/job timeout。它仍是 RFC，且设备不是 Panther X2；只能作为新的 SoC 级参考，不能标记为主线已合入或 Panther 已验证。

### 11.1 对原报告 IOMMU 判断的修正

原报告将 IOMMU disabled 视为当前合理的保守选择，这对现有 NB #44 内核/驱动组合仍然成立；但不能据此认为长期必须关闭 IOMMU。

RFC v8 对 RK3568 IOMMU v2 的根因给出了更具体的处理：
- RK3568 IOMMU 的 DTE/PT page walker 通过 32-bit bus 读取页表，因此页表本身必须低于 4 GiB。
- PTE 仍可表达 40-bit physical address；限制的是页表分配位置及相关 DMA mask，不是所有被映射 buffer 都只能低于 4 GiB。
- 为 RK3568 IOMMU match data 设置 32-bit DMA mask 和 GFP_DMA32，使页表分配在 4 GiB 以下。
- 对 32-bit NPU AXI master，NPU GEM buffer backing pages 也需要低于 4 GiB；RFC 对 shmem allocation 做了低内存约束，并处理没有 ZONE_DMA32 时的 fallback/error path。

因此，之前项目 README 记录的“页表可能分配到 4 GiB 以上导致 BUS_ERROR”并非只能通过关闭 IOMMU 或限制整机内存来规避。上游 RFC 提供了值得评估的内核修复方向。**这不代表 NB #44 当前 6.1.194 已包含该修复，也不代表现有 vendor RKNPU 0.9.8 驱动可以直接使用该 RFC 的 Rocket DRM 驱动代码。**

后续应分别确认：
1. NB #44 的 `rockchip-iommu.c` 是否缺少该 RK3568 专用 ops / GFP_DMA32 / 32-bit DMA mask 修复。
2. 现有 vendor RKNPU driver 的 IOMMU attach、DMA mask、GEM buffer 和 IOVA 生命周期是否能与该内核修复配合。
3. Panther X2 实际 RAM 容量和 DMA zone 配置是否支持页表及 NPU buffer 的低 4 GiB 分配。
4. 在 6.18 基线中该修复是否已进入目标源码；若已进入，优先复用上游实现，不重复维护私有补丁。

在完成源码比对前，仍保持 overlay IOMMU disabled，不做实机切换。

### 11.2 现有候选 overlay 与 RFC v8 的差异

当前候选 overlay `dts/rk3566-rknpu-overlay.dts` 静态可见以下差异，需在后续板级审查中逐项解释：

| 项目 | Panther 当前候选 overlay | RFC v8 参考 | 审计判断 |
|---|---|---|---|
| NPU compatible | `rockchip,rk3568-rknpu`, `rockchip,rknpu` | `rockchip,rk3568-rknn-core` | 对应不同驱动栈；不能直接替换 compatible |
| NPU reg | 单一 0x10000 区域 | 分为 PC/CNA/core 三段各 0x1000 | vendor driver 的寄存器访问模型不同；需以当前驱动资源使用方式为准 |
| Power-domain clocks | ACLK_NPU_PRE、HCLK_NPU_PRE、PCLK_NPU_PRE | 相同三项 | 一致 |
| Power-domain QoS | 设置 `pm_qos = <&qos_npu>` | 明确不设置 pm_qos | **高优先级核实项**：RFC 指出 qos_npu 位于 NPU NoC 后面，NoC 未上电时 genpd power-off QoS save 可能访问故障 |
| assigned-clocks | 只设置 CRU `CLK_NPU=600MHz` | 先设置 CRU `CLK_NPU`，再设置 SCMI NPU clock；参考值均为 200MHz | **高优先级核实项**：CLK_NPU 是可写 mux，赋值顺序可能改变 SCMI/PVTPLL 父时钟；600MHz 也不能直接沿用为推荐值 |
| NPU regulator | NPU 节点 `rknpu-supply`，并将 `vdd_npu` 设为 always-on | 板级 NPU 节点 `npu-supply`，PD_NPU 使用 `domain-supply` 管理电源轨；RFC v8 不要求 regulator-boot-on | 需要检查 Panther RK809/regulator 与 NB genpd 的供电时序，不能直接复制 ROCK 3B 电压值 |
| IOMMU compatible | `rockchip,rk3568-iommu`，节点 disabled | 同样采用 RK3568 专用 compatible，节点启用 | compatible 方向一致；当前关闭状态仍是临时保守设置 |

特别注意：RFC v8 的 NPU compatible 和寄存器布局服务于 mainline `rocket` DRM accelerator，而 Panther 当前运行的是 Rockchip vendor RKNPU 0.9.8。RFC 的 Rocket 驱动/UAPI 不是 vendor RKNPU 的直接替代品，RKNN Runtime 也不能假定可直接访问 Rocket UAPI。当前可借鉴的是 SoC 硬件描述、电源/时钟依赖、IOMMU/DMA 限制和通用生命周期设计；是否将来转向 mainline 驱动应作为独立架构决策，不能混入当前最小修复。

### 11.3 overlay 当前必须复核的两个优先项

1. **移除或证明 `pm_qos` 属性安全**：先检查 NB #44 对应 Rockchip genpd 实现中 power-off QoS save 的调用顺序，以及 qos_npu 所在 NoC 的供电/时钟依赖。RFC v8 的警告与当前 overlay 属性直接冲突，不能忽略。
2. **确认 CLK_NPU / SCMI_CLK_NPU 的配置顺序和频率**：核实 Panther BL31 SCMI descriptor、CCF parent tree、当前驱动 `clks[0]` 的实际含义及历史 debugfs 读数。不要把历史 594/600 MHz 读数直接等同于推荐 OPP，也不要未经验证将频率改成 200 MHz。

这两项属于设备树静态设计审查，不授权当前实机修改或调频。

### 11.4 CI 状态澄清

Run 49980997906 的日志显示它检出的仍是旧的 `work/migrate-panther-rknpu-patches-20261217` driver branch，且执行的是旧版 host-tool 步骤（直接在解包后的 headers 目录构建 `scripts/mod/modpost`）。当前审计分支中的 workflow 文件已改为使用精确 kernel source tree 作为 Kbuild `-C` 输入、NB headers 作为 `O=` 输出目录并执行 `prepare`。因此 Run 49980997906 只能证明旧 workflow 版本失败，不能证明当前 workflow 文件失败，也不能证明当前 overlay 编译通过。

当前分支 workflow 尚需由一次与其版本匹配的 Actions run 完成验证。后续不能再把旧 run 的失败套用到新 workflow，也不能把新 workflow 文件存在等同于 CI 已通过。

### 11.5 更新后的阶段优先级

1. 完成 overlay 静态审查：先处理 `pm_qos`、CLK_NPU/SCMI 顺序与供电时序。
2. 用当前 workflow 版本完成 NB #44 base DTB + overlay 离线构建验收；确认 base symbols、fixups 和最终 phandle 引用。
3. 比对 NB #44 的 Rockchip IOMMU 源码与 RFC v8 补丁，判断是否能在不更换 vendor RKNPU driver 的前提下安全启用 IOMMU。
4. 单独核实当前 vendor driver 的 DMA mask/cache sync 风险。
5. 再决定 6.1.194 临时基线与 6.18 目标分别采用 non-IOMMU 还是经修复的 IOMMU 模式。

本补充不改变“不操作 Panther 实机、不加载模块、不应用 overlay、不发送 SCMI RATE_SET”的边界。


## 12. NB #44 精确源码交叉核对（2026-12-17）

本轮进一步直接读取了 NB #44 精确内核提交 `617de09a01778f2dd32faab2a3dc2630bded7eeb` 的 Panther DTS、`rk356x-base.dtsi`、`drivers/soc/rockchip/pm_domains.c` 和 `drivers/iommu/rockchip-iommu.c`。这带来以下修正和更具体的结论。

### 12.1 NB #44 的 IOMMU 页表分配已经使用 GFP_DMA32

NB #44 当前 Rockchip IOMMU 源码中：
- 一级 DTE table：`get_zeroed_page(GFP_KERNEL | GFP_DMA32)`；
- 二级 page table：`get_zeroed_page(GFP_ATOMIC | GFP_DMA32)`；
- RK3568 专用 compatible `rockchip,rk3568-iommu` 已匹配 v2 ops；
- 但该 NB #44 v2 ops 的 `dma_bit_mask` 仍为 40-bit。

这说明此前 README 中“RK3568 IOMMU 页表可能分配到 4 GiB 以上”的问题，**不能直接套用到当前 NB #44 6.1.194 源码**：当前源码的两级页表分配都明确使用 GFP_DMA32，已有低 4 GiB 分配约束。RFC v8 的 IOMMU 修复仍值得对照，但它针对的是其基线中缺少该限制的实现；对 NB #44 是否还需补丁，必须继续核对 DMA mapping 结果、DMA mask 和物理/总线地址关系，不能重复引入已经存在的 GFP_DMA32 分配逻辑。

RFC v8 将 RK3568 IOMMU DMA mask 设为 32-bit，而 NB #44 当前 v2 ops 仍为 40-bit，这是一个值得对照的差异；但由于当前 DTE/PT 页本身已用 GFP_DMA32 分配，不能仅凭 mask 不同就判定 NB #44 一定有故障。

对 6.18 必须重新检查目标内核的 `rockchip-iommu.c`，不能把 NB #44 现状外推到 6.18。

### 12.2 Panther 基础 DTS 已将 vdd_npu 设为 always-on / boot-on

NB #44 精确 Panther DTS 的 `vdd_npu: DCDC_REG4` 已包含：
- `regulator-always-on`；
- `regulator-boot-on`；
- min 500000 uV、max 1350000 uV；
- init 900000 uV。

因此候选 overlay 末尾再次为 `&vdd_npu` 添加 `regulator-always-on` 是重复声明。当前 overlay 注释所述“没有该属性时 regulator framework 可能在启动后关闭”的理由不适用于这份 NB #44 Panther 基础 DTS。此处应从候选 overlay 的必要内容中剔除，避免保留无效/重复的板级覆盖；但在确认当前 PR 和 DTS 的合并策略前不直接修改。

RFC v8 在 ROCK 3B 板级 DTS 中将 vdd_npu 最小电压提高到 825mV，并通过 `domain-supply` 由 power domain 管理供电；这属于 ROCK 3B 的板级供电设计，不应直接复制到 Panther。Panther 当前基线的 regulator 初始电压、最小/最大范围和 regulator 约束已经明确，后续应结合 Panther 实际电源芯片、OPP 和驱动 regulator 使用方式核对。

### 12.3 NB #44 Rockchip PM domain 确实会在关电前保存 pm_qos

NB #44 的 `pm_domains.c` 在 power-off 路径中调用 `rockchip_pmu_save_qos(pd)`，随后才发 idle request 和执行 power-domain 关电；power-on 时则在离开 idle mode 后 restore QoS。

这确认了候选 overlay 中 `pd_npu.pm_qos = <&qos_npu>` 并非一个无效属性，而是会让 Rockchip genpd 访问该 QoS regmap。RFC v8 对 NPU QoS 位于 gated NoC 后面的警告与当前代码路径直接相关。因此该属性必须在 NB #44 的实际 NPU/NoC idle 状态下得到解释；在证明访问安全之前，不能把它作为默认配置。

### 12.4 时钟 assigned 顺序和频率必须重新审查

候选 overlay 目前只设置：
`assigned-clocks = <&cru CLK_NPU>`
`assigned-clock-rates = <600000000>`

RFC v8 则将 CRU `CLK_NPU` 放在 SCMI NPU clock 之前配置，并说明顺序重要：`CLK_NPU` 是可写 mux，若先配置 SCMI 时钟再写 CLK_NPU，可能改变父时钟并覆盖固件配置。RFC 的 ROCK 3B stock 值是 AXI `CLK_NPU` 200MHz、SCMI compute clock 200MHz。

Panther 历史 debugfs 曾读到 SCMI NPU 约 594MHz、`clk_npu_src` 约 600MHz，但这些只是历史运行读数，不是推荐 OPP，也不能证明当前 overlay 的 600MHz assigned rate 正确。下一步必须结合 NB #44 CCF clock tree、BL31 SCMI descriptor、实际父子关系和 vendor driver 的 clock index/OPP 使用方式确定：
- 当前 `CLK_NPU` 对应 AXI bus clock 还是其他时钟路径；
- 是否必须同时描述 SCMI compute clock；
- assigned-clock 的顺序是否会影响 SCMI/PVTPLL；
- 600MHz 是否超过 Panther 可验证的总线时钟设定。

在完成这些核对前，不修改频率，也不发送 SCMI RATE_SET。

### 12.5 本轮修订后的最小结论

- IOMMU：NB #44 页表已经使用 GFP_DMA32；RFC v8 是重要参考，但不能直接据此认定 NB #44 必须补同一补丁。
- PM QoS：当前 overlay 的 `pm_qos` 是真实生效路径，存在与上游 RFC 明确警告冲突的风险，优先审查。
- Regulator：Panther base DTS 已 always-on/boot-on，overlay 重复添加 always-on 没有必要。
- Clock：当前 overlay 的 600MHz 单一 assigned-clock 与 RFC v8 的双时钟、有顺序约束的方案存在明显差异，优先核实但不立即改值。
- CI：旧 run 499809 仍不能代表当前 workflow 文件的执行结果；当前 overlay 尚未获得有效 CI 通过证据。


### 12.6 vendor driver 对 clock[0] 的实际使用

对当前 RKNPU vendor driver 候选源码的进一步检查确认：
- `devm_clk_bulk_get_all()` 按设备树提供的 clock 列表获取时钟；
- overlay 列表第一项是 `scmi_clk`；
- 驱动的 `RKNPU_GET_FREQ` 通过 `rknpu_dev->clks[0].clk` 读取频率；
- devfreq 路径也以该首项作为 NPU 主频控制对象。

因此当前 overlay 的第一个 clock 是 SCMI compute clock，而 overlay 的 `assigned-clocks` 只给 CRU `CLK_NPU` 赋 600MHz，并没有显式给 SCMI NPU clock 设置 assigned rate。历史 594MHz 读数很可能正是 driver 所读取的首项时钟，但还需要对照 BL31 和 CCF 实际父子关系确认。

RFC v8 对 CRU `CLK_NPU` 与 SCMI compute clock 分别设置，并强调先后顺序，是当前最有价值的对照依据。下一轮时钟审计应直接追踪：
1. `clks[0]` SCMI provider 的 parent、enable 和 set-rate 实现；
2. CRU `CLK_NPU` 与 ACLK/HCLK 的实际连接关系；
3. OPP/devfreq 的目标频率是否只作用于 SCMI compute clock；
4. AXI bus clock 应采用什么安全固定频率。

当前不能直接把 RFC v8 的 200MHz 值套到 Panther，也不能保留 600MHz 作为既定正确值；先完成 clock tree 静态映射，再决定设备树属性。


## 13. NB #44 power-domain QoS 与时钟树进一步核对（2026-12-17）

本节基于精确 NB #44 kernel source commit `617de09a01778f2dd32faab2a3dc2630bded7eeb`，继续核对 `pm_domains.c`、RK3568 CRU clock provider、SCMI clock provider，以及当前 vendor overlay。只读源码审计；没有修改 overlay、没有触碰设备，也没有发送 SCMI RATE_SET。

### 13.1 `pm_qos` 的访问时序已精确确认，但安全性仍未证明

NB #44 `drivers/soc/rockchip/pm_domains.c` 的 `rockchip_pd_power()` 顺序如下：

1. 对 power-domain 的转换时钟执行 `clk_bulk_enable()`；
2. 关电路径调用 `rockchip_pmu_save_qos()`；
3. 随后调用 `rockchip_pmu_set_idle_request(pd, true)`；
4. 最后调用 `rockchip_do_pmu_set_power_domain(pd, false)`；
5. 完成转换后关闭转换时钟。

因此，QoS 保存发生在 idle request 和 power-domain 关电之前，不是在 NPU 已经关电之后访问寄存器。当前 overlay 为 PD_NPU 声明的转换时钟是 `ACLK_NPU_PRE`、`HCLK_NPU_PRE`、`PCLK_NPU_PRE`。

但这仍不足以证明 `qos_npu` 可安全访问：

- 精确基础 DTS 中 `qos_npu` 仅声明为 syscon，地址为 `0xfe180000`，没有显式描述其时钟或 power-domain 依赖。
- CRU clock source 显示 `ACLK_NPU_PRE` 与下游 `ACLK_NPU` 是不同 gate；`HCLK_NPU_PRE` 与下游 `HCLK_NPU` 也分开定义。PD 转换时钟列表启用的是 PRE 时钟，不是 NPU device node 使用的下游 ACLK/HCLK。
- 当前源码没有给出 `qos_npu` 访问路径与上述 PRE/下游 gate 的完整硬件连通关系。
- `rockchip_pmu_save_qos()` 对五组 QoS 寄存器执行 `regmap_read()`，但没有检查这些读取的返回值；如果底层访问触发总线外部 abort，不会通过当前函数的返回值机制安全恢复。

Linux RK3568 NPU RFC v8 明确选择不在 PD_NPU 上配置 `pm_qos`，理由是 QoS block 位于 NPU NoC 后面，电源域转换期间访问可能出现总线故障。该 RFC 是 RK3568/ROCK 3B 参考，不等于 Panther 实机故障证明；但结合 NB #44 当前源码，仍没有足够证据推翻这项风险提示。

**审计结论：`pm_qos = <&qos_npu>` 目前不应标记为安全。最小保守候选是从 Panther overlay 的 PD_NPU 节点移除该属性；本轮只形成建议，没有修改 overlay。** 若后续要保留它，必须有 SoC interconnect/时钟门控级证据证明 QoS 寄存器在 save 时可访问，不能只凭 save 发生在 power-off 之前就判定安全。

### 13.2 SCMI clock provider 没有 Linux CCF parent

NB #44 的 `rk356x-base.dtsi` 将 SCMI clock protocol 声明为 `protocol@14`，使用一个 clock cell。Linux `drivers/clk/clk-scmi.c` 为每个 SCMI clock id 注册独立 clock hardware：

- `clk_init_data.num_parents = 0`，即该 SCMI clock 在 Linux CCF 中没有 parent；
- `recalc_rate` 调用 SCMI protocol 的 `rate_get`；
- `set_rate` 调用 SCMI protocol 的 `rate_set`；
- prepare/unprepare 分别调用 SCMI enable/disable。

所以 overlay 中 `<&scmi_clk 2>` 对应的 SCMI NPU clock 是固件管理的独立 clock provider 输出。Linux CCF 不会把它自动视为 CRU `CLK_NPU` 的 parent 或 child。

### 13.3 CRU `CLK_NPU` 是独立的本地 mux 与总线时钟路径

NB #44 `drivers/clk/rockchip/clk-rk3568.c` 显示：

- `clk_npu_src` 的 parent 候选为 NPLL/GPLL；
- `clk_npu_pre_ndft` 的 parent 候选为 `clk_npu_src` 或 dummy；
- `CLK_NPU` 是一个可选择 `clk_npu_pre_ndft` / `npu_pvtpll_out` 的 mux，并带有 `CLK_SET_RATE_PARENT`；
- `HCLK_NPU_PRE`、`PCLK_NPU_PRE`、`ACLK_NPU_PRE` 均由 `CLK_NPU` 派生；
- `ACLK_NPU` 是 `ACLK_NPU_PRE` 的下游 gate，`HCLK_NPU` 是 `HCLK_NPU_PRE` 的下游 gate。

这意味着 overlay 的 `assigned-clocks = <&cru CLK_NPU>` 操作的是本地 CRU mux/总线时钟链，不是 SCMI compute clock。该 mux 带有向 parent 传播 rate 的能力，因此对它设置 assigned rate 不能简单理解为设置一个与其他时钟无关的固定输出值；其 parent 选择和 NPU PVTPLL 路径必须一起考虑。

### 13.4 当前 overlay 的 600MHz 与驱动 OPP 控制对象不一致

当前 overlay：

- clock 列表第一项为 SCMI NPU clock；
- vendor driver 的 `clks[0]` 用作主 NPU clock，devfreq/OPP 频率调整作用于该项；
- `assigned-clocks` 却只设置本地 CRU `CLK_NPU = 600MHz`；
- 没有显式给 SCMI NPU clock 设置 assigned rate。

因此当前描述实际是：本地 CRU NPU 总线时钟被指定为 600MHz，而 compute clock 由 SCMI/固件路径另行管理。两者并不是同一个频率控制对象。

RFC v8 的参考 DTS 分别设置 CRU `CLK_NPU` 和 SCMI NPU clock，并将 CRU 项放在 SCMI 项之前；作者说明顺序关系重要，避免后续写 CRU mux 时改变固件配置的父时钟。RFC 的 ROCK 3B 参考值为两项 200MHz，但它不是 Panther 的频率验收结果，不能直接照搬。

**审计结论：当前 600MHz assigned rate 缺少 Panther 板级/固件/总线时序证据，不能标记为已验证的安全值；也不能仅凭 RFC 将它直接替换成 200MHz。** 在完成 Panther BL31 SCMI clock descriptor/rate table、CRU mux 当前 parent 和总线时钟约束的静态核对前，不设置新频率、不发送 RATE_SET。

### 13.5 当前候选的最小处理建议

1. 将 PD_NPU 的 `pm_qos` 从默认候选中移除，除非获得明确证据证明访问安全；尚未执行修改。
2. 暂不把 `CLK_NPU=600MHz` 视为已验证值；也不擅自替换成 RFC 的 200MHz。
3. 保留 SCMI NPU clock 作为 vendor driver `clks[0]` 和 devfreq/OPP 的控制对象这一既有设计，继续核实固件支持的 rate list 与 CRU mux parent。
4. 不改实机、不应用 overlay、不启用 IOMMU、不调频、不发送 SCMI RATE_SET。



### 13.6 与既有 BL31 / Runtime 证据的边界校准

本次时钟树核对不重做既有 BL31 反汇编和实机被动 trace。仓库中已有以下记录，应作为当前基线：

- `docs/PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md`：活动 BL31 的 SCMI 描述表中 NPU 为 clock ID 2；固件描述 12 个频点，100 MHz 至 1.2 GHz；存在 NPU get_rate / set_rate / set_status callback；set_status 是 no-op success；set_rate 静态路径进入 NPU PVTPLL/CRU 配置逻辑。
- `docs/RKNPU-SCMI-RUNTIME-TRACE-2026-12-14.md`：实机被动 trace 已确认 ID 2 的 CLOCK_RATE_GET 成功返回 594 MHz。该值是固件报告值，不是独立频率测量。
- `docs/PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md`：当前 live CCF 曾报告本地 `clk_npu` 的 parent 为 `clk_npu_pre_ndft`，再经 `clk_npu_src` 到 NPLL；固定 NB clock provider 中未找到 `npu_pvtpll_out` 对应 provider。不得把该名称直接等同于 `clk_npu_pvtpll` 或 SCMI clock。
- `docs/reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md`：当前 Panther 候选构建显式使用 `RKNPU_NO_DEVFREQ`，因此 devfreq 自动调频路径当前未启用。

因此，13.4 节所述“devfreq/OPP 对 clks[0] 的控制”是驱动源码中 devfreq 启用时的控制关系，不代表当前候选构建正在自动调频。当前仍应区分：
- `clks[0]` 是 SCMI NPU clock，驱动读取/准备该 clock；
- 当前候选没有 devfreq 自动发起 OPP rate change；
- BL31 的 NPU RATE_SET 代码路径已静态确认，但从未在实机主动触发；
- SCMI set_status no-op 不应被当作硬件时钟启停成功的证据。

以上既有测试和反汇编不重复执行。后续重点转为候选 overlay 的最小静态修正与离线构建闭环；频率写操作仍保持禁止。


## 14. overlay CI Run #167 结果与最小修复（2026-12-17）

### 14.1 Run #167 实际执行结果

GitHub Actions Run #167（`50003240816`）使用当时的 workflow 版本执行，结果如下：

- 精确 NB #44 kernel source checkout 成功。
- 使用完整 kernel source tree + 已有 NB headers 的 native Kbuild `prepare` 成功；没有重建完整内核镜像。
- Panther base DTB 编译成功，SHA256：`56512436e5b4edd12534133f7a7464bcf0ea8a9bc1ac4bccd542ab1a56ce1d37`。
- NPU overlay DTBO 编译成功，SHA256：`44b48d965d1f47a33ab564eb7dc6a4c1ba2d4bdc5174714f0a223c940533eea7`。
- overlay 的 `__fixups__` 检查通过。
- job 最终失败原因是 workflow 执行了 `cp "$overlay_dtbo" "$RUNNER_TEMP/rk3566-rknpu.dtbo"`，而 `overlay_dtbo` 本身已指向该目标路径，导致源和目标为同一文件，`cp` 返回 exit code 1。
- 因为该步骤失败，后续 RKNPU module build 被跳过。Artifact upload 仍成功，artifact ID 为 `17092431382`。

因此 Run #167 证明当前 Kbuild prepare、base DTB 编译、DTBO 编译和 fixups 存在性检查均已执行成功；它不是完整 job 通过，也不是 module build 通过。旧 Run #499809 的 host-tool 失败与本次不同，不应混为一谈。

### 14.2 最小 workflow 修复

仅删除重复的 DTBO self-copy 行，没有改动 driver、overlay、内核源码或设备配置。

修复提交：`4c9821391ffd1ac9137cb08276370ae5a4bda620`。

该提交通过现有 workflow 文件 push path 自动触发 Run #168（`50008352723`）。本报告更新时该 run 仍在执行，尚无最终结论。

### 14.3 DTC warnings 的边界

Run #167 的 overlay 编译输出包含若干 `dtc` warnings，包括 fragment 内外部 phandle、`reg_format`、默认 address/size cells 等。DTBO 生成和 `__fixups__` 检查均已成功，因此这些 warning 没有导致本次失败；但当前 workflow 只检查 overlay 本体和 fixups，尚未把 DTBO 应用到精确 NB #44 base DTB 并检查合成后的最终设备树。

因此，不能仅凭当前 DTBO 编译成功就宣称最终 overlay 合成结果已验收。是否增加一次精确 base DTB + DTBO 的离线合成与结果检查，应在 Run #168 先完成当前模块构建关卡后再决定，避免把当前一行脚本故障扩大为额外重构。
