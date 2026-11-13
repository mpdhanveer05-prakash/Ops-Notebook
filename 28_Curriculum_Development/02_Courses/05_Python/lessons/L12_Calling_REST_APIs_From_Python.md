---
id: C05-L12
course: C05
module: C05-M4
title: Calling REST APIs from Python
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L10, C01-L11]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "a virtual environment with requests 2.32.3 and httpx 0.28.1", "curl", "the single-file mock orders-api provided with the lab (standard library only)"]
diagrams: [C05-D04]
labs: [C05-LAB12]
browser: {runtime: python, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Calling REST APIs from Python

## 1. Lesson introduction

Almost everything you automate eventually has an API: the ticket system, the cloud provider, the CI server, the chat tool, your own services. A script that can call an API can create a ticket when a check fails, list the orders stuck in `PENDING`, or cancel them. It is also the point where scripts meet the network, and where most of their production failures come from.

A first attempt usually looks like this:

```python
import requests
orders = requests.get("https://orders.internal/orders").json()
```

It works on a good day. On a bad day it hangs forever (there is no timeout), crashes with a confusing `KeyError` (the server answered `401` with an error body, not a list), or leaks a token into a log. Calling an API well means deciding, for every request, what you send, how long you wait, what each answer means and what you do about each failure.

**The problem this lesson solves:** you will make GET, POST, PUT and DELETE calls with `requests` and `httpx`, send and parse JSON, turn status codes and error bodies into clear exceptions, authenticate with bearer tokens and basic auth while keeping secrets out of code and logs, and set connect and read timeouts on every request. The lab builds a small, tested client for the Brewbase orders API against a local mock.

## 2. Prerequisites

- JSON in Python: `json.loads`, dictionaries and lists (C05-L10).
- HTTP basics: methods, status codes, headers (C01-L11; the network course C04 goes deeper and is summarised in section 4.1).
- Exceptions and logging (C05-L08), because every API call can fail.
- Python 3.12+ on ubu1 or WSL2, and a virtual environment (`python3 -m venv .venv`, then `pip install requests==2.32.3 httpx==0.28.1`). Environments are explained fully in C05-L17; the lab's `setup.sh` creates one for you.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Make GET, POST, PUT and DELETE requests with requests and httpx, sending and parsing JSON bodies.
2. Interpret status codes and error bodies and turn them into clear exceptions.
3. Authenticate with bearer tokens and basic auth while keeping secrets out of code and logs.
4. Set connect and read timeouts on every request and explain what happens without them.

## 4. Conceptual explanation

### 4.1 Refresher: what an HTTP API call is

An **API** (application programming interface) here means a service you talk to over HTTP. A **REST-style** API models things as **resources** with URLs (`/orders`, `/orders/1001`) and uses the HTTP **method** to say what to do:

| Method | Meaning | Typical use | Safe? | Idempotent? |
|---|---|---|---|---|
| `GET` | read | list or fetch | yes | yes |
| `POST` | create / do something | create an order | no | no |
| `PUT` | replace | replace an order's items | no | yes |
| `PATCH` | change part | change one field | no | not guaranteed |
| `DELETE` | remove | cancel an order | no | yes |

**Safe** means the call does not change anything on the server; **idempotent** means doing it twice has the same effect as doing it once. C05-L13 uses this distinction to decide which requests can be repeated after a failure.

A request has a **method**, a **URL** (scheme, host, port, path, query string), **headers** (`Authorization`, `Content-Type`, `Accept`) and optionally a **body**. A response has a **status code**, headers and a body. Status codes come in classes:

- **2xx success**: `200 OK`, `201 Created` (with a `Location` header), `204 No Content`.
- **3xx redirect**: `301`, `302`, `307`, `308`; clients follow them automatically for GET.
- **4xx the client did something wrong**: `400` malformed, `401` not authenticated, `403` not allowed, `404` not found, `409` conflict with the current state, `422` well-formed but invalid, `429` too many requests.
- **5xx the server failed**: `500`, `502`, `503`, `504`.

Over `https://` the exchange is wrapped in **TLS**: the client checks the server's certificate against trusted certificate authorities, and then everything, including the `Authorization` header, is encrypted. Over plain `http://` anyone on the path can read the token. The lab's mock uses `http://127.0.0.1` because nothing leaves your machine.

### 4.2 Three ways to make the call in Python

| | `urllib.request` | `requests` | `httpx` |
|---|---|---|---|
| Installed with Python | yes (standard library) | no (`pip install requests`) | no (`pip install httpx`) |
| Style | low-level, verbose | simple, very widely used | like requests, plus async and HTTP/2 |
| JSON helpers | none (use `json`) | `json=` and `.json()` | `json=` and `.json()` |
| Raises on 4xx/5xx | always (`HTTPError`) | only if you call `raise_for_status()` | only if you call `raise_for_status()` |
| Default timeout | none (waits forever) | **none (waits forever)** | 5 seconds |
| Base URL on a client | no | no (a few lines of your own) | yes (`base_url=`) |
| Async | no | no | yes (`AsyncClient`) |

The lesson uses `requests` for most examples because you will meet it everywhere in existing automation, and shows `httpx` where it differs. `urllib.request` is worth knowing for tiny scripts that must not install anything (a bootstrap script on a bare machine), and for reading other people's code. The rules of this lesson (timeouts, error mapping, secrets) apply identically to all three.

### 4.3 Sessions and connection reuse

`requests.get(url)` creates a fresh connection for every call: a TCP handshake and, over HTTPS, a TLS handshake each time. A `requests.Session()` (and `httpx.Client()`) keeps a **pool** of open connections and reuses them (HTTP keep-alive), carries default headers and cookies, and applies settings to every request. For two or more calls to the same host, use a session: it is faster, and it is the one place to set the token, `User-Agent` and `Accept` header once.

A session does **not** apply a default timeout (in `requests`); you must still pass `timeout=` on each request, or wrap the session so it does (section 7.5). In `httpx` the client's `timeout=` setting applies to every call.

`requests` has no "base URL" concept, so clients store `self.base_url` and build `f"{self.base_url}{path}"`. `httpx.Client(base_url="https://api.example")` handles that for you, and lets you write `client.get("/orders")`.

Close sessions when done (`with requests.Session() as s:` or `s.close()`), or keep one for the life of a small script.

### 4.4 Query parameters, JSON bodies, headers

- **Query parameters:** pass a dictionary: `params={"status": "PENDING", "limit": 50}`. The library URL-encodes them (`?status=PENDING&limit=50`); never build query strings by gluing text together, because a value containing `&` or a space would break the URL (or be an injection).
- **JSON bodies:** `json={"customer": "gus@example.test", "items": [...]}` serialises the dictionary **and** sets `Content-Type: application/json`. `data=` is for form-encoded bodies and raw bytes; passing a dictionary with `data=` sends a form, not JSON, which a JSON API rejects. 
- **Headers:** a dictionary; common ones are `Authorization`, `Accept: application/json` and `User-Agent` (identify your script so API owners can find it in their logs).
- **Reading the response:** `r.status_code`, `r.headers` (case-insensitive), `r.text` (decoded text), `r.content` (bytes), `r.json()` (parsed; raises `requests.exceptions.JSONDecodeError`, a `ValueError`, if the body is not JSON), `r.ok` (status below 400), `r.elapsed`.

### 4.5 Status codes become exceptions

`requests` returns a response for a `404` or `500` as happily as for a `200`; **nothing is raised** unless you ask. Forgetting this is the classic API-client bug: the code carries on and calls `.json()` on an error body.

`r.raise_for_status()` raises `requests.HTTPError` for 4xx and 5xx. It tells you the status and URL but **not** the server's explanation, which lives in the body (`{"error": "order 1001 is PAID and cannot be cancelled"}`). A good client wraps this: read the status, try to parse an error body, and raise **your own** exception with both. The mapping from status class to action is the part to design deliberately:

| Status | Meaning | What your code should do |
|---|---|---|
| 400, 422 | the request is invalid | do not retry; raise `InvalidRequest` with the server's details |
| 401 | missing or bad credentials | do not retry; raise `AuthError` ("check the token") |
| 403 | authenticated but not allowed | do not retry; raise `AuthError`/`Forbidden` |
| 404 | no such resource | raise `NotFound`; the caller decides if that is normal |
| 409 | conflicts with current state | raise `Conflict`; a retry changes nothing |
| 429 | rate limited | wait and retry (C05-L13) |
| 500, 502, 503, 504 | server problem | may be worth retrying (C05-L13), then raise `Unavailable` / `ServerError` |

Network failures raise exceptions before there is any status: `requests.ConnectionError` (refused, DNS failure, reset), `requests.Timeout` (with subclasses `ConnectTimeout` and `ReadTimeout`). They belong to the same decision: "could not get an answer".

### 4.6 Authentication and keeping secrets out

Most APIs want proof of who is calling. Two schemes cover most of what you will meet:

- **Bearer token:** the header `Authorization: Bearer <token>`. The token is an opaque string issued by the API (a personal access token, a service account key). Whoever holds it **is** the caller.
- **Basic auth:** the header `Authorization: Basic <base64 of user:password>`. Base64 is an encoding, not encryption: anyone who sees the header can decode it (section 7.4). Use it only over HTTPS, and `requests` builds it from `auth=("user", "password")`.

Rules for secrets, which the lab's `check.sh` partly enforces:

1. **Never put a token in source code or in a repository.** Read it from an environment variable (`os.environ["BREWBASE_TOKEN"]`, which raises a clear `KeyError` if missing, or `os.environ.get` plus your own error) or from a secrets store. C05-L19 covers secrets management in depth.
2. **Never log it.** Do not log request headers; do not print the `Session` or client object if its `repr` shows headers. Log method, path, status and duration.
3. **Do not put tokens in URLs** (`?token=...`): URLs end up in server logs, browser history and proxies.
4. **Rotate and scope.** Use a token that can do only what the script needs; when it leaks, you revoke one token.

**TLS verification.** `requests` and `httpx` verify the server certificate by default. Writing `verify=False` to "fix" a certificate error switches off the very check that tells you whether you are talking to the right server; the script will then send its token to anyone who can intercept the connection. The correct fixes are: use the right hostname; install the missing intermediate certificate on the server; or, for an internal certificate authority, point the client at the CA's certificate: `verify="/etc/ssl/certs/brewbase-ca.pem"` or set the environment variable `REQUESTS_CA_BUNDLE` (for `httpx`, `SSL_CERT_FILE` or `verify=` with an `ssl.SSLContext`). C04 and C13 explain certificates.

### 4.7 Timeouts: the default is to wait forever

`requests` has **no default timeout**. If a server accepts the connection and then never answers (a hung process, a firewall dropping packets silently, a load balancer with no healthy backends) your script waits until the operating system gives up, which can be many minutes or forever. A nightly job that hangs on one call blocks every call after it, and the cron job that starts tomorrow finds yesterday's still running.

Two separate timeouts apply to every request:

- **Connect timeout:** how long to wait for the TCP (and TLS) connection to be established. Failure raises `ConnectTimeout`.
- **Read timeout:** how long to wait for the server to send data, **between bytes**, not for the whole response. Failure raises `ReadTimeout`.

`requests` takes either one number (used for both) or a tuple `(connect, read)`; `timeout=(3.05, 10)` is a common choice (3.05 s just above a multiple of the TCP retransmit interval of 3 s). `httpx` takes `httpx.Timeout(10.0, connect=3.05)` or a plain number. Every request in this course carries an explicit timeout.

Two caveats. The read timeout is not a deadline for the whole call: a server that trickles one byte every 9 seconds never triggers a 10-second read timeout. If a hard overall limit matters, enforce it yourself (check `time.monotonic()` while streaming) or use an API that supports total deadlines. And a timeout is not a verdict: the server might have processed your `POST` and been slow to answer. That is why C05-L13 separates idempotent requests from the rest.

### 4.8 Explore first, then code

Before writing client code for an API, **talk to it by hand**. `curl -i` shows the status line and headers; `curl -s ... | python3 -m json.tool` pretty-prints JSON; a GUI client such as Postman or Bruno offers saved requests. You learn the real status codes, error body shapes, authentication scheme and required headers, and you capture example requests that become your tests. Only then write the code, and check each behaviour you rely on against what you saw. API documentation (an OpenAPI/Swagger page, if one exists) tells you what should happen; the exploration tells you what does.

### Key terms

- **REST API:** an HTTP service exposing resources at URLs and operations as methods.
- **Idempotent:** a request whose repetition has the same effect as a single execution (GET, PUT, DELETE).
- **Status code / error body:** the numeric outcome class, and the JSON explanation that may come with it.
- **Session / client:** an object that reuses connections and carries default headers.
- **Bearer token:** a secret string sent in `Authorization: Bearer ...`; whoever holds it is the caller.
- **Connect timeout / read timeout:** the limits for establishing a connection and for waiting for response bytes.
- **TLS verification:** checking the server's certificate chain and hostname; never disable it.

## 5. Architecture and working principles

### 5.1 Anatomy of one call

```mermaid
%% C05-D04 Anatomy of an API call (client, session, TLS, server, retry decision)
%% Used in: C05-L12. Alt text: A Python script asks a requests Session to GET orders; the session reuses or opens a TCP and TLS connection to the server, sends the request with an Authorization header and a timeout, and the server answers with a status code and JSON body; the client then decides whether to return the data, raise an error, or retry after a wait, and a timeout or connection error goes straight to the retry decision.
sequenceDiagram
    autonumber
    participant S as Your script
    participant C as requests Session
    participant N as Network (TCP + TLS)
    participant A as orders-api server
    S->>C: get("/orders", params, timeout=(3.05, 10))
    C->>N: reuse pooled connection or open one (connect timeout applies)
    N->>A: TCP handshake, TLS handshake (certificate verified)
    C->>A: GET /orders?status=PENDING + Authorization: Bearer ... + Accept: application/json
    alt server answers within the read timeout
        A-->>C: status line, headers, JSON body
        alt 2xx
            C-->>S: Response, then response.json() gives the data
        else 4xx (our mistake: 400, 401, 404, 409, 422)
            C-->>S: raise_for_status raises HTTPError, mapped to NotFound, Conflict, ...: fix the request, do not retry
        else 429 or 5xx (their capacity or fault)
            C-->>S: retry decision: wait (Retry-After or backoff) and try again, or give up (L13)
        end
    else no bytes within the read timeout, or connection refused
        N--xC: Timeout or ConnectionError
        C-->>S: retry decision (safe only for idempotent requests) or raise Unavailable
    end
```

*Figure C05-D04: one API call from the script to the server, and the decisions that follow the answer.*

1. The script asks the session for `GET /orders` with query parameters and an explicit `(connect, read)` timeout.
2. The session reuses a pooled connection to the server if one is open; otherwise it opens a new one, and the connect timeout starts counting.
3. A new connection goes through the TCP and TLS handshakes; during TLS the client verifies the server certificate. A failure here ends the call before any request is sent.
4. The session sends the request line, headers (including the token) and, for POST and PUT, the JSON body.
5. If the server answers within the read timeout, the client gets a status line, headers and a body.
6. A 2xx status means success: parse the body.
7. A 4xx status means the request was wrong: map it to a specific exception; retrying the same request will fail the same way.
8. A 429 or 5xx status is a decision point: wait and retry, or give up (C05-L13).
9. If nothing arrives within the read timeout, or the connection is refused, the library raises `Timeout` or `ConnectionError`; the same retry decision applies, with extra care for non-idempotent requests.

*Alt text: A Python script asks a requests Session to GET orders; the session reuses or opens a TCP and TLS connection to the server, sends the request with an Authorization header and a timeout, and the server answers with a status code and JSON body; the client then decides whether to return the data, raise an error, or retry after a wait, and a timeout or connection error goes straight to the retry decision.*

### 5.2 Shape of a good client

A small, testable API client has the same layers every time:

1. **Configuration:** base URL, token (from the environment), timeouts. Passed in, not global.
2. **One `_request` method** that adds the timeout, calls the library, converts network exceptions and error statuses into the module's own exceptions, and parses JSON. Every other method goes through it.
3. **One method per endpoint** (`list_orders`, `cancel_order`) with plain Python arguments and return values; callers never see `requests` objects or status codes.
4. **Your own exception classes** (`AuthError`, `NotFound`, `Conflict`, `InvalidRequest`, `Unavailable`) so callers write `except Conflict:` and not `if r.status_code == 409`.

### 5.3 Working principles

- Every request has a timeout; every client has one place that sets it.
- Check the status before using the body; read error bodies; raise specific exceptions.
- Secrets come from the environment and never appear in code, URLs or logs.
- Never disable TLS verification; fix the trust problem instead.
- Reuse a session for repeated calls; close it when done.
- Explore with `curl` first, then encode what you learned in code and tests.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The ticket script that hung the pipeline.** A deploy script posted a status update to an internal tracker with `requests.post(url, json=body)`. When the tracker's database locked up, the call never returned, the pipeline sat for 55 minutes until the runner timeout killed it, and the release was blocked by a status update. A `timeout=(3.05, 10)` and a `try/except requests.Timeout` that logged and continued made the update best-effort.
- **The 200 that was not a success.** A client treated "no exception" as "worked" and parsed `{"error": "token expired"}` as an order list; the next line indexed `["items"]` and raised `KeyError`, three layers away from the cause. Checking `r.ok` (or calling `raise_for_status`) at the single request method moved the failure to the first line that was wrong.
- **The certificate "fix".** A team added `verify=False` to ten scripts to get past an internal CA error, and left it for two years. When an engineer later traced it, the actual fix was one line pointing `REQUESTS_CA_BUNDLE` at the company CA file.
- **The token in the log.** A debugging commit printed `session.headers` to diagnose a 401; the bearer token landed in the CI log, which many people could read. The token had to be revoked and replaced everywhere it was used. Logging method, path and status would have been enough.

## 7. Technical demonstration

All examples talk to the lab's mock orders-api (`mock_orders_api.py`, standard library only) listening on `127.0.0.1:8070`; the recorded runs used port 18070 because 8070 was in use on the author's machine, and show ports as 8070 below. Token: `lab-token-123`, a made-up value that exists only in the mock. Outputs were recorded with CPython 3.13, `requests` 2.32.3 and `httpx` 0.28.1; the mock answers with HTTP/1.0 (a real server normally says HTTP/1.1), which does not matter to the examples. Start the mock with `bash serve-mock.sh start 8070` from the lab folder, or `python3 mock_orders_api.py --port 8070`.

### 7.1 Explore with curl

```bash
curl -s -i http://127.0.0.1:8070/healthz
curl -s -i http://127.0.0.1:8070/orders
curl -s -H "Authorization: Bearer lab-token-123" "http://127.0.0.1:8070/orders?status=PENDING"
curl -s -i -X POST -H "Authorization: Bearer lab-token-123" -H "Content-Type: application/json" \
     -d '{"customer":"gus@example.test","items":[{"sku":"LATTE-M","qty":0}]}' http://127.0.0.1:8070/orders
```

```text
HTTP/1.0 200 OK
Content-Type: application/json
Content-Length: 17

{"status": "ok"}

HTTP/1.0 401 Unauthorized
Content-Type: application/json
WWW-Authenticate: Bearer

{"error": "missing or invalid bearer token"}

{"items": [{"id": 1002, "customer": "bo@example.test", "status": "PENDING", ...}, {"id": 1004, ...}], "count": 2}
HTTP/1.0 422 Unprocessable Content
Content-Type: application/json

{"error": "validation failed", "details": ["items[0].qty: must be an integer from 1 to 20"]}
```

(Headers such as `Server` and `Date` are omitted.) In four commands you learned: `/healthz` needs no token; `/orders` answers 401 with a `WWW-Authenticate: Bearer` header when the token is missing; filters go in the query string; and a validation failure is a 422 whose body lists the problems. `-s` hides curl's progress meter, `-i` shows the response headers, `-X POST` sets the method, `-H` adds a header, `-d` supplies the body.

### 7.2 GET, POST, PUT, DELETE with requests

```python
import os, requests
BASE = "http://127.0.0.1:8070"
H = {"Authorization": f"Bearer {os.environ['BREWBASE_TOKEN']}"}
T = (3.05, 10)

r = requests.get(f"{BASE}/orders", params={"status": "PENDING"}, headers=H, timeout=T)
print(r.status_code, r.reason, r.url)
data = r.json()
print(data["count"], [o["id"] for o in data["items"]])

r = requests.post(f"{BASE}/orders", headers=H, timeout=T,
                  json={"customer": "gus@example.test", "items": [{"sku": "LATTE-M", "qty": 1}]})
print(r.status_code, r.headers["Location"], r.json()["status"])
new_id = r.json()["id"]

r = requests.put(f"{BASE}/orders/{new_id}", headers=H, timeout=T, json={"items": [{"sku": "LATTE-L", "qty": 2}]})
print(r.status_code, r.json()["items"])

r = requests.delete(f"{BASE}/orders/{new_id}", headers=H, timeout=T)
print(r.status_code, r.json()["status"])
```

Run with `BREWBASE_TOKEN=lab-token-123 python3 demo.py`:

```text
200 OK http://127.0.0.1:8070/orders?status=PENDING
2 [1002, 1004]
201 /orders/1007 PENDING
200 [{'sku': 'LATTE-L', 'qty': 2}]
200 CANCELLED
```

`r.url` shows the library built `?status=PENDING` from the dictionary. The POST returned `201 Created` with a `Location` header naming the new resource; `json=` set `Content-Type: application/json` for us. The new order's id (1007) comes from the server, so use the returned value rather than guessing. (Run against a fresh mock; each POST creates the next id.)

### 7.3 Errors: status codes are not exceptions until you say so

```python
for label, resp in [
    ("cancel PAID", requests.delete(f"{BASE}/orders/1001", headers=H, timeout=5)),
    ("unknown id", requests.get(f"{BASE}/orders/9999", headers=H, timeout=5)),
    ("bad body", requests.post(f"{BASE}/orders", headers=H, timeout=5,
                               json={"customer": "x", "items": [{"sku": "A", "qty": 0}]})),
    ("no token", requests.get(f"{BASE}/orders", timeout=5)),
]:
    print(label, resp.status_code, resp.json())
    try:
        resp.raise_for_status()
    except requests.HTTPError as exc:
        print("   raise_for_status ->", type(exc).__name__, str(exc))
```

```text
cancel PAID 409 {'error': 'order 1001 is PAID and cannot be cancelled'}
   raise_for_status -> HTTPError 409 Client Error: Conflict for url: http://127.0.0.1:8070/orders/1001
unknown id 404 {'error': 'order 9999 not found'}
   raise_for_status -> HTTPError 404 Client Error: Not Found for url: http://127.0.0.1:8070/orders/9999
bad body 422 {'error': 'validation failed', 'details': ['items[0].qty: must be an integer from 1 to 20']}
   raise_for_status -> HTTPError 422 Client Error: Unprocessable Content for url: http://127.0.0.1:8070/orders
no token 401 {'error': 'missing or invalid bearer token'}
   raise_for_status -> HTTPError 401 Client Error: Unauthorized for url: http://127.0.0.1:8070/orders
```

None of the four calls raised by itself. `raise_for_status()` names the status and URL but not the reason the server gave: for 409 you learn "Conflict" but not "order 1001 is PAID". That is why a good client reads the body too (section 7.5).

### 7.4 Timeouts, and what no timeout does

```python
import time, requests
t = time.monotonic()
try:
    requests.get(f"{BASE}/slow", params={"seconds": 5}, headers=H, timeout=(3.05, 1))
except requests.exceptions.ReadTimeout:
    print("ReadTimeout after", round(time.monotonic() - t, 1), "s")

t = time.monotonic()
try:
    requests.get("http://127.0.0.1:9/healthz", timeout=(3.05, 1))
except requests.exceptions.ConnectionError as exc:
    print("ConnectionError:", [c.__name__ for c in type(exc).__mro__][:3])

t = time.monotonic()
r = requests.get(f"{BASE}/slow", params={"seconds": 3}, headers=H)       # NO timeout
print("no timeout: waited", round(time.monotonic() - t, 1), "s, status", r.status_code)
```

```text
ReadTimeout after 1.0 s
ConnectionError: ['ConnectionError', 'RequestException', 'OSError']
no timeout: waited 3.0 s, status 200
```

The `/slow` endpoint sleeps for the requested number of seconds. With `timeout=(3.05, 1)` the client gave up after 1.0 s. Port 9 has nothing listening, so the connection is refused at once on Linux (on the Windows machine used for recording it took about 2 s); `ConnectionError` is a kind of `OSError` and `RequestException` is the base class for everything `requests` raises. The last call had no timeout and waited exactly as long as the server wanted: 3 s here, forever if the endpoint never answered. Try `seconds=60` and press Ctrl+C to feel the difference.

Basic auth builds its header from the pair, and base64 is trivially reversible:

```python
p = requests.Request("GET", BASE, auth=("ana", "pa55")).prepare()
print(p.headers["Authorization"])
import base64; print(base64.b64decode(p.headers["Authorization"].split()[1]))
```

```text
Basic YW5hOnBhNTU=
b'ana:pa55'
```

### 7.5 A session, and a small client that raises our own exceptions

A reduced version of the lab's reference client:

```python
import os, requests

class BrewbaseError(Exception):
    def __init__(self, message, status=None):
        super().__init__(message)
        self.status = status
class AuthError(BrewbaseError): pass
class NotFound(BrewbaseError): pass
class Conflict(BrewbaseError): pass
class InvalidRequest(BrewbaseError): pass
class ServerError(BrewbaseError): pass
class Unavailable(BrewbaseError): pass

STATUS_ERRORS = {400: InvalidRequest, 401: AuthError, 403: AuthError, 404: NotFound,
                 409: Conflict, 422: InvalidRequest}

class OrdersClient:
    def __init__(self, base_url, token=None, timeout=(3.05, 10)):
        self.base_url, self.timeout = base_url.rstrip("/"), timeout
        token = token or os.environ.get("BREWBASE_TOKEN")
        if not token:
            raise AuthError("no token: set BREWBASE_TOKEN or pass token=")
        self.session = requests.Session()
        self.session.headers.update({"Authorization": f"Bearer {token}", "Accept": "application/json"})

    def __repr__(self):                      # never show the token
        return f"OrdersClient({self.base_url!r})"

    def _request(self, method, path, **kwargs):
        kwargs.setdefault("timeout", self.timeout)
        try:
            resp = self.session.request(method, f"{self.base_url}{path}", **kwargs)
        except requests.Timeout as exc:
            raise Unavailable(f"{method} {path}: no answer within {kwargs['timeout']} s") from exc
        except requests.ConnectionError as exc:
            raise Unavailable(f"{method} {path}: cannot connect to {self.base_url}") from exc
        if resp.ok:
            return resp.json() if resp.content else None
        try:
            body = resp.json()
            message = body.get("error", resp.reason)
            if body.get("details"):
                message += ": " + "; ".join(body["details"])
        except ValueError:
            message = resp.text[:200] or resp.reason
        cls = STATUS_ERRORS.get(resp.status_code, ServerError if resp.status_code >= 500 else BrewbaseError)
        raise cls(f"{method} {path} -> {resp.status_code}: {message}", status=resp.status_code)

    def list_orders(self, status=None):
        return self._request("GET", "/orders", params={"status": status} if status else None)["items"]

    def cancel_order(self, order_id):
        return self._request("DELETE", f"/orders/{int(order_id)}")
```

Using it:

```python
c = OrdersClient("http://127.0.0.1:8070")
print(c)
print([o["id"] for o in c.list_orders(status="PAID")])
try:
    c.cancel_order(1001)
except Conflict as exc:
    print("Conflict:", exc, "| status", exc.status)
```

```text
OrdersClient('http://127.0.0.1:8070')
[1001, 1006]
Conflict: DELETE /orders/1001 -> 409: order 1001 is PAID and cannot be cancelled | status 409
```

All the policy lives in `_request`: one timeout, one place that converts network failures and statuses into exceptions that carry the server's explanation, and no token in the `repr`. The `ValueError` handler covers a non-JSON error body (an HTML error page from a proxy, for instance). `int(order_id)` refuses a path-like value such as `"1001/../x"`: validate what you put into URLs. The lab asks you to complete this client and prove it with an acceptance script.

### 7.6 The same call with httpx and urllib

```python
import httpx
with httpx.Client(base_url=BASE, headers=H, timeout=httpx.Timeout(10.0, connect=3.05)) as c:
    r = c.get("/orders", params={"status": "PAID"})
    print("httpx", r.status_code, [o["id"] for o in r.json()["items"]], r.is_success)
    try:
        c.get("/slow", params={"seconds": 4}, timeout=1)
    except httpx.ReadTimeout:
        print("httpx ReadTimeout")
    try:
        c.get("/orders/9999").raise_for_status()
    except httpx.HTTPStatusError as exc:
        print("httpx", exc.response.status_code, exc.response.json())
```

```text
httpx 200 [1001, 1006] True
httpx ReadTimeout
httpx 404 {'error': 'order 9999 not found'}
```

Differences you can see: the base URL lives on the client, the client applies the timeout to every call, and the exceptions are `httpx.ReadTimeout` and `httpx.HTTPStatusError` (whose `.response` gives you the body). The asynchronous version replaces `Client` by `AsyncClient` and `await`s each call, which lets one script wait for many requests at once:

```python
import asyncio, httpx
async def main():
    async with httpx.AsyncClient(base_url=BASE, headers=H, timeout=5) as c:
        rs = await asyncio.gather(*(c.get(f"/orders/{i}") for i in (1001, 1002, 1003)))
        print([r.json()["customer"] for r in rs])
asyncio.run(main())
```

```text
['ana@example.test', 'bo@example.test', 'chen@example.test']
```

Async pays off when you make dozens of independent calls (C05-L21 covers concurrency); for a handful of sequential calls, the synchronous client is simpler and just as fast.

With only the standard library:

```python
import json, urllib.request, urllib.error
req = urllib.request.Request(f"{BASE}/orders/1002", headers=H)
with urllib.request.urlopen(req, timeout=5) as resp:
    print("urllib", resp.status, json.load(resp)["customer"])
try:
    urllib.request.urlopen(urllib.request.Request(f"{BASE}/orders/9999", headers=H), timeout=5)
except urllib.error.HTTPError as exc:
    print("urllib HTTPError", exc.code, exc.read().decode().strip())
```

```text
urllib 200 bo@example.test
urllib HTTPError 404 {"error": "order 9999 not found"}
```

`urllib` raises `HTTPError` for every 4xx and 5xx (the opposite of `requests`), has no JSON helper and no sessions, but needs nothing installed. Note the explicit `timeout=5`: it has no default either.

## 8. Hands-on lab

The full lab is in [`../labs/LAB12_A_Client_For_The_Brewbase_Orders_API/README.md`](../labs/LAB12_A_Client_For_The_Brewbase_Orders_API/README.md). Summary:

- **Objective:** complete `brewbase_client.py`, a client module for the Brewbase orders API, so that the provided acceptance script passes.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 75 minutes; the mock is a single Python file and needs no containers.
- **You will:** start the mock, explore it with `curl`, then implement an `OrdersClient` that lists, gets, creates, updates and cancels orders and checks `/healthz` and `/readyz`, maps 401/404/409/422 to exceptions, takes the token from `BREWBASE_TOKEN`, and applies connect and read timeouts.
- **Validation:** `check.sh` starts a fresh mock and runs 20+ acceptance checks, including: a request to the deliberately slow endpoint fails after the configured timeout instead of hanging; the token is not in `repr(client)`; no `verify=False` and no hard-coded token appear in the code.

**Browser practice:** the in-browser Python on this page calls a mock REST API built into the page, so you can practise request building, status handling and error mapping without a network; real `requests`/`httpx` clients stay in the local lab.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Script hangs, never prints, cron job overlaps the next run | No timeout (`requests` waits forever) | `timeout=(3.05, 10)` on every call, or a session wrapper that sets it |
| `KeyError: 'items'` or `TypeError` on the line after the call | The server answered an error and the code parsed the error body as data | Check `r.ok` or `raise_for_status()` first; map statuses to exceptions in one `_request` |
| `requests.exceptions.JSONDecodeError` | The body is not JSON (HTML error page, empty body, 204) | Check status and `Content-Type`; handle empty bodies (`if resp.content`) |
| 422 or 400 when posting a dictionary | Used `data=` instead of `json=` (form encoding) | `json=payload` |
| `401 Unauthorized` | Missing or wrong token, wrong header format (`Bearer` spelling, extra space) | Print the **status and header names only**, never the value; check `echo ${BREWBASE_TOKEN:+set}` |
| `KeyError: 'BREWBASE_TOKEN'` | Environment variable not exported in this shell | `export BREWBASE_TOKEN=...` (do not put it in the script); `os.environ.get` with a clear message |
| `SSLCertVerificationError: certificate verify failed` | Internal CA not trusted, wrong hostname, or a missing intermediate certificate | Fix the trust: `verify="/path/ca.pem"` or `REQUESTS_CA_BUNDLE`; never `verify=False` |
| `ConnectionError: Connection refused` | Nothing listening on that host and port, or the wrong URL | `curl -i URL`; `ss -ltn`; check the port in the base URL |
| `ReadTimeout` on a request that works in `curl` | Server slower than your read timeout, or `curl` has no timeout | Compare `curl -w '%{time_total}\n'`; raise the read timeout only after understanding why |
| The token appears in a log | Logged headers, a `Session`, or a URL with `?token=` | Log method, path, status, duration only; keep tokens in headers; redact |
| Query values broken when they contain `&` or spaces | Built the URL by string concatenation | `params={...}` so the library encodes it |
| `requests` is installed but `import requests` fails | Installed into another Python than the one running the script | Use the virtual environment's interpreter (`.venv/bin/python`); `python -m pip install` |

## 10. Best practices

- Always pass a timeout, and make it a named constant in one place.
- Use one session (or `httpx.Client`) per client object; set default headers and the token there; close it when done.
- Centralise request handling in a single method; convert network errors and bad statuses into your own exception classes that carry the status and the server's message.
- Read the token from the environment; never hard-code, log or put it in a URL; keep `repr()` free of secrets.
- Verify TLS always; trust internal CAs explicitly.
- Build query strings with `params=` and bodies with `json=`; validate values you put into URL paths.
- Explore with `curl` or an API client first; keep recorded examples as test cases.
- Prefer high-level methods that return plain data (`list_orders()`), so callers never handle status codes.

## 11. Knowledge check

1. A colleague writes `r = requests.get(url); orders = r.json()["items"]` and the script crashes with `KeyError: 'items'` when the token expires. What actually happened, and what is the minimal fix in the request code?
2. Which of these requests can be repeated safely after a timeout, and which cannot, if you do not know whether the first one reached the server: `GET /orders`, `POST /orders`, `PUT /orders/1002`, `DELETE /orders/1002`? Why does the answer matter for timeouts?
3. Multiple choice. What is the default timeout of `requests.get(url)`?
   - (a) 5 seconds  (b) 30 seconds  (c) 60 seconds  (d) none: it can wait indefinitely
4. What is the difference between a connect timeout and a read timeout? Write the `requests` argument that sets 3.05 seconds and 10 seconds.
5. A request returns `422` with the body `{"error": "validation failed", "details": ["items[0].qty: must be an integer from 1 to 20"]}`. Which exception class would your client raise, should it retry, and what must the exception message contain for an on-call engineer to act on it?
6. Predict the `Authorization` header that `requests` sends for `auth=("ana", "pa55")` and explain why the same value, sent over `http://`, is a leak. (You may use `base64`.)
7. An internal API uses a certificate from the company's own CA and `requests` raises `SSLCertVerificationError`. A teammate suggests `verify=False`. Explain the danger and give two correct alternatives.
8. Practical. Write the two lines that send `{"customer": "gus@example.test", "items": [{"sku": "LATTE-M", "qty": 1}]}` as JSON to `/orders` with a bearer token taken from the environment variable `BREWBASE_TOKEN`, with timeouts, and then verify the `201`.
9. Why is `data={"customer": "x"}` the wrong way to send JSON with `requests`, and what does the server see?
10. List three things that must never appear in a log line produced by an API client, and three that are safe and useful.

Answers: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 12. Practical assignment

**Task: `stuck_orders.py`, a report of PENDING orders for the support team.** Using the lab's mock orders-api (or the finished `brewbase_client.py` from the lab), write a script `stuck_orders.py` that finds PENDING orders and optionally cancels them.

1. Usage: `stuck_orders.py [--cancel] [--max-age-minutes N]`. The base URL comes from `ORDERS_API_URL` (default `http://127.0.0.1:8070`) and the token from `BREWBASE_TOKEN`. A missing token exits 3 with a clear message that never includes the token itself.
2. List the orders with status `PENDING` (use the `status` query parameter, not client-side filtering). For each print one line: `1002  bo@example.test  2 items  created 2026-11-12T08:02:00Z`.
3. With `--cancel`, cancel every listed order with `DELETE`; print `cancelled 1002` or, when the API refuses (for example `409`), `could not cancel 1004: <server message>` and carry on with the next order. Cancel nothing without `--cancel`.
4. Every request has a connect timeout of 3.05 s and a read timeout from `HTTP_READ_TIMEOUT` (default 10 s). Network failures exit 2 with a one-line message.
5. Exit codes: 0 all done (or nothing to do), 1 one or more cancellations were refused, 2 the API is unreachable or timed out, 3 configuration error (missing token) or authentication failure (401).
6. No `verify=False`; no token in any output, including error messages and `repr()`.

**Acceptance criteria:** against a fresh mock, plain `stuck_orders.py` prints two lines (orders 1002 and 1004) and exits 0 without changing anything; with `--cancel` both are cancelled and a second run prints "no pending orders" and exits 0; with a wrong token it exits 3; with nothing listening it exits 2; against a "black hole" (`python3 -c "import socket,time; s=socket.socket(); s.bind(('127.0.0.1',8999)); s.listen(); time.sleep(120)"`, which accepts connections and never answers) with `ORDERS_API_URL=http://127.0.0.1:8999` and `HTTP_READ_TIMEOUT=2` it exits 2 after about 2 seconds instead of hanging; `grep -n "verify" stuck_orders.py` finds nothing and the token never appears in output.

Hints: [`../exercises/L12_hints.md`](../exercises/L12_hints.md) · Reference solution: [`../exercises/L12_solution.md`](../exercises/L12_solution.md) · Knowledge-check answers: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 13. Lesson summary

- An HTTP API call is a method, URL, headers and optional body; the answer is a status code class (2xx success, 4xx client mistake, 5xx server problem), headers and a body. Safe and idempotent methods behave differently under failure.
- `requests` is the common choice, `httpx` adds async, HTTP/2 and client-level base URLs and a 5-second default timeout, `urllib.request` needs no installation but is low-level.
- Use a session or client for repeated calls: connection reuse, default headers, one place for the token. Build queries with `params=` and bodies with `json=`.
- Status codes are not exceptions: call `raise_for_status()` or, better, map statuses to your own exceptions in one `_request` method, including the server's error body.
- Authenticate with bearer tokens or basic auth over HTTPS; read secrets from the environment; never put them in code, URLs or logs; never set `verify=False` (use a CA bundle).
- Every request needs a timeout. `requests` has none by default; use `(connect, read)`; a timeout is not proof that the server did nothing.
- Explore with `curl` first; code what you saw; test with an acceptance script against a mock.

## 14. Further learning

Optional. This lesson is complete without these.

- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): reference pages on methods, status codes, headers and authentication for the refresher in section 4.1.
- [Postman Learning Center](https://learning.postman.com/) (Postman): tutorials on exploring and testing APIs with a graphical client before you write code.
