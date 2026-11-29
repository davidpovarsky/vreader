#!/usr/bin/env python3
"""Verify three real TXT render-probe checkpoints only after XCTest stops.

The app's existing txt-content command reads the active post-conversion render
probe. Never substitute the backing file or AX readiness value for that text.
A successful official XCTest summary alone does not satisfy this content gate.
"""
from datetime import datetime
from pathlib import Path
import hashlib
import json
import math
import re
import subprocess
import sys
import time
import uuid

SCHEMA = "readr-txt-rendered-checkpoints-v2"
SELECTOR = "vreaderUITests/ReadrInterfacePanelTests/testTXTEmptyContentsHandsOffToRealSearchAndRetainsReader"
PHASES = ("initial", "after-cancel", "after-hidden-chrome")
READINESS = re.compile(r"restoredOffset:[0-9]+(?: chapterMode:true chapters:[0-9]+)?")


def main() -> None:
    udid, output_path, started, attachments_path = sys.argv[1:]
    started_epoch = float(started)
    output = Path(output_path)
    attachments = Path(attachments_path)
    candidates = []
    for path in sorted(attachments.glob("*.txt")):
        if not 0 < path.stat().st_size < 65536:
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (UnicodeError, json.JSONDecodeError):
            continue
        if isinstance(payload, dict) and payload.get("schema") == SCHEMA:
            candidates.append((path, payload))
    assert len(candidates) == 1, "Require the current case's one real checkpoint attachment"
    manifest_path, manifest = candidates[0]
    assert manifest["testSelector"] == SELECTOR
    run_id = str(uuid.UUID(manifest["runID"]))
    assert run_id.upper() == manifest["runID"], "Expected the test's canonical UUID string"
    checkpoints = manifest["checkpoints"]
    assert len(checkpoints) == 3
    assert tuple(item["phase"] for item in checkpoints) == PHASES
    container = Path(subprocess.check_output(
        ["xcrun", "simctl", "get_app_container", udid, "com.vreader.app", "data"],
        text=True, timeout=20,
    ).strip())
    cache = container / "Library/Caches/DebugBridge"
    artifact_dir = output / "txt-rendered-probes"
    artifact_dir.mkdir(parents=True, exist_ok=True)
    identities = []
    fingerprints = set()
    text_hashes = set()
    readiness_values = set()
    process_ids = set()
    previous_end = started_epoch
    for index, checkpoint in enumerate(checkpoints, 1):
        requested = checkpoint["requestedAt"]
        captured = checkpoint["capturedAt"]
        assert math.isfinite(requested) and math.isfinite(captured)
        assert previous_end <= requested <= captured <= time.time()
        previous_end = captured
        assert checkpoint["readerIdentifier"] == "txtReaderContainer"
        assert READINESS.fullmatch(checkpoint["readerValue"])
        readiness_values.add(checkpoint["readerValue"])
        process_before = checkpoint["processIDBefore"]
        process_after = checkpoint["processIDAfter"]
        assert type(process_before) is int and type(process_after) is int
        assert process_before > 0 and process_after == process_before, (
            "System URL delivery must preserve the actual application process", checkpoint["phase"],
        )
        process_ids.add(process_before)
        destination = checkpoint["destination"]
        assert destination == f"readr-txt-{manifest['runID']}-{index}.json"
        assert re.fullmatch(r"[A-Za-z0-9._-]{1,64}", destination)
        source = cache / destination
        assert source.is_file() and not source.is_symlink(), destination
        stat = source.stat()
        assert 0 < stat.st_size < 1024 * 1024, "Expected a small synthetic TXT render payload"
        written_ns = stat.st_mtime_ns
        assert math.floor(requested * 1_000_000_000) <= written_ns <= math.ceil(captured * 1_000_000_000), (
            "The output must have been written during its phase, not delayed until a later checkpoint",
            destination, requested, written_ns, captured,
        )
        data = source.read_bytes()
        payload = json.loads(data)
        assert "error" not in payload and payload.get("available") is True
        assert str(payload.get("format", "")).lower() == "txt"
        fingerprint = payload["fingerprintKey"]
        assert isinstance(fingerprint, str) and fingerprint
        fingerprints.add(fingerprint)
        text = payload["text"]
        assert isinstance(text, str) and "Paragraph 1:" in text, checkpoint["phase"]
        text_hash = hashlib.sha256(text.encode("utf-8")).hexdigest()
        text_hashes.add(text_hash)
        ts = datetime.fromisoformat(payload["ts"].replace("Z", "+00:00"))
        assert ts.tzinfo is not None
        assert math.floor(requested) <= ts.timestamp() <= math.floor(captured)
        (artifact_dir / destination).write_bytes(data)
        identities.append({
            "phase": checkpoint["phase"], "artifact": "txt-rendered-probes/" + destination,
            "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "rendered_text_sha256": text_hash, "paragraph1_verified": True,
            "requested_epoch": requested, "written_epoch_ns": written_ns,
            "captured_epoch": captured, "probe_timestamp": payload["ts"],
            "process_id_before": process_before, "process_id_after": process_after,
        })
    assert len(fingerprints) == len(text_hashes) == len(readiness_values) == len(process_ids) == 1
    (output / "txt-rendered-checkpoints.json").write_bytes(manifest_path.read_bytes())
    result = {
        "result": "passed", "test_selector": SELECTOR, "checkpoint_count": 3,
        "witness": "Existing active TXT reader post-conversion render probe",
        "same_fingerprint": True, "same_rendered_text": True, "same_readiness_metadata": True,
        "same_application_process": True, "process_identifier": next(iter(process_ids)),
        "all_paragraph1_checks_passed": True, "all_phase_write_windows_verified": True,
        "checkpoints": identities,
    }
    (output / "txt-rendered-content-verification.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))


if __name__ == "__main__":
    main()
