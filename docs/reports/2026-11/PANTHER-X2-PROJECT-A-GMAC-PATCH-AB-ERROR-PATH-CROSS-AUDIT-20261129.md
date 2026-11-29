# Project A：GMAC Patch A/B 错误路径交叉审计与仓库同步（2026-11-29）

## 1. 本报告定位

本报告记录 Project A 对固定 Linux 6.18.63 源码的只读审计结果，并将 Patch A（资源生命周期/错误清理）与 Patch B（RK3568 GRF 配置事务）合并审查。

- 目标源码仓库：`ophub/linux-6.18.y`
- 固定 commit：`aee4e352a15d636cbc484f56819c6e59474dfd9`
- 主要文件：`drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c`、`drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`、`drivers/net/ethernet/stmicro/stmmac/common.h`、Panther X2 DTS。
- 黄金行为参照：`unifreq/linux-6.1.y` @ `5eb841b59d6ead6e264163785a634e78f0253c8e`（6.1.116）和 @ `4428b96f34a16e9a0beeed1dcb0ae3d4326145fc`（6.1.65）。

本轮只做源码只读核查和设计修订。没有修改 Linux 源码、没有构建、没有运行设备命令、没有启用 GMAC/MDIO/PHY、没有写 TF/eMMC，也没有执行任何硬件 probe。

## 2. 本轮新增的关键结论

### 2.1 GRF 配置事务必须覆盖完整 powerup，而不能在寄存器读回后立即提交

固定源码的 Panther RGMII powerup 顺序为：

1. `gmac_clk_enable(..., true)`；
2. 计算并写入 PHY interface selection；
3. 调用 RK3568 RGMII 配置回调，写 CON0/CON1；
4. `rk_phy_powerup()` 调用 `regulator_enable()`；
5. `pm_runtime_get_sync()`；
6. integrated PHY 回调（Panther 外置 RTL8211F 不走该路径）。

其中步骤 4 可能失败。因此 Patch B 如果在 CON0/CON1 写入及读回通过后立即提交，随后 regulator enable 失败时，Patch A 的 unwind 只能关闭已获取资源，却不能恢复本轮已改动的 GRF。

**修订决定：GRF 事务分为 prepare 与 commit 两段。**

- prepare：读取本轮快照，写入并读回目标字段；成功后只置 `grf_config_pending=true`，不得立即提交。
- commit：只有本轮 powerup 的所有可失败步骤均成功后，才清除 pending 并将本轮配置视为已提交。
- powerup 后续任何步骤失败：先按资源状态机释放本轮已经获取的资源，并对本轮所有“尝试过写入”的 GRF 字段执行恢复及读回验证；不能只回滚已返回成功的写操作，因为 regmap 写返回错误不证明硬件一定没有发生部分副作用。
- 若恢复失败：记录原始 powerup 错误和独立 rollback 错误，将 GRF 状态标记为未知/故障；不得把该次失败报告为“已安全恢复”，也不得自动重试硬件 probe。

GRF 配置成功读回仅表示软件可见寄存器值符合目标，不代表物理 RGMII 波形正确。

### 2.2 suspend/resume 必须纳入幂等资源状态机

固定源码的 `rk_gmac_suspend()` 在非 WoL 情况下调用 powerdown，但始终返回 0；`rk_gmac_resume()` 调用 powerup 后也忽略其返回值并始终返回 0。

修订决定：

- suspend/resume 复用同一组资源所有权标志，不另建一套隐式计数。
- powerup 只能获取尚未持有的资源；重复调用不得重复 enable/PM get。
- powerdown 只能释放当前确实持有的资源；重复调用不得重复 disable/PM put。
- resume 必须传播 powerup 错误，不能无条件返回成功。
- suspend 应传播可报告的清理错误；清理过程仍应尽量释放其余独立资源，并保留未成功释放资源的 ownership 状态。
- `device_may_wakeup(dev)` 为真时继续保留现有 WoL 语义：不执行普通 powerdown，不能错误地将状态标成 OFF。
- committed GRF 配置不在普通 suspend/remove 时恢复为首次 probe 前的历史值。
- 每次 resume 的 GRF prepare 使用“本次 resume 开始前”的字段快照；resume 后续失败时恢复到该快照，而不是恢复首次 probe 前的值。

### 2.3 regulator_disable 失败时不能清除 ownership 标志

当前 `rk_phy_powerdown()` 只记录 `regulator_disable()` 的错误，没有向调用者返回错误，也没有状态记录。

Patch A 应把它改造成有状态清理：

- 仅在 `phy_supply_enabled=true` 时调用 disable；
- disable 成功后清除标志；
- disable 失败保留标志并报告错误，不能假装 rail 引用已经释放；
- 同一次 unwind 仍继续清理 clocks 等其他独立资源；
- 后续重试/移除路径依据状态标志处理，不得盲目再次递减一个已经释放的引用。

这项规则需要在正式实现时按固定内核的 regulator core 错误路径再次逐行核对；本报告不声称已在实机验证。

### 2.4 runtime-PM 引用必须与 regulator/clocks 分别记账

- Rockchip glue 的 `pm_runtime_get_sync()` 发生在 STMMAC core 的 `pm_runtime_set_active()/pm_runtime_enable()` 之前，不能不经时序证明直接替换为 `pm_runtime_resume_and_get()`。
- `pm_runtime_get_sync()` 失败时，runtime-PM usage counter 的处理不能按普通“失败即无引用”推断；需按 API 语义对本次调用的引用执行匹配的 `pm_runtime_put_noidle()`，并记录 ownership。
- STMMAC core 后续自己的 `pm_runtime_get_noresume()` 是另一阶段取得的同一 device usage counter 引用。Patch A 只能释放 glue 自己取得的引用，不能代替 STMMAC core 清理。
- A3 仍按独立的 `pm_ref_acquired` / `pm_enabled_here` 状态处理 core probe 错误路径；remove 只撤销 STMMAC 自己启用的 runtime-PM 状态。

## 3. 资源获取顺序与逆序清理

Panther X2 外置 RTL8211F RGMII 路径的设计顺序：

| 顺序 | 资源/副作用 | 成功后状态 |
|---:|---|---|
| 1 | GMAC bulk clocks 与可选 PHY clock | `clk_enabled` |
| 2 | CON1 interface selection、CON0/CON1 RGMII 字段 | `grf_config_pending` |
| 3 | `vcc_3v3` PHY supply regulator | `phy_supply_enabled` |
| 4 | Rockchip glue runtime-PM 引用 | `runtime_pm_acquired` |
| 5 | integrated PHY powerup | Panther 外置 PHY 不适用 |

完整成功后才 commit GRF。失败时按本轮实际持有的状态逆序 unwind：

1. integrated PHY（仅适用集成 PHY；当前回调类型为 void，不能报告内部失败）；
2. glue runtime-PM 引用；
3. PHY supply regulator；
4. 若 GRF 事务仍 pending，恢复本轮快照；
5. GMAC clocks。

注：资源清理必须“尽力完成全部独立清理”，不能因 regulator disable 失败就跳过 clocks 清理；但未释放成功的资源标志必须保留。若 PM put 的返回值表示 runtime suspend callback 失败，也必须区分“usage counter 已递减”与“设备 runtime suspend 成功”，不能只凭负返回值重复 put。

## 4. 错误路径矩阵

| 失败点 | 预期清理 | 预期最终状态 |
|---|---|---|
| bulk clock prepare/enable 失败 | 由 clock helper 清理已部分启用项 | clocks 未持有；GRF 未触碰 |
| 可选 PHY clock enable 失败 | helper 关闭已启用 bulk clocks | clocks 未持有；GRF 未触碰 |
| interface selection GRF write 失败 | 对已尝试写入字段执行快照恢复/读回；关闭 clocks | 若回滚通过则 GRF 恢复；否则标记未知 |
| CON0 写入或读回失败 | 回滚 CON0 与此前尝试修改的 CON1 字段；关闭 clocks | 事务不提交 |
| CON1 写入或读回失败 | 回滚 CON1、CON0 及 interface selection；关闭 clocks | 事务不提交 |
| PHY supply `regulator_enable` 失败 | 不执行 regulator disable（本次未取得引用）；恢复 pending GRF；关闭 clocks | 不留本次 regulator 引用 |
| glue `pm_runtime_get_sync` 失败 | 对本次 API 取得的 usage 引用做 `put_noidle`；disable regulator；恢复 pending GRF；关闭 clocks | 不遗留本次 PM 引用 |
| integrated PHY 回调 | 当前回调签名为 void，无法从 callback 返回内部失败；若未来改为可失败接口，需加入状态标志与对应 unwind | Panther 外置 RTL8211F 路径不适用 |
| STMMAC core 在 glue init 成功后 probe 失败 | STMMAC 调用 glue exit；A1/A2 必须安全清理；GRF 已 commit，不自动恢复历史值 | 只释放当前仍持有的资源 |
| STMMAC core 在自身 PM get 后失败 | A3 释放 STMMAC 自己的引用/本次启用状态；glue exit 只释放 glue 自己的引用 | 不跨所有权重复 put |
| suspend 时 regulator disable 失败 | 继续关闭 clocks/释放其他独立资源；保留 regulator ownership 标志并返回错误 | 设备为部分关闭状态，不能谎报完全 OFF |
| resume 中任一步失败 | 清理本次 resume 新取得的资源；恢复本次 resume 的 GRF 快照；向 PM core 返回错误 | 保留 resume 前状态；回滚失败则进入 fault |
| remove 时某项清理失败 | 尝试其他清理；记录未释放资源与错误，不访问无效 netdev drvdata | 不得假报全部资源已释放 |

## 5. 状态机要求

正式实现前应至少有明确的资源 ownership 标志，并用互斥保护转换：

- `clk_enabled`：可复用现有字段。
- `phy_supply_enabled`：仅在 regulator enable 成功后置位；disable 成功后清除。
- `runtime_pm_acquired`：只表示 glue 自己取得的 usage 引用。
- `integrated_phy_powered`：仅适用 integrated PHY。
- `grf_config_pending`：表示本次 GRF prepare 已开始、尚未 commit。
- `grf_state_unknown`：表示读回/回滚无法证明恢复，阻止自动重试。
- 状态转换建议受 mutex 保护；不能只依赖多个 bool 在无锁情况下拼出状态。

禁止将“配置值已写入”“regulator 软件状态 enabled”“PM usage count 非零”混为同一状态。它们代表不同资源和不同证据。

## 6. Patch A/B 的函数级修订

### Patch A1 — exit 空 drvdata 风险

`rk_gmac_exit()` 不应在 `dev_get_drvdata(dev)` 尚未设置时解引用 netdev。清理所需的 Rockchip 私有状态应从 `bsp_priv` 获取；不能依赖 STMMAC netdev drvdata。清理应幂等。

### Patch A2 — Rockchip glue 资源状态机

- `gmac_clk_enable()`：复用现有 `clk_enabled`；helper 内部 enable 失败已清理部分 clocks，外层不重复 disable。
- `rk_phy_powerup()`：regulator enable 成功后置位 ownership。
- `rk_phy_powerdown()`：返回/保留 disable 结果和 ownership，不吞掉错误。
- `rk_gmac_powerup()`：每步记录 ownership；失败走统一 unwind；GRF prepare 与 commit 由 B 管理。
- `rk_gmac_powerdown()`：只释放已持有资源；尽力完成独立清理，保留失败资源状态。
- `rk_gmac_init()`：powerup 失败必须自身 unwind，因为 STMMAC core 在 platform init 返回失败时不会再调用 glue exit。
- `rk_gmac_exit()`：只按 bsp_priv 状态幂等清理；不解引用未建立的 netdev drvdata。
- suspend/resume：复用状态机；resume 错误必须返回；保留 WoL 行为。
- remove/devres：成功 remove 既有 devres 次序保持，不作无关重构。

### Patch A3 — STMMAC core runtime-PM 生命周期

- `__stmmac_dvr_probe()` 记录本次 PM ref 是否取得、PM 是否由 STMMAC 本次启用。
- PM get 后的 MDIO/PCS/phylink/devlink/netdev 失败路径只释放 STMMAC 自己取得的引用。
- PM get 前的早期失败路径不得无条件 put。
- 检查 `pm_runtime_set_active()` 返回值。
- 仅当 STMMAC 本次启用 PM 时，remove 才撤销该 enable。
- 保留 remove 中临时 PM get/put 的配平；不与 glue 引用混淆。
- 正式实现前需再次核对 `pm_runtime_set_active()` 错误语义和 enable/put 顺序。

### Patch B — RK3568 专用 GRF 可检查事务

- 不改变其他 Rockchip SoC 既有 `set_to_rgmii(void)` callback ABI；增加 RK3568 专用、可返回错误的接口，统一处理 interface selection 与 RGMII 字段。
- interface selection RGMII 编码为 1，mask 为 CON1 bits [6:4]；与两条黄金基线的目标编码逐位等价。
- Panther RGMII 目标字段：CON0 RX delay [14:8]=0x10、TX delay [6:0]=0x30；CON1 interface [6:4]=001、mode bit7=0、delay enable bits [1:0]=11。
- 低 16 位目标字段值分别为 CON0 0x1030、CON1 0x0013；字段 mask 分别为 0x7F7F、0x00F3。实际写操作必须使用 Rockchip GRF 高 16 位 write-enable mask，不能整寄存器覆盖。
- 每个写操作前保存本次快照；写后读回目标字段；任一 write/readback 失败均尝试恢复所有已尝试修改的字段并再次读回。
- GRF prepare 只有在完整 powerup 成功后才 commit；后续失败必须回滚。
- committed 配置不在普通 suspend/remove 时恢复首次 probe 前的历史值；每次 resume 只使用本轮快照进行失败回滚。
- 回滚失败记录独立错误并置 fault，不得自动继续 probe。

