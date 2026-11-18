# L04 Practical Assignment — Reference Solution

## Key code additions

### Flag parsing and logger setup (cmd/healthcheck/main.go)

```go
logFormat := flag.String("log-format", "text", "log format: text or json")
logLevelStr := flag.String("log-level", "info", "log level: debug|info|warn|error")
flag.Parse()

var level slog.Level
switch strings.ToLower(*logLevelStr) {
case "debug": level = slog.LevelDebug
case "warn":  level = slog.LevelWarn
case "error": level = slog.LevelError
default:      level = slog.LevelInfo
}

opts := &slog.HandlerOptions{Level: level}
var handler slog.Handler
if *logFormat == "json" {
    handler = slog.NewJSONHandler(os.Stderr, opts)
} else {
    handler = slog.NewTextHandler(os.Stderr, opts)
}
logger := slog.New(handler)
```

### Test for ERROR log line

```go
func TestRunnerLogsError(t *testing.T) {
    var buf bytes.Buffer
    logger := slog.New(slog.NewJSONHandler(&buf, nil))

    checker := &check.FakeChecker{
        Name: "orders-api",
        Err:  &check.CheckError{Name: "orders-api", Kind: "refused", Err: errors.New("connection refused")},
    }

    runAll(context.Background(), []check.Checker{checker}, logger)

    var found bool
    for _, line := range bytes.Split(bytes.TrimSpace(buf.Bytes()), []byte("\n")) {
        var m map[string]interface{}
        if json.Unmarshal(line, &m) == nil {
            if m["level"] == "ERROR" && m["checker"] == "orders-api" {
                found = true
            }
        }
    }
    if !found {
        t.Errorf("expected ERROR log for orders-api; got:\n%s", buf.String())
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| --log-format=json produces JSON | `jq '.level'` works on output |
| --log-level=warn suppresses INFO | No INFO lines in warn-level output |
| Test captures and asserts ERROR log | Test passes; uses buffer, not os.Stderr |
| go test ./... passes | All tests green |
| go vet and gofmt clean | No output |
