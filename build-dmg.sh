#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
volume="CMD En-Ru Light v${version}"
dmg="CMD-En-Ru-Light-v${version}-macOS-universal.dmg"
stage=$(mktemp -d)
mount=
cleanup() {
    if [ -n "$mount" ]; then hdiutil detach "$mount" -quiet || return; fi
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
"$stage/background" "$stage/background.png" 1
"$stage/background" "$stage/background@2x.png" 2
tiffutil -cathidpicheck "$stage/background.png" "$stage/background@2x.png" \
    -out "$stage/payload/.background/background.tiff"
ditto 'dist/CMD En-Ru Light.app' "$stage/payload/CMD En-Ru Light.app"
ln -s /Applications "$stage/payload/Applications"

hdiutil create -quiet -volname "$volume" -fs HFS+ -srcfolder "$stage/payload" -format UDRW "$stage/writable.dmg"
# Finder's background alias needs a volume-relative path. Mount under
# /Volumes so mac_alias identifies the volume root when creating the alias.
hdiutil attach "$stage/writable.dmg" -nobrowse -plist > "$stage/attach.plist"
mount=$("$python" -c '
import plistlib
import sys
with open(sys.argv[1], "rb") as attach:
    entities = plistlib.load(attach)["system-entities"]
print(next(entity["mount-point"] for entity in entities if "mount-point" in entity))
' "$stage/attach.plist")
"$python" packaging/layout.py "$mount"
codesign --verify --strict "$mount/CMD En-Ru Light.app"
test "$(readlink "$mount/Applications")" = /Applications
hdiutil detach "$mount" -quiet
mount=
hdiutil convert "$stage/writable.dmg" -format UDZO -o "dist/$dmg" -ov -quiet
hdiutil verify "dist/$dmg"
(cd dist && shasum -a 256 "$dmg" > SHA256SUMS.txt)
