#!/usr/bin/env bash
# Build the full production target, including every existing engine and package.
set -euo pipefail

OUTPUT="$PWD/build/readr-ipa"
DERIVED="$PWD/build/ReadrReleaseDerivedData"
mkdir -p "$OUTPUT"
git rev-parse HEAD > "$OUTPUT/commit.txt"
xcodebuild -version > "$OUTPUT/toolchain.txt"
xcodebuild build \
  -project vreader.xcodeproj -scheme vreader -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  -clonedSourcePackagesDirPath "$PWD/build/SourcePackages" \
  -skipPackagePluginValidation -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY='' DEVELOPMENT_TEAM='' \
  2>&1 | tee "$OUTPUT/build.log"

APP_PATH="$DERIVED/Build/Products/Release-iphoneos/vreader.app"
test -d "$APP_PATH"
bash scripts/verify-release-no-debugbridge.sh "$APP_PATH"
STAGING="$(mktemp -d "$PWD/build/readr-package.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/Payload"
cp -R "$APP_PATH" "$STAGING/Payload/vreader.app"
(
  cd "$STAGING"
  /usr/bin/zip -qry "$STAGING/vreader-readr-interface-ios27-unsigned.ipa" Payload
)
mv "$STAGING/vreader-readr-interface-ios27-unsigned.ipa" "$OUTPUT/vreader-readr-interface-ios27-unsigned.ipa"
shasum -a 256 "$OUTPUT/vreader-readr-interface-ios27-unsigned.ipa" > "$OUTPUT/SHA256SUMS.txt"
cp vreader.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved "$OUTPUT/Package.resolved"
