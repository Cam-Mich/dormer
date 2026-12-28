#!/bin/bash
# Runs the tests. Works with Xcode or with just the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
FRAMEWORKS="$DEV/Library/Developer/Frameworks"
if [ -d "$FRAMEWORKS/Testing.framework" ]; then
  swift test -Xswiftc -F -Xswiftc "$FRAMEWORKS" -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays -Xlinker -F -Xlinker "$FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$FRAMEWORKS" -Xlinker -rpath -Xlinker "$DEV/Library/Developer/usr/lib" "$@"
else
  swift test "$@"
fi
