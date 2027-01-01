#!/usr/bin/env bash
# Build "build/Bebetorros Launcher.app" and its .dmg (Apple Silicon, macOS 14+). Usage: VERSION=1.2.3 app/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="build/Bebetorros Launcher.app"
RES="$APP/Contents/Resources"
mkdir -p "$APP/Contents/MacOS" "$RES"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
  -o "$APP/Contents/MacOS/BebetorrosLauncher" app/main.swift
cp -R play.sh machine-party "$RES/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.guillemgonzalo.bebetorros-launcher</string>
  <key>CFBundleName</key><string>Bebetorros Launcher</string>
  <key>CFBundleExecutable</key><string>BebetorrosLauncher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
</dict></plist>
PLIST
codesign -fs - "$APP" # ad hoc: no Apple Developer account yet

STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="build/Bebetorros-Launcher-$VERSION.dmg"
hdiutil create -quiet -ov -format UDZO -volname "Bebetorros Launcher" -srcfolder "$STAGE" "$DMG"
echo "$DMG"
