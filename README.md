# 联想 newifi mini Y1 / OpenWrt 21.02 云端编译包

基于 P3TERX/Actions-OpenWrt 模板裁剪：GitHub Actions 云端编译，本机只负责下载、刷机、调试。
产物：`openwrt-ramips-mt7620-lenovo_newifi-y1-squashfs-sysupgrade.bin`（无 LuCI，uhttpd + dropbear，自带网页面板）。

## 设备

- **newifi mini Y1**（联想 / Lenovo Y1， aliases: y1）
- MediaTek **MT7620A** 单核 580MHz / **16MB Flash** / **128MB RAM**
- 2.4GHz：MT7620 内建（mt76）；5GHz：MT7612E PCIe（kmod-mt76x2）
- 1 个 USB 2.0 口，百兆 2 LAN + 1 WAN
- OpenWrt 21.02 官方 profile `lenovo_newifi-y1`（DTS `mt7620a_lenovo_newifi-y1.dts`），
  Image size 16064k，**不需要像 K2 那样注入设备树**

## 传到自己的仓库

目标仓库（如 `NDWCZ/newifi-y1`），分支 `main`。解压 zip 后把内容覆盖进去即可。
建议把 `.github/workflows/build-openwrt.yml` 作为唯一编译入口。

## 目录说明

```
.github/workflows/build-openwrt.yml  编译工作流（只保留 workflow_dispatch 手动触发）
config/newifi-y1-mt7620.config       默认 .config（基础 + uhttpd + dropbear + iw + WiFi + IPv6，无 LuCI）
diy-part1.sh                         清空外部 feeds，避免拉源超时
diy-part2.sh                         改默认 LAN/主机名、复制 files/、写默认密码
files/www/index.html                 网页面板
files/www/cgi-bin/*.sh               auth / status / config 三个接口 + 公共库
files/etc/init.d/frpc                frpc procd 开机脚本
files/etc/init.d/newifi-frpc-led     internet 灯的节点状态监控 procd 服务
files/usr/bin/newifi-frpc-led        internet 灯采样脚本
files/usr/bin/newifi-frpc-fetch      frpc 二进制下载脚本（内存盘运行）
files/etc/board.d/99-newifi-leds     电源灯 heartbeat 的 UCI 默认值
files/etc/config/{uhttpd,frpc,panel} 预置配置
files/etc/uci-defaults/99-newifi-*   LAN/WiFi/SSH 首次启动配置
```

## 默认配置

- LAN IP：`192.168.9.250/24`（与 K2 同网段），DNS/DHCP 池 9-99
- 主机名：`NodeOS-Y1`（与 K2 的 NodeOS-K2 区分）
- Web 管理密码 / root 密码：均为 `admin`（首次登录后请改掉）
- SSH 默认关闭，需要时在面板「系统设置 → SSH 管理」开启
- 双频 WiFi 首次启动自动开启（按 band 字段找接口，不依赖 radio 编号），
  SSID `Node-<MAC后四位>` / `Node-<MAC后四位>-5G`

## frpc 节点穿透

已切到新版 frp 0.69.x，TOML 配置（与 iFleksy/frpwrt 一致）。面板 FRP 页两种模式：

- **简单模式**（默认）：表单写 UCI，`/etc/init.d/frpc` 生成 `/var/etc/frpc.toml`，单条穿透
- **高级模式**：直接编辑 TOML 写到 `/etc/frpc.toml`，支持多条 `[[proxies]]`；存在时优先使用

**frpc 二进制走内存盘运行，不占 Flash**：16MB 的 frpc 塞不进 16MB Flash 的固件分区，
`/usr/bin/newifi-frpc-fetch` 开机下载到 `/tmp/frpc` 后从内存运行。下载源顺序：

```
自定义 URL (UCI frpc.main.bin_url) → ghfast.top → gh-proxy.com → 官方 GitHub → ghproxy.net
```

2026-11-28 本地实测 1MB 下载：ghfast.top 4.4s / gh-proxy.com 12.7s / ghproxy.net 超时；
下载器优先 `uclient-fetch`（busybox wget 对 ghfast 的 HTTPS 跳转会快速失败）。

改配置后 frpc 后台异步重启，网页不会卡住。

## LED

- **电源灯** `blue:power`（gpio0 9，低有效）：heartbeat，CPU 负载越高闪越快
- **WiFi 2.4G/5G 灯**：设备树 DTS 已设 netdev 触发器，开箱即用，不写 UCI
- **USB / LAN 灯**：官方默认（USB 跟 usbport、LAN 跟交换机活动）
- **internet 灯** `blue:internet`（gpio2 11）：frpc 节点状态——
  未启用灭 / 启用但未连上常亮 / 已连上灭。由 `newifi-frpc-led` 常驻脚本接管，状态写
  `/tmp/newifi_frpc_state` 与 `/tmp/newifi_frpc_led`

## IPv6

默认开启：`CONFIG_IPV6=y` + odhcp6c + odhcpd-ipv6only + ip6tables。WAN 拿到 IPv6 前缀后 LAN 自动获取公网 IPv6。

## 部署步骤

1. Fork 自己的 OpenWrt 编译仓库
2. 把本目录所有文件按相同路径覆盖进去（含隐藏的 `.github/`）
3. 仓库 → Actions → 选 **Build OpenWrt 21.02 for Lenovo newifi mini Y1** → **Run workflow**
4. 跑完在 Artifacts 下载 `newifi-y1-21.02-firmware`，解压取
   `openwrt-ramips-mt7620-lenovo_newifi-y1-squashfs-sysupgrade.bin`
5. 刷入：Breed 或 U-Boot web recovery（newifi Y1 的 U-Boot 未锁），或已在 OpenWrt 时 `sysupgrade -n`

## 改首页或 CGI 后

只改 `files/` 里的内容，再点一次 **Run workflow**；不用重做 menuconfig。
改 `diy-part1.sh`、`diy-part2.sh`、`.config` 或 workflow env 才需要完整重编。

## 固件体积

上限 16064k（约 16MB）。workflow 编译后校验 sysupgrade 体积并在超限时报错。

## 本地已做的检查

- 所有 shell 脚本通过 `sh -n`；workflow YAML 通过解析；面板 JS 通过 `node --check`
- 未在本地实际编译或刷机；固件能否启动以实际刷入表现为准
