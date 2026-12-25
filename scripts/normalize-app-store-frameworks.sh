#!/usr/bin/env bash
# App Store Connect rejects the prebuilt libssh2 that comes with the Hanlin SDK:
# its arm64e slice was built with an old SDK (91011) and its Info.plist holds the
# unreplaced placeholder "ios_version_min" (90066). Same correction as Hanlin's own
# testflight.yml. Run on the .xcarchive after archiving and before -exportArchive.
#
# Usage: scripts/normalize-app-store-frameworks.sh App.xcarchive "Signing identity"
set -euo pipefail
ARCHIVE="$1"; IDENTITY="$2"
APP=$(find "$ARCHIVE/Products/Applications" -maxdepth 1 -name "*.app" -print -quit)
FRAMEWORK="$APP/Frameworks/libssh2.framework"
BINARY="$FRAMEWORK/libssh2"
test -f "$BINARY"

if lipo -archs "$BINARY" | grep -qw arm64e; then
    lipo -remove arm64e -output "$BINARY.arm64" "$BINARY"
    mv "$BINARY.arm64" "$BINARY"
    chmod 755 "$BINARY"
fi
plutil -replace MinimumOSVersion -string 26.0 "$FRAMEWORK/Info.plist"
test "$(lipo -archs "$BINARY" | xargs)" = arm64

# The framework changed, so its seal and the app's seal over it must be renewed.
codesign --force --sign "$IDENTITY" --timestamp=none "$FRAMEWORK"
codesign --force --sign "$IDENTITY" --timestamp=none --preserve-metadata=identifier,entitlements,flags "$APP"
codesign --verify --deep --strict "$APP"
echo "OK: libssh2 is arm64 only, minimum iOS 26.0, app signature valid"
