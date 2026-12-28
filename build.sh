#!/bin/zsh
# Builds "F75 Sync.app" next to this script.
set -e
cd "${0:A:h}"
A="F75 Sync.app/Contents"
mkdir -p "$A/MacOS"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.4 -o "$A/MacOS/F75Sync" Sources/*.swift
cp Info.plist "$A/Info.plist"
ID="F75 Sync Local Signing"     # made by local-signing.sh; optional
security find-certificate -c "$ID" >/dev/null 2>&1 || ID=-
codesign --force --sign "$ID" "F75 Sync.app"
"$A/MacOS/F75Sync" --selftest
