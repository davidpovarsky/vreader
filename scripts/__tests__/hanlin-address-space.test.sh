#!/usr/bin/env bash
# Hanlin's embedded Node stops the app on a device without this entitlement, and the
# simulator never shows it. Pass a built .app to check its signature as well.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 - "${1:-}" <<'PY'
import plistlib, re, subprocess, sys
KEY = "com.apple.developer.kernel.extended-virtual-addressing"
PATH = "vreader/SupportingFiles/VReader.entitlements"
with open(PATH, "rb") as file:
    assert plistlib.load(file).get(KEY) is True, f"{PATH} lost {KEY}"
assert f"CODE_SIGN_ENTITLEMENTS: {PATH}" in open("project.yml", encoding="utf-8").read(), "project.yml"
project = open("vreader.xcodeproj/project.pbxproj", encoding="utf-8").read()
apps = [s for s in re.findall(r"buildSettings = \{(.*?)\n\t\t\t\};", project, re.S)
        if "VREADER_APP_BUNDLE_IDENTIFIER = " in s]
assert len(apps) == 2, f"expected Debug and Release, found {len(apps)}"
assert all(f"CODE_SIGN_ENTITLEMENTS = {PATH};" in s for s in apps), "project.pbxproj"
if sys.argv[1]:
    signed = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", sys.argv[1]],
                            check=True, capture_output=True).stdout
    assert signed and plistlib.loads(signed).get(KEY) is True, f"{sys.argv[1]} is signed without {KEY}"
print("PASS: address space entitlement")
PY
