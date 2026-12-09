#!/usr/bin/env bash
# Builds Starbridge.app from this Swift package.
#
#   ./build-app.sh            release build → build/Starbridge.app
#   ./build-app.sh debug      debug build (faster to compile, slower to run)
#
# Needs Xcode or the Xcode Command Line Tools (xcode-select --install) on macOS 13 or later.

set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="build/Starbridge.app"

echo "==> Compiling Starbridge ($CONFIG)…"
swift build -c "$CONFIG" --product Starbridge
BIN_DIR="$(swift build -c "$CONFIG" --product Starbridge --show-bin-path)"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Starbridge" "$APP/Contents/MacOS/Starbridge"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -f Resources/AppIcon.png ]; then
  echo "==> Making the app icon"
  ICONSET="build/AppIcon.iconset"
  rm -rf "$ICONSET"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET"
fi

echo "==> Signing (ad hoc)"
codesign --force --sign - "$APP"

echo
echo "Built $APP"
echo "Run it with:  open $APP"
echo "Or copy it to /Applications."
