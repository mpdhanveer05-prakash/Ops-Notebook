---
id: C07-L10
course: C07
module: C07-M3
title: REST APIs and web requests
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L09]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 or PowerShell 7", "A text editor (Visual Studio Code with the PowerShell extension recommended)", "Internet access for the optional GitHub API demonstration (unauthenticated, free)"]
diagrams: [C07-D04]
labs: [C07-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# REST APIs and web requests

## 1. Lesson introduction

The Brewbase daily orders report lands in the finance team's inbox every morning. This morning it says "Orders: 0". The script ran, exited with success and wrote a tidy, empty file. The orders-api is up and has hundreds of orders. Somewhere between the script and the API, data was lost, and nothing said so.

Scripts that talk to web APIs fail in a handful of repeatable ways. The server answers with an error status that the script hides or ignores. The answer is only the first page of several. The server says "slow down" (HTTP 429) and the script does not wait. The data arrives complete but is damaged when the script saves it. Each failure is easy to prevent once you know its shape, and hard to find if you do not.

This lesson teaches how to call REST APIs from PowerShell with `Invoke-RestMethod` and `Invoke-WebRequest`; how to send JSON bodies and bearer tokens; how to handle status codes yourself; how to read every page of a large result; how to retry safely when the server is busy; and how to tell when you should not trust the answer you got. The practice target is the Brewbase orders-api (a local stand-in in the lab) and, for one optional demonstration, the public GitHub REST API.

**The problem this lesson solves:** API scripts that quietly return nothing, partial or wrong data. The cure is explicit status handling, complete pagination, bounded retries and a check that the result is the size you expected.

## 2. Prerequisites

- [C07-L09](L09_Structured_Data_And_Text.md): `ConvertFrom-Json`, `ConvertTo-Json -Depth`, objects and arrays. Every API response in this lesson is JSON.
- [C07-L08](L08_Error_Handling_And_Debugging.md): `-ErrorAction Stop`, `try`/`catch`, exit codes. HTTP failures arrive as errors you must handle.
- C04-L14 (the networking course): HTTP requests, methods, headers and status codes. A short refresher follows in section 4.1. Python clients for the same API are in C05.
- Secure handling of tokens is the subject of [C07-L11](L11_Credentials_And_Secrets.md). This lesson uses a fixed lab token that is not a secret.

**Self-check:** (1) What do the status code classes 2xx, 4xx and 5xx mean? (2) What does the `Content-Type` header tell the receiver? (3) Why does `ConvertTo-Json` need a `-Depth`?

## 3. Learning objectives

By the end of this lesson you can:

1. Call REST APIs with `Invoke-RestMethod` and `Invoke-WebRequest` and explain when to use each.
2. Send authenticated requests with bearer tokens and JSON bodies and handle status codes explicitly.
3. Handle pagination, rate limits and transient failures with retries and backoff.
4. Diagnose API scripts that return nothing, truncated or wrong data.

## 4. Conceptual explanation

### 4.1 HTTP in five minutes, and the two cmdlets

A web API is a program that answers HTTP requests. A **request** has a **method** (`GET` reads, `POST` creates, `PUT` and `PATCH` change, `DELETE` removes), a **URL**, **headers** (name and value pairs such as `Authorization` and `Content-Type`) and sometimes a **body**. A **response** has a **status code**, headers and a body. REST APIs usually send and receive JSON. Status codes come in classes: **2xx** success (200 OK, 201 Created), **3xx** redirect, **4xx** the request is wrong (400 bad request, 401 not authenticated, 403 not allowed, 404 not found, 415 unsupported media type, 429 too many requests) and **5xx** the server failed (500, 502, 503 unavailable). The difference between 4xx and 5xx decides whether to retry: a 4xx means fix your request, a 5xx or 429 may succeed later.

PowerShell has two cmdlets for this:

| | `Invoke-RestMethod` (alias `irm`) | `Invoke-WebRequest` (alias `iwr`) |
|---|---|---|
| Returns | the **parsed body**: JSON becomes objects, XML becomes `[xml]` | a **response object**: `StatusCode`, `Headers`, `Content` (text), `RawContent` |
| Use it when | you want the data and nothing else | you need the status, a header (such as `Link`, `Retry-After`, rate-limit counters), or the raw text |
| Typical code | `(irm $url).items` | `$r = iwr $url; $r.Headers['Link']` |

Both throw an error for 4xx and 5xx statuses by default. A habit that works well: use `Invoke-RestMethod` for the simple path and `Invoke-WebRequest` (then `ConvertFrom-Json` on `.Content`) when you must read headers. In Windows PowerShell 5.1, add `-UseBasicParsing` to `Invoke-WebRequest` so it does not depend on Internet Explorer's engine; PowerShell 7 accepts the switch and ignores it.

**Versions.** Windows PowerShell 5.1 has the basic set of parameters. PowerShell 7 adds `-Authentication`, `-Token`, `-StatusCodeVariable`, `-SkipHttpErrorCheck`, `-FollowRelLink`, `-MaximumRetryCount`, `-RetryIntervalSec`, `-ResponseHeadersVariable` and `-SkipCertificateCheck`, and it enumerates a top-level JSON array into separate pipeline objects, which 5.1 does not. Section 5.2 lists them. Scripts that must run on both need the portable patterns taught here.

### 4.2 Methods, bodies, headers and authentication

**Query strings and URLs.** Put parameters in the URL: `"$base/orders?page=2&limit=4"`. If a value may contain spaces or symbols, escape it with `[uri]::EscapeDataString($value)`.

**Sending JSON.** To create something, send a body and tell the server what it is:

```powershell
$body = @{ customer = 'demo'; lines = @(@{ sku = 'MILK-OAT-1L'; qty = 2 }) } | ConvertTo-Json -Depth 5 -Compress
Invoke-RestMethod -Uri "$base/orders" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
```

Three details matter. Build the body as a hashtable and convert it with `ConvertTo-Json -Depth`; never assemble JSON by joining strings, because quotes and special characters will break it. Always set `-ContentType 'application/json'`; without it PowerShell sends `application/x-www-form-urlencoded` and many APIs answer **415 Unsupported Media Type**. And use `-Depth` large enough for the nesting (L09), or the server receives a truncated order.

**Headers.** `-Headers` takes a hashtable: `@{ Accept = 'application/json'; 'X-Request-Id' = $id }`. Reserved headers such as `Content-Type` have their own parameter.

**Bearer tokens.** Most APIs authenticate with a **bearer token**: a string you send in the `Authorization` header as `Bearer <token>`. The word `Bearer` and the space are part of the value:

```powershell
$headers = @{ Authorization = "Bearer $token" }
Invoke-RestMethod "$base/orders" -Headers $headers
```

Leaving out `Bearer ` (a very common slip) usually gives a 401. PowerShell 7 offers `-Authentication Bearer -Token $secureToken`, where the token must be a `SecureString`; it refuses to send credentials over plain `http://` unless you add `-AllowUnencryptedAuthentication`. The `-Headers` pattern works in both versions and is what the lab uses. Where the token comes from (an environment variable, a vault, a managed identity) is the topic of L11; never hard-code a real token in a script or print it in a log. Do not use `-Verbose` or `-Debug` on a request that carries a token without checking what they print.

### 4.3 Status codes and errors

By default both cmdlets **throw** when the server answers 4xx or 5xx. Not throwing is a decision you make, not the default. What you get differs by version:

| | Windows PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Exception type | `System.Net.WebException` | `Microsoft.PowerShell.Commands.HttpResponseException` |
| Status code | `[int]$_.Exception.Response.StatusCode` | `[int]$_.Exception.Response.StatusCode` |
| Error body | read `$_.Exception.Response.GetResponseStream()` (`ErrorDetails.Message` is empty) | `$_.ErrorDetails.Message` |
| Headers | `$_.Exception.Response.Headers['Retry-After']` | `$_.Exception.Response.Headers` (a collection with `TryGetValues`) |
| No exception, read the status | not available | `-SkipHttpErrorCheck` plus `-StatusCodeVariable sc` |

The expression `[int]$_.Exception.Response.StatusCode` works in both versions, so use it in portable code. **If there was no HTTP response at all** (connection refused, DNS failure, timeout), `$_.Exception.Response` is `$null`; check for it before reading `.StatusCode`, and treat that case as a transient network failure.

Decide a policy for each class and write it down in the script:

- **401** (and 403): do not retry. The token is missing, wrong or expired. Fail with a message that says so.
- **400, 404, 415 and other 4xx:** do not retry; the request is wrong. Show the status and the server's message.
- **429 and 503:** the server asks you to wait. Retry with a delay (section 4.5).
- **500, 502, 504 and timeouts:** may be transient; retry a limited number of times.
- **2xx:** success; check the body is what you expect.

The classic bug is `-ErrorAction SilentlyContinue` on the request. In the lab the script prints one red error for the 401 in an interactive console, carries on with `$null` and writes an empty report that says "Report written." In an unattended job nobody reads the red text. Use `-ErrorAction Stop` and handle the error, so that unhandled means failed, not blank.

### 4.4 Pagination

APIs rarely return everything in one answer. A list endpoint returns one **page** and tells you how to get the next. If your script reads page 1 and stops, the report is **silently incomplete**, which is worse than an error. There are three common designs:

1. **Page numbers.** `?page=2&limit=4`. The body says how many pages or how many items exist in total (`pages`, `total`). The Brewbase orders-api works like this and also sends `next_page`, which is `null` on the last page.
2. **Cursors.** The response contains an opaque `next_cursor`; you send it back as `?cursor=...`. You cannot jump to page 5; you stop when no cursor is returned.
3. **Link headers.** The `Link` response header carries URLs with relations: `<https://api.example/items?page=2>; rel="next"`. GitHub uses this. PowerShell 7's `-FollowRelLink` follows `rel="next"` for you and emits each page; Windows PowerShell 5.1 has no such parameter, so you read `Headers['Link']` with `Invoke-WebRequest` and parse it with a regular expression such as `<([^>]+)>;\s*rel="next"`.

The manual loop is the same in every design. Fetch, append, find the next page, and stop when there is none. Two safeguards belong in every loop:

- **A hard page limit** (for example 1000) so a server that keeps returning a "next" link cannot trap the script.
- **A completeness check**: when the API reports a total, compare it with how many items you collected, and fail if they differ. This one line would have caught the empty report on the first morning.

Mind the cost. Large page sizes mean fewer requests, but servers cap them, and a script that requests 100,000 rows may hit rate limits or memory limits. Request only what you need: filter on the server (`?status=PENDING&since=2026-11-15`) rather than downloading everything and filtering locally.

### 4.5 Rate limits, transient failures and retries

A shared API protects itself by limiting how fast one client may call it. When you exceed the limit it answers **429 Too Many Requests**, often with a **`Retry-After`** header giving the seconds to wait. When it is overloaded or restarting it answers **503 Service Unavailable** (also with `Retry-After` sometimes). Networks add timeouts and resets. These failures are **transient**: the same request may work a moment later.

The accepted response is a **bounded retry with backoff**:

1. Retry only transient failures: 429, 503, timeouts and connection errors, and perhaps 500, 502 and 504. Never retry 400, 401, 403, 404 or 415; the answer will not change.
2. **Honour `Retry-After`** if the server sends it, within a cap (for example 30 seconds) so a bad value cannot stall you for hours.
3. Otherwise use **exponential backoff**: wait 1 second, then 2, then 4. Real systems add a small random **jitter** so many clients do not retry at the same instant.
4. **Limit the attempts** (three or four). After the last, fail with a message that names the URL, the status and the number of attempts.
5. Retry only **safe** requests. A `GET` can be repeated. A `POST` that creates an order might have succeeded before the connection dropped; repeating it creates a duplicate unless the API supports an idempotency key. Retry `POST` only on a 429 or 503 (the server did not act), and read the API's documentation for idempotency.

PowerShell 7 has built-in retry: `-MaximumRetryCount 3 -RetryIntervalSec 2` retries on a set of failure codes (including 429, 503 and 5xx) with a fixed interval; on a 429 it uses the server's `Retry-After` value when one is sent. It is convenient but fixed-interval and not in 5.1, so a custom function is the portable choice. Section 7.6 builds one and the lab asks you to use it.

Be a polite client too: reuse one page loop rather than many parallel calls, and watch the rate-limit headers when the API provides them (GitHub sends `X-RateLimit-Remaining`).

### 4.6 TLS and certificates

HTTPS uses TLS to encrypt traffic and certificates to prove the server's identity. PowerShell checks the certificate chain and the host name by default, and a failure raises an error such as "The underlying connection was closed: Could not establish trust relationship for the SSL/TLS secure channel" (5.1) or "The remote certificate is invalid" (7).

The wrong fix, which appears in many old tutorials, is to switch checking off: `-SkipCertificateCheck` in PowerShell 7, or a `ServicePointManager.ServerCertificateValidationCallback` that returns `$true` in 5.1. **Never do this in a production script.** It removes the protection against someone intercepting the traffic and the token in it, and the setting in 5.1 affects the whole session. Find out why the certificate is rejected instead: an expired certificate, a name mismatch, a private certificate authority that this machine does not trust (import the CA certificate into the trust store), or a proxy that re-signs traffic. For a test server with a self-signed certificate, trust that one certificate explicitly instead of trusting everything.

Older systems may also need TLS 1.2 enabled in Windows PowerShell 5.1: `[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12`. On current Windows 11 with a recent .NET Framework the system default already allows it; set it only if a TLS error tells you the protocol is the problem.

### 4.7 Why an API script returns nothing, partial or wrong data

When a report is empty or short, work through these causes in order. The lab contains four of them.

| Symptom | Likely cause | How to confirm |
|---|---|---|
| Empty result, no error shown | A 401 or 403 hidden by `-ErrorAction SilentlyContinue` or an empty `catch` | Remove the silencer; print the status; check the server's log for 401 |
| Exactly one page of results (4, 10, 30, 100 items) | Pagination ignored | Compare your count with the response's `total`; look for `next_page`, `Link` or a cursor |
| Some pages missing | A 429 or 5xx on one page, swallowed | The server log shows a 429; add status logging per page |
| Nested values empty or shown as `@{...}` | `ConvertTo-Json` depth truncation when saving or sending | Read the saved file back and check a deep property |
| One object instead of a list | A one-element array unrolled in the pipeline | Use `@()` or `-InputObject`; test with a one-item result |
| Count is 1 when you expected many, in 5.1 only | `Invoke-RestMethod` returns a top-level JSON **array** as one object in Windows PowerShell 5.1 | `foreach ($x in $result)` or `$result.Count` before and after assigning |
| Right shape, wrong values | Different environment (test instead of production URL), stale cache, wrong time zone or filter | Print the final URL; send `Cache-Control: no-cache` where supported |
| Strange characters | Text encoding mismatch (`Invoke-WebRequest .Content` decoded with the wrong character set) | Check the `Content-Type` charset; read bytes with `.RawContentStream` |

The most powerful single tool is the **server's own request log**. It records what the server saw: method, path, query, status. If your script reports "Orders: 0" and the log shows one request answered 401, the question is answered. The lab asks you to prove every fix from the request log, not from the script's own output.

## 5. Architecture and working principles

### 5.1 A resilient call, step by step

The flow below is the shape of every robust API loop: send, classify the result, retry only what is transient, move to the next page, and check the total at the end.

```mermaid
%% C07-D04 Resilient API call with pagination and retry
flowchart TD
    S["Start: page = 1, attempt = 1"] --> R["Send request with Bearer token and a timeout"]
    R --> C{"Result"}
    C -->|"2xx"| A["Add items to the result list"]
    C -->|"401 or 403"| F1["Stop: wrong or missing token. Never retry"]
    C -->|"400, 404, 415 or other 4xx"| F2["Stop: the request is wrong. Fix the script"]
    C -->|"429, 503 or timeout"| T{"attempt below the limit?"}
    T -->|"No"| F3["Stop: report the page, status and attempts"]
    T -->|"Yes"| W["Wait: Retry-After seconds if sent, else 1, 2, 4 seconds (capped)"]
    W --> N1["attempt = attempt + 1"]
    N1 --> R
    A --> M{"next_page present?"}
    M -->|"Yes"| P["page = next_page, attempt = 1"]
    P --> R
    M -->|"No"| V{"collected count equals total?"}
    V -->|"Yes"| D["Done: write the report"]
    V -->|"No"| F4["Stop: data is missing, do not write a partial report"]
    classDef stop fill:#fecaca,stroke:#991b1b,color:#1c1917
    classDef ok fill:#bbf7d0,stroke:#166534,color:#1c1917
    class F1,F2,F3,F4 stop
    class D ok
```

*Figure C07-D04: a resilient API call with pagination and retry. Source: `diagrams/C07-D04_Resilient_API_Call_With_Pagination_And_Retry.mmd`.*

How to read it:

1. The loop starts at page 1 with attempt 1 and sends the request with a bearer token and a timeout.
2. A 2xx answer adds the items to the result list and moves on.
3. A 401, 403 or other 4xx stops the script at once with a clear message, because retrying cannot fix a wrong request.
4. A 429, 503 or timeout enters the retry branch: if attempts remain, the script waits for `Retry-After` or an exponential delay and sends the same request again; when attempts run out it fails with the page, status and attempt count.
5. After a successful page, a present `next_page` resets the attempt counter and loops; when it is absent the loop ends.
6. A final check compares the collected count with the API's `total`; a mismatch stops the script before it writes a partial report.

**Alt text:** a flowchart of a request loop in which 2xx answers add items and advance the page, 401 and other 4xx answers stop at once, 429, 503 and timeouts wait and retry up to a limit, and the loop ends with a check that the number of items collected equals the total.

### 5.2 Windows PowerShell 5.1 and PowerShell 7 side by side

| Need | Windows PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Read a header on success | `Invoke-WebRequest`, then `.Headers['Name']` (a string) | the same; also `-ResponseHeadersVariable` |
| Status code without exception | not available; catch and read `.Exception.Response.StatusCode` | `-SkipHttpErrorCheck -StatusCodeVariable sc` |
| Bearer token | `-Headers @{ Authorization = "Bearer $t" }` | also `-Authentication Bearer -Token $secure` (HTTPS only by default) |
| Follow `Link: rel="next"` | write a loop and parse the header | `-FollowRelLink` (emits each page), `-MaximumFollowRelLink` |
| Retry | write a function | `-MaximumRetryCount`, `-RetryIntervalSec` |
| Top-level JSON array | one object; use `foreach` to enumerate | enumerated into the pipeline |
| `ConvertFrom-Json` dates | strings | `[datetime]` |
| `ConvertTo-Json` depth overflow | silent truncation | truncation with a warning |
| Skip certificate checks | global callback (avoid) | `-SkipCertificateCheck` (avoid in production) |
| Error body | read the response stream | `$_.ErrorDetails.Message` |

Rule of thumb: if the script runs only on PowerShell 7 use the new parameters; if it must run on both, or on the Windows PowerShell 5.1 that ships with every Windows Server, use the portable patterns.

## 6. Real-world engineering examples

**The daily orders report.** The finance team needs yesterday's orders by SKU. The script authenticates, pages through `GET /orders`, retries when the API rate-limits it, checks the collected count against `total`, and writes CSV and a one-line summary. The same code is the base for any report built on a REST API.

**Release notes from GitHub.** A platform team lists the last releases of a tool they depend on and flags new major versions. `Invoke-RestMethod https://api.github.com/repos/<owner>/<repo>/releases` returns JSON; unauthenticated calls are allowed a small hourly quota, so the script reads the rate-limit headers and uses a token for anything frequent.

**Smoke test after deployment.** After a release a pipeline calls the health and a few read endpoints, asserts the status codes and exits non-zero if any differ. This is the assignment's shape, and it is how "the deployment worked" becomes a fact instead of a feeling.

**Bulk updates with limits.** An operations script updates 5,000 records through an API that allows 60 requests per minute. It paces itself, retries 429 with the server's `Retry-After`, writes each success to a log so a failed run can resume, and never retries a `POST` blindly.

## 7. Technical demonstration

All outputs come from Windows PowerShell 5.1.26100 on Windows 11 and from the lab's local mock orders-api, except section 7.2, which calls the public GitHub API. Nothing was run on PowerShell 7; where it differs, the text says so. To follow along, run the lab's `setup.ps1` (it starts the mock on `127.0.0.1:18780`), then:

```powershell
$base = 'http://127.0.0.1:18780'
$headers = @{ Authorization = 'Bearer lab-token-not-a-secret' }
```

The token is a fixed lab value, not a secret. Seeded data: 9 orders, served 4 per page (three pages).

### 7.1 Invoke-RestMethod versus Invoke-WebRequest

```powershell
$r = Invoke-RestMethod "$base/orders?page=1" -Headers $headers
$r.GetType().Name; $r.items.GetType().Name; $r.total

$w = Invoke-WebRequest "$base/orders?page=3" -Headers $headers -UseBasicParsing
$w.GetType().Name; $w.StatusCode; $w.Headers['Content-Type']; $w.Content
($w.Content | ConvertFrom-Json).items.Count
```

```text
PSCustomObject
Object[]
9
BasicHtmlWebResponseObject
200
application/json
{"page":3,"pages":3,"total":9,"next_page":null,"items":[{"id":"ORD-2009","status":"PAID","customer":"seed-9","lines":[{"sku":"BEAN-COL-1KG","qty":1,"product":{"sku":"BEAN-COL-1KG","name":"Colombia Huila 1kg","price":22.5}}],"total":22.5}]}
1
```

`Invoke-RestMethod` gave an object you can use at once (`$r.total` is 9). `Invoke-WebRequest` gave the response: status 200, headers and the JSON as **text** in `.Content`, which you parse yourself. Use the second form when the status or a header matters.

### 7.2 A real public API: GitHub (optional, needs internet)

This reads public data without logging in. The quota for unauthenticated calls is small (60 per hour per address at the time of writing), so run it once.

```powershell
$w = Invoke-WebRequest 'https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=2' -UseBasicParsing
$w.StatusCode
$w.Headers['Link']
$w.Headers['X-RateLimit-Limit']; $w.Headers['X-RateLimit-Remaining']
$j = $w.Content | ConvertFrom-Json
$j.Count; $j[0].tag_name
```

```text
200
<https://api.github.com/repositories/49609581/releases?per_page=2&page=2>; rel="next", <https://api.github.com/repositories/49609581/releases?per_page=2&page=115>; rel="last"
60
59
2
v7.7.0
```

The values change over time (the tag will be newer when you run it). The point is the shape: a `Link` header with `rel="next"` and `rel="last"`, and rate-limit headers that tell you how much quota is left. Pagination here is by Link header, not by a `next_page` field. Note that `per_page=2` returned exactly two items out of many pages; reading only this response would give 2 releases, not all.

### 7.3 Authentication and a JSON body

A request without a token is refused; a POST without a content type is refused:

```powershell
try { Invoke-RestMethod "$base/orders" } catch { [int]$_.Exception.Response.StatusCode }
$body = @{ customer = 'demo'; lines = @(@{ sku = 'MILK-OAT-1L'; qty = 2 }) } | ConvertTo-Json -Depth 5 -Compress
$body
try { Invoke-RestMethod "$base/orders" -Method Post -Headers $headers -Body $body } catch { [int]$_.Exception.Response.StatusCode }
$o = Invoke-RestMethod "$base/orders" -Method Post -Headers $headers -Body $body -ContentType 'application/json'
$o | ConvertTo-Json -Depth 5 -Compress
```

```text
401
{"customer":"demo","lines":[{"sku":"MILK-OAT-1L","qty":2}]}
415
{"id":"ORD-2010","status":"PENDING","customer":"demo","lines":[{"sku":"MILK-OAT-1L","qty":2,"product":{"sku":"MILK-OAT-1L","name":"Oat milk 1L","price":2.4}}],"total":4.8}
```

The three answers show three different faults: 401 (no `Authorization`), 415 (a body without `-ContentType`) and finally 201 with the created order. `-Depth 5` on the response conversion shows the nested `product` object intact.

### 7.4 Handling status codes explicitly

In Windows PowerShell 5.1 an error body is read from the response stream:

```powershell
try { Invoke-RestMethod "$base/orders" } catch {
    $_.Exception.GetType().FullName
    [int]$_.Exception.Response.StatusCode
    $_.Exception.Response.StatusDescription
    $sr = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
    $sr.ReadToEnd()
}
```

```text
System.Net.WebException
401
Unauthorized
{"error":"unauthorized","hint":"send Authorization: Bearer <token>"}
```

(`<` and `>` are the JSON escapes for `<` and `>`.) The same technique tells you about a 429 and its `Retry-After` header:

```powershell
try { Invoke-RestMethod "$base/orders?page=2" -Headers $headers } catch {
    [int]$_.Exception.Response.StatusCode
    $_.Exception.Response.Headers['Retry-After']
}
```

```text
429
1
```

The mock rate-limits the **first** request for page 2 after a reset, so the next call to page 2 succeeds. On PowerShell 7 the same information is in `$_.ErrorDetails.Message` (body) and `$_.Exception.Response.Headers` (a collection read with `TryGetValues`), which is why the lab's retry function has a branch for each.

Wrapping the call in a function that always returns the status and the body, whether or not the call "failed", gives you a portable base for tests. This is the function you write in the assignment; its core is:

```powershell
function Invoke-ApiRaw {
    param([string]$Path, [string]$Method = 'GET', [hashtable]$Headers = @{}, [string]$Body, [string]$ContentType)
    $p = @{ Uri = "$BaseUrl$Path"; Method = $Method; Headers = $Headers; UseBasicParsing = $true; TimeoutSec = 15 }
    if ($Body)        { $p.Body = $Body }
    if ($ContentType) { $p.ContentType = $ContentType }
    try {
        $r = Invoke-WebRequest @p -ErrorAction Stop
        [pscustomobject]@{ Status = [int]$r.StatusCode; Text = [string]$r.Content }
    }
    catch {
        $resp = $_.Exception.Response
        if (-not $resp) { throw }                    # no HTTP answer at all: let it surface
        # ... read the error body (ErrorDetails on 7, the stream on 5.1) ...
        [pscustomobject]@{ Status = [int]$resp.StatusCode; Text = $text }
    }
}
```

### 7.5 A manual pagination loop

```powershell
$all = @(); $page = 1
do {
    $r = Invoke-RestMethod "$base/orders?page=$page&limit=4" -Headers $headers
    "page $($r.page) of $($r.pages): $($r.items.Count) items"
    $all += $r.items
    $page = $r.next_page
} while ($page)
$all.Count
```

```text
page 1 of 3: 4 items
page 2 of 3: 4 items
page 3 of 3: 2 items
10
```

This run came right after the section 7.3 order was created, so there were 10 orders, not 9: the loop followed `next_page` until it was `null`, and `$all.Count` (10) matches the API's `total`. (In this demonstration the earlier 429 had already been used up, so page 2 succeeded the first time.) Without the loop, `$r.items` would be 4 items and the report 6 orders short. `$all += ...` copies the array each time, which is fine for hundreds of items; for tens of thousands use a `[System.Collections.Generic.List[object]]` and `.Add()`.

### 7.6 Retry with backoff

The reference report script (the lab's `Get-DailyReport.fixed.ps1`) contains this pair of functions. Read them in full:

```powershell
function Get-RetryDelay($Response, [int]$Attempt) {
    $wait = [math]::Pow(2, $Attempt - 1)              # 1, 2, 4 seconds
    if ($Response -and $Response.Headers) {
        $ra = $null
        if ($Response.Headers -is [System.Net.WebHeaderCollection]) { $ra = $Response.Headers['Retry-After'] }   # 5.1
        else { $v = $null; if ($Response.Headers.TryGetValues('Retry-After', [ref]$v)) { $ra = $v | Select-Object -First 1 } }  # 7
        $n = 0
        if ([int]::TryParse("$ra", [ref]$n) -and $n -gt 0) { $wait = [math]::Min($n, 30) }
    }
    $wait
}

function Invoke-BrewApi {
    param([Parameter(Mandatory)][string]$Uri, [Parameter(Mandatory)][hashtable]$Headers, [int]$MaxAttempts = 4)
    for ($attempt = 1; ; $attempt++) {
        try { return Invoke-RestMethod -Uri $Uri -Headers $Headers -TimeoutSec 15 -ErrorAction Stop }
        catch {
            $resp = $_.Exception.Response
            $status = if ($resp) { [int]$resp.StatusCode } else { 0 }
            if ($status -eq 401) { throw "401 Unauthorized from $Uri. Check the bearer token." }
            $transient = ($status -eq 429) -or ($status -eq 503) -or ($status -eq 0)
            if (-not $transient -or $attempt -ge $MaxAttempts) {
                throw "Request to $Uri failed after $attempt attempt(s) (HTTP $status): $($_.Exception.Message)"
            }
            $wait = Get-RetryDelay $resp $attempt
            Write-Warning "HTTP $status from $Uri; retry $attempt of $($MaxAttempts - 1) in $wait s"
            Start-Sleep -Seconds $wait
        }
    }
}
```

Running the report script that uses them against the seeded mock (which rate-limits the first request for page 2):

```text
WARNING: HTTP 429 from http://127.0.0.1:18780/orders?page=2&limit=4; retry 1 of 3 in 1 s
Report written: 9 orders.
Orders: 9
Revenue: 354.60
BEAN-COL-1KG 8
BEAN-ETH-1KG 5
CUP-12OZ-50 5
MILK-OAT-1L 4
```

and the **server's request log** for the same run, read from `GET /_log`:

```text
1 GET /orders?page=1&limit=4 200
2 GET /orders?page=2&limit=4 429
3 GET /orders?page=2&limit=4 200
4 GET /orders?page=3&limit=4 200
```

Four requests: the 429 on page 2 was followed by a successful retry of the same page, no other request was repeated, and all three pages were read. With a wrong token the function stops at the first request, without retrying:

```text
401 Unauthorized from http://127.0.0.1:18780/orders?page=1&limit=4. Check the bearer token (-Token or $env:BREWBASE_TOKEN).
```

### 7.7 Diagnosing "Orders: 0" from the log

The lab starts with a broken `Get-DailyReport.ps1`. Run it and read the server's log:

```powershell
.\Get-DailyReport.ps1 -OutDir .\o1
Get-Content .\o1\summary.txt
```

```text
Invoke-RestMethod : The remote server returned an error: (401) Unauthorized.
At ...\Get-DailyReport.ps1:16 char:9
...
Report written.
Orders: 0
Revenue: 0.00
```

and the server log shows `1 GET /orders?page=1&limit=4 401 bearer=False`. The script reported success. The cause is in two lines: the header is `@{ Authorization = $Token }` (no `Bearer `), and the call has `-ErrorAction SilentlyContinue`. After fixing the header only, the report says `Orders: 4`: one page. After fixing pagination, the 429 on page 2 appears. After that, the summary is right but `report.json` contains `"lines": ""` for every order:

```text
{"id":"ORD-2001","status":"PAID","customer":"seed-1","lines":"","total":45}
```

That is `ConvertTo-Json` at its default depth 2 turning the nested `lines` array into an empty string, exactly the L09 trap. Each fault has a different signature, which is why you fix them one at a time and re-check after each.

### 7.8 PowerShell 7 only (not run here)

These need PowerShell 7 and were **not run** on the authoring machine (it only has Windows PowerShell 5.1). Read them as reference and test them yourself:

```powershell
# Status without an exception
$r = Invoke-RestMethod "$base/orders" -SkipHttpErrorCheck -StatusCodeVariable sc
if ($sc -ne 200) { "HTTP $sc" }

# Follow Link: rel="next" automatically (GitHub style); each page is emitted
Invoke-RestMethod 'https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=30' -FollowRelLink -MaximumFollowRelLink 3

# Built-in fixed-interval retry
Invoke-RestMethod "$base/orders" -Headers $headers -MaximumRetryCount 3 -RetryIntervalSec 2

# Bearer token as a SecureString (the call is refused over plain http unless you add -AllowUnencryptedAuthentication)
$secure = ConvertTo-SecureString $tokenText -AsPlainText -Force
Invoke-RestMethod 'https://api.example.test/orders' -Authentication Bearer -Token $secure
```

With `-FollowRelLink`, `Invoke-RestMethod` returns **one object per page**, so you often need `$pages | ForEach-Object { $_ }` or `.items` to flatten them. In PowerShell 7 the first command's `-SkipHttpErrorCheck` stops the cmdlet throwing, so the script must test `$sc`, which is the whole point: you choose the policy.

### 7.9 Common errors in this section

| Message or symptom | Cause | Fix |
|---|---|---|
| `(401) Unauthorized` | Missing token, or `Bearer ` left out, or expired token | Check the header value; do not retry |
| `(415) Unsupported Media Type` | POST without `-ContentType 'application/json'` | Add the content type |
| `(400) Bad Request` on POST | Invalid body (unknown field, wrong type, truncated JSON) | Print `$body`; check `-Depth` |
| `(429) Too Many Requests` | Rate limit hit | Honour `Retry-After`; slow down |
| `Unable to connect to the remote server` | Server not running, wrong port or URL | Check the URL, the port and that the service is up (status 0 in the retry function) |
| `The underlying connection was closed: Could not establish trust relationship` | Certificate not trusted | Fix trust; do not skip checks |
| `Cannot index into a null array` on `$r.items[0]` | Response had a different shape (an error object) | Print `$r \| Format-List`; check the status first |
| `Cannot bind parameter ... 'StatusCodeVariable'` | PowerShell 7 parameter on 5.1 | Use the portable catch pattern |
| Count is 1 but the API returned many (5.1) | Top-level JSON array returned as one object | `foreach` over the result |

## 8. Hands-on lab

**C07-LAB10: The daily orders report is empty** (local, free, troubleshooting scenario, about 120 minutes). The lab folder is `labs/LAB10_The_Daily_Orders_Report_Is_Empty/`.

`setup.ps1` starts a **mock orders-api** on `127.0.0.1:18780` (a PowerShell HTTP listener, no Docker needed) and installs a broken `Get-DailyReport.ps1`. The mock needs `Authorization: Bearer lab-token-not-a-secret`, serves 9 seeded orders four per page, rate-limits the first request for page 2 with a 429 and `Retry-After`, accepts `POST /orders` (JSON only), and keeps a **request log** at `GET /_log`.

You will:

1. **Write `New-TestOrders.ps1`**, which places three test orders with `POST /orders`, a JSON body, the right content type and explicit error handling.
2. **Debug the broken report script**, which has four faults: an unhandled 401 (a wrong `Authorization` value and `-ErrorAction SilentlyContinue`), a missed second page, a `ConvertTo-Json` depth truncation and a 429 without retry. Fix each and prove it with the request log.

`check.ps1` runs your scripts against the mock and reads the request log to check that the right requests were made: bearer token on every call, pages 1 to 3 fetched, the 429 followed by a successful retry, no retry of the 401, three POSTs answered 201, and a report of 12 orders afterwards. It fails after `setup.ps1` (broken start) and passes after your fixes or `solution.ps1`. The syllabus tier is "local-containers" (the real orders-api in Compose); this lab uses a local mock so that it runs with no Docker. Running the same scripts against the real Compose stack is a manual variant: change `-BaseUrl` and the token.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `-ErrorAction SilentlyContinue` on a request | Empty or partial output, no failure | `-ErrorAction Stop` and a `catch` that reports or retries by policy |
| `Authorization = $token` without `Bearer ` | 401 on every call | `"Bearer $token"` |
| POST without `-ContentType` | 415 or 400 | `-ContentType 'application/json'` |
| Building JSON by string concatenation | 400, broken quotes | Hashtable plus `ConvertTo-Json -Depth` |
| Reading only the first page | Report is a fraction of the data | Loop until `next_page`, `Link` or cursor is empty; compare with `total` |
| No upper limit on the page loop | A server bug makes the script run forever | A page guard such as 1000 |
| Retrying every error | Hammers the API, repeats a 401 or a duplicate POST | Retry only 429, 503, timeouts; never 4xx; never a blind POST |
| No limit on retries or no cap on `Retry-After` | A stuck script | Max attempts, and `[math]::Min($n, 30)` |
| `ConvertTo-Json` with default depth | Nested values become `@{...}` or empty | `-Depth 10` and a read-back test |
| Treating `Invoke-RestMethod` array result as a list on 5.1 | `.Count` is 1 | `foreach` over it |
| Disabling certificate checks to "make it work" | Insecure; hides the real fault | Fix trust; never skip in production |
| Logging the full request with the token | Token in logs | Log method, URL and status only; mask headers |
| Trusting the script's own output | "Report written" with no data | Check the server's request log and the counts |

**Debugging approach.** (1) Print the final URL and the status of every request. (2) Look at the **server's log**, not only your script's output. (3) Test the call by hand in the console with `Invoke-WebRequest` and read `StatusCode` and `Headers`. (4) Compare your count with the API's `total`. (5) Save the response to a file and open it; check the data survived (depth). (6) Change one thing at a time and re-run the check.

## 10. Best practices

- Choose the cmdlet for the job: `Invoke-RestMethod` for data, `Invoke-WebRequest` when you need the status or a header.
- Set a `-TimeoutSec` on every call; the default is very long.
- Use `-ErrorAction Stop` and handle the failures by status class: stop on 4xx, retry 429, 503 and timeouts.
- Put retries in one function, bounded in attempts and in wait time, honouring `Retry-After`.
- Retry only safe requests; never repeat a `POST` blindly.
- Always page, with a hard page limit, and verify that the number of items collected equals the total.
- Filter on the server (query parameters) instead of downloading everything.
- Build JSON with `ConvertTo-Json -Depth`; set `-ContentType`; read it back when it matters.
- Never print, log or commit tokens; take them from the environment or a vault (L11). Never disable certificate checks in production.
- Make failure loud: a script that cannot get all the data exits non-zero instead of writing a partial report.
- Prove a fix from the API's request log or response counts, not from the script saying "done".
- Write portable code for 5.1 and 7 unless the script states `#Requires -Version 7`.

## 11. Knowledge check

1. When would you choose `Invoke-WebRequest` instead of `Invoke-RestMethod`? Give two situations.
2. A script that places an order with `Invoke-RestMethod -Method Post -Body $json` gets a 415 from the server. Why, and what is the fix?
3. Write the header hashtable for a bearer token held in `$token`, and name what is wrong with `@{ Authorization = $token }`.
4. In Windows PowerShell 5.1 and PowerShell 7, how do you read the status code of a failed request inside a `catch`? Which version has `-SkipHttpErrorCheck` and `-StatusCodeVariable`, and what do they do?
5. A script reads page 1 of an orders API and builds a report of 30 orders; the API holds 212. Name three ways an API can describe the next page, and describe the loop and the check that would have caught the problem.
6. The API answers 429 with `Retry-After: 5`. Describe a correct retry policy in five points, including what you never retry and what to do with a `POST`.
7. Scenario: the daily report script exits 0 and prints "Report written." but the file says "Orders: 0". The server log shows one request answered 401. List the two script-level faults that explain it and the fix for each.
8. Why must you never switch off certificate validation in a production script, and what should you do instead when a certificate is rejected?
9. `$orders | ConvertTo-Json | Set-Content orders.json` saves an order with `"lines": ""`. What happened, and how do you prove the fix?
10. Practical: write the portable `catch` block that returns the integer status code, or 0 when there was no HTTP response, and decides whether to retry.

Answers are in `exercises/L10_answers.md`.

## 12. Practical assignment

Write `Test-BrewApi.ps1`, a **contract check** for the orders-api that you could run after every deployment. Use the lab's mock (run `setup.ps1`; you do not need to fix anything first).

**Parameters:** `-BaseUrl` (default `http://127.0.0.1:18780`) and `-Token` (default `$env:BREWBASE_TOKEN`).

**It must:**

- define one helper that makes a request and **always returns** the integer status and the response text, whether the call succeeded or failed (5.1 and 7 compatible), and lets a connection failure (no HTTP response) surface as an error;
- run these six cases and compare the status with the expected value: `GET /orders` without a token (401); `GET /orders?page=1` with a token (200); `GET /orders/ORD-9999` (404); `POST /orders` with a valid JSON body but no content type (415); `POST /orders` with an unknown SKU (400); `POST /orders` with a valid order (201);
- print a table with the check name, expected status, actual status and PASS or FAIL;
- print a one-line summary and exit 1 if any case failed, 0 otherwise;
- use a timeout, strict mode and `-ErrorAction Stop`, and never print the token.

**Acceptance criteria:** against the running mock with the lab token, all six cases pass and the script exits 0; with `-Token wrong`, five cases fail, the 401 case passes and the script exits 1; with the mock stopped, the script ends with a clear error about the connection instead of printing six failures. Hints in `exercises/L10_hints.md`; solution in `exercises/L10_solution.md`.

## 13. Lesson summary

- `Invoke-RestMethod` returns parsed data; `Invoke-WebRequest` returns the response (status, headers, text). Both throw on 4xx and 5xx by default.
- Send JSON from a hashtable with `ConvertTo-Json -Depth`, set `-ContentType 'application/json'`, and send bearer tokens as `Authorization = "Bearer $token"`.
- Handle status classes explicitly: stop on 4xx (especially 401), retry 429, 503 and timeouts with a bounded, capped backoff that honours `Retry-After`, and never retry a `POST` blindly.
- Page until there is no next page, with a hard page limit, and check the collected count against the total.
- Portable code uses the catch pattern; PowerShell 7 adds `-StatusCodeVariable`, `-SkipHttpErrorCheck`, `-FollowRelLink`, `-Authentication Bearer` and built-in retries. Windows PowerShell 5.1 returns a top-level JSON array as one object.
- Silent failures come from hidden errors, ignored pages, swallowed 429s and depth truncation. Confirm with the server's request log. Never disable certificate validation in production.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft): the pages for `Invoke-RestMethod`, `Invoke-WebRequest` and about_Splatting. https://learn.microsoft.com/en-us/powershell/
- **GitHub Docs** (GitHub): the REST API reference, including pagination, rate limits and authentication, is a good public practice target. https://docs.github.com/en
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book for consolidating the basics used here. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
