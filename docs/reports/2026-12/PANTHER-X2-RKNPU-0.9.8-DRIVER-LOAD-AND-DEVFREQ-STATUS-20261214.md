# Panther X2 RKNPU 0.9.8 驱动加载与 devfreq 构建边界记录

> **后续状态更新：** 本报告 §7 的“先核对 Runtime、尚未执行推理”是当时的阶段性状态。2026-12-14 后续已使用 RKNN Runtime 2.3.2 实测：rknn_init()=0、rknn_inputs_set()=0、rknn_run()=-1 / failed submit，随后约 6 秒超时并执行 soft reset。详见 [RKNN inference and reset test report](PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)。


日期：2026-12-14

## 1. 本次实机基线

- 设备：Panther X2 / RK3566 / 4 GiB RAM。
- 当前系统：Armbian，Linux `6.1.194-legacy-rockchip64`，`#1 SMP PREEMPT Mon Dec 7 07:46:38 UTC 2026`。
- 当前测试介质：8 GB TF（SU08G）；根分区和启动分区位于 TF。
- eMMC（`/dev/mmcblk0`）未触碰；本次没有重启、写入 DTB、修改内核配置或改变系统服务。
- 驱动模块已按用户此前明确授权安装并执行 `modprobe rknpu`；本报告不代表授权后续安装 Runtime 或改动驱动。

## 2. 驱动包与可复现身份

