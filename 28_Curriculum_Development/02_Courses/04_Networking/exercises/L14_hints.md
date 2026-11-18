# C04-L14 Practical assignment: hints

<details><summary>Hint 1: annotating curl -v output</summary>

Lines starting with `>` are the request (sent by curl). Lines starting with `<` are the response (received from server). The first `>` line is the request line; subsequent `>` lines are headers. The first `<` line is the status line; subsequent `<` lines are response headers. The body appears after the blank line, without a prefix.

Count headers: `curl -v https://httpbin.org/get 2>&1 | grep -c "^[><]"`
</details>

<details><summary>Hint 2: POST with JSON body</summary>

```bash
curl -v -X POST https://httpbin.org/post \
  -H "Content-Type: application/json" \
  -d '{"till":"T01","item":"latte","qty":1}'
```

The response from httpbin.org/post echoes back the request. Look for the `"json"` key in the response body — it should contain your object.
</details>

<details><summary>Hint 3: HTTP/1.1 vs HTTP/2 connections and round trips</summary>

HTTP/1.1 for 10 resources:
- Browsers open 6 parallel TCP connections to the same domain.
- Each TCP connection: 1 RTT (SYN/ACK) + 1 RTT (TLS) = 2 RTTs before first byte.
- 10 resources over 6 connections = at least 2 "waves" of requests.

HTTP/2 for 10 resources:
- 1 TCP connection (1 RTT + 1 TLS RTT = 2 RTTs total).
- All 10 requests sent simultaneously as 10 streams.
- Lower total round trips; much less TLS overhead.
</details>
