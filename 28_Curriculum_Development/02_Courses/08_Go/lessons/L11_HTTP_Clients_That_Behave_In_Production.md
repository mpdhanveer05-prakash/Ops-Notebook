---
id: C08-L11
title: "HTTP clients that behave in production"
course: C08
module: C08-M5
type: hands-on
level: intermediate
duration: 120
lab_id: C08-LAB11
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

The Go zero-value `http.Client` looks harmless. It compiles, it connects, it returns data. And then, three weeks into production, it hangs forever on a slow endpoint, exhausts the server's file-descriptor table with unclosed connections, and brings down a service that was just supposed to call an orders API. This lesson teaches you exactly what goes wrong and how to build an HTTP client that is safe to run in an infrastructure tool or service.

The problem you will solve: a provided Go client for the Brewbase orders API slows down and fails with "too many open files" after a few thousand calls, and sometimes hangs forever. You will diagnose the bugs using `ss`, `lsof` and `net/http/httptrace`, then fix them one at a time until 10,000 calls complete with a stable socket count.

## 2. Prerequisites

- C08-L10 (context, cancellation and shared state) — you need context and timeouts.
- C04-L14 and C04-L15 (HTTP fundamentals and TLS) — TCP connection lifecycle and TLS handshake.
- Familiarity with `ss` and `lsof` from C04 networking labs.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure `http.Client` and `http.Transport` timeouts and explain why the zero-value client is unsafe in production.
2. Reuse connections correctly by draining and closing response bodies.
3. Implement retries with backoff and context deadlines for idempotent requests only.
4. Diagnose connection leaks and hanging requests with transport metrics and `net/http/httptrace`.

## 4. Conceptual explanation

### Why the zero-value client is a production hazard

```go
// WRONG — do not do this in production code
resp, err := http.Get("https://api.example.com/orders")
```

`http.Get` uses `http.DefaultClient`, which has a zero `Timeout`. A zero timeout means the request will wait forever if the server stops responding. In a worker goroutine, this goroutine leaks until the process is killed.

| Timeout | Controls | Zero means |
|---|---|---|
| `http.Client.Timeout` | Total time from dial to body read complete | Wait forever |
| `Transport.DialContext` timeout | TCP connection establishment | Wait forever |
| `Transport.TLSHandshakeTimeout` | TLS negotiation | Wait forever |
| `Transport.ResponseHeaderTimeout` | Time until response headers arrive | Wait forever |
| `Transport.IdleConnTimeout` | How long idle connections live in the pool | Forever (leak) |

### Key terms

| Term | Definition |
|---|---|
| **http.Transport** | The low-level connection pool manager; reused across requests via `http.Client` |
| **Keep-alive** | HTTP/1.1 feature that reuses a TCP connection for multiple requests |
| **Body drain** | Reading and discarding a response body to completion so the connection can be reused |
| **Idempotent** | A request that produces the same result when repeated; safe to retry (GET, HEAD, DELETE) |
| **Backoff** | Increasing delay between retries to avoid hammering a struggling server |
| **httptrace** | The `net/http/httptrace` package; hooks into every phase of an HTTP request for timing |
| **MaxIdleConnsPerHost** | Maximum number of idle connections kept in the pool per host |

### Connection leaks: the most common mistake

After a successful request, the response body **must** be read to completion and closed, even if you do not care about the content:

```go
resp, err := client.Do(req)
if err != nil {
    return err
}
defer resp.Body.Close()
// You MUST read the body or drain it, even on non-200 responses
_, _ = io.Copy(io.Discard, resp.Body)
```

If you close the body without reading it, the underlying TCP connection cannot be reused. If you do neither, you leak the connection until it times out at the OS level — which is what causes "too many open files".

### Per-request transports are almost always wrong

```go
// WRONG — creates a new connection pool for every request
client := &http.Client{Transport: &http.Transport{}}
```

