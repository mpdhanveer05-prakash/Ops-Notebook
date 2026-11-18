# LAB09: Concurrent Checker for 500 Endpoints

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L09  
**Time budget:** 90 minutes  
**Tier:** local  

## Goal

Extend the health-check engine to check 500 targets concurrently with a configurable limit. A provided mock tracks concurrent requests; the checker must never exceed the limit.

## Setup

Create a mock server with a concurrency counter:

```go
package main

import (
    "net/http"
    "net/http/httptest"
    "sync/atomic"
    "time"
)

func startMock(latency time.Duration) (*httptest.Server, *int64) {
    var active int64
    srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        atomic.AddInt64(&active, 1)
        defer atomic.AddInt64(&active, -1)
        time.Sleep(latency)
        w.WriteHeader(http.StatusOK)
    }))
    return srv, &active
}
```

## Steps

### Step 1 — Generate 500 targets

```go
func makeTargets(baseURL string, n int) []Target {
    targets := make([]Target, n)
    for i := range targets {
        targets[i] = Target{
            Name:    fmt.Sprintf("target-%d", i),
            URL:     baseURL + "/healthz",
            Timeout: "5s",
        }
    }
    return targets
}
```

### Step 2 — Implement runAll with errgroup.SetLimit

Implement `runAll(ctx, targets, limit int) ([]Result, []error)` using `errgroup.WithContext` and `g.SetLimit(limit)`.

### Step 3 — Measure wall time

```go
start := time.Now()
results, errs := runAll(ctx, targets, 20)
elapsed := time.Since(start)
fmt.Printf("500 checks in %v\n", elapsed)
```

With mock latency 100ms and limit=20, expected: ~2.5 seconds (500/20 × 100ms).

### Step 4 — Verify the concurrency limit

Add a goroutine that samples `active` every millisecond and checks it never exceeds the limit:

```go
var exceeded bool
done := make(chan struct{})
go func() {
    defer close(done)
    for {
        select {
        case <-ctx.Done():
            return
        default:
            if n := atomic.LoadInt64(active); n > int64(limit) {
                exceeded = true
            }
            time.Sleep(time.Millisecond)
        }
    }
}()
```

### Step 5 — Verify all 500 results appear

```go
if len(results)+len(errs) != 500 {
    t.Errorf("expected 500 total results, got %d", len(results)+len(errs))
}
```

## Acceptance criteria

- [ ] 500 checks with limit=20 and 100ms latency complete in under 30 seconds
- [ ] Concurrent request counter never exceeds limit
- [ ] All 500 results (pass or fail) returned
- [ ] `go test -race ./...` passes

## Troubleshooting

| Symptom | Fix |
|---|---|
| Wall time much higher than expected | Check that limit is applied to goroutines, not jobs |
| Some results missing | Ensure nil is returned from g.Go even on error (collect errors separately) |
| Race detected on results slice | Protect append with sync.Mutex |
