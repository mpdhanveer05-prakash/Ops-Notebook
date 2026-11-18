# L05 Practical Assignment — Hints

## Task
Create a `pkg/report` package with Table and JSON output methods; document and test both.

<details>
<summary>Hint 1: Defining the Result type and Formatter</summary>

```go
package report

// Result holds the outcome of a single check.
type Result struct {
    Name    string
    Message string
    OK      bool
}

// Formatter formats a slice of check results.
type Formatter struct{}
```

Both types need go doc comments starting with the identifier name.
</details>

<details>
<summary>Hint 2: Table formatting</summary>

```go
import (
    "fmt"
    "strings"
)

// Table returns a plain-text table of results, one row per result.
func (f Formatter) Table(results []Result) string {
    var sb strings.Builder
    for _, r := range results {
        status := "OK"
        if !r.OK {
            status = "FAIL"
        }
        fmt.Fprintf(&sb, "%-20s %-6s %s\n", r.Name, status, r.Message)
    }
    return sb.String()
}
```
</details>

<details>
<summary>Hint 3: JSON formatting</summary>

```go
import "encoding/json"

// JSON returns the results encoded as a JSON array.
func (f Formatter) JSON(results []Result) ([]byte, error) {
    return json.Marshal(results)
}
```
</details>

<details>
<summary>Hint 4: Writing the tests</summary>

```go
func TestTable(t *testing.T) {
    f := Formatter{}
    out := f.Table([]Result{
        {Name: "orders-api", Message: "ok", OK: true},
        {Name: "inventory",  Message: "refused", OK: false},
    })
    if !strings.Contains(out, "FAIL") {
        t.Error("expected FAIL in table output")
    }
}

func TestJSON(t *testing.T) {
    f := Formatter{}
    b, err := f.JSON([]Result{{Name: "db", Message: "ok", OK: true}})
    if err != nil {
        t.Fatal(err)
    }
    if !bytes.Contains(b, []byte(`"ok"`)) {
        t.Error("expected ok in JSON output")
    }
}
```
</details>

<details>
<summary>Hint 5: Checking the dependency direction</summary>

Verify that `internal/check` does not import `pkg/report`:

```bash
grep -r "pkg/report" internal/
```

This should produce no output. The dependency arrow should be: `main → internal/check`, `main → pkg/report`. The check package should not know about the report format.
</details>
