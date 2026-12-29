#!/bin/bash
# diy-part2.sh — 在 feeds 安装完成、.config 与 files/ 就位之后执行
# 工作目录：openwrt 源码根目录；$GITHUB_WORKSPACE 指向仓库根目录
# HAME A5-V11：OpenWrt 21.02 官方 profile unbranded_a5-v11，4MB Flash / 16MB RAM。
# 纯桥接模式：板载 eth0 + USB 网卡 + 2.4G WiFi 同属 br-lan，管理 IP 192.168.9.251。

set -e

# ---------------------------------------------------------------------------
# 1) 默认网络兜底（正式值由 files/etc/uci-defaults/99-a5-network 固化）
# ---------------------------------------------------------------------------
sed -i 's/192\.168\.1\.1/192.168.9.251/g' package/base-files/files/bin/config_generate
sed -i 's/OpenWrt/NodeOS-A5/g' package/base-files/files/bin/config_generate

# ---------------------------------------------------------------------------
# 2) 打包仓库里的 files/
# ---------------------------------------------------------------------------
mkdir -p files
cp -a "$GITHUB_WORKSPACE/files/." files/
chmod 755 files/www/cgi-bin/*.sh
chmod 755 files/etc/uci-defaults/99-a5-*
chmod 755 files/etc/hotplug.d/net/99-a5-usb-lan
chmod 644 files/etc/config/uhttpd files/etc/config/panel files/etc/a5-version

# 默认管理密码 admin（MD5 存盘）
PW_MD5=$(printf '%s' 'admin' | md5sum | awk '{print $1}')
mkdir -p files/etc/config
cat > files/etc/config/panel <<EOF
config panel main
	option password_md5 '$PW_MD5'
EOF

# root 密码默认 admin（md5crypt）
ROOT_HASH=$(openssl passwd -1 -salt a5panel 'admin' 2>/dev/null || true)
if [ -n "$ROOT_HASH" ]; then
  SHADOW=package/base-files/files/etc/shadow
  if [ -f "$SHADOW" ]; then
    sed -i "s|^root::|root:${ROOT_HASH}:|" "$SHADOW"
    echo "[diy-part2] root 默认密码已设为 admin（md5crypt）"
  fi
fi

# ---------------------------------------------------------------------------
# 3) 4MB Flash 裁剪：DEFAULT_PACKAGES 强制带入但 A5 用不到的包
#    （.config 里注释会被 make defconfig 重新打开，必须在 include/target.mk 里摘掉）
#    ca-bundle/libustream-wolfssl/uclient-fetch/opkg：无 frpc、无 HTTPS 客户端、无在线装包
#    ppp/ppp-mod-pppoe：板载口是 DHCP WAN，不需要 PPPoE
#    ip6tables/kmod-ipt-offload：IPv6 主体保留，但不需要 IPv6 防火墙与软转发卸载
#    odhcp6c/odhcpd-ipv6only：桥接模式由上级分配地址、透传 RA，本机不发 DHCPv6/RA
# ---------------------------------------------------------------------------
sed -i \
  -e '/^[[:space:]]*ca-bundle[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*libustream-wolfssl[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*uclient-fetch[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*opkg[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*ip6tables[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*kmod-ipt-offload[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*odhcp6c[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*odhcpd-ipv6only[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*ppp[[:space:]]*\\$/d' \
  -e '/^[[:space:]]*ppp-mod-pppoe$/d' \
  include/target.mk

# ---------------------------------------------------------------------------
# 3.5) 4MB Flash 再抠：关掉 A5 用不到的内核特性（fw3 + NAT/DNAT + VLAN +
#      IPv6 + USB RTL8152/存储 + WPA2/WPA3 混合均不受影响）
# ---------------------------------------------------------------------------
# 注意：保留 OpenWrt 原版 LZMA 内核压缩参数 -lc1 -lp2 -pb2；
# 实测改 -lc3/-lp0/-pb0/-d24 后内核反而膨胀 ~66KB，恰好抵消 rootfs 瘦身。
# kmod-cfg80211 默认强依赖 iw；A5 面板已改用 iwinfo，去掉 iw 省 ~84KB
sed -i 's/DEPENDS+= +iw +wireless-regdb/DEPENDS+= +wireless-regdb/' package/kernel/mac80211/Makefile
for k in \
  CONFIG_NET_SCHED CONFIG_NET_SCH_FQ_CODEL CONFIG_NET_CLS CONFIG_NET_CLS_IND \
  CONFIG_NET_RX_BUSY_POLL CONFIG_BRIDGE_VLAN_FILTERING \
  CONFIG_IP_ADVANCED_ROUTER CONFIG_IP_MULTIPLE_TABLES \
  CONFIG_IP_MROUTE_MULTIPLE_TABLES CONFIG_IP_ROUTE_MULTIPATH \
  CONFIG_IP_ROUTE_VERBOSE \
  CONFIG_BRIDGE_IGMP_SNOOPING \
  CONFIG_NET_IPGRE_BROADCAST CONFIG_NF_CONNTRACK_PROCFS \
  CONFIG_NF_TABLES_ARP CONFIG_NF_TABLES_BRIDGE CONFIG_NF_TABLES_INET \
  CONFIG_NF_TABLES_IPV4 CONFIG_NF_TABLES_IPV6 CONFIG_NF_TABLES_NETDEV \
  CONFIG_LEDS_TRIGGER_DEFAULT_ON CONFIG_LEDS_TRIGGER_HEARTBEAT \
  CONFIG_LEDS_TRIGGER_NETDEV CONFIG_LEDS_TRIGGER_TIMER \
  CONFIG_INPUT_MISC CONFIG_USB_SERIAL_GENERIC CONFIG_USB_SERIAL_SAFE_PADDED \
  CONFIG_USB_VIDEO_CLASS_INPUT_EVDEV; do
  sed -i "s/^${k}=y$/# ${k} is not set/" target/linux/generic/config-5.4
done

# ---------------------------------------------------------------------------
# 4) 兜底：确保 LuCI 不被意外编进固件
# ---------------------------------------------------------------------------
sed -i 's/^CONFIG_PACKAGE_luci=y$/# CONFIG_PACKAGE_luci is not set/' .config 2>/dev/null || true

# ---------------------------------------------------------------------------
# 4) 固件版本标记：面板「系统信息-固件版本」读取 /etc/a5-version
# ---------------------------------------------------------------------------
A5_FW_VER="${A5_FW_VER:-A5_v22.4-$(date +%Y%m%d)}"
printf '%s' "$A5_FW_VER" > files/etc/a5-version
chmod 644 files/etc/a5-version
echo "[diy-part2] 固件版本: $A5_FW_VER"

echo '[diy-part2] files/ 已打包，无 frpc，Web/root 默认密码 admin，准备编译'
