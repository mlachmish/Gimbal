#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=work/GimbalCheck.app
mkdir -p "$app/Contents/MacOS" work/cache
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Gimbal Check</string>
<key>CFBundleIdentifier</key><string>family.lachmish.GimbalCheck</string>
<key>CFBundleExecutable</key><string>Check</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
swiftc -module-cache-path work/cache -swift-version 5 -O Sources/{Layout,Bridge,MacWindows}.swift Tests/Live.swift -o "$app/Contents/MacOS/Check"
codesign --force --sign - "$app"
