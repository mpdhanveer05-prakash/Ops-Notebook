---
id: C17-L16
title: "Elastic Load Balancing"
course: C17
module: C17-M4
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

## 1. Lesson introduction

The Application Load Balancer (ALB) is an HTTP/HTTPS Layer 7 load balancer that routes incoming requests to EC2 instances, ECS tasks, Lambda functions, or IP addresses based on listener rules. For Brewbase, the ALB is the single ingress point for all external traffic: it terminates HTTPS using an ACM certificate, redirects HTTP to HTTPS, routes `/api/*` requests to the orders-api target group, and routes `/` to the frontend target group.

This lesson covers ALB architecture, listener rules, target groups, health checks, ACM certificate integration, and sticky sessions.

## 2. Prerequisites

- Completed C17-L06 (VPC with public subnets for the ALB)
- Completed C17-L08 (security groups for ALB → app routing)
- Completed C17-L11 (EC2 instances and ASGs as ALB targets)

## 3. Learning objectives

- Create an ALB in public subnets and configure HTTPS termination with an ACM certificate
- Write listener rules that route requests by path pattern to different target groups
- Configure health checks and understand how they affect target registration
- Enable sticky sessions (session affinity) for stateful applications

## 4. Conceptual explanation

### ALB vs NLB vs CLB

| Load balancer | Layer | Protocol | Use case |
|---|---|---|---|
| ALB (Application) | L7 HTTP | HTTP, HTTPS, gRPC, WebSocket | Web apps, microservices with path/header routing |
| NLB (Network) | L4 TCP/UDP | TCP, UDP, TLS | High-performance, low latency, static IP, non-HTTP |
| CLB (Classic) | L4/L7 | HTTP, HTTPS, TCP | Legacy; do not use for new workloads |

### ALB components

1. **ALB (the load balancer itself)**: deployed in two or more public subnets across AZs. Each AZ has an ALB node. DNS resolves to all nodes.

2. **Listener**: a port/protocol combination that the ALB listens on (`:443 HTTPS`, `:80 HTTP`). Each listener has an ordered list of rules.

3. **Listener rule**: an ordered set of conditions and actions:
   - Conditions: path pattern (`/api/*`), host header (`api.brewbase.io`), HTTP method, query string, source IP, header value
   - Actions: forward to target group, redirect, return fixed response, authenticate (Cognito/OIDC)

4. **Target group**: a group of targets (EC2, ECS tasks, Lambda, IP) with a health check. The ALB forwards traffic to healthy targets using the round-robin algorithm (default) or least-outstanding-requests.

5. **Health check**: the ALB periodically sends HTTP(S) requests to each target. Targets that fail N consecutive checks are removed from the rotation and not sent traffic until they recover.

### HTTPS termination with ACM

The ALB terminates HTTPS at the listener, then forwards requests to targets over HTTP (or HTTPS if end-to-end encryption is required). ACM (AWS Certificate Manager) provides free TLS certificates for domains you own. The certificate is attached to the HTTPS listener; ALB handles the TLS handshake.

**HTTP to HTTPS redirect**: the `:80` listener has a single rule with action `redirect` to `https://#{host}:443/#{path}?#{query}` with status code 301. This is a built-in ALB action requiring no application code.

### Sticky sessions

By default, the ALB distributes requests across all healthy targets using round-robin. Sticky sessions (session affinity) pin a client to a specific target for the duration of the cookie:
- **Application-based stickiness**: the target generates the cookie; the ALB forwards it to the client
- **Duration-based stickiness**: the ALB generates an `AWSALB` cookie with a configurable duration (1 second to 7 days)

For Brewbase, the WebSocket target group uses duration-based stickiness (1 day) because WebSocket connections must stay on the same instance.

### Key terms

| Term | Definition |
|---|---|
| ALB | Application Load Balancer — Layer 7, HTTP/HTTPS, path-based routing |
| Listener | A port/protocol combination the ALB processes; contains ordered rules |
| Listener rule | A condition + action pair; rules are evaluated in order; the first matching rule wins |
| Target group | A named group of targets with a health check protocol, port, and threshold |
| Health check | Periodic HTTP request from ALB to each target; unhealthy targets are removed from rotation |
| Sticky session | A cookie mechanism that routes a client's repeated requests to the same target |
| ACM | AWS Certificate Manager — free TLS certificate provisioning for ALB, CloudFront, API Gateway |
| Deregistration delay | Time the ALB waits before removing a target from rotation after deregistration (default 300s) |

## 5. Architecture and working principles

