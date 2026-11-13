#!/usr/bin/env python3
"""inventory_report.py - nightly inventory report for Brewbase (as found; C05-LAB13 starting point).

Usage: BREWBASE_TOKEN=... python inventory_report.py [BASE_URL]      (default http://127.0.0.1:8130)
Prints how many inventory items the API returned and how many are low on stock (on_hand < 10).
"""
import os
import sys

import requests

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8130"
TOKEN = os.environ.get("BREWBASE_TOKEN", "")


def get_page(cursor=None):
    params = {"limit": 50}
    if cursor:
        params["cursor"] = cursor
    for attempt in range(200):
        resp = requests.get(f"{BASE}/items", params=params, headers={"Authorization": f"Bearer {TOKEN}"}, timeout=5)
        if resp.status_code == 503:
            continue
        return resp
    raise RuntimeError("inventory API kept failing")


def fetch_all():
    items = []
    resp = get_page()
    page = resp.json()
    while page.get("next_cursor"):
        items.extend(page["items"])
        resp = get_page(page["next_cursor"])
        if resp.status_code != 200:
            break
        page = resp.json()
    return items


if __name__ == "__main__":
    items = fetch_all()
    low = [i for i in items if i["on_hand"] < 10]
    print(f"inventory items: {len(items)}")
    print(f"low stock (< 10): {len(low)}")
