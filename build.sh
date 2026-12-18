#!/bin/bash
# Builds DevServers.app into ~/Applications and (re)launches it.
set -euo pipefail
cd "$(dirname "$0")"
APP="$HOME/Applications/DevServers.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -swift-version 5 main.swift -o "$APP/Contents/MacOS/DevServers"
cp devservers.py "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.leolehenaff.devservers</string>
  <key>CFBundleName</key><string>DevServers</string>
  <key>CFBundleExecutable</key><string>DevServers</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "$APP"
pkill -x DevServers || true
open "$APP"
