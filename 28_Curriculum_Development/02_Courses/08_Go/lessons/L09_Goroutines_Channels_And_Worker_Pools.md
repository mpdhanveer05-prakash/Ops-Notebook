---
id: C08-L09
title: "Goroutines, channels and worker pools"
course: C08
module: C08-M4
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB09
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Checking 500 endpoints sequentially takes 500 × (latency) seconds. Checking them with 20 concurrent workers takes roughly 500/20 × (latency) seconds — a 20x speedup. Go's goroutines make this safe, cheap and readable. This lesson builds the concurrent checker pattern used in every infrastructure tool: a bounded worker pool that fans out jobs, collects results and errors, and never starts more than N concurrent operations regardless of how many jobs there are.

## 2. Prerequisites

- C08-L08 (JSON/YAML, the health-check module structure).
- An intuition for why sequential polling is slow.

## 3. Learning objectives

1. Start goroutines and wait for them correctly with `sync.WaitGroup` and `errgroup`.
2. Use buffered and unbuffered channels, `select` and channel closing to coordinate work.
3. Implement a bounded worker pool with fan-out and fan-in that collects results and errors.
4. Explain the Go scheduler at a level sufficient to reason about GOMAXPROCS and blocking calls.

## 4. Conceptual explanation

### Goroutines

A goroutine is a lightweight, cooperatively scheduled function call managed by the Go runtime. Starting one costs about 2–8 KB of stack (not a full OS thread):

```go
go func() {
    doWork()
}()
```

The `go` keyword starts the goroutine immediately. The calling goroutine continues. The two run concurrently.

### sync.WaitGroup and errgroup

**WaitGroup** waits for a set of goroutines to finish:
```go
var wg sync.WaitGroup
for _, url := range urls {
    wg.Add(1)
    go func(u string) {
        defer wg.Done()
        check(u)
    }(url)
}
wg.Wait()
```

Go 1.25 added `wg.Go(func())` which combines `Add(1)` + goroutine start + `Done` in one call.

**errgroup** (golang.org/x/sync/errgroup) collects the first non-nil error from a group of goroutines:
```go
g, ctx := errgroup.WithContext(context.Background())
g.SetLimit(20)  // at most 20 goroutines at once
for _, url := range urls {
    url := url  // Go < 1.22: capture loop variable
    g.Go(func() error {
        return check(ctx, url)
    })
}
if err := g.Wait(); err != nil {
    return err
}
```

`SetLimit(N)` bounds the pool — no more than N goroutines run concurrently.

### Key terms

| Term | Definition |
|---|---|
| **goroutine** | A lightweight Go-managed concurrent function |
| **channel** | A typed conduit for passing values between goroutines |
| **buffered channel** | A channel with capacity; sends do not block until full |
| **unbuffered channel** | A channel with zero capacity; sender blocks until receiver is ready |
| **select** | Waits on multiple channel operations; takes the first one ready |
| **fan-out** | Distributing work from one source to many workers |
| **fan-in** | Collecting results from many workers into one stream |
| **GOMAXPROCS** | Number of OS threads running goroutines; defaults to CPU count |
| **errgroup** | golang.org/x/sync helper for goroutine groups with error collection |

### Channels

```go
ch := make(chan string)       // unbuffered
ch := make(chan string, 100)  // buffered, capacity 100

ch <- "value"    // send (blocks if full or no receiver)
v := <-ch        // receive (blocks if empty or no sender)
v, ok := <-ch   // ok=false when channel is closed and empty
close(ch)        // closes; subsequent receives drain the buffer then return zero, ok=false
```

**Who closes the channel:** Only the sender should close a channel. Receiving from a closed channel is safe; sending to a closed channel panics.

### select

```go
select {
case v := <-results:
    process(v)
case err := <-errors:
    log.Println(err)
case <-ctx.Done():
    return ctx.Err()
}
```

`select` picks the first ready case non-deterministically if multiple are ready.

### The M:N scheduler

Go's runtime schedules M goroutines onto N OS threads (M:N scheduling). `GOMAXPROCS` controls N (default: number of logical CPUs, container-aware since Go 1.25). A goroutine that makes a blocking syscall (file I/O, network) releases its OS thread so other goroutines can run. This is why Go handles thousands of concurrent HTTP requests with a small thread pool.

## 5. Architecture and working principles