- GitHub Actions run：[#49214978535](https://github.com/njosd/panther-x2-armbian/actions/runs/49214978535)
- Artifact：`panther-x2-nb-6.1.194-NPU-TF-ETCHER-IMAGE`
- 镜像 xz SHA-256：`4dc6c9e4ba09390f7f22b82732f2d142f5193ee31e82007f97d58616204f4fca`
- Debian package：`/root/panther-npu/panther-x2-rknpu_0.9.8+nb6.1.194-1_arm64.deb`
- package SHA-256：`934fb25eb7c7fabfe882609122bc8bcdad77ecc337e2052fa680ba2d36d60ed7`
- module path：`/lib/modules/6.1.194-legacy-rockchip64/updates/rknpu/rknpu.ko`
- module SHA-256：`3c6b8b749e4cf34f01d25f8cd2ebc2af863109314b1265d3e3974d0430d45f09`
- module version：`0.9.8`；vermagic 与当前运行内核匹配；已进入 depmod 索引。

## 3. 当前驱动绑定状态（实机已验证）

- live DT 中 NPU 节点 `/npu@fde40000` 存在，compatible 包含 `rockchip,rk3568-rknpu` / `rockchip,rknpu`，status 为 okay。
- IOMMU 节点 `/fde4b000.iommu` 状态 okay，已绑定 `rk_iommu`。
- platform device `/sys/bus/platform/devices/fde40000.npu` 存在。
- `modprobe rknpu` 成功，platform device 绑定到 `RKNPU`。
- DRM 注册了 NPU 对应的 `/dev/dri/card1` 与 `/dev/dri/renderD129`；GPU 为独立的 card0/renderD128。
- `/sys/kernel/debug/rknpu/version` 报告驱动版本 `v0.9.8`。
- debugfs 可见 reset、delayms、volt、freq、power、load、version 等节点。

以上证明模块装载、platform probe/driver bind 和 DRM 节点注册路径已经走通；不证明 NPU 物理计算、寄存器访问、IOMMU DMA 或 RKNN inference 已成功。

## 4. 当前空闲状态与 devfreq

实机空闲快照：

| 项目 | 读数 |
|---|---|
| NPU debugfs freq | 594 MHz |
| NPU debugfs volt | 900000 |
| NPU power | off |
| NPU load | 0% |
| NPU delayms | 3000 |
| runtime PM control/status | auto / suspended |
| NPU power domain | off-0 |
| NPU devfreq class device | 不存在 |

空闲时 runtime suspend、power off、load 0% 是当前状态快照，不能据此判驱动失败。

### 4.1 devfreq 缺失是构建选项，不是硬件故障证据

本仓库 CI 固定使用 RKNPU 源码：

- Repository：`w568w/rknpu-module`
- Commit：`a8792fe6b633f90cf2c6808267cac327537ab4cf`

构建应用 `patches/rknpu/0001-disable-devfreq-for-nb-6.1.patch`，其作用为：

1. 从 `rknpu-y` 移除 `src/rknpu_devfreq.o`；
2. 添加编译宏 `RKNPU_NO_DEVFREQ`。

在 `src/include/rknpu_devfreq.h` 中，定义该宏后走 stub 分支：devfreq init 返回 0，lock/unlock/remove 不执行实际 devfreq 操作，runtime suspend/resume 的 devfreq 回调为空操作。因此当前内核没有 NPU devfreq 设备，是 CI 构建配置的直接结果，不是 NPU probe 失败。

该选项禁用的是 devfreq 自动调频路径，不等于移除 RKNPU 主驱动、DRM/GEM、IOMMU、设备时钟批量使能或本地 power on/off 路径。也不能据此推断 generic PM domain 整体失效。

### 4.2 暂不恢复 devfreq

源码中的 devfreq 路径通过 OPP/devfreq 框架配置 `rknpu` regulator，并指定 `scmi_clk` 作为目标时钟；而当前 CCF 观测到的本地 `clk_npu` parent 路径是：

```
npll -> clk_npu_src -> clk_npu_pre_ndft -> clk_npu
```

SCMI clock `clk_scmi_npu` 与本地 CRU `clk_npu` 是不同 clock 对象。当前实机读数分别为约 594 MHz 与 600 MHz，且 SCMI clock prepare/enable count 为 0。本地 NPU clocks 当前 prepare/enable count 也为 0（空闲快照）。

此外，既有 BL31 静态审计记录了 NPU SCMI set_status callback 为 no-op；其 set_rate 路径虽存在源码实现，但尚无实机频率切换证据。故在厘清 SCMI 与本地 CRU 的 rate/parent/power 关系前，不恢复 devfreq，不发送 SCMI RATE_SET/CONFIG_SET，也不切换 clock parent。

## 5. MMIO resource warning 的证据边界

驱动日志出现：

```
can't request region for resource [mem 0xfde40000-0xfde4ffff]
```

RKNPU 源码在 `devm_ioremap_resource()` 返回 `-EBUSY` 时存在回退到 `devm_ioremap()` 的路径；当前未观察到后续 remap failed 错误，且驱动完成绑定和 DRM 注册。因此 fallback 可能成功，但尚不能把它写成 NPU 寄存器读写已验证。仍需真实推理/受控寄存器访问证据确认。

不要据此关闭 IOMMU、改 DTB 或直接操作物理地址。

## 6. 结论分级

### 已验证
- 当前 TF 系统运行 Linux 6.1.194。
- RKNPU 0.9.8 模块与内核 vermagic 匹配，模块安装并成功加载。
- NPU platform device 成功绑定 RKNPU 驱动。
- NPU DRM render node 已注册。
- CI 显式禁用 devfreq，因此当前无 NPU devfreq class device 属于预期构建结果。

### 源码静态确认
- `RKNPU_NO_DEVFREQ` 将 devfreq 接口替换为 stub；主驱动的其余电源/时钟路径仍保留。
- 当前构建不具备 devfreq 自动调频能力。
- devfreq 目标时钟使用 `scmi_clk`，与本地 CCF `clk_npu` 必须区分。

### 尚未验证
- RKNN userspace runtime ABI/版本匹配。
- RKNN model 的 RK3566/NPU target 兼容性。
- NPU 寄存器实际访问、IOMMU DMA、固件交互与真实推理。
- NPU 负载期间电源域、频率、电压及功耗状态。
- 实际推理性能、温度与长期稳定性。

## 7. 下一步（仍为只读准备）

1. 先核对 RKNN Runtime 的 RK3566 ABI/版本来源与该驱动接口的兼容关系。
2. 选择与 RK3566 target 匹配的最小模型和官方/可信样例程序。
3. 先形成独立 TF 测试计划与回滚边界；不在当前系统安装 Runtime、不替换驱动、不应用 overlay。
4. 首次真实推理优先使用固定频率配置；devfreq/动态调频属于后续独立优化，不能作为首次 inference 的前置条件。

## 8. 相关资料

- [RKNPU module source](https://github.com/w568w/rknpu-module)
- [RKNN Toolkit2](https://github.com/airockchip/rknn-toolkit2)
- [本仓库 NB 6.1.194 RKNPU 构建工作流与补丁](../../../../.github/workflows/)
- [NPU power/clock path audit](../PANTHER-X2-NPU-POWER-CLOCK-PATH-AUDIT-2026-12-14.md)
- [Active BL31 SCMI NPU callback audit](../PANTHER-X2-ACTIVE-BL31-SCMI-NPU-CALLBACK-AUDIT-2026-12-14.md)
