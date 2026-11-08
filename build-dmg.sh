#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
output="$PWD/dist/CMD-En-Ru-v${version}-macOS-arm64.dmg"
python="${DMG_PYTHON:-$PWD/.local/dmg-tools/bin/python}"
if [ ! -x "$python" ]; then
    python3 -m venv .local/dmg-tools
    "$python" -m pip install -r packaging/requirements.txt
fi
codesign --verify 'CMD En-Ru.app'
work=$(mktemp -d "${TMPDIR:-/tmp}/cmd-en-ru-dmg.XXXXXX")
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$work/mount" -quiet || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$work/source/.background" dist
swiftc packaging/background.swift -o "$work/background" -module-cache-path "${TMPDIR:-/tmp}/cmd-en-ru-module-cache"
"$work/background" "$work/source/.background/background.png"
ditto 'CMD En-Ru.app' "$work/source/CMD En-Ru.app"
ln -s /Applications "$work/source/Applications"
hdiutil create -quiet -volname "CMD En-Ru v${version}" -fs HFS+ -srcfolder "$work/source" -format UDRW "$work/writable.dmg"
hdiutil attach "$work/writable.dmg" -mountpoint "$work/mount" -nobrowse -quiet
mounted=true
cp 'CMD En-Ru.app/Contents/Resources/AppIcon.icns' "$work/mount/.VolumeIcon.icns"
SetFile -a C "$work/mount"
"$python" packaging/layout.py "$work/mount"
python3 verify-copy.py 'CMD En-Ru.app' "$work/mount/CMD En-Ru.app"
sync
hdiutil detach "$work/mount" -quiet
mounted=false
hdiutil convert "$work/writable.dmg" -format UDZO -o "$output" -ov -quiet
hdiutil verify "$output" -quiet
swiftc set-icon.swift -o "$work/set-icon" -module-cache-path "${TMPDIR:-/tmp}/cmd-en-ru-module-cache"
"$work/set-icon" "$PWD/Assets/AppIcon.png" "$output"
printf '%s\n' "$output"
