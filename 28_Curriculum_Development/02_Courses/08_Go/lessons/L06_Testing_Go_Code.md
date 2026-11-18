---
id: C08-L06
title: "Testing Go code"
course: C08
module: C08-M2
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB06
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Your CI pipeline runs tests at midnight. They pass. The same tests run Tuesday morning and three of them fail. You run them again — they pass. This is the kind of intermittent failure that breaks team trust in CI and wastes hours of debugging. It is almost always caused by one of three problems: a test that depends on map iteration order, a test that depends on the wall clock, or a data race. This lesson equips you to find and fix all three, plus teaches the Go testing idioms needed for professional-grade test suites: table-driven tests, HTTP handler testing without a real server, benchmarks and fuzzing.

## 2. Prerequisites

- C08-L05 (packages, the health-check engine structure).
- Some exposure to unit testing in any language (pytest, JUnit, Jest).

## 3. Learning objectives

1. Write table-driven tests with subtests and helpers.
2. Test HTTP clients and handlers with `net/http/httptest` instead of real servers.
3. Find data races with `go test -race` and fix them.
4. Write benchmarks and a fuzz test for a parser and interpret their output.

## 4. Conceptual explanation

### The testing package

Go's testing package is in the standard library — no third-party framework needed. A test file ends in `_test.go` and is compiled only during `go test`. Test functions take `*testing.T`:

```go
func TestAdd(t *testing.T) {
    got := add(2, 3)
    if got != 5 {
        t.Errorf("add(2,3) = %d, want 5", got)
    }
}
```

`t.Errorf` marks the test as failed but continues. `t.Fatalf` marks it failed and stops immediately — use Fatalf when subsequent steps would panic if the first assertion fails.

### Table-driven tests

The Go idiom for testing many cases is a slice of test cases, iterated with `t.Run`:

```go
func TestCheckDisk(t *testing.T) {
    cases := []struct {
        name  string
        pct   int
        warn  int
        crit  int
        want  int
    }{
        {"ok",       70, 80, 90, 0},
        {"warning",  85, 80, 90, 1},
        {"critical", 95, 80, 90, 2},
    }
    for _, tc := range cases {
        t.Run(tc.name, func(t *testing.T) {
            got := exitCode(tc.pct, tc.warn, tc.crit)
            if got != tc.want {
                t.Errorf("pct=%d want %d got %d", tc.pct, tc.want, got)
            }
        })
    }
}
```

Each `t.Run` subtest has its own name in the output (`TestCheckDisk/ok`, `TestCheckDisk/warning`). Failed subtests can be re-run with `-run TestCheckDisk/warning`.

### Key terms

| Term | Definition |
|---|---|
| **t.Helper()** | Marks a function as a test helper; failures point to the caller, not the helper |
| **t.Cleanup** | Registers a cleanup function that runs after the test, even on failure |
| **t.TempDir** | Creates a temp directory cleaned up after the test |
| **httptest.NewServer** | Starts an HTTP server on a random port; closed with server.Close() |
| **httptest.NewRecorder** | Records an HTTP handler's response without a real network connection |
| **golden file** | A file in testdata/ containing expected output; updated with -update flag |
| **race detector** | Compile and run with `-race` to detect concurrent reads/writes to shared memory |
| **benchmark** | A function starting with Bench that measures execution time and allocations |
| **fuzz test** | A function starting with Fuzz that generates random inputs to find panics or errors |

### httptest for HTTP testing

Testing an HTTP handler without binding to a real port:

```go
func TestHealthHandler(t *testing.T) {
    req := httptest.NewRequest("GET", "/healthz", nil)
    w := httptest.NewRecorder()
    healthHandler(w, req)
    if w.Code != http.StatusOK {
        t.Errorf("want 200, got %d", w.Code)
    }
}
```

Testing an HTTP client against a controlled server:

```go
func TestFetchOrders(t *testing.T) {
    srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        w.Write([]byte(`[{"id":1}]`))
    }))
    defer srv.Close()
    orders, err := fetchOrders(srv.URL)
    if err != nil {
        t.Fatal(err)
    }
    if len(orders) != 1 {
        t.Errorf("want 1 order, got %d", len(orders))
    }
}
```

### The race detector

```bash
go test -race ./...
```

The race detector instruments every memory access at compile time. If two goroutines access the same memory and at least one write is not protected by a mutex, it reports:

```
WARNING: DATA RACE
Write at 0x00c000018048 by goroutine 7:
  main.increment(...)
Read at 0x00c000018048 by goroutine 8:
  main.increment(...)
```

Always run with `-race` in CI. The overhead is 2–20x slower at runtime but the binary is correct.

### Benchmarks

A benchmark function starts with `Bench` and takes `*testing.B`:

