#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d "$PWD/work/pack.XXXXXX")
mkdir -p "$stage/Gimbal/outputs"
cp -R Makefile README.md CONTRIBUTING.md LICENSE docs Sources Scripts Resources Tests StreamDeck .gitignore "$stage/Gimbal/"
cp -R outputs/Gimbal.app outputs/Gimbal.streamDeckPlugin outputs/Gimbal.streamDeckProfile "$stage/Gimbal/outputs/"
(cd "$stage" && COPYFILE_DISABLE=1 zip -rqX Gimbal.zip Gimbal -x '*.DS_Store')
unzip -tq "$stage/Gimbal.zip"
unzip -q "$stage/Gimbal.zip" -d "$stage/unpacked"
codesign --verify --deep --strict --verbose=2 "$stage/unpacked/Gimbal/outputs/Gimbal.app"
cmp outputs/Gimbal.app/Contents/MacOS/Gimbal "$stage/unpacked/Gimbal/outputs/Gimbal.app/Contents/MacOS/Gimbal"
version=$(plutil -extract CFBundleShortVersionString raw outputs/Gimbal.app/Contents/Info.plist)
cp "$stage/Gimbal.zip" "outputs/Gimbal-${version%.0}.zip"
echo "$stage"