## 7. 尚未关闭的风险与阻断条件

1. **SWITCH_REG1 / vcc_3v3 共享供电仍是首次 GMAC probe 硬阻断。** vcc_3v3 还被 eMMC/IO-domain DTS 引用；实际板级连线、电压、consumer ownership 未证明。Patch A/B 设计完成不解除该阻断。
2. GRF 软件读回未在 Panther 实机验证；不能外推为物理 RGMII 波形。
3. CON0/CON1 字段单一所有权尚未完成实机/完整消费者证明。
4. PHY reset GPIO 的物理连接未知。
5. regulator_disable 失败、runtime-PM put 失败和 rollback failure 的最终恢复策略需要正式实现前按固定源码语义再做一次逐行复核。
6. integrated PHY 回调当前为 void；本板外置 PHY 不走该路径，但通用状态机不能虚构 callback 可返回错误。
7. Patch A/B 仍是设计规格，不是已经写入或构建的补丁，也不是 TX 根因结论。

## 8. 下一步

先完成本报告列出的剩余 API 语义复核，特别是 regulator disable 与 runtime-PM put 的错误返回/计数变化；然后将 Patch A/B 规格拆成可独立审查的实现提交计划。只有明确授权代码修改后才修改源码；只有另行授权后才运行 build-only；硬件 GMAC probe 仍须先解除 SWITCH_REG1 共享供电阻断并获得单独授权。

## 9. 结论等级

- **静态审计确认：** 当前 6.18.63 powerup/suspend/resume 调用顺序；regulator enable 位于 GRF 配置之后；suspend/resume 当前忽略部分错误；RGMII interface selection 目标编码；GRF 高 16 位 write-mask 规则。
- **设计已明确：** A/B ownership 分离、完整 powerup commit 边界、幂等 suspend/resume、按本次事务快照回滚。
- **未验证：** Panther 实机 GRF 读回、回滚结果、PHY 电气状态、真实 TX。
- **仍阻断：** SWITCH_REG1 共享供电所有权/物理供电安全。
- **未执行：** 源码修改、构建、硬件 probe、TF/eMMC 写入。


## 10. API 计数语义复核补充（2026-11-29）

本节按固定 commit 的 `include/linux/pm_runtime.h`、`drivers/base/power/runtime.c` 与 `drivers/regulator/core.c` 继续只读核对，修正“返回错误即可推断资源仍持有”的过度简化。

### 10.1 Runtime PM get/put

- `pm_runtime_get_sync()` 的头文件注释明确：无论返回成功或错误，usage counter 都保持递增。因此 Rockchip glue 若检查其负返回，必须对本次调用执行一次 `pm_runtime_put_noidle()`，不能直接进入不配平的 unwind。
- `pm_runtime_put_sync()` 的头文件注释明确：usage counter 在所有返回情况下均已递减。故调用后必须清除本次引用 ownership 标志，即使 put_sync 返回负值；负值表示 idle/suspend 操作失败，不表示 usage reference 仍在。不得重试 put，否则可能错误递减其他 consumer（例如 STMMAC core）的引用。
- `pm_runtime_set_active()` 通过 `__pm_runtime_set_status()` 实现。它可能因 runtime PM 已启用返回 `-EAGAIN`，也可能因 parent 状态不允许而返回 `-EBUSY`；内部会配对恢复自己的 disable-depth 操作。调用者仍须检查返回值，但不能把该失败误当成额外持久 PM usage reference。
- `pm_runtime_resume_and_get()` 会在 resume 失败时自行 put_noidle，但 Rockchip glue 的当前 init 调用时序早于 STMMAC core 设置 runtime PM active/enabled；是否可替换仍须单独证明，不在本轮改动范围。

### 10.2 Regulator disable 的错误返回不总能反推出 consumer 引用状态

固定 `_regulator_disable()` 路径表明：

- 当本 consumer 的最后一次 enable 要求关闭 regulator，且 `_regulator_do_disable()` 失败时，函数在 `_regulator_handle_consumer_disable()` 之前直接返回；consumer enable_count/use_count 尚未递减。本次引用仍在，不能清除 ownership。
- 但后续路径可能先递减本 consumer 的 enable_count/use_count，再递归 disable 上游 supply；如果上游 disable 失败，顶层 `regulator_disable()` 仍可能返回错误，而本 consumer 的引用已经递减。仅凭返回值保留标志并重试，会有 unbalanced disable 风险。
- Panther 的 `vcc_3v3` 上游为 DTS 中 always-on 的 `vcc3v3_sys`，当前 RK809 SWITCH_REG1 regulator 未见 consumer load/coupling 配置；在已审计的 Panther 拓扑下，典型的末端开关关闭失败发生在 consumer count 递减前。但这不构成对所有 regulator 错误路径的通用保证，也没有实机注入错误验证。

**修订实现要求：** regulator ownership 状态不能只靠 `regulator_disable()` 的返回值进行通用推断。正式补丁应把 Panther 实际 regulator constraints/supply/coupling/load 条件固定纳入实现前检查；对无法确定引用是否已递减的错误路径，禁止盲目重复 disable。若无法从现有 regulator API 可靠区分，应将其作为显式 fault 状态并停止自动重试，而不是伪造“仍持有”或“已释放”。

### 10.3 修订后的状态标记规则

| API 操作 | 返回结果 | usage/consumer 引用事实 | 状态处理 |
|---|---|---|---|
| `pm_runtime_get_sync` | 负值 | 本次 usage counter 仍已增加 | 立即 `put_noidle` 配平 |
| `pm_runtime_put_sync` | 负值 | 本次 usage counter 仍已递减 | 清除本次 ownership；记录 suspend/idle 错误，不重试 put |
| `regulator_disable` | 负值 | 依失败分支而定，可能未递减，也可能已递减 | 不可通用地按返回值保留/清除；需结合固定 regulator 拓扑，未知则 fault/stop |
| `pm_runtime_set_active` | 负值 | 本身不是 usage get；内部 disable-depth 有配对恢复 | 检查并退出 core probe 错误路径，不额外 put 该调用 |

### 10.4 对 Patch A/B 规格的影响

- A2 的 PM 清理规则由“put 失败保留 ownership”修订为“调用 `pm_runtime_put_sync` 后引用已递减，ownership 必须清除；错误另行记录”。
- A2 的 regulator 清理规则保留为受约束实现：针对 Panther SWITCH_REG1/vcc_3v3 拓扑继续核验；禁止仅凭 regulator_disable 负返回盲目二次 disable。
- A3 必须将 `pm_runtime_set_active()` 的失败作为独立错误分支，但不得重复释放 PM usage reference。
- 本轮仍未修改源码、未构建、未访问设备或启动 GMAC。SWITCH_REG1 共享供电仍阻断首次硬件 probe。


## 11. STMMAC suspend/resume 与 glue 状态锁边界（2026-11-29）

继续核对固定 `stmmac_main.c` 的 `stmmac_suspend()` / `stmmac_resume()`：

- suspend 在运行网卡时先锁 `priv->lock`，停止队列/DMA、处理 MAC/PMT、切换 pinctrl，然后释放 `priv->lock`；之后才调用 `priv->plat->suspend()`。
- 若网卡未运行，直接跳到 glue suspend callback。
- resume 顺序相反但并非严格镜像：先调用 glue `plat->resume()`；成功后才恢复 pinctrl、PHY reset、SerDes、phylink 与 MAC/DMA。
- 因此 Rockchip glue 的 suspend/resume callback 执行时，STMMAC 的 `priv->lock` 并未持有。不能把 `priv->lock` 当成 Patch A 状态机的隐含保护锁。
- `rk_gmac_suspend()` / `rk_gmac_resume()` 是 system-sleep glue callback；设备 PM core 负责其系统睡眠阶段的调用编排，但状态机不应依赖“调用永远不会重复”来保证资源计数正确。

**修订要求：** 在 `rk_priv_data` 中为 Patch A 资源状态转换设置独立 mutex，覆盖 powerup/powerdown/suspend/resume/exit 的状态检查和转换。避免在持锁期间调用可能回调到同一 glue 状态机的路径；具体锁粒度需在编码时逐函数确认。STMMAC 的 `priv->lock` 仍只保护 STMMAC netdev/DMA 状态，不能替代 glue ownership lock。

另一个重要时序点：STMMAC suspend 在调用 glue suspend 前，已经可能停止 DMA、关闭 MAC 并切到 pinctrl sleep；如果 glue suspend 随后失败，STMMAC 代码没有在该处直接恢复先前的 netdev/DMA/pinctrl 状态。因此 Patch A 的 suspend 失败处理不能只考虑 regulator/clocks 的局部清理，还必须明确系统 suspend 失败后的设备恢复责任，不能假设上层一定自动调用本设备 resume。此恢复策略须在实现前按 Linux device PM core 的失败回滚语义再核对。

resume 中若 glue powerup 失败，STMMAC 会立即返回该错误，不会继续恢复 pinctrl/PHY reset/MAC/DMA；因此 Patch A 必须将本次 resume 失败保持为明确的 fault/partial state，并提供可审计的回退结果。

**结论等级：** STMMAC callback 顺序、`priv->lock` 释放时点及 resume 错误传播为固定源码静态确认；PM core 对本设备 suspend callback 失败后的具体回滚保证尚未在本报告内完成全链路审计。未访问硬件。


## 12. Linux device-PM suspend abort 与 RK809 SWITCH_REG1 sleep-state（2026-11-29）

### 12.1 GMAC platform suspend 返回错误后，PM core 不会替该设备调用 resume

固定 `drivers/base/power/main.c` 的 `device_suspend()`：

- 执行设备 system-suspend callback。
- 只有 callback 返回 0，才设置 `dev->power.is_suspended = true`。
- callback 返回错误时，设备不被标记为已挂起；后续 `device_resume()` 首先检查 `is_suspended`，为 false 即跳过该设备的 resume callback。
- `dpm_suspend()` 会中止后续 suspend，并对已经成功挂起的设备执行回滚 resume；但失败 callback 对应设备本身不属于“成功挂起后回滚”的对象。
- 这不是 PM core 漏洞，而是 driver callback 的事务责任：失败返回前，callback 必须使本设备回到 callback 进入前可工作的状态，或确保上层 driver core 显式恢复。

### 12.2 STMMAC 在调用 Rockchip glue suspend 前已经改变设备状态

固定 `drivers/net/ethernet/stmicro/stmmac/stmmac_main.c` 的 `stmmac_suspend()`：

- 对运行中的 netdev，先 detach netdev、停止队列与 TX/RX DMA、关闭 SerDes；
- 非 WoL 路径还关闭 MAC 并切换 pinctrl sleep state；
- 然后释放 `priv->lock`，挂起 phylink；
- 最后才调用 `priv->plat->suspend()`，并直接返回 glue callback 的结果。
- 因此若 Rockchip glue suspend 返回错误，STMMAC 没有在该错误分支中恢复 netdev attach、DMA、MAC、pinctrl 或 phylink；PM core 也会跳过该设备的 resume callback。

**实现要求：** Patch A 不能只在 `rk_gmac_suspend()` 内部增加“返回错误”而假设 PM core 会自动恢复。正式实现必须二选一并明确验证：
1. STMMAC core 在 platform suspend callback 失败时提供完整逆向恢复路径（netdev、DMA、MAC、pinctrl、phylink、SerDes/WoL 状态均需配平）；或
2. Rockchip glue suspend 设计为可安全完成/保留资源的非失败路径，遇到可容忍的 powerdown 失败时保留 ownership 和硬件安全状态，记录错误但不把设备交给 PM core 作为 suspend 失败设备。

不得采用“部分 powerdown 后返回负值、等待 PM core 自动 resume”的设计。若错误导致资源 ownership 不确定，则应进入明确 fault 状态并由经过设计的恢复路径处理，不能伪装成普通成功。

### 12.3 SWITCH_REG1 的 regulator-off-in-suspend 是 PMIC sleep policy，不是 consumer disable

固定 Panther DTS：
- RK809 `SWITCH_REG1` 节点名为 `vcc_3v3`；
- 具有 `regulator-state-mem { regulator-off-in-suspend; };`；
- 上游 supply 为 `vcc3v3_sys`。

固定 Linux 6.18 `drivers/regulator/rk808-regulator.c`：
- RK809 SWITCH_REG1 使用 `rk817_switch_ops`；
- ops 包含 `set_suspend_disable = rk817_set_suspend_disable`；
- 该函数通过 `regmap_update_bits()` 清除对应 `RK817_POWER_SLP_EN_REG` sleep-enable bit，配置 PMIC 在 suspend state 下关闭该 switch 输出。
- 这条 sleep-state 配置由 regulator framework 的 regulator device suspend callback 应用；它不等同于对某个 consumer 调用 `regulator_disable()`，不会替 consumer 清除其 enable_count/use_count。
- RK817 SWITCH ops 没有在该 ops 表中提供独立 `.resume` callback；该位属于 PMIC sleep-state 配置机制。实际 PMIC 进入/退出 sleep 时的物理输出行为仍需板级/PMIC 电气证据，不能仅凭软件配置宣称已实测。

