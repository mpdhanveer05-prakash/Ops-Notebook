#!/usr/bin/env python3
"""receiver.py - deploy-notification webhook receiver for Brewbase (C05-LAB14 reference solution).

Run:  WEBHOOK_SECRET=lab-webhook-secret SINK_URL=http://127.0.0.1:8142/hook python receiver.py
Listens on 127.0.0.1:$PORT (default 8141). POST /webhook accepts GitHub-style deliveries:
verify signature (401) -> refuse repeated delivery ids (409) -> queue (202) -> a worker thread posts to the chat sink.
"""
import hashlib
import hmac
import logging
import os
import queue
import threading
import time

import requests
from flask import Flask, jsonify, request

SECRET = os.environ.get("WEBHOOK_SECRET", "")
SINK_URL = os.environ.get("SINK_URL", "http://127.0.0.1:8142/hook")
log = logging.getLogger("receiver")

app = Flask(__name__)
work_queue = queue.Queue()
seen_deliveries = set()
seen_lock = threading.Lock()


def signature_ok(body: bytes, header: str) -> bool:
    """True if header is 'sha256=<hex>' and matches HMAC-SHA256(SECRET, body); constant-time comparison."""
    if not header or not header.startswith("sha256="):
        return False
    expected = "sha256=" + hmac.new(SECRET.encode(), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, header)


def format_message(event: str, payload: dict) -> str:
    if event == "push":
        branch = payload["ref"].rsplit("/", 1)[-1]
        return (f"push to {branch} by {payload['pusher']['name']}: "
                f"{len(payload['commits'])} commit(s), head {payload['after'][:7]}")
    run = payload["workflow_run"]
    return f"workflow '{run['name']}' on {run['head_branch']}: {run['conclusion']} (run {run['run_number']})"


def post_to_sink(text: str, attempts: int = 4) -> bool:
    for attempt in range(attempts):
        try:
            resp = requests.post(SINK_URL, json={"text": text}, timeout=(3.05, 5))
            if resp.status_code < 500:
                return resp.ok
        except requests.RequestException as exc:
            log.warning("sink unreachable: %s", type(exc).__name__)
        time.sleep(0.2 * 2 ** attempt)
    log.error("gave up posting: %s", text)
    return False


def worker():
    while True:
        event, payload = work_queue.get()
        try:
            post_to_sink(format_message(event, payload))
        except Exception:                           # the worker must never die on one bad event
            log.exception("could not process a %s event", event)
        finally:
            work_queue.task_done()


threading.Thread(target=worker, daemon=True).start()


@app.post("/webhook")
def webhook():
    body = request.get_data()                       # raw bytes, before any JSON parsing
    if not signature_ok(body, request.headers.get("X-Hub-Signature-256", "")):
        return jsonify(error="invalid signature"), 401
    delivery = request.headers.get("X-GitHub-Delivery", "")
    if not delivery:
        return jsonify(error="missing X-GitHub-Delivery"), 400
    with seen_lock:                                 # check-and-add must be one atomic step
        if delivery in seen_deliveries:
            return jsonify(status="duplicate"), 409
        seen_deliveries.add(delivery)
    event = request.headers.get("X-GitHub-Event", "")
    if event == "ping":
        return jsonify(status="pong"), 200
    if event not in ("push", "workflow_run"):
        return jsonify(status="ignored"), 202
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify(error="body is not a JSON object"), 400
    work_queue.put((event, payload))
    return jsonify(status="queued"), 202


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    if not SECRET:
        raise SystemExit("set WEBHOOK_SECRET (the lab value is lab-webhook-secret)")
    app.run(host="127.0.0.1", port=int(os.environ.get("PORT", "8141")), threaded=True)
