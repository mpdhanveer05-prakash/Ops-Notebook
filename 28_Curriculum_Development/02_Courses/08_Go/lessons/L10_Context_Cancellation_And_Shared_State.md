---
id: C08-L10
title: "Context, cancellation and shared state"
course: C08
module: C08-M4
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB10
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

The nightly health-check job times out after 4 hours. Looking at the logs, goroutines keep accumulating — the tool never finishes. This is a goroutine leak: goroutines are blocked trying to send on channels that nobody is reading, because an early return cleaned up the receiver without cancelling the senders. This lesson covers context-based cancellation, shared state protection and rate limiting — the three tools needed to fix and prevent this class of bug.

## 2. Prerequisites

- C08-L09 (goroutines, channels, worker pools).

## 3. Learning objectives

1. Propagate `context.Context` through calls to enforce deadlines and cancellation.
2. Protect shared state with `sync.Mutex`, `sync.Once` or atomics, or avoid it by communicating over channels.
3. Rate-limit outgoing work with `time.Ticker` or `golang.org/x/time/rate`.
4. Diagnose goroutine leaks and data races in a running tool using the race detector and goroutine profiles.

## 4. Conceptual explanation

### context.Context

Every function that does I/O, waits on a channel or runs for more than a few milliseconds should accept a `context.Context` as its first parameter:

```go
func checkTarget(ctx context.Context, t Target) (Result, error) {
    req, err := http.NewRequestWithContext(ctx, "GET", t.URL, nil)
    // ...
}
```

A context carries a deadline (absolute time), a timeout (relative) and a cancellation signal:

```go
ctx, cancel := context.WithTimeout(parent, 5*time.Second)
defer cancel()  // always call cancel to free resources

ctx, cancel = context.WithCancel(parent)
defer cancel()
```

When the context is cancelled or times out, `ctx.Done()` is closed and `ctx.Err()` returns `context.DeadlineExceeded` or `context.Canceled`. Any HTTP request, channel operation or sleep that uses the context stops immediately.

**Never store context in a struct.** Pass it as the first function parameter. The Go FAQ and `go vet` enforce this.

### sync.Mutex and sync.RWMutex

```go
type SafeMap struct {
    mu sync.RWMutex
    m  map[string]int
}

func (s *SafeMap) Set(k string, v int) {
    s.mu.Lock()
    defer s.mu.Unlock()
    s.m[k] = v
}

func (s *SafeMap) Get(k string) (int, bool) {
    s.mu.RLock()
    defer s.mu.RUnlock()
    v, ok := s.m[k]
    return v, ok
}
```

`sync.RWMutex` allows multiple concurrent readers or one writer. Use it when reads vastly outnumber writes.

### Key terms

| Term | Definition |
|---|---|
| **context.WithTimeout** | Creates a context cancelled after a duration |
| **context.WithCancel** | Creates a context cancelled when cancel() is called |
| **context.WithCancelCause** | Like WithCancel but records a cause error |
| **ctx.Done()** | A channel closed when the context is done |
| **ctx.Err()** | Returns DeadlineExceeded or Canceled |
| **sync.Mutex** | Mutual exclusion lock; protects shared state |
| **sync.RWMutex** | Read-write lock; multiple concurrent readers, one writer |
| **sync.Once** | Executes a function exactly once regardless of concurrent callers |
| **sync/atomic** | Lock-free integer and pointer operations |
| **rate.Limiter** | Token-bucket rate limiter from golang.org/x/time/rate |

### sync.Once

```go
var once sync.Once
var instance *Singleton

func getInstance() *Singleton {
    once.Do(func() {
        instance = &Singleton{}
    })
    return instance
}
```

Useful for lazy initialisation that must happen exactly once, even with concurrent callers.

### Rate limiting

```go
import "golang.org/x/time/rate"

limiter := rate.NewLimiter(rate.Every(100*time.Millisecond), 5)
// 10 requests/second with burst of 5

for _, url := range urls {
    if err := limiter.Wait(ctx); err != nil {
        return err  // context cancelled
    }
    go check(url)
}
```

