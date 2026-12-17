#!/bin/bash
set -eu
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
cd "$(dirname "$0")"
app=build/SignalPeak.app
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
swift -module-cache-path build/cache Resources/Icon.swift "$app/Contents/Resources/SignalPeak.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>SignalPeak</string>
<key>CFBundleIdentifier</key><string>local.wusty.SignalPeak</string>
<key>CFBundleName</key><string>SignalPeak</string>
<key>CFBundleIconFile</key><string>SignalPeak.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.9.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -target "$(uname -m)-apple-macosx14.0" -O -whole-module-optimization -module-cache-path build/cache -parse-as-library Sources/*.swift -o "$app/Contents/MacOS/SignalPeak"
codesign --force --sign - "$app"
