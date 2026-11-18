# LAB04: Errors and Logs for the Health-Check Engine

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L04  
**Time budget:** 60 minutes  
**Tier:** local  
**Prerequisites:** C08-LAB03 completed; Go installed

## Goal

Add typed errors and slog JSON logging to the health-check engine built in LAB03. The runner must use `errors.As` to decide between retry and alert per error type. JSON logs must be parseable with `jq`.

## Steps

### Step 1 — Define typed errors

In `internal/check/errors.go`, create a `CheckError` struct with:
- `Name string`
- `Kind string` (values: `"timeout"`, `"refused"`, `"assertion"`)
- `Err error` (the wrapped cause)

Implement `Error() string` and `Unwrap() error`.

### Step 2 — Return typed errors from checkers

Update `HTTPChecker.Check` and `TCPChecker.Check` to:
- Return `&CheckError{Kind: "timeout"}` when `ctx.Err() != nil`
- Return `&CheckError{Kind: "refused"}` for connection errors
- Return `&CheckError{Kind: "assertion"}` for wrong status codes or file staleness

### Step 3 — Add a FakeChecker for tests

```go
type FakeChecker struct {
    CheckName string
    Result    string
    Err       error
}
func (f *FakeChecker) Check(_ context.Context) (string, error) {
    return f.Result, f.Err
}
```

### Step 4 — Write tests with errors.As

```go
func TestHTTPCheckerTimeout(t *testing.T) {
    ctx, cancel := context.WithTimeout(context.Background(), 1*time.Nanosecond)
    defer cancel()
    // wait for context to expire
    time.Sleep(1 * time.Millisecond)
    c := &HTTPChecker{Name: "slow", URL: "http://localhost:1"}
    _, err := c.Check(ctx)
    var ce *CheckError
    if !errors.As(err, &ce) {
        t.Fatal("expected CheckError")
    }
    if ce.Kind != "timeout" {
        t.Errorf("want timeout, got %s", ce.Kind)
    }
}
```

### Step 5 — Add slog JSON logging to the runner

```go
logger := slog.New(slog.NewJSONHandler(os.Stderr, &slog.HandlerOptions{
    Level: slog.LevelInfo,
}))
```

Log INFO on pass, WARN on timeout, ERROR on refused/assertion.

### Step 6 — Verify with jq

```bash
go run ./cmd/healthcheck 2>&1 | jq '.level'
go run ./cmd/healthcheck 2>&1 | jq 'select(.level == "ERROR")'
```

## Acceptance criteria

- [ ] `errors.As` test for timeout, refused and assertion all pass
- [ ] JSON logs are parseable with `jq '.level'`
- [ ] `go test ./...` passes
- [ ] `go vet ./...` clean
- [ ] `gofmt -l ./...` clean

## Troubleshooting

| Symptom | Fix |
|---|---|
| `errors.As` returns false | Ensure `Unwrap() error` is implemented on CheckError |
| JSON logs not appearing | Make sure logger writes to stderr, not stdout |
| Nil interface trap: err != nil but no error | Return nil untyped, not `(*CheckError)(nil)` |
