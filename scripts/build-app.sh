#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${CONFIG:-release}"
APP_NAME="dem0-scene-2030"
DIST="$ROOT/dist"
APP="$DIST/${APP_NAME}.app"
MACOS_DIR="$APP/Contents/MacOS"
RES_DIR="$APP/Contents/Resources"

echo "==> Building universal ${APP_NAME} (${CONFIG})"
swift build -c "$CONFIG" --arch arm64 --arch x86_64

BIN=""
for candidate in \
  "$ROOT/.build/apple/Products/Release/${APP_NAME}" \
  "$ROOT/.build/apple/Products/$(tr '[:lower:]' '[:upper:]' <<< ${CONFIG:0:1})${CONFIG:1}/${APP_NAME}" \
  "$ROOT/.build/release/${APP_NAME}"; do
  if [[ -f "$candidate" ]]; then
    BIN="$candidate"
    break
  fi
done

if [[ -z "$BIN" ]]; then
  echo "Universal binary not found; falling back to native release build" >&2
  swift build -c "$CONFIG"
  BIN="$(swift build -c "$CONFIG" --show-bin-path)/${APP_NAME}"
fi

echo "==> Binary: $BIN"
lipo -info "$BIN" || true

echo "==> Compiling Metal shaders"
AIR_DIR="$ROOT/.build/metal"
mkdir -p "$AIR_DIR"
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
METAL_FLAGS=( -sdk macosx metal -mmacosx-version-min=13.0 -fno-fast-math -I "$ROOT/Shaders" )
xcrun "${METAL_FLAGS[@]}" -c "$ROOT/Shaders/Common.metal" -o "$AIR_DIR/Common.air"
xcrun "${METAL_FLAGS[@]}" -c "$ROOT/Shaders/Scenes.metal" -o "$AIR_DIR/Scenes.air"
xcrun "${METAL_FLAGS[@]}" -c "$ROOT/Shaders/PostProcess.metal" -o "$AIR_DIR/PostProcess.air"
xcrun -sdk macosx metallib "$AIR_DIR/Common.air" "$AIR_DIR/Scenes.air" "$AIR_DIR/PostProcess.air" -o "$AIR_DIR/default.metallib"

echo "==> Generating procedural app icon"
ICON_SWIFT="$ROOT/.build/generate-icon"
swiftc "$ROOT/scripts/generate-icon.swift" -o "$ICON_SWIFT" -framework AppKit
"$ICON_SWIFT" "$AIR_DIR/AppIcon.icns"

echo "==> Assembling ${APP}"
rm -rf "$APP"
mkdir -p "$MACOS_DIR" "$RES_DIR/Shaders"
cp "$BIN" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 1.0.3" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion 3" "$APP/Contents/Info.plist"
cp "$AIR_DIR/default.metallib" "$RES_DIR/default.metallib"
cp "$AIR_DIR/AppIcon.icns" "$RES_DIR/AppIcon.icns"
cp "$ROOT/Shaders/"*.metal "$RES_DIR/Shaders/"
echo -n "APPL????" > "$APP/Contents/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" || true
fi

echo "==> Built $APP"
