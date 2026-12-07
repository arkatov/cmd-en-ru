#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

app='dist/CMD En-Ru Light.app'
binary="$app/Contents/MacOS/CmdLayout"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Assets/AppIcon.icns Assets/MenuBarIcon.png "$app/Contents/Resources/"

# Command Line Tools builds retain the legacy icon. Release builds also
# use the layered icon so macOS can draw its own enclosure.
if xcrun --find actool >/dev/null 2>&1; then
    icon_build=$(mktemp -d)
    trap 'rm -rf "$icon_build"' EXIT
    xcrun actool packaging/AppIcon.icon --compile "$icon_build" --platform macosx --target-device mac \
        --minimum-deployment-target 26.0 --app-icon AppIcon \
        --output-partial-info-plist "$icon_build/Info.plist" --errors --warnings
    cp "$icon_build/Assets.car" "$icon_build/AppIcon.icns" "$app/Contents/Resources/"
    /usr/libexec/PlistBuddy -c 'Add :CFBundleIconName string AppIcon' "$app/Contents/Info.plist"
else
    rm -f "$app/Contents/Resources/Assets.car"
fi

xcrun clang -fobjc-arc -O2 -Wall -Wextra -Wno-unused-parameter \
    -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 \
    -framework Cocoa -framework Carbon -framework CoreGraphics Main.m -o "$binary"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$binary" --self-test
