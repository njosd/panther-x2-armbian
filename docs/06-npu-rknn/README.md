# NPU 与 RKNN

保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 当前进度（2026-12-15）

- [RKNN 连续推理复测、源码审查与 Context 重建计划（2026-12-15）](../reports/2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：两次独立进程运行共 4/4 轮成功；源码审查确认修正版相对原 repeat 程序只改证据目录，历史 `npu_test.c` 则因 UINT8 与模型要求 INT8 不匹配，会在推理前退出。下一步先完成其余源码/运行环境核对，再进行同进程 Context destroy/re-init、跨进程重新初始化，最后才考虑多轮 Context 循环；均为计划，尚未执行。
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
| 真实模型推理 | 已验证；12-15 两次独立运行共 4/4 轮成功 |
| 同一 Context 连续两轮推理 | 已验证 |
| “第二轮必然失败” | 已被 12-15 结果反证；间歇性故障仍未排除 |
| 长时间/高频稳定性 | 未验证 |
| 历史超时/soft reset 根因与恢复完整性 | 未确定 |
| IOMMU 页表 root 物理地址 | 未测量 |
| DRM warning 与 NPU timeout 因果关系 | 未证明 |
| repeat 原始/修正版及历史 npu_test.c 源码比较 | 已完成初步比较；shim 注入环境仍待核实 |
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

后续顺序：当前已确认 `npu_repeat.c` 与 `npu_repeat.fixed.c` 的唯一源码差异是证据目录；历史 `npu_test.c` 使用 UINT8，与模型要求 INT8 不符，会在推理前退出。继续核对其余测试源与 shim 的使用边界后，再设计 Context 重建验证：B1 同进程 destroy→init→推理；B2 进程退出后由新进程 init→推理（不是系统重启）；C 多轮 Context 循环。B1/B2/C 均为计划、尚未执行。未完成方案审查前不重复相同推理、不切换驱动、不调整 IOMMU/电源/时钟/DTB。未经明确授权，不安装软件、不替换驱动、不修改系统配置。
