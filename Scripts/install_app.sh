#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Engage Studio.app"
BUILD_APP="$ROOT_DIR/build/$APP_NAME"
TARGET_DIR="${1:-/Applications}"
DEST_APP="$TARGET_DIR/$APP_NAME"

"$ROOT_DIR/Scripts/build_app.sh" release

if [[ ! -d "$BUILD_APP" ]]; then
  echo "ERROR: Built app not found at $BUILD_APP" >&2
  exit 1
fi

echo "==> Installing $APP_NAME to $TARGET_DIR..."
mkdir -p "$TARGET_DIR"
rm -rf "$DEST_APP"
cp -R "$BUILD_APP" "$DEST_APP"

echo "==> Installed: $DEST_APP"
echo "Launch with: open \"$DEST_APP\""
