#!/bin/zsh
# Builds "MD Reader.app" into ./build. Needs only the Xcode Command Line Tools.
#   ./build.sh            build
#   ./build.sh install    build and copy to ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MD Reader.app"
swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MDReader "$APP/Contents/MacOS/MDReader"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/web "$APP/Contents/Resources/web"
cp LICENSE THIRD-PARTY-LICENSES.md "$APP/Contents/Resources/"

if [[ ! -f build/AppIcon.icns ]]; then
  swift Tools/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
echo "Built: $PWD/$APP"

if [[ "${1:-}" == "install" ]]; then
  mkdir -p ~/Applications
  rm -rf ~/Applications/"MD Reader.app"
  cp -R "$APP" ~/Applications/
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/"MD Reader.app" || true
  echo "Installed: ~/Applications/MD Reader.app"
fi
