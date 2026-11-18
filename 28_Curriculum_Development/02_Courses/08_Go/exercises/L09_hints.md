# L09 Practical Assignment — Hints

<details>
<summary>Hint 1: Collecting all errors with errgroup</summary>

`errgroup.Group.Wait()` returns the first error. To collect ALL errors, use a mutex-protected slice instead:

```go
var mu sync.Mutex
var allErrs []error

g, ctx := errgroup.WithContext(ctx)
g.SetLimit(limit)
for _, t := range targets {
    t := t
    g.Go(func() error {
        r, err := check(ctx, t)
        mu.Lock()
        defer mu.Unlock()
        if err != nil {
            allErrs = append(allErrs, err)
        } else {
            results = append(results, r)
        }
        return nil  // return nil so errgroup doesn't stop early
    })
}
g.Wait()
```
</details>

<details>
<summary>Hint 2: Atomic concurrency counter in test</summary>

```go
import "sync/atomic"

var active int64

check := func(ctx context.Context, t Target) (Result, error) {
    n := atomic.AddInt64(&active, 1)
    defer atomic.AddInt64(&active, -1)
    if n > int64(limit) {
        t.Errorf("concurrency exceeded limit: %d > %d", n, limit)
    }
    time.Sleep(10 * time.Millisecond) // simulate work
    return Result{Name: t.Name, OK: true}, nil
}
```
</details>

<details>
<summary>Hint 3: Testing context cancellation</summary>

```go
ctx, cancel := context.WithCancel(context.Background())
cancel() // cancel immediately
results, errs := runAll(ctx, targets, 5)
// All results should be cancelled errors
for _, err := range errs {
    if !errors.Is(err, context.Canceled) {
        t.Errorf("want Canceled, got %v", err)
    }
}
```
</details>

<details>
<summary>Hint 4: Loop variable capture in Go < 1.22</summary>

If you are on Go 1.21 or earlier, shadow the loop variable before the goroutine:

```go
for _, t := range targets {
    t := t  // shadow to create a new variable per iteration
    g.Go(func() error {
        return check(ctx, t)
    })
}
```

In Go 1.22+, loop variables are per-iteration and this is unnecessary.
</details>
