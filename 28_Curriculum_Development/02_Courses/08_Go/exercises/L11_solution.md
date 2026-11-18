# L11 Practical Assignment — Reference Solution

```go
package orders

import (
    "context"
    "encoding/json"
    "fmt"
    "io"
    "net"
    "net/http"
    "time"
)

type Order struct {
    ID     string `json:"id"`
    Status string `json:"status"`
}

var client = &http.Client{
    Timeout: 30 * time.Second,
    Transport: &http.Transport{
        DialContext: (&net.Dialer{
            Timeout:   5 * time.Second,
            KeepAlive: 30 * time.Second,
        }).DialContext,
        TLSHandshakeTimeout:   10 * time.Second,
        ResponseHeaderTimeout: 15 * time.Second,
        IdleConnTimeout:       90 * time.Second,
        MaxIdleConnsPerHost:   20,
    },
}

// FetchOrders fetches one page of orders from baseURL/orders?page=N.
// Retries up to 3 times on 5xx with linear backoff. Respects ctx.
func FetchOrders(ctx context.Context, baseURL string, page int) ([]Order, error) {
    url := fmt.Sprintf("%s/orders?page=%d", baseURL, page)
    var lastErr error
    for attempt := range 3 {
        if attempt > 0 {
            delay := time.Duration(attempt) * 500 * time.Millisecond
            select {
            case <-time.After(delay):
            case <-ctx.Done():
                return nil, fmt.Errorf("cancelled before attempt %d: %w", attempt+1, ctx.Err())
            }
        }
        req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
        if err != nil {
            return nil, fmt.Errorf("build request: %w", err)
        }
        resp, err := client.Do(req)
        if err != nil {
            lastErr = fmt.Errorf("do request: %w", err)
            continue
        }
        defer resp.Body.Close()
        defer io.Copy(io.Discard, resp.Body) //nolint:errcheck

        if resp.StatusCode >= 500 {
            lastErr = fmt.Errorf("server error %d", resp.StatusCode)
            continue
        }
        if resp.StatusCode != http.StatusOK {
            return nil, fmt.Errorf("unexpected status %d", resp.StatusCode)
        }
        var result struct {
            Orders []Order `json:"orders"`
        }
        if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
            return nil, fmt.Errorf("decode: %w", err)
        }
        return result.Orders, nil
    }
    return nil, fmt.Errorf("after 3 attempts: %w", lastErr)
}
```

**Key points:**
- One package-level `client` with explicit timeouts.
- `http.NewRequestWithContext` propagates the caller's deadline.
- `defer` for both `Body.Close()` and `io.Copy(io.Discard, resp.Body)`.
- Retry loop uses `select` to respect context cancellation during backoff.
- Only 5xx triggers a retry; 4xx errors are returned immediately.
