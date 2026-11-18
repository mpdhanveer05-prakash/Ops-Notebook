# L09 Practical Assignment — Reference Solution

```go
func runAll(ctx context.Context, targets []Target, limit int) ([]Result, []error) {
    var mu sync.Mutex
    var results []Result
    var errs []error

    g, ctx := errgroup.WithContext(ctx)
    g.SetLimit(limit)

    for _, t := range targets {
        t := t
        g.Go(func() error {
            r, err := checkTarget(ctx, t)
            mu.Lock()
            defer mu.Unlock()
            if err != nil {
                errs = append(errs, err)
            } else {
                results = append(results, r)
            }
            return nil
        })
    }
    g.Wait()
    return results, errs
}
```

## Concurrency limit test

```go
func TestConcurrencyLimit(t *testing.T) {
    const limit = 5
    var active int64
    var peak  int64

    targets := make([]Target, 50)
    for i := range targets {
        targets[i] = Target{Name: fmt.Sprintf("t%d", i), URL: "unused"}
    }

    origCheck := checkTarget
    checkTarget = func(ctx context.Context, t Target) (Result, error) {
        n := atomic.AddInt64(&active, 1)
        defer atomic.AddInt64(&active, -1)
        for {
            p := atomic.LoadInt64(&peak)
            if n <= p || atomic.CompareAndSwapInt64(&peak, p, n) {
                break
            }
        }
        time.Sleep(5 * time.Millisecond)
        return Result{Name: t.Name, OK: true}, nil
    }
    defer func() { checkTarget = origCheck }()

    runAll(context.Background(), targets, limit)

    if peak > int64(limit) {
        t.Errorf("peak concurrency %d exceeded limit %d", peak, limit)
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| All results returned (not just first) | len(results) + len(errs) == len(targets) |
| Concurrency limit respected | atomic peak ≤ limit |
| Context cancellation stops work | Cancelled context → all errors are context.Canceled |
| go test -race passes | No race report |
