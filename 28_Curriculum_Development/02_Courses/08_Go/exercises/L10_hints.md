# L10 Practical Assignment — Hints

<details>
<summary>Hint 1: Creating the rate limiter</summary>

```go
import "golang.org/x/time/rate"

limiter := rate.NewLimiter(rate.Limit(ratePerSec), ratePerSec)
// Wait before each check:
if err := limiter.Wait(ctx); err != nil {
    return err  // context cancelled
}
```
</details>

<details>
<summary>Hint 2: Measuring actual throughput in tests</summary>

```go
start := time.Now()
runAll(ctx, targets, limit, 10 /*rate per sec*/)
elapsed := time.Since(start)

// 100 requests at 10/sec should take at least 9 seconds
minExpected := time.Duration(len(targets)-1) * time.Second / time.Duration(rateLimit)
if elapsed < minExpected {
    t.Errorf("too fast: %v < %v (rate not enforced)", elapsed, minExpected)
}
```
</details>

<details>
<summary>Hint 3: Testing context cancellation with limiter</summary>

```go
ctx, cancel := context.WithTimeout(context.Background(), 500*time.Millisecond)
defer cancel()
// With rate limit 1/sec and 100 targets, should be cancelled by timeout
_, errs := runAll(ctx, targets, 10, 1)
var cancelled bool
for _, e := range errs {
    if errors.Is(e, context.DeadlineExceeded) {
        cancelled = true
        break
    }
}
if !cancelled {
    t.Error("expected context deadline exceeded")
}
```
</details>
