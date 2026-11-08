#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
project_root=$(git rev-parse --show-toplevel)
# Enforce the project rule: installation only from a clean, published commit.
if [ -n "$(git status --porcelain -- .)" ]; then
    echo 'Commit and push application changes before installing.' >&2
    exit 1
fi
branch=$(git symbolic-ref --quiet --short HEAD)
git fetch origin "$branch"
if [ "$(git rev-parse HEAD)" != "$(git rev-parse "refs/remotes/origin/$branch")" ]; then
    echo 'The current commit must match the GitHub branch before installing.' >&2
    exit 1
fi
app='CMD En-Ru.app'
destination="/Applications/$app"
codesign --verify "$app"
pkill -x 'CMD En-Ru' || true
backup="/Applications/.CMD-En-Ru-previous-$(date +%Y%m%d-%H%M%S).zip"
# Copy rather than rename: TCC must keep the installed application's identity/path.
if [ -e "$destination" ]; then ditto -c -k --sequesterRsrc --keepParent "$destination" "$backup"; fi
restore() {
    status=$?
    if [ "$status" -ne 0 ] && [ -e "$backup" ]; then
        rm -rf "$destination"
        ditto -x -k "$backup" /Applications
    fi
    exit "$status"
}
trap restore EXIT
rm -rf "$destination"
ditto "$app" "$destination"
codesign --verify "$destination"
python3 verify-copy.py "$app" "$destination"
# Retire legacy renamed bundles: their bundle ID can steal the Accessibility label.
# Keep recoverable ZIP backups, never additional registered application bundles.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for previous in /Applications/.CMD-En-Ru-stage.*-previous.app; do
    [ -d "$previous" ] && [ ! -L "$previous" ] || continue
    archive="${previous%.app}.zip"
    if [ -e "$archive" ]; then archive="${previous%.app}-$(date +%Y%m%d-%H%M%S).zip"; fi
    ditto -c -k --sequesterRsrc --keepParent "$previous" "$archive"
    unzip -tq "$archive" >/dev/null
    "$lsregister" -u "$previous" || true
    rm -rf "$previous"
done
"$lsregister" -f "$destination"
open "$destination" --args --setup
