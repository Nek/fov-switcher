#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
DIST_DIR="$PROJECT_DIR/dist"
DIST_APP="$DIST_DIR/FoV Switcher.app"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fov-switcher-build.XXXXXX")"
STAGING_APP="$STAGING_DIR/FoV Switcher.app"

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
