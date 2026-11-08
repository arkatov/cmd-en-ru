#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app='CMD En-Ru.app'
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" Assets/AppIcon.iconset
# Finder custom-icon metadata is local installation state, not a signed resource.
cp Info.plist "$app/Contents/Info.plist"
python3 - <<'PY'
from pathlib import Path
import subprocess
app=Path('CMD En-Ru.app')
icon=app/'Icon\r'
if icon.exists(): icon.unlink()
subprocess.run(['xattr', '-d', 'com.apple.FinderInfo', str(app)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
./build-native.sh
swift build -c release --disable-automatic-resolution
cp .build/release/CMDEnRu "$app/Contents/MacOS/CMD En-Ru"
cp .local/llama-build/bin/llama-completion "$app/Contents/MacOS/local-editor"
cp Resources/Models.json Resources/ThirdPartyNotices.txt "$app/Contents/Resources/"
codesign --force --sign - "$app/Contents/MacOS/local-editor"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "Assets/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" Assets/AppIcon.png --out "Assets/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns Assets/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp Assets/MenuBarIcon.png "$app/Contents/Resources/MenuBarIcon.png"
cp Assets/DotBlue.png Assets/DotRed.png "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/CMD En-Ru" --self-test

# Finish the primary project artifact, including its Finder appearance.
helper=$(mktemp -d "${TMPDIR:-/tmp}/cmd-en-ru-build.XXXXXX")
trap 'rm -rf "$helper"' EXIT
swiftc set-icon.swift -O -o "$helper/set-icon" -module-cache-path "${TMPDIR:-/tmp}/cmd-en-ru-module-cache"
"$helper/set-icon" "$PWD/Assets/AppIcon.png" "$PWD/$app"
codesign --verify "$app"
touch "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$PWD/$app"

# Refresh Spotlight metadata used by Finder, including the displayed version.
mdimport "$PWD/$app"
