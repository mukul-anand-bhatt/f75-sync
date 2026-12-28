#!/bin/zsh
# Builds "F75 Sync.app" next to this script.
set -e
cd "${0:A:h}"
A="F75 Sync.app/Contents"
mkdir -p "$A/MacOS"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.4 -o "$A/MacOS/F75Sync" Sources/*.swift
cp Info.plist "$A/Info.plist"
codesign --force --sign - "F75 Sync.app"
"$A/MacOS/F75Sync" --selftest
