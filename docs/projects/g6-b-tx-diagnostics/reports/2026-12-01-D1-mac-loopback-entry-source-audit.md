# G6-B D1：6.18 STMMAC 单项 MAC loopback 入口源码审计

- 日期：2026-12-01
- 固定源码：`ophub/linux-6.18.y@aee4e352a15d636cbc484f56819c6e59474dfd9f`
- 目标运行基线：Panther X2 G6-B，Linux 6.18.63+
- 状态：第一轮调用链与清理语义审计完成；尚未实现补丁、构建诊断内核或执行实机环回
- 范围：只审计上游 STMMAC 单项 MAC loopback 及其调用/清理路径；不涉及 PHY loopback、reset、delayline、MMIO 外部访问

## 1. PREPARE-ONLY 工具包构建状态（已验证）

GitHub Actions workflow `build-panther-x2-g6-b-initramfs.yml` 已在 commit `8662d62b454dd7237d0f75ff76ada659d2133621` 成功完成：

- Run：[46612114431](https://github.com/njosd/panther-x2-armbian/actions/runs/46612114431)
- Job：`Build and verify G6-B RAM initramfs only`，结论 `success`
- Artifact：`panther-x2-g6-b-initramfs-ip-PREPARE-ONLY`
- Artifact ID：`15468551902`
- 大小：3,432,429 bytes
- Artifact SHA256：`ecae4c2cf54d96046db22ff12f973da79bfec562924a13e381bdfeb1f6cf2838`
- 过期时间：2026-12-31

成功步骤包括 ARM64 静态 BusyBox 构建、G6-B sender/ABCD sender 静态链接与 QEMU self-test、trace shell 脚本 ash 语法检查、initramfs/uInitrd 组装、CPIO 解包逐项核验及 manifest/SHA256 检查。

当前分支 HEAD 为 `5af120db82adbabd155a8450606d2343c70a1b1f`。HEAD 相对构建提交领先 3 个提交；逐文件比较确认差异仅为本诊断策略报告增加 30 行，没有改变 workflow、BusyBox fragment、sender、trace controller 或 initramfs 内容。因此该 artifact 对当前工具源码仍然有效，不需要为这 3 个文档提交重复构建。

**重要边界：**该工件是 PREPARE-ONLY RAM initramfs，不是 Etcher TF 镜像；没有写入 SU08G，没有访问 Panther，没有改变 eth0，没有挂载 tracefs/debugfs，没有注册探针，也没有发送帧。不能把它描述为已部署或已实机验证。

## 2. 单项 MAC loopback 上游调用链（已验证）

固定源码文件：
- `drivers/net/ethernet/stmicro/stmmac/stmmac_selftests.c`
- `drivers/net/ethernet/stmicro/stmmac/stmmac_ethtool.c`
- `drivers/net/ethernet/stmicro/stmmac/hwif.h`
- `drivers/net/ethernet/stmicro/stmmac/dwmac4_core.c`
- `net/ethtool/ioctl.c`
- `net/core/dev.c`
- `include/linux/netdevice.h`

### 2.1 测试 skb 的发送与接收

`stmmac_test_mac_loopback(priv)` 建立默认属性，目标 MAC 地址为本机 `dev_addr`，随后调用 `__stmmac_test_loopback(priv, &attr)`。

该函数：
1. 分配 `stmmac_test_priv` 并初始化 completion；
2. 注册绑定本 net_device 的 `packet_type` 接收回调，协议为 IPv4；
3. 构造 STMMAC 专用 IPv4/UDP 测试 skb；
4. 调用 `dev_direct_xmit(skb, attr->queue_mapping)`；
5. 默认等待 `STMMAC_LB_TIMEOUT = 200ms`；
6. 由接收回调校验并完成 completion；超时返回 `-ETIMEDOUT`；
7. 统一清理 packet handler 并释放 `tpriv`。

接收验证检查 skb 可线性化、最小头部长度、目的/源 MAC、IPv4 上层协议、UDP 目的端口、STMMAC magic 和 8-bit packet ID。**它不逐字节比较整个 UDP payload，也不校验完整 payload hash。**因此 PASS 表示匹配到本次标记帧，不应描述成完整 payload 完整性校验。

### 2.2 `dev_direct_xmit` 覆盖边界

`include/linux/netdevice.h` 中的 `dev_direct_xmit()` 是 `__dev_direct_xmit()` 的 inline 包装：

- `__dev_direct_xmit()` 检查设备 `netif_running()` 和 `netif_carrier_ok()`；
- 调用 `validate_xmit_skb_list()`；
- 设置 queue mapping，取得 TX queue；
- 在 `HARD_TX_LOCK` 保护下调用 `netdev_start_xmit()`，即设备正常 netdev TX callback；
- 不经过 qdisc 排队路径；
- 外层包装在发送未被接受时按网络栈规则释放 skb。

所以该 loopback 会进入正常 STMMAC `ndo_start_xmit/stmmac_xmit`，比旧 Rockchip 私有 descriptor ring 更适合验证正常驱动 TX callback；但它**不验证 qdisc/普通 AF_PACKET 提交路径**，不能替代 ABCD 普通 TX 同帧 trace。

### 2.3 接收回调生命周期

`dev_remove_pack()` 在从协议处理链移除 packet handler 后执行 `synchronize_net()`，保证函数返回时没有 CPU 仍在访问该 packet_type。因此上游的“remove pack → kfree(tpriv)”清理顺序具备必要的网络读侧同步语义。

## 3. 标准 ethtool runner 的限制（已验证）

`stmmac_selftest_run()`：
- 只接受 `ETH_TEST_FL_OFFLINE`；
- 要求 carrier 为 up；
- 等待队列 drain 200ms；
- 打开 MAC loopback；
- 遍历整个 `stmmac_selftests[]` 数组；
- 最后关闭 MAC loopback。

它没有单项选择参数。标准 `ethtool -t` 会执行整组 selftests，不能作为单项 MAC loopback 的入口。

`ethtool_self_test()` 在调用 driver runner 前后执行 `netif_testing_on/off()`。内核定义显示这两个函数只是设置/清除 `__LINK_STATE_TESTING` 并触发 linkwatch，不会停止 TX queues，也不会阻止其他 skb 进入发送路径。

legacy `dev_ethtool()` 的调用顺序是 `rtnl_lock()` → `__dev_ethtool()`；后者再执行 `netdev_lock_ops(dev)` 并调用 ethtool op。该锁顺序可作为自定义控制入口的审计参照。进一步核对 `include/net/netdev_lock.h`：`netdev_lock_ops()` 仅在 `netdev_need_ops_lock(dev)` 为真时获取 `dev->lock`，否则依赖调用者已持有 RTNL；对应 unlock 具有相同条件。因此 debugfs 入口不能只调用 `netdev_lock_ops()`，而应按 `rtnl_lock()` → `netdev_lock_ops(dev)` → 测试 → `netdev_unlock_ops(dev)` → `rtnl_unlock()` 配对执行。不得在已经持有 RTNL/ops lock 的上下文重复加锁。该锁顺序可串行化设备管理操作，但不能仅凭 RTNL/ops lock 就认为数据面 TX 已静默。

**风险：**MAC loopback 使 MAC TX 帧转入内部 RX 路径。在 loopback bit 打开的窗口内，若有无关的 eth0 TX 流量，它也可能被内部回环而不再从外部 PHY 发送。RTNL、netdev ops lock 和 `netif_testing` 均不等同于数据面静默。因此单项入口必须限制在 G6-B 隔离诊断环境，并在执行前确认没有 DHCP client、IP 服务或其他会产生 eth0 TX 的任务；不能把该入口用于承载家庭网络业务的常驻系统。

## 4. DWMAC4/5 loopback callback（已验证）

`hwif.h` 的 `stmmac_set_mac_loopback()` 宏调用 `stmmac_do_void_callback()`：
- callback 存在时执行并返回 0；
- callback 缺失时返回 `-EINVAL`。

固定版本的 `dwmac4_core.c` 中，`dwmac4_set_mac_loopback()` 只读改写 `GMAC_CONFIG_LM` 位；DWMAC4、DWMAC410、DWMAC510 三套 ops 均注册该 callback。它不主动 reset PHY、DMA 或 GMAC，也不修改 RGMII delayline。

但 callback 本身是 void，没有读回/保存原始 LM 状态的接口；上游 runner 最后固定调用 `set_mac_loopback(false)`，隐含假设测试开始前 LM 为关闭状态。**自定义入口不能不加检查地把“测试后设为 false”当成“恢复原始状态”。**下一轮设计应明确保证入口只在确认原 LM=0 时开始，或者为 loopback 状态提供可审计的只读获取/原值恢复机制；若无法确认，不得执行。

G6-B 启动日志显示 DWMAC4/5，但当前运行实例的具体 ops callback 指针仍未在专用诊断内核中验证。

## 5. D1 单项入口设计结论

当前证据支持继续设计一个默认关闭、显式一次性触发的单项 MAC loopback 入口，复用 `stmmac_test_mac_loopback()` 和现有 packet handler，而不是移植旧 Rockchip 私有 ring。

入口至少应满足：
1. 只执行 MAC loopback 一项；不调用 `stmmac_selftest_run()`，不遍历 selftest 数组。
2. 先验证设备 registered/running/carrier、callback 存在、当前未处于 testing 状态；对并发执行做明确串行化。
3. 按 RTNL → netdev ops lock 的既有顺序同步设备管理操作；在访问 GMAC MMIO 前取得 runtime-PM 引用，结束时释放；另行确认测试期间没有无关 TX 业务，不能把管理锁当作数据面隔离。
4. 开始前确认 MAC loopback 原状态为关闭；若状态无法确认则拒绝运行。
5. 仅打开 MAC loopback bit，调用一次 `stmmac_test_mac_loopback()`，无论 PASS/FAIL/timeout 都走单一清理出口。
6. 确保 packet_type 移除及 `synchronize_net()` 完成后再释放测试上下文；loopback 状态恢复后才允许入口返回。
7. 记录测试前后 carrier、队列状态、TX/RX counters 和错误结果；不要执行 PHY reset、DMA reset、GMAC reset 或 delayline 修改。
8. 默认不自动执行，不在 `/init`、启动流程或常驻网络服务中触发。

### 4.1 debugfs 集成点与设备生命周期（已验证）

固定版本的 `stmmac_main.c` 已有每网卡 debugfs 目录：
- `stmmac_init_fs()` 在 `register_netdev()` 成功后创建 `priv->dbgfs_dir`，并建立 `descriptors_status`、`dma_cap` 两个只读文件；
- `stmmac_exit_fs()` 在 `unregister_netdev()` 后调用 `debugfs_remove_recursive()`；
- 目录和文件只在 `CONFIG_DEBUG_FS` 下建立；现有文件以 `dev` 作为 private data。

这为诊断入口提供了最小、同生命周期的集成位置：在 Panther 专用诊断构建中，可考虑向同一目录增加一个默认不触发的单次写入文件，而不新增 sysfs ABI 或独立字符设备。写回调必须自行在进程上下文取得 RTNL，再按需取得 netdev ops lock；同时检查设备仍 registered/present/running。继续核对 `fs/debugfs/file.c` 后确认：使用常规 `debugfs_create_file()`（而非 `debugfs_create_file_unsafe()`）时，debugfs core 会保护文件操作；remove 路径等待 active operations 退出，因此可避免 write 回调仍使用 `dev` private data 时设备资源已释放。若改用 unsafe API，则必须手动配对 `debugfs_file_get()/debugfs_file_put()`，本项目没有理由使用 unsafe 版本。

另一个必须补齐的条件是 runtime PM：legacy ethtool 路径在持有 RTNL/ops lock 时会对设备 parent 执行 runtime-PM get，完成后 put。debugfs 回调不能假设 GMAC MMIO 时钟始终开启；触碰 loopback callback 前必须取得 `priv->device` 的 runtime-PM 引用，并在统一清理出口释放。

尚待审计：如何在不破坏正常 TX 的前提下确认测试窗口数据面静默；如何可靠保存/恢复 LM 原始状态；如何限制只在 Panther G6-B 诊断构建启用。

## 6. 状态划分

### 已验证
- G6-B PREPARE-ONLY initramfs artifact 已由 Actions 成功构建并上传。
- 构建提交与当前分支的差异仅为文档，不影响 artifact 输入。
- 上游单项测试的 skb、直接发送、packet_type 接收、timeout 与清理调用链已核对。
- 标准 ethtool runner 会运行完整测试数组；不能用 `ethtool -t` 触发单项测试。
- DWMAC4/5 callback 只切换 MAC loopback LM 位。

### 未验证
- Panther 当前运行内核是否编译启用 `CONFIG_STMMAC_SELFTESTS`。
- G6-B 当前运行实例的具体 MAC ops callback 指针。
- 自定义入口的锁实现、LM 原状态读取/恢复和数据面隔离机制。
- 诊断内核补丁能否构建及启动。

### 未执行
- 未修改任何内核源码或配置。
- 未构建 D1 诊断内核。
- 未烧录新 artifact 或写入 SU08G。
- 未挂载 tracefs/debugfs、注册探针、执行环回、发送帧或改变接口状态。

## 7. 下一步

继续只读源码审计：已确认 `netdev_lock_ops` 位于 `include/net/netdev_lock.h`，其行为依赖 `netdev_need_ops_lock()`；现有 STMMAC per-netdev debugfs 目录可作为诊断入口集成点，写回调还必须持有 runtime-PM 引用。debugfs 常规安全 fops 的 remove 同步语义也已确认；剩余重点是 DWMAC4 LM 位的只读状态获取/恢复和数据面静默准入。完成后再决定最小补丁应落在 `stmmac_selftests.c`、`hwif.h` 还是独立 Panther 诊断 glue；本报告不授权任何实机动作。

