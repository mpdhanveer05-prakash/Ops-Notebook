---
id: C05-L13
course: C05
module: C05-M4
title: Robust API clients - pagination, rate limits and retries
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L12]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "a virtual environment with requests 2.32.3 (urllib3 2.x comes with it); optional: tenacity 9.x", "the lab's local mock inventory API (standard library only)"]
diagrams: []
labs: [C05-LAB13]
browser: {runtime: python, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Robust API clients - pagination, rate limits and retries

## 1. Lesson introduction

The nightly inventory report says 150 items. The dashboard says 212. Nobody has changed the report script in months. The API team, meanwhile, has sent a polite message: your service account produced a burst of 4,000 requests in one minute and was blocked.

Both complaints come from the same script, and both are what API clients do when they were written for the happy path:

- The API returns data in **pages**. The script reads the first few pages and stops early, or skips the last one. No error, no warning, just a smaller number.
- The API **limits** how fast a client may call it, and sometimes fails for a moment. The script treats a `429 Too Many Requests` as "no more data", and retries a `503` instantly, hundreds of times, which makes the overload worse.

These are the two failure modes that matter most in production API clients: **silently losing data** and **overloading the other side**. Neither raises an exception, which is why neither is found by running the script once on a good day.

**The problem this lesson solves:** you will implement offset, page-number, cursor and Link-header pagination as generators; handle `429` and `503` with `Retry-After`, exponential backoff and jitter; decide which requests are safe to retry and use idempotency keys for the ones that are not; stop retrying cleanly with budgets and a circuit breaker; log requests without leaking tokens; and wrap it all in a small client class. The lab gives you a broken report client and a mock API that paginates, rate-limits and fails at random, and asks you to find the three bugs.

## 2. Prerequisites

- Calling APIs with `requests`: sessions, `params=`, `json=`, `raise_for_status`, timeouts, error mapping (C05-L12).
- Exceptions and logging (C05-L08), loops and `while` termination (C05-L03).
- Python 3.12+ on ubu1 or WSL2; the lab creates a virtual environment with `requests`.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement offset, page and cursor pagination, including Link-header pagination used by GitHub-style APIs.
2. Handle 429 and 503 responses using Retry-After, exponential backoff and jitter.
3. Distinguish idempotent from non-idempotent requests and decide which are safe to retry.
4. Diagnose a client that silently loses data or overloads an API.

## 4. Conceptual explanation

### 4.1 Why APIs paginate

A list endpoint that returned every record in one response would be slow for the server to build, heavy to send and risky for the client to hold in memory (a million items). So APIs return a **page**, a slice of the full list, plus the means to ask for the next one. The client's job is to **keep asking until the API says there is nothing more**, and to be sure about what "nothing more" means for that API.

### 4.2 Four pagination styles

| Style | You send | The API returns | End of data is signalled by | Weakness |
|---|---|---|---|---|
| **Offset / limit** | `?offset=20&limit=10` | the items, often a `total` | `offset >= total`, or a short or empty page | items shift if the list changes while you page (duplicates or gaps); large offsets are slow |
| **Page number** | `?page=3&per_page=10` | the items, maybe `page` and `total_pages` | an empty page, or `page == total_pages` | same shifting problem; an empty-page test costs one extra request |
| **Cursor** | `?cursor=c-100&limit=50` | the items and an opaque `next_cursor` | `next_cursor` is `null` or absent | none of the above; but the cursor is opaque: you cannot jump to page 7 |
| **Link header** | follow the URL in the `Link` header | the items; header `Link: <url>; rel="next", <url>; rel="last"` | there is no `rel="next"` in the header | none; you must parse the header (`requests` does: `resp.links`) |

Cursor and Link-header pagination are the most robust: the server tells you exactly where to continue, so a shifting list does not cause duplicates or gaps, and the client does not do arithmetic. Offset and page styles remain common and need care. GitHub, GitLab and many others use Link headers; Stripe, Slack and Kubernetes use cursor-style tokens (`starting_after`, `next_cursor`, `continue`).

**Rules that apply to all of them:**

1. **Follow the API's end-of-data signal**, not your own guess. "The page has fewer than `limit` items, so it was the last" is true for many APIs and false for some (an API may return short pages under load or filter after paging).
2. **Process the last page.** The classic off-by-one is a loop that tests for "is there a next page?" *before* it uses the current page, and so drops the final one (section 7.2).
3. **Treat the cursor as opaque.** Pass it back exactly as received, URL-encoded by `params=`.
4. **Compare with a second source** when it matters: the `total` field, a count query, a dashboard. A report that cannot be reconciled with anything cannot be trusted.
5. **Stream the pages** instead of collecting them (section 4.3), unless you really need a list.

### 4.3 Generators: one item at a time

A **generator function** contains `yield`. Calling it does not run the body; it returns an iterator that runs the body until the next `yield` each time the caller asks for an item. For pagination this is ideal:

```python
def iter_items(...):
    while True:
        page = fetch_next_page(...)
        yield from page["items"]      # hands the items out one by one
        if no more pages: return
```

The caller writes `for item in iter_items(...):` and never sees pages. Pages are fetched **lazily**, only when the loop needs more items, so memory use is one page, and a caller that stops early (`break`, `itertools.islice(iter_items(), 100)`) does not fetch the rest. `list(iter_items(...))` collects everything when you need a list. `yield from` delegates to another iterable.

### 4.4 Rate limits

An API protects itself and its other clients by limiting each caller, for example "100 requests per minute". When you exceed the limit the server answers **`429 Too Many Requests`**, usually with:

- **`Retry-After`**: how long to wait before trying again. The value is either a whole number of seconds (`Retry-After: 30`) or an HTTP date (`Retry-After: Fri, 13 Nov 2026 05:00:30 GMT`).
- **Informative headers**, whose names vary: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset` (GitHub style), or the standardising `RateLimit-*` headers. They tell you your **budget** before you hit the wall.

A well-behaved client does three things: it **waits as told** (`Retry-After` wins over its own schedule), it **slows down before** it hits the limit if the headers say it is close (`Remaining: 0` means pause until `Reset`), and it **never treats 429 as an answer**. A `429` carries no data; it says "ask again later". The buggy client in the lab treats it as the end of the list.

Some servers return `503 Service Unavailable` (also with `Retry-After`) when they are overloaded or restarting. `502 Bad Gateway` and `504 Gateway Timeout` come from proxies and load balancers in front of the real service. These four (429, 502, 503, 504) are the usual **retryable statuses**: the request might succeed later without any change. A `400`, `401`, `403`, `404`, `409` or `422` will fail the same way again, so retrying them only wastes budget and hides bugs.

### 4.5 Retries done properly

A retry is a bet that the failure was temporary. To make it a good bet and avoid harming the server:

- **Limit the attempts.** A maximum of 3 to 6 attempts for interactive and batch scripts is typical.
- **Wait between attempts, and wait longer each time.** **Exponential backoff** doubles the wait: 0.25 s, 0.5 s, 1 s, 2 s, 4 s, with an upper cap (say 8 s or 30 s). It gives a struggling server room to recover.
- **Add jitter.** If 200 clients all failed at the same moment and all wait exactly 2 s, they all return together and fail together. **Jitter** randomises the wait (for example between 50 % and 100 % of the exponential value, or "full jitter": a random value between 0 and the exponential value). Clients spread out.
- **Obey `Retry-After`** when the server sends it, instead of your own formula.
- **Set a retry budget:** a total time (or total number of retries across the whole run) after which the script gives up, so that one sick endpoint cannot hold a nightly job for hours.
- **Retry only what is safe to repeat** (section 4.6), and only for retryable failures: connection errors, timeouts, and 429/502/503/504.
- **Log every retry** with the reason and the delay. Silent retries hide a flapping dependency until it breaks completely.

Two ways to implement it. You can write the loop yourself (about 25 lines; section 7.5), which is clear and fully testable. Or use a library: **urllib3's `Retry`**, mounted on a `requests` session through an `HTTPAdapter`, retries connection errors and chosen status codes with `backoff_factor` and honours `Retry-After` (section 7.6; note its first retry has no delay and it has no jitter unless you set `backoff_jitter`); **`tenacity`** is a general-purpose retry decorator with stop, wait, retry-condition and logging hooks that works for any function, not only HTTP (section 7.7).

### 4.6 Idempotency: which requests may be repeated

A request is **idempotent** if doing it twice leaves the system in the same state as doing it once. `GET`, `HEAD`, `PUT` and `DELETE` are idempotent by definition of the HTTP standard; `POST` is not.

The danger is the **unknown outcome**: you send a `POST /orders`, the server creates the order, and the response is lost (a timeout, a connection reset, a `503` from a proxy). You do not know whether the order exists. A blind retry may create a **second** order. A client that never retries a `POST` loses the order if it did not arrive. Neither is acceptable for payments, orders or tickets.

The standard solution is an **idempotency key**: the client generates a unique value (a UUID) once per *logical* operation and sends it in a header such as `Idempotency-Key: 6f1c...`. The server remembers the key together with the result. A second request with the same key does not repeat the action; it returns the stored result. The client may then retry freely **as long as every attempt carries the same key**. APIs that document this (payment APIs are the best-known example) say how long keys are remembered. If the API you call offers no idempotency key and no way to look the object up afterwards, treat `POST` timeouts as "unknown" and reconcile by querying (for example `GET /orders?customer=...`) before creating anything again.

### 4.7 Giving up cleanly: budgets and circuit breakers

Retrying is for **brief** trouble. If a dependency is down for ten minutes, a client that keeps trying makes it worse and wastes your time. A **circuit breaker** adds memory: after N consecutive failures the client **opens the circuit** and fails immediately, without calling, for a cool-down period; then it lets one trial request through ("half-open"); a success closes the circuit, a failure reopens it. In a batch script you do not always need the full pattern, but you always need its idea: **stop after a bounded amount of pain, say so clearly, and exit non-zero**. A report that finishes with partial data and exit 0 is the worst outcome (section 6).

### 4.8 Logging without leaking secrets

Retry logs are valuable (they show a flapping API) and dangerous (they can contain the `Authorization` header or a token in a URL). Log: method, path **without secret query parameters**, status, attempt number, delay, duration. Never log headers wholesale, request bodies that may carry personal data, or URLs with `?token=`. A logging `Filter` can redact patterns as a second line of defence (section 7.8); the first line is not to put secrets into messages at all. C05-L19 covers secrets further.

### Key terms

- **Pagination:** returning a long list in slices, with a way to ask for the next slice.
- **Cursor:** an opaque token from the server that marks where the next page starts.
- **Generator:** a function with `yield` that produces values lazily, one at a time.
- **Rate limit / 429:** a cap on request frequency; the server answers 429 when it is exceeded.
- **Retry-After:** a header telling the client how many seconds (or until which date) to wait.
- **Exponential backoff:** doubling the wait between attempts.
- **Jitter:** random variation of the wait to avoid synchronised retries.
- **Idempotent / idempotency key:** safe to repeat / a client-chosen id that makes a repeated POST return the first result.
- **Circuit breaker:** a guard that fails fast after repeated failures and retests after a cool-down.
- **Retry budget:** the total time or number of retries a run may spend before giving up.

## 5. Architecture and working principles

### 5.1 The life of one request in a robust client

Every call, including each page fetch, passes through the same sequence:

```text
build request (params, headers, timeout)
   |
   v
attempt n of N ----> send ----> answer?
                                 |
        2xx ........................ return the response
        4xx except 429 ............. raise a specific exception (do not retry)
        429, 502, 503, 504 ......... retryable
        connection error / timeout . retryable (if the request is safe to repeat)
                                 |
                      retryable: is it safe to repeat? attempts left? budget left?
                           no -> raise GaveUp (clearly, with the reason)
                           yes -> compute delay: Retry-After if sent, else
                                  backoff * 2^n with jitter, capped
                                  log the retry, sleep, go to attempt n+1
```

Two layers sit on top. The **pagination layer** (a generator) asks this request layer for each page and knows nothing about retries. The **application** iterates items and knows nothing about pages. Keeping the layers separate means each can be tested alone: pagination with a fake that returns canned pages, retries with a fake that fails twice and then succeeds, and a fake `sleep` so tests do not wait.

### 5.2 Where data is lost or load is created

Reading the lab's broken client with this picture in mind finds the three bugs quickly:

| Layer | Bug | Effect |
|---|---|---|
| Pagination | the loop uses a page only **after** it has checked for a next cursor, so the last page is never added | "a bit short" report; no error |
| Rate limit | any non-200 status ends the loop (or is read as "no more items") | a 429 in the middle of the list silently truncates it |
| Retry | a `503` is retried immediately in a loop of up to 200 attempts with no sleep | request storm; the API team is paged |

All three are invisible when the API behaves. That is why this lesson's lab uses a mock that does not.

### 5.3 Working principles

- **Never infer completeness; verify it.** Use the API's own end-of-data signal and reconcile with a count when one exists.
- **A non-2xx response is never data.** Handle every status explicitly: success, retryable, or error.
- **Wait as told, back off, add jitter, and cap the total effort.**
- **Retry only the safe;** make the unsafe safe with idempotency keys, or reconcile instead.
- **Fail loudly and non-zero when you must give up.** A partial result presented as complete is the worst failure.
- **Test with a hostile fake**: an API that rate-limits, fails at random and changes under you.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The report that was always a bit short.** An inventory export looped `while response["next"]:` and added items at the top of the loop body for the *next* response, so the last page never joined the list. With 212 items and a page size of 50 it reported 150. Nothing failed; a manager noticed when two numbers disagreed. A generator that yields items before checking the cursor, plus a test with a page count that is an exact multiple of the page size, removed the bug.
- **The 429 that ended the list.** A sync job treated any response that was not `200` as the end of the data and logged "done". On busy nights the API answered 429 on page 3 of 8; the job "finished" with 40 % of the records and deleted the rest from the destination as "removed upstream". Treating 429 as "wait and retry" and anything else non-2xx as an error stopped it.
- **The retry storm.** A client retried every failed call three times immediately. When the API had a brief outage, every client tripled its traffic at the worst moment, turning a one-minute blip into a twenty-minute incident. Backoff with jitter and a retry budget turned the same blip into a short dip.
- **The duplicated shipment.** A script retried `POST /shipments` after a timeout. The first request had succeeded; the courier collected two parcels. Sending an idempotency key, which the API supported, made the retry return the first shipment.
- **Exit 0 on partial data.** A nightly job logged "gave up on page 6" and exited 0; the downstream dashboard showed yesterday's numbers as today's. Exiting 1 (or 2: "could not complete") made the scheduler alert.

## 7. Technical demonstration

Outputs were recorded with CPython 3.13, `requests` 2.32.3, `urllib3` 2.8.0 and `tenacity` 9.2.1 (3.12+ behaves the same except where a note says otherwise). The lesson's own small servers are standard library only. Retry delays contain random jitter, so your delays will differ. Examples 7.5 to 7.6 use the lab's mock inventory API (`mock_inventory_api.py`), started with `python3 mock_inventory_api.py --port 8130 --seed N`; it rate-limits to 3 requests per second (answering 429 with `Retry-After: 1`) and fails about one request in five with 503.

### 7.1 Offset, page and Link-header pagination as generators

A fake API with 23 items, `/offset`, `/page` and `/link` endpoints, and three generators:

```python
import requests

def offset_items(session, url, limit=10):
    offset = 0
    while True:
        page = session.get(url, params={"offset": offset, "limit": limit}, timeout=5).json()
        yield from page["items"]
        offset += limit
        if offset >= page["total"]:
            return

def page_items(session, url, per_page=10):
    page = 1
    while True:
        items = session.get(url, params={"page": page, "per_page": per_page}, timeout=5).json()["items"]
        if not items:                      # an empty page ends the loop: one extra request
            return
        yield from items
        page += 1

def link_items(session, url, per_page=10):
    next_url = f"{url}?per_page={per_page}"
    while next_url:
        resp = session.get(next_url, timeout=5)
        yield from resp.json()
        next_url = resp.links.get("next", {}).get("url")
```

```text
offset 23 [1, 2, 3] ... [22, 23] unique: 23
page 23 [1, 2, 3] ... [22, 23] unique: 23
link 23 [1, 2, 3] ... [22, 23] unique: 23
```

All three return the 23 items exactly once. In each, the items are yielded **before** the loop decides whether to continue, which is what keeps the last page. `resp.links` is `requests`' parsed form of the header. For page 1 the raw header and the parsed URL are:

```text
<http://127.0.0.1:64560/link?page=2&per_page=10>; rel="next", <http://127.0.0.1:64560/link?page=3&per_page=10>; rel="last"
http://127.0.0.1:64560/link?page=2&per_page=10
```

(The port differs on every run.) The cursor style is in section 7.5 and in the lab.

### 7.2 The off-by-one that loses the last page

```python
def buggy(session, url, per_page=10):
    page = session.get(url, params={"page": 1, "per_page": per_page}).json()
    n = 1
    while len(page["items"]) == per_page:       # only full pages are "worth" keeping
        yield from page["items"]
        n += 1
        page = session.get(url, params={"page": n, "per_page": per_page}).json()
```

```text
buggy 20 of 23
```

The final page has 3 items, fewer than `per_page`, so the loop exits **before** yielding it; 3 items vanish and nothing is raised. With exactly 20 items the code would work, which is how such a bug survives testing. The lab's bug is the cursor version of the same mistake (it adds a page only if there is a next cursor). The cure is the shape of 7.1: yield first, then decide.

### 7.3 The shifting-list problem

Offset paging reads positions, not items. If an item is inserted at the front between two requests, every later position moves by one:

```text
page 1 ids: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
page 2 ids: [10, 11, 12, 13, 14, 15, 16, 17, 18, 19] -> id 10 is seen twice
```

Here item 10 appears twice (and with a deletion, an item would be missed). Cursor and Link-header pagination avoid this because the server continues after a specific item. When you must use offsets on a changing list, deduplicate by id (`seen = set()`), reconcile with a total, or sort by a stable key.

### 7.4 Backoff and jitter: what the delays look like

```python
import random
random.seed(7)
BASE, CAP = 0.25, 8.0
print("attempt  exponential  full-jitter sample  50-100% sample")
for attempt in range(6):
    exp = min(CAP, BASE * 2 ** attempt)
    print(f"{attempt + 1:>7}  {exp:>11.2f}  {random.uniform(0, exp):>18.2f}  {exp * (0.5 + random.random() / 2):>14.2f}")
```

```text
attempt  exponential  full-jitter sample  50-100% sample
      1         0.25                0.08            0.14
      2         0.50                0.33            0.27
      3         1.00                0.54            0.68
      4         2.00                0.12            1.51
      5         4.00                0.15            2.87
      6         8.00                0.56            4.36
```

The exponential column doubles up to the cap of 8 s. Full jitter can pick a very short wait (0.12 s at attempt 4), which spreads clients widely but can retry too eagerly; the 50-100 % variant never waits less than half the exponential value. Either is acceptable; the lab's mock treats a retry less than 0.1 s after a 503 as a storm request, which the 50-100 % variant with a base of 0.25 s never causes. Total worst-case waiting for 5 retries without a cap is 0.25 + 0.5 + 1 + 2 + 4 = 7.75 s, which is why a budget (a total time limit) is still needed when the base or the number of attempts grows.

### 7.5 A small client class: retries, Retry-After, idempotency keys, cursor pagination

```python
# apiclient.py
import logging
import random
import time
import uuid
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime

import requests

log = logging.getLogger("apiclient")
RETRY_STATUSES = {429, 502, 503, 504}
IDEMPOTENT = {"GET", "HEAD", "PUT", "DELETE", "OPTIONS"}


class GaveUp(Exception):
    """The retry budget is spent."""


def retry_after_seconds(value):
    """Retry-After is whole seconds or an HTTP date; return seconds to wait, or None."""
    if not value:
        return None
    if value.isdigit():
        return float(value)
    try:
        when = parsedate_to_datetime(value)
    except (TypeError, ValueError):
        return None
    return max(0.0, (when - datetime.now(timezone.utc)).total_seconds())


class ApiClient:
    def __init__(self, base_url, token, max_attempts=5, base_delay=0.25, max_delay=8.0,
                 budget_seconds=30.0, sleep=time.sleep):
        self.base_url = base_url.rstrip("/")
        self.max_attempts, self.base_delay, self.max_delay = max_attempts, base_delay, max_delay
        self.budget_seconds, self.sleep = budget_seconds, sleep
        self.session = requests.Session()
        self.session.headers["Authorization"] = f"Bearer {token}"

    def __repr__(self):
        return f"ApiClient({self.base_url!r})"          # never the token

    def _delay(self, resp, attempt):
        wanted = retry_after_seconds(resp.headers.get("Retry-After")) if resp is not None else None
        if wanted is not None:
            return min(wanted, self.max_delay * 4)       # obey the server, within reason
        ceiling = min(self.max_delay, self.base_delay * 2 ** attempt)
        return ceiling * (0.5 + random.random() / 2)     # 50-100 % of the exponential value

    def request(self, method, path, **kwargs):
        kwargs.setdefault("timeout", (3.05, 10))
        retryable = method.upper() in IDEMPOTENT or "Idempotency-Key" in kwargs.get("headers", {})
        started = time.monotonic()
        for attempt in range(self.max_attempts):
            resp, reason = None, None
            try:
                resp = self.session.request(method, f"{self.base_url}{path}", **kwargs)
                if resp.status_code not in RETRY_STATUSES:
                    return resp                          # success, or a 4xx the caller must handle
                reason = f"HTTP {resp.status_code}"
            except (requests.ConnectionError, requests.Timeout) as exc:
                reason = type(exc).__name__
            last = attempt == self.max_attempts - 1
            delay = self._delay(resp, attempt)
            out_of_budget = time.monotonic() - started + delay > self.budget_seconds
            if not retryable or last or out_of_budget:
                raise GaveUp(f"{method} {path}: {reason}; {'not retryable' if not retryable else 'gave up'} "
                             f"after {attempt + 1} attempt(s)")
            log.warning("%s %s -> %s; attempt %d/%d, waiting %.2f s", method, path, reason,
                        attempt + 1, self.max_attempts, delay)
            self.sleep(delay)

    def create(self, path, payload):
        """POST with an idempotency key so that a retry cannot create a duplicate."""
        key = str(uuid.uuid4())
        return self.request("POST", path, json=payload, headers={"Idempotency-Key": key})

    def paginate(self, path, limit=50):
        """Yield every item of a cursor-paginated endpoint."""
        cursor = None
        while True:
            params = {"limit": limit, **({"cursor": cursor} if cursor else {})}
            resp = self.request("GET", path, params=params)
            resp.raise_for_status()
            body = resp.json()
            yield from body["items"]                     # use the page BEFORE deciding to stop
            cursor = body.get("next_cursor")
            if not cursor:
                return
```

Points to read in the code: `request` retries only retryable statuses and network errors, and only for idempotent methods or requests that carry an idempotency key; the delay comes from `Retry-After` when present; every retry is logged without headers; `GaveUp` says why and how many attempts were made; the budget check stops the loop when the next sleep would exceed `budget_seconds`; the `sleep` function is injectable so tests can pass `lambda s: None`. Other 4xx statuses are returned to the caller (`paginate` calls `raise_for_status()` so they stop the iteration loudly).

Run against the lab's mock with seed 2 (200 items, 4 full pages, so also the "exact multiple of the page size" edge case), with logging at INFO:

```python
import json, logging, urllib.request
from apiclient import ApiClient
logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
base = "http://127.0.0.1:8130"
c = ApiClient(base, "lab-token-123")
items = list(c.paginate("/items"))
st = json.load(urllib.request.urlopen(base + "/_stats"))
print(len(items), "items;", {k: st[k] for k in ("requests", "429", "503", "violations")})
```

```text
WARNING GET /items -> HTTP 503; attempt 1/5, waiting 0.16 s
WARNING GET /items -> HTTP 429; attempt 2/5, waiting 1.00 s
WARNING GET /items -> HTTP 503; attempt 3/5, waiting 0.53 s
200 items; {'requests': 7, '429': 1, '503': 2, 'violations': 0}
```

All 200 items arrived, as the mock's `/_truth` would confirm. Four pages needed seven requests: two 503s were retried after jittered pauses, and the 429 was retried after exactly the 1 second the server asked for (`Retry-After: 1`). `violations: 0` means no retry arrived sooner than allowed (the mock counts requests that follow a 429 or 503 too quickly). Your exact sequence of failures depends on the mock's seed and on timing, but the totals must match.

### 7.6 The library route: urllib3 Retry on a requests session

```python
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

retry = Retry(total=5, backoff_factor=0.25, status_forcelist=(429, 502, 503, 504),
              allowed_methods=frozenset({"GET", "HEAD", "PUT", "DELETE", "OPTIONS"}),
              respect_retry_after_header=True)
s = requests.Session()
s.mount("http://", HTTPAdapter(max_retries=retry))
s.mount("https://", HTTPAdapter(max_retries=retry))
s.headers["Authorization"] = "Bearer lab-token-123"
page = s.get("http://127.0.0.1:8130/items", params={"limit": 50}, timeout=(3.05, 10)).json()
```

Run against the mock for every page, seed 3 gave:

```text
items 212 pages 5 truth 212
{'requests': 6, '429': 1, '503': 0, 'violations': 0}
```

and seed 1:

```text
items 138 pages 3 truth 138
{'requests': 5, '429': 1, '503': 1, 'violations': 1}
```

All items arrived both times: `Retry` honoured the `Retry-After` of the 429 and retried the 503. But seed 1 shows `violations: 1`: urllib3 makes the **first** retry immediately (the delay is `backoff_factor * 2 ** (retries - 1)` and is 0 for the first retry), and it adds no jitter, so a 503 is retried at once. That is acceptable for a client that talks to one server, and bad for a thundering herd. Set `backoff_jitter=0.2` (urllib3 2.x) for a random addition, and remember the library cannot know about idempotency keys on POST (`allowed_methods` is by method name only), and that when the retries run out `requests` raises `requests.exceptions.RetryError` (for status codes) or `ConnectionError`, so handle them. Choose the library route when you want less code and are happy with these defaults, and the hand-written loop (7.5) when you need `Retry-After` dates, budgets, idempotency keys or custom logging.

### 7.7 tenacity: a retry decorator for any function

```python
import logging
from tenacity import retry, retry_if_exception_type, stop_after_attempt, wait_exponential_jitter, before_sleep_log

log = logging.getLogger("demo")
class Flaky(Exception): pass

calls = {"n": 0}

@retry(retry=retry_if_exception_type(Flaky), stop=stop_after_attempt(4),
       wait=wait_exponential_jitter(multiplier=0.1, max=1, jitter=0.1),
       before_sleep=before_sleep_log(log, logging.WARNING), reraise=True)
def fetch():
    calls["n"] += 1
    if calls["n"] < 3:
        raise Flaky(f"attempt {calls['n']} failed")
    return "data"

print(fetch(), "after", calls["n"], "calls")
```

```text
WARNING Retrying __main__.fetch in 0.167 seconds as it raised Flaky: attempt 1 failed.
WARNING Retrying __main__.fetch in 0.268 seconds as it raised Flaky: attempt 2 failed.
data after 3 calls
```

`retry_if_exception_type` says which failures to retry, `stop_after_attempt(4)` bounds the effort, `wait_exponential_jitter` gives doubling waits with random jitter, `before_sleep_log` logs each retry, and `reraise=True` raises the **original** exception when the attempts run out (without it, tenacity raises its own `RetryError`). tenacity 9.x deprecates the `initial=` argument of `wait_exponential_jitter` in favour of `multiplier=`. It suits retrying a database call or a subprocess just as well as an HTTP call; for HTTP specifically you still must decide which statuses are retryable (`retry_if_result` with a status check, or raise your own exception from the call).

### 7.8 Idempotency keys: duplicates with and without

A fake `POST /orders` that creates the order but then loses the reply (it answers `503` the first time), and that stores results by `Idempotency-Key`:

```python
# a blind retry with plain requests, no key
r = requests.post(f"{base}/orders", json={"customer": "gus"}, timeout=5)
print("first try:", r.status_code)
r = requests.post(f"{base}/orders", json={"customer": "gus"}, timeout=5)
print("blind retry:", r.status_code, "-> orders on the server:", len(ORDERS))

# the ApiClient from 7.5
try:
    c.request("POST", "/orders", json={"customer": "gus"})
except GaveUp as e:
    print("plain POST:", e)
print("orders so far:", len(ORDERS))
# (state reset: one order lost its reply again)
r = c.create("/orders", {"customer": "gus"})
print("create():", r.status_code, "-> orders on the server:", len(ORDERS))
```

```text
first try: 503
blind retry: 201 -> orders on the server: 2
plain POST: POST /orders: HTTP 503; not retryable after 1 attempt(s)
orders so far: 1
create(): 201 -> orders on the server: 1
```

The blind retry created **two** orders for one intention. The client's plain `request("POST", ...)` refuses to retry and reports an unknown outcome (the order does exist, but the client cannot know: the server holds one). `create()` sent an `Idempotency-Key`, was retried once after the 503 (a WARNING line is logged), and the server, recognising the key, returned the stored order instead of creating another: **one** order. The key must be generated **once per logical operation**, outside the retry loop, which is why `create` makes it and `request` reuses it for every attempt.

### 7.9 Giving up cleanly: a small circuit breaker, and Retry-After dates

```python
import time

class CircuitOpen(Exception):
    pass

class Breaker:
    def __init__(self, failures=3, cooldown=30.0, clock=time.monotonic):
        self.max_failures, self.cooldown, self.clock = failures, cooldown, clock
        self.failures, self.opened_at = 0, None

    def call(self, func, *a, **kw):
        if self.opened_at is not None:
            if self.clock() - self.opened_at < self.cooldown:
                raise CircuitOpen(f"open; retry in {self.cooldown - (self.clock() - self.opened_at):.0f} s")
            self.opened_at = None                      # half-open: allow one trial call
        try:
            result = func(*a, **kw)
        except ConnectionError:
            self.failures += 1
            if self.failures >= self.max_failures:
                self.opened_at = self.clock()
            raise
        self.failures = 0
        return result
```

Driven with a fake clock and a function that always raises `ConnectionError`, then one that works after the cool-down:

```text
1 ConnectionError refused
2 ConnectionError refused
3 ConnectionError refused
4 CircuitOpen open; retry in 30 s
5 CircuitOpen open; retry in 30 s
ok 0
```

After three failures the circuit opened: calls 4 and 5 failed instantly without touching the network. At clock = 31 s the cool-down had passed, a trial call succeeded and the failure count returned to 0. A batch script can use the same idea in one line: stop after N consecutive failed pages and exit non-zero.

`Retry-After` may be seconds or a date, and the helper in 7.5 handles both:

```python
retry_after_seconds("7")                                                     # 7.0
retry_after_seconds("Fri, 13 Nov 2026 05:00:30 GMT")  # 30.0 if it is 05:00:00 UTC; never below 0
retry_after_seconds("soon")                                                  # None: fall back to backoff
```

```text
7.0 30.0 None None
```

(The recorded run passed a fixed "now" of 05:00:00 UTC to the date example; in the client the real clock is used. The fourth `None` is for a missing header.)

### 7.10 Logging without leaking the token

```python
import logging, re

class RedactFilter(logging.Filter):
    PATTERNS = [(re.compile(r"(Bearer\s+)[A-Za-z0-9._~+/=-]+"), r"\1[REDACTED]"),
                (re.compile(r"([?&](?:token|api_key|access_token)=)[^&\s]+"), r"\1[REDACTED]")]
    def filter(self, record):
        text = record.getMessage()
        for pattern, repl in self.PATTERNS:
            text = pattern.sub(repl, text)
        record.msg, record.args = text, None
        return True

handler = logging.StreamHandler()
handler.addFilter(RedactFilter())
handler.setFormatter(logging.Formatter("%(levelname)s %(message)s"))
log = logging.getLogger("http")
log.addHandler(handler); log.setLevel(logging.INFO)
log.info("GET %s headers=%s", "https://api.example/items?limit=50&token=abc123", {"Authorization": "Bearer ghp_abcDEF123"})
log.info("GET %s -> %d in %.2f s", "/items", 200, 0.12)
```

```text
INFO GET https://api.example/items?limit=50&token=[REDACTED] headers={'Authorization': 'Bearer [REDACTED]'}
INFO GET /items -> 200 in 0.12 s
```

The first message was deliberately careless (headers in a log call); the filter rewrote the token in the URL and the bearer value, so neither reaches the handler. Treat the filter as a safety net: the right fix is not to log headers.

## 8. Hands-on lab

The full lab is in [`../labs/LAB13_The_Report_That_Is_Always_A_Bit_Short/README.md`](../labs/LAB13_The_Report_That_Is_Always_A_Bit_Short/README.md). Summary:

- **Objective:** a provided `inventory_report.py` runs against a mock API that paginates with cursors, rate-limits and fails intermittently. The nightly report shows fewer items than the dashboard and the API team complains of request storms. Find the three bugs, fix them and prove the fix.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 90 minutes; local mock only, no accounts or secrets (the token `lab-token-123` is made up).
- **You will:** run the report and compare it with the dashboard number (`/_truth`); read the mock's request statistics (`/_stats`); find the pagination off-by-one, the missing `Retry-After` handling (a 429 ends the list) and the tight retry loop (503 retried 200 times with no sleep); fix them with a generator, backoff with jitter and a retry budget; and write down what each bug would have looked like in the API team's logs.
- **Validation:** `check.sh` starts a fresh mock for each of five seeds (item counts 138, 200, 212, 50 and 286, covering an exact multiple of the page size and a single page), runs your report and requires that the reported count equals the mock's ground truth, that no request came back too soon after a 429 or 503, and that the total request count stays small. Right after `setup.sh` the check must **fail**; after your fix it must pass.

**Browser practice:** the in-browser Python on this page runs pagination generators and a retry helper against a mock API built into the page, with a fake clock so that backoff does not wait; the lab's real HTTP client needs a terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The report is shorter than the dashboard, no error | Last page dropped (checking for the next page before using the current one), or an early `break` on a non-200 | Yield the current page first; treat only the API's end-of-data signal as the end |
| Item count is right on small data and wrong on large data | Page-size assumptions (`len(page) < limit` means last) or exact-multiple edge case | Test with 0, 1, `limit`, `limit + 1` and `2 * limit` items |
| Duplicates or gaps in an offset-paginated export | The list changed while paging | Use cursors; or deduplicate by id and reconcile with a total |
| `429` appears in logs and the job "succeeds" with less data | 429 treated as an answer | Wait `Retry-After` seconds and retry the same page |
| The API owner reports bursts of thousands of requests | Retry loop with no sleep, or `for attempt in range(1000)` | Backoff with jitter, attempt limit and a total budget |
| All your cron jobs fail together every hour and recover together | Same fixed retry delay everywhere (synchronised retries) | Add jitter; spread the schedules |
| Duplicate orders or tickets after a network blip | A `POST` was retried blindly after a timeout | Idempotency key, or reconcile by querying before creating |
| `requests.exceptions.RetryError: ... too many 503 error responses` | urllib3 `Retry` ran out | Catch `RetryError` and `ConnectionError`; give up cleanly with a non-zero exit |
| The job runs for hours on a sick API | No total budget or circuit breaker | Cap total time or total retries; exit 2 with a clear message |
| A token appears in the retry logs | Headers or `?token=` URLs were logged | Log method, path, status and delay only; add a redaction filter as a net |
| Tests take minutes | Real `time.sleep` in retry code | Inject the sleep function and pass a no-op in tests |
| `Retry-After` ignored | Code reads only seconds and the server sent an HTTP date | Parse both forms (section 7.5) |

## 10. Best practices

- Write pagination as a generator that yields each page's items **before** it decides whether to continue; follow the API's own end-of-data signal.
- Test the edges: empty, one item, exactly one page, one page plus one item, many pages.
- Reconcile with a second source (total, count query, dashboard) wherever a wrong number matters.
- Retry only 429/502/503/504 and network errors; never retry other 4xx.
- Obey `Retry-After`; otherwise exponential backoff with jitter and a cap; bound attempts and total time.
- Retry only idempotent requests, or POSTs that carry an idempotency key generated once per operation.
- Fail loudly: raise a clear error and exit non-zero when data may be incomplete.
- Slow down before the limit when `RateLimit-Remaining` or `X-RateLimit-Remaining` says you are close.
- Log every retry (reason, attempt, delay) and never log tokens or full headers.
- Make `sleep` and the clock injectable; test with a fake API that rate-limits, fails and shifts.

## 11. Knowledge check

1. A client loop looks like this. For an API with 120 items and a page size of 50, how many items does it collect, and why? What is the one-line fix?

   ```python
   page = get_page(None)
   items = []
   while page["next_cursor"]:
       items.extend(page["items"])
       page = get_page(page["next_cursor"])
   ```
2. An API returns the header `Link: <https://api.example/items?page=3>; rel="next", <https://api.example/items?page=9>; rel="last"`. What URL do you request next, how do you get it in `requests`, and what tells you that you have reached the last page?
3. Name two weaknesses of offset pagination on a list that changes during the export, and the style that avoids them.
4. Multiple choice. The server answers `429` with `Retry-After: 30`. Which is correct?
   - (a) Retry immediately, at most three times.
   - (b) Treat the response as the end of the data.
   - (c) Wait about 30 seconds, then retry the same request.
   - (d) Switch to `verify=False`.
5. Compute the exponential delays, without jitter, for attempts 1 to 5 with a base of 0.5 s, factor 2 and a cap of 4 s. Why add jitter, and what does a retry budget protect against?
6. Which of these may be retried blindly after a timeout and which need an idempotency key (or a lookup first): `GET /reports/7`, `PUT /orders/12`, `DELETE /orders/12`, `POST /payments`? Explain the "unknown outcome" problem in two sentences.
7. A client receives these statuses for different calls: 400, 401, 404, 409, 429, 502, 503. Which should it retry, and which should raise immediately?
8. Practical. Write a generator `iter_pages(get, first_url)` where `get(url)` returns `(items, next_url_or_None)`, that yields every item and fetches pages lazily. Show a test using a fake `get` that proves the last page is included when it is shorter than the others.
9. A nightly job exits 0 after logging "gave up on page 6 of 8". Why is that a defect, and what should it do instead?
10. Why does this log line break a security rule, and how would you fix it? `log.info("calling %s with %s", url, session.headers)`

Answers: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 12. Practical assignment

**Task: the low-stock report, done robustly.** Two parts, both against the lab's mock inventory API (start it with `python3 mock_inventory_api.py --port 8130 --seed 5`).

**Part A: Link-header pagination, tested without a network.** Write `link_pages(session, url, **params)`, a generator that yields the items of each page of a GitHub-style API and follows `rel="next"` (`resp.links`) until there is no next link. Write pytest tests with a fake session (no HTTP) that cover: all items in order across three pages; a last page shorter than the others; a last page exactly as large as the others; a single page; an empty list; and laziness (only the first page is fetched after `next()`).

**Part B: `low_stock.py`.** Write a script `low_stock.py [BASE_URL] [--max-requests N]` that streams the cursor-paginated `/items` endpoint of the mock and prints `K of N items low` (an item is low when `on_hand < 5`), the first five low SKUs in sorted order, and a line `reconciled: yes` or `reconciled: NO - dashboard says M` using the `/_truth` endpoint. Requirements:

1. Memory use is one page: use a generator, not a list of all items.
2. 429 responses are retried after `Retry-After`; 502/503/504 and network errors are retried with exponential backoff and jitter, at most 5 attempts per request.
3. A retry budget: after `--max-requests` requests in total (default 40) the script prints `INCOMPLETE - ...` and exits 2 instead of printing a report.
4. The token comes from `BREWBASE_TOKEN`; no headers or tokens appear in any output.
5. Exit 0 only when the report is complete and reconciled.

**Acceptance criteria:** the pytest tests pass; for each of the seeds 1 to 5 the script prints `reconciled: yes`; the mock's `/_stats` shows `violations: 0` after each run; with `--max-requests 4` against seed 5 the script prints `INCOMPLETE` and exits 2; searching the output for `lab-token-123` finds nothing.

Hints: [`../exercises/L13_hints.md`](../exercises/L13_hints.md) · Reference solution: [`../exercises/L13_solution.md`](../exercises/L13_solution.md) · Knowledge-check answers: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 13. Lesson summary

- APIs paginate; the client must follow the API's end-of-data signal and keep the last page. Offset and page styles can duplicate or skip items when the list changes; cursor and Link-header styles continue after a specific item.
- Generators (`yield`, `yield from`) stream pages lazily: one page in memory and early exit for free. Yield a page's items before deciding whether to stop.
- A `429` is "ask later", never an answer. Obey `Retry-After` (seconds or a date); watch `RateLimit` headers; retry 429, 502, 503, 504 and network errors; never retry other 4xx.
- Retry with exponential backoff, jitter, a cap, an attempt limit and a total budget; log every retry; make sleep injectable for tests.
- Only idempotent requests may be repeated blindly. A POST needs an idempotency key (one per logical operation, reused by every attempt) or a lookup before repeating.
- Give up cleanly: a circuit breaker or budget, a clear error and a non-zero exit. Partial data presented as complete is the worst outcome.
- Never log tokens or full headers; redaction is a net, not a plan.
- Libraries: urllib3 `Retry` (first retry immediate, no jitter by default) and `tenacity` (general purpose); a hand-written loop gives you budgets, dates and keys.

## 14. Further learning

Optional. This lesson is complete without these.

- [Microsoft REST API Guidelines](https://github.com/microsoft/api-guidelines) (Microsoft): sections on collections (pagination), long-running operations and throttling show how API designers intend clients to behave, which is the other side of this lesson.
- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): reference pages for the `429`, `503` and `Retry-After` semantics and for the idempotent methods.
