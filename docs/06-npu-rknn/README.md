# NPU 与 RKNN

保存 RK3566 NPU 驱动来源、内核适配、设备节点、IOMMU/电源依赖、RKNN runtime 和真实推理验证。基础系统稳定前不将 NPU 作为启动条件。

## 当前进度（2026-12-14）

- [RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录](../reports/2026-12/PANTHER-X2-RKNPU-0.9.8-DRIVER-LOAD-AND-DEVFREQ-STATUS-20261214.md)：Linux 6.1.194 / TF SU08G 上模块已成功加载、NPU platform device 已绑定、DRM render node 已注册；当前构建因 `RKNPU_NO_DEVFREQ` 明确禁用 devfreq。尚未安装 RKNN Runtime，未执行真实推理。
- [NPU 电源域与本地时钟路径静态审计](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)：记录 SCMI clock、本地 CRU、genpd 和 candidate overlay 的静态关系及未决项。
- [活动 BL31 SCMI NPU callback 审计](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)：记录 BL31 NPU SCMI callback 的源码边界。

- [RK3566 Runtime 缺失与实机推理前置检查](../reports/2026-12/PANTHER-X2-RK3566-RKNN-RUNTIME-PREFLIGHT-20261214.md)：本次实机确认 RKNPU 0.9.8 已加载绑定、renderD129 已注册，但系统未发现 RKNN Runtime；实际推理尚未验证。

## 当前判定

| 项目 | 状态 |
|---|---|
| RKNPU 内核模块加载 | 已验证 |
| NPU platform driver binding | 已验证 |
| NPU DRM render node | 已验证 |
| IOMMU driver binding | 已验证 |
| RKNN Runtime 安装与 ABI 匹配 | 未验证 |
| RK3566 模型兼容性 | 未验证 |
| NPU 实际推理 | 未验证 |
| devfreq 动态调频 | 当前构建明确禁用，暂不恢复 |

后续先完成 Runtime/ABI 与模型来源的只读核查，再设计隔离 TF 推理验证；未经明确授权，不在当前设备安装软件、替换驱动、修改 DTB 或改变电源/时钟配置。
