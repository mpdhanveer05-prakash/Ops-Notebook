---
id: C05-L14
course: C05
module: C05-M4
title: Webhooks - sending and receiving events
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L13]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "a virtual environment with Flask 3.1.x and requests 2.32.3; optional: FastAPI", "curl and openssl", "a local chat-webhook sink provided with the lab (standard library only)"]
diagrams: [C05-D05]
labs: [C05-LAB14]
status: draft
last_reviewed: 2026-11-13
validated_on: null
deprecations: []
---

# Webhooks - sending and receiving events

## 1. Lesson introduction

The deploy pipeline finished at 14:02. The team found out at 14:31, when someone happened to open the CI page. The release manager wants a message in the team chat the moment a pipeline fails, and wants the infrastructure to react to "a commit landed on `main`" without anyone clicking anything.

There are two ways for system A to learn that something happened in system B. A can **ask repeatedly** ("anything new?", **polling**), which costs requests and always arrives late. Or B can **tell A** the moment it happens, by sending an HTTP request to a URL that A provides. That request is a **webhook**: an HTTP callback carrying an event, sent from the system where it happened to the system that wants to react.

Webhooks are everywhere in operations: GitHub and GitLab notify your service of pushes and pipeline results, payment and alerting providers notify of events, and your scripts post to Slack, Teams or Discord through **incoming webhooks**. They are also an open door: anyone who finds your receiver's URL can send it anything. A receiver that believes every request will trigger deployments for strangers.

**The problem this lesson solves:** you will explain the webhook model and compare it with polling; send formatted notifications to chat-style incoming webhooks with retries; build a webhook receiver with Flask (and see the FastAPI equivalent) that verifies HMAC-SHA256 signatures and rejects replays; and design it to acknowledge quickly and process work asynchronously and idempotently. The lab builds a deploy-notification receiver against local mocks only.

## 2. Prerequisites

- Calling APIs with `requests`, timeouts and error handling (C05-L12); retries and idempotency (C05-L13), which this lesson relies on for sending and for receiving redeliveries.
- JSON and exceptions (C05-L10, C05-L08); a virtual environment (C05-L17 explains them in full; the lab creates one for you).
- HTTP methods, headers and status codes (C01-L11, C05-L12 section 4.1). A web server is just a program that listens on a port and answers requests; this lesson builds a small one.
- Python 3.12+ on ubu1 or WSL2, plus `curl` and `openssl` for the manual tests.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the webhook model and compare it with polling for event-driven automation.
2. Send formatted notifications to chat-style incoming webhooks with retries.
3. Build a webhook receiver with FastAPI or Flask that verifies HMAC-SHA256 signatures and rejects replays.
4. Design a receiver that acknowledges quickly and processes work asynchronously and idempotently.

## 4. Conceptual explanation

### 4.1 Push versus poll

| | Polling | Webhook (push) |
|---|---|---|
| Who starts the conversation | the consumer, on a timer | the producer, when the event happens |
| Delay | up to one polling interval | seconds |
| Requests | one per interval, mostly "nothing new" | one per event |
| The consumer needs | credentials and a client | a reachable URL (an HTTP server) |
| Failure mode | the consumer is down: it catches up next poll | the consumer is down: events may be missed unless the sender retries |
| Typical use | sources that offer no callback; reconciliation | notifications, triggers, integrations |

Arithmetic shows the difference. Polling a CI server every 30 seconds for pipeline results is `86400 / 30 = 2880` requests per day. If the team runs 8 pipelines a day, 2872 of those requests return nothing and an event waits 15 seconds on average (half the interval) and 30 at worst. Eight webhooks arrive within a second or two of the events.

Webhooks do not make polling obsolete. They can be lost (the receiver was down for ten minutes; the sender gave up), so robust systems use both: webhooks for speed and an occasional **reconciliation poll** ("list everything since yesterday") for completeness. C05-L13 already gave you the tools for the polling half.

### 4.2 Anatomy of a webhook delivery

A delivery is an ordinary HTTP `POST` from the sender to a URL you registered. Three parts matter:

- **The payload:** a JSON body describing the event. GitHub's `push` event, for instance, contains `ref` (`refs/heads/main`), `after` (the new head commit), `pusher`, `repository` and a list of `commits`. The `workflow_run` event carries the workflow name, branch, run number and `conclusion` (`success`, `failure`, ...).
- **Delivery headers**, which describe the delivery rather than the event. GitHub sends `X-GitHub-Event` (the event type: `push`, `workflow_run`, `ping`), `X-GitHub-Delivery` (a unique id for this delivery, a UUID) and `X-Hub-Signature-256` (the signature, section 4.5). Other providers use similar names; always read the provider's documentation for exact names and rules.
- **The expected response:** the sender wants a quick `2xx`. Anything else, or no answer within its timeout (GitHub documents 10 seconds), counts as a failed delivery; many senders then retry or let you redeliver manually, which is why section 4.8 matters.

A `ping` event is usually sent when you register the webhook, to check that the URL works.

### 4.3 Sending: incoming webhooks of chat tools

The simplest webhook is the one you **send**. Chat tools give you a secret URL; a `POST` with a JSON body puts a message into a channel.

