# PonForge OS · Airoha AN7581 高效稳定定制 OpenWrt 固件

> 本仓库 **发布编译成品系统镜像、签名校验文件（`.itb` / `.sig` / `SHA256SUMS`）与使用文档（`docs/`），不含源码**。  
> 适用平台：**Airoha AN7581 系列 XG-PON 光猫 / 网关**（**Nokia XG-040G-MD 实机完整验证**；多机型同平台编译构建）。  
> 默认后台：`http://192.168.1.1`（出厂空配置开箱即跳商用 5 步向导，无任何预设私人数据）。

> **当前版本：V1.8（2026-12-16）** — 电视直播全自动：点一下，打开就看。
>
> **V1.8 新增**：IPTV 页面新增 **「电视直播（全自动）」**——一键获取江苏移动互联网直播源（在线自动更新，失败回退内置 207 频道）并开启；新增**内置播放器** `http://<路由器IP>/iptv.html`（手机/电脑/电视浏览器打开即看：自动选台、分组/搜索、上一台/下一台、全屏），无需安装播放器；修复 4 位 VLAN 接口创建问题。机顶盒透传 / 组播转单播 / 自建频道仍在「高级 / 手动设置」保留。
>
> **同时包含 V1.7**：状态概览「光猫 / PON」修复、概览页「CPU 实时负载」卡、IPTV 自检优化。
> **同时包含 V1.6**：IPTV 电视移入「服务 → IPTV 电视」、控制台 CPU 卡、预设芯片修复。
> **同时包含 V1.5**：安全与稳定性修复、本地 WireGuard 恢复、三件套界面统一。
> **同时包含 V1.4**：IPTV 默认关闭、可跳过、零占用；订阅地址 `http://<LAN>/cgi-bin/iptv-m3u`；[IPTV 新手使用指南](https://github.com/keunlo/ponforge-os/blob/main/docs/iptv-guide.md)。
---

> **使用文档**：[IPTV 新手使用指南（电视盒子 / Windows / Mac）](https://github.com/keunlo/ponforge-os/blob/main/docs/iptv-guide.md) ｜ 国内：<https://gitee.com/th-one/ponforge-os/blob/main/docs/iptv-guide.md>
## 一、官方三件套仓库（软件 / 固件 / U-Boot 均已内置直达链接）

| 组件 | 作用 | GitHub | Gitee 国内源 |
|---|---|---|---|
| **PonForge OS**（主固件） | OpenWrt 系统镜像（`.itb` + 签名） | <https://github.com/keunlo/ponforge-os/releases> | <https://gitee.com/th-one/ponforge-os/releases> |
| **PonForge Boot**（Web U-Boot） | 独立救砖 Web U-Boot（`.fip`） | <https://github.com/keunlo/ponforge-boot/releases> | <https://gitee.com/th-one/ponforge-boot/releases> |
| **PonForge Flash**（刷机工具） | Windows 三态刷机与运维台（`.exe`） | <https://github.com/keunlo/ponforge-flash/releases> | <https://gitee.com/th-one/ponforge-flash/releases> |

---

## 界面实拍预览

| PonForge 控制台（光功率 / 硬件卸载 / 端口矩阵） | 首次开箱 5 步商用向导 |
|---|---|
| ![PonForge 控制台](docs/screenshots/01-console.png) | ![开箱向导](docs/screenshots/02-wizard.png) |

| 网络与 DNS · Airoha PPE 硬件加速 | 安全超频与烤机（U-Boot 防变砖闸门） |
|---|---|
| ![网络与 PPE](docs/screenshots/03-network-ppe.png) | ![超频烤机](docs/screenshots/04-overclock.png) |

| 简洁防火墙与 FullCone NAT | USB 3.0 / Hub 轻 NAS 中心 |
|---|---|
| ![防火墙与转发](docs/screenshots/05-firewall.png) | ![USB 轻 NAS](docs/screenshots/06-nas-usb.png) |

| 系统固件与 U-Boot 在线验签更新 |
|---|
| ![在线更新](docs/screenshots/07-ota-update.png) |

---

## 二、全功能特性介绍

1. **效率优先、纯硬件加速主干出口**：
   - 默认精简剔除冗余高负载组件，所有非基础服务默认处于关闭状态（按需启用、零闲置开销）；
   - 原生支持 **Airoha PPE 硬件流表卸载**，千兆 / 2.5G 线速转发低 CPU 占用。
2. **首次刷机 5 步开箱商用向导 + 6 种联网组合**：
   - 空配置首次登录自动弹出开箱向导，一步步配置管理员密码、PON SN / 认证密码、宽带拨号或透明桥接，支持随时一键跳过直进专业后台；
   - 提供光猫一体拨号、VLAN 透传透明桥接、网口主路由、旁路由接入网关、纯二层交换机等组合，配合 **180 秒失联自动回滚看门狗** 防止误操作断网。
3. **1.0–1.3 GHz 安全超频与防变砖双闸门**：
   - 支持在线调频与四核满载温控烤机（实时监控温度与频点）；
   - 联动 U-Boot `oc_pending` 启动闸门（开机后 120s 内正常联网自动确认清零，挂死或断电下次重启自动退回安全频率）；
   - 「固件与 U-Boot 更新」页面内置弹窗确认 **一键进入 Web U-Boot** 按钮。
4. **WireGuard 可视化面板**：
   - 支持页内快速生成密钥与修改接口/对端节点，自带握手状态与实时流量趋势图表。
5. **通用 USB / Hub 轻 NAS、打印机与 4G/5G 兼容**：
   - 不固定死接口，自动探测所有 USB 存储及 Hub 多盘挂载；
   - 提供 **双色实时读写波浪图**、容量与占用进程查看、格式化、S.M.A.R.T 健康与温度展示、单盘空闲自动休眠、多目录多用户权限 SMB3 / FTP 共享与 Raw 配置直编；
   - 支持免驱/常见 USB 打印机共享（`p910nd`）及 USB 4G/5G 网卡识别。
6. **网络工具箱、精细限速与简洁防火墙**：
   - 内置 **本地 NTP 时钟服务与 UDP 123 劫持**（解决国内外终端因连不上 NTP 服务器导致无网络的问题）；
   - 提供基于 IP 的轻量化限速、局域网 WoL 计算机唤醒、内网测速、本地域名解析、KMS 服务与精简清晰的防火墙 / 端口转发 / DMZ 管理页。
7. **防误刷与官方验签**：
   - 在线更新与本地上传强制核对 **Ed25519 (`usign`) 签名** 与设备 `board_name` 兼容性，防止刷入不匹配固件或被篡改镜像；U-Boot 单独手工升级、写后逐字节回读校验。

---

## 三、支持设备列表

| 设备型号 | 固件文件名（Release 附件） | 状态说明 |
|---|---|---|
| **Nokia XG-040G-MD (UBI)** | `PonForge-V1.8-xg040g-sysupgrade.itb` / `PonForge-V1.8-xg040g-recovery.itb` | ✅ **实机完整验证** |
| **Nokia XG-040G-MD (USB-SFP)** | `PonForge-V1.8-nokia-xg-040g-md-ubi-usb-sfp-sysupgrade.itb` | 同平台编译（未实机） |
| **Nokia XG-040G-TF (UBI)** | `PonForge-V1.8-nokia-xg-040g-tf-ubi-sysupgrade.itb` | 同平台编译（未实机） |
| **FiberHome HG5382A** | `PonForge-V1.8-fiberhome-hg5382a-sysupgrade.itb` | 同平台编译（未实机） |
| **FiberHome HG5585F (CT / CT-USB-SFP)** | `PonForge-V1.8-fiberhome-hg5585f-ct*-sysupgrade.itb` | 同平台编译（未实机） |
| **FiberHome HG5585F (CU / CU-USB-SFP)** | `PonForge-V1.8-fiberhome-hg5585f-cu*-sysupgrade.itb` | 同平台编译（未实机） |
| **FiberHome AN4475-G2** | `PonForge-V1.8-fiberhome-an4475-g2-sysupgrade.itb` | 同平台编译（未实机） |
| **Gemtek XG2010G** | `PonForge-V1.8-gemtek-xg2010g-sysupgrade.itb` | 同平台编译（未实机） |
| **Unionman UNG00A** | `PonForge-V1.8-unionman-ung00a-sysupgrade.itb` | 同平台编译（未实机） |
| **ZNXT ZN504XG-D / ZN515XG-D** | `PonForge-V1.8-znxt-zn504xg-d-sysupgrade.itb` / `...zn515xg-d...` | 同平台编译（未实机） |

> 注：以上其他机型均由同一套 Airoha AN7581 代码树按各自 DTS 板级配置打包构建，各包独立配套 `.sig` 与 `SHA256SUMS`（打包于 `PonForge-V1.8-sigs.tar.gz`）。**仅 Nokia XG-040G-MD 经过实机光口/超频/救砖全流程实测；其余机型请在充分备份原机闪存后测试使用。**

---

## 四、交流与反馈
- QQ 群：`711079978`
