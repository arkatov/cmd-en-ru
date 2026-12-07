#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
volume="CMD En-Ru Light v${version}"
dmg="CMD-En-Ru-Light-v${version}-macOS-universal.dmg"
stage=$(mktemp -d)
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$stage/mount" -quiet || return; fi
    rm -rf "$stage"
}
trap cleanup EXIT

python="${DMG_PYTHON:-$PWD/.dmg-tools/bin/python}"
if [ -z "${DMG_PYTHON:-}" ]; then
    [ -x "$python" ] || python3 -m venv .dmg-tools
    "$python" -m pip --disable-pip-version-check install -q -r packaging/requirements.txt
fi

mkdir -p "$stage/payload/.background"
swiftc -module-cache-path "$stage/swift-cache" packaging/background.swift -o "$stage/background"
"$stage/background" "$stage/payload/.background/background.png"
ditto 'dist/CMD En-Ru Light.app' "$stage/payload/CMD En-Ru Light.app"
ln -s /Applications "$stage/payload/Applications"

hdiutil create -quiet -volname "$volume" -fs HFS+ -srcfolder "$stage/payload" -format UDRW "$stage/writable.dmg"
hdiutil attach "$stage/writable.dmg" -mountpoint "$stage/mount" -nobrowse -quiet
mounted=true
"$python" packaging/layout.py "$stage/mount"
codesign --verify --strict "$stage/mount/CMD En-Ru Light.app"
test "$(readlink "$stage/mount/Applications")" = /Applications
hdiutil detach "$stage/mount" -quiet
mounted=false
hdiutil convert "$stage/writable.dmg" -format UDZO -o "dist/$dmg" -ov -quiet
hdiutil verify "dist/$dmg"
(cd dist && shasum -a 256 "$dmg" > SHA256SUMS.txt)
