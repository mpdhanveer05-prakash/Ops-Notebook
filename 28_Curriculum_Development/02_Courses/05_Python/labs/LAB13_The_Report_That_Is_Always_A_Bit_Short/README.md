# C05-LAB13 The report that is always a bit short

> Lesson: [C05-L13 Robust API clients - pagination, rate limits and retries](../../lessons/L13_Robust_API_Clients_Pagination_Rate_Limits_And_Retries.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft (setup, check and solution were run with CPython 3.13 and requests 2.32.3 under Git Bash on Windows: the check failed after setup and passed after the solution; not yet run on Ubuntu 24.04 or in CI)

## Scenario

The nightly inventory report says 100 items. The dashboard says 138. The API team has also written: your service account sent a burst of requests and was throttled. The report script has not changed in months. Find out why, fix it, and show with numbers that the fix works.

## Objective

A provided inventory-report client runs against a mock API that paginates with cursors, rate-limits and fails intermittently. Find the pagination off-by-one, the missing `Retry-After` handling and the tight retry loop, then fix and test them. Success: the report count equals the mock's ground truth across five seeded runs, and the mock's request log shows backoff.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+ with `python3-venv`. Free, no accounts, no network services: the mock API listens on `127.0.0.1` only and its token `lab-token-123` is made up. Work in `~/c05-lab13`. On a machine where the command is `python`, run the scripts with `PYTHON=python bash setup.sh` and so on.

## Prerequisites

- C05-L13 sections 4.2 to 4.7 and 7.1 to 7.5; C05-L12 for `requests` basics.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | a virtual environment is created for you |
| requests | 2.32.3 | pinned in `requirements.txt` |
| curl | any | to read `/_truth` and `/_stats` |

## The mock API

```text
GET /items?limit=N&cursor=C   {"items": [{"id", "sku", "on_hand"}, ...], "next_cursor": "c-100" | null}   (Bearer token)
GET /_truth                   {"count": n}           what the dashboard shows
GET /_stats                   {"requests", "429", "503", "violations", "log": [...]}
```

It answers `429` with `Retry-After: 1` when more than 3 requests arrive within a second, and about one request in five with `503`. `violations` counts requests that arrived too soon after a 429 (before the Retry-After had passed) or within 0.1 s after a 503: the signature of a client with no backoff. `setup.sh` starts it with seed 1; `check.sh` starts fresh mocks on port 8131 for seeds 1 to 5 (138, 200, 212, 50 and 286 items).

## Steps

1. **Set up:** `bash setup.sh`. It builds `~/c05-lab13` with a virtual environment, installs the report script as found and runs it once, printing the dashboard number and the report's number.
2. **Observe the symptom:** run the report again (`BREWBASE_TOKEN=lab-token-123 .venv/bin/python inventory_report.py`) and compare with `curl -s http://127.0.0.1:8130/_truth` and `curl -s http://127.0.0.1:8130/_stats`. Restart the mock with a different seed to try other sizes: `kill $(cat mock.pid)`, then `.venv/bin/python mock_inventory_api.py --port 8130 --seed 4 &`.
3. **Read the script** top to bottom and mark: where pages are added to the list, what is done with a non-200 status, and what happens on a 503. You are looking for three bugs.
4. **Bug 1: the pagination off-by-one.** With seed 4 (50 items, one page) the report prints 0; with seed 1 it is short by the last page. Explain why in one sentence (hint: when is a page added to `items` relative to the test on `next_cursor`?). Fix it by turning the loop into a generator `iter_items()` that yields a page's items **before** it checks for the next cursor.
5. **Bug 2: no `Retry-After` handling.** A `429` in the middle of the list makes the loop `break`, so the report is silently truncated. Treat 429 as "wait and retry the same page": read `Retry-After` (seconds), sleep that long, try again.
6. **Bug 3: the tight retry loop.** A `503` is retried up to 200 times with no sleep. Replace it with a retry helper: retry only 429, 502, 503, 504 and `requests.ConnectionError`/`Timeout`; delay `0.25 * 2 ** attempt` seconds multiplied by a random factor between 0.5 and 1 (cap 8 s); at most 6 attempts; when they are spent raise a clear exception and exit non-zero without printing a report.
7. **Also:** use one `requests.Session`, put the token in its headers once, keep the `timeout=`, and log each retry (reason, attempt, delay) to standard error without printing the token.
8. **Test your fix:** `bash check.sh`. Then look at the request log of a run you started yourself: restart the mock on 8130, run your report against it, and `curl -s http://127.0.0.1:8130/_stats | python3 -m json.tool | head -40` shows each 429 and 503 with its timestamp; after a 429 the next request should come about one second later.
9. **Write three sentences** for the API team: what the client did before, what it does now, and what they should see in their logs.

## Validation

`check.sh` starts a fresh mock for each seed, runs your report against it with the token in the environment and requires, for every seed:

| Check | Pass condition |
|---|---|
| Completeness | the line `inventory items: N` equals the mock's ground truth (`/_truth`) |
| Backoff | `/_stats` reports `violations` equal to 0 |
| No storm | at most 40 requests in total (there are at most 7 pages) |
| Clean finish | the script exits 0 |

It also fails if the script has no `timeout` or no `sleep`. Right after `setup.sh` the check must **fail**; after your fix it must pass.

## Troubleshooting

- `Address already in use`: an old mock is still running; `kill $(cat ~/c05-lab13/mock.pid)` or re-run `bash setup.sh`, which restarts it.
- Some seeds pass and others fail: you fixed the retry but not the last page (seeds 2 and 4 have exactly full pages), or you handled 503 but not 429.
- `violations` stays above 0: your first retry after a 503 is immediate, or you sleep less than `Retry-After`; keep the 50-100 % jitter factor so the first delay is at least 0.125 s, and sleep the full `Retry-After`.
- The check takes more than a minute: your backoff is much longer than needed; cap it at 8 s.
- You edited the script and re-ran `setup.sh`: your copy was saved as `inventory_report.py.mine`.

## Reference solution and cleanup

`bash solution.sh` installs a fixed `inventory_report.py` (try the lab yourself first); `bash cleanup.sh` stops the mock and removes `~/c05-lab13`; `bash check.sh --cleaned` confirms it.
