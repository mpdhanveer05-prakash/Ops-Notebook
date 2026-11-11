#!/usr/bin/env python3
"""brewbase-mini client (course C01, lesson L12).
Usage: python3 brewbase_client.py menu | order <item_id> | orders | health
Set BREWBASE_URL to talk to a server elsewhere (default http://127.0.0.1:8080)."""
import json
import os
import sys
import urllib.error
import urllib.request

BASE_URL = os.environ.get("BREWBASE_URL", "http://127.0.0.1:8080")


def call(method, path, body=None):
    """Send one HTTP request; return (status code, decoded JSON reply)."""
    data = json.dumps(body).encode("utf-8") if body is not None else None
    request = urllib.request.Request(BASE_URL + path, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as err:  # the server answered with a 4xx or 5xx code
        status, raw = err.code, err.read()
    except OSError as err:                 # no HTTP answer at all (refused, timed out, reset...)
        sys.exit(f"ERROR cannot reach {BASE_URL}: {getattr(err, 'reason', err)}")
    try:
        reply = json.loads(raw)
    except ValueError:
        sys.exit(f"ERROR HTTP {status} from {BASE_URL}{path} is not JSON. Is this really brewbase-mini?")
    if status >= 400:
        sys.exit(f"HTTP {status}  {json.dumps(reply)}")
    return status, reply


def main():
    args = sys.argv[1:] or ["menu"]
    if args[0] == "menu":
        status, menu = call("GET", "/menu")
        print(f"HTTP {status}")
        for item in menu:
            print(f"{item['id']:>3}  {item['name']:<18}{item['price_cents'] / 100:>6.2f}")
    elif args[0] == "order" and len(args) == 2 and args[1].isdigit():
        status, order = call("POST", "/orders", {"item_id": int(args[1])})
        print(f"HTTP {status}  order #{order['id']}: {order['item']} ({order['status']})")
    elif args[0] == "orders":
        status, orders = call("GET", "/orders")
        print(f"HTTP {status}  {len(orders)} order(s)")
        for order in orders:
            print(f"  #{order['id']} {order['item']} ({order['status']})")
    elif args[0] == "health":
        status, reply = call("GET", "/healthz")
        print(f"HTTP {status}  {json.dumps(reply)}")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