### 12.4 eMMC 与 GMAC 的共享 consumer 关系及 suspend 风险边界

固定 Panther DTS 的 `&sdhci` 以 `vmmc-supply = <&vcc_3v3>` 引用同一 regulator；固定 MMC/SDHCI 路径通过 `mmc_regulator_set_ocr()` 在需要供电时 enable/disable vmmc consumer reference。GMAC 则以 `phy-supply = <&vcc_3v3>` 取得另一 consumer handle。

因此需严格区分：
- DTS 共享 regulator provider；
- 各 consumer handle 的 enable_count；
- regulator device 的总 use_count；
- RK809 SWITCH_REG1 硬件 enable bit；
- PMIC sleep-enable bit；
- 板上实际物理 rail 与负载连接。

这些状态不可互相替代。DTS 已证明 eMMC 与 GMAC 指向同一 regulator provider，但不能证明某个时间点 eMMC 一定持有 enable reference，也不能证明 PCB 上的实际供电走线。SWITCH_REG1 在 suspend state 被配置为 off，意味着 PMIC 睡眠策略需要把 eMMC/PHY 等共享负载的掉电可接受性作为整体板级问题评估，不能由 GMAC 单一 consumer 的 powerdown 决策代替。

### 12.5 对 Patch A/B 的修订

- Patch A 的 suspend callback 错误语义列为实现前阻断项；必须设计 callback 失败时的本设备恢复，或明确采用安全的非失败 suspend 策略。
- Patch A 的 regulator ownership 仍以 consumer reference 为单位；PMIC sleep-enable bit 是另一项配置状态，不得与 regulator enable_count 混淆。
- 不得为了 GMAC suspend 试验而修改 `regulator-state-mem`、切换 SWITCH_REG1、触发 eMMC 掉电或进行硬件试验。
- SWITCH_REG1 共享供电硬阻断维持不变。

**结论等级：** PM core 对失败设备跳过 resume、STMMAC suspend 操作顺序、RK817 SWITCH_REG1 sleep-disable 实现和 DTS 的 eMMC/GMAC 共享 regulator 引用均为固定源码静态确认；PMIC 实际 sleep 输出和板级供电走线仍未验证。


## 13. Regulator class PM callback 的阶段与证据边界（2026-11-29）

继续核对固定 `drivers/regulator/core.c`：

- regulator provider 的 regulator class device 使用普通 `.suspend = regulator_suspend` / `.resume = regulator_resume` PM callback，不是 regulator core 自己注册的 late/noirq callback。
- `regulator_suspend()` 根据目标 suspend state 读取约束，并调用 RK809 SWITCH_REG1 的 `set_suspend_disable`，将 sleep-enable bit 清零。
- `regulator_resume()` 只有在 regulator ops 提供 `.resume` 时才调用；RK817 SWITCH ops 当前没有 `.resume` 项，因此 framework callback 不会在 resume 时主动调用 RK817 switch resume 操作。
- 该实现表达的是 PMIC 的 sleep-state 配置；实际何时进入/退出 PMIC sleep state、输出何时关闭/恢复，依赖 PMIC/system 电源时序，不能将 framework suspend callback 执行等同于 rail 当场掉电。

**重要边界：** 本轮没有完成 regulator class device 与 GMAC/eMMC consumer 在 DPM list 中的完整依赖排序证明，也没有证明二者的 suspend callback 先后次序。不能仅凭“regulator 是 supplier”或 DTS supply phandle 就推断具体 DPM 排序；如要判断 PMIC sleep bit 写入与 GMAC/eMMC suspend 的先后关系，必须继续核对 regulator consumer device link 建立路径及实际 DPM ordering 规则。

因此第 12 节结论只证明：RK809 SWITCH_REG1 配置了 sleep-disable policy，且该 policy 与 consumer enable_count/use_count 是不同状态；不证明它在 GMAC/eMMC callback 前还是后生效，也不证明物理 rail 的切断时点。

**结论等级：** regulator class PM callback 类型、RK817 SWITCH ops 缺少 resume callback、sleep bit 配置路径为固定源码确认；DPM 排序、PMIC 物理时序和板级 rail 输出仍 UNKNOWN。


## 14. Regulator consumer device-link flags（2026-11-29）

继续核对固定 `drivers/regulator/core.c` 与 `include/linux/device.h`：

- `_regulator_get_common()` 在建立 consumer handle 时调用 `device_link_add(dev, &rdev->dev, DL_FLAG_STATELESS)`。
- 该链接只带 `DL_FLAG_STATELESS`，没有 `DL_FLAG_PM_RUNTIME`，也没有其它显式 PM-runtime ordering flag。
- 因而不能把 regulator consumer handle 与 regulator class device 之间的这个 link 当作“系统 suspend 时 consumer 必定先于 provider suspend”的证据。
- DTS `*-supply` phandle 本身也不能替代对实际 DPM ordering 的证明。

这进一步确认第 13 节的保留意见：目前没有证据可以断言 RK809 SWITCH_REG1 的 regulator class suspend callback 与 Panther GMAC/eMMC consumer suspend callback 的先后次序。后续若必须回答该顺序，需要追踪设备枚举/父子关系、实际 device links、PM domain/bus 层次及 DPM list 排序；在没有必要的前提下，不扩大为全系统 PM 排序审计。

**结论等级：** regulator core 创建 consumer→regulator link 且 flags 仅为 `DL_FLAG_STATELESS`，为固定源码确认；该 link 不提供 PM_RUNTIME flag。全局 DPM callback 具体先后顺序仍 UNKNOWN。


## 15. Panther vcc_3v3 regulator_disable 分支收敛与 WoL powerdown（2026-11-29）

### 15.1 固定源码下的 regulator_disable 失败点

固定 `drivers/regulator/core.c` 的 `_regulator_disable()`：

