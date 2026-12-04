# N8-5 首轮构建与源码审查记录

日期：2026-12-04  
分支：`project-a/n8-5-tx-observation-probes`  
审查基线提交：`435de120ae0c7962e50612a6c56e671d9d6e7409`

## 结论

N8-5 首轮被动 TX 观测补丁通过源码位置审查，固定源码版本上构建成功。用户已确认实际 64-byte 测试帧符合匹配条件。当前状态仍为 BUILD-ONLY；尚未进行 Panther X2 实机验证，也未写入 TF/eMMC。

## 固定输入

- Linux 仓库：`unifreq/linux-6.18.y`
- Linux commit：`aee4e352a15d636cbc484f56819c6e59474dfd9f`
- G5-A2 定义 commit：`39d4344a9c94b0150cc8c55179cd37989d8cef77`
- Kernel config SHA256：`aa7edf0ae325669372a0ba2a6eb3e81eb5f1d0ac9c1de8157f73fd97eb014045`
- N8-5 patch：`patches/6.18.63-n8-5/0001-net-stmmac-passive-n85-tx-observation.patch`

## 探针源码审查

| 探针 | 位置 | 审查结果 |
|---|---|---|
| P0 | `stmmac_xmit()` 入口 | 匹配后记录帧内容；不改变分支/返回 |
| P1 | 普通帧 `dma_map_single()` 成功后 | DMA 地址与长度记录；不改变映射 |
| P2_OWN | `stmmac_set_tx_owner()` 之后 | 记录首 descriptor 索引 |
| P3 | `stmmac_tx_clean()` 中 OWN 检查通过且 `dma_rmb()` 之后 | 仅对关联 skb 匹配并记录状态 |

匹配 helper 检查 skb 长度 64、EtherType `0x88b5`、payload 标记 `N85T`、偏移 22–25 的 sequence=1，并使用 `skb_copy_bits()` 读取数据。

源码差异未发现探针修改 skb、descriptor、DMA 参数、队列或发送控制流；没有重试、恢复或补偿逻辑。trace 输出仍有少量运行时开销，不能视为零干扰。

### 适用范围限制

P1 位于普通非 jumbo 帧的线性数据 DMA 映射路径。当前确认的 64-byte 测试帧按该路径使用；若未来更换为 jumbo/TSO/其他发送路径，不能假定 P1 仍会出现。本轮不为此增加探针。

## 构建与产物证据

- Actions run：`47245452707`
- Job：`144747450151`
- Artifact：`panther-x2-n8-5-passive-tx-observation-kernel`
- Artifact ID：`15793393430`
- 外层 ZIP SHA256：`5168dcdea491369bba0c87d7c7c94356d9ad510751a58c033945f9e713c804e3`
- 内层 patch SHA256（从实际 ZIP 提取）：`b2ecf0817c16b4c4dde1b62129860838a03cc41fcf65446bae97de1d26f73902`
- Image SHA256：`f10679f699faad0cb4317b60c7b5781e17d3439d1aa1dd8830bb42a19f90bcca`
- System.map SHA256：`469cac900e9cc07d206748cce638b435090eceb2d0e846ad491c955e6295f3d1`

Artifact 内层 `SHA256SUMS` 校验通过；manifest 标记 `status=BUILD_ONLY`、`hardware_test=not_performed`、`device_write=not_performed`。Artifact 内含 Image、System.map、manifest、校验文件和 patch。

构建配置差异仅涉及 `CONFIG_RUSTC_VERSION` 从 110000 到 110001。当前 workflow 明确将该 host-toolchain 元数据项从配置比较中排除，并对其余配置逐行执行 `cmp`；不是静默接受其他配置变化。

## Workflow 状态

当前使用的 `.github/workflows/n8-5-build.yml` 已成功执行。旧文件 `.github/workflows/build-panther-x2-n8-5-tx-observation.yml` 内容存在重复/拼接异常，且对应旧 run 无 job；本记录不删除或修改它，避免未经审查改变历史入口。后续可单独决定是否归档清理。

## 下一阶段边界

1. N8-5 补丁冻结，不扩充探针。
2. 下一阶段为受控实机验证：先确认使用的 TF 卡确为 8G SU08G，64G SN64G 保持不动。
3. 烧写、启动、替换测试内核之前，仍须取得用户对目标介质及操作的明确授权。
4. 实机只观察同一目标帧的 P0/P1/P2_OWN/P3 记录；不开展 Project B 的旧 GMAC/PHY 测试。
