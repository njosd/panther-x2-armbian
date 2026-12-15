# 阶段性报告索引

测试/调查报告按 YYYY-MM/ 归档。长期有效的技术结论应回写对应主题文档；报告保留当时的环境、证据和结论。

## 2026-12

- [Panther X2 RK3566 RKNN 连续推理复测与 IOMMU/IRQ 观测（2026-12-15）](2026-12/PANTHER-X2-RK3566-RKNN-REPEAT-INFERENCE-AND-IOMMU-TRACE-20261215.md)：重启后同一启动周期内两次独立运行测试程序，每次同一 Context 连续两轮推理均成功，共 4/4 轮；反证“第二轮必然失败”，但不证明故障根因已消失。记录 DRM NULL shim、INT8 输入修正、IOMMU trace/IRQ 的解释边界；下一步先静态比较测试源码，不重复推理、不先换驱动。

- [Panther X2 RK3566 RKNN Runtime 初始化、推理提交与复位观察（2026-12-14）](2026-12/PANTHER-X2-RK3566-RKNN-INFERENCE-AND-RESET-TEST-20261214.md)：归档 12-14 早期失败运行；rknn_init() 与 rknn_inputs_set() 成功，rknn_run() 返回 -1 / failed submit，约 6 秒超时后 soft reset。后续 12-15 成功复测见本索引首条，旧报告保留为历史快照。

- [Panther X2 ZRAM / Swap 运行状态与 Immich 内存规划评估（2026-12-13）](2026-12/PANTHER-X2-ZRAM-SWAP-AND-IMMICH-MEMORY-ASSESSMENT-20261213.md)：记录 4GB RAM 空闲快照、Armbian zram0 Swap / zram1 日志盘 / zram2 预创建状态、lzo-rle、swappiness=100、无磁盘后备 Swap 的只读证据；结论为保留现有配置，待 Immich 实际负载后再评估，不增加 TF Swap 或调整 ZRAM。

### N10 independent kernel-version screening

- [Panther X2 Linux 6.1.169 UART 实机验收（2026-12-09）](2026-12/PANTHER-X2-KERNEL-SCREENING-6.1.169-UART-ACCEPTANCE-20261209.md)：6.1.169+ 从 SU08G TF 启动 Debian 12，RTL8211F 建立 1Gbps/Full 链路并完成 DHCPv4；固定配置、内核 commit、DTS blob 和运行时来源摘要一致。仅验证内建网卡路径；长期稳定性、吞吐、模块加载及 NPU/RKNN 未测试。下一候选为 6.1.170。