### Diagnosing goroutine leaks

**pprof goroutine dump:**
```bash
# In a running service with pprof registered:
curl http://localhost:6060/debug/pprof/goroutine?debug=2 | head -100
```

**In tests:**
```go
before := runtime.NumGoroutine()
// run test
time.Sleep(100 * time.Millisecond)
after := runtime.NumGoroutine()
if after > before+1 {
    t.Errorf("goroutine leak: before=%d after=%d", before, after)
}
```

## 5. Architecture and working principles

### Three bugs from the scenario

1. **Goroutine leak:** Workers send on `results` after the collector returns. Fix: use context cancellation so workers stop when the collector returns.

2. **Missing context on HTTP calls:** `http.DefaultClient.Do(req)` with no context never times out. Fix: `http.NewRequestWithContext(ctx, ...)` with the timeout context.

3. **Racy counter:** A `total` counter incremented by multiple goroutines. Fix: `sync/atomic` or protect with mutex.

## 6. Real-world engineering examples

**Kubernetes controller reconcile:** Every reconcile call receives a context with a deadline. If the reconcile takes too long, the context is cancelled and all dependent API calls fail fast.

**gRPC streaming:** gRPC uses context cancellation to stop long-running streams when the client disconnects. Without propagating the context, server goroutines run until the program exits.

**Brewbase context:** The orders-api's worker polls RabbitMQ for messages. If the RabbitMQ connection drops, the worker's context is cancelled, all in-flight message handlers stop, and the worker reconnects.

## 7. Technical demonstration

### Preventing goroutine leaks with context

```go
func runWorker(ctx context.Context, jobs <-chan Job, results chan<- Result) {
    for {
        select {
        case j, ok := <-jobs:
            if !ok {
                return  // channel closed
            }
            r, err := process(ctx, j)
            if err != nil {
                return
            }
            select {
            case results <- r:
            case <-ctx.Done():
                return  // don't block if nobody is reading results
            }
        case <-ctx.Done():
            return
        }
    }
}
```

The key: when sending on `results`, also select on `ctx.Done()`. If the collector has stopped (ctx cancelled), the worker exits instead of blocking forever.

## 8. Hands-on lab

**Lab: C08-LAB10 — The checker that never finishes**

See `labs/LAB10_The_Checker_That_Never_Finishes/README.md`.

**Goal:** Given a concurrent checker with three bugs (goroutine leak, missing context deadline, racy counter), find and fix all three using goroutine dumps and the race detector.

**Success criteria:**
- Tool finishes within timeout in 20 consecutive runs.
- Goroutine count returns to baseline after each run.
- `-race` is clean.

## 9. Common mistakes and troubleshooting

**`context.WithTimeout` with `defer cancel()` but cancel is called too late**
If you create a context with timeout and defer its cancel at the wrong scope, the timeout is never effective before cancel is called. Place `defer cancel()` immediately after `context.WithTimeout`.

**Storing context in a struct**
`go vet` flags this: `should not store context inside struct`. Pass context as the first parameter of every method that does I/O.

**sync.Mutex copying**
Copying a `sync.Mutex` after first use is a data race. `go vet` detects `copylocks: ... copies lock value`. Always use pointer receivers when a struct contains a mutex.

**rate.Limiter.Wait blocks forever if limit is 0**
A `rate.NewLimiter(0, 0)` allows no events. `Wait` blocks until the context expires. Set a reasonable rate.

## 10. Best practices

1. **Pass context as the first parameter.** `func doWork(ctx context.Context, ...)`. Never store it in a struct.
2. **Always call cancel.** `ctx, cancel := context.WithTimeout(...); defer cancel()`. Not calling cancel leaks the timer.
3. **Use context deadline for all network calls.** `http.NewRequestWithContext(ctx, ...)` — the zero-value `http.Client` with no context never times out.
4. **Protect shared maps with sync.RWMutex.** The race detector will find you if you don't.
5. **Use sync.Once for one-time initialisation.** Safer than a nil check with a mutex.
6. **Monitor goroutine count in long-running tools.** A growing `runtime.NumGoroutine()` over time means a leak.

