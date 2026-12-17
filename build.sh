#!/bin/bash
set -eu
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")"
app=build/WiFiPace.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>WiFiPace</string>
<key>CFBundleIdentifier</key><string>local.wusty.WiFiPace</string>
<key>CFBundleName</key><string>WiFiPace</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -module-cache-path build/cache -parse-as-library Quality.swift App.swift -o "$app/Contents/MacOS/WiFiPace"
codesign --force --sign - "$app"
