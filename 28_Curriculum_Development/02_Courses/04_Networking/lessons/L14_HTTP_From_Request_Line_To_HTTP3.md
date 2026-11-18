---
id: C04-L14
title: "HTTP from request line to HTTP/3"
course: C04
module: C04-M5
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB14
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# HTTP from request line to HTTP/3

## 1. Lesson introduction

The Brewbase till sends `POST /orders HTTP/1.1\r\nHost: api.brewbase.test\r\n...`. The API server receives it, processes the order, and responds `HTTP/1.1 201 Created`. That is HTTP: a simple request-response text protocol running over TCP (or QUIC for HTTP/3). Every web browser, every REST API client, every curl command uses it.

HTTP has evolved from HTTP/1.1 (sequential requests over one TCP connection, 1997) to HTTP/2 (multiplexed streams, header compression, 2015) to HTTP/3 (QUIC, runs over UDP, 2022). Understanding HTTP is prerequisite to: debugging APIs, configuring reverse proxies (C04-L19), understanding TLS (C04-L15), and reading access logs.

## 2. Prerequisites

- C04-L11: TCP — HTTP/1.1 and HTTP/2 run over TCP.
- C04-L12: DNS — the browser resolves the hostname before connecting.
- C04-L15 (concurrent or after): TLS — HTTPS wraps HTTP in TLS.

## 3. Learning objectives

After this lesson you will be able to:

1. **Read** an HTTP/1.1 request and response and identify each part.
2. **Explain** the purpose of common HTTP methods, status codes and headers.
3. **Describe** the differences between HTTP/1.1, HTTP/2 and HTTP/3.
4. **Use** `curl -v` to inspect HTTP request and response headers.
5. **Explain** how HTTP/2 multiplexing reduces latency.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **HTTP** | HyperText Transfer Protocol — the application-layer protocol for the web |
| **Request** | A message from client to server: method, path, headers, optional body |
| **Response** | A message from server to client: status code, headers, optional body |
| **Method** | The action: GET, POST, PUT, DELETE, PATCH, HEAD, OPTIONS |
| **Status code** | A 3-digit code indicating the result: 200 OK, 201 Created, 404 Not Found |
| **Header** | A key-value metadata field in a request or response |
| **Body** | Optional payload: JSON, HTML, binary |
| **Keep-alive** | HTTP/1.1 feature reusing the TCP connection for multiple requests |
| **Multiplexing** | HTTP/2 feature sending multiple requests concurrently on one connection |
| **QUIC** | The UDP-based transport used by HTTP/3 |
| **Content-Type** | A header identifying the body's format: `application/json`, `text/html` |
| **Host header** | Required in HTTP/1.1; tells the server which virtual host is being requested |

### 4.2 HTTP/1.1 request and response

An HTTP/1.1 request is plain text:

```
POST /orders HTTP/1.1\r\n
Host: api.brewbase.test\r\n
Content-Type: application/json\r\n
Content-Length: 47\r\n
Authorization: Bearer eyJ...\r\n
\r\n
{"item":"espresso","quantity":2,"table":7}
```

Parts:
- **Request line**: method (`POST`), path (`/orders`), HTTP version (`HTTP/1.1`).
- **Headers**: key-value pairs, one per line, terminated by `\r\n`.
- **Empty line**: `\r\n` on its own separates headers from body.
- **Body**: the JSON payload.

The response:

```
HTTP/1.1 201 Created\r\n
Content-Type: application/json\r\n
Content-Length: 29\r\n
\r\n
{"id":"ord-42","status":"ok"}
```

Parts: **status line** (version, code, reason phrase), headers, empty line, body.

### 4.3 HTTP methods

| Method | Idempotent | Safe | Typical use |
|---|---|---|---|
| **GET** | Yes | Yes | Retrieve a resource |
| **POST** | No | No | Create a resource or trigger an action |
| **PUT** | Yes | No | Replace a resource entirely |
| **PATCH** | No | No | Update part of a resource |
| **DELETE** | Yes | No | Remove a resource |
| **HEAD** | Yes | Yes | Like GET but no body (check if resource exists, get headers) |
| **OPTIONS** | Yes | Yes | Query allowed methods; used in CORS preflight |

**Idempotent**: repeating the same request has the same effect as one (PUT, DELETE, GET). **Safe**: has no side effects (GET, HEAD). POST is neither — sending it twice creates two orders.

### 4.4 Status codes

| Range | Meaning | Examples |
|---|---|---|
| 1xx | Informational | `100 Continue` |
| 2xx | Success | `200 OK`, `201 Created`, `204 No Content` |
| 3xx | Redirection | `301 Moved Permanently`, `302 Found`, `304 Not Modified` |
| 4xx | Client error | `400 Bad Request`, `401 Unauthorized`, `403 Forbidden`, `404 Not Found`, `429 Too Many Requests` |
| 5xx | Server error | `500 Internal Server Error`, `502 Bad Gateway`, `503 Service Unavailable`, `504 Gateway Timeout` |

