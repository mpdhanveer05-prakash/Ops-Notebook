# C17-L16 — Application Load Balancer: Knowledge Check Hints

**Q1 hint:** Listener rules are ordered by a *priority number*. Lower number = evaluated first. What happens when a request matches a rule? Does the ALB keep checking the remaining rules?

**Q2 hint:** The ALB reads and routes based on HTTP headers and paths. The NLB doesn't see HTTP at all — it only sees TCP/IP packets. What capabilities does that difference unlock for each?

**Q3 hint:** An ALB+ACM certificate is not stored on the EC2 instances. When ACM renews the certificate, where does it place the new cert? Does a human need to do anything?

**Q4 hint:** A target starts in `initial` state and must become `healthy` before receiving traffic. `healthy-threshold-count=2` means how many consecutive *passing* health checks are required?

**Q5 hint:** Deregistration delay = time the ALB waits for in-flight requests to complete before the target is fully removed. How long does a typical REST API request take? Does a 300-second wait make sense for millisecond requests?

**Q6 hint:** An LCU measures *four dimensions* simultaneously. The ALB charges for the highest one. If your workload is I/O-heavy (many bytes transferred) but has few connections, which dimension drives the LCU charge?

**Q7 hint:** ALB path patterns are case-sensitive and use `*` as a wildcard. Does `*` match slashes? So does `/api/*` match `/api/v1/orders`?

**Q8 hint:** Duration-based stickiness uses an `AWSALB` cookie set by the *load balancer* (not the app). How does the ALB know which target to send the next request to — is the target ID encoded in the cookie?
