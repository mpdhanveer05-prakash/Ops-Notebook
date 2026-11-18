# L15 Practical Assignment — Reference Solution

## parser_test.go

```go
package logparser_test

import (
    "fmt"
    "os"
    "testing"
)

var testLines []string

func TestMain(m *testing.M) {
    for i := range 10000 {
        testLines = append(testLines, fmt.Sprintf(
            "2024-01-15T10:30:45Z INFO orders-api req_id=req%d status=200 duration_ms=%d",
            i, i%500,
        ))
    }
    os.Exit(m.Run())
}

func BenchmarkParseLine(b *testing.B) {
    b.ResetTimer()
    for i := range b.N {
        _, _ = ParseLine(testLines[i%len(testLines)])
    }
}
```

## Collecting and reading the profile

```bash
# Collect
go test -bench=BenchmarkParseLine \
    -cpuprofile=cpu.out \
    -memprofile=mem.out \
    -count=10 \
    -benchtime=3s \
    ./logparser/

# Top 10 hot functions
go tool pprof -top cpu.out

# Annotated source for ParseLine
go tool pprof -list=ParseLine cpu.out

# Flame graph in browser
go tool pprof -http=:8080 cpu.out
```

## profile-analysis.md (example)

```markdown
# Log parser CPU profile analysis

Profile collected: 2026-11-18, 10 runs × 3s each, go1.24.3 linux/amd64

## Top 3 allocation sites

1. **regexp.Compile** — 61% CPU
   - Called once per line inside `ParseLine`
   - Fix: move `regexp.MustCompile(...)` to a package-level `var`
   - Result: eliminated entirely from the profile

2. **strings.Join (line assembly)** — 18% CPU / 85% allocs
   - `result += field` in a loop allocates a new string per iteration
   - Fix: replaced with `strings.Builder`
   - Result: allocs/op dropped from 1024 to 3

3. **bufio.(*Scanner).Text** — 4% CPU (after fixes, was not visible before)
   - Now the dominant cost; acceptable — scanner.Text() allocates one string per line
   - Further optimisation: use `scanner.Bytes()` and parse without converting to string
   - Deferred: current performance meets the stated budget
```

**Key points:**
- Always collect with `-count=10` or more for statistically meaningful benchstat input.
- `-benchtime=3s` ensures each run is long enough to get a representative sample.
- Annotated source (`-list`) is the fastest way to see which exact lines are hot inside a function.