- **Slack-style** incoming webhooks accept `{"text": "..."}` (with optional formatting and richer "blocks").
- **Discord** webhooks use `{"content": "..."}`.
- **Microsoft Teams** has changed its mechanism: older Office 365 connector webhooks are being retired in favour of webhooks created through the Workflows app, whose payloads are Adaptive Card JSON. Check the current Microsoft documentation before relying on a specific format.

The payload shape is the provider's, the delivery code is the same: `requests.post(url, json=payload, timeout=...)`. Treat the **URL as a secret**: whoever has it can post to your channel. Keep it in an environment variable or secret store, never in code or logs (C05-L12, C05-L19).

Sending is an API call, so everything from C05-L13 applies: always a timeout; retry `429` (honour `Retry-After`) and `5xx` with backoff; do not retry other `4xx` (a `400` or `404` means your payload or URL is wrong); and decide what a failed notification means. For an alert, a lost message is serious; for a "deploy finished" message, a log line is enough. A notification failure should rarely crash the job it reports on.

Formatting rules that make messages useful: put the **state first** (`[FAILED] orders-api v1.4.2 to staging`), name what, where and who, include a **link** to the run or runbook, keep it short, and avoid dumping raw payloads or secrets. One message per event, not one per line of log.

### 4.4 Receiving: a small web server

A **receiver** is a web application with one route, `POST /webhook`. In Python you use a web framework. Two popular ones:

- **Flask** (synchronous, minimal, very common): `@app.post("/webhook")`, `request.get_data()`, `request.headers`, `jsonify`.
- **FastAPI** (asynchronous, type-hint driven, automatic validation and documentation): `@app.post("/webhook")`, `await request.body()`, `Header(...)`, `BackgroundTasks`.

Both run under a server: Flask's built-in development server (`app.run`) is fine for a lab and for localhost testing; production uses a production server (`gunicorn` for Flask, `uvicorn` for FastAPI) behind a reverse proxy with HTTPS (C07 and the web server material show that). The built-in server prints a warning that it is for development only.

The most important single technique for receivers: **read the body as raw bytes**. Your signature check must be computed over **exactly** the bytes the sender signed. If you parse the JSON first and serialise it again to check, whitespace, key order and number formatting may change, and a valid signature fails (section 7.4). So: get the bytes, verify, and only then parse.

### 4.5 Signatures: HMAC-SHA256

Anyone can send a request to your URL, claiming to be GitHub. You need proof that the sender knows a secret that only the two of you share. The standard tool is **HMAC** (hash-based message authentication code):

1. When you register the webhook, you and the sender agree on a **shared secret**, a long random string, never the URL.
2. For each delivery, the sender computes `HMAC-SHA256(secret, body)`, a 256-bit value, written in hexadecimal (64 characters), and sends it in a header: `X-Hub-Signature-256: sha256=<hex>`.
3. Your receiver computes the same value from the bytes it received, with its copy of the secret, and compares.

If the two match, the body was produced by someone who knows the secret and **has not been changed in transit**: change one byte of the body and the HMAC changes completely. The secret itself never travels. This is **authentication and integrity**; it is not secrecy, and the body is not encrypted (HTTPS does that).

Two details separate a correct receiver from a vulnerable one:

- **Compare in constant time** with `hmac.compare_digest(a, b)`. A plain `==` stops at the first different character, so how long the comparison takes leaks how many leading characters were right; with enough measurements an attacker can guess a valid signature character by character. `compare_digest` takes the same time wherever the difference is.
- **Fail closed.** A missing header, a wrong prefix or a missing secret on the server means reject (`401`), never "skip verification".

The secret lives in an environment variable (`WEBHOOK_SECRET`), is long and random (`python3 -c "import secrets; print(secrets.token_hex(32))"`), differs per environment, and is rotated when it leaks.

### 4.6 Replay protection

A valid signed request, recorded and sent again, still carries a valid signature. An attacker who captured one delivery ("deploy v2.0 to production") could replay it tomorrow. Two defences, usually combined:

- **Delivery ids.** Each delivery has a unique id (`X-GitHub-Delivery`). The receiver remembers the ids it has handled and answers a repeated id with `409` (or `200` "already processed") without acting again. This also handles the sender's own legitimate **redelivery** (section 4.8). The check must happen **after** the signature check, otherwise an attacker without the secret could fill your memory with fake ids, and the id must be remembered **atomically** with the decision to process it (two simultaneous deliveries of the same id must not both pass). In production the remembered ids live in a database or cache with an expiry, not in process memory.
- **Timestamps.** Some providers (Slack, Stripe) put a timestamp in a header **and include it in the signed string** (for example `v0:<timestamp>:<body>`). The receiver rejects a request whose timestamp is more than a few minutes away from its own clock, so an old capture is useless. The timestamp must be covered by the signature, otherwise an attacker simply edits it. GitHub does not sign a timestamp, so for GitHub the delivery id is the replay defence. Both patterns are shown in section 7.

### 4.7 Acknowledge fast, work later

The sender is waiting for your response, with a timeout. If your handler does the real work (clone a repository, run a deployment, post to three services) inside the request, a slow step makes the delivery time out. The sender retries, and now the same event arrives twice while the first is still running.

