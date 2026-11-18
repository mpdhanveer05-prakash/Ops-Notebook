---
id: C08-L12
title: "HTTP services, webhooks and metrics"
course: C08
module: C08-M5
type: hands-on
level: intermediate
duration: 180
lab_id: C08-LAB12
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Every infrastructure tool eventually needs an HTTP face: a webhook endpoint to receive deploy events, a `/healthz` endpoint for the load balancer, a `/metrics` endpoint for Prometheus, and a `/readyz` endpoint that fails when a dependency is down. This lesson teaches you how to build all of these with Go's standard library — no framework required — and how to shut the service down cleanly when Kubernetes sends SIGTERM.

The problem you will solve: build a deploy-event webhook service that receives signed webhook POSTs from a CI system, records events in memory, serves `/events`, `/healthz`, `/readyz` and `/metrics`, and completes all in-flight requests when it receives SIGTERM. A provided load script will send requests continuously while you send SIGTERM; zero failed requests is the target.

## 2. Prerequisites

- C08-L11 (HTTP clients) — understanding of `net/http` internals.
- C08-L10 (context and cancellation) — `signal.NotifyContext` and graceful shutdown.
- C05-L14 (HMAC webhook verification) — the security pattern is a refresher, not new.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build an HTTP service with `net/http` routing patterns, middleware and JSON handlers.
2. Implement `/healthz` and `/readyz` with meaningful readiness logic.
3. Expose Prometheus metrics with `client_golang` and structured request logs with `slog`.
4. Configure server timeouts and graceful shutdown so in-flight requests complete during a deploy.

## 4. Conceptual explanation

### Go 1.22 routing patterns

Since Go 1.22, `http.ServeMux` supports method and wildcard patterns:

```go
mux := http.NewServeMux()
mux.HandleFunc("POST /webhooks/deploy", handleDeploy)
mux.HandleFunc("GET /events", handleEvents)
mux.HandleFunc("GET /healthz", handleHealth)
mux.HandleFunc("GET /readyz", handleReady)
mux.HandleFunc("GET /metrics", promhttp.Handler().ServeHTTP)
```

For services with complex routing (path parameters, auth per group) a router library like `chi` is a reasonable choice, but for most infrastructure services the standard mux is enough.

### Key terms

| Term | Definition |
|---|---|
| **Middleware** | An `http.Handler` that wraps another handler to add cross-cutting concerns: logging, auth, request IDs |
| **Liveness probe** | `/healthz` — is the process alive? Should almost never fail (failing causes a pod restart) |
| **Readiness probe** | `/readyz` — can this instance serve traffic? Fails when dependencies are down; removes from load balancer |
| **HMAC** | Hash-based Message Authentication Code; used to verify webhook signatures |
| **Prometheus counter** | A monotonically increasing metric; never decreases (unlike a gauge) |
| **Histogram** | Observes values and counts them in configurable buckets; used for request latency |
| **Graceful shutdown** | Stopping the listener for new connections while letting in-flight requests finish |

### Health versus readiness

| Probe | Failure consequence | Should check |
|---|---|---|
| `/healthz` | Pod restarted by Kubernetes | Only the process itself is alive |
| `/readyz` | Pod removed from Service endpoints | Database reachable, queue reachable, cache warm |

A common mistake: putting database checks in `/healthz`. When the DB is down, Kubernetes restarts all pods simultaneously, making recovery harder. Database checks belong in `/readyz`.

### Server timeouts

| Timeout | Controls |
|---|---|
| `ReadHeaderTimeout` | Time to read request headers (protects against slowloris) |
| `ReadTimeout` | Time to read the complete request (headers + body) |
| `WriteTimeout` | Time to write the response |
| `IdleTimeout` | How long keep-alive connections wait between requests |

Omitting these leaves the service vulnerable to slow clients and resource exhaustion.

## 5. Architecture and working principles

```mermaid
%% C08-D04 Request path through middleware, handler and graceful shutdown
%% Used in: C08-L12. Alt text: A sequence diagram showing an HTTP request arriving at a middleware chain (request-ID, logger, metrics), being forwarded to the handler, then the response flowing back through the chain. A separate sequence shows SIGTERM triggering context cancellation, the server refusing new connections, and the in-flight request completing before the process exits.
sequenceDiagram
    participant Client
    participant Middleware as Middleware chain\n(requestID → logger → metrics)
    participant Handler as Handler\n(e.g. POST /webhooks/deploy)
    participant Shutdown as Graceful shutdown\n(signal.NotifyContext)

    Client->>Middleware: HTTP request
    Middleware->>Middleware: inject request ID, start timer
    Middleware->>Handler: ServeHTTP
    Handler-->>Middleware: response written
    Middleware->>Middleware: log status + latency, record histogram

    Note over Shutdown: SIGTERM received
    Shutdown->>Shutdown: ctx.Done() fires
    Shutdown->>Middleware: server.Shutdown(ctx) — stop accepting
    Note over Client,Handler: in-flight request still running
    Handler-->>Client: response complete
    Shutdown->>Shutdown: Shutdown returns, process exits 0
```

