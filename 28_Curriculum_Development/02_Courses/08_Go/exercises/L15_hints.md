# L15 Practical Assignment — Hints

## Hint 1: Benchmark setup
Generate a 10,000-line input in `TestMain` and store it in a package-level slice:
```go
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
```

## Hint 2: Benchmark body
```go
func BenchmarkParseLine(b *testing.B) {
    b.ResetTimer()
    for i := range b.N {
        _, _ = ParseLine(testLines[i%len(testLines)])
    }
}
```

## Hint 3: Collecting the CPU profile
```bash
go test -bench=BenchmarkParseLine -cpuprofile=cpu.out -count=10 ./logparser/
```
If the benchmark finishes too fast, add `-benchtime=3s`.

## Hint 4: Annotated source
```bash
go tool pprof -list=ParseLine cpu.out
```
This shows each line of `ParseLine` with the number of CPU samples attributed to it.

## Hint 5: profile-analysis.md structure
Document: (1) function name, (2) percentage of CPU, (3) what it does, (4) the fix you applied. Three bullet points per site is enough.