The robust pattern is: **verify, record, enqueue, answer `202 Accepted`, and do the work afterwards**. In the lab the "afterwards" is a `queue.Queue` and a worker thread; in FastAPI it can be `BackgroundTasks`; in production it is a real queue or job system (a Redis queue, a message broker, a task runner), so queued work survives a restart. The request path then contains only quick, local steps: HMAC, a set lookup, a queue put.

### 4.8 Idempotent processing of redeliveries

Webhook delivery is **at least once**: senders prefer to deliver an event twice than not at all. Your receiver will receive duplicates: because your `202` was lost, because you answered slowly, because an operator pressed "redeliver" in the provider's UI, or because the sender's own retry logic fired. **Processing must be idempotent**: handling the same event twice must have the same effect as handling it once. Techniques:

- **Deduplicate by delivery id** (section 4.6), the simplest.
- **Make the action naturally idempotent:** "set the deployment status for commit `9fceb02` to `deployed`" can be done twice; "append a line to a file" cannot.
- **Use the event's own identity**, such as the commit sha or run id, as a key in your database (`INSERT ... ON CONFLICT DO NOTHING`).

Dedupe by delivery id protects you from redeliveries of the same delivery; two *different* deliveries about the same underlying fact (a retried pipeline run) need the natural-idempotency approach.

### 4.9 Testing locally, and the risks of tunnels

You do not need GitHub to test a receiver. Save a real payload (GitHub's documentation and the delivery log in the repository settings show examples), compute its signature with `openssl dgst -sha256 -hmac "$SECRET" payload.json` and send it with `curl --data-binary @payload.json` and the three headers. A tiny Python script that signs and sends (the lab's `send_event.py`) lets you also send **bad** deliveries on purpose: a tampered body, no signature, the same delivery id twice. These are the tests that matter.

To receive **real** webhooks from the internet on your laptop, people use **tunnel** tools that publish a public URL forwarding to `localhost`. This exposes your development machine's web server to the whole internet: anything the app does, including debug pages, file access and your secrets, becomes reachable by strangers, and the public URL is guessable or leaked. If you must use one, run only the minimal receiver, with signature verification enforced, no debug mode, a throwaway secret and a short session; never expose an app that can deploy or change things on your corporate network. The lab uses nothing of the sort: the sender is a local script and the "chat" is a local sink.

### Key terms

- **Webhook:** an HTTP callback; the system where an event happens sends a `POST` describing it to a URL you provide.
- **Incoming webhook:** a URL provided by a chat tool; posting JSON to it creates a message.
- **Payload / delivery headers:** the JSON event body / the metadata headers (event type, delivery id, signature).
- **HMAC-SHA256:** a keyed hash of the body proving the sender knows the shared secret and the body is unchanged.
- **Constant-time comparison:** `hmac.compare_digest`; avoids leaking where two values first differ.
- **Replay attack:** resending a captured valid request; defended by delivery ids and signed timestamps.
- **Delivery ID:** a unique identifier per delivery, used to deduplicate redeliveries.
- **At-least-once delivery:** the sender may deliver the same event more than once.
- **Idempotent processing:** handling an event twice has the same effect as handling it once.
- **Reconciliation poll:** an occasional full poll that catches events a webhook missed.

## 5. Architecture and working principles

### 5.1 One delivery, end to end

```mermaid
%% C05-D05 Webhook delivery and signature verification
%% Used in: C05-L14. Alt text: An event happens in GitHub; GitHub signs the raw JSON body with the shared secret and POSTs it with signature and delivery-ID headers to the Brewbase receiver; the receiver recomputes the HMAC over the raw bytes, rejects a mismatch with 401, rejects a repeated delivery ID with 409, otherwise queues the event and answers 202 immediately, and a worker later posts a message to the chat webhook; if the receiver is slow or fails, the sender redelivers the same delivery ID.
sequenceDiagram
    autonumber
    participant G as Sender (GitHub)
    participant R as Receiver (Flask)
    participant Q as Queue and worker
    participant C as Chat incoming webhook
    Note over G,R: both sides hold the same secret, stored outside the code
    G->>G: event happens; body = JSON; sig = HMAC-SHA256(secret, raw body)
    G->>R: POST /webhook + X-Hub-Signature-256: sha256=sig + X-GitHub-Delivery: id + X-GitHub-Event
    R->>R: recompute HMAC over the raw bytes; hmac.compare_digest
    alt signature does not match
        R-->>G: 401 (nothing is queued)
    else delivery id already seen
        R-->>G: 409 duplicate (nothing is queued)
    else valid and new
        R->>Q: remember the id, put the event on the queue
        R-->>G: 202 Accepted within a second
        Q->>C: POST {"text": "workflow Deploy brewbase on main: failure"} (timeout, retry on 5xx)
        C-->>Q: 200
    end
    Note over G,R: no answer in time, or a 5xx: the sender retries the SAME delivery id later
```

*Figure C05-D05: a signed delivery from sender to receiver, the three possible outcomes, and the asynchronous post to chat.*