```go
func BenchmarkCheckDisk(b *testing.B) {
    for b.Loop() {  // Go 1.24+ idiom; avoids b.N countdown
        checkDisk("/", 80, 90)
    }
}
```

Run with:
```bash
go test -bench=. -benchmem ./...
```

Output:
```
BenchmarkCheckDisk-8   1,234,567   970 ns/op   0 B/op   0 allocs/op
```

Compare two implementations with `benchstat` (golang.org/x/perf/cmd/benchstat):
```bash
go test -bench=. -count=10 ./... > old.txt
# make change
go test -bench=. -count=10 ./... > new.txt
benchstat old.txt new.txt
```

### Fuzz testing

A fuzz test generates random inputs to find crashes or panics:

```go
func FuzzParseTarget(f *testing.F) {
    f.Add("http://localhost:8080/healthz")  // seed corpus
    f.Fuzz(func(t *testing.T, s string) {
        // should not panic on any input
        _, _ = parseTarget(s)
    })
}
```

Run for a time limit:
```bash
go test -fuzz=FuzzParseTarget -fuzztime=60s ./...
```

Failing inputs are saved to `testdata/fuzz/FuzzParseTarget/` and re-run on every subsequent `go test` to prevent regressions.

## 5. Architecture and working principles

### The three failure modes in the lab

1. **Map iteration order:** A test sorts the output of a function that internally iterates a map. The iteration order is random, so the test passes sometimes and fails other times. Fix: sort the slice before comparing, or use a map-independent algorithm.

2. **Wall clock dependency:** A test checks that an event happened "within the last second" using `time.Since`. On a slow CI machine the check takes 1.1 seconds and fails. Fix: inject a clock interface and use a fake clock in tests.

3. **Data race:** A shared counter is incremented by goroutines without a mutex. The race detector finds it. Fix: use `sync/atomic` or `sync.Mutex`.

## 6. Real-world engineering examples

**Kubernetes controller tests:** Use `httptest.NewServer` to simulate the Kubernetes API server, returning fixture JSON. No real cluster needed.

**Prometheus exporter tests:** Collect metrics into an in-memory registry (`prometheus.NewRegistry()`), push test data, then call the registry's `Gather()` to assert on metric values. No real Prometheus server needed.

**Brewbase context:** The orders-api's integration tests spin up a `httptest.NewServer` returning fixture orders JSON. The test asserts that the CLI's `orders list` subcommand parses and displays them correctly, without hitting a real API.

## 7. Technical demonstration

### Fixing a flaky test

Flaky test (map iteration order):
```go
func TestSummary(t *testing.T) {
    checks := map[string]bool{"api": true, "db": false, "cache": true}
    // BAD: iteration order is random
    var sb strings.Builder
    for k, v := range checks {
        fmt.Fprintf(&sb, "%s: %v\n", k, v)
    }
    want := "api: true\ncache: true\ndb: false\n"
    if sb.String() != want {
        t.Errorf(...)
    }
}
```

Fix: sort keys before iterating:
```go
keys := make([]string, 0, len(checks))
for k := range checks {
    keys = append(keys, k)
}
sort.Strings(keys)
for _, k := range keys {
    fmt.Fprintf(&sb, "%s: %v\n", k, checks[k])
}
```

### Finding and fixing a data race

Race condition:
```go
var count int
var wg sync.WaitGroup
for i := 0; i < 100; i++ {
    wg.Add(1)
    go func() { defer wg.Done(); count++ }()
}
wg.Wait()
```

Run `go test -race` to see the race report. Fix with atomic:
```go
var count int64
go func() { defer wg.Done(); atomic.AddInt64(&count, 1) }()
```

## 8. Hands-on lab

**Lab: C08-LAB06 — The test suite that passes on Tuesdays**

See `labs/LAB06_The_Test_Suite_That_Passes_On_Tuesdays/README.md`.

**Goal:** Given a provided package with three intermittent failures (map order, clock, race), find and fix all three. Add a fuzz test for a parser.

**Success criteria:**
- `go test -race -count=50 -shuffle=on ./...` passes consistently.
- A fuzz test runs for 60 seconds without findings.

## 9. Common mistakes and troubleshooting

**`t.Fatal` inside a goroutine panics**
You cannot call `t.Fatal` or `t.Error` from a goroutine that is not the test goroutine — it panics. Collect errors and report at the end, or use `t.Cleanup` to check errors after the goroutine finishes.

**Benchmark measures nothing because b.N is 0**
You forgot to call `b.ResetTimer()` after setup, or you wrote `for i := 0; i < b.N; i++` but the loop is empty. Use the `b.Loop()` idiom (Go 1.24+) which handles this correctly.

**Race detector reports false positives from third-party code**
Rare, but possible with C extensions (cgo). Check the race report's goroutine stacks carefully.

