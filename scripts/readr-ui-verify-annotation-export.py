#!/usr/bin/env python3
"""Check only the synthetic Notes fixture export after XCTest has stopped.

The UI case invokes the real exporter. This separate host gate reads its
known generated file, proving persisted edits and nil-note semantics rather
than treating a share-button tap as proof of correct export contents.
"""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import uuid


def main() -> None:
    udid, output_path, started = sys.argv[1:]
    output = Path(output_path)
    container = Path(subprocess.check_output(
        ["xcrun", "simctl", "get_app_container", udid, "com.vreader.app", "data"],
        text=True,
    ).strip())
    source = container / "tmp" / "annotations-export.json"
    stat = source.stat()
    assert stat.st_mtime >= int(started), "Reject an export from an earlier test invocation"
    assert 0 < stat.st_size < 1024 * 1024, "Expected a small synthetic two-record JSON export"
    data = source.read_bytes()
    payload = json.loads(data)
    records = payload["annotations"]
    assert len(records) == 2, "Exactly the real highlight and standalone note must be exported"
    highlights = [record for record in records if record["type"] == "highlight"]
    notes = [record for record in records if record["type"] == "note"]
    assert len(highlights) == len(notes) == 1
    highlight, note = highlights[0], notes[0]
    assert highlight["selectedText"] == "This is the first paragraph of the first chapter"
    assert highlight["color"] == "yellow"
    assert highlight.get("note") is None, "Whitespace must persist as nil, not an empty note"
    assert note["note"] == "Readr standalone note saved through the library editor"
    assert uuid.UUID(highlight["id"]) != uuid.UUID(note["id"])
    destination = output / "annotations-export.json"
    destination.write_bytes(data)
    result = {
        "result": "passed",
        "artifact": destination.name,
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "recordCount": len(records),
        "highlightCount": len(highlights),
        "standaloneNoteCount": len(notes),
        "savedStandaloneVerified": True,
        "clearedHighlightNoteIsNil": True,
    }
    (output / "annotation-export-verification.json").write_text(
        json.dumps(result, indent=2) + "\n"
    )
    print(json.dumps(result))


if __name__ == "__main__":
    main()
