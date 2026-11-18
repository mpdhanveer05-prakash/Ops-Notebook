# LAB03: A Pluggable Health-Check Engine

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L03  
**Time budget:** 60 minutes  
**Tier:** local  
**Prerequisites:** C08-L03 read; Go 1.21+ installed

## Goal

Build a health-check engine that lets you add new check types without modifying the runner. Implement three checkers (`HTTPChecker`, `TCPChecker`, `FileAgeChecker`) and a `FakeChecker` for unit tests, all satisfying a single `Checker` interface.

## Steps

### Step 1 — Set up the module

```bash
mkdir ~/healthcheck && cd ~/healthcheck
go mod init github.com/example/healthcheck
```

### Step 2 — Define the Checker interface

Create `checker.go`:

```go
package main

import "context"

type Checker interface {
    Check(ctx context.Context) (string, error)
}
```

### Step 3 — Implement HTTPChecker

Add `http_checker.go` with an `HTTPChecker` struct that sends a GET request and returns an error for HTTP 4xx/5xx:

```go
type HTTPChecker struct {
    Name string
    URL  string
}

func (h HTTPChecker) Check(ctx context.Context) (string, error) { ... }
```

### Step 4 — Implement TCPChecker

Add `tcp_checker.go` with a `TCPChecker` that uses `net.Dialer.DialContext` to verify a TCP port is open:

```go
type TCPChecker struct {
    Name string
    Addr string // "host:port"
}

func (t TCPChecker) Check(ctx context.Context) (string, error) { ... }
```

### Step 5 — Implement FileAgeChecker

Add `fileage_checker.go` checking that a file was modified within `MaxAge`:

```go
type FileAgeChecker struct {
    Name   string
    Path   string
    MaxAge time.Duration
}
```

### Step 6 — Implement FakeChecker for tests

Add `fake_checker.go` with a `FakeChecker` that returns pre-configured results:

```go
type FakeChecker struct {
    Result string
    Err    error
}

func (f FakeChecker) Check(ctx context.Context) (string, error) {
    return f.Result, f.Err
}
```

### Step 7 — Implement Runner

Add `runner.go`:

```go
type Runner struct {
    Checkers []Checker
    Timeout  time.Duration
}

func (r Runner) RunAll() {
    ctx, cancel := context.WithTimeout(context.Background(), r.Timeout)
    defer cancel()
    for _, c := range r.Checkers {
        msg, err := c.Check(ctx)
        if err != nil {
            fmt.Printf("FAIL  %s: %v\n", msg, err)
        } else {
            fmt.Printf("OK    %s\n", msg)
        }
    }
}
```

### Step 8 — Wire up main

Create `main.go` that registers checkers and calls `r.RunAll()`.

### Step 9 — Write tests using FakeChecker

Create `runner_test.go`:

```go
func TestRunnerAllOK(t *testing.T) {
    r := Runner{
        Timeout: time.Second,
        Checkers: []Checker{
            FakeChecker{Result: "svc1 OK"},
            FakeChecker{Result: "svc2 OK"},
        },
    }
    r.RunAll() // should print two OK lines; no panic
}
```

### Step 10 — Verify quality gates

```bash
go test ./...
go vet ./...
gofmt -l ./...
```

All must produce no errors.

## Acceptance criteria

- [ ] `Checker` interface has exactly one method: `Check(ctx context.Context) (string, error)`
- [ ] `HTTPChecker`, `TCPChecker` and `FileAgeChecker` each satisfy `Checker`
- [ ] `Runner.RunAll()` iterates `[]Checker` without importing any concrete checker type
- [ ] `FakeChecker` satisfies `Checker` and is used in at least one test
- [ ] `go test ./...` passes
- [ ] `go vet ./...` clean
- [ ] `gofmt -l ./...` clean
- [ ] Adding a fourth checker requires no changes to `runner.go`

## Troubleshooting

| Symptom | Fix |
|---|---|
| "does not implement Checker (Check method has pointer receiver)" | Use `&HTTPChecker{...}` or change to a value receiver |
| HTTP check times out in CI | Wrap request with `http.NewRequestWithContext(ctx, ...)` |
| `context.WithTimeout` leaks goroutines | Always `defer cancel()` immediately after creating the context |
| `os.Stat` fails on Windows paths | Use forward slashes or `filepath.FromSlash` |