Each `http.Transport` has its own connection pool. Creating one per request means every request does a fresh TCP and TLS handshake, defeating keep-alive entirely and quickly exhausting file descriptors.

## 5. Architecture and working principles

```mermaid
%% C08-D (no standalone diagram for L11; the concept is in the text)
flowchart TD
    subgraph ClientCode["Client code"]
        req["http.NewRequestWithContext\n(ctx, method, url, body)"]
        do["client.Do(req)"]
        drain["io.Copy(io.Discard, resp.Body)\nresp.Body.Close()"]
    end
    subgraph Transport["http.Transport (shared pool)"]
        pool["Idle connection pool\n(per host)"]
        dial["DialContext\n(TCP + TLS)"]
    end
    req --> do
    do --> pool
    pool -- "idle connection found" --> drain
    pool -- "no idle connection" --> dial
    dial --> drain
    drain -- "body read + closed" --> pool
    drain -- "body NOT read" --> X["Connection discarded\n(fd leak)"]

    style X fill:#e63946,color:#fff
    style pool fill:#2a9d8f,color:#fff
```

*Figure 1: HTTP client connection lifecycle. When the response body is read and closed, the connection returns to the pool. When the body is not read, the connection is discarded, incrementing the open file-descriptor count.*

**Safe client construction:**

```go
var client = &http.Client{
    Timeout: 30 * time.Second,
    Transport: &http.Transport{
        DialContext: (&net.Dialer{
            Timeout:   5 * time.Second,
            KeepAlive: 30 * time.Second,
        }).DialContext,
        TLSHandshakeTimeout:   10 * time.Second,
        ResponseHeaderTimeout: 15 * time.Second,
        IdleConnTimeout:       90 * time.Second,
        MaxIdleConnsPerHost:   20,
    },
}
```

This client is safe to share across goroutines because `http.Transport` is concurrency-safe. Declare it at package level (or inject it as a dependency) — one client per process, not one per request.

## 6. Real-world engineering examples

**Kubernetes controller:** client-go uses a shared `http.Transport` with sane timeouts when it creates its clientset. All controllers in a process share one connection pool to the API server. This is intentional: the pool size is bounded, and each goroutine watches without opening a new TCP connection.

**Prometheus exporter:** Most exporters call a local agent over a Unix socket or localhost HTTP. Without `ResponseHeaderTimeout`, a frozen agent causes the scrape goroutine to block indefinitely. Prometheus's own Go client sets `IdleConnTimeout: 90s` and `MaxIdleConnsPerHost: 10` in its examples.

**Brewbase orders service:** The orders API is paginated. A tool that iterates pages must close the body of each page response before fetching the next. Without draining, the tool creates one TCP connection per page and runs out of file descriptors at around 1,024 connections on a typical Linux process.

## 7. Technical demonstration

### Building a production-safe JSON helper

```go
package httputil

import (
    "context"
    "encoding/json"
    "fmt"
    "io"
    "net"
    "net/http"
    "time"
)

var DefaultClient = &http.Client{
    Timeout: 30 * time.Second,
    Transport: &http.Transport{
        DialContext: (&net.Dialer{
            Timeout:   5 * time.Second,
            KeepAlive: 30 * time.Second,
        }).DialContext,
        TLSHandshakeTimeout:   10 * time.Second,
        ResponseHeaderTimeout: 15 * time.Second,
        IdleConnTimeout:       90 * time.Second,
        MaxIdleConnsPerHost:   20,
    },
}

// GetJSON fetches url and decodes the JSON response body into dst.
func GetJSON(ctx context.Context, url string, dst any) error {
    req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
    if err != nil {
        return fmt.Errorf("build request: %w", err)
    }
    resp, err := DefaultClient.Do(req)
    if err != nil {
        return fmt.Errorf("do request: %w", err)
    }
    defer resp.Body.Close()
    // Always drain even on error so the connection can be reused.
    defer io.Copy(io.Discard, resp.Body) //nolint:errcheck

    if resp.StatusCode != http.StatusOK {
        return fmt.Errorf("unexpected status %d", resp.StatusCode)
    }
    return json.NewDecoder(resp.Body).Decode(dst)
}
```