1. 若当前 consumer handle 的 `enable_count == 0`，直接返回 `-EIO`，没有递减。
2. 若该 consumer 是最后一个 enable reference，且 regulator 总 `use_count == 1)、约束允许关闭，则先执行 PRE_DISABLE notifier，再调用 provider `.disable`。
3. PRE_DISABLE notifier 阻止或 provider `.disable` 返回错误时，函数立即返回；尚未清零 rdev use_count，也尚未执行 consumer enable_count decrement。
4. provider disable 成功后才清 rdev use_count，再递减 consumer enable_count。
5. consumer count 递减后，DRMS load update 或 coupling voltage balance 可能再返回错误；这类错误会出现在引用已经递减之后。
6. consumer 引用释放后，如果 rdev use_count 为 0 且存在上游 supply，再递归 disable upstream；上游失败也可能使顶层返回错误，但 child consumer 引用已经递减。

因此此前“regulator_disable 负返回不一定能判断引用状态”的通用结论正确，但 Panther 固定拓扑可进一步收敛。

### 15.2 Panther vcc_3v3 的静态拓扑条件

固定 Panther DTS 和 RK809 regulator driver：

- `vcc_3v3` 是 RK809 SWITCH_REG1，provider ops 为 `rk817_switch_ops`，`.disable = regulator_disable_regmap`，`.is_enabled = rk8xx_is_enabled_wmsk_regmap`。
- SWITCH_REG1 上游为 `vcc3v3_sys`；该 fixed regulator 声明 `regulator-always-on` 与 `regulator-boot-on`。
- `vcc_3v3` DTS 未声明 always-on、boot-on、regulator-coupled、regulator-system-load 或 regulator-allow-set-load。
- 已审计的 Panther DTS 未给 vcc_3v3 配置 consumer load；当前已知 consumers 是 GMAC PHY、IO-domain supplies 和 SDHCI vmmc。
- 当前 DTS 未给 vcc_3v3 配置 regulator coupling group。

在上述固定 DTS 条件下，正常 regulator core 使用路径中的 DRMS load-update 与 coupled-voltage-balance 后置失败分支没有已知触发条件；上游 fixed supply 又是 always-on。故对 Panther 当前静态配置，若最后一个 SWITCH_REG1 consumer 的 `regulator_disable()` 因 RK809 regmap disable 写失败而返回负值，失败发生在 consumer count 递减之前，该 consumer 引用应仍保持。

**但此结论有边界：** 它是 DTS + 固定驱动 + regulator core 控制流的静态推导，不是运行时 consumer count 实测；不能排除其他内核 consumer 动态调用 `regulator_set_load()`、外部 notifier 或未来 DTS/驱动修改。正式实现必须保留 fault 记录和禁止盲目二次 disable 的防线，不得把当前拓扑结论推广为通用 regulator API 规则。

### 15.3 对 Patch A regulator 状态机的修订

在 Panther 当前 DTS 不变且没有额外 load/coupling/notifier 的前提下：

- `regulator_disable()` 返回 0：本次 consumer reference 已释放，清除 `phy_supply_enabled`。
- `regulator_disable()` 返回负值：按当前已知拓扑，视为本次引用仍持有；保留 `phy_supply_enabled`，进入 powerdown fault，不能重复 disable，也不能假装电源已关闭。
- 后续若拓扑、consumer load、coupling 或 notifier 条件变化，必须重新审计此映射；不可将其写成不带条件的通用 helper 语义。

### 15.4 WoL 与非 WoL suspend 路径

固定 `dwmac-rk.c`：

- `rk_gmac_suspend()` 在 `device_may_wakeup(dev) == true` 时不调用 `rk_gmac_powerdown()`，保持 PHY supply、clocks、Glue runtime-PM reference 及 integrated PHY 状态，以支持 WoL。
- 非 WoL 路径调用 `rk_gmac_powerdown()`，当前实现无返回值，并依次调用 integrated PHY powerdown、`pm_runtime_put_sync()`、`regulator_disable()`、关闭 clocks；后续操作不依据前一步返回状态决定是否执行。
- `rk_gmac_resume()` 在 WoL 路径不 powerup；非 WoL 路径调用 `rk_gmac_powerup()`，但当前忽略返回值并总返回 0。

**Patch A 要求：**
- WoL 路径不得释放上述资源；状态保持 active/retained，resume 不重复 get/enable。
- 非 WoL powerdown 必须按 ownership 逐项释放；一个资源释放失败时仍尝试清理其他独立资源，但保留失败资源状态并将设备标记为 fault。
- 由于 STMMAC 在调用 glue suspend 前已停止 MAC/DMA，而 PM core 不会对返回错误的设备自动调用 resume，Patch A 不能在资源部分释放后简单返回错误。若 powerdown 失败，必须有可证明的本地恢复事务（重新获取已释放的资源、恢复 GRF pending/commit 状态和电源时序），或设计为不使设备处于不可恢复状态的安全 suspend 策略。
- 当前 callback 签名可返回 int，但现有 `rk_gmac_powerdown()` 为 void；实现需要显式错误收集/恢复结果，不能只加状态标志。
- resume 只有在 powerup 全部成功后才报告成功；失败必须向 STMMAC/PM core 传播，且不能伪装为 active。

**结论等级：** regulator core 错误分支、RK809 SWITCH ops、Panther DTS 静态约束、WoL/non-WoL glue 分支均为固定源码确认；运行时动态 load/notifier 状态和实际电源输出未实测。


## 16. STMMAC runtime-PM 与 Rockchip GMAC clocks 的实际交错（2026-11-29）

本节继续固定 6.18.63 的 `stmmac_platform.c`、`dwmac-rk.c` 与 `runtime.c`，明确 system-sleep 与 runtime-PM 的两层时序。

### 16.1 两组 clock ownership 不可混为一谈

Rockchip glue 的 `gmac_clk_enable()` 管理 `rk_clocks[]`：
- `aclk_mac`
- `pclk_mac`
- `mac_clk_tx`
- `clk_mac_speed`

STMMAC platform runtime-PM 的 `stmmac_bus_clks_config()` 管理 `plat_dat->stmmac_clk` 和 `plat_dat->pclk`。这两组是不同 API handle/consumer；是否存在共同父级由 CRU clock tree 决定，不能因为名称相近就合并 ownership。Panther 当前 RGMII 的 RK bulk clocks 仍由 Rockchip glue 显式开关；runtime-PM callback 负责 STMMAC platform bus clocks。

### 16.2 非 WoL system suspend 的顺序

固定 STMMAC PM ops：
- 普通 system suspend/resume：`stmmac_suspend()` / `stmmac_resume()`。
- noirq system suspend/resume：`stmmac_pltfr_noirq_suspend()` / `stmmac_pltfr_noirq_resume()`。
- runtime suspend/resume：`stmmac_runtime_suspend()` / `stmmac_runtime_resume()`。

非 WoL suspend 的已确认调用链：

1. `stmmac_suspend()` detach netdev、停止 DMA、关闭 MAC、选择 pinctrl sleep、挂起 phylink。
2. 调用 Rockchip `rk_gmac_suspend()`。
3. `rk_gmac_powerdown()` 先 `pm_runtime_put_sync()`，若 usage count 到 0，则触发 STMMAC runtime suspend callback；该 callback 关闭 `plat_dat->stmmac_clk` 和 `plat_dat->pclk`。
4. 随后 Rockchip glue disable PHY supply，并关闭 `rk_clocks[]`。
5. noirq suspend callback 再调用 `pm_runtime_force_suspend()`。若 runtime status 已 suspended，则不再执行 runtime_suspend callback；若未 suspended，则 force suspend 会 disable runtime PM 并执行 callback。
6. resume noirq 的 `pm_runtime_force_resume()` 对已 suspended 且不需要 force-resume 的设备不会主动 runtime-resume，只重新 enable runtime PM。
7. 普通 `stmmac_resume()` 先调用 Rockchip glue resume；`rk_gmac_powerup()` 重新启用 Rockchip clocks、GRF/interface、PHY supply，最后 `pm_runtime_get_sync()` 触发 STMMAC runtime resume，重新 enable platform bus clocks；随后 STMMAC 才恢复 pinctrl、PHY reset、phylink、MAC/DMA。

该顺序说明：Rockchip glue PM 引用与 STMMAC runtime PM 引用虽共享同一 device usage counter，但两者释放/获取时会触发另一层 platform bus-clock callback。Patch A 必须按真实顺序处理，不能只记录 Glue 的 `rk_clocks[]`。

### 16.3 Runtime-PM 错误路径的进一步约束

- `stmmac_runtime_suspend()` 当前忽略 `stmmac_bus_clks_config(false)` 的返回值并返回 0；该 disable 路径中 clock disable API 本身无返回值。
- `stmmac_runtime_resume()` 返回 `stmmac_bus_clks_config(true)` 的结果；若启用 `pclk` 失败，会回滚刚启用的 `stmmac_clk`；若平台 clks_config 存在且失败，也会关闭已启用的两路 platform clocks。
- 当前 Rockchip glue 未给 STMMAC `plat_dat->clks_config` 设置额外回调；Panther 这条 runtime-resume 失败主要来自 platform stmmac_clk/pclk enable。
- `pm_runtime_get_sync()` 的负返回仍增加 usage count；Patch A 必须在失败路径对本次 get 执行 `pm_runtime_put_noidle()`，并记录 runtime-resume 失败。
- 由于 `rk_gmac_powerup()` 的 PM get 位于 regulator enable 之后，runtime-resume 失败时，PHY supply 与 Rockchip clocks 已经取得；必须按 A2 unwind 顺序回滚它们，同时配平 PM usage reference。不能将失败仅记录后继续 STMMAC probe。

### 16.4 suspend callback 失败恢复仍未闭环

如果 `rk_gmac_powerdown()` 中的 regulator disable 失败，当前 Panther 静态拓扑推导 consumer ref 仍持有；但在它之前 Glue PM reference 已 put，platform bus clocks 可能已 runtime-suspend，后续 Rockchip clocks 尚未关闭（按当前顺序）。要恢复设备必须重新建立 runtime PM reference/平台 bus clocks，并处理 STMMAC core 已停止 DMA/MAC、切换 pinctrl、挂起 phylink 的状态；单独恢复 regulator 或 clocks 不足以恢复完整 netdev。

因此第 15 节的“本地恢复事务”必须跨越 STMMAC core 与 Rockchip glue 两层；若不修改 STMMAC suspend error unwind，Patch A 不得在部分 powerdown 后简单返回错误。该问题继续列为 Patch A suspend 实现阻断项。

**结论等级：** PM ops 注册、runtime clock callback、RK bulk clock 名称与调用顺序为固定源码确认；运行时 clock parent 共同引用计数与实际系统 suspend 行为未在 Panther 实机验证。


## 17. STMMAC platform-suspend 失败的 core-side rollback 设计（2026-11-29）

### 17.1 失败发生在 STMMAC core 已完成 quiesce 之后

固定 `stmmac_main.c`：

- 对 running netdev，`stmmac_suspend()` 在调用 `priv->plat->suspend()` 之前已完成：
  1. `netif_device_detach()`
  2. `stmmac_disable_all_queues()`
  3. cancel 各 TX queue hrtimer
  4. 停止 EEE software timer（若启用）
  5. `stmmac_stop_all_dma()`
  6. legacy SerDes power-down
  7. WoL: 配置 PMT + irq_wake；非 WoL: 关闭 MAC + pinctrl sleep
  8. `phylink_suspend()`
  9. `ethtool_mmsv_stop()`
- 然后才调用 platform glue suspend；当前代码直接返回 glue 的错误，没有 core-side rollback。
- 对 netdev 未 running 的情况，core 跳过上述 quiesce，但仍进入 platform glue suspend。

所以 platform callback 错误并非“尚未改动设备状态”；它发生在 STMMAC core 已经进入 suspend 状态之后。

### 17.2 现有 STMMAC resume 是可复用的恢复主体，但不能未经修改直接认定完整

固定 `stmmac_resume()`：

- 首先调用 platform glue resume；失败即返回，不触碰 core resume。
- netdev 未 running 时，platform resume 成功后直接返回。
- running netdev 则清 WoL PMT 或恢复 pinctrl default、reset MDIO PHY；
- 恢复 legacy SerDes；
- 在 RTNL 下执行 `phylink_prepare_resume()`、重置 queue 参数、清理 TX skb/descriptors、`stmmac_hw_setup()`；
- 恢复 timestamp/EST、coalesce、RX mode、queues、DMA IRQ；
- 最后 `phylink_resume()` 和 `netif_device_attach()`。

这条路径已经包含了大部分 suspend 后 core 重建步骤，因此**候选方案**是在 `stmmac_suspend()` 的 platform callback 返回错误时，调用一条共享的 core-resume helper 完成回滚，而不是手写第二套 DMA/MAC/PHY 恢复逻辑。

推荐重构边界：
- 将 `stmmac_resume()` 拆成“platform resume wrapper”与“core resume body”；
- 普通系统 resume：先 platform resume，再 core resume body；
- platform suspend 失败回滚：platform callback 已返回失败，调用 platform resume 尝试把 Glue 恢复到 active，再调用同一 core resume body；
- 对 netdev 未 running，回滚只需调用 platform resume；
- 若 platform resume 或 core resume body 再次失败，记录双重错误并进入明确的 suspended/fault 状态；不得 attach netdev 或声称回滚成功。

### 17.3 回滚不是原状态逐位复原，且存在必须保留的副作用处理

- `stmmac_resume()` 会 reset queue counters、释放残留 TX skb、清理 descriptor 并重新执行硬件 setup；它是重建可运行状态，不是恢复 suspend 前 DMA descriptor 的逐位快照。
- legacy SerDes power-up 可能失败；硬件 setup、timestamp init、EST setup 也可能失败。现有 resume error labels 会停止 DMA/关闭 MAC（适用时）、关闭 SerDes 并返回错误，不会 attach netdev。
- `ethtool_mmsv_stop()` 调用 `timer_shutdown_sync()`；这是 shutdown 语义，不是普通 timer delete。正常 link-up callback `stmmac_mac_link_up()` 会调用 `ethtool_mmsv_link_state_handle(..., true)`，该路径可通过 timer_setup 重新建立 verification timer。回滚方案需验证 link-up callback 是否实际发生；不能只假设调用 phylink_resume 就必定重启 MMSV timer。
- TX queue hrtimer 和 EEE software timer 在 suspend 被取消/删除；恢复时需确认它们是否由正常 queue/link/EEE 状态路径重新启动。当前源码中 resume body 没有对每个 timer 做显式一一恢复，因此 rollback 验证清单必须覆盖这些 timer。
- `phylink_suspend()` / `phylink_resume()` 成对关系必须保持；不能在 RTNL 已持有时再次调用会自行获取 RTNL 的 helper。

### 17.4 WoL 与 interface-down 两种边界

- WoL：core suspend 使用 PMT/irq_wake，Glue suspend 保留 PHY/Glue resources。若 Glue callback 异常，回滚应通过 platform resume + core resume body 清除 PMT 并恢复 phylink；不可误调用非 WoL powerdown。
- interface down：STMMAC core 不停止 DMA、不切 pinctrl、不 suspend phylink；但 Glue suspend 仍会 powerdown（非 WoL）。失败回滚只需恢复 Glue，不应执行 running-netdev 的 core setup。
- platform callback success 后才算设备完成普通 suspend；callback error 时必须同步执行 rollback，不能留给 PM core resume。

### 17.5 Patch A/B 实现要求与状态结果

建议增加显式阶段状态：
- STMMAC core：`core_quiesced`、`phylink_suspended`、`netdev_detached`、`wol_pmt_armed`、`queue_timers_stopped`、`eee_timer_stopped`；
- Rockchip Glue：沿用 A2 的各资源 ownership flags 及 B 的 `grf_config_pending/committed` 状态；
- suspend success：两层状态均进入 suspended/retained（WoL）终态；
- platform suspend failure：先按 Glue 状态机执行 platform resume/recover，再按 STMMAC core helper 恢复 core；
- rollback success：清除本次 suspend phase flags，`stmmac_suspend()` 返回原始 platform error，PM core 不标记设备 suspended，但网卡恢复可运行；
- rollback failure：保留 fault flags 和原始/恢复错误，保持 netdev detached、DMA/MAC 安全关闭；不伪装为普通 suspend 成功，也不盲目重复 get/enable。

**本节的定位：** 这是基于现有 resume 路径形成的候选设计，不是已实现或已验证的 patch。必须进一步审计 timer/EEE/MMSV 恢复和 runtime-PM 状态组合，再冻结实现规格。


## 18. Timer 与 phylink 恢复闭环复核（2026-11-29）

固定 `aee4e352a15d636cbc484f56819c6e59474dfd9`，补核 STMMAC、ethtool MMSV、timer core 与 phylink。

### 18.1 TX queue hrtimer：resume 中会重新初始化

- suspend 对每个 TX queue 调用 `hrtimer_cancel()`。
- `stmmac_resume()` 的 core-resume body 在硬件 setup 成功后调用 `stmmac_init_coalesce()`。
- `stmmac_init_coalesce()` 对每个 TX queue 调用 `hrtimer_setup()`，重新初始化 `txtimer` callback/clock/mode。
- 因此 TX queue hrtimer 不是遗漏恢复项；共享 core-resume body 必须保留该步骤，且只对实际 running-netdev resume 执行。

### 18.2 EEE software timer：可重新 arm，但启动依赖 EEE 路径

- suspend 仅在 `eee_sw_timer_en` 时调用 `timer_delete_sync(&eee_ctrl_timer)`。
- 这不是 shutdown；timer core 允许后续 `mod_timer()` 重新 arm。
- EEE software timer 可由 `stmmac_restart_sw_lpi_timer()` 重新启动；现有触发点包括 `stmmac_mac_enable_tx_lpi()` 和 TX cleanup path。
- `stmmac_resume()` 本身没有无条件重启 EEE timer；恢复依赖 phylink/EEE 重新协商调用 MAC EEE enable 路径，或后续 TX cleanup 触发。
- 因此不能在通用 resume helper 中无条件 mod_timer：必须检查 `eee_sw_timer_en`、EEE 是否仍 enabled/active、link state 与 LPI state，并避免对 hardware-timer mode 启动软件 timer。此项列为条件性恢复核验，不是 timer 不可重启问题。

### 18.3 FPE MMSV timer：重新初始化路径消除了此前判断的永久不可重启结论

对 `net/ethtool/mm.c` 做完整调用链复核后，纠正前一版“shutdown 后无法恢复”的判断：

- `ethtool_mmsv_stop()` 确实调用 `timer_shutdown_sync()`，这会阻止对当前 timer 实例的后续直接 rearm。
- 但 `ethtool_mmsv_verify_timer_arm()` 并非只调用 `mod_timer()`；它在每次 arm 前先调用 `timer_setup(&mmsv->verify_timer, ethtool_mmsv_verify_timer, 0)`，然后才 `mod_timer()`。
- `ethtool_mmsv_apply()` 在 verify enabled、netdev running 时调用上述 arm helper。
- `ethtool_mmsv_link_state_handle(up=true)` 与 `ethtool_mmsv_set_mm()` 在 stop 后进入 apply，因此会经过 timer_setup 再启动 timer。
- 所以，不能将 timer_shutdown_sync 后的“直接 mod_timer 被忽略”推广为“该 MMSV timer 永远无法恢复”。该实现有显式的 timer_setup reinitialization 路径；此前将其定性为固定源码生命周期缺陷，结论撤回。

仍需注意的并发边界：
- `ethtool_mmsv_stop()` 在取得 MMSV spinlock 之前执行 shutdown；link-state handler 和 set_mm 也先 stop，再取得 spinlock 修改状态并 apply。
- 必须结合实际调用上下文确认这些入口之间是否由 RTNL/设备 suspend 流程充分串行化。不能仅凭内部 spinlock 就声称 stop + state update + rearm 是一个原子事务。
- 若后续证明入口可能并发交错，应把“停止 timer、更新状态、按需重新 setup/arm”的顺序纳入同一可证明的序列化协议；不要简单把 shutdown 改成 delete_sync，因为 timer callback rearm race 需要额外门控。
- `ethtool_mmsv_init()` 初始化 MMSV 对象状态和 spinlock，只在对象初始创建时调用；不能在每次 resume 中重复调用，以免重置用户配置和状态。

### 18.4 phylink suspend/resume 与 RTNL 配对



固定 `drivers/net/phy/phylink.c`：

- `phylink_suspend()`、`phylink_prepare_resume()`、`phylink_resume()` 均要求调用者持有 RTNL（`ASSERT_RTNL()`）。
- STMMAC 在调用 `phylink_suspend()` 前显式 `rtnl_lock()`，调用后 unlock；resume 在同一 RTNL 临界区内执行 `phylink_prepare_resume()`、MAC/DMA setup 和 `phylink_resume()`。
- 非 WoL suspend 的 `phylink_suspend()` 调用 `phylink_stop()`；恢复通过 `phylink_resume()` -> `phylink_start()`。
- WoL suspend 设置 `PHYLINK_DISABLE_MAC_WOL` 并保留 link；resume 走 MAC-WoL 分支重新配置 MAC 并重新 resolve，不可误走普通 stop/start。
- platform suspend 失败 rollback 应复用 STMMAC core-resume body，并让该 helper 自己持有唯一 RTNL 区间；调用者不得在已持有 RTNL 时再次进入该 helper。
- 若回滚发生在 phylink_suspend 前，则不得调用 phylink_resume；必须由明确 phase flag 决定是否配对。

### 18.5 对第 17 节候选方案的修订

- TX hrtimer：resume core body 的 `stmmac_init_coalesce()` 已覆盖。
- EEE timer：允许重新 arm，但必须依赖/验证 EEE negotiation state，不可无条件重启。
- MMSV timer：存在独立源码生命周期缺陷，必须先修复 reusable-stop/shutdown API 语义，再把 core rollback 方案视为完整。
- phylink：RTNL 要求与 WoL/non-WoL 分支明确，采用阶段标志避免重复/错配。
- 在 MMSV timer 生命周期冲突得到修复设计并核对 FPE capability 影响前，Patch A/B 总体实施规格不冻结。

**结论等级：** timer shutdown 语义、MMSV 调用链、TX hrtimer setup、EEE timer delete、phylink RTNL/WoL 分支均为固定源码确认；Panther FPE capability 与 EEE runtime 配置未由本轮设备实测确认。

## 19. MMSV timer transition serialization 与 Panther 适用性边界（2026-11-29）

### 19.1 stop/setup/rearm 的入口锁并不相同

固定 6.18.63：

- ethtool netlink `ethnl_set_mm()` 通过 `ethnl_ops_begin()` 后调用 driver `set_mm`；其通用 set transaction 外层持有 RTNL 和 `netdev_lock_ops(dev)`。
- legacy ioctl `dev_ethtool()` 同样在调用 ethtool handler 前持有 RTNL。
- phylink `phylink_resolve()` 在 system_power_efficient_wq 中运行，持有 `pl->phydev_mutex`、PHY lock（若存在）和 `pl->state_mutex`，然后调用 `mac_link_up/down` callback；这条路径不是由 RTNL/netdev_ops lock 自动串行化。
- `stmmac_suspend()`/`stmmac_release()` 另有 stop 调用路径；不能仅凭 ethtool set 的 RTNL 锁推导它们和所有 link callback 的完整互斥关系。
- MMSV 自身 `spinlock_t lock` 保护状态字段及事件处理，但 `ethtool_mmsv_stop()` 在取得该 spinlock 前执行 `timer_shutdown_sync()`；`ethtool_mmsv_set_mm()`、`ethtool_mmsv_link_state_handle()` 也各自先 stop，再 lock/update/apply/unlock。因此 spinlock 并未覆盖整个 stop -> state update -> timer_setup -> mod_timer transaction。

结论：目前不能证明多个调用入口之间具有统一串行化。shutdown 后可由 `timer_setup()` 重初始化的事实已确认，但如果 link callback 与 set_mm/suspend 交错，仍需防止较早的 stop 晚于另一个入口的 reinitialization，或配置状态更新顺序颠倒。

### 19.2 候选修复边界

优先考虑在 `struct ethtool_mmsv` 增加 task-context transition mutex（示意名 `state_lock`），串行化以下完整事务：
- `ethtool_mmsv_set_mm()`：stop/wait callback -> update config -> apply/rearm；
- `ethtool_mmsv_link_state_handle()`：stop/wait callback -> update link-dependent state -> apply/rearm；
- `ethtool_mmsv_stop()`：最终 stop/shutdown；
- 如 suspend 需要可恢复暂停，应将 pause 与 final shutdown 语义分开，且由同一 transition mutex 保护。

要求：
- transition mutex 不能在 timer callback 或 IRQ event handler 中获取；timer callback/event handler 继续只用现有 spinlock。
- `timer_shutdown_sync()` 等待 callback 时，callback 不得反向等待 transition mutex，避免 ABBA/deadlock。
- transition mutex 保护所有 `timer_setup()`/`mod_timer()`/shutdown 入口，保证同一 timer instance 的 lifecycle 操作串行。
- 必须审计锁顺序：phylink state_mutex -> MMSV transition mutex；ethtool RTNL/netdev_ops lock -> MMSV transition mutex；suspend/ndo_stop 调用路径 -> MMSV transition mutex。MMSV transition mutex 持有期间不得再获取 RTNL、phylink state_mutex 或 netdev ops lock。
- 需确认所有调用入口均为可睡眠 task context；IRQ event handler 和 timer callback 不进入该 mutex。
- 对 `timer_shutdown_sync()` 后重用的情况，必须在 transition mutex 内先 shutdown，再由唯一 arm helper `timer_setup()` + `mod_timer()`；不能由多个 helper 各自随意重初始化。

这是候选锁模型，仍需做全调用点和 lockdep 依赖审计后才能编码；不宣称现有实现已证实存在可触发的竞态。

### 19.3 Panther FPE/MMSV 是否实际启用：当前不能从 DTS 判定

固定 Panther DTS 的 `&gmac1` 只描述 RGMII、clocks、PHY supply、reset GPIO、delay 和 PHY handle；没有 FPE enable 属性。STMMAC 的 `stmmac_fpe_supported()` 需要三个条件同时成立：
1. `priv->dma_cap.fpesel`：由 GMAC DMA hardware feature register 探测；
2. `priv->fpe_cfg.reg`：由匹配的 MAC hardware implementation entry 提供；
3. `priv->hw->mac->fpe_map_preemption_class`：对应 MAC ops 提供实现。

`stmmac_fpe_init()` 即使 FPE 不可用也会初始化 MMSV timer state，但 `stmmac_fpe_supported()` 为 false 时 link callback、suspend stop 和 ethtool FPE paths 不会使用它。

因此：
- “Panther 一定启用 FPE/MMSV”——未证实；
- “Panther 一定不启用 FPE/MMSV”——未证实；
- 唯一可靠判定需读取目标 GMAC 的 DMA HW feature decode/runtime capability 与实际 MAC ops match。当前 Project A 前置阶段 GMAC 必须保持 disabled，故不能为了确认 FPE 而提前 probe GMAC。
- 首次 GMAC 获准启动后，FPE capability 应作为只读首轮 runtime snapshot 记录；在该证据到手前，MMSV 修复仍属于通用 STMMAC 健壮性工作，不构成 Panther 首次 TX 验证的已确认阻断项。

### 19.4 本轮状态修订

- 第 18.3 节已纠正：MMSV timer 可通过 `timer_setup()` 重新初始化，不再列为永久不可恢复的生命周期缺陷。
- 当前待办收敛为跨入口 transition serialization 的静态锁审计，以及未来 runtime capability snapshot。
- 不因此扩大为 FPE 功能启用或配置研究；FPE 对 Panther 网络基本 TX 路径不是当前优先变量。

## 20. MMSV 并发交错实例与锁方案收敛（2026-11-29）

### 20.1 已确认的并发入口

固定源码确认：
- `phylink_resolve()` 在 `phydev_mutex`、可选 PHY lock、`state_mutex` 保护下调用 MAC link callbacks；STMMAC 的 `stmmac_mac_link_up/down()` 在该路径调用 `ethtool_mmsv_link_state_handle()`。
- ethtool netlink set 路径在 RTNL + `netdev_lock_ops()` 保护下调用 driver set hook；legacy ioctl 路径也在 RTNL + netdev ops lock 下执行。
- 两类入口锁不同，phylink resolve worker 不自动取得 RTNL/netdev ops lock。
- MMSV `spinlock` 只包围 state/config update 和 `ethtool_mmsv_apply()`；而每个 transition API 都在取得 spinlock 前单独调用 `ethtool_mmsv_stop()`。因此 shutdown 与后续状态更新不是同一临界区。
- `ethtool_mmsv_verify_timer_arm()` 在 MMSV spinlock 持有期间执行 `timer_setup()` + `mod_timer()`；timer callback 也使用同一 spinlock，并在 callback 内部通过 `mod_timer()` rearm。

### 20.2 具体可交错顺序

以下是代码结构允许的并发交错（静态推演，尚无 runtime/lockdep 复现）：

1. 线程 A：link-down handler 调用 `ethtool_mmsv_stop()`，shutdown 返回；
2. 线程 B：ethtool set_mm handler 调用 `ethtool_mmsv_stop()`，shutdown 返回；
3. 线程 B 先取得 MMSV spinlock，更新为启用 verification 的配置，执行 `timer_setup()+mod_timer()`，释放 spinlock；
4. 线程 A 后取得 spinlock，更新 link-down 状态并关闭 pMAC/TX，但不会再次 shutdown timer；
5. 最终状态可能是 link-down，而 verification timer 仍处于 armed 状态。

timer callback 后续会检查 MMSV status；这可能限制实际硬件动作，但不能替代 transition 顺序正确性。该交错足以说明“shutdown 与状态更新/arm”缺少统一串行化；不能据此断言必然造成数据包或链路故障。

### 20.3 phylink stop 对生命周期边界的作用

- `phylink_stop()` 调用 `phylink_run_resolve_and_disable()`。
- 当此前没有 disable bit 时，该 helper 设置 disable bit、queue resolve work 并 `flush_work(&pl->resolve)`。
- 因此普通 ndo_stop 与非-WoL suspend 在 phylink stop 返回后，已有 resolve worker 已被同步排空；随后 STMMAC 才调用 `ethtool_mmsv_stop()`。
- WoL suspend 分支则在 `state_mutex` 下设置 `PHYLINK_DISABLE_MAC_WOL`，并避免主动 link-down，以保留 WoL 链路。
- 这使 ndo_stop/suspend 的最终 stop 边界较明确，但不能解决 ethtool set_mm 与仍运行的 phylink link callback 之间的交错；ethtool 与 link callback 使用不同外层锁。

### 20.4 锁方案收敛及必要约束

候选 `state_lock` transition mutex 仍合理，但要以以下规则实现，而非只给部分 API 加锁：
- `ethtool_mmsv_link_state_handle()`、`ethtool_mmsv_set_mm()`、`ethtool_mmsv_stop()` 都必须持有同一个 transition mutex，覆盖完整的 stop -> state update -> optional timer_setup/rearm。
- transition mutex 获取后调用 `timer_shutdown_sync()`；该函数等待 timer callback 完成。timer callback 只获取现有 MMSV spinlock，不获取 transition mutex，因此不得形成 callback -> mutex 反向等待。
- transition mutex 内再获取 MMSV spinlock；spinlock 释放后再释放 mutex。不得在持有 spinlock 时执行 shutdown_sync。
- 现有 `ethtool_mmsv_event_handle()` 和 timer callback 继续只使用 spinlock，不获取 transition mutex。
- 所有 transition API 的调用上下文须维持 task context；`link_state_handle()` 明确要求 interrupts enabled，`stop()`/set_mm 也来自 task-context ndo/PM/ethtool paths。
- 锁序候选：phylink locks 或 RTNL/netdev ops locks -> MMSV transition mutex -> MMSV spinlock。transition mutex 持有期间禁止反向获取 phylink locks、RTNL 或 netdev ops lock。
- `phylink_stop()` 的 flush_work 发生在调用 MMSV stop 之前；不能把 transition mutex 提前拿到 phylink_stop/flush_work 外层，否则可能让 resolve worker等待该 mutex而形成死锁。
- 需对 `ethtool_mmsv_init()` 初始化 transition mutex；最终销毁仍由 netdev/MMSV 对象生命周期负责，不能在 stop 中销毁 mutex。

该方案仍须在实现前完成全调用者、锁依赖和 lockdep 审计；当前结论是“存在可静态构造的 transition race，建议统一串行化”，不是已证明硬件故障。

### 20.5 本轮结论等级

- **源码确认：** phylink resolve 锁、ethtool RTNL/netdev ops 锁、MMSV spinlock 范围、timer setup/rearm 位置、phylink stop 的 flush_work、STMMAC ndo_stop/suspend 中 MMSV stop 的调用顺序。
- **静态推演：** 20.2 的 link-down 与 set_mm 交错。
- **未验证：** 实机是否启用 FPE/MMSV、竞态是否能在 Panther 目标运行环境实际触发、是否引起可观察的网络影响。
- **建议：** 在通用 STMMAC/MMSV 修复中统一 transition mutex，先做 lockdep/并发验证，再进入 Project A 首次 GMAC 硬件验证。


## 21. MMSV transition 锁依赖闭环与实现接口修订（2026-11-29）

### 21.1 timer callback 不反向获取 transition mutex

固定 `net/ethtool/mm.c`：
- verify timer callback 只获取 `mmsv->lock`，在锁内更新状态、调用 MMSV ops、按需 `mod_timer()`；不获取 task-context transition mutex。
- IRQ event handler 只获取 `mmsv->lock`，不获取 transition mutex。
- 因此 task-context transition 在持有 mutex 时调用 `timer_shutdown_sync()`，等待 callback 结束，不会因 callback 反向等待该 mutex而形成 mutex<->timer callback 死锁。
- callback 通过 STMMAC MMSV ops 执行的操作是寄存器读写；`configure_pmac` 额外获取 `hw->irq_ctrl_lock`。已核对的 DW MAC interrupt-mask RMW 路径也只获取 `irq_ctrl_lock`，未发现持有该锁再进入 MMSV spinlock/transition mutex 的反向路径。该结论限于本轮检查的 STMMAC FPE/IRQ 控制调用路径，不等同全驱动 lockdep 证明。

### 21.2 phylink / ethtool 外层锁与 transition mutex

- phylink resolve 顺序为 `phydev_mutex -> optional phy->lock -> state_mutex -> MAC callback -> MMSV transition`。
- ethtool netlink set 顺序为 RTNL + `netdev_lock_ops()` -> `stmmac_set_mm()` -> MMSV transition。
- transition mutex 内部只执行 timer shutdown、MMSV 状态处理、寄存器 ops 和 MMSV spinlock，不应再获取 RTNL、netdev ops lock、phylink mutex。
- `phylink_stop()` 的 `flush_work(&pl->resolve)` 必须在取得 MMSV transition mutex 之前完成；当前 STMMAC ndo_stop 和 non-WoL suspend 的调用顺序满足这一点。
- suspend 先 `netif_device_detach()`；`ethnl_ops_begin()` 明确检查 `netif_device_present()`，detached 期间 set_mm 返回 `-ENODEV`。因此 ethtool netlink set 不会在 suspend detach 后与最终 MMSV stop 继续并发。legacy ioctl 路径仍需在编码前复核相同的 device-present 拒绝条件。
- `get_mm()` 只取 MMSV spinlock 读取状态，不调用 timer shutdown/arm，不需要 transition mutex；避免给只读查询增加不必要的睡眠锁。

### 21.3 必须采用 locked/unlocked 双层 stop API，避免递归锁

若在 `struct ethtool_mmsv` 增加 transition mutex，不能让 `set_mm()` 和 `link_state_handle()` 持锁后再调用同样会获取 mutex 的公开 `ethtool_mmsv_stop()`。应拆分：
- 内部 `__ethtool_mmsv_stop_locked()`：要求调用者已持有 transition mutex，只负责 `timer_shutdown_sync()`。
- 公开 `ethtool_mmsv_stop()`：获取 transition mutex，调用内部 locked helper，再释放 mutex。
- `ethtool_mmsv_set_mm()` / `ethtool_mmsv_link_state_handle()`：获取 transition mutex，调用内部 locked stop helper，执行状态转换和按需 arm，再释放 mutex。
- `ethtool_mmsv_init()` 初始化 transition mutex；不得在 stop 或 resume 中重新初始化 mutex。
- `get_mm()` 和 IRQ event handler 仍只使用 spinlock。

此接口拆分是防止新增 mutex 后自锁的必要条件，不是可选优化。

### 21.4 callback ops 与 spinlock 嵌套

- MMSV verify timer callback 在持有 `mmsv->lock` 时调用 `send_mpacket` / `configure_tx`；STMMAC 实现只做 MMIO 和状态字段更新。
- link-state / set_mm 路径在持有 `mmsv->lock` 时调用 `configure_pmac`；STMMAC 实现再获取 `hw->irq_ctrl_lock` 做 interrupt-enable register RMW。
- `stmmac_fpe_irq_status()` 读取 clear-on-read FPE status 后进入 MMSV event handler；本路径不先持有 `irq_ctrl_lock`，event handler 只取 `mmsv->lock`。
- 当前检查未发现 `irq_ctrl_lock -> mmsv->lock` 的反向嵌套；仍应在补丁验证阶段用 lockdep 覆盖 FPE event、link transition、ethtool set 三类路径。

### 21.5 锁审计结论与边界

- **已由源码确认：** timer callback/IRQ event 不获取 transition mutex；phylink resolve 与 ethtool set 的外层锁不同；phylink stop flush resolve worker；netlink set 在 device detach 后被拒绝；MMSV ops 的 STMMAC 实现及 irq_ctrl_lock 嵌套方向。
- **候选方案可收敛：** transition mutex + locked/unlocked stop API；mutex 不向 callback/IRQ 暴露；外层锁只向内进入 transition mutex，不反向获取。
- **仍待补丁验证：** legacy ioctl 的 detach 检查、所有 MMSV API 外部调用者、lockdep、KCSAN/并发压力验证，以及硬件 FPE runtime capability。
- **不再把 MMSV timer 列为 Project A 首次 TX 的硬阻断。** 这属于通用 FPE/MMSV 健壮性修复；Panther 是否使用该路径仍未知。


## 22. Patch A/B 初始化与失败清理矩阵（2026-11-29）

本节按固定 Linux 6.18.63 commit `aee4e352a15d636cbc484f56819c6e59474dfd9`，结合 Rockchip glue 与 STMMAC core 调用顺序整理。它是实现规格审计，不是补丁实现或硬件验证。

### 22.1 初始化阶段和失败清理矩阵

| 阶段 / 失败点 | 已取得资源或已发生副作用 | 必须执行的处理 | 明确禁止 |
|---|---|---|---|
| `rk_gmac_check_ops()` | 无 clocks / regulator / PM ref；但当前 default 分支记录错误后仍返回 0 | 修正不支持 interface 的 default 为 `-EINVAL`；直接返回，无 unwind | 不得让未知 interface 继续进入 powerup |
| bulk clocks enable 失败 | clock framework 的 bulk helper 负责其内部部分 enable unwind；`clk_enabled` 尚未置位 | 保留 helper 内部回滚；外层只处理此前已成功取得的状态 | 不得因 flag=false 再次 disable bulk clocks |
| optional `clk_phy` enable 失败 | bulk clocks 已 enable；当前函数内部显式 bulk disable；`clk_enabled` 尚未置位 | 保留内部 rollback；若重构为统一 unwind，必须将内部/外部所有权改成唯一一处 | 不得双重 disable |
| PHY interface selector / clock GRF 写失败 | clocks 已启用；GRF 写可能已触及硬件（不能仅因 regmap 返回错误断言没有副作用） | 在首次写尝试前建立本轮 GRF snapshot/pending；失败时回滚并读回；再释放 clocks | 不得只在写返回 0 后才标记 GRF touched |
| RK3568 RGMII callback | clocks 已启用；当前 callback 返回 void，两个 `regmap_write()` 返回值均未检查；CON0/CON1 可能部分更新 | Patch B 应改为可返回错误的 checked callback；snapshot 覆盖 interface selector + CON0/CON1；任一写/读回失败均恢复并验证 | 不得把 callback 返回 void 当成成功；不得只回滚最后一个寄存器 |
| `regulator_enable(phy)` 失败 | clocks 已启用；GRF 已修改；本次 regulator 引用未成功取得 | A unwind：回滚 GRF pending，再关闭 clocks；regulator flag 保持 false | 不得调用 `regulator_disable()`；不得让 GRF 留在新配置 |
| `pm_runtime_get_sync()` 失败 | clocks、GRF、PHY regulator 已成功取得；PM API **即使返回负错误，usage_count 仍已增加** | 先 `pm_runtime_put_noidle()` 配平本次 get，再按逆序释放 regulator、回滚 GRF、关闭 clocks；错误返回上层 | 不得因返回错误直接不 put；不得用普通 `pm_runtime_put_sync()` 在失败路径触发额外 idle/suspend |
| integrated PHY powerup | Panther 外置 RTL8211F 不进入此分支；其他 SoC callback 当前为 void | 通用实现若要纳入严格状态机，需先把 callback 改为可返回错误或明确其不可失败；成功后置状态位 | 不得假设 void callback 可报告成功/失败；不得在未置位时 powerdown |
| Rockchip glue init 成功 | clocks、GRF transaction、regulator、PM ref、适用时 integrated PHY 均持有；GRF 事务方可 commit | 记录独立所有权状态；STMMAC core 随后执行自己的初始化 | 不得把 STMMAC core PM ref 与 Rockchip glue PM ref 合并 |
| STMMAC core PM get 后 MDIO/PCS/phylink/devlink/netdev 失败 | Glue 全部资源仍由 Rockchip 持有；STMMAC 自己额外 `pm_runtime_get_noresume()` 已增加一份 ref | A3 释放 STMMAC 自己的 ref；外层 `stmmac_dvr_probe()` 调用 plat exit，由 A1/A2 释放 Glue 状态 | Glue exit 不得替 STMMAC 释放其 PM ref；A3 不得 put Glue ref |
| STMMAC core 在 PM get 前失败 | Glue init 已成功并持有自身资源；STMMAC core PM ref 尚未取得 | 外层仍调用 plat exit，A1/A2 释放 Glue 状态；A3 不做 PM put | 不得无条件 put STMMAC PM ref |
| Rockchip `rk_gmac_init()` 本身失败 | 失败发生在 STMMAC core probe 之前；`stmmac_dvr_probe()` 对 init 失败直接返回，不调用 `plat_dat->exit` | `rk_gmac_powerup()` 必须自己完整 unwind；setup 阶段获取的 devm 资源由 devres 管理 | 不得依赖 `rk_gmac_exit()` 收尾 |
| 正常 remove | STMMAC remove 自己临时 get；unregister_netdev 释放 open 时持有的 core ref；Glue ref 仍存在 | core 临时 ref 按现有 get/put_noidle 配平；plat exit 只释放 Glue flags；devres 最终释放托管资源 | 不得无条件释放未持有的 regulator/PM/clocks；不得在 remove 无条件恢复历史 GRF 快照 |

### 22.2 Runtime-PM 引用必须分成三类

固定 6.18.63 API 头文件明确：
- `pm_runtime_get_sync()` 在所有返回情况下都会增加 usage counter，包括返回错误；
- `pm_runtime_resume_and_get()` 只在 resume 成功后保留 usage counter，失败会通过 `pm_runtime_put_noidle()` 配平；
- `pm_runtime_put_sync()` 无论返回结果都会减少 usage counter。

因此补丁应分别记录：
1. **Rockchip glue ref**：在 `rk_gmac_powerup()` 中取得，只有 A2 可释放；
2. **STMMAC probe ref**：`__stmmac_dvr_probe()` 的 `pm_runtime_get_noresume()` 取得，只有 A3 错误路径或成功路径对应 put 可释放；
3. **STMMAC netdev-open ref**：`stmmac_open()` 用 `pm_runtime_resume_and_get()` 取得，open 错误/close 路径自行配平；
4. **remove 临时 ref**：`stmmac_dvr_remove()` 自己取得，remove 内部配平。

特别重要：Rockchip glue `init` 发生在 STMMAC core 执行 `pm_runtime_set_active()` / `pm_runtime_enable()` 之前。不能只因现代 API 更整洁就把 glue 的 `pm_runtime_get_sync()` 机械替换为 `pm_runtime_resume_and_get()`；必须先明确该早期调用时 runtime PM disabled 的预期语义及后续 core enable 时 usage-count 所有权。若保留 get_sync 并检查错误，负返回必须先 put_noidle，再 unwind。

### 22.3 A2 资源状态机的唯一所有权规则

建议每个资源只由一处状态字段表示并由一处清理函数释放：
- `clk_enabled`：继续使用现有字段；gmac_clk_enable 内部失败回滚后保持 false。
- `grf_config_pending`：Patch B 创建 snapshot、执行写入和读回；只有 A 确认后续 regulator/PM/integrated-PHY 阶段全部成功才 commit；失败由 A 请求 B rollback。
- `phy_supply_enabled`：仅 regulator_enable 成功后置 true；disable 成功后清 false。
- `runtime_pm_acquired`：get_sync 调用确实增加 ref；若返回错误，立即 put_noidle 并清 false；成功则由 powerdown 释放。
- `integrated_phy_powered`：只有 callback 有可靠成功语义后才可设置。
- powerup 只能从 all-off 状态进入；中途失败按实际置位 flags 逆序 unwind；powerdown 幂等；suspend 重复调用不得重复 put/disable；resume 失败必须向上返回且保持 all-off/部分状态已正确 unwind。

不能让 `rk_phy_powerup()` 自己关闭 clocks、同时再让外层 A2 unwind 关闭一次。建议将局部 helper 改成只报告本步骤结果，所有跨资源 unwind 统一在一个状态机入口完成。

### 22.4 仍然存在的独立硬阻断与实现前置条件

- SWITCH_REG1 / `vcc_3v3` 是共享供电，当前没有证明 GMAC 可安全 enable/disable；首次硬件 probe 继续 BLOCKED。
- RK3568 GRF RGMII callback 当前 void 且忽略 regmap_write 错误；Patch B checked callback + snapshot/rollback/verify 是实现前置条件。
- `rk_gmac_resume()` 当前忽略 `rk_gmac_powerup()` 返回值并始终返回 0；必须修正错误传播。
- `rk_gmac_exit()` 当前通过 `dev_get_drvdata()` 解引用 netdev，早期 probe 失败时可能无 drvdata；A1 必须改为只依赖 `bsp_priv`。
- `rk_gmac_powerdown()` 当前无条件 integrated-PHY powerdown、PM put、regulator disable、clock disable；必须改为基于成功取得状态的幂等清理。
- `rk_gmac_check_ops()` 对未知 interface 当前 default 记录错误但最终返回 0；修正为 `-EINVAL`。
- STMMAC core PM get 后失败标签没有释放自身 PM ref；A3 必须只回收 core 自己的 ref。
- `stmmac_dvr_remove()` 当前无条件 `pm_runtime_disable()`，与 probe “仅在 disabled 时 enable”不对称；A3 需记录是否由 STMMAC 本次启用，remove 只撤销本次 enable。
- A/B 代码实现、构建和 lockdep 测试均尚未执行；本节不代表补丁已存在或问题已在硬件复现。


## 23. Patch A/B 与两条黄金基线固定 commit 交叉审计（2026-11-29）

### 23.1 固定源码身份

本节只比较以下不可变 commit，不使用分支 HEAD：

| 版本 | 仓库 @ commit | 文件 | Git blob SHA |
|---|---|---|---|
| 6.1.65 | `unifreq/linux-6.1.y @ 4428b96f34a16e9a0beeed1dcb0ae3d4326145fc` | `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c` | `514f1ac0dea2d49cd4f581a48db2b02160187d0a` |
| 6.1.116 | `unifreq/linux-6.1.y @ 5eb841b59d6ead6e264163785a634e78f0253c8e` | 同上 | `514f1ac0dea2d49cd4f581a48db2b02160187d0a` |
| 6.18.63 | `ophub/linux-6.18.y @ aee4e352a15d636cbc484f56819c6e59474dfd9` | 同上 | `c4db919ec1640a5e83b449d415545f635e4b1340` |

两条黄金基线的 `dwmac-rk.c` blob SHA 完全相同，因此对 Rockchip glue 的同一函数不能人为归纳出 6.1.65 与 6.1.116 之间的差异。STMMAC core 文件则分别为：6.1.65 `0ee5132aec7e2238c241c86af0c16f87e694cfcf`、6.1.116 `b42383fbcff86b11dd0b09ea0e1981c714625d80`、6.18.63 `d96ab66401ba90535c18674ac69e0c248ac14249`。

### 23.2 Patch A1：exit drvdata 生命周期

**结论：属于 6.18 新引入的 glue/core 生命周期组合风险，不是黄金版本共同存在的同一实现缺陷。**

- 6.1.65/6.1.116 的 Rockchip probe 在调用 `stmmac_dvr_probe()` 前显式执行 `rk_gmac_powerup()`；若 STMMAC probe 失败，外层 `err_gmac_powerdown` 负责回收。remove 则先调用 `stmmac_dvr_remove()`，再由 Rockchip remove 执行 powerdown。黄金实现没有 6.18 这一组 `plat_dat->init/exit` callback。
- 6.18.63 将 `rk_gmac_init()` / `rk_gmac_exit()` 注册为 platform callbacks。STMMAC wrapper 先调用 init，再进入 `__stmmac_dvr_probe()`；若后者失败，wrapper 会调用 exit。
- `__stmmac_dvr_probe()` 中 `dev_set_drvdata(device, priv->dev)` 并非函数入口第一步；ethernet allocation、部分 MSI 初始化等早期步骤可能先失败。此时 wrapper 仍调用 `rk_gmac_exit()`，而现有 exit 立即对 `dev_get_drvdata(dev)` 结果执行 `netdev_priv()`，存在空 drvdata 解引用窗口。

**Patch A1 保留：** exit 的资源回收只依赖传入的 `bsp_priv` 和其自身有效状态；不得要求 netdev 已经分配或 drvdata 已建立。此修复不改变成功 probe 的硬件上电顺序。

### 23.3 Patch A2：Rockchip glue 获取/清理与黄金历史问题

**结论：A2 仍有必要；其中部分风险是黄金版本已有问题，6.18 对 regulator enable 错误传播已有局部改善。**

- 三版本 Panther RGMII 路径的主要资源顺序一致：GMAC clocks → GRF/interface 配置 → PHY supply regulator → glue `pm_runtime_get_sync()` → 可选 integrated PHY。6.18 新增/重构了通用 interface selection 步骤，但没有改变 regulator 与 glue PM get 的先后关系。
- 6.1.65/6.1.116 的 `rk_gmac_phy_power_on()` 在 `regulator_enable()` 或 `regulator_disable()` 失败时只记录日志，最终仍返回 0。这是两条黄金基线共同继承的错误传播缺陷。
- 6.18 将其拆为 `rk_phy_powerup()` / `rk_phy_powerdown()`；powerup 已返回 `regulator_enable()` 的错误，是相对黄金版本的改善。但 powerdown 仍为 void，仍不保存 disable 错误对应的 ownership 事实。
- 三版本均未将 glue `pm_runtime_get_sync()` 的返回值纳入完整资源状态机；三版本 powerdown 也都执行无条件 PM put、regulator disable 和 clock disable。6.18 不是这些问题的唯一引入者。
- 三版本均需注意 `pm_runtime_get_sync()` 负返回时 usage counter 仍已递增；按 §10/§22 的 API 语义，本次调用必须用 `pm_runtime_put_noidle()` 配平。不得把错误返回解释为“没有取得引用”。
- 6.18 `rk_gmac_init()` 失败时，STMMAC wrapper 直接返回且不调用 exit，因此 powerup 自身必须 unwind；不能依赖 A1 exit 兜底。

**Patch A2 保留并收窄：** 只增加真实资源 ownership 与幂等 unwind，不改变三版本共有的正常资源顺序。明确区分 6.18 已改善的 regulator-enable 错误传播与尚未解决的 regulator-disable、PM 引用及部分失败清理。regulator-disable 的 consumer 引用状态继续遵循 §10.2：不能仅凭负返回盲目保留或重复 disable。

### 23.4 Patch A3：STMMAC core PM 账本

**结论：A3 所针对的核心错误清理弱点在两条黄金基线中已经存在，不能标记为 6.18 新回归；6.18 的 glue init/exit 包装使所有权边界更需要显式化。**

- 三版本 STMMAC probe 都在 MDIO/PHY 等后续阶段之前调用 `pm_runtime_get_noresume()`、`pm_runtime_set_active()`，且均未检查 `pm_runtime_set_active()` 返回值。
- 三版本的 probe 失败标签都没有显式释放 STMMAC 自己的 probe PM usage reference，也没有用“本次是否 enable”的状态保护后续 PM disable。该 core-side 清理缺口属于黄金版本已有历史问题。
- 三版本的 glue PM 引用与 STMMAC core PM 引用是两份独立 usage reference；netdev open 与 remove 临时引用又各自独立。A3 不得让 glue exit 代替 core 释放其 probe ref。
- 6.18 wrapper 在 core probe 失败后调用 platform exit；这只应回收 Rockchip glue 自己的引用。不能借 A1/A2 的 exit 清理顺便 put STMMAC core ref。

**Patch A3 保留，但标注为历史 core 生命周期修复：** 记录 STMMAC 本次取得的 probe ref 与本次 enable 状态；失败路径只释放本次 core ref；remove 只撤销本次由 STMMAC 启用的 PM 状态。保持 glue、core probe、netdev-open、remove 临时四类引用分账。此修复不应改动 Panther 的正常 glue 上电顺序。

### 23.5 Patch B：GRF 事务与黄金寄存器行为

**结论：需要事务化，但必须把 6.18 新增的通用 interface-selection 写入合并进 RK3568 专用事务，避免破坏黄金版本的寄存器写入顺序。**

- 黄金版本 RK3568 callback 顺序是 CON0（RX/TX delay）先写，CON1（RGMII interface selection + delay enable）后写；两次 `regmap_write()` 都不检查返回值，callback 为 void。
- 6.18 的 RK3568 callback 仍为 void，仍忽略 CON0/CON1 写入错误；同时通用 `rk_gmac_powerup()` 新增了 interface-selection 写入，随后再调用 callback 写 CON0、CON1。Panther 对应的 interface-selection 字段与 callback 的 mode/delay-enable 字段互补，最终目标字段可保持等价，但写入被拆分为额外的中间步骤，时序不再等同于黄金版本的“CON0 后 CON1”。
- 若只给原 callback 增加读回，而保留通用 interface-selection 的先行写入，仍无法保证失败时对完整 CON1 目标字段作原子式恢复，也无法完整保留黄金版本顺序。
- 因此 RK3568 专用 checked callback 应一次性负责 interface selection 与 RGMII mode/delay-enable 字段；对该 RK3568 路径避免重复执行通用 interface-selection 写入。事务写入顺序保持 CON0 先、CON1 后；每项均使用 GRF 高 16 位 write-enable mask，并对目标字段读回。
- 任一字段写入尝试后失败（包括 regmap 返回错误）都要恢复本轮快照并读回验证；prepare 成功后仍保持 pending，直到 A2 的 regulator、glue PM 与适用的 integrated-PHY 阶段全部成功才 commit。后续失败必须 rollback 本轮快照。
- 目标寄存器值与字段 mask 继续采用 §6 已冻结的 Panther RGMII 值；不得因事务化改变 delay 参数、接口编码或正常启动后的最终字段值。

### 23.6 分类结论与实施约束

| 项目 | 归类 | Patch 决定 |
|---|---|---|
| A1 exit 在 netdev drvdata 尚未建立时解引用 | 6.18 新生命周期组合风险 | 保留，改为 bsp_priv-only 幂等 exit |
| A2 regulator enable 错误被吞 | 黄金版本历史缺陷；6.18 已局部修复 | 不重复修复已改善部分，补齐状态所有权 |
| A2 regulator disable / glue PM 无状态清理 | 黄金与 6.18 均存在 | 保留，按 API 引用语义精确处理 |
| A3 STMMAC probe PM get/set-active 失败清理不足 | 黄金版本已有 core 历史缺陷，6.18 仍存在 | 保留，但标注为跨版本 core 修复 |
| B GRF write 无检查/无读回/无回滚 | 黄金与 6.18 均存在 | 保留；RK3568 专用事务同时保持黄金寄存器最终值与写入顺序 |
| 6.18 通用 interface-selection 先行写入 | 6.18 新实现变化 | 纳入 RK3568 专用事务，避免重复/拆分写入 |

本节证据为固定 commit 的源码静态读取；没有执行编译、运行时故障注入、锁验证或硬件访问。SWITCH_REG1 / `vcc_3v3` 共享供电仍是首次 GMAC probe 的独立硬阻断。Patch A/B 仍为设计规格，未形成可运行补丁，也没有 TX 根因结论。


## 24. Patch A/B 最终实现前置条件审计：regulator、PM status 与 GRF 并发（2026-11-29）

### 24.1 A2 regulator-disable：当前 Panther 静态拓扑结论已收敛，不重复扩大

结合 §15 的固定源码和 DTS 审计，本项不再需要泛化重做：
- vcc_3v3 对应 RK809 SWITCH_REG1，upstream 为 always-on fixed vcc3v3_sys；当前 DTS 未声明 regulator-coupled、consumer load、system load 或 load-adjust 约束。
- 在当前固定拓扑与没有额外动态 load/notifier 的前提下，最后 consumer 的 RK809 SWITCH_REG1 provider disable 写入失败发生在 consumer enable_count 递减之前；可条件性保留 phy_supply_enabled，进入 powerdown fault，禁止自动二次 disable。
- 这仍不是 runtime consumer count 或真实 rail 的测量；任何 DTS、consumer、notifier、regulator driver 变化都要求重新审计。
- eMMC、IO-domain 与 GMAC 共享该 regulator provider；不能把 GMAC 自身 consumer reference 的状态等同于物理 rail 可关闭。SWITCH_REG1 共享供电仍阻断首次 GMAC probe。

因此 A2 的 regulator 处理已有足够的条件性静态实现依据，但不解除板级供电安全阻断，也不授权硬件 probe。

### 24.2 A3：pm_runtime_set_active() 失败路径的精确 PM 账本

固定 6.18.63 STMMAC probe 顺序为：
1. pm_runtime_get_noresume(device)：增加 STMMAC core 本次 probe usage reference；不会执行 runtime resume。
2. pm_runtime_set_active(device)：尝试将 runtime status 标记为 active；本身不取得 usage reference。
3. 若当前尚未启用，再调用 pm_runtime_enable(device)。
4. 随后才进入 MDIO/PCS/phylink/devlink/netdev 等初始化。

实现要求：
- pm_runtime_set_active() 返回负值时必须立即进入 core probe error unwind，不得继续注册 MDIO/PHY，也不得假定 runtime status 已变为 active。
- 该失败不代表 get_noresume() 的 usage reference 自动消失；A3 必须只对步骤 1 本次取得的 core ref 做一次 pm_runtime_put_noidle()，然后清除对应 ownership。
- 因为步骤 3 尚未执行，不能在该失败分支无条件调用 pm_runtime_disable()；也不能清理 Rockchip glue 的 PM ref。
- 若步骤 3 成功后后续 probe 失败，则只撤销本次由 STMMAC core enable 的 runtime-PM 状态，并配平 core 自己的 usage ref；不得假定 pm_runtime_disable() 可替代 usage ref put。
- pm_runtime_set_active() 的内部 disable-depth 保护按 API 自身配对；调用者不能再额外 enable/disable 一次去“修复”该内部临时状态。

A3 结论：失败路径可以在不触碰 Glue ownership 的情况下明确配平；实现时需要独立记录 core_pm_ref_acquired 与 core_pm_enabled_here，并让每个错误标签按实际已完成阶段清理。当前仅为源码设计审计，尚未修改 core。

### 24.3 B：regmap 单操作锁不等于 GRF 多寄存器事务锁

固定 6.18.63 drivers/base/regmap/regmap.c 的 regmap_read() 与 regmap_write()：
- 每次单独 read/write 都调用该 regmap 实例的 lock，完成一次底层访问后立即 unlock。
- 因此单次读或写不会与同一 regmap 上的另一单次访问同时进入底层操作。
- 但 CON0 snapshot、CON1 snapshot、CON0 write、CON1 write、readback、rollback 是多次独立 API 调用；regmap 不会自动把这些调用合并成一个不可交错事务。

这产生一个此前 Patch B 规格尚未显式写出的边界：
- Patch A 在 rk_priv_data 内增加的 transition mutex，只能串行化本驱动自己的 powerup/powerdown/suspend/resume/exit。
- 它不能阻止其他 syscon/GRF consumer 在两次 regmap 调用之间写入同一 GRF 寄存器。
- 若其他 writer 在 snapshot 后、rollback 前修改了同一字段，Patch B 按旧 snapshot 回滚可能覆盖对方的新值；“有 snapshot + 有 readback”本身不构成跨 consumer 原子性。
- 不应尝试从驱动外部手动持有 regmap 内部 mutex；该内部锁不是此多调用事务的公开所有权接口，也不能解决未知外部 writer 的事务协调。

### 24.4 GRF 字段所有权审计结果与 B 的准入门槛

固定 DT 与 driver 已确认：
- Panther X2 的 &gmac1 继承 RK3568 SoC DWMAC 节点的 rockchip,grf = <&grf>，Rockchip glue 通过 syscon 获取共享 GRF regmap。
- 固定 6.18.63 dwmac-rk.c 中 RK3568 GMAC1 使用 GRF offsets 0x0388（CON0）和 0x038c（CON1）；字段目标与 write-mask 规则见 §6/§23。
- 对上述两个 GMAC1 专用 offset 的代码搜索没有发现额外匹配结果，但该搜索不是完整、可证明无写入者的全仓库数据流证明；不能据此宣称 GRF 字段已获单一软件 writer 所有权。
- rockchip_grf_init() 通过同一 syscon regmap 写入 SoC GRF 初始化表；本轮没有证明其初始化表是否触及 GMAC1 CON0/CON1，也没有完成所有可能 syscon consumer 的全量写入者清单。

因此 Patch B 进入编码前必须满足以下至少一种条件：
1. 完成固定源码全树审计，证明 GMAC1 CON0/CON1 的目标字段只有本 Rockchip GMAC glue writer，并确认 GRF init table、pinctrl/其他 syscon consumer 不会写相同字段；或
2. 若存在其他 writer，先设计可协调的共享所有权/锁协议，使其覆盖所有写入者；仅给 GMAC glue 增加私有 mutex 不够。

在满足上述条件前，B 的 snapshot/rollback 只能称为“本驱动内部失败恢复”，不能称为对共享 GRF 的原子事务。若无法证明字段独占或建立全局协调机制，应将 rollback 降级为 best-effort，并在发现外部字段变化时进入 fault，禁止用旧快照无条件覆盖。

### 24.5 最终前置条件状态

| 项目 | 本轮结论 | 实施准入 |
|---|---|---|
| A2 regulator-disable | 当前 Panther 固定拓扑可作有条件静态判断；动态 notifier/load 未测 | 可进入实现设计，必须保留 fault 防线 |
| A3 set_active 失败 | core ref 与 PM enable 状态可分开配平 | 可进入独立实现设计 |
| B regmap 单次访问 | 每次 read/write 单独锁定 | 不能据此宣称多寄存器事务原子 |
| B 外部 writer 排除 | 当前未完成全树单一 writer 证明 | 暂缓冻结 B 的原子 rollback 规格 |
| SWITCH_REG1 板级共享供电 | 物理负载和 consumer 时序仍未知 | 首次硬件 GMAC probe 继续 BLOCKED |

本节仅为固定 commit 源码与仓库既有 DTS/驱动研究的只读审计。未修改内核源码、未构建、未访问 Panther X2、未操作 TF/eMMC，也未进行硬件 probe。


## 25. GMAC1 IOMUX route 与 CON0/CON1 地址空间交叉核对（2026-11-29）

### 25.1 0x0300 的寄存器身份

按 RK3568 TRM Part 1（GRF_IOFUNC_SEL0 寄存器表）：
- SYS_GRF base = 0xFDC60000；
- offset 0x0300 = GRF_IOFUNC_SEL0；
- bit 8 = gmac1_iomux_sel；
- bit 8 = 0 选择 GMAC1 M0，bit 8 = 1 选择 GMAC1 M1；
- bit 24 是 bit 8 对应的高 16 位 write-enable mask。

Linux RK3568 pinctrl 的 `rk3568_mux_route_data` 也将 GMAC1 M0/M1 路由映射到 offset 0x0300、bit 8：
- GPIO3_PB1 / GMAC1 M0：bit 8 写 0；
- GPIO4_PA7 / GMAC1 M1：bit 8 写 1。
相关上游 pinctrl route 修正说明 RK3568 的多路 IOMUX 选择由 PMU_GRF_SOC_CON4 与 GRF_IOFUNC_SEL0-5 配置；该选择不是 GMAC1 CON0/CON1 内的控制字段。

### 25.2 与 Panther X2 当前配置的关系

仓库既有 Panther X2 DTS/运行时证据已记录当前 GMAC1 使用 M0 pinctrl groups；既有实机 pinmux 记录也确认 RX/TX 与 clkinout 对应 M0。故当前板级预期 route 为：
- GRF_IOFUNC_SEL0 bit 8 = 0（GMAC1 M0）；
- 对应 write-enable bit 24；
- M0 引脚组由 GPIO3 bank 承载。

该结论与 6.18.63 Rockchip glue 使用的 GMAC1 CON0/CON1 配置属于不同层次：route 选择物理引脚组；CON0/CON1 配置 MAC 侧 RGMII delay、delay enable 和 interface mode。

### 25.3 地址与字段重叠结论

| 寄存器 | SYS_GRF offset | 目标字段 | 对应高字写使能 |
|---|---:|---|---|
| GRF_IOFUNC_SEL0 | 0x0300 | bit 8：GMAC1 M0/M1 route | bit 24 |
| GRF_MAC1_CON0 | 0x0388 | RX delay [14:8]、TX delay [6:0] | 对应字段高 16 位 mask |
| GRF_MAC1_CON1 | 0x038c | interface [6:4]、mode bit 7、delay enable [1:0] | 对应字段高 16 位 mask |

0x0300、0x0388、0x038c 是三个不同的寄存器地址；GMAC1 route bit 8 不与 CON0/CON1 的字段地址重叠。pinctrl 对 0x0300 bit 8 的写入，不会因寄存器地址或 write-mask 字段而直接覆盖 0x0388/0x038c。

因此：
- Patch B 的 CON0/CON1 snapshot、write、readback、rollback 不应把 0x0300 route 字段误纳入同一寄存器事务；
- route 字段由 pinctrl 路径负责，Patch B 不应重复写入或改变当前 M0 选择；
- 这项发现缩小了此前 §24.4 的 writer 审计范围，但不替代对 CON0/CON1 全部潜在 writer（包括 GRF init table 与其他 syscon consumer）的固定源码全树审计；
- 也不证明 Linux 接管前的 SPL/U-Boot 没有短暂写过 route 字段；历史 U-Boot 与 Linux pinctrl handoff 仍须按既有证据边界处理。

### 25.4 状态与后续边界

- **已由 TRM/上游 pinctrl 定义确认：** 0x0300 是 GRF_IOFUNC_SEL0；GMAC1 route 在 bit 8；M0/M1 分别对应 0/1。
- **仓库已有证据支持：** Panther X2 当前使用 GMAC1 M0 pinctrl groups，实机 pinmux 曾确认 M0。
- **静态地址分析结论：** 0x0300 与 GMAC1 CON0/CON1 不存在地址或字段重叠；无需将 route 写入并入 Patch B。
- **仍未验证：** 本轮没有读取 Panther 实机 0x0300 当前值；也没有进行 SPL/U-Boot 到 Linux 的瞬时寄存器跟踪。
- **不改变原阻断：** Patch B 的 CON0/CON1 writer ownership 全树审计仍未完成；SWITCH_REG1 / vcc_3v3 共享供电仍阻断首次 GMAC 硬件 probe。

参考：
- RK3568 TRM Part 1, GRF_IOFUNC_SEL0, SYS_GRF offset 0x0300：https://opensource.rock-chips.com/images/2/26/Rockchip_RK3568_TRM_Part1_V1.3-20220930P.PDF
- Linux pinctrl RK3568 route table / route 修正说明：https://lore.kernel.org/linux-rockchip/20230110084636.1141740-1-jonas@kwiboo.se/
- 仓库既有报告：`PANTHER-X2-RGMII-TX-PINCTRL-STATIC-AUDIT-AND-VALIDATION-PLAN-20261119.md`、`PANTHER-X2-G0-3-IODOMAIN-SUPPLIER-AND-GMAC1-VCCIO5-MAPPING-20261126.md`、`PANTHER-X2-BOOT-MEDIA-AND-SOFTWARE-INVENTORY-20261117.md`。

本节为文档与固定资料的静态交叉核对；未修改 Linux 源码、未构建、未访问 Panther X2、未操作 TF/eMMC，也未启用 GMAC/MDIO/PHY。


## 26. 固定 6.18.63 的 GRF init / pinctrl / GMAC writer 定向审计（2026-11-29）

固定源码端点：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`。

