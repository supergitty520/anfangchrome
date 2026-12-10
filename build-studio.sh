#!/bin/sh
set -eu
cd "$(dirname "$0")"
T=$(mktemp -d -t fp-build)
trap 'rm -rf "$T"' EXIT
APP="AnfangChrome.lrplugin/AnfangChrome Studio.app"
mkdir -p "$APP/Contents/MacOS"
cp src/workbench/Info.plist "$APP/Contents/Info.plist"
for cpu in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -module-cache-path "$T/modules" -parse-as-library -whole-module-optimization -O -target "$cpu-apple-macosx12.0" src/workbench/*.swift -o "$T/$cpu"
done
xcrun lipo -create "$T/arm64" "$T/x86_64" -output "$APP/Contents/MacOS/AnfangChromeStudio"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
