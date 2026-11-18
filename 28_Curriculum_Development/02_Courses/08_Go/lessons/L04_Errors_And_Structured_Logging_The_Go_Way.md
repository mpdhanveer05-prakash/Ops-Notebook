---
id: C08-L04
title: "Errors and structured logging the Go way"
course: C08
module: C08-M1
type: hands-on
level: beginner
duration: 120
lab_id: C08-LAB04
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

A common on-call nightmare: a monitoring alert fires at 3 AM, you open the logs, and they say `check failed: connection error`. Which check? Which host? Which port? Was it a timeout or a refused connection? Should the tool retry or escalate? Go's error handling and structured logging are designed to answer all those questions — if you use them correctly.

This lesson covers Go's error-as-value philosophy, the idiomatic way to wrap and inspect errors, when to panic and when not to, and how to emit machine-parseable logs using the standard `log/slog` package. By the end you will add typed errors and JSON-structured logs to the health-check engine from L03, so an automated remediation script can parse the log stream and decide whether to retry, page or escalate.

## 2. Prerequisites

- C08-L03 (structs, methods, interfaces).
- Familiarity with exceptions from Python (the contrast with Go's error values is explicit in this lesson).

## 3. Learning objectives

1. Return, wrap and inspect errors with `fmt.Errorf %w`, `errors.Is` and `errors.As`.
2. Design sentinel errors and custom error types that callers can act on programmatically.
3. Explain when `panic` and `recover` are appropriate in tools and services (rarely).
4. Emit structured logs with `log/slog` at the right levels with useful attributes.

## 4. Conceptual explanation

### Errors are values

In Python an exception is thrown, propagates up the call stack automatically, and must be caught. In Go an error is a value returned by a function alongside the result. The caller decides what to do with it — ignore it (which is usually wrong and can be caught by linters), log it, wrap it with more context, or return it up the stack.

```go
// This is idiomatic Go error handling
result, err := doSomething()
if err != nil {
    return fmt.Errorf("doing something: %w", err)
}
```

The `%w` verb wraps the original error so it can be recovered later with `errors.Unwrap`, `errors.Is` and `errors.As`.

### Wrapping errors with %w

```go
func checkHTTP(url string) error {
    resp, err := http.Get(url)
    if err != nil {
        return fmt.Errorf("HTTP GET %s: %w", url, err)
    }
    defer resp.Body.Close()
    if resp.StatusCode >= 400 {
        return fmt.Errorf("HTTP GET %s: status %d", url, resp.StatusCode)
    }
    return nil
}
```

Wrapping adds context ("HTTP GET https://...") without losing the original error. Callers can check the wrapped error chain:

```go
err := checkHTTP(url)
var netErr *net.OpError
if errors.As(err, &netErr) {
    // it is a network error
}
```

### Key terms

| Term | Definition |
|---|---|
| **error** | A built-in interface: `type error interface { Error() string }` |
| **sentinel error** | A package-level `var` or `const` error value compared with `errors.Is`, e.g. `io.EOF` |
| **error type** | A concrete struct implementing the `error` interface, used when callers need extra fields |
| **errors.Is** | Checks whether any error in the chain matches a target (by value or by Is method) |
| **errors.As** | Checks whether any error in the chain can be assigned to a target type |
| **errors.Join** | Combines multiple errors into one, introduced in Go 1.20 |
| **panic** | Stops normal execution and begins unwinding; for unrecoverable programmer errors |
| **recover** | Catches a panic inside a deferred function; used in HTTP servers and test helpers |
| **slog** | Standard structured logger added in Go 1.21; replaces the unstructured `log` package |

### Sentinel errors vs error types

**Sentinel errors** are pre-declared values that callers compare with `errors.Is`:

```go
var ErrNotFound = errors.New("not found")
var ErrTimeout  = errors.New("timeout")
```

Use sentinel errors when the type of error is enough — the caller does not need extra data.

**Custom error types** carry extra fields:

```go
type CheckError struct {
    Name    string
    Kind    string  // "timeout", "refused", "assertion"
    Wrapped error
}

func (e *CheckError) Error() string {
    return fmt.Sprintf("check %s: %s: %v", e.Name, e.Kind, e.Wrapped)
}

func (e *CheckError) Unwrap() error { return e.Wrapped }
```

Use custom types when the caller needs to programmatically inspect the error (e.g., decide to retry on timeout but escalate on assertion failure).

### panic and recover

`panic` is for unrecoverable programmer errors — nil pointer dereferences, index out of range, type assertion failures on a non-nil value. It is not for expected failure modes like "network is down". Rules:

1. **Libraries must not panic.** A panic in a library takes down the entire caller's program. Return an error instead.
2. **HTTP servers should recover from panics in handlers** to avoid crashing the whole server for one bad request. The standard library's `net/http` already does this for panics in handlers in HTTP/2.
3. **Use panic in init() or main() for setup failures** where the program cannot proceed and there is no sensible error to return.

```go
// recover in a middleware
func safeHandler(next http.Handler) http.Handler {
    return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        defer func() {
            if v := recover(); v != nil {
                http.Error(w, "internal error", 500)
                log.Printf("recovered panic: %v", v)
            }
        }()
        next.ServeHTTP(w, r)
    })
}
```

### log/slog: structured logging

`log/slog` (Go 1.21) replaces the unstructured `log` package. It emits key-value pairs that log aggregators (Loki, Elasticsearch, Datadog) can parse and query.

```go
import "log/slog"

// Default text handler (dev-friendly)
slog.Info("check passed", "checker", "orders-api", "latency_ms", 42)

// JSON handler for production
logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
    Level: slog.LevelInfo,
}))
logger.Error("check failed",
    "checker", "inventory-api",
    "kind", "timeout",
    "err", err,
)
```

JSON output (parseable by jq):
```json
{"time":"2026-11-18T10:00:00Z","level":"ERROR","msg":"check failed","checker":"inventory-api","kind":"timeout","err":"context deadline exceeded"}
```

**Log levels:** DEBUG (verbose, dev only), INFO (normal events), WARN (unexpected but recoverable), ERROR (operation failed; operator attention needed).

**Attributes and groups:** Use `slog.With` to build a logger with pre-set attributes (e.g., a service name) so you do not repeat them in every call.

```go
logger = logger.With("service", "healthchecker", "version", version)
logger.Info("started", "checkers", len(checkers))
```

## 5. Architecture and working principles

### Error decision tree in the health-check engine

```
checkHTTP / checkTCP / checkFile
    → returns *CheckError{Kind: "timeout"|"refused"|"assertion"}

Runner.RunAll()
    → for each result:
        errors.As(err, &checkErr)
        switch checkErr.Kind:
            "timeout"   → log WARN, schedule retry
            "refused"   → log ERROR, alert
            "assertion" → log ERROR, alert immediately
```

The key insight: the runner does not inspect the error string (which could change). It inspects the error type and its `Kind` field, which is a stable contract.

## 6. Real-world engineering examples

**Kubernetes controller-runtime:** Every reconcile function returns `(ctrl.Result, error)`. The error is wrapped with context at each layer. The framework uses `errors.Is` to check for specific controller errors (e.g. `controller.TerminalError`) and decides whether to requeue based on the error type.

**Terraform:** Provider code returns `diag.Diagnostics` (a custom error collection) rather than a single error, because a single Terraform plan may have multiple independent failures. This is similar to `errors.Join`.

**Brewbase context:** The orders-api's `/readyz` handler runs three dependency checks. Each returns a named error. If `errors.As(err, &*pgconn.PgError{})` is true, the log includes the PostgreSQL error code — useful for diagnosing "53300: too many connections" at 3 AM.

## 7. Technical demonstration

### Adding typed errors and slog to the health-check engine

```go
// internal/check/errors.go
package check

import "fmt"

type CheckError struct {
    Name string
    Kind string // "timeout", "refused", "assertion"
    Err  error
}

func (e *CheckError) Error() string {
    return fmt.Sprintf("%s: %s: %v", e.Name, e.Kind, e.Err)
}

func (e *CheckError) Unwrap() error { return e.Err }
```

```go
// internal/check/http.go
func (c *HTTPChecker) Check(ctx context.Context) (string, error) {
    req, _ := http.NewRequestWithContext(ctx, "GET", c.URL, nil)
    resp, err := http.DefaultClient.Do(req)
    if err != nil {
        kind := "refused"
        if ctx.Err() != nil {
            kind = "timeout"
        }
        return "", &CheckError{Name: c.Name, Kind: kind, Err: err}
    }
    defer resp.Body.Close()
    if resp.StatusCode >= 400 {
        return "", &CheckError{
            Name: c.Name,
            Kind: "assertion",
            Err:  fmt.Errorf("status %d", resp.StatusCode),
        }
    }
    return "ok", nil
}
```

```go
// cmd/healthcheck/main.go
func runAll(ctx context.Context, checkers []check.Checker, logger *slog.Logger) int {
    worst := 0
    for _, c := range checkers {
        result, err := c.Check(ctx)
        if err != nil {
            var ce *check.CheckError
            if errors.As(err, &ce) {
                logger.Error("check failed", "checker", ce.Name, "kind", ce.Kind, "err", ce.Err)
                if ce.Kind == "timeout" {
                    worst = max(worst, 1)
                } else {
                    worst = max(worst, 2)
                }
            } else {
                logger.Error("check failed", "err", err)
                worst = max(worst, 2)
            }
            continue
        }
        logger.Info("check passed", "checker", result)
    }
    return worst
}
```

## 8. Hands-on lab

**Lab: C08-LAB04 — Errors and logs for the health-check engine**

See `labs/LAB04_Errors_And_Logs_For_The_Health_Check_Engine/README.md`.

**Goal:** Add typed errors (`TimeoutError`, `RefusedError`, `AssertionError`) and slog JSON logging to the health-check engine. The runner must use `errors.As` to decide retry vs alert per error type.

**Success criteria:**
- Tests assert on error types with `errors.As` and pass.
- JSON logs are parseable with `jq '.kind'`.
- `go vet ./...` and `gofmt -l ./...` are clean.

## 9. Common mistakes and troubleshooting

**Returning `nil` as a concrete nil pointer, then comparing to nil**
```go
func makeError() error {
    var p *MyError = nil
    return p  // NOT nil — interface holds a non-nil type
}
err := makeError()
if err != nil {  // true! The interface value is not nil
```
Return `nil` directly, not a typed nil pointer.

**Using `%v` instead of `%w` when wrapping**
`fmt.Errorf("context: %v", err)` creates a new error with the message but no chain. `errors.Is` and `errors.As` cannot traverse it. Use `%w` to preserve the chain.

**Calling os.Exit after defers**
If you call `os.Exit(1)` to report an error, any deferred closes (file handles, network connections) do not run. Use a `run() error` pattern where deferred cleanup lives, and call `os.Exit` only in `main` based on the return value.

**Over-logging at ERROR level**
Logging every retry attempt as ERROR trains operators to ignore ERROR logs. Use WARN for expected transient failures and ERROR only for failures requiring action.

**Not setting a log level**
The default slog handler level is INFO. In tests, set `slog.SetDefault(slog.New(slog.NewTextHandler(io.Discard, nil)))` to suppress log output.

## 10. Best practices

1. **Wrap errors with context, not just messages.** `fmt.Errorf("open config %s: %w", path, err)` includes the filename so the error message is actionable without reading code.
2. **Use custom error types when callers need to act differently on different errors.** Sentinel errors suffice when the type alone is enough; add fields only when the caller needs data.
3. **Implement `Unwrap() error` on custom error types.** Without it, `errors.Is` and `errors.As` cannot traverse the chain.
4. **Use JSON handler in production, text handler in development.** Set the handler based on an env var (`LOG_FORMAT=json`).
5. **Include a request or task ID in every log line.** Use `logger.With("check_id", id)` so correlated events can be found with one filter.
6. **Never swallow errors silently.** At minimum log them. Code reviewers and linters should flag `_, err := f()` where `err` is unused.

## 11. Knowledge check

> Answers are in `exercises/L04_answers.md`.

1. What does `fmt.Errorf("operation: %w", err)` do that `fmt.Errorf("operation: %v", err)` does not?
   - A) Adds a stack trace to the error
   - B) Preserves the error chain so errors.Is and errors.As can inspect it
   - C) Makes the error message include the file and line number
   - D) Converts the error to a panic

