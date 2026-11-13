# C05-L16 Testing automation with pytest: reference solution

Verified on 2026-11-12 with CPython 3.13.17, pytest 9.2.0, pytest-cov 7.1.0, pytest-socket 0.8.1, responses 0.26.3, requests 2.34.2, using the `brewctl` 0.4.0 package from C05-LAB16 (`src/brewctl/client.py` provides `OrdersClient` and `ApiError`).

## `src/brewctl/stuck.py`

```python
"""Find orders stuck in PENDING for too long."""

import json
import os
import sys
from datetime import datetime, timedelta, timezone

from brewctl.client import ApiError, OrdersClient


def find_stuck(orders: list[dict], now: datetime, max_age_minutes: int = 30) -> list[int]:
    limit = timedelta(minutes=max_age_minutes)
    stuck = []
    for o in orders:
        if o.get("status") != "PENDING":
            continue
        created = datetime.fromisoformat(o["created_at"])
        if now - created >= limit:
            stuck.append(o["id"])
    return stuck


def main(argv: list[str] | None = None, now: datetime | None = None) -> int:
    now = now or datetime.now(timezone.utc)
    client = OrdersClient(os.environ.get("BREWCTL_API", "http://127.0.0.1:3000"), os.environ.get("BREWCTL_TOKEN", ""))
    try:
        orders = client.list_orders(status="PENDING")
    except ApiError as exc:
        print(f"stuck: {exc}", file=sys.stderr)
        return 3
    ids = find_stuck(orders, now)
    print(json.dumps({"stuck": ids}))
    return 1 if ids else 0
```

## `tests/test_stuck.py`

```python
import json
from datetime import datetime, timedelta, timezone

import pytest
import responses

from brewctl.stuck import find_stuck, main

NOW = datetime(2026, 11, 12, 2, 0, tzinfo=timezone.utc)


def order(oid, age, status="PENDING"):
    return {"id": oid, "status": status, "created_at": (NOW - age).isoformat()}


@pytest.mark.parametrize(("age", "stuck"), [
    (timedelta(minutes=29, seconds=59), False),
    (timedelta(minutes=30), True),
    (timedelta(minutes=30, seconds=1), True),
])
def test_age_boundary(age, stuck):
    assert find_stuck([order(1, age)], NOW) == ([1] if stuck else [])


@pytest.mark.parametrize("status", ["CONFIRMED", "REJECTED", "CANCELLED"])
def test_other_statuses_ignored(status):
    assert find_stuck([order(1, timedelta(hours=5), status)], NOW) == []


@pytest.fixture
def api(monkeypatch):
    monkeypatch.setenv("BREWCTL_API", "http://orders.test")
    monkeypatch.setenv("BREWCTL_TOKEN", "test-token")
    return "http://orders.test/orders"


@responses.activate
@pytest.mark.parametrize(("ages", "code"), [([1], 0), ([1, 45], 1)])
def test_cli_exit_codes(api, capsys, ages, code):
    items = [order(i, timedelta(minutes=m)) for i, m in enumerate(ages)]
    responses.get(api, json={"items": items, "next_page": None})
    assert main([], now=NOW) == code
    assert json.loads(capsys.readouterr().out)["stuck"] == ([1] if code else [])


@responses.activate
def test_cli_api_error(api):
    responses.get(api, status=503)
    assert main([], now=NOW) == 3
```

## Recorded run

```bash
python -m pytest -q --disable-socket --cov=brewctl.stuck --cov-branch --cov-report=term-missing tests
```

```text
Name                   Stmts   Miss Branch BrPart  Cover   Missing
------------------------------------------------------------------
src/brewctl/stuck.py      26      0      6      0   100%
------------------------------------------------------------------
TOTAL                     26      0      6      0   100%
9 passed in 0.52s
```

Example `TESTING.md` sentence: "Nothing is missing; `now or datetime.now(...)` counts as one line, so the production clock path is only exercised by the console script, which is acceptable because it contains no decision."

## Marking notes

- **Boundary (30 %):** all three ages present; 30:00 is stuck (requirement says "at least"). A suite without the exact 30:00 case fails this criterion even if coverage is 100 %.
- **Clock isolation (20 %):** no `datetime.now()` inside `find_stuck`; tests pass `now`. Using `time-machine` or `freezegun` is acceptable if justified.
- **CLI exit codes (25 %):** 0, 1 and 3 each tested; `--disable-socket` passes.
- **Coverage and explanation (15 %):** at least 90 % branch coverage and a sensible `TESTING.md`.
- **Speed and hygiene (10 %):** under 5 seconds; no real tokens; fixtures instead of global state.
- Common errors: naive `datetime` mixed with aware ones (`TypeError: can't subtract offset-naive and offset-aware datetimes`), and tests that pass only because `list_orders` was not called with the expected URL (check `responses.calls`).
