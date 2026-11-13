# C05-LAB12 A client for the Brewbase orders API

> Lesson: [C05-L12 Calling REST APIs from Python](../../lessons/L12_Calling_REST_APIs_From_Python.md) · Tier: `local` · Cost: free · About 75 minutes · Status: draft (the acceptance script and `check.sh` were run with CPython 3.13 and requests 2.32.3 under Git Bash on Windows: the starter failed and the reference solution passed; not yet run on Ubuntu 24.04 or in CI)

## Objective

Complete `brewbase_client.py`, a client module for the Brewbase orders API, so that a provided acceptance script passes. Success: the script passes all its checks, and a request to a deliberately slow endpoint fails after the configured timeout instead of hanging.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04 with Python 3.12+ and `python3-venv`. Free, no containers, no accounts. Work in `~/c05-lab12`. The mock orders-api is one Python file using only the standard library; it listens on `127.0.0.1` only. Its token, `lab-token-123`, is made up and exists only in the mock.

## Prerequisites

- C05-L12 sections 4.1 to 4.8 and 7.1 to 7.5.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | a virtual environment is created for you |
| requests | 2.32.3 | pinned in `requirements.txt` |
| httpx | 0.28.1 | for the optional comparison in step 8 |
| curl | any | to explore the mock |

## The API you are calling

```text
GET    /healthz, /readyz            no token; /readyz is 503 when the mock runs with --not-ready
GET    /orders?status=S             {"items": [...], "count": n}
POST   /orders                      201 + Location; 422 {"error", "details"} for an invalid body
GET    /orders/{id}                 200 or 404
PUT    /orders/{id}                 200; 409 unless the order is PENDING
DELETE /orders/{id}                 200 (status CANCELLED); 409 if PAID or already CANCELLED
GET    /slow?seconds=N              answers after N seconds
GET    /boom                        500
All /orders, /slow and /boom calls need Authorization: Bearer lab-token-123 (401 otherwise).
```

## Steps

1. **Set up:** `bash setup.sh`. It creates `~/c05-lab12` with a virtual environment, the mock, `acceptance.py` and a starter `brewbase_client.py`, and starts the mock on port 8070. (On a machine where the command is `python`, use `PYTHON=python bash setup.sh`.) Then `export BREWBASE_TOKEN=lab-token-123`.
2. **Explore with curl** (C05-L12 section 7.1): list orders, list only `PENDING`, create one with a bad quantity and read the 422 body, cancel order 1001 and read the 409, call `/slow?seconds=2`. Write down each status code.
3. **Read the contract** at the top of `brewbase_client.py` and the starter's TODOs. The acceptance script tests exactly that contract: `OrdersClient(base_url, token=None, timeout=(3.05, 10))`, the methods `healthz`, `readyz`, `list_orders(status=None)`, `get_order`, `create_order(customer, items)`, `update_order`, `cancel_order`, `slow(seconds)`, and five exception classes.
4. **Constructor:** take the token from the argument or `BREWBASE_TOKEN`; if neither exists raise `AuthError`. Create a `requests.Session` with `Authorization`, `Accept` and `User-Agent` headers. Define `__repr__` so the token is never shown.
5. **`_request`:** one method that adds the timeout, calls the session, converts `requests.Timeout` and `requests.ConnectionError` into `Unavailable` (with `from`), returns parsed JSON on success, and on an error status reads the server's `error` and `details` and raises `AuthError` (401, 403), `NotFound` (404), `Conflict` (409), `InvalidRequest` (400, 422) or a server error class.
6. **Endpoint methods:** one short method per endpoint on top of `_request`. `readyz()` returns `False` (not an exception) on 503.
7. **Run the acceptance tests as you go:** `cd ~/c05-lab12 && BREWBASE_TOKEN=lab-token-123 .venv/bin/python acceptance.py http://127.0.0.1:8070 .` The mock keeps state in memory; restart it with `bash serve-mock.sh stop 8070 && bash serve-mock.sh start 8070` for a clean run, or let `check.sh` use its own fresh mock.
8. **Optional:** rewrite `_request` with `httpx.Client(base_url=..., timeout=httpx.Timeout(10.0, connect=3.05))` and compare the two versions.
9. **Check:** `bash check.sh`.

## Validation

`check.sh` starts a fresh mock on port 8071 and runs `acceptance.py` against your client. It checks that:

| Area | Checks |
|---|---|
| Module | defines `AuthError`, `NotFound`, `Conflict`, `InvalidRequest`, `Unavailable`; `repr(client)` does not contain the token |
| Happy path | `healthz()` and `readyz()` are true; six seeded orders; `status='PENDING'` returns 1002 and 1004; create returns order 1007 as PENDING; get, update and cancel work |
| Errors | cancelling the PAID order 1001 raises `Conflict`; `get_order(9999)` raises `NotFound`; quantity 0 raises `InvalidRequest` and the message mentions `qty`; a wrong token raises `AuthError`; a closed port raises `Unavailable` |
| Timeout | `slow(10)` with a 2-second read timeout raises `Unavailable` and returns in under 5 seconds |
| Secrets | `OrdersClient()` without `BREWBASE_TOKEN` raises `AuthError`; the code contains no `verify=False` and no hard-coded token |

## Troubleshooting

- `Address already in use` or odd results from the acceptance script: another mock is running on the port (the script expects a **fresh** mock because it checks order ids). `bash serve-mock.sh status 8071`, then `bash serve-mock.sh stop 8071`.
- `ModuleNotFoundError: No module named 'requests'`: you used the system Python; use `~/c05-lab12/.venv/bin/python`.
- `401` from your own curl commands: missing `Authorization: Bearer lab-token-123` header.
- The `slow` test hangs: the request has no timeout; make sure `_request` passes `timeout=` on every call.
- `check.sh` complains about the token: remove any literal `lab-token-123` from `brewbase_client.py`; read it from the environment.

## Reference solution and cleanup

`bash solution.sh` installs a finished `brewbase_client.py` (try the lab yourself first). `bash cleanup.sh` stops both mocks and removes `~/c05-lab12`; `bash check.sh --cleaned` confirms it.
