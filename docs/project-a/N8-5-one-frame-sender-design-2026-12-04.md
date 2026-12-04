# Panther X2 Project-A N8-5 单帧发送器设计与构建边界

日期：2026-12-04  
分支：`project-a/n8-5-tx-observation-probes`

## 目的

为已经启动的 N8-5 被动 TX 探针提供一个严格匹配其 `stmmac_n85_match()` 条件的单帧 AF_PACKET 发送工具。复用仓库 G6-B 程序的 AF_PACKET socket 与接口 ioctl 思路，但不直接复用其 60-byte G6-B 帧格式。

## N8-5 帧匹配契约

依据 `patches/6.18.63-n8-5/0001-net-stmmac-passive-n85-tx-observation.patch`：

| 字段 | 帧偏移 | 要求 |
|---|---:|---|
| 总长度 | — | 64 bytes |
| EtherType | 12–13 | `0x88b5` |
| marker | 14–17 | ASCII `N85T` |
| sequence | 22–25 | `00 00 00 01` |

发送器以广播 MAC 为目的地址，以 eth0 当前 MAC 为源地址。其余未指定字节清零。测试帧通过 `skb_copy_bits()` 读取的匹配条件与以上布局一致。

## 程序安全模式

源码：`scripts/panther-x2-n8-5-tx-once/n85-tx-once.c`

- 无参数：拒绝执行，不发送。
- `--self-test`：只在进程内构造并验证帧布局；不创建 socket、不访问接口、不发送。
- `--check-only`：创建 AF_PACKET socket，查询 eth0 ifindex/flags/MAC；要求接口 UP 与 RUNNING；不调用 sendto。
- `--send-once`：在上述检查全部成功后构造帧，并执行唯一一次 sendto；没有重试路径。

程序不执行 ip link、地址/路由配置、DHCP、ARP、ping、收包循环或接口状态变更。发送模式必须由用户显式指定。接口不处于 UP/RUNNING 时直接拒绝，不尝试拉起接口。

## 构建

Workflow：`.github/workflows/build-panther-x2-n8-5-tx-once.yml`

- 静态 AArch64 编译，要求无 PT_INTERP。
- QEMU 仅运行 `--self-test`，核对 64-byte / EtherType / marker / sequence。
- CI 静态检查源码只有一个 sendto 调用点。
- 发布独立二进制和源码 artifact。
- 不打包 Etcher 镜像，不涉及 TF/eMMC，不访问 Panther 实机。

## 当前验证状态

**源码定义：** 已按 N8-5 helper 的字段偏移编排帧。

**CI 目标：** 验证静态编译、ELF 架构、帧布局自检和单一 sendto 调用点。

**尚未验证：** Panther 上 AF_PACKET socket/ioctl、实际 sendto、P0/P1/P2_OWN/P3 轨迹，以及对端抓包。

## 当前设备操作边界

本构建不要求改动当前 N8-5 启动环境。当前 eth0 保持 down；不运行 check-only 或 send-once，不重新烧写 SU08G，不触碰 SN64G/eMMC。即使 CI 成功，也不能据此推断实机 TX 成功。

后续若确需执行，顺序应为：先解决当前 RAM-rootfs 无法运行新 ELF 的执行入口问题；再确认对端抓包已就绪；最后另行取得用户对接口状态和单帧发送的明确授权。