### Retries for idempotent requests

```go
func GetJSONWithRetry(ctx context.Context, url string, dst any, maxAttempts int) error {
    var lastErr error
    for attempt := range maxAttempts {
        if attempt > 0 {
            delay := time.Duration(attempt) * 500 * time.Millisecond
            select {
            case <-time.After(delay):
            case <-ctx.Done():
                return fmt.Errorf("cancelled before attempt %d: %w", attempt+1, ctx.Err())
            }
        }
        lastErr = GetJSON(ctx, url, dst)
        if lastErr == nil {
            return nil
        }
    }
    return fmt.Errorf("after %d attempts: %w", maxAttempts, lastErr)
}
```

Only retry **idempotent** requests (GET, HEAD). Never retry POST, PATCH or PUT unless the API explicitly guarantees idempotency.

### Tracing with httptrace

```go
import "net/http/httptrace"

trace := &httptrace.ClientTrace{
    DNSDone:           func(info httptrace.DNSDoneInfo) { fmt.Println("DNS done") },
    ConnectDone:       func(network, addr string, err error) { fmt.Printf("connect %s\n", addr) },
    TLSHandshakeDone:  func(_ tls.ConnectionState, err error) { fmt.Println("TLS done") },
    GotFirstResponseByte: func() { fmt.Println("first byte") },
}
req = req.WithContext(httptrace.WithClientTrace(ctx, trace))
```

## 8. Hands-on lab

**Lab: C08-LAB11 — The client that exhausts its sockets**

See `labs/LAB11_The_Client_That_Exhausts_Its_Sockets/README.md`.

**Goal:** Given a broken client, use `ss -s`, `lsof -p` and `httptrace` to identify the three faults (unclosed body, zero-value client, per-request transport), fix them, and verify that 10,000 calls complete with a stable file-descriptor count.

**Success criteria:**
- 10,000 calls complete without error.
- `ss -s` shows socket count returns to baseline after the test.
- A slow endpoint fails within the configured `Timeout` and returns a wrapped context error.

## 9. Common mistakes and troubleshooting

**`too many open files`**
You are creating connections faster than OS limits allow. Cause: per-request transports, or not draining bodies. Fix: shared `http.Transport`, always drain and close bodies.

**Request hangs forever**
The zero-value `http.Client` has `Timeout: 0`, meaning no timeout. Always set `client.Timeout` or use `http.NewRequestWithContext` with a deadline.

**Retrying non-idempotent requests**
Retrying a POST that created a resource creates it twice. Only retry GET, HEAD, and DELETE (when idempotent by API contract).

**Closing body before checking status**
```go
defer resp.Body.Close() // correct
if resp.StatusCode != 200 { return ... } // read body first
```
If you return before the defer, the deferred close still runs. The issue arises when you try to read the body after a non-200 and you have already discarded it.

**`context canceled` immediately**
You are passing a cancelled context. Check that the parent context has not already expired before building the request.

## 10. Best practices

1. **One client per process, not one per request.** Declare `var client = &http.Client{...}` at package level.
2. **Always set timeouts at multiple levels.** `client.Timeout` for the total request; `Transport` fields for individual phases.
3. **Drain and close response bodies, always.** Use `defer resp.Body.Close()` and `defer io.Copy(io.Discard, resp.Body)`.
4. **Use `http.NewRequestWithContext`.** Never use `http.Get` or `http.Post` in production code that runs in goroutines.
5. **Retry only idempotent requests.** Add jitter to backoff to avoid thundering-herd.
6. **Test with `httptest.NewServer`.** Use it to simulate slow responses, dropped connections and 5xx errors in unit tests.

## 11. Knowledge check

> Answers are in `exercises/L11_answers.md`.

