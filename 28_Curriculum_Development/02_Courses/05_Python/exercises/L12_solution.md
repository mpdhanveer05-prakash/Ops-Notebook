# C05-L12 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""List PENDING Brewbase orders and optionally cancel them.

Usage: stuck_orders.py [--cancel]
Environment: ORDERS_API_URL (default http://127.0.0.1:8070), BREWBASE_TOKEN (required), HTTP_READ_TIMEOUT (default 10)
Exit: 0 done / nothing to do, 1 some cancellations refused, 2 API unreachable or timed out, 3 configuration or auth error.
"""
import argparse
import os
import sys

import requests


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--cancel", action="store_true", help="cancel every listed order")
    args = ap.parse_args(argv)

    base = os.environ.get("ORDERS_API_URL", "http://127.0.0.1:8070").rstrip("/")
    token = os.environ.get("BREWBASE_TOKEN")
    if not token:
        print("UNKNOWN - set BREWBASE_TOKEN (the token itself is never printed)", file=sys.stderr)
        return 3
    timeout = (3.05, float(os.environ.get("HTTP_READ_TIMEOUT", "10")))

    with requests.Session() as session:
        session.headers["Authorization"] = f"Bearer {token}"
        try:
            resp = session.get(f"{base}/orders", params={"status": "PENDING"}, timeout=timeout)
            if resp.status_code == 401:
                print("UNKNOWN - the API rejected the token (401)", file=sys.stderr)
                return 3
            resp.raise_for_status()
            orders = resp.json()["items"]
            if not orders:
                print("no pending orders")
                return 0
            refused = 0
            for o in orders:
                print(f"{o['id']}  {o['customer']}  {len(o['items'])} items  created {o['created_at']}")
                if not args.cancel:
                    continue
                r = session.delete(f"{base}/orders/{o['id']}", timeout=timeout)
                if r.ok:
                    print(f"cancelled {o['id']}")
                else:
                    try:
                        message = r.json().get("error", r.reason)
                    except ValueError:
                        message = r.reason
                    print(f"could not cancel {o['id']}: {message}")
                    refused += 1
            return 1 if refused else 0
        except (requests.ConnectionError, requests.Timeout) as exc:
            print(f"CRITICAL - orders API unreachable or too slow: {type(exc).__name__}", file=sys.stderr)
            return 2
        except requests.HTTPError as exc:
            print(f"CRITICAL - orders API error: {exc}", file=sys.stderr)
            return 2


if __name__ == "__main__":
    sys.exit(main())
```

## Results (CPython 3.13, requests 2.32.3, against a fresh mock)

| Run | Output | Exit |
|---|---|---|
| plain | `1002  bo@example.test  2 items  created 2026-11-12T08:02:00Z` and the line for 1004 | 0 |
| `--cancel` | both lines plus `cancelled 1002`, `cancelled 1004` | 0 |
| plain again | `no pending orders` | 0 |
| wrong token | `UNKNOWN - the API rejected the token (401)` | 3 |
| port with no listener | `CRITICAL - orders API unreachable or too slow: ConnectionError` | 2 |
| no `BREWBASE_TOKEN` | `UNKNOWN - set BREWBASE_TOKEN (the token itself is never printed)` | 3 |
| black-hole socket, `HTTP_READ_TIMEOUT=2` | `CRITICAL - orders API unreachable or too slow: ReadTimeout` after about 2 s | 2 |

The `409` path (exit 1) was not exercised by the recorded run, because every PENDING order in the mock can be cancelled; to see it, change an order's status first or point the script at a stub that answers `409` to `DELETE`.

## Marking notes

- Required: `params=` for the status filter (not client-side filtering), timeouts on every request, `raise_for_status` or explicit status handling, the four exit codes, no token in output, no `verify=False`.
- Common mistakes: raising on the first refused cancellation (the loop must continue); catching `Exception` instead of the `requests` exception classes; printing `session.headers` while debugging; forgetting that `ConnectTimeout` and `ReadTimeout` are both `Timeout`s; no timeout on the `DELETE` calls (only on the first request).
- Extension: reuse the lab's `OrdersClient` instead of raw `requests` calls and compare the length of the two scripts.
