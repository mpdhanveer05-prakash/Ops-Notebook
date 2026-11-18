# L03 Practical Assignment — Reference Solution

## FileAgeChecker implementation

```go
// checker.go
package main

import (
    "context"
    "fmt"
    "os"
    "time"
)

// Compile-time satisfaction check
var _ Checker = FileAgeChecker{}

type FileAgeChecker struct {
    Name   string
    Path   string
    MaxAge time.Duration
}

func (f FileAgeChecker) Check(ctx context.Context) (string, error) {
    info, err := os.Stat(f.Path)
    if err != nil {
        return f.Name, fmt.Errorf("stat %s: %w", f.Path, err)
    }
    age := time.Since(info.ModTime())
    if age > f.MaxAge {
        return f.Name, fmt.Errorf("stale: %s is %s old (max %s)",
            f.Path, age.Round(time.Second), f.MaxAge)
    }
    return f.Name + " OK", nil
}
```

## Test file

```go
// checker_test.go
package main

import (
    "context"
    "os"
    "testing"
    "time"
)

func TestFileAgeCheckerFresh(t *testing.T) {
    dir := t.TempDir()
    f, err := os.CreateTemp(dir, "testfile")
    if err != nil {
        t.Fatal(err)
    }
    f.Close()

    c := FileAgeChecker{Name: "tmp", Path: f.Name(), MaxAge: time.Minute}
    _, err = c.Check(context.Background())
    if err != nil {
        t.Errorf("want nil for fresh file, got: %v", err)
    }
}

func TestFileAgeCheckerStale(t *testing.T) {
    dir := t.TempDir()
    f, err := os.CreateTemp(dir, "testfile")
    if err != nil {
        t.Fatal(err)
    }
    f.Close()

    old := time.Now().Add(-10 * time.Minute)
    if err := os.Chtimes(f.Name(), old, old); err != nil {
        t.Fatal(err)
    }

    c := FileAgeChecker{Name: "tmp", Path: f.Name(), MaxAge: 5 * time.Minute}
    _, err = c.Check(context.Background())
    if err == nil {
        t.Error("want error for stale file, got nil")
    }
}

func TestFileAgeCheckerMissing(t *testing.T) {
    c := FileAgeChecker{Name: "ghost", Path: "/nonexistent/path", MaxAge: time.Minute}
    _, err := c.Check(context.Background())
    if err == nil {
        t.Error("want error for missing file, got nil")
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| `FileAgeChecker` has `Check(ctx) (string, error)` | Compile-time check passes |
| Fresh file returns nil error | `TestFileAgeCheckerFresh` passes |
| Stale file returns non-nil error | `TestFileAgeCheckerStale` passes |
| Uses `os.Chtimes` in test | Required; not `time.Sleep` |
| `Runner` unchanged | Diff shows no edits to runner.go |
| `go test ./...` passes | All three tests pass |
| `go vet ./...` clean | No output |
| `gofmt -l ./...` clean | No output |
