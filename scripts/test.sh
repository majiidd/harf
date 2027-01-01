#!/bin/bash
# Runs the tests, also with only the Command Line Tools installed (no Xcode).
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f models/fa.tzf ] || { echo "Run make setup first" >&2; exit 1; }
flags=()
tools=$(xcode-select -p)
if [[ "$tools" == */CommandLineTools ]]; then
    frameworks="$tools/Library/Developer/Frameworks"
    libraries="$tools/Library/Developer/usr/lib"
    flags=(-Xswiftc -F -Xswiftc "$frameworks" -Xlinker -F -Xlinker "$frameworks"
        -Xlinker -rpath -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$libraries")
fi
swift test ${flags[@]+"${flags[@]}"} "$@"
