# C17-L16 — Application Load Balancer: Knowledge Check Answers

1. **Listener rule evaluation**: Rules have a numeric priority (lower = evaluated first). The ALB evaluates rules in priority order and executes the first matching rule's action. If no rule matches, the default rule runs. Conditions can match path, host header, HTTP method, query string, source IP, or header values.

2. **ALB vs NLB**: ALB = Layer 7, HTTP/HTTPS, path/header routing, TLS termination. NLB = Layer 4, TCP/UDP, ultra-low latency, static Elastic IPs. For Brewbase, use NLB for: (a) RabbitMQ on port 5672 (non-HTTP), (b) services requiring a static IP for third-party allowlisting, (c) sub-millisecond WebSocket latency. Use ALB for all HTTP/HTTPS traffic.

3. **ACM auto-renewal with ALB**: ACM auto-renews certificates 60 days before expiry (DNS or email validation). The renewed certificate is automatically applied to the ALB listener with zero downtime and no manual steps — a key advantage over managing certificates on EC2 instances.

4. **New target registration timing**: A new target must pass 2 consecutive health checks (`healthy-threshold-count=2`) before receiving traffic. With 30-second intervals, this takes ≥ 60 seconds. Reduce the health check interval to 10 seconds for faster registration during ASG scale-out.

5. **Deregistration delay reduction for orders-api**: The stateless orders-api completes each HTTP request in milliseconds. The default 300-second drain time makes deployment steps take 5+ minutes unnecessarily. Reduce to 30 seconds: enough for in-flight requests to complete while keeping deployments fast.

6. **ALB LCU pricing**: An LCU measures four dimensions: new connections/sec, active connections, bytes/hr, rule evaluations/sec. The ALB charges the highest dimension's LCU count per hour at $0.008/LCU-hour. High-traffic workloads should provision ahead to avoid throttling.

7. **Path pattern matching**: `/api/orders` ✓ (matches `/api/*`); `/api/` ✓ (matches `/api/*` — `*` matches zero or more characters including empty); `/API/orders` ✗ (case-sensitive); `/app/orders` ✗ (prefix doesn't match). Note: `*` matches slashes, so `/api/*` matches `/api/v1/orders/123`.

8. **AWSALB sticky session cookie**: The ALB sets an `AWSALB` cookie encoding the target identifier with the configured expiry. Subsequent requests from the same client include the cookie and are routed to the same target. If the target fails health checks, the ALB routes to a new target and updates the cookie. Appropriate for WebSocket and stateful long-running connections.
