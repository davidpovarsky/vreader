#!/usr/bin/env bash
# scripts/sync-brand.py: in sync here, detects drift, and renames from one edit.
set -euo pipefail
cd "$(dirname "$0")/../.."
tool="$PWD/scripts/sync-brand.py"
python3 "$tool" --check

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
files=(vreader/Resources/Brand.xcstrings vreader/Resources/InfoPlist.xcstrings
       vreader/SupportingFiles/Info.plist project.yml
       android/app/src/main/res/values/brand.xml android/app/src/main/res/values-iw/brand.xml
       android/app/src/main/kotlin/com/vreader/app/AppBrand.kt)
reset() { tar cf - "${files[@]}" vreader/App/*.swift | tar xf - -C "$tmp"; }
must_fail() {
  if python3 "$tool" --root "$tmp" --check >/dev/null 2>&1; then echo "FAIL: $1"; exit 1; fi
  echo "drift detected: $1"
}
edit() {
  python3 - "$tmp/$1" "$2" "$3" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
assert old in text, f"{old!r} not in {path}"
path.write_text(text.replace(old, new, 1), encoding="utf-8")
PY
}
name() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["strings"]["brand.name"]["localizations"][sys.argv[2]]["stringUnit"]["value"])' \
    vreader/Resources/Brand.xcstrings "$1"
}
en="$(name en)"; he="$(name he)"

# Each generated copy is checked.
reset; edit vreader/SupportingFiles/Info.plist "<string>$en</string>" "<string>Drift</string>"; must_fail Info.plist
reset; edit project.yml "CFBundleDisplayName: \"$en\"" "CFBundleDisplayName: Drift"; must_fail project.yml
reset; edit vreader/Resources/InfoPlist.xcstrings "$he" "Drift"; must_fail InfoPlist.xcstrings
reset; edit android/app/src/main/res/values-iw/brand.xml "$he" "Drift"; must_fail "Android label"
reset; edit android/app/src/main/kotlin/com/vreader/app/AppBrand.kt "\"$en\"" '"Drift"'; must_fail "Android constant"
reset; edit vreader/App/AppBrand.swift '"brand.name"' '"brand.missing"'; must_fail "unknown key"

# Editing only brand.name drifts, then one run renames everything.
reset
python3 - "$tmp/vreader/Resources/Brand.xcstrings" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f: catalog = json.load(f)
for language, new in (("en", "Tom & \"Jerry\""), ("he", "שם חדש")):
    catalog["strings"]["brand.name"]["localizations"][language]["stringUnit"]["value"] = new
with open(path, "w", encoding="utf-8") as f: json.dump(catalog, f, ensure_ascii=False, indent=2)
PY
must_fail "renamed brand"
python3 "$tool" --root "$tmp" >/dev/null
python3 "$tool" --root "$tmp" --check >/dev/null
if grep -nF -e "$en" -e "$he" "$tmp"/vreader/Resources/*.xcstrings "$tmp/project.yml" "$tmp/vreader/SupportingFiles/Info.plist" "$tmp"/android/app/src/main/res/values*/brand.xml "$tmp"/android/app/src/main/kotlin/com/vreader/app/AppBrand.kt; then
  echo "FAIL: old name left behind"; exit 1
fi
python3 -c 'import plistlib,sys; assert plistlib.load(open(sys.argv[1],"rb"))["CFBundleDisplayName"] == "Tom & \"Jerry\""' \
  "$tmp/vreader/SupportingFiles/Info.plist"
python3 -c 'import sys,xml.etree.ElementTree as E; assert E.parse(sys.argv[1]).findtext("string") == "Tom & \\\"Jerry\\\""' \
  "$tmp/android/app/src/main/res/values/brand.xml"
echo "PASS: sync-brand"
