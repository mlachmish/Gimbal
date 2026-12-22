#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p work/{cache,Gimbal.iconset,images} outputs
swift -module-cache-path work/cache Scripts/Icons.swift
app=work/Release/Gimbal.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp work/Gimbal.icns "$app/Contents/Resources/"
swiftc -swift-version 5 -module-cache-path work/cache -target "$(uname -m)-apple-macos13" -O -whole-module-optimization Sources/*.swift -o work/Gimbal
cp work/Gimbal "$app/Contents/MacOS/Gimbal"
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
plutil -lint "$app/Contents/Info.plist"
mkdir -p work/Previous
if [ -e outputs/Gimbal.app ]; then
    mv outputs/Gimbal.app "work/Previous/Gimbal-$(date +%s).old"
fi
mv "$app" outputs/Gimbal.app
