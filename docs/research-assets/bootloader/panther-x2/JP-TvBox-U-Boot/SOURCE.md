# Panther X2 JP-TvBox U-Boot 研究资产

本目录独立归档 JP-TvBox 候选启动二进制。它们不得与 Panther X2 Ophub 原版基线混用。

## 已归档文件

| 文件 | 字节数 | 本仓库 Git blob SHA1 |
|---|---:|---|
| `idbloader.img` | 309248 | `4bf6c334d4bf16b83c4317286907a361de8be489` |
| `u-boot.itb` | 1464832 | `2e453265e2e87e0ebd41897131fa6447dff4c0d1` |

以上大小及 idbloader Git blob SHA1 与仓库既有的 2026-11-17 二进制静态对照报告相符。U-Boot ITB 的 Git blob SHA1 是本次从仓库 Git tree 读取的当前对象指纹。

## 已知静态指纹（idbloader）

依据既有报告 `docs/reports/2026-11/PANTHER-X2-UBOOT-CANDIDATE-RESEARCH-20261117.md`：

- SPL：`U-Boot SPL 2017.09-armbian (Nov 12 2023 - 15:05:14)`
- DDR loader：`DDR Version V1.10 20210810`
- 内嵌 FDT：Radxa ROCK 3C（`radxa,rock3c / rockchip,rk3566`）
- 内嵌 FDT 偏移：283840（0x454c）
- 内嵌 FDT totalsize：23946（0x5d8a）

## 来源与证据边界

- 该套文件在本项目中称为“JP-TvBox 候选版本”，不是 Panther X2 原厂基线。
- 已确认精确上游资产来源：`ophub/u-boot`，commit `6e70f41585f15c43f45fcae609adec1865e83eb5`，路径 `u-boot/rockchip/jp-tvbox/`。该 commit 中两个文件的 Git blob SHA1 与本目录归档对象完全一致。
- Git blob SHA1 用于确认仓库对象身份；SHA256 尚待在 CI 可取得完整二进制字节的环境中计算。既有实机日志已确认 JP-TvBox 主 U-Boot 能运行并启动 Linux，但日志中的 SPL/DDR 字符串与归档 idbloader 不一致，因此不能宣称 SPL 来源已闭环。
- 文件归档不代表已批准刷写或实机使用。所有测试继续遵守：绝不向 eMMC 写入；只允许在明确确认的专用 TF 卡上进行受控实验。
