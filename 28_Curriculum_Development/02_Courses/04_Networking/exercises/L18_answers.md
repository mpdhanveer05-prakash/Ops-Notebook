# L18 Knowledge Check — Answers

## Question 1
**Correct answer: C**
The primary purpose of a load balancer is to distribute connections across multiple backend servers. Encryption is handled by TLS (sometimes at the load balancer, but as a separate function). DNS handles name resolution. Caching is a separate proxy capability.

## Question 2
**Correct answer: B**
Least-connections tracks active (open) connections to each server and routes the next connection to the server with the smallest number. This is distinct from total historical requests, CPU usage or random selection.

## Question 3
**Correct answer: C**
Layer 7 load balancers parse the HTTP request, which gives them access to the URL path, Host header, cookies and other application-layer data. This enables content-based routing — sending `/api/` to one pool and `/static/` to another. Layer 4 only sees TCP/UDP headers and cannot read HTTP content.

## Question 4
**Correct answer: C**
Sticky sessions bind a client to a specific server. If that server becomes a hotspot (high traffic from one "sticky" client, or one server just happened to get more clients), the load balancer cannot rebalance. The pinning is based on the cookie or IP hash, not on actual server load.

## Question 5
**Correct answer: C**
When a backend fails its health check, the load balancer should stop sending new connections to it and let existing connections complete (connection draining). The remaining healthy backends absorb the traffic. Returning an immediate 503 would be wrong — there are still healthy backends available.

## Question 6
**Correct answer: C**
TLS termination means the load balancer decrypts the incoming HTTPS connection. The backend receives a plain HTTP (unencrypted) request. This centralises certificate management and allows the load balancer to read and route based on HTTP headers. Option D describes TLS pass-through, which is different.

## Question 7
**Correct answer: D**
IP hash computes a hash of the client's IP address and maps it to a backend consistently. The same IP always reaches the same server (as long as the pool size does not change). Round-robin and least-connections have no concept of client identity.

## Question 8
**Correct answer: B**
VRRP (Virtual Router Redundancy Protocol) lets two machines share a virtual IP address. One is the active owner of the IP; the other is in standby. If the active machine fails (stops sending VRRP announcements), the standby takes over the IP address within 1-2 seconds. This makes the load balancer itself highly available.