### 26.1 `rockchip_grf_init()` 不构成 GMAC1 CON0/CON1 writer

检查 `drivers/soc/rockchip/grf.c`：
- RK3566 唯一匹配项是 compatible `rockchip,rk3566-pipe-grf`，其默认表只写 PIPE GRF offset `0x0104`，用于 USB3OTG0 port/clock/disable 配置。
- 该函数通过匹配节点自身的 syscon regmap 写入，不是对所有 Rockchip GRF 实例统一写同一组 offset。
- 该文件没有 RK3566 SYS_GRF 的 GMAC 默认表，也没有对 SYS_GRF `0x0388/0x038c` 的写入。

因此，按固定 RK3566 DT compatible 与该 init table，`rockchip_grf_init()` 不会触及 Panther GMAC1 的 SYS_GRF CON0/CON1。此前 §24.4 将 GRF init table 列为尚待确认项，现可从“未知 writer”清单中移除；此结论仅针对该函数和固定版本，不代表任意其他 syscon consumer 已全部排除。

### 26.2 pinctrl route writer 的范围明确且不重叠

检查 `drivers/pinctrl/pinctrl-rockchip.c`：
- `rk3568_mux_route_data` 将 GMAC1 M0/M1 路由分别定义为 SYS_GRF offset `0x0300` bit 8 = 0/1，hiword write-enable 对应 bit 24。
- `rockchip_set_mux()` 对 `ROCKCHIP_ROUTE_GRF` 选择 `info->regmap_base`，然后只对 route 表给出的 `route_reg` 执行 `regmap_write()`；本项是 `0x0300`，不是 `0x0388/0x038c`。
- 普通 pin IOMUX 写入随后使用 pin bank 的 iomux regmap/offset；同样不构成对 GMAC1 CON0/CON1 的写入。

