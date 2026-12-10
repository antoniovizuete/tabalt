#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/Tabalt.app
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
# No -O: keeps the startup assert self-check active.
swiftc -swift-version 5 main.swift -o "$APP/Contents/MacOS/Tabalt"
codesign --force -s - "$APP"
echo "Built $APP"
