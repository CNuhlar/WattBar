#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="$HOME/Applications/WattBar.app"
mkdir -p "$app/Contents/MacOS"
swiftc -target arm64-apple-macos13.0 main.swift -o "$app/Contents/MacOS/WattBar"
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
