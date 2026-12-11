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
swiftc -swift-version 5 main.swift -o "$APP/Contents/MacOS/Tabalt"
codesign --force -s - "$APP"
# Ad-hoc signature changes every build, so macOS keeps stale grants that no longer match; drop them so the app asks again.
if [ -z "$CI" ]; then
  tccutil reset Accessibility local.tabalt >/dev/null 2>&1 || true
  tccutil reset ScreenCapture local.tabalt >/dev/null 2>&1 || true
fi
echo "Built $APP"
