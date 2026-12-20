#!/usr/bin/env bash
# SwiftPM assigns both ZIPFoundation repositories the same package identity.
set -euo pipefail
cd "$(dirname "$0")/../.."
swift package --package-path Vendor/Readium dump-package | python3 -c '
import json
import sys

manifest = json.load(sys.stdin)
for dependency in manifest["dependencies"]:
    for source in dependency.get("sourceControl", []):
        if source["identity"] == "zipfoundation":
            sys.exit("Readium must leave the zipfoundation identity available to Hanlin/CoreXLSX")

targets = {target["name"]: target for target in manifest["targets"]}
name = "ReadiumZIPFoundation"
if name not in targets:
    sys.exit("Missing the original Readium ZIP module")
if not any(dep.get("byName", [None])[0] == name or dep.get("target", [None])[0] == name
           for dep in targets["ReadiumShared"]["dependencies"]):
    sys.exit("ReadiumShared must use the original local Readium ZIP target")
'