**502 vs 504**: 502 Bad Gateway means the reverse proxy received an invalid response from the upstream. 504 Gateway Timeout means the upstream did not respond in time. Both indicate a problem with the upstream server or the connection to it.

### 4.5 Important headers

| Header | Direction | Purpose |
|---|---|---|
| `Host` | Request | Virtual hosting — required in HTTP/1.1 |
| `Content-Type` | Both | Body format: `application/json`, `text/html; charset=utf-8` |
| `Content-Length` | Both | Body size in bytes |
| `Authorization` | Request | Credentials: `Bearer <token>`, `Basic <base64>` |
| `Accept` | Request | Formats client can handle: `application/json` |
| `Cache-Control` | Both | Caching instructions: `no-cache`, `max-age=3600` |
| `Connection` | Both | `keep-alive` or `close` |
| `Transfer-Encoding` | Response | `chunked` — body sent in pieces without prior Content-Length |
| `Location` | Response | URL for redirects (3xx) or created resource (201) |
| `X-Request-ID` | Both | Correlation ID for distributed tracing |

### 4.6 HTTP/1.1 → HTTP/2 → HTTP/3

**HTTP/1.1** (RFC 7230, 1997/updated 2014):
- One request at a time per TCP connection (head-of-line blocking).
- Mitigated by opening 6 parallel TCP connections per domain (browsers do this).
- Keep-alive reuses the connection; no overhead per request except waiting for the response.

**HTTP/2** (RFC 7540, 2015):
- Multiplexing: multiple **streams** on one TCP connection, fully interleaved.
- Header compression (HPACK): repetitive headers compressed across requests.
- Binary framing: not plain text; more efficient to parse.
- Server push: server can send resources before the client asks.
- Eliminates the need for 6 parallel connections; reduces TLS handshake overhead.

**HTTP/3** (RFC 9114, 2022):
- Runs over **QUIC** (RFC 9000), which uses UDP instead of TCP.
- QUIC builds in TLS 1.3 at the transport level (0-RTT available).
- Eliminates TCP head-of-line blocking at the transport layer (each stream is independent in QUIC).
- Faster connection establishment: QUIC 1-RTT handshake (vs TCP 3-way + TLS 1.3 1-RTT = 2 RTTs total).
- Used by all major browsers and cloud CDNs.

## 5. Architecture and working principles

```mermaid
%% C04-D15
graph TD
    subgraph "HTTP/1.1 (TCP)"
        H1["Request 1 → wait → Response 1\nRequest 2 → wait → Response 2\nSerial; head-of-line blocking"]
    end

    subgraph "HTTP/2 (TCP + TLS)"
        H2["Stream 1: Req1 ──────── Resp1\nStream 2:   Req2 ─── Resp2\nStream 3:     Req3 ──────── Resp3\nMultiplexed on ONE TCP connection"]
    end

    subgraph "HTTP/3 (QUIC = TLS 1.3 over UDP)"
        H3["Stream 1: Req1 ── Resp1 (independent)\nStream 2: Req2 ─── Resp2 (independent)\nPacket loss on stream 2 does NOT block stream 1"]
    end

    H1 --> H2
    H2 --> H3
```

## 6. Real-world engineering examples

**Brewbase scenario**: The orders API uses HTTP/2. When a till submits an order and simultaneously checks inventory, both requests travel concurrently over one TLS connection to the API gateway. Without HTTP/2, the inventory check would wait behind the order submission. HTTP/2 reduces average page-load time for the management dashboard by ~40% (fewer TCP connections, less TLS overhead).

**DevOps scenario — 502 from NGINX**: The Brewbase deployment uses NGINX as a reverse proxy (C04-L19). When NGINX starts returning `502 Bad Gateway`, the first step is checking NGINX's access log: `tail -f /var/log/nginx/access.log`. The status code distinguishes: 502 (upstream responded but with garbage) suggests a crashed app; 504 (timeout) suggests the app is running but slow. The second step: `curl -v http://localhost:3000/health` directly on the upstream to bypass NGINX.

## 7. Technical demonstration

```bash
# Inspect HTTP headers with curl
curl -v https://example.com/ 2>&1 | head -40

# POST a JSON request (mimics the till's order API call)
curl -v -X POST https://api.brewbase.test/orders \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer test-token-123" \
  -d '{"item":"espresso","quantity":2}' 2>&1

# Show only response headers
curl -sI https://example.com | head -15

# Force HTTP/1.1
curl --http1.1 -v https://example.com/ 2>&1 | grep "< "

# Force HTTP/2
curl --http2 -v https://example.com/ 2>&1 | grep "^< "

# Show HTTP/3 (requires curl with QUIC support)
curl --http3 -v https://cloudflare.com/ 2>&1 | head -20

# Check status code only
curl -o /dev/null -s -w "%{http_code}\n" https://example.com
```

## 8. Hands-on lab