**Fuzz corpus not picked up**
Fuzz corpus files must be in `testdata/fuzz/FuzzFunctionName/`. Each file is a Go corpus file (not raw JSON). The `go test` runner creates these automatically; do not create them manually unless you know the format.

**Test isolation: global state**
Tests that modify package-level variables or global state may interfere with each other. Use `t.Cleanup` to restore state, or refactor to pass dependencies explicitly.

## 10. Best practices

1. **Use t.Run for table-driven tests.** Each subtest is independently runnable and re-runnable with `-run`.
2. **Use t.Helper() in assert helpers.** Without it, failure lines point to the helper instead of the caller.
3. **Always run `-race` in CI.** Some races show up only under load; the race detector catches them in unit tests.
4. **Use `-shuffle=on` and `-count=N` in CI.** This randomises test order and finds order-dependent tests.
5. **Keep tests fast.** Tests over 10 seconds slow the feedback loop. Use `httptest`, fakes and short timeouts.
6. **Store fuzz findings in testdata/.** They become regression tests automatically.

## 11. Knowledge check

> Answers are in `exercises/L06_answers.md`.

1. What is the purpose of `t.Helper()` in a test helper function?
   - A) It prevents the helper from running in parallel
   - B) It marks the function so that failure messages point to the caller, not the helper
   - C) It makes the helper run before all other tests
   - D) It enables the race detector for that function

2. `httptest.NewRecorder()` is used to:
   - A) Record all HTTP requests made by the test for later replay
   - B) Capture the response written by an HTTP handler without making a real network connection
   - C) Start a real HTTP server that records all requests to a log file
   - D) Mock the HTTP client's transport layer

3. `go test -race ./...` runs tests with which additional behaviour?
   - A) Runs tests in a randomised order
   - B) Instruments memory accesses and reports concurrent reads/writes without synchronisation
   - C) Runs each test 100 times to find non-deterministic failures
   - D) Builds the binary without optimisations

4. A benchmark result shows `2,000 ns/op  512 B/op  3 allocs/op`. What does `3 allocs/op` mean?
   - A) The benchmark allocated 3 bytes per operation
   - B) The benchmark made 3 heap allocations per loop iteration
   - C) The benchmark ran 3 goroutines per operation
   - D) 3 objects were garbage collected per operation

5. You run `go test -shuffle=on -count=50 ./...` and a test fails sometimes. What is the most likely cause?
   - A) The race detector found a data race
   - B) The test has a dependency on global state or the order of test execution
   - C) The Go runtime has a bug
   - D) The test timeout is too short

6. Where does `go test` save corpus files from fuzz test failures?
   - A) /tmp/fuzz/
   - B) testdata/fuzz/FuzzFunctionName/
   - C) The user's home directory
   - D) A file named after the fuzz test in the package directory

7. Which statement about `t.Fatalf` versus `t.Errorf` is correct?
   - A) t.Fatalf logs the message; t.Errorf stops the test immediately
   - B) t.Errorf marks the test failed and continues; t.Fatalf marks it failed and stops immediately
   - C) They are identical; the difference is only stylistic
   - D) t.Fatalf can only be called in a subtest created with t.Run

8. The race detector finds a concurrent write to a map. Which fix is correct?
   - A) Replace the map with a slice
   - B) Protect all reads and writes to the map with a sync.RWMutex
   - C) Add `//go:norace` to the function
   - D) Use a different map type from the sync package

## 12. Practical assignment

**Task:** Write a test for the `checkDisk` function that covers OK, warning and critical cases using a table-driven approach. Write a benchmark for `checkDisk`. Run `go test -race -count=10 -shuffle=on ./...` and confirm it passes consistently.

**Acceptance criteria:**
- Table-driven test with at least three cases.
- Benchmark runs and reports `ns/op`.
- `go test -race -count=10 -shuffle=on ./...` passes 10 consecutive times.

## 13. Lesson summary

Go's testing package is in the standard library. Table-driven tests with `t.Run` provide named, independently runnable subtests. `httptest.NewRecorder` and `httptest.NewServer` test HTTP handlers and clients without real network connections. The race detector (`-race`) instruments every memory access and reports concurrent unsynchronised accesses — always run it in CI. `-shuffle=on` randomises test order to surface order-dependent tests. `-count=N` runs each test N times. Benchmarks measure execution time and allocations; compare them with `benchstat`. Fuzz tests generate random inputs; failing inputs become permanent regression tests.

## 14. Further learning

- **Go Blog: Table Driven Tests** (go.dev/wiki/TableDrivenTests).
- **Go Blog: Fuzzing** (go.dev/doc/fuzz).
- **net/http/httptest package docs** (pkg.go.dev/net/http/httptest).
- **benchstat** (pkg.go.dev/golang.org/x/perf/cmd/benchstat).
