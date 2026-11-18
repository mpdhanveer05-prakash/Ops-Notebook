# L11 Practical Assignment — Hints

## Hint 1: Shared client
Declare your `http.Client` at package level (outside any function). Set `Timeout` on the client for the overall deadline, and configure `http.Transport` with dial, TLS and response-header timeouts.

## Hint 2: Context-aware request
Use `http.NewRequestWithContext(ctx, http.MethodGet, url, nil)` — not `http.Get`. This propagates the caller's deadline to the underlying dial and read operations.

## Hint 3: Body lifecycle
```go
resp, err := client.Do(req)
if err != nil { return nil, err }
defer resp.Body.Close()
defer io.Copy(io.Discard, resp.Body)
```
The `defer` for drain and close runs even on early returns inside the function.

## Hint 4: Testing a timeout
In your test, create a handler with `httptest.NewServer` that blocks for 2 seconds:
```go
srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    time.Sleep(2 * time.Second)
    w.WriteHeader(200)
}))
defer srv.Close()
ctx, cancel := context.WithTimeout(context.Background(), 1*time.Second)
defer cancel()
_, err := FetchOrders(ctx, srv.URL, 1)
// err should wrap context.DeadlineExceeded
```

## Hint 5: Testing retry
Return 503 on the first call and 200 with a valid body on the second. Use an atomic counter in the handler to track call count.
