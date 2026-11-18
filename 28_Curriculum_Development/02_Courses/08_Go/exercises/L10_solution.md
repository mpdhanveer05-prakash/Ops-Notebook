# L10 Practical Assignment — Reference Solution

```go
func runAll(ctx context.Context, targets []Target, limit int, ratePerSec float64) ([]Result, []error) {
    limiter := rate.NewLimiter(rate.Limit(ratePerSec), int(ratePerSec)+1)

    var mu sync.Mutex
    var results []Result
    var errs []error

    g, ctx := errgroup.WithContext(ctx)
    g.SetLimit(limit)

    for _, t := range targets {
        t := t
        g.Go(func() error {
            if err := limiter.Wait(ctx); err != nil {
                mu.Lock()
                errs = append(errs, err)
                mu.Unlock()
                return nil
            }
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

## Marking notes

| Criterion | Check |
|---|---|
| Rate limit enforced | 100 targets at 10/s take ≥ 9s |
| Context cancellation stops limiter.Wait | Cancelled context returns DeadlineExceeded in errs |
| go test -race passes | No race report |