```mermaid
%% C08-D03 Bounded worker pool (jobs, workers, results, errors)
%% Used in: C08-L09. Alt text: A flow diagram showing a job generator sending to a buffered jobs channel, N worker goroutines reading from jobs and writing to results and errors channels, and a collector draining both channels into a final results slice.
flowchart LR
    gen["Job generator\n(range targets)"]
    jobs["jobs\nchan Target\n(buffered)"]
    w1["Worker 1"]
    w2["Worker 2"]
    w3["Worker N"]
    results["results\nchan Result\n(buffered)"]
    errors["errors\nchan error\n(buffered)"]
    col["Collector\n(range results, errors)"]

    gen -->|send| jobs
    jobs -->|receive| w1
    jobs -->|receive| w2
    jobs -->|receive| w3
    w1 -->|send| results
    w1 -->|send on error| errors
    w2 -->|send| results
    w3 -->|send| results
    results -->|drain| col
    errors -->|drain| col

    style jobs fill:#2a9d8f,color:#fff
    style results fill:#264653,color:#fff
    style errors fill:#e76f51,color:#fff
```

*Figure 1: Bounded worker pool. The job generator sends targets to a buffered jobs channel. N worker goroutines read from jobs concurrently, sending results to the results channel and errors to the errors channel. A collector drains both. Closing the jobs channel signals workers to stop; workers decrement a WaitGroup; main closes results/errors after WaitGroup.Wait().*

**Numbered flow:**
1. Main sends all targets to the `jobs` channel (buffered so the generator does not block waiting for workers).
2. `N` workers start and loop: read from `jobs`, call `check`, send to `results` or `errors`.
3. When `jobs` is closed and drained, workers exit their loop and call `wg.Done()`.
4. After `wg.Wait()`, main closes `results` and `errors`.
5. The collector ranges over `results` and `errors` to build the final report.

## 6. Real-world engineering examples

**Kubernetes node exporter:** Scrapes metrics from dozens of subsystems concurrently using goroutines. Each collector runs in its own goroutine; results are collected into a channel and sent to Prometheus.

**Terraform provider:** Calls multiple cloud APIs in parallel to plan changes. Uses `errgroup.WithContext` so that if any API call fails, the context is cancelled and in-flight calls stop.

**Brewbase context:** The `brewctl-go health` command checks orders-api, inventory-api, worker, Valkey and PostgreSQL. With a bounded pool of 5 workers, all five checks happen concurrently and the tool reports in under 2 seconds instead of up to 10.

## 7. Technical demonstration

### Bounded worker pool

```go
func runChecks(ctx context.Context, targets []Target, limit int) ([]Result, []error) {
    jobs    := make(chan Target, len(targets))
    results := make(chan Result, len(targets))
    errs    := make(chan error,  len(targets))

    var wg sync.WaitGroup
    for i := 0; i < limit; i++ {
        wg.Add(1)
        go func() {
            defer wg.Done()
            for t := range jobs {
                result, err := checkTarget(ctx, t)
                if err != nil {
                    errs <- err
                } else {
                    results <- result
                }
            }
        }()
    }

    for _, t := range targets {
        jobs <- t
    }
    close(jobs)

    wg.Wait()
    close(results)
    close(errs)

    var rs []Result
    for r := range results {
        rs = append(rs, r)
    }
    var es []error
    for e := range errs {
        es = append(es, e)
    }
    return rs, es
}
```

### errgroup alternative (simpler)

```go
g, ctx := errgroup.WithContext(ctx)
g.SetLimit(limit)
var mu sync.Mutex
var results []Result

for _, t := range targets {
    t := t
    g.Go(func() error {
        r, err := checkTarget(ctx, t)
        if err != nil {
            return err
        }
        mu.Lock()
        results = append(results, r)
        mu.Unlock()
        return nil
    })
}
err := g.Wait()
```

## 8. Hands-on lab

**Lab: C08-LAB09 — Concurrent checker for 500 endpoints**

See `labs/LAB09_Concurrent_Checker_For_500_Endpoints/README.md`.

**Goal:** Extend the health-check engine to check 500 targets on a provided mock with a configurable concurrency limit. Wall time must be under target; the mock's counter must never exceed the limit; every failure must appear in the report.

**Success criteria:**
- Wall time for 500 checks with limit=20 is under 30 seconds (mock latency: 100ms).
- The mock's concurrent-request counter never exceeds the configured limit.
- All 500 results (pass or fail) appear in the final report.

## 9. Common mistakes and troubleshooting

**Goroutine leak: goroutines blocked on a channel nobody reads**
If the collector stops early (e.g., returns on first error) but workers keep sending to `results`, the workers block forever. Always drain channels or cancel the context.

**Closing a channel from multiple goroutines panics**
Only one goroutine should close a channel. Use a sync.Once or close after wg.Wait() in the main goroutine.

**Loop variable capture (Go < 1.22)**
```go
for _, url := range urls {
    go func() { check(url) }()  // BUG: url is shared across iterations
}
// Fix:
for _, url := range urls {
    url := url  // shadow with a local copy
    go func() { check(url) }()
}
```
In Go 1.22+, loop variables are per-iteration and this bug no longer exists.

