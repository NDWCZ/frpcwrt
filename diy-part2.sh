#!/bin/bash
# diy-part2.sh — 在 feeds 安装完成、.config 与 files/ 就位之后执行
# 工作目录：openwrt 源码根目录；$GITHUB_WORKSPACE 指向仓库根目录
# HAME A5-V11：OpenWrt 21.02 官方 profile unbranded_a5-v11，4MB Flash / 16MB RAM。

set -e

# ---------------------------------------------------------------------------
# 1) 默认网络兜底（正式值由 files/etc/uci-defaults/99-a5-network 固化）
# ---------------------------------------------------------------------------
sed -i 's/192\.168\.1\.1/192.168.8.250/g' package/base-files/files/bin/config_generate
sed -i 's/OpenWrt/NodeOS-A5/g' package/base-files/files/bin/config_generate
sed -i "s/\.start='100'/\.start='9'/g"   package/base-files/files/bin/config_generate
sed -i "s/\.limit='150'/\.limit='91'/g"  package/base-files/files/bin/config_generate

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
# 3) 兜底：确保 LuCI 不被意外编进固件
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
