#!/bin/zsh
# 编译 → 安装到 ~/Applications → 注册开机自启（LaunchAgent）并启动
set -euo pipefail
cd "${0:A:h}"

LABEL=com.komari.widget
DEST="$HOME/Applications/KomariWidget.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
UID_NUM=$(id -u)

./build.sh

launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
pkill -f "KomariWidget.app/Contents/MacOS/KomariWidget" 2>/dev/null || true

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R build/KomariWidget.app "$DEST"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$DEST/Contents/MacOS/KomariWidget</string></array>
  <key>RunAtLoad</key><true/>
  <!-- 异常退出时自动拉起；右键菜单「退出」是正常退出，不会被拉起 -->
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF

launchctl bootstrap "gui/$UID_NUM" "$PLIST"
echo "installed: $DEST"
echo "launchagent: $PLIST"
