#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
DIST_DIR="$PROJECT_DIR/dist"
DIST_APP="$DIST_DIR/FoV Switcher.app"
ICON_SOURCE="$PROJECT_DIR/Resources/FoVSwitcher.svg"
SOURCE_APP_VERSION="$(/usr/libexec/PlistBuddy -c \
    'Print :CFBundleShortVersionString' "$PROJECT_DIR/Resources/Info.plist")"
SOURCE_BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c \
    'Print :CFBundleVersion' "$PROJECT_DIR/Resources/Info.plist")"
APP_VERSION="${APP_VERSION:-$SOURCE_APP_VERSION}"
APP_BUILD_NUMBER="${APP_BUILD_NUMBER:-$SOURCE_BUILD_NUMBER}"

if [[ ! "$APP_VERSION" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "Invalid app version '$APP_VERSION'; expected canonical Major.Minor.Patch." >&2
    exit 1
fi

if [[ ! "$APP_BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "Invalid build number '$APP_BUILD_NUMBER'; expected a positive integer." >&2
    exit 1
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fov-switcher-build.XXXXXX")"
STAGING_APP="$STAGING_DIR/FoV Switcher.app"
ICON_MASTER="$STAGING_DIR/FoVSwitcher-1024.png"
ICONSET_DIR="$STAGING_DIR/FoVSwitcher.iconset"
ICON_OUTPUT="$STAGING_APP/Contents/Resources/FoVSwitcher.icns"

cleanup() {
    rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

mkdir -p "$BUILD_DIR/module-cache" "$BUILD_DIR/swiftpm-cache"
export CLANG_MODULE_CACHE_PATH="$BUILD_DIR/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$BUILD_DIR/swiftpm-cache"

swift build \
    --package-path "$PROJECT_DIR" \
    --disable-sandbox \
    --configuration release \
    --product FoVSwitcher

BIN_DIR="$(swift build \
    --package-path "$PROJECT_DIR" \
    --disable-sandbox \
    --configuration release \
    --show-bin-path)"

mkdir -p "$STAGING_APP/Contents/MacOS" "$STAGING_APP/Contents/Resources"
install -m 755 "$BIN_DIR/FoVSwitcher" "$STAGING_APP/Contents/MacOS/FoVSwitcher"
install -m 644 "$PROJECT_DIR/Resources/Info.plist" "$STAGING_APP/Contents/Info.plist"

/usr/libexec/PlistBuddy -c \
    "Set :CFBundleShortVersionString $APP_VERSION" \
    "$STAGING_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c \
    "Set :CFBundleVersion $APP_BUILD_NUMBER" \
    "$STAGING_APP/Contents/Info.plist"

QUICKLOOK_DIR="$STAGING_DIR/quicklook"
mkdir -p "$QUICKLOOK_DIR"
qlmanage -t -s 1024 -o "$QUICKLOOK_DIR" "$ICON_SOURCE" >/dev/null
install -m 644 "$QUICKLOOK_DIR/FoVSwitcher.svg.png" "$ICON_MASTER"

mkdir -p "$ICONSET_DIR"
while read -r output_name pixel_size; do
    sips -z "$pixel_size" "$pixel_size" "$ICON_MASTER" \
        --out "$ICONSET_DIR/$output_name" >/dev/null
done <<'ICON_SIZES'
icon_16x16.png 16
icon_16x16@2x.png 32
icon_32x32.png 32
icon_32x32@2x.png 64
icon_128x128.png 128
icon_128x128@2x.png 256
icon_256x256.png 256
icon_256x256@2x.png 512
icon_512x512.png 512
icon_512x512@2x.png 1024
ICON_SIZES

iconutil --convert icns --output "$ICON_OUTPUT" "$ICONSET_DIR"

codesign --force --sign - --timestamp=none "$STAGING_APP"
codesign --verify --deep --strict --verbose=2 "$STAGING_APP"

mkdir -p "$DIST_DIR"
if [[ "$DIST_APP" != "$PROJECT_DIR/dist/FoV Switcher.app" ]]; then
    echo "Refusing unexpected output path: $DIST_APP" >&2
    exit 1
fi
rm -rf "$DIST_APP"
mv "$STAGING_APP" "$DIST_APP"

echo "$DIST_APP"