1. Both sides hold the same secret, shared once when the webhook was registered and stored outside the source code.
2. When the event happens, the sender serialises it to JSON and computes `HMAC-SHA256(secret, raw body)`.
3. It sends a `POST` with the body, the signature header, the delivery id and the event type.
4. The receiver reads the **raw bytes**, computes the HMAC with its own copy of the secret and compares in constant time.
5. A mismatch (altered body, wrong secret, missing header) gets `401`; nothing is queued and nothing is remembered.
6. A valid signature with a delivery id the receiver has already seen gets `409`; the event is not processed again.
7. A valid new delivery: the receiver remembers the id, puts the event on a queue and answers `202` at once.
8. A worker takes the event from the queue and posts a formatted message to the chat incoming webhook, with a timeout and a retry on `5xx`; the sender never waits for this.
9. If the receiver was slow or failed, the sender redelivers the same delivery id later, which the receiver recognises through the id.

*Alt text: An event happens in GitHub; GitHub signs the raw JSON body with the shared secret and POSTs it with signature and delivery-ID headers to the Brewbase receiver; the receiver recomputes the HMAC over the raw bytes, rejects a mismatch with 401, rejects a repeated delivery ID with 409, otherwise queues the event and answers 202 immediately, and a worker later posts a message to the chat webhook; if the receiver is slow or fails, the sender redelivers the same delivery ID.*

### 5.2 The order of checks matters

The receiver's request path is a fixed sequence, cheapest and most security-relevant first:

1. **Authenticate:** verify the signature over the raw bytes. Nothing else about the request is trusted until this passes (not the event type, not the delivery id, not the JSON).
2. **Deduplicate:** check-and-record the delivery id atomically.
3. **Route by event type:** `ping` gets a `200`; events you do not handle get a `202` and are ignored (a `4xx` would make some senders disable the webhook).
4. **Validate the payload** enough to be safe to queue (a JSON object with the fields you need); a malformed body from a validly signed sender is a `400`.
5. **Enqueue and answer `202`.**

The slow, failure-prone part (formatting, calling other services) happens in the worker, whose failures never affect the response.

### 5.3 Working principles

- **Verify before parsing, on raw bytes, in constant time, fail closed.**
- **Secrets from the environment;** one per receiver and environment; rotate on leakage.
- **Dedupe by delivery id after authentication; remember ids atomically.**
- **Acknowledge in well under the sender's timeout and do the work asynchronously.**
- **Assume at-least-once delivery;** make processing idempotent.
- **Return the right status:** 401 bad signature, 409 duplicate, 202 accepted, 400 malformed, never 500 for the sender's mistakes.
- **Log decisions** (delivery id, event type, outcome), never the secret, the signature or the full payload.
- **Reconcile** with an occasional poll for events that webhooks missed.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The unauthenticated deploy hook.** A team exposed `/deploy` so that the CI server could trigger a rollout with a plain `POST`. A web crawler found the URL and, as a side effect of its probing, triggered three production deployments in a night. Requiring an HMAC signature and a delivery id turned "anyone who knows the URL" into "only the CI server".
- **The signature that never matched.** A receiver parsed the JSON, then re-serialised it with `json.dumps` to verify. Every real delivery failed, because GitHub's JSON has different spacing and key order than `json.dumps` produces. The developer "fixed" it by disabling verification. Verifying the raw bytes (`request.get_data()`) fixed the real cause.
- **The duplicated announcement.** A receiver did slow work in the request. The sender timed out, retried, and the channel received every deploy message two or three times; one retry also started a second deployment. Acknowledging with `202`, queueing the work and deduplicating on the delivery id gave one message and one deployment per event.
- **The timing leak.** A receiver compared signatures with `==`. In a penetration test, measuring response times over thousands of requests recovered a valid signature for a chosen body, one hex character at a time. `hmac.compare_digest` closed the hole, and the test report called it a one-line fix.
- **The tunnel left on.** A developer exposed a debug-mode Flask app through a tunnel for a demo and forgot it. The debugger console was reachable from the internet. The lesson was not "tunnels are evil" but "run only the minimal receiver, never in debug mode, and close the tunnel when done".

## 7. Technical demonstration

Outputs were recorded with CPython 3.13, Flask 3.1.3, requests 2.32.3, FastAPI 0.162.5 and pytest 9.2 on Windows under Git Bash. The secret `lab-webhook-secret` and the token-free chat sink are made-up lab values; the chat "webhook URL" is `http://127.0.0.1:8142/hook`, a local sink that is part of the lab.

### 7.1 Computing and verifying an HMAC

```python
import hashlib, hmac

secret = b"It's a Secret to Everybody"
body = b"Hello, World!"
sig = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
print(sig)

def verify(secret, body, header):
    if not header or not header.startswith("sha256="):
        return False                                   # fail closed
    expected = "sha256=" + hmac.new(secret, body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, header)

print(verify(secret, body, sig), verify(secret, body + b" ", sig), verify(secret, body, None), verify(b"other", body, sig))
```

```text
sha256=757107ea0eb2509fc211221cce984b8a37570b6d7586c22c46f4379c8b043e17
True False False False
```

The secret and message are the example used in GitHub's webhook documentation, and the digest matches it, which makes this a good first test of any implementation. The same value comes from the command line: `printf 'Hello, World!' | openssl dgst -sha256 -hmac "It's a Secret to Everybody"` prints `757107ea...3e17`. In the four checks only the unchanged body with the right secret passed: an added space, a missing header and a different secret all fail. `hmac.new(key, msg, digestmod)` takes bytes, hence `.encode()` on text secrets; `.hexdigest()` is the 64-character hex string.