*Figure 1: Every request passes through the middleware chain before reaching the handler. When SIGTERM fires, the server stops accepting new connections but completes in-flight requests before exiting.*

**Middleware construction:**

```go
func withRequestID(next http.Handler) http.Handler {
    return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        id := uuid.New().String()
        w.Header().Set("X-Request-ID", id)
        ctx := context.WithValue(r.Context(), requestIDKey{}, id)
        next.ServeHTTP(w, r.WithContext(ctx))
    })
}

func withLogger(log *slog.Logger, next http.Handler) http.Handler {
    return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        rw := &responseWriter{ResponseWriter: w, status: 200}
        start := time.Now()
        next.ServeHTTP(rw, r)
        log.InfoContext(r.Context(), "request",
            "method", r.Method,
            "path", r.URL.Path,
            "status", rw.status,
            "duration_ms", time.Since(start).Milliseconds(),
        )
    })
}
```

## 6. Real-world engineering examples

**Kubernetes admission webhook:** Admission webhooks are HTTP POST endpoints that receive JSON from the API server and return allow/deny decisions. They need HMAC-equivalent verification (a CA cert), `ReadHeaderTimeout`, strict body-size limits and graceful shutdown — exactly the patterns in this lesson.

**Prometheus exporters:** Every exporter is a minimal HTTP service with a `/metrics` endpoint served by `promhttp.Handler()`. The node_exporter is ~3,000 lines of Go using exactly the standard library patterns shown here.

**Brewbase deploy receiver:** The Brewbase CD pipeline sends a signed POST to `https://hooks.brewbase.internal/deploy` when a release is cut. The receiver here stores events, fans them out to Slack and sets a readiness flag only after the first event arrives — a minimal but complete production-shaped service.

## 7. Technical demonstration

### Service skeleton with timeouts and graceful shutdown

```go
func main() {
    log := slog.New(slog.NewJSONHandler(os.Stdout, nil))
    mux := buildMux(log)

    srv := &http.Server{
        Addr:              ":8080",
        Handler:           mux,
        ReadHeaderTimeout: 5 * time.Second,
        ReadTimeout:       15 * time.Second,
        WriteTimeout:      30 * time.Second,
        IdleTimeout:       120 * time.Second,
    }

    ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
    defer stop()

    go func() {
        log.Info("starting", "addr", srv.Addr)
        if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
            log.Error("listen", "err", err)
            os.Exit(1)
        }
    }()

    <-ctx.Done()
    log.Info("shutting down")
    shutCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
    defer cancel()
    if err := srv.Shutdown(shutCtx); err != nil {
        log.Error("shutdown", "err", err)
    }
    log.Info("stopped")
}
```

### HMAC webhook verification

```go
func verifySignature(secret []byte, body []byte, sigHeader string) error {
    mac := hmac.New(sha256.New, secret)
    mac.Write(body)
    expected := "sha256=" + hex.EncodeToString(mac.Sum(nil))
    if !hmac.Equal([]byte(expected), []byte(sigHeader)) {
        return errors.New("signature mismatch")
    }
    return nil
}
```

### Prometheus metrics

```go
var (
    requestsTotal = promauto.NewCounterVec(prometheus.CounterOpts{
        Name: "http_requests_total",
        Help: "Total HTTP requests by method and status.",
    }, []string{"method", "status"})

    requestDuration = promauto.NewHistogramVec(prometheus.HistogramOpts{
        Name:    "http_request_duration_seconds",
        Help:    "HTTP request latency.",
        Buckets: prometheus.DefBuckets,
    }, []string{"method", "path"})
)
```

## 8. Hands-on lab

**Lab: C08-LAB12 — A deploy-event webhook service with metrics**

See `labs/LAB12_A_Deploy_Event_Webhook_Service_With_Metrics/README.md`.

**Goal:** Build the service described above. The provided load script sends requests continuously while you send SIGTERM.

**Success criteria:**
- Zero failed requests during SIGTERM under the load test.
- `/readyz` returns 503 when the mock dependency is down; `/healthz` returns 200.
- `/metrics` shows `http_requests_total` and `http_request_duration_seconds`.
- Incoming webhook with an invalid signature returns 403.

## 9. Common mistakes and troubleshooting

**`http.ErrServerClosed` after Shutdown**
`ListenAndServe` returns `http.ErrServerClosed` when `Shutdown` is called — this is normal. Use `errors.Is(err, http.ErrServerClosed)` and do not log it as a fatal error.

**WriteTimeout fires before large responses finish**
Set `WriteTimeout` based on your largest expected response. For streaming responses, use `http.ResponseController.SetWriteDeadline` per-request.

**Readiness check always returns 200**
Readiness must actually check dependencies. A stub `return 200` misleads the load balancer into sending traffic to a pod with a broken DB connection.

**Registering metrics twice in tests**
`prometheus.MustRegister` panics if the same metric is registered twice. Use `promauto` or a fresh `prometheus.NewRegistry()` per test.