```mermaid
%% C17-D08 — ALB request flow: listener rules, target groups, health checks, and stickiness
flowchart TD
    Client["Client\n(browser / mobile)"]
    ACM["ACM Certificate\n*.brewbase.io"]
    ALB["ALB\nap-south-1\n(public subnets)"]
    ListenerHTTPS["Listener :443\nSSL termination"]
    ListenerHTTP["Listener :80\nRedirect to HTTPS"]
    Rule1["Rule: /api/*\n→ TG-API"]
    Rule2["Rule: /ws/*\n→ TG-WS"]
    RuleDefault["Default: /*\n→ TG-Frontend"]
    TGAPI["Target Group: TG-API\nEC2 / ECS\nHealth: GET /health 200"]
    TGWS["Target Group: TG-WS\nEC2 (WebSocket)\nStickiness: 1 day"]
    TGFront["Target Group: TG-Frontend\nEC2 / ECS\nHealth: GET / 200"]

    Client -->|"HTTPS :443"| ALB
    Client -->|"HTTP :80"| ALB
    ALB --> ListenerHTTP
    ListenerHTTP -->|"301 redirect"| Client
    ALB --> ACM
    ALB --> ListenerHTTPS
    ListenerHTTPS --> Rule1
    ListenerHTTPS --> Rule2
    ListenerHTTPS --> RuleDefault
    Rule1 --> TGAPI
    Rule2 --> TGWS
    RuleDefault --> TGFront
```

## 6. Real-world engineering examples

**Zero-downtime deployment with deregistration delay**: To deploy a new version of the Brewbase orders-api, the deployment pipeline deregisters the current ECS tasks from the target group. The ALB waits 30 seconds (deregistration delay reduced from the default 300s for a stateless API) before stopping traffic to them. During this period, in-flight requests complete. New ECS tasks register with the target group and pass health checks before the old tasks are terminated, ensuring zero dropped requests.

**Path-based routing replaces a separate proxy**: Before the ALB, Brewbase used an nginx reverse proxy on each instance to route `/api` and `/ws` requests. The ALB's listener rules eliminate this application-level routing: the ALB itself routes by path, and each target group contains only the appropriate backend instances. This reduces latency (one fewer network hop) and removes nginx as a single point of failure.

## 7. Technical demonstration

