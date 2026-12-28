#!/bin/bash
# Runs the tests. With only the Command Line Tools installed, Swift needs to be told where the Testing framework is.
set -euo pipefail
cd "$(dirname "$0")/.."
D="$(xcode-select -p)"
F="$D/Library/Developer/Frameworks" L="$D/Library/Developer/usr/lib"
if [ -d "$F/Testing.framework" ]; then
    exec swift test --scratch-path .build/test -Xswiftc -F -Xswiftc "$F" -Xlinker -F -Xlinker "$F" \
        -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L"
fi
exec swift test --scratch-path .build/test
