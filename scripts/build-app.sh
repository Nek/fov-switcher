#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
DIST_DIR="$PROJECT_DIR/dist"
DIST_APP="$DIST_DIR/FoV Switcher.app"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fov-switcher-build.XXXXXX")"
STAGING_APP="$STAGING_DIR/FoV Switcher.app"
ICON_SOURCE="$PROJECT_DIR/Resources/FoVSwitcher.svg"
ICON_MASTER="$STAGING_DIR/FoVSwitcher-1024.png"
ICONSET_DIR="$STAGING_DIR/FoVSwitcher.iconset"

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

if command -v magick >/dev/null 2>&1; then
    magick -background none "$ICON_SOURCE" -resize 1024x1024 \
        -depth 8 -define png:color-type=6 "$ICON_MASTER"
elif command -v qlmanage >/dev/null 2>&1; then
    QUICKLOOK_DIR="$STAGING_DIR/quicklook"
    mkdir -p "$QUICKLOOK_DIR"
    qlmanage -t -s 1024 -o "$QUICKLOOK_DIR" "$ICON_SOURCE" >/dev/null
    install -m 644 "$QUICKLOOK_DIR/FoVSwitcher.svg.png" "$ICON_MASTER"
else
    echo "Building the icon requires ImageMagick or macOS Quick Look." >&2
    exit 1
fi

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

swift "$PROJECT_DIR/scripts/make-icns.swift" "$ICONSET_DIR" \
    "$STAGING_APP/Contents/Resources/FoVSwitcher.icns"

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
