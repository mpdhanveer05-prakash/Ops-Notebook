# L05 Practical Assignment — Reference Solution

## pkg/report/report.go

```go
// Package report provides formatters for health-check results.
package report

import (
    "encoding/json"
    "fmt"
    "strings"
)

// Result holds the outcome of a single health check.
type Result struct {
    Name    string `json:"name"`
    Message string `json:"message"`
    OK      bool   `json:"ok"`
}

// Formatter formats a slice of Result values.
type Formatter struct{}

// Table returns a plain-text table of results, one row per result.
func (f Formatter) Table(results []Result) string {
    var sb strings.Builder
    for _, r := range results {
        status := "OK  "
        if !r.OK {
            status = "FAIL"
        }
        fmt.Fprintf(&sb, "%-24s %s  %s\n", r.Name, status, r.Message)
    }
    return sb.String()
}

// JSON returns the results encoded as a JSON array.
func (f Formatter) JSON(results []Result) ([]byte, error) {
    return json.MarshalIndent(results, "", "  ")
}
```

## pkg/report/report_test.go

```go
package report_test

import (
    "bytes"
    "strings"
    "testing"

    "github.com/example/healthcheck/pkg/report"
)

func TestTableContainsFAIL(t *testing.T) {
    f := report.Formatter{}
    results := []report.Result{
        {Name: "api", Message: "ok", OK: true},
        {Name: "db",  Message: "refused", OK: false},
    }
    out := f.Table(results)
    if !strings.Contains(out, "FAIL") {
        t.Errorf("expected FAIL in output:\n%s", out)
    }
    if !strings.Contains(out, "db") {
        t.Errorf("expected checker name in output:\n%s", out)
    }
}

func TestJSONRoundTrip(t *testing.T) {
    f := report.Formatter{}
    results := []report.Result{{Name: "api", Message: "ok", OK: true}}
    b, err := f.JSON(results)
    if err != nil {
        t.Fatal(err)
    }
    if !bytes.Contains(b, []byte(`"name"`)) {
        t.Errorf("expected JSON key 'name', got:\n%s", b)
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| go doc shows both methods with comments | `go doc ./pkg/report` lists Table and JSON |
| Tests pass | `go test ./pkg/report/...` exits 0 |
| internal/check does not import pkg/report | `grep -r "pkg/report" internal/` is empty |
| go vet clean | No output |
| gofmt clean | No output |
