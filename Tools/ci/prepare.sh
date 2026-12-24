#!/bin/bash
# Picks an Xcode new enough for the project and installs the project generator.
set -e
major() { "$1/Contents/Developer/usr/bin/xcodebuild" -version 2> /dev/null | sed -n 's/^Xcode \([0-9]*\).*/\1/p'; }
current=$(xcode-select -p); current=${current%/Contents/Developer}
if [ "$(major "$current")" -lt 26 ]; then
    current=$(ls -d /Applications/Xcode_2[6-9]*.app | sort -V | tail -1)
    sudo xcode-select -s "$current/Contents/Developer"
fi
xcodebuild -version; swift --version 2>&1 | head -1; sw_vers -productVersion; uname -m; sysctl -n hw.ncpu
system_profiler SPDisplaysDataType | grep -E "Chipset|Metal" || true
xcrun metal --version > /dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain
brew install --quiet xcodegen
mkdir -p out/state
