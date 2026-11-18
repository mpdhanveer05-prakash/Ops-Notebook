# C04-L14 Knowledge check: answers

1. **a) GET.** GET is safe (no side effects) and idempotent (repeating it has the same result). HEAD is also both, but was not an option. PUT and DELETE are idempotent but not safe (they modify or remove resources). POST is neither safe nor idempotent.

2. **b) The reverse proxy received an invalid response from the upstream server.** 502 Bad Gateway means the proxy (NGINX, HAProxy, ALB) could contact the upstream but received a response it could not parse — typically the upstream crashed mid-response or returned a non-HTTP response. 503 means the upstream is unavailable; 504 means the upstream timed out.

3. **c) Host.** HTTP/1.1 introduced virtual hosting (one server IP, multiple domains). The `Host` header tells the server which domain the request is for. Without it, the server cannot serve the correct virtual host. RFC 7230 makes it mandatory.

4. **c) Multiple requests can be sent concurrently on one TCP connection, eliminating head-of-line blocking.** HTTP/1.1 must wait for a response before sending the next request on the same connection. HTTP/2 streams are independent; request N does not wait for request N-1. This is especially important for pages with many small resources (CSS, JS, images).

5. **c) QUIC (which runs over UDP).** HTTP/3 uses QUIC as its transport. QUIC is a transport-layer protocol built on UDP that incorporates TLS 1.3, flow control and stream multiplexing. Because each QUIC stream is independent, a lost UDP packet only blocks its own stream — not all streams (which is what happens with TCP-based HTTP/2).

6. **c) Shows the full request and response headers.** `curl -v` (verbose) prints the request headers prefixed with `>` and response headers prefixed with `<`. It also shows the TLS handshake details when connecting over HTTPS. Essential for API debugging.

7. **b) 201 Created.** When a POST request successfully creates a new resource, the correct response is 201 with a `Location` header pointing to the new resource's URL. 200 OK is for successful GETs or updates; 204 No Content is for DELETEs or updates that return no body; 202 Accepted is for async operations that have not yet completed.

8. **c) The size of the message body in bytes.** The receiver uses Content-Length to know when the body ends (and not to read more bytes into the next response). Without it, the receiver must use `Transfer-Encoding: chunked` or close the connection to delimit the body.