### 7.2 Why verifying parsed JSON fails

```python
import json
raw = b'{"ref": "refs/heads/main",  "after":"9fceb02"}'          # the sender's own spacing
reparsed = json.dumps(json.loads(raw)).encode()
signed = "sha256=" + hmac.new(secret, raw, hashlib.sha256).hexdigest()
print(raw == reparsed, verify(secret, reparsed, signed))
print(hmac.compare_digest("abc", "abd"), "abc" == "abd")
```

```text
False False
False False
```

`json.loads` followed by `json.dumps` produced different bytes (the double space and the missing space after `"after":` are gone), so the signature computed over the original no longer matches, although the content is "the same". Always verify the bytes you received. The second line shows that both comparisons give the same *answer*; `compare_digest` differs in *timing*, which is what an attacker would measure.

### 7.3 Sending a notification with retries

```python
import logging, random, time
import requests

log = logging.getLogger("notify")

def post_message(url, text, attempts=4, sleep=time.sleep):
    """Post {"text": ...} to a chat incoming webhook; retry 429 and 5xx; return True if delivered."""
    for attempt in range(attempts):
        try:
            resp = requests.post(url, json={"text": text}, timeout=(3.05, 5))
        except (requests.ConnectionError, requests.Timeout) as exc:
            reason, wait = type(exc).__name__, None
        else:
            if resp.ok:
                return True
            if resp.status_code != 429 and resp.status_code < 500:
                log.error("chat webhook refused the message: HTTP %d", resp.status_code)   # 4xx: our bug
                return False
            reason = f"HTTP {resp.status_code}"
            wait = float(resp.headers["Retry-After"]) if resp.headers.get("Retry-After", "").isdigit() else None
        if attempt == attempts - 1:
            break
        delay = wait if wait is not None else 0.25 * 2 ** attempt * (0.5 + random.random() / 2)
        log.warning("chat webhook: %s; retry %d/%d in %.2f s", reason, attempt + 1, attempts - 1, delay)
        sleep(delay)
    log.error("chat webhook: giving up after %d attempts", attempts)
    return False

def format_deploy(service, version, env, state, run_url):
    icon = {"success": "OK", "failure": "FAILED"}.get(state, state.upper())
    return f"[{icon}] {service} {version} to {env}: {state}\n{run_url}"
```

Against the lab's sink started with `--fail-first 2` (it answers the first two posts with 503):

```text
WARNING chat webhook: HTTP 503; retry 1/3 in 0.22 s
WARNING chat webhook: HTTP 503; retry 2/3 in 0.38 s
delivered
```

and the sink's `GET /messages` then shows exactly one message:

```text
{"messages": [{"text": "[FAILED] orders-api v1.4.2 to staging: failure\nhttp://localhost.invalid/runs/57", "received_at": "10:41:54"}]}
```

Two more behaviours, recorded against the same sink: a wrong path (`/nothook`, a 404) is **not** retried and logs `ERROR chat webhook refused the message: HTTP 404`; and with nothing listening on the port the helper logs three `ConnectionError` retries (0.15 s, 0.40 s, 0.65 s here), then `ERROR chat webhook: giving up after 4 attempts` and returns `False`. The caller decides what that means; for a deploy notice, usually a log line and carry on. The message puts the state first and ends with a link (the `.invalid` host is a reserved name that can never resolve, so no example link points at a real site).

### 7.4 A minimal Flask receiver

```python
# receiver_min.py
import hashlib, hmac, os
from flask import Flask, jsonify, request

SECRET = os.environ["WEBHOOK_SECRET"].encode()
app = Flask(__name__)

@app.post("/webhook")
def webhook():
    body = request.get_data()                                  # raw bytes, before any parsing
    expected = "sha256=" + hmac.new(SECRET, body, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, request.headers.get("X-Hub-Signature-256", "")):
        return jsonify(error="invalid signature"), 401
    payload = request.get_json()                               # safe to parse now
    return jsonify(status="accepted", ref=payload.get("ref")), 202
```

Exercised with Flask's built-in test client (no server needed), with a correct signature, with no signature and with a body changed after signing:

```text
202 {'ref': 'refs/heads/main', 'status': 'accepted'}
401 {'error': 'invalid signature'}
401 {'error': 'invalid signature'}
```

`os.environ["WEBHOOK_SECRET"]` raises `KeyError` at start-up if the secret is missing, which is the right way to fail closed: a receiver without a secret must not start. `request.headers.get(..., "")` turns a missing header into an empty string, which fails the comparison. A real receiver adds the delivery-id check and the queue (sections 7.6 and the lab).

### 7.5 The same receiver in FastAPI

