#!/usr/bin/env python3
"""receiver.py - deploy-notification webhook receiver for Brewbase (C05-LAB14 starter).

Run:  WEBHOOK_SECRET=lab-webhook-secret SINK_URL=http://127.0.0.1:8142/hook python receiver.py
Listens on 127.0.0.1:$PORT (default 8141). POST /webhook accepts GitHub-style deliveries.

Contract (check.sh tests exactly this):
  bad or missing X-Hub-Signature-256            -> 401 {"error": ...}   (nothing is queued or posted)
  a delivery id (X-GitHub-Delivery) seen before -> 409 {"status": "duplicate"}
  event "ping"                                  -> 200 {"status": "pong"}
  event "push" or "workflow_run"                -> 202 {"status": "queued"}; later ONE message is POSTed to the sink
  any other event                               -> 202 {"status": "ignored"}
  push message:         "push to main by ana: 2 commit(s), head 9fceb02"
  workflow_run message: "workflow 'Deploy brewbase' on main: failure (run 57)"
"""
import hashlib
import hmac
import json
import os
import queue
import threading

import requests
from flask import Flask, jsonify, request

SECRET = os.environ.get("WEBHOOK_SECRET", "")
SINK_URL = os.environ.get("SINK_URL", "http://127.0.0.1:8142/hook")

app = Flask(__name__)
work_queue = queue.Queue()
seen_deliveries = set()
seen_lock = threading.Lock()


def signature_ok(body: bytes, header: str) -> bool:
    # TODO: compute "sha256=" + HMAC-SHA256 of the raw body with SECRET and compare in constant time
    return True          # <- wrong: accepts everything


def format_message(event: str, payload: dict) -> str:
    # TODO: build the one-line message described in the contract above
    return event


def worker():
    while True:
        event, payload = work_queue.get()
        # TODO: POST {"text": format_message(event, payload)} to SINK_URL with a timeout and a retry for 5xx
        work_queue.task_done()


threading.Thread(target=worker, daemon=True).start()


@app.post("/webhook")
def webhook():
    body = request.get_data()                       # the raw bytes, exactly as sent
    # TODO: 1. verify the signature (401)  2. refuse repeated delivery ids (409)  3. answer ping / ignore other events
    #       4. queue push and workflow_run for the worker and answer 202 at once
    return jsonify(status="queued"), 202


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


if __name__ == "__main__":
    if not SECRET:
        raise SystemExit("set WEBHOOK_SECRET (the lab value is lab-webhook-secret)")
    app.run(host="127.0.0.1", port=int(os.environ.get("PORT", "8141")), threaded=True)
