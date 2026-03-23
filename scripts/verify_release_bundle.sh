#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-$ROOT_DIR/dist/TUANETBOX.app}"

if [[ ! -d "$APP_DIR" ]]; then
  echo "App bundle not found: $APP_DIR" >&2
  exit 1
fi

echo "==> Verifying bundle structure"
test -f "$APP_DIR/Contents/MacOS/TUANETBOX"
test -f "$APP_DIR/Contents/Info.plist"

if [[ -f "$APP_DIR/Contents/Resources/xray/xray" ]]; then
  echo "Xray bundled: yes"
else
  echo "Xray bundled: no"
fi

if [[ -f "$APP_DIR/Contents/Resources/AppIcon.icns" ]]; then
  echo "App icon bundled: yes"
else
  echo "App icon bundled: no"
fi

if [[ -d "$APP_DIR/Contents/Resources/VLESSApp_VLESSApp.bundle" ]]; then
  echo "SwiftPM resource bundle: yes"
else
  echo "SwiftPM resource bundle: no"
fi

echo "==> Cleaning xattrs on exported bundle"
xattr -cr "$APP_DIR"
find "$APP_DIR" -exec xattr -d com.apple.provenance {} \; 2>/dev/null || true
find "$APP_DIR" -exec xattr -d com.apple.FinderInfo {} \; 2>/dev/null || true
find "$APP_DIR" -exec xattr -d com.apple.fileprovider.fpfs#P {} \; 2>/dev/null || true

echo "==> codesign status"
codesign --verify --deep --strict "$APP_DIR" 2>&1 || true

echo "==> LaunchServices check"
plutil -p "$APP_DIR/Contents/Info.plist" | sed -n '1,80p'
