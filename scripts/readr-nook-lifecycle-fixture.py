#!/usr/bin/env python3
"""Loopback-only origin and HTTP receipts for Nook article lifecycle UI tests."""

import argparse
from email.utils import formatdate
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import secrets
from threading import Lock
from time import time


class LifecycleOrigin(ThreadingHTTPServer):
    def __init__(self, port):
        super().__init__(("127.0.0.1", port), LifecycleHandler)
        self.run_id = secrets.token_hex(16)
        self.base_url = f"http://127.0.0.1:{self.server_port}/{self.run_id}"
        self.lock = Lock()
        self.scenarios = {
            name: {
                "runID": self.run_id,
                "scenario": name,
                "stage": "baseline",
                "feedRequests": 0,
                "baselineArticleResponses": 0,
                "revisedArticleResponses": 0,
                "blockedArticleResponses": 0,
                "sourceProofResponses": 0,
            }
            for name in ("reading", "source")
        }


class LifecycleHandler(BaseHTTPRequestHandler):
    def route(self):
        scope = "/" + self.server.run_id + "/"
        if not self.path.startswith(scope):
            return None, None
        scenario, separator, route = self.path[len(scope):].partition("/")
        if not separator or scenario not in self.server.scenarios:
            return None, None
        return scenario, route

    def send_body(self, status, content_type, body):
        encoded = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", f"{content_type}; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(encoded)

    def do_HEAD(self):
        # ReaderStore checks availability before WKWebView extraction.
        # A probe must not count as delivery of an article or Safari proof.
        self.do_GET()

    def send_receipt(self, receipt):
        self.send_body(200, "application/json", json.dumps(receipt, sort_keys=True))

    def do_GET(self):
        scenario, route = self.route()
        if scenario is None:
            self.send_error(404)
            return
        with self.server.lock:
            state = self.server.scenarios[scenario]
            if route == "control/receipt":
                receipt = state.copy()
            elif route == "feed.xml":
                if self.command == "GET":
                    state["feedRequests"] += 1
            elif route == "article.html":
                stage = state["stage"]
                if self.command == "GET":
                    state[f"{stage}ArticleResponses"] += 1
            elif route == "source-proof.html" and scenario == "source":
                if self.command == "GET":
                    state["sourceProofResponses"] += 1

        if route == "control/receipt":
            self.send_receipt(receipt)
        elif route == "feed.xml":
            self.send_body(200, "application/rss+xml", self.feed(scenario))
        elif route == "article.html" and stage == "blocked":
            self.send_body(503, "text/plain", "The runner temporarily disabled this fixture article.")
        elif route == "article.html":
            self.send_body(200, "text/html", self.article(scenario, stage))
        elif route == "companion.html":
            self.send_body(200, "text/html", self.article(scenario, "baseline", companion=True))
        elif route == "source-proof.html" and scenario == "source":
            self.send_body(200, "text/html", "<!doctype html><h1>Nook lifecycle source verified</h1>")
        else:
            self.send_error(404)

    def do_POST(self):
        scenario, route = self.route()
        allowed = {"control/revised": ("baseline", "revised"), "control/blocked": ("revised", "blocked")}
        if scenario != "reading" or route not in allowed:
            self.send_error(404)
            return
        previous, next_stage = allowed[route]
        with self.server.lock:
            state = self.server.scenarios[scenario]
            if state["stage"] != previous:
                receipt = None
            else:
                state["stage"] = next_stage
                receipt = state.copy()
        if receipt is None:
            self.send_error(409, "Unexpected fixture stage")
        else:
            self.send_receipt(receipt)

    def feed(self, scenario):
        base = self.server.base_url + "/" + scenario
        name = f"Nook Lifecycle {scenario.capitalize()}"
        now = time()
        return f"""<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel>
<title>{name} Feed {self.server.run_id}</title>
<link>https://localhost</link>
<description>Runner-owned Nook RSS fixture.</description>
<item><title>{name} Article</title><link>{base}/article.html</link>
<guid isPermaLink="false">nook-lifecycle-article</guid><pubDate>{formatdate(now, usegmt=True)}</pubDate>
<description>Initial RSS summary without the extracted reader marker.</description></item>
<item><title>{name} Companion</title><link>{base}/companion.html</link>
<guid isPermaLink="false">nook-lifecycle-companion</guid><pubDate>{formatdate(now - 3_600, usegmt=True)}</pubDate>
<description>Companion row retained when the other article is removed.</description></item>
</channel></rss>
"""

    def article(self, scenario, stage, companion=False):
        name = f"Nook Lifecycle {scenario.capitalize()}"
        title = name + (" Companion" if companion else " Article")
        marker = "Nook lifecycle revision two" if stage == "revised" else "Nook lifecycle revision one"
        details = (
            "The library followed a local feed with a stable article identity and opened its complete story. "
            "The reader needs enough coherent text to identify the main paragraphs without using the feed summary."
        )
        paragraphs = "".join(f"<p>Fixture paragraph {index}. {details}</p>" for index in range(1, 9))
        link = '<p><a href="source-proof.html">Open Nook lifecycle source proof</a></p>' if scenario == "source" else ""
        return (
            f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{title}</title></head>'
            f"<body><main><article><h1>{title}</h1><p>{marker}. {details}</p>{link}{paragraphs}</article></main>"
            "</body></html>"
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=0)
    args = parser.parse_args()
    with LifecycleOrigin(args.port) as server:
        print(server.base_url, flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
