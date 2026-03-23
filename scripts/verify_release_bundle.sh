#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-$ROOT_DIR/dist/VLESSApp.app}"

if [[ ! -d "$APP_DIR" ]]; then
  echo "App bundle not found: $APP_DIR" >&2
  exit 1
fi

echo "==> Verifying bundle structure"
test -f "$APP_DIR/Contents/MacOS/VLESSApp"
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

echo "==> codesign status"
codesign --verify --deep --strict "$APP_DIR" 2>&1 || true
