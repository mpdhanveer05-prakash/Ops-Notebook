#!/usr/bin/env bash
# C05-LAB13 reference solution: install the fixed inventory_report.py in ~/c05-lab13.
set -euo pipefail
work="$HOME/c05-lab13"
mkdir -p "$work"
cat > "$work/inventory_report.py" <<'PYEOF'
#!/usr/bin/env python3
"""inventory_report.py - nightly inventory report for Brewbase (fixed).

Usage: BREWBASE_TOKEN=... python inventory_report.py [BASE_URL]      (default http://127.0.0.1:8130)
Exit: 0 report complete, 1 the API kept failing (no partial report is printed).
"""
import logging
import os
import random
import sys
import time

import requests

log = logging.getLogger("inventory_report")
RETRY_STATUSES = {429, 502, 503, 504}
MAX_ATTEMPTS = 6
BASE_DELAY = 0.25        # seconds; doubles each attempt
MAX_DELAY = 8.0
TIMEOUT = (3.05, 10)


class GaveUp(Exception):
    """The API did not give a usable answer within the retry budget."""


def retry_delay(resp, attempt):
    """Seconds to wait before the next attempt: Retry-After if the server sent it, else backoff with jitter."""
    header = resp.headers.get("Retry-After") if resp is not None else None
    if header and header.isdigit():
        return min(float(header), 60.0)
    exp = min(MAX_DELAY, BASE_DELAY * 2 ** attempt)
    return exp * (0.5 + random.random() / 2)       # 50-100 % of the exponential value


def get_json(session, url, **params):
    """GET url and return the parsed body; retry 429/5xx and network errors, give up cleanly."""
    for attempt in range(MAX_ATTEMPTS):
        resp = None
        try:
            resp = session.get(url, params=params, timeout=TIMEOUT)
            if resp.status_code not in RETRY_STATUSES:
                resp.raise_for_status()          # other 4xx: our bug, do not retry
                return resp.json()
            reason = f"HTTP {resp.status_code}"
        except (requests.ConnectionError, requests.Timeout) as exc:
            reason = type(exc).__name__
        if attempt == MAX_ATTEMPTS - 1:
            break
        delay = retry_delay(resp, attempt)
        log.warning("%s from %s; attempt %d of %d, waiting %.2f s", reason, url, attempt + 1, MAX_ATTEMPTS, delay)
        time.sleep(delay)
    raise GaveUp(f"{url} failed {MAX_ATTEMPTS} times")


def iter_items(base, token, limit=50):
    """Yield every item, following next_cursor until it is null."""
    session = requests.Session()
    session.headers["Authorization"] = f"Bearer {token}"
    cursor = None
    while True:
        params = {"limit": limit}
        if cursor:
            params["cursor"] = cursor
        page = get_json(session, f"{base}/items", **params)
        yield from page["items"]
        cursor = page.get("next_cursor")
        if not cursor:
            return


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s", stream=sys.stderr)
    base = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8130"
    try:
        items = list(iter_items(base, os.environ.get("BREWBASE_TOKEN", "")))
    except GaveUp as exc:
        print(f"inventory report FAILED: {exc}")
        sys.exit(1)
    print(f"inventory items: {len(items)}")
    print(f"low stock (< 10): {sum(1 for i in items if i['on_hand'] < 10)}")
PYEOF
echo "installed the fixed $work/inventory_report.py"
