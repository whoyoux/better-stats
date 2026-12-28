#!/bin/zsh
# Builds "build/Better Stats.app" for Apple Silicon.
#
# Usage: ./build.sh            build and sign
#        ./build.sh --install  also copy it to /Applications and launch it
#
# Environment:
#   VERSION        marketing version (default: latest git tag without "v", or 0.1.0)
#   BUILD_NUMBER   build number (default: number of git commits)
#   SIGN_IDENTITY  codesign identity (default: "-", ad-hoc)
#   INSTALL_DIR    where --install puts the app (default: /Applications)
set -euo pipefail
cd "${0:A:h}"

NAME="Better Stats"
EXECUTABLE=BetterStats
BUNDLE_ID=dev.whxx.betterstats
APP="build/$NAME.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

VERSION="${VERSION:-$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "==> Building $NAME $VERSION ($BUILD_NUMBER)"
swift build -c release --arch arm64 --product "$EXECUTABLE"
BIN_DIR=$(swift build -c release --arch arm64 --show-bin-path)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"
cp assets/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleDisplayName</key><string>$NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$EXECUTABLE</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string></array>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) whoyoux. MIT License.</string>
</dict>
</plist>
PLIST
plutil -lint -s "$APP/Contents/Info.plist"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "==> Signing ad-hoc"
    codesign --force --options runtime --sign - "$APP"
else
    echo "==> Signing with: $SIGN_IDENTITY"
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"
echo "==> Built $PWD/$APP ($(du -sh "$APP" | cut -f1 | tr -d ' '))"

if [[ "${1:-}" == "--install" ]]; then
    TARGET="$INSTALL_DIR/$NAME.app"
    if [[ -e "$TARGET" ]]; then
        # Only ever replace our own app, never something else with the same name.
        INSTALLED_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$TARGET/Contents/Info.plist" 2>/dev/null || true)
        if [[ "$INSTALLED_ID" != "$BUNDLE_ID" ]]; then
            echo "error: $TARGET is a different app (${INSTALLED_ID:-no bundle id}), not replacing it" >&2
            exit 1
        fi
        pkill -f "^$TARGET/Contents/MacOS/$EXECUTABLE" || true
        rm -rf "$TARGET"
    fi
    ditto "$APP" "$TARGET"
    open "$TARGET"
    echo "==> Installed $TARGET"
fi
