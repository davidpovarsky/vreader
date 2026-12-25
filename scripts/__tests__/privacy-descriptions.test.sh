#!/usr/bin/env bash
# Every permission text must exist in project.yml, Info.plist and in both languages:
# a missing one makes App Store Connect reject the upload (90683).
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 - <<'PY'
import json, plistlib, re
plist = plistlib.load(open("vreader/SupportingFiles/Info.plist", "rb"))
texts = {k: v for k, v in plist.items() if k.endswith("UsageDescription")}
project = {k: json.loads(v) for k, v in re.findall(
    r'^ +(NS\w+UsageDescription): (".*")$', open("project.yml", encoding="utf-8").read(), re.M)}
strings = json.load(open("vreader/Resources/InfoPlist.xcstrings", encoding="utf-8"))["strings"]
# The keys App Store Connect named when it refused build 1074.
required = {f"NS{k}UsageDescription" for k in (
    "Camera", "SpeechRecognition", "HealthShare", "HealthUpdate", "HomeKit", "Contacts",
    "LocationWhenInUse", "BluetoothAlways")}
assert required <= texts.keys(), required - texts.keys()
assert project == texts, "project.yml and Info.plist differ"
for key, text in texts.items():
    values = {l: strings[key]["localizations"][l]["stringUnit"]["value"] for l in ("en", "he")}
    assert values["en"] == text, key
    assert re.search("[א-ת]", values["he"]), key
print(f"PASS: {len(texts)} permission texts in both languages")
PY
