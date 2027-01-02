#!/usr/bin/env bash
# Build "build/Bebetorros Launcher.app" and its .dmg (Apple Silicon, macOS 14+). Usage: VERSION=1.2.3 app/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="build/Bebetorros Launcher.app"
RES="$APP/Contents/Resources"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$RES"

# Sparkle: automatic updates
SPARKLE=build/sparkle-2.11.2
if [[ ! -d $SPARKLE/Sparkle.framework ]]; then
  mkdir -p "$SPARKLE"
  curl -fsSL -o build/sparkle.tar.xz https://github.com/sparkle-project/Sparkle/releases/download/2.11.2/Sparkle-2.11.2.tar.xz
  echo "5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528  build/sparkle.tar.xz" | shasum -a 256 -c
  tar -xJf build/sparkle.tar.xz -C "$SPARKLE"
fi
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
  -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -o "$APP/Contents/MacOS/BebetorrosLauncher" app/main.swift
cp -R play.sh machine-party app/AppIcon.icns "$RES/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.guillemgonzalo.bebetorros-launcher</string>
  <key>CFBundleName</key><string>Bebetorros Launcher</string>
  <key>CFBundleExecutable</key><string>BebetorrosLauncher</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>SUFeedURL</key><string>https://github.com/guillemgonzalo/mac-game-launcher/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>N59z2BdbeTqC3f1c3HdkDiYDFgmajxDuKITQN+/g4I4=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAutomaticallyUpdate</key><true/>
  <key>SUScheduledCheckInterval</key><integer>3600</integer>
</dict></plist>
PLIST
codesign -fs - "$APP" # ad hoc: no Apple Developer account yet

STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="build/Bebetorros-Launcher-$VERSION.dmg"
hdiutil create -quiet -ov -format UDZO -volname "Bebetorros Launcher" -srcfolder "$STAGE" "$DMG"
echo "$DMG"