**Lab C04-LAB14**: Start the Brewbase orders API (or a simple Flask/Node server), send requests with `curl -v`, capture with `tcpdump` to observe HTTP headers, test HTTP/2 with `curl --http2`, and compare the number of TCP connections for HTTP/1.1 vs HTTP/2 by loading a resource-heavy page. See `labs/LAB14_HTTP_Requests_And_Versions/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `400 Bad Request` | Malformed request (missing Host, bad JSON) | Add `-H "Host: ..."` to curl; validate JSON |
| `401 Unauthorized` | Missing or invalid auth token | Check Authorization header format; refresh token |
| `403 Forbidden` | Authenticated but not authorised | Check permissions; check path |
| `404 Not Found` | Wrong path or method | Check API documentation; verify path spelling |
| `502 Bad Gateway` | Upstream crashed or returned bad response | Check upstream logs and health; restart if needed |
| `504 Gateway Timeout` | Upstream too slow | Check upstream processing time; increase proxy timeout |
| Body missing / truncated | Wrong Content-Length | Let the library set Content-Length; use chunked encoding for streaming |
| `curl: (56) OpenSSL SSL_read: ...` | TLS error (C04-L15 problem) | Check certificate chain; check TLS version compatibility |

## 10. Best practices

1. Always set `Content-Type` and `Accept` headers on API requests; never rely on defaults.
2. Use appropriate HTTP methods: `GET` for reads, `POST` to create, `PUT`/`PATCH` to update, `DELETE` to remove.
3. Use correlation IDs (`X-Request-ID`) in all requests to enable distributed tracing across microservices.
4. Return `201 Created` with a `Location` header on successful resource creation; return `202 Accepted` for async operations.
5. Enable HTTP/2 on your reverse proxy — it costs nothing on the server side and reduces latency for multi-resource pages.
6. Use `curl -v` (verbose) during development to see every header; use `-s -o /dev/null -w "%{http_code}"` in scripts to check status codes.
7. Log every request with method, path, status code, response time and request ID in structured JSON format.

## 11. Knowledge check

1. Which HTTP method is both safe AND idempotent?
   - **a) GET** ★
   - b) POST
   - c) PUT
   - d) DELETE

2. What does a `502 Bad Gateway` status code indicate?
   - a) The client sent a malformed request
   - **b) The reverse proxy received an invalid response from the upstream server** ★
   - c) The server is temporarily unavailable
   - d) Authentication failed

3. Which header is mandatory in every HTTP/1.1 request?
   - a) Content-Type
   - b) Authorization
   - **c) Host** ★
   - d) Accept

4. What is the main advantage of HTTP/2 multiplexing over HTTP/1.1?
   - a) HTTP/2 uses less CPU
   - b) HTTP/2 is text-based for readability
   - **c) Multiple requests can be sent concurrently on one TCP connection, eliminating head-of-line blocking** ★
   - d) HTTP/2 supports larger headers

5. What transport protocol does HTTP/3 use?
   - a) TCP
   - b) TCP with TLS
   - **c) QUIC (which runs over UDP)** ★
   - d) UDP without encryption

6. What does `curl -v` do?
   - a) Increases the number of connections
   - b) Forces HTTP/1.1
   - **c) Shows the full request and response headers** ★
   - d) Enables HTTPS

7. A REST API receives `POST /orders` and creates an order. What is the correct success status code?
   - a) 200 OK
   - **b) 201 Created** ★
   - c) 204 No Content
   - d) 202 Accepted

8. What does the `Content-Length` header tell the receiver?
   - a) The number of headers in the message
   - b) The maximum allowed body size
   - **c) The size of the message body in bytes** ★
   - d) The compression ratio

## 12. Practical assignment

1. Using `curl -v`, send an HTTP GET to `https://httpbin.org/get`. Annotate the output: identify the request line, each request header, the status line, each response header, and the body. Count the total bytes of headers vs body.
2. Send a `POST` to `https://httpbin.org/post` with a JSON body `{"till":"T01","item":"latte","qty":1}`. Show the full curl command. Verify the response contains your JSON in the `json` field.
3. Explain the performance difference between loading a page with 10 resources over HTTP/1.1 vs HTTP/2 in terms of TCP connections, round trips, and TLS handshakes.

## 13. Lesson summary

HTTP is the application-layer protocol of the web and REST APIs. An HTTP/1.1 request has a request line (method, path, version), headers, and an optional body. Status codes indicate success (2xx), redirection (3xx), client error (4xx), or server error (5xx). HTTP/2 adds multiplexing (multiple streams on one TCP connection) and header compression. HTTP/3 runs over QUIC (UDP), eliminating both TCP and transport-layer head-of-line blocking. `curl -v` is the essential debugging tool. Understanding HTTP is required for reverse proxy configuration, API debugging, TLS setup and load balancer tuning.

## 14. Further learning

- RFC 9110: HTTP Semantics (the unified 2022 HTTP standard).
- RFC 9113: HTTP/2.
- RFC 9114: HTTP/3.
- RFC 9000: QUIC transport.
- MDN Web Docs: HTTP reference — comprehensive and practical.
- C04-L15: TLS — HTTP is almost always wrapped in TLS in production.
- C04-L19: NGINX as a reverse proxy — where HTTP meets infrastructure.
