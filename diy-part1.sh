#!/bin/bash
# diy-part1.sh — 在 ./scripts/feeds update -a 之前执行（工作目录：openwrt 源码根目录）
# 本固件只用主仓库自带的核心包（uhttpd / dropbear / busybox / iw / wpad），
# 不需要 packages / luci / routing / telephony 等外部 feed，
# 直接清空 feeds 可以避免 GitHub Actions 拉 feed 超时，并缩短编译时间。

cat > feeds.conf.default <<'EOF'
# 加密 DNS（https-dns-proxy / stubby）在 packages feed，必须保留；
# 固定到 21.02.7 官方对应 commit，避免包版本漂移。其余 feed 不拉，缩短编译时间。
src-git-full packages https://github.com/openwrt/packages.git^48242ee7a190db7740f7b9b3ef1debfa4d5857f6
EOF

echo '[diy-part1] feeds 仅保留 packages（加密 DNS 所需）'
cat feeds.conf.default
