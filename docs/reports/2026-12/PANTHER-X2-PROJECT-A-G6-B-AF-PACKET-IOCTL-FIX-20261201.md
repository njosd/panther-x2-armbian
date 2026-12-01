# Panther X2 Project-A G6-B AF_PACKET ioctl 修正记录（2026-12-01）

## 1. 实机反馈与故障边界

本轮使用 G6-B PREPARE-ONLY 镜像启动 Linux 6.18.63+。GMAC probe、RTL8211F attach、eth0 注册成功。手动打开 eth0 后，内核报告：

`Link is Up - 1Gbps/Full - flow control rx/tx`

只读检查确认 eth0 存在、ifindex=2、operstate=up、carrier=1，MAC=`de:ee:18:df:ce:c6`。

随后用户按已单独授权的单帧测试流程运行旧版 `/bin/g6b-tx-once`，程序返回：

`socket(AF_INET, SOCK_DGRAM): Address family not supported by protocol`

该错误发生在 SIOCGIFINDEX 之前；没有执行 AF_PACKET socket 创建，也没有调用 sendto()。本次未发送测试帧，不能据此判断 GMAC TX 成败。

## 2. 根因与最小修正

旧实现用 `socket(AF_INET, SOCK_DGRAM, 0)` 作为 ioctl control socket。当前 G6-B 精简内核不提供该 IPv4 datagram socket family，因此程序无法进入接口索引查询。

提交 `bc30461b025dd793b9019470fad337ba08130247` 将程序改为：

1. 先创建 `socket(AF_PACKET, SOCK_RAW, htons(0x88b5))`；
2. 复用同一 AF_PACKET socket 执行 `SIOCGIFINDEX`、`SIOCGIFFLAGS`、`SIOCGIFHWADDR`；
3. 保留 eth0 必须 UP/RUNNING、ifindex 必须为正数的拒绝发送检查；
4. 复用同一 socket 执行唯一一次 sendto()。

帧内容和边界未改变：60 字节、目的 MAC 广播、EtherType 0x88b5、marker `PANTHER-X2-G6B-TX-ONCE`；不重试、不配置 IP、不做 DHCP/ping/ARP/连续发送。init 仍不会自动打开接口或发送帧。

CI workflow 随后增加自检断言：AF_PACKET family、自同一 socket 的 SIOCGIFINDEX 路径、源码不得创建 AF_INET socket、sendto 调用点恰好一个。

## 3. 构建与产物

- 源码修正提交：`bc30461b025dd793b9019470fad337ba08130247`
- 构建约束/断言提交：`8cd161aeed0e623703804c80227b1995ffe9a6fa`
- G6-B initramfs workflow：run `46559331533`，SUCCESS
- initramfs artifact：`15445061059`
- artifact ZIP digest：`sha256:9e744f0fce252e7eb3c5e0f75114be46f022717e303620bf1523d734cc3a3037`
- `uInitrd` SHA256：`b3b50a92e22ade92c827cd58130b5f97ca308a471296295c82b0d6c3a7bc5655`
- `initramfs.cpio.gz` SHA256：`53c0b6fea5a56349215b02e8ed11884d97bb9f7624afa1379f6599bfa69b5037`
- `g6b-tx-once` SHA256：`22da975a4afd1fd9c9a2560005f459e4d2b03f0a738da933a4b476c283c99d47`

CI 完成静态 AArch64 编译、QEMU 非发送 self-test、initramfs 组装/解包比对、哈希校验，全部通过。QEMU self-test 不创建实际网络 socket、不发送帧；因此仅证明构建与静态检查通过，不代表运行时 AF_PACKET/ioctl 或硬件 TX 已验证。

- 镜像重新打包提交：`53cf217952ec9ee799622beae1de2409013805a0`
- Etcher image workflow：run `46559636966`（以该 run 最终状态为准）
- 重新打包只替换 G6-A 基线镜像中的 uInitrd，并更新测试范围说明；内核 Image、DTB、boot.scr、boot.cmd、GPT、U-Boot proper 应保持不变，最终以打包 workflow 的比对结果为准。

## 4. 当前验证状态与下一步

**已验证**
- G6-B 镜像可启动 6.18.63+；
- GMAC/PHY probe、eth0 注册；
- eth0 打开后 1Gbps/Full 链路；
- 新版程序已通过 CI 构建与静态自检；
- CI initramfs artifact 已生成。

**尚未验证**
- 实机 AF_PACKET socket 创建；
- 新版程序通过 AF_PACKET socket 执行三个 ioctl；
- 实机 sendto() 是否被内核接受；
- iMac/LAN 对端是否捕获到完全匹配的帧。

**下一步**
1. 先核实 Etcher-ready image workflow SUCCESS、artifact 和 manifest，确认仅 uInitrd 改变。
2. 用户在 SU08G 上使用新镜像启动后，检查 eth0 与 1Gbps/Full 链路状态。
3. iMac tcpdump 就绪后，依据新的单独明确授权执行新版程序一次。不要复用此前授权；不重试。
4. 只有对端抓到预期帧，才判定 G6-B TX 对端验收通过。

本记录不授权烧录、实机发送或任何系统/内核/DTB/驱动变更。