**Buffered channel too small causes deadlock**
If the jobs channel is unbuffered and the collector is not running, `jobs <- t` blocks forever. Use a buffer at least as large as the number of jobs, or send in a goroutine.

**GOMAXPROCS=1 with blocking I/O**
Network calls park the goroutine and release the OS thread, so GOMAXPROCS=1 still runs many concurrent network checks efficiently. The scheduler handles this correctly.

## 10. Best practices

1. **Use errgroup for simple concurrent work.** `g.SetLimit(N)` bounds the pool without manual channel management.
2. **Close channels from the sender side.** The goroutine that exhausts the input closes the channel; workers range over it and exit naturally.
3. **Always drain output channels before collecting results.** If the channel is not drained, workers block and leak.
4. **Shadow loop variables in Go < 1.22.** `url := url` before the goroutine start. In Go 1.22+ this is unnecessary.
5. **Use context cancellation to stop workers on failure.** `errgroup.WithContext` returns a context cancelled on first error; workers check `ctx.Done()` to stop early.
6. **Size buffered channels for the total job count.** This lets the generator fill the channel without blocking, decoupling it from worker speed.

## 11. Knowledge check

> Answers are in `exercises/L09_answers.md`.

1. What is the default value of `GOMAXPROCS` in a Go program?
   - A) 1
   - B) 4
   - C) The number of logical CPUs (container-aware since Go 1.25)
   - D) The number of goroutines

2. An unbuffered channel `ch := make(chan int)`. What happens when you write `ch <- 42` with no goroutine waiting to receive?
   - A) The value is discarded
   - B) A panic occurs
   - C) The send blocks until a receiver is ready
   - D) The send succeeds immediately and 42 is buffered

3. `errgroup.SetLimit(20)` means:
   - A) At most 20 errors are collected before the group fails
   - B) At most 20 goroutines in the group run concurrently
   - C) The group times out after 20 seconds
   - D) At most 20 jobs are queued in the group

4. Which statement about closing a channel is correct?
   - A) Either sender or receiver can close the channel
   - B) Sending to a closed channel is safe; it blocks until reopened
   - C) Only the sender should close a channel; sending to a closed channel panics
   - D) A closed channel must be set to nil before it can be garbage collected

5. You have a `select` with two ready cases. Which case runs?
   - A) The first case in source order
   - B) The last case
   - C) One is chosen at random
   - D) Both run sequentially

6. A goroutine is blocked on a network read. What happens to its OS thread?
   - A) The OS thread is blocked too; other goroutines wait
   - B) The goroutine parks and releases the OS thread for other goroutines
   - C) The goroutine is killed and restarted
   - D) A new OS thread is created for the blocked goroutine

7. After `close(ch)`, ranging over `ch` with `for v := range ch`:
   - A) Panics immediately
   - B) Returns the zero value forever
   - C) Drains remaining values, then exits the loop
   - D) Blocks forever after the channel is drained

8. `sync.WaitGroup.Add(1)` must be called:
   - A) Inside the goroutine, before the work starts
   - B) Before the goroutine is started, in the launching goroutine
   - C) After `wg.Wait()` returns
   - D) In a defer statement inside the goroutine

## 12. Practical assignment

**Task:** Implement `runAll(ctx, targets []Target, limit int) ([]Result, []error)` using `errgroup.WithContext` and `errgroup.SetLimit`. The function must respect the context, honour the concurrency limit, and return all results and all errors (not just the first error). Write a test that verifies the concurrency limit is never exceeded using an atomic counter.

**Acceptance criteria:**
- Concurrency counter never exceeds `limit` during the test.
- All results (pass and fail) are returned.
- Context cancellation stops in-flight work.
- `go test -race ./...` passes.

## 13. Lesson summary

Goroutines are lightweight Go-managed concurrent functions. `sync.WaitGroup` and `errgroup` wait for groups of goroutines to finish. Channels pass values between goroutines; buffered channels decouple senders from receivers; select waits on multiple channels. The bounded worker pool pattern — a jobs channel, N workers, results and errors channels — is the go-to for concurrent infrastructure tools. The M:N scheduler maps goroutines onto OS threads; blocking network calls park the goroutine and release the thread so GOMAXPROCS=1 still supports thousands of concurrent connections. Loop variable capture is a classic bug in Go < 1.22; shadow with `url := url`.

## 14. Further learning

- **Go Blog: Concurrency is not Parallelism** (go.dev/blog/waza-talk).
- **Go by Example: Goroutines** (gobyexample.com/goroutines).
- **errgroup package docs** (pkg.go.dev/golang.org/x/sync/errgroup).
- **Go Blog: Share Memory By Communicating** (go.dev/blog/codelab-share).
