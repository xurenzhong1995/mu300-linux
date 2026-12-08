#!/usr/bin/env bash
set -euo pipefail

echo "=== [1/3] 修改源码与 android-install.sh 中的默认热点信道 (149) 与国家码 (CN) ==="
# 全局替换仓库安装脚本及默认配置中的 CHANNEL 与 COUNTRY
find . -maxdepth 4 -type f \( -name "android-install.sh" -o -name "*.sh" -o -name "*.conf" -o -name "wireless*" \) -print0 | while IFS= read -r -d '' file; do
  if grep -qE '^(# *)?CHANNEL=' "$file" 2>/dev/null; then
    sed -i -E 's/^(# *)?CHANNEL=.*/CHANNEL=149/' "$file"
    echo "Updated CHANNEL=149 in $file"
  fi
  if grep -qE '^(# *)?COUNTRY=' "$file" 2>/dev/null; then
    sed -i -E 's/^(# *)?COUNTRY=.*/COUNTRY=CN/' "$file"
    echo "Updated COUNTRY=CN in $file"
  fi
done

# 针对 OpenWrt 首次启动 UCI 默认无线配置兜底注入
mkdir -p openwrt/overlay/etc/uci-defaults
cat << 'EOF' > openwrt/overlay/etc/uci-defaults/99-mu300-wifi-cn149
#!/bin/sh
uci -q batch << EOI
set wireless.radio0.country='CN'
set wireless.radio0.channel='149'
set wireless.default_radio0.country='CN'
commit wireless
EOI
exit 0
EOF
chmod +x openwrt/overlay/etc/uci-defaults/99-mu300-wifi-cn149

echo "=== [2/3] 注入自定义编译的最新版 .apk 软件包到 OpenWrt RootFS ==="
CUSTOM_APK_DIR="${1:-/tmp/custom-apks}"
ROOTFS_TAR="${2:-}"

if [ -n "$ROOTFS_TAR" ] && [ -f "$ROOTFS_TAR" ] && [ -d "$CUSTOM_APK_DIR" ]; then
  WORK_DIR=$(mktemp -d)
  tar -xzf "$ROOTFS_TAR" -C "$WORK_DIR"

  mkdir -p "$WORK_DIR/tmp/custom-apks"
  cp -v "$CUSTOM_APK_DIR"/*.apk "$WORK_DIR/tmp/custom-apks/" 2>/dev/null || true

  # 配置首次开机自动离线安装所有最新源码编译的插件（包含内核模块与依赖）
  mkdir -p "$WORK_DIR/etc/uci-defaults"
  cat << 'EOF' > "$WORK_DIR/etc/uci-defaults/98-install-custom-apks"
#!/bin/sh
if ls /tmp/custom-apks/*.apk >/dev/null 2>&1; then
  apk add --allow-untrusted /tmp/custom-apks/*.apk || true
  rm -rf /tmp/custom-apks
fi
exit 0
EOF
  chmod +x "$WORK_DIR/etc/uci-defaults/98-install-custom-apks"

  # 重新打包 RootFS 压缩包
  tar -czf "$ROOTFS_TAR" -C "$WORK_DIR" .
  rm -rf "$WORK_DIR"
  echo "=== [3/3] 成功将最新插件与 Wi-Fi 配置写入 $ROOTFS_TAR ==="
else
  echo "未检测到自定义 APK 目录或 RootFS 文件，跳过注入步骤。"
fi
