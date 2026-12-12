#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/.build"
app="$out/AirPods Pause.app"
icons="$out/AppIcon.iconset"
swift build -c release --product AirPodsPause
bin=$(swift build --show-bin-path -c release)
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
xcrun swift Scripts/GenerateIcon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/"
install -m 755 "$bin/AirPodsPause" "$app/Contents/MacOS/AirPodsPause"
strip -S "$app/Contents/MacOS/AirPodsPause"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
