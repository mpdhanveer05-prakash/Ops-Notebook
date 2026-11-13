# C05-LAB14 Deploy-notification webhook receiver

> Lesson: [C05-L14 Webhooks - sending and receiving events](../../lessons/L14_Webhooks_Sending_And_Receiving_Events.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft (setup, solution and check were run with CPython 3.13, Flask 3.1.3 and requests 2.32.3 under Git Bash on Windows: the check failed on the starter and passed on the reference solution; not yet run on Ubuntu 24.04 or in CI)

## Objective

Build a receiver that accepts GitHub-style `push` and `workflow_run` payloads, verifies signatures with a shared secret, deduplicates deliveries and posts a summary to a local chat-webhook sink. Success: signed payloads are accepted, a tampered or replayed payload is rejected with 401 or 409, and the sink shows exactly one message per event.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+ with `python3-venv`. Free, no accounts, nothing exposed to the internet: the receiver listens on `127.0.0.1:8141`, the chat sink on `127.0.0.1:8142`, and the shared secret `lab-webhook-secret` is a made-up lab value. Work in `~/c05-lab14`. On a machine where the command is `python`, use `PYTHON=python bash setup.sh` and so on.

## Prerequisites

- C05-L14 sections 4.4 to 4.8 and 7.1 to 7.7; C05-L12 and C05-L13 for `requests`, timeouts and retries.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | a virtual environment is created for you |
| Flask | 3.1.3 | pinned in `requirements.txt`; the receiver framework |
| requests | 2.32.3 | the worker posts to the sink with it |
| curl, openssl | any | optional manual tests |

## Files you are given

| File | Purpose |
|---|---|
| `receiver.py` | The starter receiver. It accepts everything and posts nothing: your job. |
| `chat_sink.py` | A stand-in for a Slack-style incoming webhook: `POST /hook` stores `{"text": ...}`, `GET /messages` lists them, `DELETE /messages` clears them; `--fail-first N` answers the first N posts with 503. |
| `send_event.py` | Plays GitHub: `python send_event.py URL EVENT PAYLOAD [--delivery ID] [--tamper] [--no-signature] [--bad-secret]`. |
| `push.json`, `workflow_run.json` | Sample payloads. |

## The contract your receiver must meet

```text
POST /webhook   (raw JSON body; headers X-Hub-Signature-256, X-GitHub-Delivery, X-GitHub-Event)
  bad or missing signature            -> 401 {"error": ...}; nothing queued, nothing remembered
  delivery id already seen            -> 409 {"status": "duplicate"}
  event "ping"                        -> 200 {"status": "pong"}
  event "push" or "workflow_run"      -> 202 {"status": "queued"}; later ONE message is POSTed to the sink
  any other event                     -> 202 {"status": "ignored"}
push message:         push to main by ana: 2 commit(s), head 9fceb02
workflow_run message: workflow 'Deploy brewbase' on main: failure (run 57)
```

## Steps

1. **Set up:** `bash setup.sh` creates `~/c05-lab14` with a virtual environment, copies the files and starts the chat sink on 8142. Then read `receiver.py`: it has `TODO`s and one deliberate bug (`signature_ok` returns `True`).
2. **Run the starter and see the problem:** in one terminal `cd ~/c05-lab14 && WEBHOOK_SECRET=lab-webhook-secret .venv/bin/python receiver.py`; in another `.venv/bin/python send_event.py http://127.0.0.1:8141/webhook push push.json --tamper`. It answers `202` for a tampered request.
3. **Signature:** implement `signature_ok(body, header)`: the header must start with `sha256=`; compute `"sha256=" + HMAC-SHA256(SECRET, body).hexdigest()` over the **raw bytes** (`request.get_data()`), and compare with `hmac.compare_digest`. A missing header returns `False`. Return `401` from the route.
4. **Delivery ids:** read `X-GitHub-Delivery` (missing: `400`). Under a lock, return `409` if the id is in `seen_deliveries`, otherwise add it. Do this **after** the signature check.
5. **Routing:** `ping` returns `200 {"status": "pong"}`; events other than `push` and `workflow_run` return `202 {"status": "ignored"}`; parse the JSON only now (`request.get_json(silent=True)`, `400` if it is not an object).
6. **Queue:** put `(event, payload)` on `work_queue` and return `202 {"status": "queued"}` at once.
7. **Worker and messages:** implement `format_message` (the two formats above; use the branch from `ref`, `pusher.name`, `len(commits)`, the first 7 characters of `after`, and for `workflow_run` the `name`, `head_branch`, `conclusion` and `run_number`) and make the worker POST `{"text": ...}` to `SINK_URL` with a timeout and a retry for 5xx. A worker must not die when one event is bad: catch `Exception` there, log it, carry on.
8. **Try it:** restart the receiver and send, in order: a signed push; the same delivery again (`--delivery ID`); a tampered one; a `workflow_run`; `curl -s http://127.0.0.1:8142/messages`. Expect `202`, `409`, `401`, `202` and exactly two messages.
9. **Secret hygiene:** the secret comes from `WEBHOOK_SECRET`; refuse to start without it; never print it or the signatures.
10. **Check:** `bash check.sh`. It uses its own sink and receiver on ports 8143 and 8144, so you can leave yours running.

## Validation

`check.sh` runs `acceptance.py`, which starts a fresh sink and your receiver, then requires:

| Check | Expected |
|---|---|
| no signature / wrong secret / body changed after signing | `401` each, and no chat message |
| signed push | `202`; exactly one message naming branch, pusher, commit count and head |
| same delivery id again | `409`; still one message |
| signed workflow_run | `202`; one more message with the workflow name and conclusion |
| signed ping | `200` |
| unknown event type | `202`, no message |
| response time | under 2 seconds |

Then it checks the source: `hmac.compare_digest` is used, the raw body is read (`get_data` or `request.data`) and no secret literal is assigned in the code. Right after `setup.sh` the check must **fail**; after your implementation (or `solution.sh`) it must pass.

## Troubleshooting

- `Address already in use` on 8141: an old receiver is still running; stop it (Ctrl+C) or `kill $(cat ~/c05-lab14/receiver.pid)` if you recorded its pid.
- Every request gets `401`: the receiver and `send_event.py` use different secrets. Both default to `lab-webhook-secret` only if `WEBHOOK_SECRET` is set the same way in both shells.
- A valid delivery gets `401` only when the body has non-ASCII characters or newlines: you are signing something other than the raw bytes; use `request.get_data()`.
- Two messages for one event: the id was recorded after queueing, or you queue both in the route and in the worker.
- The sink shows no message: look at the worker; it must log exceptions (a `KeyError` in `format_message` otherwise kills it silently).
- `check.sh` says the source has a hard-coded secret: the code contains something like `SECRET = "..."`; read it from the environment.

## Reference solution and cleanup

`bash solution.sh` installs a finished `receiver.py` (try the lab yourself first). `bash cleanup.sh` stops the sink and any receiver whose pid was recorded, and removes `~/c05-lab14`; `bash check.sh --cleaned` confirms it. Close any receiver you started by hand with Ctrl+C.
