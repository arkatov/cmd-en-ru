#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

app='dist/CMD En-Ru Light.app'
binary="$app/Contents/MacOS/CmdLayout"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Assets/AppIcon.icns Assets/MenuBarIcon.png "$app/Contents/Resources/"
xcrun clang -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter \
    -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 \
    -framework Cocoa -framework Carbon -framework CoreGraphics Main.m -o "$binary"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$binary" --self-test
