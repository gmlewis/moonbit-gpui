#!/bin/sh
# Build a macOS .app bundle for one of the example apps.
#
# A bare executable shows a generic icon in the Dock and is treated as an
# "exec" rather than an app. This script wraps the binary in a proper
# bundle (Info.plist + AppIcon.icns generated from the mascot) so the
# examples look and behave like real apps.
#
# Usage: tools/make-app.sh <example-dir> <App Name> <bundle-id> <binary-name>
# Example: tools/make-app.sh examples/demo "MoonBit GPUI Demo" io.github.gmlewis.moonbit-gpui.demo demo
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

EXAMPLE_DIR=$1
APP_NAME=$2
BUNDLE_ID=$3
BIN_NAME=$4

case "$(uname -s)" in
  Darwin) ;;
  *)
    echo "make-app.sh: macOS-only (the example apps are macOS apps today)" >&2
    exit 1
    ;;
esac

SHIM_LIB_DIR="native/gpui_shim/target/release"
SRC_BINARY="_build/native/debug/build/$EXAMPLE_DIR/${BIN_NAME}.exe"
ICON_SRC="assets/moonbit-gpui-mascot.png"
APPS_DIR="_build/apps"
APP="$APPS_DIR/$APP_NAME.app"

if [ ! -f "$SRC_BINARY" ]; then
  echo "make-app.sh: $SRC_BINARY not found — run 'moon build --target native' first" >&2
  exit 1
fi

# Build the icon set with sips + iconutil.
ICONSET="$APPS_DIR/$APP_NAME.iconset"
rm -rf "$ICONSET" "$APP"
mkdir -p "$ICONSET"
for SIZE in 16 32 128 256 512; do
  sips -z $SIZE $SIZE "$ICON_SRC" --out "$ICONSET/icon_${SIZE}x${SIZE}.png" >/dev/null
  DOUBLE=$((SIZE * 2))
  sips -z $DOUBLE $DOUBLE "$ICON_SRC" --out "$ICONSET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APPS_DIR/AppIcon.icns" >/dev/null
rm -rf "$ICONSET"

# Assemble the bundle.
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SRC_BINARY" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"
mv "$APPS_DIR/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.developer-tools</string>
</dict>
</plist>
EOF

# Ad-hoc sign so Gatekeeper doesn't block the local build.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "built $APP"