2. You have `var ErrTimeout = errors.New("timeout")`. A function returns `fmt.Errorf("check: %w", ErrTimeout)`. Which call returns true?
   - A) `err == ErrTimeout`
   - B) `errors.Is(err, ErrTimeout)`
   - C) `errors.As(err, &ErrTimeout)`
   - D) `err.Error() == "timeout"`

3. A library function calls `panic("unexpected state")`. What happens to the caller's program?
   - A) The panic is automatically converted to an error and returned
   - B) The program terminates unless the caller (or an intermediate layer) uses recover() in a defer
   - C) The panic is logged and execution continues from the next statement
   - D) The Go runtime catches it and writes a warning to stderr

4. Which slog level is appropriate for "a database query took 3x longer than usual, but succeeded"?
   - A) DEBUG
   - B) INFO
   - C) WARN
   - D) ERROR

5. You write `var p *MyError = nil; return p`. A caller checks `if err != nil`. What is the result?
   - A) false — the pointer is nil so the interface is nil
   - B) true — the interface value holds a non-nil type descriptor even though the pointer is nil
   - C) A compile error — nil pointers cannot be returned as errors
   - D) A runtime panic when the caller dereferences the interface

6. `errors.As(err, &target)` returns true when:
   - A) The error message contains the target's type name
   - B) Any error in the chain can be assigned to the type of target
   - C) The error is exactly equal to target
   - D) target implements the error interface

