#!/bin/zsh
# 停止并移除 KomariWidget（保留配置和钥匙串里的 API Key）
set -u
LABEL=com.komari.widget
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
pkill -f "KomariWidget.app/Contents/MacOS/KomariWidget" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/KomariWidget.app"
echo "removed. 配置保留在 ~/Library/Application Support/KomariWidget/，API Key 保留在钥匙串（service=komari-widget）"
