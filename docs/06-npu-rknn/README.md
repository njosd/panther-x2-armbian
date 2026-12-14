# NPU 与 RKNN

保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 当前进度（2026-12-14）

- [RKNN Runtime 初始化、推理提交与复位实机记录](../reports/2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：Runtime 2.3.2 下 rknn_init()=0、rknn_inputs_set()=0；rknn_run()=-1 / failed submit，约 6 秒超时后执行 soft reset。运行时观察到 power on/load 99%，超时现场 IRQ status/raw status 均为 0；复位后 power off/load 0%。首次成功推理是用户报告的历史现象，原始成功日志待补。
- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](../reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：Linux 6.1.194 / TF SU08G 上模块已成功加载、NPU platform device 已绑定、DRM render node 已注册；当前构建因 RKNPU_NO_DEVFREQ 明确禁用 devfreq。
- [NPU 电源域与本地时钟路径静态审计](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)：记录 SCMI clock、本地 CRU、genpd 和 candidate overlay 的静态关系及未决项。
- [活动 BL31 SCMI NPU callback 审计](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)：记录 BL31 NPU SCMI callback 的源码边界。
- [RK3566 Runtime 缺失与实机推理前置检查（历史快照）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-RUNTIME-PREFLIGHT-20261214.md)：记录 Runtime 安装前的检查状态；其中“未安装/未执行”仅适用于该次较早检查，后续实测以本节首条报告为准。

## 当前判定

| 项目 | 状态 |
|---|---|
| RKNPU 内核模块加载 | 已验证 |
| NPU platform driver binding | 已验证 |
| NPU DRM render node | 已验证 |
| IOMMU driver binding | 已验证 |
| RKNN Runtime 2.3.2 可加载并完成 rknn_init | 已验证 |
| 输入设置 | 已验证 |
| rknn_run 任务提交/执行 | 失败：返回 -1 / failed submit |
| 超时及 soft reset 路径 | 已观察；复位完整性与下一次任务恢复仍待确认 |
| 首次成功推理历史 | 用户报告；原始成功输出待补 |
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

后续顺序以实际流程为准：先对应 Runtime 调用、ioctl 提交和驱动日志，再跟踪该次任务的硬件启动、IRQ、超时、复位及下一次提交。不得把静态源码中的潜在竞态直接写成本次故障事实。未经明确授权，不安装其他软件、不替换驱动、不修改 DTB/IOMMU 或改变电源/时钟配置。
