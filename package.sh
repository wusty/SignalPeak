#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./test.sh
./build.sh
app=build/SignalPeak.app
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="SignalPeak-$version-$(uname -m).zip"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "build/$archive"
cd build
unzip -tq "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
cat "$archive.sha256"
