#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP_NAME="Engage Studio"
EXEC_NAME="EngageStudio"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"

if [[ "$CONFIG" != "release" && "$CONFIG" != "debug" ]]; then
  echo "Usage: $0 [release|debug]" >&2
  exit 1
fi

echo "==> Building $EXEC_NAME ($CONFIG)..."
cd "$ROOT_DIR"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/$EXEC_NAME"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "ERROR: Built executable not found at $BIN_PATH" >&2
  exit 1
fi

# Generate AppIcon.icns if missing
ICON_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
if [[ ! -f "$ICON_ICNS" ]]; then
  echo "==> Generating AppIcon.icns..."
  ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
  mkdir -p "$BUILD_DIR"
  swift "$ROOT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"
  iconutil -c icns "$ICONSET_DIR" -o "$ICON_ICNS"
  rm -rf "$ICONSET_DIR"
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$EXEC_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ICON_ICNS" "$RES_DIR/AppIcon.icns"
chmod +x "$MACOS_DIR/$EXEC_NAME"

# Bundle Ad Accelerator engine & compile its WebKit content rule list JSON
if [[ -d "$ROOT_DIR/Resources/AdAccelerator" ]]; then
  echo "==> Bundling Ad Accelerator assets & compiling WebKit rule list JSON..."
  cp -R "$ROOT_DIR/Resources/AdAccelerator" "$RES_DIR/AdAccelerator"
  python3 "$ROOT_DIR/Scripts/build_wk_rules.py" \
    "$RES_DIR/AdAccelerator/filters" \
    "$RES_DIR/AdAccelerator/filters/wk-ads-popups-rules.json"
fi

echo "==> Ad-hoc codesigning $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Done: $APP_BUNDLE"
