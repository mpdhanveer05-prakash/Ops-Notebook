# LAB10: The Checker That Never Finishes

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L10  
**Time budget:** 90 minutes  
**Tier:** local  
**Prerequisites:** C08-L10 read; Go installed

## Goal

A concurrent checker has three bugs: a goroutine leak (send on unread channel), a missing context deadline on HTTP calls, and a racy counter. Find and fix all three.

## Setup

Create the broken checker with these intentional bugs:

```go
package main

import (
    "context"
    "fmt"
    "net/http"
    "sync"
    "time"
)

var total int  // BUG 3: not protected, racy

func check(url string, results chan<- string) {
    // BUG 2: http.Get with no context — never times out
    resp, err := http.Get(url)
    if err != nil {
        return  // BUG 1: returns without sending to results — worker blocks if nobody drains
    }
    defer resp.Body.Close()
    total++  // BUG 3: racy
    results <- fmt.Sprintf("OK: %s", url)
}

func runChecks(urls []string) []string {
    results := make(chan string, 10)  // buffer too small for 100 urls
    var wg sync.WaitGroup
    for _, url := range urls {
        wg.Add(1)
        go func(u string) {
            defer wg.Done()
            check(u, results)  // BUG 1: if results is full, blocks forever
        }(url)
    }
    // BUG 1: wg.Wait() never returns if goroutines are blocked on results<-
    go func() {
        wg.Wait()
        close(results)
    }()
    var out []string
    for r := range results {
        out = append(out, r)
        if len(out) >= 5 {
            return out  // BUG 1: returns early, leaving goroutines blocked on send
        }
    }
    return out
}
```

## Steps

### Step 1 — Reproduce the goroutine leak

Add a goroutine counter check:
```go
before := runtime.NumGoroutine()
runChecks(urls)
time.Sleep(100 * time.Millisecond)
after := runtime.NumGoroutine()
fmt.Printf("goroutines: before=%d after=%d\n", before, after)
```

After is much higher than before — leak confirmed.

### Step 2 — Find the race

```bash
go test -race ./...
```

The race detector reports concurrent writes to `total`.

### Step 3 — Fix Bug 1: Goroutine leak

Use a context with cancel and select on `ctx.Done()` when sending:
```go
select {
case results <- msg:
case <-ctx.Done():
    return
}
```
Cancel the context when the collector returns early.

### Step 4 — Fix Bug 2: Missing context on HTTP

```go
ctx, cancel := context.WithTimeout(parent, 5*time.Second)
defer cancel()
req, _ := http.NewRequestWithContext(ctx, "GET", url, nil)
resp, err := http.DefaultClient.Do(req)
```

### Step 5 — Fix Bug 3: Racy counter

```go
var total int64
// In goroutine:
atomic.AddInt64(&total, 1)
```

### Step 6 — Verify all fixes

```bash
go test -race -count=20 ./...
```

Must pass consistently with no race reports.

## Acceptance criteria

- [ ] Goroutine count returns to baseline after each run
- [ ] Tool completes within timeout in 20 consecutive runs
- [ ] `go test -race -count=20 ./...` passes
- [ ] Slow endpoint fails at the configured timeout (not after minutes)
