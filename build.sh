#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/Tabalt.app
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
# Version comes from the release tag (see .github/workflows/release.yml); local builds are 0.0.0.
plutil -replace CFBundleShortVersionString -string "${VERSION:-0.0.0}" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${VERSION:-0.0.0}" "$APP/Contents/Info.plist"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET" "$APP/Contents/Resources"
for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) assets/icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
# No -O: keeps the startup assert self-check active.
swiftc -swift-version 5 main.swift -F /System/Library/PrivateFrameworks -framework SkyLight -o "$APP/Contents/MacOS/Tabalt"
codesign --force -s - "$APP"
echo "Built $APP"
