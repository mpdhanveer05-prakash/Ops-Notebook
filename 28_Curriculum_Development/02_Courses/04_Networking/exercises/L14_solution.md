# C04-L14 Practical assignment: reference solution

## 1. Annotated curl -v GET to httpbin.org/get

```
$ curl -v https://httpbin.org/get 2>&1
...
* Connected to httpbin.org (34.199.x.x) port 443

> GET /get HTTP/2                           ← request line: method path version
> Host: httpbin.org                         ← Host header (required)
> user-agent: curl/7.88.1                   ← identifies the client
> accept: */*                               ← content types accepted
>                                           ← blank line: end of headers
...
< HTTP/2 200                                ← status line: version + code
< date: Tue, 18 Nov 2026 09:00:00 GMT      ← response header
< content-type: application/json           ← body is JSON
< content-length: 302                       ← body is 302 bytes
<                                           ← blank line: end of headers
{                                           ← body begins
  "args": {},
  ...
}
```

**Header count** (approximate):
- Request headers: 3 (`Host`, `User-Agent`, `Accept`) = ~60 bytes
- Response headers: ~8 headers = ~200 bytes
- Body: ~302 bytes
- Headers ≈ 46% of total; body ≈ 54%

## 2. POST to httpbin.org/post

```bash
curl -v -X POST https://httpbin.org/post \
  -H "Content-Type: application/json" \
  -d '{"till":"T01","item":"latte","qty":1}'
```

Expected response (abbreviated):
```json
{
  "data": "{\"till\":\"T01\",\"item\":\"latte\",\"qty\":1}",
  "json": {
    "till": "T01",
    "item": "latte",
    "qty": 1
  },
  "headers": {
    "Content-Type": "application/json",
    ...
  },
  ...
}
```

The `"json"` field confirms the server correctly parsed the JSON body. The `"data"` field shows the raw body string.

## 3. HTTP/1.1 vs HTTP/2: loading 10 resources

| Factor | HTTP/1.1 | HTTP/2 |
|---|---|---|
| TCP connections | 6 (browser limit per domain) | 1 |
| TLS handshakes | 6 | 1 |
| Round trips to first byte | 2 × 6 = 12 RTTs (6 TCP + 6 TLS) | 2 RTTs (1 TCP + 1 TLS) |
| Request queuing | Requests 7–10 wait for a free connection | All 10 sent simultaneously as streams |
| Total latency for 10 resources (100 ms RTT) | ~300–400 ms (TCP+TLS per connection) | ~200 ms (single TCP+TLS) |

**Head-of-line blocking**: in HTTP/1.1, if resource 3 is slow, resources 4–6 on that connection wait. In HTTP/2, each stream is independent; a slow response on stream 3 does not delay streams 4–6. Result: HTTP/2 is faster for resource-rich pages, with the improvement proportional to the number of parallel resources.

## Marking notes

- Annotation must correctly identify request line (not just "headers"), blank line separator, and status line.
- POST command must include `-H "Content-Type: application/json"` and `-d` with JSON; response `"json"` field must be identified.
- Comparison table must include TCP connections, TLS handshakes, and round trips; numbers should be in the right ballpark.