```python
import hashlib, hmac, os
from fastapi import BackgroundTasks, FastAPI, Header, HTTPException, Request

SECRET = os.environ["WEBHOOK_SECRET"].encode()
app = FastAPI()
seen: set[str] = set()

def process(event: str, delivery: str, body: bytes) -> None:
    print("processing", event, delivery, len(body), "bytes")      # the slow work goes here

@app.post("/webhook", status_code=202)
async def webhook(request: Request, background: BackgroundTasks,
                  x_hub_signature_256: str = Header(default=""),
                  x_github_delivery: str = Header(default=""),
                  x_github_event: str = Header(default="")):
    body = await request.body()                                   # raw bytes
    expected = "sha256=" + hmac.new(SECRET, body, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, x_hub_signature_256):
        raise HTTPException(status_code=401, detail="invalid signature")
    if x_github_delivery in seen:
        raise HTTPException(status_code=409, detail="duplicate delivery")
    seen.add(x_github_delivery)
    background.add_task(process, x_github_event, x_github_delivery, body)
    return {"status": "queued"}
```

With FastAPI's `TestClient` (needs `httpx` installed), a valid delivery, the same delivery again, and a tampered one:

```text
processing push d-1 26 bytes
{'status': 'queued'}
409
401
```

The structure is identical: raw body first, HMAC, delivery id, then the work is handed to `BackgroundTasks`, which runs **after** the response is sent (the `processing` line is printed by the background task once the request has been answered). FastAPI maps header parameters automatically (`x_hub_signature_256` reads `X-Hub-Signature-256`). Run it with `uvicorn module:app`. The recorded run printed a deprecation warning from Starlette about its test client's use of `httpx`; that is a library-version matter that does not affect the receiver. `BackgroundTasks` is suitable for light work; heavier or must-not-lose work belongs in a real queue.

### 7.6 Replay protection with a signed timestamp

For providers that sign a timestamp (the Slack and Stripe style), the signed string includes it and the receiver checks its age:

```python
import hashlib, hmac, time

TOLERANCE = 300          # seconds a timestamp may differ from our clock

def sign(secret: bytes, timestamp: int, body: bytes) -> str:
    base = f"v0:{timestamp}:".encode() + body          # sender and receiver build the same string
    return "v0=" + hmac.new(secret, base, hashlib.sha256).hexdigest()

def verify(secret: bytes, timestamp_header: str, signature: str, body: bytes, now=None) -> str:
    """Return 'ok', 'bad-timestamp', 'stale' or 'bad-signature'."""
    if not timestamp_header.isdigit():
        return "bad-timestamp"
    ts = int(timestamp_header)
    if abs((now or time.time()) - ts) > TOLERANCE:
        return "stale"
    return "ok" if hmac.compare_digest(sign(secret, ts, body), signature) else "bad-signature"
```

With a fixed clock of 1,800,000,000 (a Unix timestamp in seconds):

```text
ok               a request signed at t, received at t + 10 s
stale            the same request received at t + 3600 s
bad-signature    an attacker edits the timestamp header to t + 3600 to look fresh
bad-timestamp    a timestamp header that is not a number
```

The captured request becomes useless after five minutes, and the attacker cannot refresh it because the timestamp is part of the signed string. The format `v0:<timestamp>:<body>` follows the pattern Slack documents; other providers use other separators, so always copy the provider's exact recipe. For a GitHub-style receiver (no signed timestamp) the delivery id is the replay defence, as in the lab's receiver, whose core is:

```python
with seen_lock:                                  # check-and-add must be one atomic step
    if delivery in seen_deliveries:
        return jsonify(status="duplicate"), 409
    seen_deliveries.add(delivery)
```

### 7.7 Acknowledge fast, work in a queue

The lab's solution has this shape (abridged):

```python
work_queue = queue.Queue()

def worker():
    while True:
        event, payload = work_queue.get()
        try:
            post_to_sink(format_message(event, payload))      # slow, may retry
        except Exception:                                       # a worker must never die on one bad event
            log.exception("could not process a %s event", event)
        finally:
            work_queue.task_done()

threading.Thread(target=worker, daemon=True).start()

@app.post("/webhook")
def webhook():
    ...verify, deduplicate, route...
    work_queue.put((event, payload))
    return jsonify(status="queued"), 202
```

The route does only quick local steps, so the response goes out in a few milliseconds regardless of how slow the chat tool is. An in-process queue is lost if the process restarts; for events that must not be lost, replace it with a durable queue. Note also the `except Exception` in the worker: it is the "outer edge" case from C05-L08, with the traceback logged.

### 7.8 Testing by hand with curl and openssl

With the lab's receiver and sink running (receiver on 8141 with `WEBHOOK_SECRET=lab-webhook-secret`), sign a recorded payload and send it twice, then send a tampered body with the old signature:

```bash
SIG=$(openssl dgst -sha256 -hmac "lab-webhook-secret" push.json | sed 's/^.* //')
curl -s -w ' -> %{http_code}\n' -X POST http://127.0.0.1:8141/webhook \
     -H "Content-Type: application/json" -H "X-GitHub-Event: push" \
     -H "X-GitHub-Delivery: demo-0001" -H "X-Hub-Signature-256: sha256=$SIG" --data-binary @push.json
```

```text
{"status":"queued"}
 -> 202
{"status":"duplicate"}
 -> 409
{"error":"invalid signature"}
 -> 401
```

(The first command; the same command again; then a request whose body is `{"ref": "refs/heads/evil"}` with the same signature header.) Afterwards `curl -s http://127.0.0.1:8142/messages` shows exactly one chat message for the three requests:

```text
{"messages": [{"text": "push to main by ana: 2 commit(s), head 9fceb02", "received_at": "10:42:39"}]}
```

