#!/bin/bash
# Build 麦芽糖登录器 macOS app (.app bundle)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="麦芽糖登录器"
BUILD_DIR="$SCRIPT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "==> Cleaning $BUILD_DIR"
rm -rf "$BUILD_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

echo "==> Compiling Swift sources"
swiftc \
  -O \
  -target "$(uname -m)-apple-macosx12.0" \
  -framework Cocoa \
  -framework WebKit \
  -o "$MACOS_DIR/$APP_NAME" \
  "$SCRIPT_DIR"/Sources/*.swift

echo "==> Copying Info.plist / resources / Ruffle"
cp "$SCRIPT_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"
# Ruffle Flash emulator
mkdir -p "$RES_DIR/ruffle"
cp -R "$SCRIPT_DIR/Resources/ruffle/." "$RES_DIR/ruffle/"
# Optional app icon
if [ -f "$ROOT_DIR/icon.png" ]; then
  cp "$ROOT_DIR/icon.png" "$RES_DIR/appIcon.png"
fi
# Seed accounts.json from Windows output if present (optional)
if [ -f "$ROOT_DIR/output/accounts.json" ] && [ ! -f "$RES_DIR/accounts.json" ]; then
  cp "$ROOT_DIR/output/accounts.json" "$RES_DIR/accounts.json"
fi
# Ensure accounts file exists
if [ ! -f "$RES_DIR/accounts.json" ]; then
  echo "[]" > "$RES_DIR/accounts.json"
fi

echo "==> Ad-hoc code sign (local machine)"
codesign --force --deep -s - "$APP_DIR" 2>/dev/null || true

echo ""
echo "Built: $APP_DIR"
echo "Run:   open \"$APP_DIR\""
