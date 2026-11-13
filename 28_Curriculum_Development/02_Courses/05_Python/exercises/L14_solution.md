# C05-L14 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Send one signed GitHub-style delivery to a webhook receiver, retrying safely.

Usage: notify_receiver.py URL EVENT PAYLOAD_FILE [--delivery ID]
Environment: WEBHOOK_SECRET (required)
Exit: 0 delivered (202/200) or already delivered (409), 2 receiver unreachable or failing after retries,
      3 refused (401 or other 4xx) or configuration error.
"""
import argparse
import hashlib
import hmac
import logging
import os
import random
import sys
import time
import uuid

import requests

log = logging.getLogger("notify_receiver")


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("event")
    ap.add_argument("payload_file")
    ap.add_argument("--delivery", default=None, help="delivery id (default: a new UUID); reuse it to redeliver")
    ap.add_argument("--attempts", type=int, default=4)
    args = ap.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s", stream=sys.stderr)

    secret = os.environ.get("WEBHOOK_SECRET")
    if not secret:
        print("set WEBHOOK_SECRET", file=sys.stderr)
        return 3
    with open(args.payload_file, "rb") as f:
        body = f.read()                                       # sign and send exactly these bytes
    headers = {
        "Content-Type": "application/json",
        "X-GitHub-Event": args.event,
        "X-GitHub-Delivery": args.delivery or str(uuid.uuid4()),     # chosen ONCE, reused by every retry
        "X-Hub-Signature-256": "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest(),
    }
    for attempt in range(args.attempts):
        try:
            resp = requests.post(args.url, data=body, headers=headers, timeout=(3.05, 5))
        except (requests.ConnectionError, requests.Timeout) as exc:
            reason = type(exc).__name__
        else:
            if resp.status_code in (200, 202):
                print(f"delivered {headers['X-GitHub-Delivery']}")
                return 0
            if resp.status_code == 409:
                print(f"already delivered {headers['X-GitHub-Delivery']}")
                return 0
            if resp.status_code < 500 and resp.status_code != 429:
                print(f"refused: HTTP {resp.status_code} {resp.text.strip()[:100]}", file=sys.stderr)
                return 3
            reason = f"HTTP {resp.status_code}"
        if attempt == args.attempts - 1:
            break
        delay = 0.25 * 2 ** attempt * (0.5 + random.random() / 2)
        log.warning("%s; retry %d/%d in %.2f s (same delivery id)", reason, attempt + 1, args.attempts - 1, delay)
        time.sleep(delay)
    print(f"gave up after {args.attempts} attempts", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
```

## Results (CPython 3.13, requests 2.32.3, against the lab's reference receiver and sink)

| Run | Output | Exit |
|---|---|---|
| `push.json`, `--delivery rel-1` | `delivered rel-1` (sink shows one message: `push to main by ana: 2 commit(s), head 9fceb02`) | 0 |
| same command again | `already delivered rel-1` (sink still shows one message) | 0 |
| wrong secret | `refused: HTTP 401 {"error":"invalid signature"}` | 3 |
| `workflow_run.json` | `delivered <uuid>` (second sink message: `workflow 'Deploy brewbase' on main: failure (run 57)`) | 0 |
| nothing listening | three `WARNING ConnectionError; retry n/3 ... (same delivery id)` lines, then `gave up after 4 attempts` | 2 |
| stub answering 503, 503, 202 | two `WARNING HTTP 503` retry lines, `delivered <uuid>`; the stub saw the same id three times | 0 |

The stub used for the last row:

```python
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
seen = []
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        self.rfile.read(int(self.headers["Content-Length"]))
        seen.append(self.headers["X-GitHub-Delivery"])
        code = 503 if len(seen) <= 2 else 202
        self.send_response(code); self.send_header("Content-Length", "0"); self.end_headers()
        if code == 202:
            print("ids seen:", seen, "same id every time:", len(set(seen)) == 1, flush=True)
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
```

## Marking notes

- Required: signing the bytes that are sent (not re-serialised JSON), the delivery id generated once outside the loop, retries only for network errors, 429 and 5xx with backoff and jitter, 409 treated as success, exit codes 0/2/3, no secret or signature in output.
- Common mistakes: `json=` instead of `data=body`; a new UUID per attempt; retrying 401 (it will never succeed); treating 409 as a failure and alarming on a harmless redelivery; reading the payload as text and re-encoding it; printing the signature while debugging.
- Extension: add `--timestamp` support using the signed `v0:<ts>:<body>` scheme from lesson section 7.6 and a matching receiver check.
