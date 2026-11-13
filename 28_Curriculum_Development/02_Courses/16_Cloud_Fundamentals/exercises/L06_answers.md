# C16-L06 Choosing a compute model for each Brewbase component: knowledge check answers

1. **(d) Function.** A function's scaling unit is one invocation. A VM scales by whole machines, a container service by copies, and Kubernetes by pods and nodes.

2. **(b) Managed service.** The decision tree sends stateful components to a managed service first, because state carries the backup, failover and patching burden. A VM is the fallback if no managed offer fits (and then you write the runbook).

3. **Cold start.** The extra delay while a new copy is created before it can answer: fetching code or image, starting the runtime, loading configuration, opening connections. Two things that lengthen it: a large package or image, and a heavy runtime or slow application start-up (also: network calls or large configuration loads at start). Scale to zero removes all warm copies when idle, so the first request after quiet time always meets a cold start.

4. **Kubernetes for everything.** Costs: operating a platform (upgrades, add-ons such as ingress and certificates, networking and policy) and needing on-call expertise; also paying for node capacity or control-plane fees. Brewbase has three stateless services and a small team, so a managed container service gives the same result with less work. Kubernetes would be justified with many services and teams, a need for portability or fine scheduling control, or an existing platform team.

5. **Function cost.** Requests per month: 3 x 3,600 x 730 = 7,884,000. Per request: 0.20 / 1,000,000 + 0.5 x 0.2 x 0.0000167 = 0.0000002 + 0.00000167 = 0.00000187. Monthly: 7,884,000 x 0.00000187 = **14.74**, slightly **more** than 14.60. At this steady rate the function has lost its advantage (break-even for these parameters is about 7.8 million requests, or about 3 requests per second), and the VM has the higher operational burden, so the choice then turns on that burden, not on price.

6. **Too many connections.** Each function copy opens its own database connection; the lunch peak creates hundreds of parallel copies and exceeds PostgreSQL's connection limit. Fixes (any two): a connection pooler or managed database proxy between the functions and PostgreSQL; a concurrency limit on the function; reusing connections across invocations within a copy; moving the steady API to a container service where a bounded pool is natural.

7. **Fifty-minute nightly job.** A scheduled container job (or a short-lived container task, or a VM that starts and stops) because it is long-running and tolerates a start-up. The function limit rules out the function model: each invocation must finish within the provider's execution time limit (check current limits; they are minutes, not 50 minutes on most products), and it would be cheapest only if it fit in that limit.

8. **Alternatives section (example).** (1) Functions for `orders-api`: rejected because the API is steady with a lunch peak (cost passes the VM break-even), has latency requirements that cold starts threaten, and would multiply database connections. (2) Managed Kubernetes: rejected because three services and three engineers do not justify the operational burden of a cluster; revisit when there are about ten services. A valid answer names two different options and gives a reason tied to the workload for each.
