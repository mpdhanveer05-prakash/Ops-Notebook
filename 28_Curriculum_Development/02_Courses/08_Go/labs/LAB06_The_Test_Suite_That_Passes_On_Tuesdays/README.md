# LAB06: The Test Suite That Passes on Tuesdays

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L06  
**Time budget:** 90 minutes  
**Tier:** local  
**Prerequisites:** C08-L06 read; Go installed

## Goal

A provided Go package has three intermittent failures. Find and fix all three: map iteration order dependency, wall-clock dependency and a data race.

## Setup

The broken package is provided as a code listing in this lab. Create it manually:

```bash
mkdir ~/flaky && cd ~/flaky
go mod init github.com/example/flaky
```

Create `flaky.go`:

```go
package flaky

import (
    "fmt"
    "strings"
    "sync"
    "time"
)

// SummariseCounts returns a sorted summary string for a map of counts.
// BUG: iterates the map directly — output order is non-deterministic.
func SummariseCounts(counts map[string]int) string {
    var parts []string
    for k, v := range counts {
        parts = append(parts, fmt.Sprintf("%s=%d", k, v))
    }
    return strings.Join(parts, ",")
}

// RecentEvent returns true if the given time is within the last second.
// BUG: on slow machines this returns false when time.Since exceeds 1s.
func RecentEvent(t time.Time) bool {
    return time.Since(t) < time.Second
}

// Counter is a concurrent counter.
// BUG: has a data race — not protected by a mutex or atomic.
type Counter struct {
    mu    sync.Mutex
    value int
}

func (c *Counter) Inc() {
    // BUG: missing c.mu.Lock() / c.mu.Unlock()
    c.value++
}

func (c *Counter) Value() int {
    return c.value
}
```

Create `flaky_test.go`:

```go
package flaky

import (
    "fmt"
    "sync"
    "testing"
    "time"
)

func TestSummariseCounts(t *testing.T) {
    counts := map[string]int{"api": 1, "db": 2, "cache": 3}
    got := SummariseCounts(counts)
    // BUG: depends on map order
    want := "api=1,cache=3,db=2"
    if got != want {
        t.Errorf("got %q want %q", got, want)
    }
}

func TestRecentEvent(t *testing.T) {
    when := time.Now()
    // BUG: if the system is slow, time.Since(when) may exceed 1s
    if !RecentEvent(when) {
        t.Error("expected recent event to be recent")
    }
}

func TestCounterConcurrent(t *testing.T) {
    c := &Counter{}
    var wg sync.WaitGroup
    for i := 0; i < 1000; i++ {
        wg.Add(1)
        go func() { defer wg.Done(); c.Inc() }()
    }
    wg.Wait()
    if got := c.Value(); got != 1000 {
        t.Errorf("want 1000, got %d", got)
    }
}

func TestSummariseSorted(t *testing.T) {
    // This test is here to pass — it already uses sorted keys
    counts := map[string]int{"a": 1}
    got := SummariseCounts(counts)
    want := fmt.Sprintf("a=%d", counts["a"])
    if got != want {
        t.Errorf("got %q want %q", got, want)
    }
}
```

## Steps

### Step 1 — Reproduce the failures

```bash
go test -count=20 -shuffle=on ./...
```

Run several times. You should see intermittent failures. Note which tests fail.

### Step 2 — Find and fix map iteration order

Look at `TestSummariseCounts`. Run:
```bash
go test -run=TestSummariseCounts -count=20 -v ./...
```

Fix `SummariseCounts` to sort keys before building the string.

### Step 3 — Find and fix the wall-clock dependency

Look at `TestRecentEvent`. On a loaded machine, `time.Since` can exceed 1 second between the timestamp and the check. The real fix is to inject a clock or make the test tolerant of small delays. For this lab: increase the tolerance to 10 seconds, or rewrite `RecentEvent` to accept a duration parameter.

### Step 4 — Find and fix the data race

```bash
go test -race ./...
```

The race detector will flag `Counter.Inc`. Fix by adding mutex calls:
```go
func (c *Counter) Inc() {
    c.mu.Lock()
    defer c.mu.Unlock()
    c.value++
}

func (c *Counter) Value() int {
    c.mu.Lock()
    defer c.mu.Unlock()
    return c.value
}
```

### Step 5 — Add a fuzz test

```go
func FuzzSummariseCounts(f *testing.F) {
    f.Add("api", 1)
    f.Fuzz(func(t *testing.T, key string, val int) {
        counts := map[string]int{key: val}
        result := SummariseCounts(counts)
        if result == "" && key != "" {
            t.Errorf("expected non-empty result for key %q", key)
        }
    })
}
```

```bash
go test -fuzz=FuzzSummariseCounts -fuzztime=60s ./...
```

### Step 6 — Confirm all fixes

```bash
go test -race -count=50 -shuffle=on ./...
```

Must pass consistently.

## Acceptance criteria

- [ ] `go test -race -count=50 -shuffle=on ./...` passes
- [ ] All three bugs found and described (map order, clock, race)
- [ ] Fuzz test runs 60 seconds without findings
- [ ] `go vet ./...` clean

## Troubleshooting

| Symptom | Fix |
|---|---|
| Race only reproducible on multicore | Use `-cpu=4` to increase parallelism |
| Fuzz test panics immediately | Check for nil pointer dereference in SummariseCounts on empty key |
| Test still fails after mutex fix | Ensure both Inc() and Value() hold the lock |