**Body size not limited**
Wrap every request body with `http.MaxBytesReader` before decoding JSON. Without it, a malicious POST can exhaust server memory.

```go
r.Body = http.MaxBytesReader(w, r.Body, 1<<20) // 1 MB
```

## 10. Best practices

1. **Set all four server timeouts.** ReadHeaderTimeout, ReadTimeout, WriteTimeout, IdleTimeout.
2. **Use `signal.NotifyContext` for shutdown.** It composes cleanly with `server.Shutdown`.
3. **Separate `/healthz` and `/readyz`.** Health checks process liveness only; readiness checks dependencies.
4. **Verify webhook signatures with `hmac.Equal`.** Constant-time comparison prevents timing attacks.
5. **Limit request body size.** Use `http.MaxBytesReader` before any `json.Decoder`.
6. **Keep `/metrics` off public ports.** Bind the metrics server to `127.0.0.1:9090` or a separate internal port.

## 11. Knowledge check

> Answers are in `exercises/L12_answers.md`.

1. After calling `srv.Shutdown(ctx)`, what happens to in-flight requests?
   - A) They are killed immediately
   - B) They complete normally; Shutdown waits for them to finish before returning
   - C) They receive a 503 response automatically
   - D) They are queued and replayed after restart

2. A Kubernetes liveness probe (`/healthz`) is failing because the database is unreachable. What is the likely consequence?
   - A) Kubernetes removes the pod from Service endpoints until the DB recovers
   - B) Kubernetes restarts the pod, potentially restarting all pods at the same time
   - C) Kubernetes pauses the pod and waits
   - D) Nothing — Kubernetes ignores liveness failures unless they exceed `failureThreshold`

3. `ReadHeaderTimeout` protects against:
   - A) Slow response bodies from upstream services
   - B) Clients that send HTTP headers very slowly to hold connections open (slowloris)
   - C) Large JSON request bodies
   - D) TLS renegotiation attacks

4. You register a Prometheus counter in an `init()` function and your test panics with "duplicate metrics collector registration". What is the fix?
   - A) Add `//noinit` comment to suppress the registration
   - B) Use a fresh `prometheus.NewRegistry()` in each test and pass it to your handler
   - C) Register inside `main()` instead of `init()`
   - D) Call `prometheus.Unregister` before each test

5. Which HMAC comparison function prevents timing-side-channel attacks?
   - A) `bytes.Equal`
   - B) `==` operator on strings
   - C) `hmac.Equal`
   - D) `subtle.ConstantTimeCompare`

6. `http.MaxBytesReader` is used to:
   - A) Limit the number of requests per second
   - B) Cap the size of an incoming request body to prevent memory exhaustion
   - C) Set the maximum response body size for HTTP clients
   - D) Limit the number of concurrent connections

7. Which of the following correctly chains two middleware functions?
   - A) `mux.Use(withLogger, withRequestID)`
   - B) `handler := withRequestID(withLogger(log, mux))`
   - C) `mux.Handle("/", withRequestID + withLogger)`
   - D) `middleware.Chain(withRequestID, withLogger)(mux)`

8. `promauto.NewCounterVec` differs from `prometheus.NewCounterVec` in that:
   - A) `promauto` registers the metric with the default registry automatically
   - B) `promauto` creates a thread-safe counter; the other does not
   - C) `promauto` only works with histograms
   - D) There is no difference; they are aliases

## 12. Practical assignment

**Task:** Add a `/events/count` endpoint to the webhook service that returns `{"total": N, "last_minute": M}` — the total number of deploy events received and the number in the last 60 seconds. Add a Prometheus gauge `deploy_events_last_minute` updated every 10 seconds by a background goroutine that stops when the server shuts down.

**Acceptance criteria:**
- `/events/count` returns valid JSON.
- `deploy_events_last_minute` appears in `/metrics` and updates correctly.
- The background goroutine exits cleanly when SIGTERM is received (no goroutine leak).
- `go test -race ./...` passes.

See `exercises/L12_hints.md` for hints and `exercises/L12_solution.md` for the reference solution.

## 13. Lesson summary

A production Go HTTP service uses `net/http.ServeMux` with Go 1.22 method+path patterns, an explicit `http.Server` with all four timeout fields set, middleware chained as `http.Handler` wrappers for request IDs, logging and metrics, and `signal.NotifyContext` with `server.Shutdown` for zero-downtime restarts. Health and readiness are separate endpoints with different failure semantics. Prometheus metrics are exposed through `client_golang`'s `promhttp.Handler`. Webhook security uses HMAC signature verification with constant-time comparison. Incoming request bodies must be limited with `http.MaxBytesReader`.

## 14. Further learning

- **net/http package** (pkg.go.dev/net/http) — `ServeMux`, `Server` timeout fields.
- **prometheus/client_golang** (pkg.go.dev/github.com/prometheus/client_golang) — counters, histograms, `promauto`.
- **C25 Monitoring** — full Prometheus and Grafana; this lesson only introduces the client side.
- **C08-L10** — `signal.NotifyContext` and context cancellation prerequisites.
