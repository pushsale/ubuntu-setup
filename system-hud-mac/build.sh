#!/bin/bash
# Build dist/SystemHud.app từ mã Swift + phần vẽ của bản Ubuntu (../system-hud) + font Noto của bản Windows.
# Cần Xcode Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"
HERE=$(pwd)
EXT=../system-hud/system-hud@ubuntu-assistant
FONTS=../system-hud-windows/fonts
APP=dist/SystemHud.app
VERSION=1.0

command -v swiftc >/dev/null || { echo "Thiếu swiftc: chạy 'xcode-select --install' trước." >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/web/fonts"

# hud.js và animator.js là ES module của GJS: bỏ import/export, bọc mỗi file trong một hàm cho khỏi trùng tên,
# Cairo/Pango/PangoCairo lấy từ web/cairo-shim.js
bundle() { # $1 = file, $2 = danh sách tên cần xuất
    echo "// ---- $(basename "$1") (sinh tự động từ system-hud, đừng sửa tay)"
    echo "(() => {"
    sed -E -e '/^import .* from /d' -e 's/^export (const|function|class|let) /\1 /' "$1"
    echo "Object.assign(window.HudLib, {$2});"
    echo "})();"
}
{
    echo "'use strict';"
    echo "window.HudLib = {};"
    bundle "$EXT/animator.js" "Animator"
    bundle "$EXT/hud.js" "drawHud, THEMES"
} > "$APP/Contents/Resources/web/hud.bundle.js"

cp web/index.html web/cairo-shim.js web/main.js "$APP/Contents/Resources/web/"
cp "$FONTS"/NotoSans-Light.ttf "$FONTS"/NotoSans-Regular.ttf "$FONTS"/NotoSans-Medium.ttf \
   "$FONTS"/NotoSans-SemiCondensedMedium.ttf "$FONTS"/NotoSansMono-CondensedMedium.ttf "$FONTS"/OFL.txt \
   "$APP/Contents/Resources/web/fonts/"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>System HUD</string>
  <key>CFBundleDisplayName</key><string>System HUD</string>
  <key>CFBundleIdentifier</key><string>local.system-hud</string>
  <key>CFBundleExecutable</key><string>SystemHud</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    -import-objc-header src/Bridge.h \
    src/Sensors.swift src/main.swift \
    -framework AppKit -framework WebKit -framework IOKit -framework SystemConfiguration \
    -o "$APP/Contents/MacOS/SystemHud"

# ký ad-hoc để chạy được trên máy này (không phân phối)
codesign --force --deep --sign - "$APP" >/dev/null
echo "OK: $HERE/$APP"
