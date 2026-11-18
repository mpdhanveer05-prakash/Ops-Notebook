# L12 Knowledge Check — Answers

| Q | Answer | Explanation |
|---|---|---|
| 1 | **B** | `srv.Shutdown` waits for all active connections to complete before returning. |
| 2 | **B** | A failing liveness probe causes the pod to restart; if DB is down, all pods restart simultaneously. |
| 3 | **B** | `ReadHeaderTimeout` protects against slowloris attacks where headers arrive one byte at a time. |
| 4 | **B** | Use `prometheus.NewRegistry()` per test and inject it into the handler to avoid duplicate-registration panics. |
| 5 | **C** | `hmac.Equal` uses constant-time comparison. `subtle.ConstantTimeCompare` also works but `hmac.Equal` is the idiomatic choice for HMAC. |
| 6 | **B** | `http.MaxBytesReader` caps incoming request body size to prevent memory exhaustion from large POSTs. |
| 7 | **B** | Middleware is chained by wrapping: `withRequestID(withLogger(log, mux))` — innermost is applied first. |
| 8 | **A** | `promauto` automatically registers the metric with `prometheus.DefaultRegisterer` on creation. |
