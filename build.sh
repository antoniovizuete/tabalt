#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/Tabalt.app
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET" "$APP/Contents/Resources"
for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) assets/icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
# No -O: keeps the startup assert self-check active.
swiftc -swift-version 5 main.swift -o "$APP/Contents/MacOS/Tabalt"
codesign --force -s - "$APP"
echo "Built $APP"
