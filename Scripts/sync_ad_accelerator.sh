#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
EXT_ROOT="${1:-${AD_ACCELERATOR_DIR:-}}"
DEST_DIR="$ROOT_DIR/Resources/AdAccelerator"

if [[ -z "$EXT_ROOT" ]]; then
  echo "Usage: $0 <path-to-ad-accelerator-outputs-dir>" >&2
  echo "   or: AD_ACCELERATOR_DIR=/path/to/ad-accelerator/outputs $0" >&2
  exit 1
fi

# Find the newest ad-accelerator-X.Y.Z directory (excluding zips, site, store, etc.)
SRC_DIR="$(find "$EXT_ROOT" -maxdepth 1 -type d -name 'ad-accelerator-[0-9]*' | sort -V | tail -n 1)"
if [[ -z "$SRC_DIR" || ! -f "$SRC_DIR/manifest.json" ]]; then
  echo "ERROR: Could not find built ad-accelerator extension directory under $EXT_ROOT" >&2
  exit 1
fi

VERSION="$(python3 -c "import json; print(json.load(open('$SRC_DIR/manifest.json'))['version'])")"
echo "==> Syncing Ad Accelerator v$VERSION from $SRC_DIR"

rm -rf "$DEST_DIR"
mkdir -p "$DEST_DIR/filters"

# Copy unmodified pure-JS engine modules + content.js
JS_FILES=(
  core.js
  detector.js
  sites.js
  video-actions.js
  site-compat.js
  element-rules.js
  element-picker.js
  adaptive-core.js
  adaptive-elements.js
  content.js
)
for f in "${JS_FILES[@]}"; do
  cp "$SRC_DIR/$f" "$DEST_DIR/$f"
done

# Copy filter lists & license attribution
FILTER_FILES=(
  ads.txt
  popups.txt
  threats.txt
  cosmetic.json
  LICENSE-HaGeZi.txt
  NOTICE.md
  provenance.json
)
for f in "${FILTER_FILES[@]}"; do
  if [[ -f "$SRC_DIR/filters/$f" ]]; then
    cp "$SRC_DIR/filters/$f" "$DEST_DIR/filters/$f"
  fi
done

printf "%s\n" "$VERSION" > "$DEST_DIR/version.txt"
echo "==> Synced v$VERSION into $DEST_DIR"
ls -lh "$DEST_DIR" "$DEST_DIR/filters"
