#!/usr/bin/env python3
"""Stand-in for the Brewbase worker: confirms PENDING orders by reserving stock. Standard library only.

The real worker consumes `order.placed` events from RabbitMQ; this stand-in polls orders-api so the
lab needs no AMQP client. Run `python worker.py --once` for a single pass (used by tests).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

ORDERS = os.environ.get("ORDERS_URL", "http://orders-api:3000")
INVENTORY = os.environ.get("INVENTORY_URL", "http://inventory-api:5000")


def call(method, url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"content-type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            return resp.status, json.loads(resp.read() or b"null")
    except urllib.error.HTTPError as err:
        return err.code, json.loads(err.read() or b"null")


def process_once():
    status, orders = call("GET", f"{ORDERS}/orders")
    if status != 200:
        return 0
    done = 0
    for order in orders:
        if order["status"] != "PENDING":
            continue
        code, _ = call("POST", f"{INVENTORY}/reservations", {"item": order["item"], "quantity": order["quantity"]})
        new_status = "CONFIRMED" if code == 201 else "REJECTED"
        call("PATCH", f"{ORDERS}/orders/{order['id']}", {"status": new_status})
        print(json.dumps({"level": "info", "order": order["id"], "status": new_status}), flush=True)
        done += 1
    return done


if __name__ == "__main__":
    if "--once" in sys.argv:
        process_once()
    else:
        while True:
            try:
                process_once()
            except Exception as exc:  # keep running; the next poll may succeed
                print(json.dumps({"level": "warn", "error": str(exc)}), flush=True)
            time.sleep(1)
