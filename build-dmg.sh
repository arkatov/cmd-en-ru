#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
dmg="CMD-En-Ru-Light-v${version}-macOS-universal.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/payload"
ditto 'dist/CMD En-Ru Light.app' "$stage/payload/CMD En-Ru Light.app"
ln -s /Applications "$stage/payload/Applications"
hdiutil makehybrid -hfs -hfs-volume-name 'CMD En-Ru Light' -o "$stage/Light.dmg" "$stage/payload"
hdiutil convert "$stage/Light.dmg" -ov -format UDZO -o "dist/$dmg"
hdiutil verify "dist/$dmg"
(cd dist && shasum -a 256 "$dmg" > SHA256SUMS.txt)
