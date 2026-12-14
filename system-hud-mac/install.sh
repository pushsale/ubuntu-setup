#!/bin/bash
# Cài System HUD cho macOS: build, chép vào ~/Applications, tạo LaunchAgent để tự chạy khi đăng nhập, rồi chạy ngay.
# Không cần sudo. Tham số tuỳ chọn: tên theme (orbital | orbitalLight | card | tactical | terminal).
set -euo pipefail
cd "$(dirname "$0")"

LABEL=local.system-hud
DEST="$HOME/Applications/SystemHud.app"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
CFG="$HOME/Library/Application Support/SystemHud/config.json"

./build.sh

# dừng bản đang chạy (nếu có) trước khi thay file
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x SystemHud 2>/dev/null || true

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R dist/SystemHud.app "$DEST"

cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$DEST/Contents/MacOS/SystemHud</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF

if [ "${1:-}" != "" ]; then
    ./hud-config.sh theme "$1"
fi

launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Đã cài: $DEST"
echo "Tự chạy khi đăng nhập: $AGENT"
echo "Cấu hình: $CFG"