Flags: `-s` silent, `-w` prints the HTTP status after the body, `-X POST` sets the method, `-H` adds a header, `--data-binary @file` sends the file's exact bytes (not `-d`, which strips newlines and would change the signed content). Your signature differs if your `push.json` differs by even one byte.

## 8. Hands-on lab

The full lab is in [`../labs/LAB14_Deploy_Notification_Webhook_Receiver/README.md`](../labs/LAB14_Deploy_Notification_Webhook_Receiver/README.md). Summary:

- **Objective:** build a receiver that accepts GitHub-style `push` and `workflow_run` payloads, verifies signatures with a shared secret, deduplicates deliveries and posts a summary to a local chat-webhook sink.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 90 minutes; everything runs on `127.0.0.1`, the secret `lab-webhook-secret` is a made-up lab value, nothing is exposed to the internet.
- **You will:** start from a receiver skeleton that wrongly accepts everything; implement `signature_ok` with `hmac.compare_digest` over the raw body; refuse repeated delivery ids with `409`; answer `ping` and ignore other events; queue events and post one formatted message per event from a worker thread (with a timeout and a retry for 5xx); and try the receiver with the provided `send_event.py`, which signs deliveries and can also send tampered, unsigned and repeated ones.
- **Validation:** `check.sh` starts its own sink and your receiver, then requires: unsigned, wrongly signed and tampered deliveries get `401` and produce no chat message; a signed push gets `202` and exactly one message with branch, pusher, commit count and head; the same delivery id again gets `409` and no second message; a signed `workflow_run` gets `202` and one more message; `ping` gets `200`; an unknown event gets `202` without a message; the receiver answers within 2 seconds; the code uses `hmac.compare_digest`, reads the raw body and contains no hard-coded secret.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Every real delivery fails verification, but your own test passes | Signature computed over re-serialised JSON, or over text decoded with the wrong encoding | Verify the raw bytes (`request.get_data()` / `await request.body()`); parse afterwards |
| Verification fails only for payloads with non-ASCII characters | Signing the decoded string with a different encoding | Sign and verify bytes; never decode before verifying |
| `401` for every request from the sender | Wrong secret, or a secret with trailing newline copied from a file | Print the secret's **length** (not the value) on both sides; strip whitespace when loading |
| `curl` test fails while the sender's works | `-d` instead of `--data-binary` changed the body (stripped newlines) | `--data-binary @file`; sign exactly the file you send |
| Signature header missing from the request | Sender not configured with a secret, or a proxy dropped the header | Check the provider's delivery log; test with `curl -v` straight to the app |
| Redeliveries cause duplicate messages or duplicate deployments | No delivery-id dedupe, or dedupe done before the signature check | Verify first, then check-and-add the id atomically |
| Sender reports timeouts and retries | Slow work inside the request handler | Answer `202` after queueing; do the work in a worker |
| Two identical deliveries arrive at the same moment and both are processed | Check-then-add on the set without a lock | Do check and add under one lock (or a database unique constraint) |
| Events are lost after a receiver restart | In-memory queue and in-memory dedupe set | Durable queue and a persistent id store with expiry; reconciliation poll |
| The webhook gets disabled by the provider | The receiver returned `4xx`/`5xx` for events it simply does not handle | Return `2xx` for ignored events |
| `ConnectionError` posting to the chat tool | Wrong URL, tool down, or proxy needed | `curl -v` the same URL; check proxy variables |
| Chat messages contain a secret or a whole payload | Message built from raw payload fields | Format only the fields you need; never include headers or the secret |
| Flask prints "This is a development server" | The built-in server is not for production | Fine for the lab; use gunicorn or uvicorn behind a proxy with HTTPS in production |

## 10. Best practices

- Read the body as raw bytes, verify HMAC-SHA256 with `hmac.compare_digest`, then parse; reject (`401`) on a missing or invalid signature; refuse to start without a secret.
- Keep the secret in the environment or a secret store; long, random, per receiver, rotated on leakage; never in code, URLs, logs or chat messages.
- Deduplicate on the delivery id after authentication, atomically; add a signed-timestamp check where the provider supports it.
- Acknowledge with `202` in well under the sender's timeout; do real work in a queue; make processing idempotent.
- Return `2xx` for events you do not handle, `401` for bad signatures, `409` or `200` for duplicates, `400` for malformed bodies.
- When sending: timeout, retry 429 and 5xx with backoff, never retry 4xx, keep the webhook URL secret, put the state first in messages and link to the run.
- When redelivering, reuse the same delivery id so the receiver can deduplicate.
- Log delivery id, event and outcome; never the secret, signature or full payload.
- Test with signed, tampered, unsigned and repeated deliveries; keep recorded payloads as fixtures.
- Use tunnels sparingly: minimal receiver, no debug mode, throwaway secret, close it when done.
- Add a reconciliation poll for events that must not be missed.

## 11. Knowledge check

