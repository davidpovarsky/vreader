#!/usr/bin/env bash
# Hanlin is built in C++ mode. Both the app and @testable importers need it.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 - <<'PY'
from pathlib import Path
import re

spec = Path("project.yml").read_text()
pbx = Path("vreader.xcodeproj/project.pbxproj").read_text()
configs = re.findall(r"isa = XCBuildConfiguration;\s*buildSettings = \{(.*?)\n\s*\};\s*name = (\w+);", pbx, re.S)
for target, bundle in (("vreader", "$(VREADER_APP_BUNDLE_IDENTIFIER)"), ("vreaderTests", "com.vreader.tests")):
    body = re.search(rf"^  {target}:\n((?:    .*\n|\n)*)", spec, re.M)[1]
    matches = [(fields, name) for fields, name in configs if
               re.search(rf'PRODUCT_BUNDLE_IDENTIFIER = "?{re.escape(bundle)}"?;', fields)]
    if sorted(name for _, name in matches) != ["Debug", "Release"]:
        raise SystemExit(f"{target}: expected Debug and Release configurations")
    for key, value in (("SWIFT_OBJC_INTEROP_MODE", "objcxx"), ("CLANG_CXX_LANGUAGE_STANDARD", "gnu++20")):
        if not re.search(rf'^        {key}: "?{re.escape(value)}"?$', body, re.M):
            raise SystemExit(f"{target}: missing {key}={value} in project.yml")
        for fields, name in matches:
            if not re.search(rf'{key} = "?{re.escape(value)}"?;', fields):
                raise SystemExit(f"{target} {name}: missing {key}={value} in project.pbxproj")
print("Navon C++ interop verified for app and unit tests (Debug and Release)")
PY
