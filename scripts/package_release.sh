#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/arm64-apple-macosx/release"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="TUANETBOX"
EXECUTABLE="$BUILD_DIR/VLESSApp"
RESOURCE_BUNDLE="$BUILD_DIR/VLESSApp_VLESSApp.bundle"
LOGO_SOURCE="$ROOT_DIR/Туанетлого.jpg"
APP_EXPORT_PATH="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME.dmg"
ZIP_PATH="$DIST_DIR/$APP_NAME.zip"
PKG_PATH="$DIST_DIR/$APP_NAME.pkg"
APP_SIGN_IDENTITY="${APP_SIGN_IDENTITY:--}"
INSTALLER_SIGN_IDENTITY="${INSTALLER_SIGN_IDENTITY:-}"
DMG_SIGN_IDENTITY="${DMG_SIGN_IDENTITY:-$APP_SIGN_IDENTITY}"

WORK_DIR="$(mktemp -d /tmp/vlessapp-release.XXXXXX)"
APP_DIR="$WORK_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
APP_ICONSET_DIR="$WORK_DIR/AppIcon.iconset"
APP_ICON="$RESOURCES_DIR/AppIcon.icns"
DMG_STAGE_DIR="$WORK_DIR/dmg"
PKG_ROOT_DIR="$WORK_DIR/pkg-root"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$DIST_DIR"
rm -rf "$APP_EXPORT_PATH"

echo "==> Building release"
swift build -c release

if [[ ! -f "$EXECUTABLE" ]]; then
  echo "Release executable not found: $EXECUTABLE" >&2
  exit 1
fi

echo "==> Preparing app bundle"
rm -rf "$DMG_PATH" "$ZIP_PATH" "$PKG_PATH"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$FRAMEWORKS_DIR"

cp "$EXECUTABLE" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

if [[ -d "$RESOURCE_BUNDLE" ]]; then
  cp -R "$RESOURCE_BUNDLE" "$RESOURCES_DIR/"
fi

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>TUANETBOX</string>
    <key>CFBundleExecutable</key>
    <string>TUANETBOX</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.tuanetbox.desktop</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>TUANETBOX</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <true/>
    <key>NSSupportsSuddenTermination</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> Generating app icon"
if [[ -f "$LOGO_SOURCE" ]]; then
  mkdir -p "$APP_ICONSET_DIR"
  sips -s format png -z 16 16     "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_16x16.png" >/dev/null
  sips -s format png -z 32 32     "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_16x16@2x.png" >/dev/null
  sips -s format png -z 32 32     "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_32x32.png" >/dev/null
  sips -s format png -z 64 64     "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_32x32@2x.png" >/dev/null
  sips -s format png -z 128 128   "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_128x128.png" >/dev/null
  sips -s format png -z 256 256   "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_128x128@2x.png" >/dev/null
  sips -s format png -z 256 256   "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_256x256.png" >/dev/null
  sips -s format png -z 512 512   "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_256x256@2x.png" >/dev/null
  sips -s format png -z 512 512   "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_512x512.png" >/dev/null
  sips -s format png -z 1024 1024 "$LOGO_SOURCE" --out "$APP_ICONSET_DIR/icon_512x512@2x.png" >/dev/null
  iconutil -c icns "$APP_ICONSET_DIR" -o "$APP_ICON"
fi

echo "==> Bundling Xray if available"
XRAY_CANDIDATES=(
  "${XRAY_EXECUTABLE:-}"
  "$ROOT_DIR/Sources/VLESSApp/Resources/xray/xray"
  "$HOME/Library/Application Support/TUANETBOX/bin/xray"
  "$HOME/Library/Application Support/VLESSApp/bin/xray"
)

for candidate in "${XRAY_CANDIDATES[@]}"; do
  if [[ -n "$candidate" && -f "$candidate" ]]; then
    mkdir -p "$RESOURCES_DIR/xray"
    cp "$candidate" "$RESOURCES_DIR/xray/xray"
    chmod +x "$RESOURCES_DIR/xray/xray"
    echo "Bundled Xray from: $candidate"
    break
  fi
done

echo "==> Cleaning bundle metadata"
xattr -cr "$APP_DIR"
xattr -dr "com.apple.FinderInfo" "$APP_DIR" 2>/dev/null || true
xattr -dr "com.apple.fileprovider.fpfs#P" "$APP_DIR" 2>/dev/null || true
xattr -dr "com.apple.provenance" "$APP_DIR" 2>/dev/null || true

echo "==> Signing app bundle"
if [[ "$APP_SIGN_IDENTITY" == "-" ]]; then
  codesign --force --deep --sign - "$APP_DIR"
else
  echo "Signing app with identity: $APP_SIGN_IDENTITY"
  codesign --force --deep --options runtime --timestamp --sign "$APP_SIGN_IDENTITY" "$APP_DIR"
fi
codesign --verify --deep --strict "$APP_DIR"

echo "==> Exporting app bundle"
ditto "$APP_DIR" "$APP_EXPORT_PATH"
xattr -cr "$APP_EXPORT_PATH"
find "$APP_EXPORT_PATH" -exec xattr -d com.apple.provenance {} \; 2>/dev/null || true
find "$APP_EXPORT_PATH" -exec xattr -d com.apple.FinderInfo {} \; 2>/dev/null || true
find "$APP_EXPORT_PATH" -exec xattr -d com.apple.fileprovider.fpfs#P {} \; 2>/dev/null || true

echo "==> Exporting ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "==> Creating PKG installer"
mkdir -p "$PKG_ROOT_DIR/Applications"
cp -R "$APP_DIR" "$PKG_ROOT_DIR/Applications/"
PKGBUILD_ARGS=(
  --root "$PKG_ROOT_DIR"
  --identifier "com.tuanetbox.desktop.pkg"
  --install-location "/"
  --version "0.1.0"
)

if [[ -n "$INSTALLER_SIGN_IDENTITY" ]]; then
  echo "Signing installer with identity: $INSTALLER_SIGN_IDENTITY"
  PKGBUILD_ARGS+=(--sign "$INSTALLER_SIGN_IDENTITY")
fi

pkgbuild "${PKGBUILD_ARGS[@]}" "$PKG_PATH" >/dev/null

echo "==> Creating DMG"
mkdir -p "$DMG_STAGE_DIR"
cp -R "$APP_DIR" "$DMG_STAGE_DIR/"
ln -s /Applications "$DMG_STAGE_DIR/Applications"

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

if [[ -n "$DMG_SIGN_IDENTITY" && "$DMG_SIGN_IDENTITY" != "-" ]]; then
  echo "Signing DMG with identity: $DMG_SIGN_IDENTITY"
  codesign --force --sign "$DMG_SIGN_IDENTITY" "$DMG_PATH"
fi

echo "==> Done"
echo "Temporary signed app: $APP_DIR"
echo "APP: $APP_EXPORT_PATH"
echo "ZIP: $ZIP_PATH"
echo "PKG: $PKG_PATH"
echo "DMG: $DMG_PATH"
