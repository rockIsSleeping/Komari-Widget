#!/bin/zsh
# 编译并打包 KomariWidget.app 到 ./build/
set -euo pipefail
cd "${0:A:h}"

APP=build/KomariWidget.app
ARCH=$(uname -m)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 -parse-as-library \
  -target "${ARCH}-apple-macos14.0" \
  -framework AppKit -framework SwiftUI -framework Charts \
  KomariWidget.swift -o "$APP/Contents/MacOS/KomariWidget"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>KomariWidget</string>
  <key>CFBundleDisplayName</key><string>Komari Widget</string>
  <key>CFBundleIdentifier</key><string>com.komari.widget</string>
  <key>CFBundleExecutable</key><string>KomariWidget</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF

codesign --force --sign - "$APP" >/dev/null
echo "built: $PWD/$APP"
