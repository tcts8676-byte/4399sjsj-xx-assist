#!/bin/bash
# Build 麦芽糖登录器 (Electron 11 / Chromium 87) macOS .app bundle
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="麦芽糖登录器"
BUILD_DIR="$SCRIPT_DIR/build"
# PPAPI Flash 插件只有 x86_64（macOS 版），Electron 必须走 x64 构建；
# arm64 机器通过 Rosetta 2 运行（进程内插件无法混架构加载）。
ARCH="x64"
VERSION="$(python3 -c "import json;print(json.load(open('$SCRIPT_DIR/package.json'))['version'])")"

cd "$SCRIPT_DIR"

echo "==> Checking dependencies"
if [ ! -d node_modules/electron ]; then
  npm install
fi

mkdir -p resources/flash
# App icon (same source as the Swift build)
if [ ! -f resources/AppIcon.icns ] && [ -f "$ROOT_DIR/MacHost/Resources/AppIcon.icns" ]; then
  cp "$ROOT_DIR/MacHost/Resources/AppIcon.icns" resources/AppIcon.icns
fi
# Seed accounts.json (same behavior as MacHost/build.sh)
if [ -f "$ROOT_DIR/output/accounts.json" ] && [ ! -f resources/accounts.json ]; then
  cp "$ROOT_DIR/output/accounts.json" resources/accounts.json
fi

if [ ! -e resources/flash/pepflashplayer.plugin ]; then
  echo "!! 未找到 Flash 插件 resources/flash/pepflashplayer.plugin"
  echo "!! 应用仍会构建，但游戏画面无法显示，直到放入 PPAPI Flash 插件"
fi

echo "==> Packaging (electron-packager, arch=$ARCH, version=$VERSION)"
rm -rf "$BUILD_DIR"
npx electron-packager . "$APP_NAME" \
  --platform=darwin \
  --arch="$ARCH" \
  --out="$BUILD_DIR" \
  --overwrite \
  --app-bundle-id=com.maiyatang.sjsj \
  --app-version="$VERSION" \
  --icon=resources/AppIcon.icns \
  --extra-resource=resources/flash \
  --ignore="^/build$" \
  --ignore="^/vercheck\.js$"

# electron-packager 输出结构: <out>/<name>-darwin-<arch>/<name>.app
APP="$(ls -d "$BUILD_DIR"/*/"$APP_NAME".app 2>/dev/null | head -1)"
if [ -z "$APP" ]; then
  echo "!! 打包失败: 未找到 $APP_NAME.app"
  exit 1
fi

echo "==> Ad-hoc code sign (local machine)"
codesign --force --deep -s - "$APP" 2>/dev/null || true

ZIP_PATH="$BUILD_DIR/${APP_NAME}-Chromium87-macOS.zip"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP" "$ZIP_PATH"
cp "$ZIP_PATH" "$ROOT_DIR/${APP_NAME}-Chromium87-macOS.zip"

echo ""
echo "Built: $APP"
echo "Zip:   $ZIP_PATH"
echo "Zip:   $ROOT_DIR/${APP_NAME}-Chromium87-macOS.zip"
echo "Run:   open \"$APP\""
