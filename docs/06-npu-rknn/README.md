# NPU 与 RKNN

保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 当前进度（2026-12-15）

- [RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：两次独立进程运行共 4/4 轮同 Context 推理成功；成功条件包含 DRM NULL shim 与 INT8 输入修正。源码审查确认 repeat 原始/修正版仅证据目录不同，历史 UINT8 探针未真正执行推理。
- [RKNPU 任务超时与 soft reset 源码路径审查（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNPU-TIMEOUT-RESET-SOURCE-REVIEW-20261215.md)：审查固定 0.9.8 候选源码的 timeout→abort→soft reset 路径，发现 reset trylock/错误恢复/IOMMU reattach 的静态弱点及 IRQF_SHARED 共享中断进入 invalid-status 分支时的条件性悬空 job 指针风险；尚未证明实机触发。实机模块已确认 version=0.9.8、vermagic 匹配；srcversion=C2AFBB4F27E79FFF3335C28、SHA256=3c6b8b749e4cf34f01d25f8cd2ebc2af863109314b1265d3e3974d0430d45f09，尚无构建产物可证明与审查 commit 一致。下一步优先找历史原始日志并核对构建记录，不重复推理。
- [RKNN Context 销毁与重建 B1 实机验证（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-CONTEXT-REBUILD-B1-20261215.md)：同进程 C1 推理、outputs_release、destroy 后 C2 重新 init 并推理成功；两 Context 均正常销毁。测试使用 DRM NULL shim，单次成功不证明历史 timeout 已修复。
- [RKNN Runtime 初始化、推理提交与复位实机记录（2026-12-14）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：保留早期失败运行的原始历史记录；Runtime 2.3.2 下 rknn_init()=0、rknn_inputs_set()=0；rknn_run()=-1 / failed submit，约 6 秒超时后执行 soft reset。后续 12-15 成功复测见上方新报告，不应再将本报告旧快照当作当前最新状态。
- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](../reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：Linux 6.1.194 / TF SU08G 上模块已成功加载、NPU platform device 已绑定、DRM render node 已注册；当前构建因 RKNPU_NO_DEVFREQ 明确禁用 devfreq。
- [NPU 电源域与本地时钟路径静态审计](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)：记录 SCMI clock、本地 CRU、genpd 和 candidate overlay 的静态关系及未决项。
- [活动 BL31 SCMI NPU callback 审计](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)：记录 BL31 NPU SCMI callback 的源码边界。
- [RK3566 Runtime 缺失与实机推理前置检查（历史快照）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-RUNTIME-PREFLIGHT-20261214.md)：记录 Runtime 安装前的检查状态；其中“未安装/未执行”仅适用于该次较早检查，后续实测以 12-15 新报告为准。

## 当前判定

| 项目 | 状态 |
|---|---|
| RKNPU 内核模块加载 | 已验证 |
| NPU platform driver binding | 已验证 |
| NPU DRM render node | 已验证 |
| IOMMU driver binding | 已验证 |
| RKNN Runtime 2.3.2 初始化 | 已验证 |
| INT8 NHWC 输入设置 | 已验证 |
| 真实模型推理 | 已验证；12-15 两次独立运行共 4/4 轮成功，另完成 B1 两个 Context 各一轮 |
| 同一 Context 连续两轮推理 | 已验证；两次独立进程共 4/4 成功 |
| “第二轮必然失败” | 已被 12-15 结果反证；间歇性故障仍未排除 |
| 长时间/高频稳定性 | 未验证 |
| 历史超时/soft reset 根因与恢复完整性 | 未确定 |
| IOMMU 页表 root 物理地址 | 未测量 |
| DRM warning 与 NPU timeout 因果关系 | 未证明 |
| repeat 原始/修正版及历史 npu_test.c 源码比较 | 已完成初步比较；shim 已确认由 LD_PRELOAD 注入，尚未验证无 shim 行为 |
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

后续顺序：B1 同进程 Context destroy→init 已完成且成功；详见 Context rebuild 报告。下一步先审查 timeout/soft reset 固定源码与历史失败日志，核实实机加载模块身份。跨进程重新初始化（B2）和多轮 Context 循环（C）暂不执行，只有在前述分析后确有必要时再单独评估。未完成证据核对前不重复推理、不切换驱动、不调整 IOMMU/电源/时钟/DTB。未经明确授权，不安装软件、不替换驱动、不修改系统配置。
