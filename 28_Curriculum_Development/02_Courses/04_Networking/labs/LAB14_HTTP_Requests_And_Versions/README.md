# C04-LAB14 HTTP requests and versions

> Lesson: [C04-L14 HTTP from request line to HTTP/3](../../lessons/L14_HTTP_From_Request_Line_To_HTTP3.md) · Tier: `local` · Cost: free · About 25 minutes · Status: draft

## Objective

Use `curl -v` to send and inspect HTTP/1.1 and HTTP/2 requests. Start a local HTTP server for the Brewbase orders API stub and observe request/response exchange with tcpdump.

## Prerequisites

- C04-L14 sections 4.1–4.5.
- Internet access for httpbin.org; local test with Python fallback.
- `curl` with HTTP/2 support: `curl --version | grep HTTP2`.

## Steps

### Step 1: check curl HTTP/2 support

```bash
curl --version | grep -E "HTTP2|Features"
# If HTTP2 is not listed: sudo apt-get install -y curl
```

### Step 2: HTTP/1.1 request with verbose output

```bash
curl --http1.1 -v https://httpbin.org/get 2>&1 | head -40
```

Annotate:
- Request line (`> GET /get HTTP/1.1`)
- Request headers (`> Host:`, `> User-Agent:`, `> Accept:`)
- Blank line ending headers
- Status line (`< HTTP/1.1 200 OK`)
- Response headers
- Body

### Step 3: HTTP/2 request with verbose output

```bash
curl --http2 -v https://httpbin.org/get 2>&1 | head -40
```

Compare: the protocol identifier changes from `HTTP/1.1` to `HTTP/2`. Note the binary framing (curl shows it as text for readability).

### Step 4: POST with JSON body

```bash
curl -v -X POST https://httpbin.org/post \
  -H "Content-Type: application/json" \
  -d '{"till":"T01","item":"espresso","qty":1}' 2>&1
```

Find the `"json"` key in the response. Confirm the body was parsed as JSON.

### Step 5: local HTTP server with request/response capture

If internet is unavailable, start a local server:

```bash
# Start a simple HTTPS-capable server (plain HTTP for lab)
python3 -m http.server 8080 &

# In another terminal, capture HTTP traffic
sudo tcpdump -i lo port 8080 -A -n 2>/dev/null | grep -E "GET|POST|HTTP|Content" &

# Send a GET request
curl -v http://localhost:8080/ 2>&1
```

You should see the HTTP request and response in both curl and tcpdump output.

### Step 6: explore status codes

```bash
# 200 OK
curl -o /dev/null -s -w "Status: %{http_code}\n" https://httpbin.org/status/200

# 201 Created
curl -o /dev/null -s -w "Status: %{http_code}\n" https://httpbin.org/status/201

# 404 Not Found
curl -o /dev/null -s -w "Status: %{http_code}\n" https://httpbin.org/status/404

# 500 Internal Server Error
curl -o /dev/null -s -w "Status: %{http_code}\n" https://httpbin.org/status/500
```

### Step 7: compare connection counts

```bash
# HTTP/1.1: open connections visible during request
curl --http1.1 -v https://httpbin.org/get 2>&1 | grep -E "Connected|TLS"

# HTTP/2: same number of connections for 3 parallel requests
for i in 1 2 3; do curl --http2 -s https://httpbin.org/get -o /dev/null & done; wait
```

Use `ss -tn | grep :443` to count open connections to httpbin.org during each request type.

## Validation

1. `curl --http1.1 -v` output shows `HTTP/1.1` in both request and status lines.
2. `curl --http2 -v` output shows `HTTP/2` (or `h2`).
3. POST to httpbin.org/post returns a response with `"json"` field containing the sent object.
4. Status codes 200, 201, 404, 500 each return the expected code.
5. tcpdump on localhost shows the raw HTTP headers in the capture output.

## Cleanup

```bash
sudo pkill tcpdump
kill %% 2>/dev/null  # stop background python server
```
