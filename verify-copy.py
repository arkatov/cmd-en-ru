#!/usr/bin/env python3
"""Verify the installed bundle is an unchanged copy of the project artifact."""
from pathlib import Path
import plistlib
import subprocess
import sys

source, destination = map(Path, sys.argv[1:])
def contents(root):
    return {str(p.relative_to(root)): ("link", p.readlink().as_posix()) if p.is_symlink()
            else ("file", p.read_bytes()) for p in root.rglob("*") if p.is_file() or p.is_symlink()}

if contents(source) != contents(destination):
    sys.exit("Application copies differ; installation rejected.")
# Custom Finder icons live in extended attributes/resource forks, outside signed files.
for relative, attribute in [("", "com.apple.FinderInfo"), ("Icon\r", "com.apple.ResourceFork")]:
    def value(root):
        result = subprocess.run(["xattr", "-px", attribute, str(root / relative)],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        return result.returncode, result.stdout
    if value(source) != value(destination):
        sys.exit("Finder icon metadata differs; installation rejected.")
version = plistlib.loads((source / "Contents/Info.plist").read_bytes())["CFBundleShortVersionString"]
print("Identical application copies verified: v" + version)
