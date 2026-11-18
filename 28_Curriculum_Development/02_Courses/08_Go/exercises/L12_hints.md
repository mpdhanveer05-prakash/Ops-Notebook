# L12 Practical Assignment — Hints

## Hint 1: /events/count endpoint
Add a new handler that reads from your in-memory event store. Use a `sync.RWMutex` to protect the slice from concurrent reads and writes.

## Hint 2: last-minute count
Store each event with a `time.Time` timestamp. In the handler (or in the background goroutine), count events where `time.Since(e.ReceivedAt) < 60*time.Second`.

## Hint 3: Background goroutine lifecycle
Launch it in `main` after creating the server:
```go
go func() {
    ticker := time.NewTicker(10 * time.Second)
    defer ticker.Stop()
    for {
        select {
        case <-ticker.C:
            // update gauge
        case <-ctx.Done():
            return // exits when SIGTERM received
        }
    }
}()
```
This goroutine exits when `ctx` (from `signal.NotifyContext`) is cancelled.

## Hint 4: Prometheus gauge
```go
var deployEventsLastMinute = promauto.NewGauge(prometheus.GaugeOpts{
    Name: "deploy_events_last_minute",
    Help: "Deploy events received in the last 60 seconds.",
})
```
Call `deployEventsLastMinute.Set(float64(count))` in the ticker goroutine.

## Hint 5: Testing graceful shutdown
In your test, start the server with `httptest.NewServer`, send a slow request, then call `srv.Shutdown` from another goroutine and confirm the slow request completes before Shutdown returns.