7. Where should `os.Exit` be called in a Go CLI tool?
   - A) Anywhere you need to stop execution immediately
   - B) Only in main(), after a run() function returns, so deferred cleanup in run() executes
   - C) Never — use panic instead
   - D) Only in init()

8. How do you add a persistent attribute (like a service name) to every log line from a slog.Logger?
   - A) Set a global variable before every log call
   - B) Use logger.With("service", name) to create a new logger with the attribute pre-set
   - C) Pass the attribute as the first argument to every log call
   - D) Set slog.SetDefault with a custom handler that injects it

## 12. Practical assignment

**Task:** Add a `--log-format` flag to the health-check engine that selects `text` (default) or `json` output. Add a `--log-level` flag that sets the minimum log level (`debug`, `info`, `warn`, `error`). Write a test that captures log output and asserts that a failed check produces an ERROR-level log line containing the checker name.

**Acceptance criteria:**
- `./healthcheck --log-format=json` produces JSON logs parseable with `jq '.level'`.
- `./healthcheck --log-level=warn` suppresses INFO messages.
- Test captures stderr and asserts the ERROR log line.
- `go test ./...`, `go vet ./...`, `gofmt -l ./...` are all clean.

## 13. Lesson summary

Go errors are values, not exceptions. Functions return `(result, error)` and callers handle errors explicitly. Wrap errors with `fmt.Errorf("context: %w", err)` to preserve the chain; use `errors.Is` to check for a specific error value and `errors.As` to extract a typed error from the chain. Sentinel errors are pre-declared values for simple cases; custom error types carry extra fields for programmatic handling. `panic` is for unrecoverable programmer errors, not for expected failures — libraries must never panic. `log/slog` (Go 1.21) produces structured key-value logs; use the JSON handler in production so log aggregators can query individual fields. Always include identifiers (checker name, request ID) as slog attributes, not in the message string.

## 14. Further learning

- **Go Blog: Error Handling and Go** (go.dev/blog/error-handling-and-go) — the original motivation for Go's error design.
- **Go Blog: Working with Errors in Go 1.13** (go.dev/blog/go1.13-errors) — covers %w, errors.Is and errors.As.
- **pkg.go.dev/log/slog** — official package documentation with examples.
- **Go by Example: Errors** (gobyexample.com/errors) — runnable examples of custom error types.
