#!/usr/bin/env python3
"""send_event.py - play the part of GitHub: send a signed (or deliberately broken) webhook delivery (C05-LAB14).

Usage: python send_event.py URL EVENT PAYLOAD_FILE [--secret S] [--delivery ID] [--tamper] [--no-signature] [--bad-secret]

  EVENT          value for X-GitHub-Event: push, workflow_run or ping
  --secret S     shared secret (default: $WEBHOOK_SECRET or lab-webhook-secret; a made-up lab value)
  --delivery ID  value for X-GitHub-Delivery (default: a fresh random UUID); reuse one to simulate a redelivery
  --tamper       sign the real body, then change one character before sending (signature no longer matches)
  --no-signature send without X-Hub-Signature-256
  --bad-secret   sign with a different secret
Prints the HTTP status and body of the reply; exits 0 whatever the status (the caller judges).
"""
import argparse
import hashlib
import hmac
import os
import sys
import urllib.error
import urllib.request
import uuid

ap = argparse.ArgumentParser()
ap.add_argument("url")
ap.add_argument("event")
ap.add_argument("payload_file")
ap.add_argument("--secret", default=os.environ.get("WEBHOOK_SECRET", "lab-webhook-secret"))
ap.add_argument("--delivery", default=None)
ap.add_argument("--tamper", action="store_true")
ap.add_argument("--no-signature", action="store_true")
ap.add_argument("--bad-secret", action="store_true")
a = ap.parse_args()

with open(a.payload_file, "rb") as f:
    body = f.read()
secret = (a.secret + "-wrong") if a.bad_secret else a.secret
signature = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
if a.tamper:
    body = body.replace(b"main", b"evil", 1) if b"main" in body else body + b" "
headers = {"Content-Type": "application/json", "X-GitHub-Event": a.event,
           "X-GitHub-Delivery": a.delivery or str(uuid.uuid4()), "User-Agent": "lab-sender/1.0"}
if not a.no_signature:
    headers["X-Hub-Signature-256"] = signature
req = urllib.request.Request(a.url, data=body, headers=headers, method="POST")
try:
    with urllib.request.urlopen(req, timeout=5) as resp:
        print(resp.status, resp.read().decode().strip())
except urllib.error.HTTPError as e:
    print(e.code, e.read().decode().strip())
except OSError as e:
    print(f"error: cannot reach {a.url}: {e}")
    sys.exit(2)