```bash
# Assume VPC variables from LAB06: $VPC_ID, $PUB_A, $PUB_B, $SG_ALB, $SG_APP

# Create target group for the API
TG_API=$(aws elbv2 create-target-group \
  --name brewbase-api-tg \
  --protocol HTTP \
  --port 3000 \
  --vpc-id $VPC_ID \
  --target-type instance \
  --health-check-protocol HTTP \
  --health-check-path /health \
  --health-check-interval-seconds 30 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "API TG: $TG_API"

# Create target group for the frontend
TG_FRONT=$(aws elbv2 create-target-group \
  --name brewbase-frontend-tg \
  --protocol HTTP \
  --port 80 \
  --vpc-id $VPC_ID \
  --target-type instance \
  --health-check-protocol HTTP \
  --health-check-path / \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)
echo "Frontend TG: $TG_FRONT"

# Create the ALB in public subnets
ALB_ARN=$(aws elbv2 create-load-balancer \
  --name brewbase-alb \
  --subnets $PUB_A $PUB_B \
  --security-groups $SG_ALB \
  --scheme internet-facing \
  --type application \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text \
  --profile brewbase-lab)
echo "ALB: $ALB_ARN"

ALB_DNS=$(aws elbv2 describe-load-balancers \
  --load-balancer-arns $ALB_ARN \
  --query 'LoadBalancers[0].DNSName' --output text \
  --profile brewbase-lab)
echo "ALB DNS: $ALB_DNS"

# Create HTTP listener (redirect to HTTPS)
aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN \
  --protocol HTTP \
  --port 80 \
  --default-actions '[{
    "Type": "redirect",
    "RedirectConfig": {
      "Protocol": "HTTPS",
      "Port": "443",
      "StatusCode": "HTTP_301"
    }
  }]' \
  --profile brewbase-lab

# (For HTTPS listener, attach an ACM certificate ARN)
# CERT_ARN=$(aws acm list-certificates --query 'CertificateSummaryList[0].CertificateArn' --output text --profile brewbase-lab)
# aws elbv2 create-listener \
#   --load-balancer-arn $ALB_ARN --protocol HTTPS --port 443 \
#   --certificates CertificateArn=$CERT_ARN \
#   --default-actions Type=forward,TargetGroupArn=$TG_FRONT \
#   --profile brewbase-lab

# Register an instance with the API target group
aws elbv2 register-targets \
  --target-group-arn $TG_API \
  --targets Id=$INSTANCE_ID,Port=3000 \
  --profile brewbase-lab

# Check health
aws elbv2 describe-target-health \
  --target-group-arn $TG_API \
  --query 'TargetHealthDescriptions[*].{Target:Target.Id,State:TargetHealth.State,Description:TargetHealth.Description}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB16 — Deploy the Brewbase ALB with path routing and health checks](../labs/LAB16_Deploy_the_Brewbase_ALB/README.md) for the full instructions.

Lab summary:
- Create two target groups (API on :3000, frontend on :80) with health checks
- Create an ALB in the public subnets with an HTTP→HTTPS redirect listener
- Add a second listener with path-based routing rules
- Register instances from the lab ASG and verify health checks pass
- Reduce deregistration delay to 30 seconds and explain why

## 9. Common mistakes and troubleshooting
- **ALB in private subnets**: an internet-facing ALB requires subnets with a route to an Internet Gateway. If placed in private subnets, the ALB is provisioned but not reachable from the internet. Use public subnets for internet-facing ALBs.
- **Security group missing inbound rule for health checks**: the ALB health checks originate from the ALB nodes' private IPs, not from the internet. The app security group (`SG_APP`) must allow inbound from `SG_ALB` on the application port (not 0.0.0.0/0). Without this, health checks fail and targets are marked unhealthy.
- **Health check path returning non-200**: if the app's health endpoint returns a redirect (301) or authentication error (401), the ALB marks the target unhealthy. Health check paths must return exactly the codes specified in `--matcher` (default: 200). Configure the health endpoint to return 200 without authentication.
- **Not reducing deregistration delay for stateless APIs**: the default deregistration delay is 300 seconds (5 minutes). For stateless APIs where in-flight requests complete in under 1 second, 300 seconds of drain time means 5-minute deployments. Reduce to 30 seconds for stateless workloads.
- **ALB access logs not enabled**: ALB access logs (stored in S3) record every request including client IP, latency, target, response code, and bytes. They are disabled by default. Enable them for security audit and performance analysis.

## 10. Best practices

- **Always use the HTTP→HTTPS redirect listener**: never accept unencrypted traffic in production. The ALB's built-in redirect action handles this without application code.
- **Configure health checks tightly**: set a short health check path (`/health`), short intervals (10–30 seconds), and reasonable thresholds (2 healthy / 3 unhealthy). A slow or broad health check delays scale-out responsiveness.
- **Enable ALB access logs to S3**: these are essential for debugging latency issues, 5xx errors, and security investigations. Store them in the centralized log bucket with 90-day retention.
- **Use path-based routing to consolidate ALBs**: a single ALB can serve multiple services via listener rules (`/api/*` → API, `/` → frontend). This reduces ALB costs (one ALB at $0.008/LCU/hour instead of multiple) and simplifies DNS.
- **Set deregistration delay per target group**: stateless APIs benefit from a low delay (10–30s); stateful long-running connections (WebSocket, long polls) need a higher delay matching the maximum session duration.

## 11. Knowledge check

1. **What is a listener rule, and in what order are rules evaluated?**

<details><summary>Answer</summary>
A listener rule is a condition + action pair attached to an ALB listener. Rules have a numeric priority (1–50000, lower = higher priority). When a request arrives, the ALB evaluates rules in priority order and executes the action of the first matching rule. If no rule matches, the default rule (created automatically) is used. Rule conditions can match on path pattern, host header, HTTP method, query string, source IP, and HTTP headers.
</details>

2. **What is the difference between an ALB and an NLB? When would you choose an NLB for Brewbase?**

<details><summary>Answer</summary>
ALB (Layer 7): understands HTTP/HTTPS, routes by path/header/host, terminates TLS, can inspect and modify HTTP headers. NLB (Layer 4): forwards TCP/UDP packets without HTTP awareness, provides ultra-low latency (~100µs vs ~1ms), supports static Elastic IPs, and can handle millions of connections per second. For Brewbase, choose NLB for: (a) the RabbitMQ management port (5672 — not HTTP), (b) a service requiring a static IP for allowlisting by a third-party payment gateway, or (c) the WebSocket service if sub-millisecond latency is required. For web traffic (HTTP/HTTPS), ALB's path routing and ACM integration make it the right choice.
</details>

3. **How does ACM certificate renewal work with an ALB HTTPS listener?**

<details><summary>Answer</summary>
ACM certificates for domains validated via DNS or email auto-renew 60 days before expiry. Because the certificate is attached to the ALB listener (not installed on EC2 instances), renewal is completely automated — ACM rotates the certificate on the ALB listener with zero downtime and no manual steps. This is one of the key advantages of ALB + ACM over managing certificates on EC2 instances (where renewal requires rotating files and restarting web servers).
</details>

4. **A health check is configured with `healthy-threshold-count=2` and `unhealthy-threshold-count=3`. A new target is registered. When does it start receiving traffic?**

<details><summary>Answer</summary>
A newly registered target starts in the `initial` state. It must pass 2 consecutive health checks before transitioning to `healthy` and receiving traffic. With the default interval of 30 seconds, this takes at least 60 seconds (2 × 30s). Until both checks pass, the target receives no requests. This delay can cause issues with fast ASG scale-out events if the health check interval is too long — reduce to 10 seconds for faster target registration in auto-scaling scenarios.
</details>

5. **What is the deregistration delay, and why should it be reduced for the Brewbase orders-api?**

<details><summary>Answer</summary>
The deregistration delay (also called connection draining) is the time the ALB waits after a target is deregistered before it stops sending it traffic. During this period, in-flight requests complete normally. The default is 300 seconds. For the stateless Brewbase orders-api (each HTTP request is independent), in-flight requests complete in milliseconds. Waiting 300 seconds means deployment pipeline steps take 5+ minutes unnecessarily. Reduce to 30 seconds: enough time for any in-flight request to complete while keeping deployments fast.
</details>

6. **What is an ALB Listener Capacity Unit (LCU), and why does it matter for cost?**

<details><summary>Answer</summary>
An LCU is a unit of ALB capacity measuring across four dimensions simultaneously: new connections per second (25/LCU), active connections (3000/LCU), bytes processed per hour (1 GB/LCU), and rule evaluations per second (1000/LCU). ALB pricing is $0.008/LCU-hour. The ALB charges the LCU dimension with the highest measured usage each hour. For Brewbase's modest traffic, the typical cost is 2–5 LCU-hours/hour. Very high-traffic workloads should provision ahead using ALB Capacity Units to avoid capacity throttling.
</details>

7. **A listener rule has `path-pattern: /api/*`. Which of these paths match: `/api/orders`, `/api/`, `/API/orders`, `/app/orders`?**

<details><summary>Answer</summary>
Matches: `/api/orders` (matches `/api/*`), `/api/` (matches `/api/*` — `*` matches zero or more characters). Does NOT match: `/API/orders` (ALB path patterns are case-sensitive by default), `/app/orders` (prefix `/app` does not match `/api`). To match case-insensitively, you would need two separate rules or a custom header condition. Note that `*` matches any sequence including slashes, so `/api/*` matches `/api/v1/orders/123`.
</details>

8. **What is sticky session duration-based stickiness, and how does it work with the AWSALB cookie?**

<details><summary>Answer</summary>
Duration-based stickiness uses an `AWSALB` cookie set by the ALB (not the application). When a client makes a request, the ALB selects a target, forwards the request, and sets an `AWSALB` cookie in the response with the encoded target identifier and the configured expiry (1 second to 7 days). On subsequent requests, the ALB reads the `AWSALB` cookie and routes to the same target. If the target becomes unhealthy, the ALB routes to a new target and updates the cookie. It is appropriate for stateful connections like WebSocket where the protocol requires the same server.
</details>

## 12. Practical assignment

1. Create two target groups: `brewbase-api-tg` (port 3000, health check `/health`) and `brewbase-frontend-tg` (port 80, health check `/`)
2. Create an internet-facing ALB in the two public subnets with `SG_ALB`
3. Create an HTTP :80 listener with an HTTP_301 redirect to HTTPS
4. Register one instance in each target group and confirm health check passes
5. Set deregistration delay to 30 seconds on `brewbase-api-tg` and explain why

## 13. Lesson summary

- ALBs operate at Layer 7 (HTTP/HTTPS), route by path/host/header, and terminate TLS; NLBs operate at Layer 4 (TCP/UDP) for lower latency and static IPs
- Listener rules are evaluated in priority order; the first matching rule wins
- ACM certificates on ALB auto-renew with zero downtime
- Health checks must pass 2 consecutive times before a target receives traffic; tune the interval and thresholds for your ASG's scale-out speed
- Deregistration delay should be set per target group based on session statefulness

## 14. Further learning

- [ALB User Guide](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/introduction.html) — Listeners, target groups, routing algorithms
- [ALB Listener Rules](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-update-rules.html) — Condition types and action types
- [ACM Certificate Renewal](https://docs.aws.amazon.com/acm/latest/userguide/managed-renewal.html) — Automatic renewal with DNS and email validation
- [ALB Access Logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-access-logs.html) — Format, S3 storage, Athena queries
- [Sticky Sessions](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/sticky-sessions.html) — Duration-based vs application-based stickiness
