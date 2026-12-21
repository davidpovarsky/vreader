#!/bin/bash
# Hanlin's metadata parser reads Swift compatibility headers without clang
# modules. Import the app's public system superclasses and protocols first.
set -eu
arch="${CURRENT_ARCH:-}"
if [ -z "$arch" ] || [ "$arch" = undefined_arch ]; then
  arch="${ARCHS%% *}"
fi
headers="${PER_VARIANT_OBJECT_FILE_DIR:?}/$arch"
test -s "$headers/vreader-Swift.h"
scope="$(mktemp -d "$headers/AsufaMetadata.XXXXXX")"
imports="$scope/AsufaImports-Swift.h"
trap 'rm -f "$imports"; rmdir "$scope"' EXIT
printf '%s\n' '#import <PDFKit/PDFKit.h>' '#import <AuthenticationServices/AuthenticationServices.h>' > "$imports"
python3 "$SRCROOT/Vendor/HanlinSDK/Scripts/SDK/native_artifacts.py" host-nativescript
