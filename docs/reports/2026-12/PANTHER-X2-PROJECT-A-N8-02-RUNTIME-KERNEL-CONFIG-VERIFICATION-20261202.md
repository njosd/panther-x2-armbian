# Panther X2 Project A — N8-02 运行内核配置核验补充

- 日期：2026-12-02
- 对应审查：`PANTHER-X2-PROJECT-A-N8-02-MAC-LOOPBACK-SOURCE-SAFETY-REVIEW-20261202.md`
- 设备：Panther X2 / RK3566
- 核验方式：用户在当前 3E 实机 shell 读取 `uname -a` 与运行内核导出的配置
- 设备改动：无；只读查询

## 1. 实机原始输出

```text
Linux none 6.18.63+ #1 SMP Wed Dec  2 03:24:59 UTC 2026 aarch64 GNU/Linux

CONFIG_STMMAC_ETH=y
CONFIG_DEBUG_FS=y
```

用户查询：
- 优先读取 `/proc/config.gz`；
- 若不存在则读取 `/boot/config-$(uname -r)`；
- 命中输出中没有 `CONFIG_STMMAC_SELFTESTS`，也没有 `CONFIG_STMMAC_ETHTOOL`。

## 2. 对照固定 6.18.63 源码

固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`

已审阅：
- `drivers/net/ethernet/stmicro/stmmac/Kconfig`
  - `STMMAC_SELFTESTS` 是 bool；
  - `depends on INET`；
  - `default n`。
- `drivers/net/ethernet/stmicro/stmmac/Makefile`
  - `stmmac_selftests.o` 仅在 `CONFIG_STMMAC_SELFTESTS` 为真时加入 stmmac 对象。
- `drivers/net/ethernet/stmicro/stmmac/stmmac.h`
  - 仅在 `IS_ENABLED(CONFIG_STMMAC_SELFTESTS)` 时声明真实 selftest 函数；
  - 未启用时使用 stub，`stmmac_selftest_get_count()` 返回 `-EOPNOTSUPP`。
- `drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c`
  - MAC Loopback 自检实现位于该条件编译对象中。

## 3. 结论

**实机已验证：**
- 当前运行内核为 `6.18.63+`，构建时间为 2026-12-02 03:24:59 UTC。
- `CONFIG_STMMAC_ETH=y`，STMMAC 驱动为内建。
- 配置输出未出现 `CONFIG_STMMAC_SELFTESTS`。

**源码规则支持的结论：**
- 由于 `STMMAC_SELFTESTS` 是默认关闭的 bool，且运行内核配置输出没有该符号，当前运行内核可判定为未启用 STMMAC selftests。
- 因此 `stmmac_selftests.o` 不会被编入该内核，内置 MAC Loopback selftest 实现不可用。
- 未启用时 `stmmac_selftest_get_count()` 返回 `-EOPNOTSUPP`。所以本机不存在可供 `ethtool -t` 选择执行的内置 MAC Loopback 单项测试。
- `CONFIG_DEBUG_FS=y` 与 STMMAC selftests 是不同配置项，不能据此推断 loopback selftest 已启用。

## 4. N8-02 方案影响

1. 不运行 `ethtool -t eth0`：当前内核没有编入 STMMAC selftests；它不能作为 N8-02 执行入口。
2. 不尝试 `devmem` 或任意 MMIO 写 `GMAC_CONFIG.LM`。
3. 若要继续 N8-02，需在单独的诊断内核构建中显式启用 `CONFIG_STMMAC_SELFTESTS=y`，或设计受控的单项诊断实现。
4. 由于标准 selftest runner 会遍历完整测试表，单纯打开该配置后运行 `ethtool -t` 仍不符合本项目只执行 MAC Loopback 单项的要求。
5. 推荐后续设计一个只调用 `stmmac_test_mac_loopback()` 的受控入口，具备确定的 LM 清除/恢复路径，并仅在诊断构建中提供；不得将通用任意寄存器写接口加入常驻系统。

## 5. 当前状态

**N8-02：源码审查完成；运行内核配置核验完成；实机 loopback 执行 BLOCKED。**

未执行：
- 未运行 `ethtool -t`；
- 未启用 MAC loopback；
- 未发 loopback 测试帧；
- 未访问或修改 MMIO；
- 未修改当前内核、设备配置、驱动或网络服务；
- 未刷写 TF/eMMC。

下一步：设计并审查“仅 MAC Loopback”诊断内核/入口的最小改动及恢复机制。构建和实机执行须分别授权，不能从本次只读核验推定已获授权。
