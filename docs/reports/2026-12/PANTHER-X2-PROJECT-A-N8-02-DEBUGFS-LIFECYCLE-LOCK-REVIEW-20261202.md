# N8-02 补充审查：debugfs 生命周期与单项入口边界

- 日期：2026-12-02
- 固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9`
- 范围：只读源码审查；未修改代码、未构建、未操作 Panther X2

## 1. 现有 STMMAC debugfs 生命周期

在 `stmmac_main.c` 中：
- `stmmac_init_fs(ndev)` 在 `register_netdev(ndev)` 成功之后调用；
- `stmmac_init_fs()` 内部取得 RTNL，创建 per-netdev 目录和只读文件，然后释放 RTNL；
- `stmmac_dvr_remove()` 先调用 `unregister_netdev(ndev)`，之后调用 `stmmac_exit_fs(ndev)`；
- `stmmac_exit_fs()` 使用 `debugfs_remove_recursive(priv->dbgfs_dir)`；
- 现有 notifier 监听 NETDEV_CHANGENAME 并同步更新 debugfs 目录名称。

因此现有驱动已提供 per-netdev debugfs 创建/移除框架，但这不自动证明新增可写入口安全。新增写 handler 必须考虑打开文件与 remove 并发、设备注销、netdev 生命周期和私有状态有效期。

## 2. RTNL 与驱动锁的审查结论

- debugfs 创建路径在 `stmmac_init_fs()` 中显式取得 RTNL；
- 该事实不能推导 debugfs write handler 自动持有 RTNL；
- 现有 loopback 测试通过 `dev_direct_xmit()` 发送，并注册/注销 packet_type handler；
- 测试 helper 位于 `stmmac_selftests.c` 且为 static，不能从 stmmac_main.c 或外部模块直接调用；
- 在未逐一审查相关函数锁约束前，不得在 debugfs handler 中简单套用 `rtnl_lock()`、`priv->lock` 或其他锁；
- 不能让 write handler 在持有某把锁时等待 RX completion，而 RX/状态回调又需要同一把锁，否则可能形成死锁。

## 3. 设计修正

先前“在 stmmac debugfs 下加入口”的方向保留，但**不再预设入口 handler 应放在 stmmac_main.c，也不预设应持有 RTNL 或 priv->lock**。

推荐代码组织：
1. 单项入口及调用关系尽量放在 `stmmac_selftests.c` 同一编译单元，避免导出 static helper；
2. 为项目诊断构建增加独立 Kconfig 开关，默认关闭；
3. debugfs 文件创建/销毁仍挂接现有 per-netdev debugfs 生命周期；
4. write handler 只做固定命令解析、单次执行互斥和调用单项测试；
5. 在锁审查完成前，不在 handler 中增加猜测性的 RTNL/驱动锁；
6. 入口需对 netdev unregister/remove 建立明确同步关系；debugfs 文件移除本身不能替代对正在运行测试的显式 quiesce/join 设计；
7. 所有执行路径保证调用 LM disable；disable 失败作为恢复失败单独报告。

## 4. 一个重要的恢复语义边界

原有 `stmmac_selftest_run()` 在启用 loopback 后执行数组，最终关闭 loopback；其结构不是完整的异常安全状态机。新单项入口必须把“LM 是否可能已启用”作为状态变量，任何启用之后的普通错误路径都跳到 cleanup。

但是软件无法保证在 kernel panic、CPU hang 或掉电时执行 cleanup。测试文档必须明确：若发生不可恢复故障，需要重启让 MAC/驱动重新初始化，再核对链路与 EEE；不能承诺绝对自动恢复。

## 5. 当前决策

- 现有 per-netdev debugfs 生命周期可作为挂接点，但并未完成可写入口并发安全证明；
- 入口实现应优先留在 `stmmac_selftests.c`，而非把 static helper 导出给外部；
- 暂不编码，不运行完整 ethtool selftest，不写 MMIO；
- 下一步应进一步审查 `dev_direct_xmit()`、`dev_add_pack()/dev_remove_pack()`、RTNL、netdev unregister 的并发语义，再形成具体 patch 设计。