因此 pinctrl 确实是共享 SYS_GRF regmap 的 writer，但其 GMAC1 route 写入目标明确为 `0x0300`，与 Patch B 的两个目标寄存器不同。Patch B 不应接管或回滚 route bit。

### 26.3 GMAC glue 的目标寄存器写入路径

检查 `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c`：
- RK3568 GMAC1 offsets 明确定义为 CON0 `0x0388`、CON1 `0x038c`。
- GMAC1 RGMII callback 写 CON0 delay 字段，再写 CON1 RGMII mode 与 TX/RX delay enable。
- RMII/SGMII callback 也可能写 CON1，但它们属于同一 Rockchip GMAC glue 的接口模式路径。
- 这些 regmap_write 均通过该设备的 `bsp_priv->grf` 执行。

在本轮已逐段检查的 grf.c、pinctrl-rockchip.c 与 dwmac-rk.c 中，没有发现 pinctrl 或 Rockchip GRF init 对 `0x0388/0x038c` 的交叉写入。

### 26.4 Patch B writer ownership 状态修订

| writer / 路径 | 共享 SYS_GRF regmap | 实际目标 | 是否与 B 目标字段重叠 |
|---|---|---|---|
| RK3566 `rockchip_grf_init()` | 使用其匹配的 PIPE-GRF syscon | PIPE GRF 0x0104 | 否；不是 SYS_GRF GMAC writer |
| RK3568 pinctrl GMAC route | 是 | 0x0300 bit 8 | 否 |
| pinctrl GPIO3 IOMUX/pinconf | 使用 IOC/GRF 对应 regmap | pin bank IOMUX / pull / drive 等 offset | 当前审计未发现 0x0388/0x038c 写入 |
| RK3568 Rockchip GMAC glue | 是 | 0x0388 / 0x038c | 是；预期配置 writer |

**阶段结论：** 原先“GRF init table 是否触及 CON0/CON1”这一具体疑点已解决；pinctrl route 也已证明写入不同 offset。当前三份核心驱动文件的定向审计支持“GMAC glue 是已识别的 CON0/CON1 配置 writer”。但这还不是对固定内核完整源码树所有 syscon/regmap 写入调用的机器化全量证明，故 Patch B 的跨 consumer 原子 rollback 仍不能宣称获得全局独占保证。

下一项只做收敛性检查：在固定源码树范围内搜索所有 `syscon_node_to_regmap` / `syscon_regmap_lookup_by_phandle` 使用者及其可达写入路径，重点核对是否有任意通用 SYS_GRF consumer 能写到 `0x0388/0x038c`。若无法可靠完成全树数据流证明，则 Patch B 规格采用保守方案：rollback 前重新读回目标字段；若字段不等于本事务写入值，判定发生外部修改，禁止用旧 snapshot 覆盖，进入 GRF fault 状态。该检查不能代替真正的共享锁，但可避免明显的 stale-snapshot clobber。

本节为固定源码只读审计；未修改内核源码、未构建、未访问 Panther X2、未操作 TF/eMMC，也未进行 GMAC/MDIO/PHY probe。
