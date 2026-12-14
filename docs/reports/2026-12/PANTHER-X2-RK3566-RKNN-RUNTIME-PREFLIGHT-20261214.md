# Panther X2 RK3566 NPU：Runtime 缺失与实机推理验证前置检查（2026-12-14）

> **后续状态更新：** 本文件记录 Runtime 安装前的历史快照。2026-12-14 后续已在 /opt/panther-npu-test 使用 RKNN Runtime 2.3.2 完成 rknn_init() 与 rknn_inputs_set()，但 rknn_run() 返回 -1 / failed submit，并发生约 6 秒任务超时及 soft reset。后续实机结果见 [RKNN inference and reset test report](PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)。本文件中的“Runtime 未安装/推理尚未执行”仅适用于本次较早检查时点。


## 1. 本次实机检查

设备：Panther X2 / RK3566，TF SU08G 测试系统；运行内核 `6.1.194-legacy-rockchip64`。

| 项目 | 实测结果 | 判定 |
|---|---|---|
| RKNPU 模块 | `rknpu` 已加载，模块版本 `0.9.8`，vermagic 匹配当前内核 | 已验证 |
| 平台驱动 | `fde40000.npu` 绑定到 `/sys/bus/platform/drivers/RKNPU` | 已验证 |
| DRM 节点 | `renderD129` 对应 `/sys/devices/platform/fde40000.npu` | 已验证 |
| IOMMU | 内核日志报告 NPU 加入 IOMMU group 0，并启用 IOMMU mode | 驱动报告已验证 |
| RKNN Runtime 包 | dpkg 查询无结果 | 未安装/未发现 |
| RKNN Runtime 库 | ldconfig 与常见库目录搜索无结果 | 未发现 |
| NPU debugfs | driver v0.9.8；空闲负载 0%，频率 594 MHz，电压 900000，power off | 空闲状态已验证 |
| 实际推理 | 尚未执行 | 未验证 |

设备节点及驱动绑定证明内核驱动完成了 probe/bind 和 DRM 注册，不等价于证明 NPU 寄存器访问、DMA/IOMMU 映射及硬件推理路径全部正常。

## 2. 待关注日志

```
RKNPU fde40000.npu: can't request region for resource [mem 0xfde40000-0xfde4ffff]
[drm] Initialized rknpu 0.9.8 (null) for fde40000.npu on minor 1
```

驱动初始化继续完成，先前源码审计显示驱动在 request region 失败时会尝试 `devm_ioremap()` 回退。当前证据不足以判断该回退后的寄存器访问是否正常。后续应以 Runtime 初始化及最小模型推理结果验证，不应仅凭该警告修改 DTB、关闭 IOMMU 或直接读写物理寄存器。

## 3. Runtime 技术路线

Rockchip 官方 `rknpu2` 项目说明 RK3566/RK3568 属于 RKNPU2 支持平台；部署侧使用 `librknnrt.so`（C/C++ Runtime），Python 部署接口为 RKNN-Toolkit-Lite2。模型应由 RKNN-Toolkit2 转换，不能混用旧版 RKNN-Toolkit（RKNPU1）。

参考：
- https://github.com/rockchip-linux/rknpu2
- https://github.com/rockchip-linux/rknpu2/blob/master/rknn_server_proxy.md
- https://github.com/rockchip-linux/rknn-toolkit2
- https://github.com/rockchip-linux/rknpu2/releases

官方部署说明将 RK356X Linux ARM64 的 Runtime 库放在 `Linux/librknn_api/aarch64/librknnrt.so`。板端 `rknn_server` 主要用于 PC-to-board 连板调试；本机 ARM64 程序直接调用 Runtime API 进行推理时，不应把启动 server 当作先决条件。

现有公开资料显示，RKNPU2 0.8.8 或更新驱动可作为 Runtime 的基础要求；但尚未找到能将本项目自编译的 driver 0.9.8、NB 6.1.194 内核与某个 Runtime 版本明确绑定的官方兼容矩阵。因此，不能仅凭版本号断言任意最新 Runtime 一定兼容。

## 4. 建议验证路径（尚未执行）

1. 在开发机/仓库侧只读检查官方 RKNPU2 release 的 RK356X ARM64 Runtime、头文件、示例和模型版本要求；优先选用固定输入、低内存占用的 RK3566 模型。
2. 固定 Runtime 与模型生成版本，记录文件来源、版本和 SHA256。
3. 经用户明确授权后，在当前 TF 测试系统建立独立测试目录；不替换系统库、不覆盖驱动、不触碰 eMMC、不改 DTB/时钟/电源配置。
4. 使用最小 C API 测试程序先执行 `rknn_init`、查询 SDK/驱动版本、创建输入输出并运行一次推理；同时采集 NPU load/freq/volt/power、dmesg、进程内存及耗时。
5. 若失败，按 Runtime ABI/模型版本、MMIO、IOMMU/DMA、genpd/clock 顺序定位；不要同时变更多个变量。

## 5. 当前结论

- **已验证：** 驱动 0.9.8 已加载并绑定；NPU DRM render node 已注册；驱动报告 IOMMU 已启用。
- **未验证：** Runtime ABI 匹配、NPU MMIO 可用性、DMA/IOMMU 实际映射、RK3566 模型执行及持续负载稳定性。
- **下一步：** 先完成官方 Runtime/模型版本和文件来源核查，再决定是否在 TF 测试系统进行一次隔离推理。当前没有安装 Runtime 或改变设备配置。
