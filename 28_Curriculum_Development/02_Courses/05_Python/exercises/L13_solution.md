# C05-L13 Practical assignment: reference solution

## Part A: `link_pages.py` and its tests

```python
"""link_pages.py - follow Link-header pagination (GitHub style) as a generator."""


def link_pages(session, url, **params):
    """Yield the items of every page, following rel="next" until there is none."""
    while url:
        resp = session.get(url, params=params or None, timeout=(3.05, 10))
        resp.raise_for_status()
        yield from resp.json()                       # use the page first ...
        url = resp.links.get("next", {}).get("url")  # ... then decide whether there is another
        params = {}                                  # the next URL already carries its query string
```

```python
from link_pages import link_pages


class FakeResponse:
    def __init__(self, items, next_url=None):
        self._items = items
        self.links = {"next": {"url": next_url, "rel": "next"}} if next_url else {}

    def raise_for_status(self):
        pass

    def json(self):
        return self._items


class FakeSession:
    def __init__(self, pages):
        self.pages, self.calls = pages, []

    def get(self, url, params=None, timeout=None):
        self.calls.append((url, params, timeout))
        return self.pages[url]


def make(sizes):
    """Pages of the given sizes linked page1 -> page2 -> ..."""
    pages, n = {}, 0
    for i, size in enumerate(sizes):
        nxt = f"https://api.test/items?page={i + 2}" if i < len(sizes) - 1 else None
        pages[f"https://api.test/items?page={i + 1}"] = FakeResponse(list(range(n, n + size)), nxt)
        n += size
    return pages


def test_all_items_in_order():
    s = FakeSession(make([10, 10, 3]))
    assert list(link_pages(s, "https://api.test/items?page=1")) == list(range(23))


def test_last_page_kept_when_short():
    s = FakeSession(make([10, 3]))
    assert len(list(link_pages(s, "https://api.test/items?page=1"))) == 13


def test_exact_multiple_of_page_size():
    s = FakeSession(make([10, 10]))
    assert len(list(link_pages(s, "https://api.test/items?page=1"))) == 20
    assert len(s.calls) == 2


def test_single_and_empty():
    assert list(link_pages(FakeSession(make([4])), "https://api.test/items?page=1")) == [0, 1, 2, 3]
    assert list(link_pages(FakeSession(make([0])), "https://api.test/items?page=1")) == []


def test_lazy_stops_early():
    s = FakeSession(make([10, 10, 10]))
    first = next(iter(link_pages(s, "https://api.test/items?page=1")))
    assert first == 0 and len(s.calls) == 1          # only page 1 was fetched
```

Result: `5 passed` with pytest 9.2 on CPython 3.13.

## Part B: `low_stock.py`

It imports the `ApiClient` from lesson section 7.5 (saved as `apiclient.py` in the same folder).

```python
#!/usr/bin/env python3
"""List low-stock SKUs from the inventory API, streaming pages.

Usage: BREWBASE_TOKEN=... low_stock.py [BASE_URL] [--max-requests N]
Exit: 0 report complete, 2 the API could not be read completely (nothing is reported as complete).
"""
import argparse
import json
import logging
import os
import sys
import urllib.request

from apiclient import ApiClient, GaveUp

ap = argparse.ArgumentParser()
ap.add_argument("base", nargs="?", default="http://127.0.0.1:8130")
ap.add_argument("--max-requests", type=int, default=40, help="retry budget: give up after this many requests")
args = ap.parse_args()
logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s", stream=sys.stderr)

client = ApiClient(args.base, os.environ.get("BREWBASE_TOKEN", ""))
total = 0
low = []
requests_made = 0
original_request = client.session.request


def counting_request(*a, **kw):
    global requests_made
    requests_made += 1
    if requests_made > args.max_requests:
        raise GaveUp(f"more than {args.max_requests} requests: budget spent")
    return original_request(*a, **kw)


client.session.request = counting_request
try:
    for item in client.paginate("/items"):           # one page in memory at a time
        total += 1
        if item["on_hand"] < 5:
            low.append(item["sku"])
except GaveUp as exc:
    print(f"INCOMPLETE - {exc}")
    sys.exit(2)
print(f"{len(low)} of {total} items low")
print("  ".join(sorted(low)[:5]) + (" ..." if len(low) > 5 else ""))
with urllib.request.urlopen(args.base + "/_truth") as r:
    truth = json.load(r)["count"]
print(f"reconciled: {'yes' if truth == total else 'NO - dashboard says ' + str(truth)}")
```

## Results (CPython 3.13, requests 2.32.3, fresh mock per seed)

| Seed | Output line 1 | reconciled | Requests (429 / 503) | violations |
|---|---|---|---|---|
| 1 | `18 of 138 items low` | yes | 5 (1 / 1) | 0 |
| 2 | `25 of 200 items low` | yes | 7 (1 / 2) | 0 |
| 3 | `27 of 212 items low` | yes | 6 (1 / 0) | 0 |
| 4 | `7 of 50 items low` | yes | 1 (0 / 0) | 0 |
| 5 | `36 of 286 items low` | yes | 7 (1 / 0) | 0 |

With `--max-requests 4` against seed 5 the script logs the retry of a 429, prints `INCOMPLETE - more than 4 requests: budget spent` and exits 2 without printing a report. The exact request and failure counts can vary slightly with timing; `reconciled: yes` and `violations: 0` must not.

## Marking notes

- Part A: items must be yielded before the next link is followed; tests must include the exact-multiple and empty cases; the laziness test must assert one call after `next()`.
- Part B: generator streaming (no list of all items), 429 handled through `Retry-After`, backoff with jitter for 5xx, a budget that covers retries, exit 2 with `INCOMPLETE` and **no** report line on failure, reconciliation against `/_truth`, token never printed.
- Common mistakes: counting only successful requests towards the budget; sleeping a fixed 1 s for every failure; retrying 4xx; printing `session.headers` for debugging; building `list(items)` and then counting; forgetting that `GaveUp` can also come from the very first page.
- Extension: replace the hand-written loop with `urllib3.Retry` and compare `violations` for seed 1 (the first retry is immediate).
