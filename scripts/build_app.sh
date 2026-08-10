#!/bin/bash
# 打包 DockMinimizer.app（菜单栏常驻形态，LSUIElement 不占 Dock 位）
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="DockGenie"
APP_DIR="dist/${APP_NAME}.app"
CONTENTS="${APP_DIR}/Contents"
MACOS="${CONTENTS}/MacOS"

echo "==> 生成图标"
swift scripts/make_icon.swift scripts/AppIcon.png >/dev/null
rm -rf scripts/AppIcon.iconset && mkdir -p scripts/AppIcon.iconset
for spec in "16,icon_16x16" "32,icon_16x16@2x" "32,icon_32x32" "64,icon_32x32@2x" "128,icon_128x128" "256,icon_128x128@2x" "256,icon_256x256" "512,icon_256x256@2x" "512,icon_512x512"; do
  size="${spec%%,*}"; name="${spec##*,}"
  sips -z "$size" "$size" scripts/AppIcon.png --out "scripts/AppIcon.iconset/${name}.png" >/dev/null 2>&1
done
cp scripts/AppIcon.png scripts/AppIcon.iconset/icon_512x512@2x.png
iconutil -c icns scripts/AppIcon.iconset -o scripts/AppIcon.icns

echo "==> 编译 (release)"
swift build -c release

echo "==> 组装 app bundle"
rm -rf "${APP_DIR}"
mkdir -p "${MACOS}"
cp .build/release/${APP_NAME} "${MACOS}/${APP_NAME}"
cp scripts/AppIcon.icns "${CONTENTS}/Resources/AppIcon.icns" 2>/dev/null || { mkdir -p "${CONTENTS}/Resources" && cp scripts/AppIcon.icns "${CONTENTS}/Resources/AppIcon.icns"; }

cat > "${CONTENTS}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>DockGenie</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>local.alma.DockMinimizer</string>
    <key>CFBundleVersion</key><string>0.1.0</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

echo "==> 固定证书签名（保证辅助功能授权不失效）"
bash scripts/setup_signing.sh
KC=".signing/build.keychain"
security unlock-keychain -p "x" "$KC" 2>/dev/null || true
# 关键：指定 designated requirement 绑定"证书"而非"内容哈希(cdhash)"
# 这样以后每次重新打包（内容变化）授权都不会失效
printf '%s' 'designated => identifier "local.alma.DockMinimizer" and certificate leaf[subject.CN] = "DockMinimizer Dev"' > /tmp/dockgenie_req.txt
codesign --force --sign "DockMinimizer Dev" --keychain "$KC" --identifier local.alma.DockMinimizer \
    -r /tmp/dockgenie_req.txt \
    "${APP_DIR}"
rm -f /tmp/dockgenie_req.txt
codesign --verify --deep --strict "${APP_DIR}" && echo "签名验证 OK"

# 防止构建产物被 LaunchServices 自动注册（否则启动台会出现两个 DockGenie）
# dist/ 已有 .metadata_never_index 防 Spotlight 索引；此处再兜底主动注销
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "${APP_DIR}" 2>/dev/null || true

echo "==> 完成: ${APP_DIR}"