1. List two advantages and two disadvantages of webhooks compared with polling every 30 seconds.
2. A receiver verifies signatures by computing `hmac.new(SECRET, json.dumps(request.get_json()).encode(), hashlib.sha256)`. Every real delivery is rejected, but the developer's own tests (which sign the same `json.dumps` output) pass. Explain why, and give the fix.
3. Multiple choice. Why should a receiver compare signatures with `hmac.compare_digest` rather than `==`?
   - (a) `==` cannot compare strings that contain hexadecimal digits.
   - (b) `compare_digest` takes the same time wherever the values differ, so timing does not leak how much of a guess was right.
   - (c) `compare_digest` also decrypts the signature.
   - (d) `==` is deprecated in Python 3.12.
4. Compute the HMAC-SHA256 header value for the body `Hello, World!` with the secret `It's a Secret to Everybody` (use Python or `openssl`) and state in which header GitHub sends it and what prefix the value has.
5. An attacker captured a valid signed delivery for "deploy v2.0 to production" and resends it a day later. Name two defences and say what each one relies on. Why is a timestamp header **not** a defence if it is not covered by the signature?
6. Your receiver does its work inside the request and takes 14 seconds; the sender's timeout is 10 seconds and it retries. Describe what goes wrong and redesign the request path in four steps.
7. Predict the status codes: (a) a correctly signed delivery with a new id; (b) the same delivery again; (c) a body edited after signing; (d) a correctly signed `ping`; (e) a correctly signed event of a type you ignore.
8. Practical. Write the `curl` command (with `openssl` to compute the signature) that sends `push.json` to `http://127.0.0.1:8141/webhook` as a `push` event with delivery id `t-1` and the secret from `$WEBHOOK_SECRET`. Why `--data-binary`?
9. Name three things that must not appear in a chat notification posted by a deploy script, and three that should.
10. Why can a receiver see the same event twice even when the sender is well behaved, and which two techniques make processing safe?

Answers: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 12. Practical assignment

**Task: `notify_receiver.py`, the sending half of the deploy notification.** The release tool of Brewbase must tell the webhook receiver (the one from the lab, or any receiver with the same contract) that a deployment happened. Write a script that sends **one signed, GitHub-style delivery** safely.

Usage: `notify_receiver.py URL EVENT PAYLOAD_FILE [--delivery ID]`, with the secret in `WEBHOOK_SECRET`.

1. Read the payload file as **bytes**, sign exactly those bytes with HMAC-SHA256 and send them with the headers `X-GitHub-Event`, `X-GitHub-Delivery` and `X-Hub-Signature-256` (value `sha256=<hex>`).
2. Generate the delivery id once (a UUID, or the `--delivery` value) and use the **same** id for every retry.
3. Use a connect timeout of 3.05 s and a read timeout of 5 s. Retry connection errors, timeouts, `429` and `5xx` with exponential backoff and jitter, at most 4 attempts; never retry other `4xx`.
4. Exit codes: **0** when the receiver answers 200 or 202 (print `delivered ID`) **or 409** (print `already delivered ID`: the receiver has it, which is success); **2** when the receiver stays unreachable or failing after the retries; **3** when it refuses (401 or another 4xx, including a bad signature) or `WEBHOOK_SECRET` is missing.
5. Never print the secret or the signature.

**Acceptance criteria:** with the lab's receiver and sink running, sending `push.json` exits 0 and the sink shows one message; sending it again with the same `--delivery` exits 0 with `already delivered` and the sink still shows one message; a wrong secret exits 3 and the sink gets nothing; with nothing listening the script retries and exits 2; against a stub receiver that answers `503` twice and then `202`, the script exits 0 and the stub saw the **same** delivery id three times; `grep -n "WEBHOOK_SECRET" notify_receiver.py` shows it is read from the environment and no secret literal appears in the file.

Hints: [`../exercises/L14_hints.md`](../exercises/L14_hints.md) · Reference solution: [`../exercises/L14_solution.md`](../exercises/L14_solution.md) · Knowledge-check answers: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 13. Lesson summary

- A webhook is an HTTP callback: the system where an event happens `POST`s a JSON payload to a URL you provide. It beats polling on latency and request count; keep an occasional reconciliation poll because deliveries can be missed.
- Sending to chat incoming webhooks is an API call: JSON body in the provider's shape, a timeout, retries for 429 and 5xx, no retries for other 4xx, the URL treated as a secret, messages that put the state first and link to the run.
- A receiver reads the **raw bytes**, verifies `HMAC-SHA256(secret, body)` against `X-Hub-Signature-256` with `hmac.compare_digest`, fails closed, and only then parses JSON.
- Replay protection: remember delivery ids (after authentication, atomically) and answer repeats with 409; where the provider signs a timestamp, reject old ones.
- Acknowledge fast with `202` and do the work from a queue; processing must be idempotent because delivery is at least once.
- Test with `curl` and `openssl` or a signing script, including tampered, unsigned and repeated deliveries; use tunnels with great care.
- Return `2xx` for ignored events, `401` for bad signatures, `409` for duplicates; log delivery id and outcome, never secrets or full payloads.

## 14. Further learning

Optional. This lesson is complete without these.

- [GitHub Docs: Webhooks](https://docs.github.com/en/webhooks) (GitHub): the reference for webhook events, delivery headers, signature validation with `X-Hub-Signature-256` (including the test values used in section 7.1), best practices and handling redeliveries.
- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): reference pages for `POST`, headers and the status codes used here (`202 Accepted`, `401`, `409 Conflict`).