1. What happens when you use the zero-value `http.Client` to call a server that stops responding?
   - A) The request returns an error after 30 seconds
   - B) The request hangs indefinitely because the default `Timeout` is zero
   - C) The request is retried automatically three times
   - D) The Go runtime kills the goroutine after 60 seconds

2. You call `http.Get(url)` in a loop 10,000 times and see "too many open files". What is the most likely cause?
   - A) The server is sending malformed responses
   - B) You are not reading and closing the response body, so connections are not returned to the pool
   - C) You need to increase `GOMAXPROCS`
   - D) The DNS resolver is caching too many entries

3. Which of these creates a correct shared HTTP client?
   - A) `var c http.Client` used as a package-level variable without any fields set
   - B) `c := &http.Client{Timeout: 30*time.Second, Transport: &http.Transport{...}}` declared once at package level
   - C) `c := &http.Client{}` created inside each function that makes requests
   - D) `c := http.DefaultClient` with `c.Timeout = 0` to disable timeouts

4. You want to retry a failed GET request with exponential backoff but stop if the caller cancels. Which pattern is correct?
   - A) `time.Sleep(delay)` between retries
   - B) `select { case <-time.After(delay): case <-ctx.Done(): return ctx.Err() }`
   - C) `go func() { time.Sleep(delay); retry() }()`
   - D) Retries with backoff are not possible when using context

5. `ResponseHeaderTimeout` in `http.Transport` controls:
   - A) How long the client waits for the full response body to arrive
   - B) How long the client waits for the server to send the first response header after the request is sent
   - C) How long the TLS handshake may take
   - D) The maximum time an idle connection lives in the pool

6. You should retry a POST request when:
   - A) The server returned 500
   - B) The network connection was reset before the server responded
   - C) The API documentation explicitly states the endpoint is idempotent
   - D) Never — POST requests should never be retried

7. `net/http/httptrace` is most useful for:
   - A) Mocking HTTP servers in tests
   - B) Measuring time spent in each phase of an HTTP request (DNS, dial, TLS, first byte)
   - C) Adding authentication headers to every request
   - D) Compressing request bodies automatically

8. What does `io.Copy(io.Discard, resp.Body)` accomplish?
   - A) Saves the response body to a temporary file
   - B) Reads and discards the full response body so the connection can be returned to the pool
   - C) Resets the body so it can be read again
   - D) Checks whether the body is JSON before closing it

## 12. Practical assignment

**Task:** Write a function `FetchOrders(ctx context.Context, baseURL string, page int) ([]Order, error)` that calls the Brewbase orders API with a correctly configured shared client, handles pagination, closes and drains all bodies, retries on 5xx with backoff, and fails within the context deadline.

**Acceptance criteria:**
- A test using `httptest.NewServer` with a 2-second delayed handler confirms the call times out when the context deadline is 1 second.
- A test simulating a 503 followed by a 200 confirms the retry logic works.
- `go vet ./...` and `go test -race ./...` are both clean.

See `exercises/L11_hints.md` for hints and `exercises/L11_solution.md` for the reference solution.

## 13. Lesson summary

The zero-value `http.Client` is a production hazard: it has no timeout, creates one connection pool per transport instance, and allows connections to leak when bodies are not read and closed. A safe Go HTTP client declares a shared `http.Client` with explicit `Timeout` and `Transport` fields at package level, uses `http.NewRequestWithContext` for every request, and always drains and closes response bodies. Retries belong only on idempotent requests and must respect the caller's context. The `net/http/httptrace` package provides phase-level timing to diagnose exactly where a slow request is spending its time.

## 14. Further learning

- **net/http package documentation** (pkg.go.dev/net/http) — `Transport`, `Client` and timeout field details.
- **The complete guide to Go net/http timeouts** (Cloudflare blog) — diagram of all timeout phases.
- **net/http/httptrace** (pkg.go.dev/net/http/httptrace) — all available hooks with examples.
- **C08-L10** — context and cancellation, the prerequisite for deadline-aware HTTP calls.
