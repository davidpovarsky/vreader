#!/usr/bin/env python3
"""Loopback-only fixtures for the real Readr provider/catalog UI gates.

The native runner owns this foreground process and its exact PID. No app state
or credentials are read. The PDF must match the already staged 40-page fixture.
"""

import argparse
import hashlib
import json
import os
import signal
import threading
import time
import uuid
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PDF_SHA256 = "13b0ba400b9584755da4c34bd0d725563e24d361291f48fec559a49bdeb2c1d3"
PROFILE_MODEL = "readr-ui-provider-model"
PROFILE_KEY = "readr-ui-fixture-key"
CATALOG_TITLE = "Readr Lifecycle Catalog"
BOOK_TITLE = "Readr Catalog Lifecycle PDF"


def utc_now():
    return datetime.now(timezone.utc).isoformat()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pdf", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--max-seconds", type=int, default=1800)
    args = parser.parse_args()
    if not 30 <= args.max_seconds <= 3600:
        parser.error("--max-seconds must be between 30 and 3600")
    pdf = args.pdf.read_bytes()
    if hashlib.sha256(pdf).hexdigest() != PDF_SHA256 or not pdf.startswith(b"%PDF-"):
        parser.error("--pdf must be the exact staged readr-text-40-pages.pdf")
    args.output_dir.mkdir(parents=True, exist_ok=False)
    run_id = uuid.uuid4().hex
    prefix = "/" + run_id
    lock = threading.RLock()
    stopped = threading.Event()
    attempts = []
    releases = {}
    counters = {"feedRequests": 0, "pdfDownloads": 0, "pdfBytesSent": 0}
    started = utc_now()
    stop_reason = "time-limit"

    def publish_json(filename, payload):
        temporary = args.output_dir / (filename + ".tmp")
        temporary.write_text(json.dumps(payload, indent=2) + "\n")
        temporary.replace(args.output_dir / filename)

    def record(kind, **fields):
        # Only fixture metadata is recorded: never headers, keys or request text.
        with lock:
            event = {"at": utc_now(), "kind": kind, **fields}
            with (args.output_dir / "requests.jsonl").open("a", encoding="utf-8") as output:
                output.write(json.dumps(event, sort_keys=True) + "\n")

    def state():
        with lock:
            return {"protocolVersion": 1, "runID": run_id, "pdfSHA256": PDF_SHA256,
                    **counters, "providerAttempts": [dict(item) for item in attempts]}

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *_):
            pass

        def reply(self, status, payload=b"", content_type="application/json"):
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(payload)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            try:
                self.wfile.write(payload)
                return True
            except (BrokenPipeError, ConnectionResetError):
                return False

        def json_reply(self, status, payload):
            return self.reply(status, json.dumps(payload, sort_keys=True).encode())

        def route(self):
            if not self.path.startswith(prefix + "/"):
                return None
            return self.path[len(prefix):]

        def do_GET(self):
            route = self.route()
            if route == "/control/state":
                self.json_reply(200, state())
            elif route == "/catalog/feed.xml":
                body = (f'<?xml version="1.0" encoding="utf-8"?>'
                        f'<feed xmlns="http://www.w3.org/2005/Atom" '
                        f'xmlns:opds="http://opds-spec.org/2010/catalog">'
                        f'<title>{CATALOG_TITLE}</title><id>urn:readr:lifecycle:{run_id}</id>'
                        f'<updated>2026-11-30T00:00:00Z</updated><entry>'
                        f'<title>{BOOK_TITLE}</title><id>urn:readr:lifecycle:pdf</id>'
                        f'<updated>2026-11-30T00:00:00Z</updated>'
                        f'<author><name>Readr UI fixture</name></author>'
                        f'<link rel="http://opds-spec.org/acquisition/open-access" '
                        f'href="../pdf/readr-text-40-pages.pdf" type="application/pdf"/>'
                        f'</entry></feed>').encode()
                with lock:
                    counters["feedRequests"] += 1
                record("opds-feed")
                self.reply(200, body, "application/atom+xml;profile=opds-catalog;kind=acquisition")
            elif route == "/pdf/readr-text-40-pages.pdf":
                sent = self.reply(200, pdf, "application/pdf")
                with lock:
                    if sent:
                        counters["pdfDownloads"] += 1
                        counters["pdfBytesSent"] += len(pdf)
                record("pdf-download", complete=sent, bytes=len(pdf), sha256=PDF_SHA256)
            else:
                self.json_reply(404, {"error": "unknown fixture route"})

        def do_POST(self):
            route = self.route()
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self.json_reply(400, {"error": "invalid request length"})
                return
            if not 0 <= length <= 16384:
                self.close_connection = True
                self.json_reply(413, {"error": "fixture request too large"})
                return
            raw = self.rfile.read(length)
            if route and route.startswith("/control/provider/") and route.endswith("/release"):
                try:
                    number = int(route.split("/")[3])
                except (IndexError, ValueError):
                    self.json_reply(400, {"error": "invalid attempt"})
                    return
                with lock:
                    release = releases.get(number)
                    if release:
                        attempts[number - 1]["released"] = True
                        release.set()
                self.json_reply(200 if release else 404, {"released": release is not None})
                return
            if route != "/provider/v1/chat/completions":
                self.json_reply(404, {"error": "unknown fixture route"})
                return
            try:
                body = json.loads(raw)
            except (ValueError, UnicodeDecodeError):
                self.json_reply(400, {"error": "invalid fixture request"})
                return
            valid = (isinstance(body, dict) and body.get("model") == PROFILE_MODEL
                     and self.headers.get("Authorization") == "Bearer " + PROFILE_KEY)
            with lock:
                number = len(attempts) + 1
                release = threading.Event()
                releases[number] = release
                item = {"number": number, "validFixtureRequest": valid,
                        "waiting": True, "released": False, "completed": False}
                attempts.append(item)
            record("provider-request", number=number, validFixtureRequest=valid)
            # The XCTest control handshake releases the real request only after
            # observing the disabled native Test Connection button. A missing
            # handshake fails within 45 seconds instead of hanging the server.
            released = release.wait(45)
            marker = (f"readr-provider-attempt-{number}" if valid and released and not stopped.is_set()
                      else "readr-fixture-invalid-or-unreleased-request")
            self.json_reply(400, {"error": {"message": marker}})
            with lock:
                item.update(waiting=False, completed=True, responseMarker=marker)
            record("provider-response", number=number, marker=marker, status=400)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    server.timeout = 0.5
    base = f"http://127.0.0.1:{server.server_port}{prefix}"
    ready = {"protocolVersion": 1, "runID": run_id, "pid": os.getpid(),
             "baseURL": base, "providerBaseURL": base + "/provider/v1",
             "opdsURL": base + "/catalog/feed.xml", "pdfSHA256": PDF_SHA256,
             "pdfBytes": len(pdf), "startedAt": started}
    publish_json("ready.json", ready)

    def stop(signum=None, *_):
        nonlocal stop_reason
        if signum is not None:
            stop_reason = signal.Signals(signum).name
        stopped.set()
        with lock:
            for release in releases.values():
                release.set()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    deadline = time.monotonic() + args.max_seconds
    print(json.dumps(ready, sort_keys=True), flush=True)
    try:
        while not stopped.is_set() and time.monotonic() < deadline:
            server.handle_request()
    finally:
        stop()
        server.server_close()
        receipt = {**ready, **state(), "finishedAt": utc_now(),
                   "stopReason": stop_reason}
        publish_json("receipt.json", receipt)


if __name__ == "__main__":
    main()
