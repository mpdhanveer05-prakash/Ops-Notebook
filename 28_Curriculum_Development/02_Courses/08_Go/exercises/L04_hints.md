# L04 Practical Assignment — Hints

## Task
Add `--log-format` and `--log-level` flags; test that a failed check produces an ERROR log.

<details>
<summary>Hint 1: Selecting the slog handler based on a flag</summary>

```go
logFormat := flag.String("log-format", "text", "log format: text or json")
logLevel  := flag.String("log-level",  "info", "log level: debug|info|warn|error")
flag.Parse()

var level slog.Level
switch *logLevel {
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
</details>

<details>
<summary>Hint 2: Capturing log output in a test</summary>

Write logs to an `io.Writer` you control:

```go
func TestErrorLogLine(t *testing.T) {
    var buf bytes.Buffer
    logger := slog.New(slog.NewJSONHandler(&buf, nil))
    // run the failing checker with this logger
    // ...
    if !bytes.Contains(buf.Bytes(), []byte(`"level":"ERROR"`)) {
        t.Error("expected ERROR level log")
    }
    if !bytes.Contains(buf.Bytes(), []byte(`"checker":"orders-api"`)) {
        t.Error("expected checker name in log")
    }
}
```
</details>

<details>
<summary>Hint 3: Parsing JSON logs with jq (manual verification)</summary>

```bash
./healthcheck --log-format=json 2>&1 | jq '.level'
./healthcheck --log-format=json 2>&1 | jq 'select(.level == "ERROR") | .checker'
```
</details>

<details>
<summary>Hint 4: Testing log level suppression</summary>

Create a checker that always passes. With `--log-level=warn`, INFO messages about passing checks should not appear:

```go
var buf bytes.Buffer
logger := slog.New(slog.NewJSONHandler(&buf, &slog.HandlerOptions{Level: slog.LevelWarn}))
// run checker that passes
// INFO log should not appear
if bytes.Contains(buf.Bytes(), []byte(`"level":"INFO"`)) {
    t.Error("INFO log should be suppressed at WARN level")
}
```
</details>

<details>
<summary>Hint 5: slog.LevelVar for dynamic level changes</summary>

If you want to change the log level at runtime (e.g., via a signal), use `slog.LevelVar`:

```go
var programLevel = new(slog.LevelVar) // default: INFO
logger := slog.New(slog.NewJSONHandler(os.Stderr, &slog.HandlerOptions{Level: programLevel}))
// later: programLevel.Set(slog.LevelDebug)
```

This is not required for the assignment but is a useful pattern for production services.
</details>
