#!/bin/bash
# diy-part2.sh — 在 feeds 安装完成、.config 与 files/ 就位之后执行
# 工作目录：openwrt 源码根目录；$GITHUB_WORKSPACE 指向 Fork 后的仓库根目录
#
# newifi mini Y1：OpenWrt 21.02 官方已有 profile（lenovo_newifi-y1，DTS=Y1.dts），
# 不需要像 K2 那样注入设备树。16MB Flash / 128MB RAM。

set -e

# ---------------------------------------------------------------------------
# 1) 默认网络：LAN 192.168.9.250/24，主机名 NodeOS-Y1，DHCP 池 9-99（limit 91）
#    与 K2 保持同网段但主机名区分，避免两台设备冲突。
# ---------------------------------------------------------------------------
sed -i 's/192\.168\.1\.1/192.168.9.250/g' package/base-files/files/bin/config_generate
sed -i 's/OpenWrt/NodeOS-Y1/g' package/base-files/files/bin/config_generate
sed -i "s/\.start='100'/\.start='9'/g"   package/base-files/files/bin/config_generate
sed -i "s/\.limit='150'/\.limit='91'/g"  package/base-files/files/bin/config_generate

# ---------------------------------------------------------------------------
# 2) 把仓库里的 files/ 整包拷进固件（workflow 已先拷一次，这里保证幂等）
# ---------------------------------------------------------------------------
mkdir -p files
cp -a "$GITHUB_WORKSPACE/files/." files/

# CGI、frpc 启动脚本、LED 监控、board.d 必须有执行权限
chmod 755 files/www/cgi-bin/*.sh
chmod 755 files/etc/init.d/frpc files/etc/init.d/newifi-frpc-led
chmod 755 files/usr/bin/newifi-frpc-led files/usr/bin/newifi-frpc-fetch
chmod 755 files/etc/board.d/99-newifi-leds
chmod 755 files/etc/uci-defaults/99-newifi-wifi-on 2>/dev/null || true
chmod 644 files/etc/config/uhttpd files/etc/config/frpc files/etc/config/panel

# 默认管理密码 admin（MD5 存盘），首次登录后请在「系统设置」里改掉
PW_MD5=$(printf '%s' 'admin' | md5sum | awk '{print $1}')
mkdir -p files/etc/config
cat > files/etc/config/panel <<EOF
config panel main
	option password_md5 '$PW_MD5'
EOF

# root 密码默认也设为 admin（md5crypt）；官方 base-files 里 root 行为空。
ROOT_HASH=$(openssl passwd -1 -salt y1panel 'admin' 2>/dev/null || true)
if [ -n "$ROOT_HASH" ]; then
  SHADOW=package/base-files/files/etc/shadow
  if [ -f "$SHADOW" ]; then
    sed -i "s|^root::|root:${ROOT_HASH}:|" "$SHADOW"
    echo "[diy-part2] root 默认密码已设为 admin（md5crypt）"
  fi
fi

# ---------------------------------------------------------------------------
# 3) 兜底：确保 LuCI 不被意外编进固件（面板是自己那套，不需要 LuCI）
# ---------------------------------------------------------------------------
sed -i 's/^CONFIG_PACKAGE_luci=y$/# CONFIG_PACKAGE_luci is not set/' .config 2>/dev/null || true

# ---------------------------------------------------------------------------
# 4) 固件版本标记：面板「系统信息-固件版本」读取 /etc/k2-version
#    （CGI 读取路径沿用 K2 项目里的名字，内容改成 newifi 版本）
# ---------------------------------------------------------------------------
Y1_FW_VER="${Y1_FW_VER:-newifi-y1-$(date +%Y%m%d)}"
printf '%s' "$Y1_FW_VER" > files/etc/k2-version
chmod 644 files/etc/k2-version
echo "[diy-part2] 固件版本: $Y1_FW_VER"

echo '[diy-part2] files/ 已打包，Web/root 默认密码 admin，双频 WiFi 首次启动自动开启，准备编译'
