# G6-B D1：补丁、配置、对象编译与完整内核 Image 验证

- 日期：2026-12-01
- 分支：`project-g6-b-tx-diagnostics`
- CI commit：`b8da0918302baf90eb9a025d7dc37084be87b357`
- 固定 Linux 源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 状态：**D1 PATCH APPLY + CONFIG + AFFECTED OBJECT BUILD + FULL IMAGE BUILD PASS**
- 下一步：审查工件并准备 N3；不打包 Etcher，不访问设备

## 1. CI 结果

- GitHub Actions：[run 46625339808](https://github.com/njosd/panther-x2-armbian/actions/runs/46625339808)
- Job：`d1-object-build`
- 结论：`success`
- Artifact：`panther-x2-g6-b-d1-object-build-evidence`
- Artifact ID：`15474558439`
- Artifact ZIP SHA256：`fdaee6c00c78c3a64cec5b2420e4c1183db972caced662b7a115f66e037d145a`
- Artifact expires：2026-12-31

## 2. 固定补丁应用顺序

CI 从固定 commit 检出 Linux 6.18.63，依次应用：

1. G5-A1：`patches/6.18.63/0001..0004`，原样复用；
2. G5-A2：`patches/6.18.63-g5-a2/0001-net-phy-realtek-log-rtl8211f-phycr2-readback.patch`，原样复用；
3. G6-B D1：`patches/6.18.63-g6-b/0001-net-stmmac-guarded-single-mac-loopback.patch`。

所有补丁的 `git apply --check` 与应用步骤通过，`git diff --check` 通过。最终源码变更文件清单严格匹配预期七个文件：

- `drivers/net/ethernet/stmicro/stmmac/dwmac-rk.c`（G5-A1）
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c`
- `drivers/net/ethernet/stmicro/stmmac/hwif.h`
- `drivers/net/ethernet/stmicro/stmmac/stmmac.h`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_main.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c`
- `drivers/net/phy/realtek/realtek_main.c`（G5-A2）

G5-A1/G5-A2 补丁文件没有修改。D1 补丁 SHA256：

`af742e1cacf0088ca48ade2867b02f53fb7a7c458af25e5003ea73973586892c`

## 3. 最终配置验证

配置以冻结 G4-P1 `kernel.config` 为基础，合并 G5-A1 网络 fragment 和独立 D1 fragment：

- 基础配置 SHA256：`c990c913b283a7042a81be12369886e1faa95bbf5b2cc031fd9e1155a4357be2`
- D1 最终配置 SHA256：`67feb8fa4917cd135b402e0a138c7f7e26d8544b0eae9ec8be36122213201204`

`olddefconfig` 后断言通过：

- `CONFIG_INET=y`
- `CONFIG_DEBUG_FS=y`
- `CONFIG_STMMAC_SELFTESTS=y`
- `CONFIG_STMMAC_ETH=y`
- `CONFIG_STMMAC_PLATFORM=y`
- `CONFIG_DWMAC_ROCKCHIP=y`

无关 BT/Wi-Fi 配置继续关闭。相对冻结基线，`CONFIG_INET` 从 unset 改为 y；`CONFIG_DEBUG_FS` 已在基线启用；D1 显式启用 selftests。该配置仅编译测试入口，不会自动执行测试。

## 4. 受影响对象交叉编译

使用 ARM64 交叉工具链，仅编译三个受影响目标对象，全部成功：

| 对象 | SHA256 |
|---|---|
| `dwmac4_core.o` | `17a926b0ff8f5a755290ac74d1c5491f6632c2a890301e2a7194650a5a772259` |
| `stmmac_main.o` | `8d137c6e3891c9953b84ac9b2fa19b797af9d55bc9694bd1b825378ee5184d36` |
| `stmmac_selftests.o` | `f468467ba479b64f9e9db0b9ee6e5811e66bbdee7eae066989730ff2d1cd2a12` |

三个产物均由 `file` 识别为 AArch64 ELF relocatable object，包含 debug_info。构建日志未见编译 warning/error。

## 5. D1 实现范围

当前补丁实现：

- DWMAC4/410/510 增加只读 `get_mac_loopback` callback，读取 GMAC_CONFIG.LM；
- 增加与 setter 对称的 wrapper，缺少 getter 时返回 `-EINVAL`；
- 复用上游 `stmmac_test_mac_loopback()`，只执行单项 MAC loopback，不调用全量 ethtool selftest runner；
- 通过每网卡 debugfs 的 `mac_loopback_once` 手动触发，严格接受单次 `run\n`；
- RTNL → netdev ops lock → runtime-PM get 的受控进入顺序；
- 测试前确认 LM=0，置位后 readback 确认；测试后只清除 LM 并 readback 确认；
- 不自动执行，不修改启动流程，不修改 PHY、DMA reset 或 RGMII delayline。

数据面隔离仍是实机测试前置条件：G6-B RAM-only 环境必须无后台网络服务、无地址/路由等额外流量，并在获准的 trace 窗口确认测试期间只有预期 TX。管理锁本身不等于数据面静默。

## 6. 验证边界（按阶段区分）

对象编译门通过后，D1 完整 ARM64 Image 构建已另行完成（见第 7 节）。当前已验证范围仅限云端源码应用、配置、交叉编译和完整 Image 产物检查。

仍未验证 / 未执行：
- D1 Image 尚未在 Panther X2 上启动；
- 未为 D1 Image 构建或替换 DTB，未封装 D1 Etcher 镜像；
- 未写 SU08G、SN64G 或 eMMC；
- 未访问 Panther X2；
- 未挂载 tracefs/debugfs，未注册运行时探针；
- 未打开/关闭 eth0，未执行 MAC/PHY 环回；
- 未发送任何帧。

因此可标记为 **PATCH APPLY PASS / CONFIG PASS / OBJECT BUILD PASS / FULL IMAGE BUILD PASS**，但不能标记为 Image 实机启动或环回通过。

## 7. 完整 ARM64 Image 构建（PASS）

首轮对象编译通过后，建立并执行独立完整内核构建 workflow：

- Workflow：`.github/workflows/g6-b-d1-full-kernel-build.yml`
- GitHub Actions：[run 46626221696](https://github.com/njosd/panther-x2-armbian/actions/runs/46626221696)
- 结论：`success`
- Artifact：`panther-x2-g6-b-d1-full-kernel-build-evidence`
- Artifact ID：`15476813220`
- Artifact size：234,287,765 bytes
- Artifact ZIP SHA256：`b41f349766ee374217748f02da9ad6dcf6ad8b86e60f60111e1d80ab6911172a`
- Artifact expires：2026-12-31

构建产物：
- 完整 ARM64 `Image`：SHA256 `459eb01b0552dff6d3cd434177d78ebbda93fcc91e7c825618280096b30cb2b7`
- `System.map`：SHA256 `7c258da539d3377ebd2bb4634b4a08db42ee50098926f56f90e5bf1febb70eb1`
- `vmlinux`：已生成并通过 D1 符号检查，随 artifact 保存。
- Image 被识别为 Linux ARM64 boot executable Image，little-endian，4K pages。
- vmlinux 符号检查通过：`stmmac_selftest_debugfs_init`、`stmmac_mac_loopback_write`、`stmmac_test_mac_loopback`、`dwmac4_get_mac_loopback`。
- Image strings 检查通过：包含 `mac_loopback_once` 与 `single MAC loopback test: PASS`。
- 与 G5-A1 baseline Image 比较非字节相同，符合 D1 诊断配置/代码预期。

该 workflow 再次成功应用固定 G5-A1/G5-A2/D1 补丁并断言相同的 D1 最终配置。完整 Image 构建与 D1 符号/字符串验证全部通过。

## 8. 严格未执行项与下一步

本轮仍只在 GitHub Actions 云端构建：

- 未构建或替换 DTB；未封装 Etcher 镜像；
- 未写 SU08G、SN64G 或 eMMC；
- 未访问 Panther X2；
- 未挂载 tracefs/debugfs，未注册探针；
- 未执行 MAC/PHY 环回，未打开/关闭 eth0，未发送任何帧。

当前可标记为 **D1 PATCH APPLY PASS / CONFIG PASS / OBJECT BUILD PASS / FULL IMAGE BUILD PASS**。这不等于内核已在 Panther 上启动，也不等于 MAC loopback 或物理 TX 通过。

下一步：D1 full-kernel artifact 已归档；N3 专用 G6-B PREPARE-ONLY Etcher 工件也已在 [run 46630546461](https://github.com/njosd/panther-x2-armbian/actions/runs/46630546461) 构建成功。等待用户明确授权写入 SU08G；启动后，tracefs 仅读临时挂载/检查/卸载仍须单独取得当次授权。N3 继续 HOLD。
