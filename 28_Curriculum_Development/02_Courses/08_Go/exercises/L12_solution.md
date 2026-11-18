# L12 Practical Assignment — Reference Solution

```go
// store.go — thread-safe event store with timestamp tracking

package events

import (
    "sync"
    "time"
)

type Event struct {
    ID         string    `json:"id"`
    Service    string    `json:"service"`
    ReceivedAt time.Time `json:"received_at"`
}

type Store struct {
    mu     sync.RWMutex
    events []Event
}

func (s *Store) Add(e Event) {
    s.mu.Lock()
    defer s.mu.Unlock()
    s.events = append(s.events, e)
}

func (s *Store) Count() (total, lastMinute int) {
    s.mu.RLock()
    defer s.mu.RUnlock()
    total = len(s.events)
    cutoff := time.Now().Add(-60 * time.Second)
    for _, e := range s.events {
        if e.ReceivedAt.After(cutoff) {
            lastMinute++
        }
    }
    return
}

// handler.go — /events/count handler

func handleEventsCount(store *Store) http.HandlerFunc {
    return func(w http.ResponseWriter, r *http.Request) {
        total, lastMinute := store.Count()
        w.Header().Set("Content-Type", "application/json")
        json.NewEncoder(w).Encode(map[string]int{
            "total":       total,
            "last_minute": lastMinute,
        })
    }
}

// metrics.go — background gauge updater

var deployEventsLastMinute = promauto.NewGauge(prometheus.GaugeOpts{
    Name: "deploy_events_last_minute",
    Help: "Deploy events received in the last 60 seconds.",
})

func startMetricsUpdater(ctx context.Context, store *Store) {
    go func() {
        ticker := time.NewTicker(10 * time.Second)
        defer ticker.Stop()
        for {
            select {
            case <-ticker.C:
                _, lastMinute := store.Count()
                deployEventsLastMinute.Set(float64(lastMinute))
            case <-ctx.Done():
                return
            }
        }
    }()
}
```

**Key points:**
- `sync.RWMutex` allows concurrent reads while writes are exclusive.
- The gauge updater goroutine exits via `ctx.Done()` — the same context that SIGTERM cancels.
- `Count()` reads the mutex-protected slice in a single locked section to avoid a TOCTOU race.