## 11. Knowledge check

> Answers are in `exercises/L10_answers.md`.

1. What does `context.WithTimeout(parent, 5*time.Second)` return?
   - A) A context that panics after 5 seconds
   - B) A context cancelled after 5 seconds and a cancel function that must be called
   - C) A context that retries failed operations for 5 seconds
   - D) A context valid for 5 minutes

2. What does `ctx.Done()` return?
   - A) A boolean: true when the context has expired
   - B) A channel that is closed when the context is cancelled or times out
   - C) An error value
   - D) The remaining time before the context expires

3. `context.WithCancelCause` was added in Go 1.20. What does it add over `WithCancel`?
   - A) It supports multiple cancel functions
   - B) It records a cause error retrievable with context.Cause(ctx)
   - C) It automatically cancels after a timeout
   - D) It prevents the context from being cancelled by parent cancellation

4. You have a `sync.Mutex` embedded in a struct. A function passes the struct by value. What is the risk?
   - A) No risk — copying a mutex is always safe
   - B) The copy contains a stale lock state; go vet warns about copylocks
   - C) The mutex is shared between original and copy, causing a deadlock
   - D) The copy cannot be unlocked after the original is locked

5. `sync.Once.Do(f)` is called by 10 goroutines simultaneously. How many times does `f` run?
   - A) 10 times, once per goroutine
   - B) 1 time; the other 9 goroutines block until f completes
   - C) 1 time; the other 9 goroutines proceed immediately without waiting
   - D) 0 times if f panics on the first call

6. `rate.NewLimiter(rate.Every(100*time.Millisecond), 5)` creates a limiter that:
   - A) Allows 5 events per 100 milliseconds with no burst
   - B) Allows 10 events per second with a burst of 5
   - C) Blocks all events for 100 milliseconds before allowing 5
   - D) Allows 100 events per millisecond

7. What is the most reliable way to detect a goroutine leak during a test?
   - A) Run the test 1000 times and look for panics
   - B) Count goroutines before and after the operation; a significant increase is a leak
   - C) Use -race to detect goroutines that never exit
   - D) Check the heap profile for increasing allocations

8. A context is passed to `http.NewRequestWithContext(ctx, ...)`. When will the HTTP request stop?
   - A) Never — context cancellation does not affect http.Client
   - B) When ctx.Done() is closed (timeout or explicit cancel)
   - C) Only when the request completes or the server closes the connection
   - D) Only if ctx has a deadline, not a cancel

## 12. Practical assignment

**Task:** Add a `--rate-limit` flag to the concurrent checker that limits outgoing requests to N per second. Use `golang.org/x/time/rate.Limiter`. Write a test that starts 100 checks and verifies that the actual throughput does not exceed the configured rate by more than 10%.

**Acceptance criteria:**
- With `--rate-limit=10`, 100 checks take at least 9 seconds.
- `go test -race ./...` passes.
- Context cancellation stops the limiter's `Wait` call correctly.

## 13. Lesson summary

`context.Context` propagates deadlines and cancellation signals through the call stack. Pass it as the first parameter to every I/O function; never store it in a struct; always call the cancel function. `sync.Mutex` and `sync.RWMutex` protect shared memory; never copy a mutex. `sync.Once` runs a function exactly once across concurrent callers. `sync/atomic` provides lock-free integer operations. `golang.org/x/time/rate.Limiter` rate-limits outgoing requests using a token bucket. Goroutine leaks occur when goroutines block indefinitely on channels or network calls without respecting context cancellation — always select on `ctx.Done()` when sending to channels from workers.

## 14. Further learning

- **Go Blog: Contexts and structs** (go.dev/blog/context-and-structs).
- **Go Blog: Go Concurrency Patterns: Context** (go.dev/blog/context).
- **golang.org/x/time/rate docs** (pkg.go.dev/golang.org/x/time/rate).
- **Go by Example: Context** (gobyexample.com/context).
