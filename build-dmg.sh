#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
dmg="CMD-En-Ru-Light-v${version}-macOS-universal.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto 'dist/CMD En-Ru Light.app' "$stage/CMD En-Ru Light.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -volname 'CMD En-Ru Light' -srcfolder "$stage" "dist/$dmg"
hdiutil verify "dist/$dmg"
(cd dist && shasum -a 256 "$dmg" > SHA256SUMS.txt)
