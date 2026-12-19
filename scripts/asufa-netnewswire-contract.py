"""Offline source, localization and ReaderStore contract checks for the iOS adapter."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
sources = Path("Vendor/NookKit/Sources")
ui = sources / "NookReaderUI"
nnw = root / ui / "NetNewsWire"
ref = sys.argv[1] if len(sys.argv) > 1 else "HEAD"


def read(path):
    return subprocess.check_output(["git", "show", f"{ref}:{path}"], cwd=root, text=True)


# Exact upstream git blob IDs at iOS-7.4-7252. These files are used unchanged.
for name, oid in {
    "MultilineUILabelSizer.swift": "cc4f2da5b5dee1b2d88000e38f0544d31daa3408",
    "SingleLineUILabelSizer.swift": "5d63eca4faacf37016f1d9e73fae2700c089c959",
    "StringSize+Extensions.swift": "a6cbfe4741b62f7f309174db387d3592924a4008",
}.items():
    data = (nnw / name).read_bytes()
    assert hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest() == oid, name

source = (nnw / "NetNewsWireSource.swift").read_text()
assert "Copyright (c) 2002-2025 Brent Simmons" in source
assert "THE SOFTWARE IS PROVIDED" in source
workspace = (nnw / "NetNewsWireWorkspace.swift").read_text()
reader = (nnw / "NNWDetail.swift").read_text()
store = read(sources / "NookKit/ReaderStore.swift")
code = workspace + reader
members = set(re.findall(r"\bstore\.(\w+)", code))
for member in members:
    assert re.search(rf"public (?:private\(set\) )?(?:func|var|let) {member}\b", store), member
assert {"ensureReaderContent", "readerContentState", "articleReadingProgress",
        "setArticleReadingProgress", "retryReaderContent", "retainArticle",
        "setStarred", "setRead", "saveOffline", "saveLink"} <= members
assert "ReaderStore.shared" not in code and "TabView(" not in code
assert "guard restored, range > 0" in reader
assert "case .failed, .gone:" in reader and "ReaderUnavailableNotice(" in reader
assert "allowsContentJavaScript = false" in (nnw / "NNWArticleWebView.swift").read_text()
strings = json.loads(read(ui / "Localizable.xcstrings"))["strings"]
keys = set(re.findall(r'(?:String\(localized: |Text\()"([^"]+)", bundle: \.module', code))
for key in keys:
    for language in ("he", "en"):
        if language == "en" and "en" not in strings[key]["localizations"]:
            assert key.isascii()  # Source language uses the English key.
            continue
        assert strings[key]["localizations"][language]["stringUnit"]["value"].strip(), (key, language)
print(f"PASS {ref}: 3 upstream blobs, {len(members)} ReaderStore members, {len(keys)} HE/EN keys")
