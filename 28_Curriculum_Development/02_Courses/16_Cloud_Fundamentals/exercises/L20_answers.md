# C16-L20 Scalability and elasticity: knowledge check answers

1. **(b) Customers are randomly logged out when a second replica is added.** That means session state lives in one replica's memory, so other replicas do not know the customer. Logging to standard output (a), a health endpoint (c) and running in a container (d) are all compatible with, or helpful for, horizontal scaling.

2. **(b) Scheduled scaling.** A peak at a known time is best met by raising capacity ahead of it, so that warm-up has finished when the load arrives. Target tracking alone (a) reacts only after load has arrived. Vertical scaling after the rush (c) is backwards, and a bigger database (d) does not address the web tier.

3. **Proportional rule.** `desired = ceil(current x metric / target) = ceil(5 x 90 / 60) = ceil(7.5) = 8` replicas. (Managed services add smoothing and limits; the formula is the basic idea, and the Kubernetes horizontal pod autoscaler documents exactly this one.)

4. **Queue arithmetic.** (a) `60 / 4 = 15` workers just to keep up. (b) 18 workers process `18 x 4 = 72` messages per second; arrivals are 60 per second; surplus is `72 - 60 = 12` per second; the backlog of 900 drains in `900 / 12 = 75` seconds.

5. **Warm-up and cooldown.** Warm-up is the time a new instance needs before it is useful (boot, application start, readiness checks, cache fill); it should not be counted as capacity until it ends. Cooldown is a pause after a scaling action before the next one, so the metric can reflect the change. If the cooldown is shorter than the warm-up, the loop sees the same overload on its next look (the new capacity is not ready yet) and adds more replicas, overshooting; then the metric collapses, it scales in, and the cycle repeats: flapping and wasted cost.

6. **Oscillation.** Thresholds of 70 (out) and 65 (in) leave a dead band of only five points: adding a replica lowers the average below 65, which triggers scale-in, which raises it above 70 again. Changes: widen the gap (for example out above 70, in below 40, or use target tracking with its built-in smoothing) and lengthen the scale-in cooldown (and keep scale-out cooldown at least as long as warm-up). A condition on the per-replica load as well as the average is a further option.

7. **Safe scale-in.** (1) Remove the replica from the load balancer, or let it fail readiness, so that no new requests arrive; (2) wait for in-flight requests to finish (connection draining, a lifecycle hook or a deregistration delay, long enough for the longest normal request such as a checkout); (3) only then stop the instance. For long operations such as checkouts, make them resumable or idempotent so a retry on another replica is safe.

8. **Managed autoscaler extras.** Any three of: replaces unhealthy instances from health checks; spreads instances across zones; launches from a template or image with bootstrapping; has an explicit instance warm-up setting; drains connections or uses lifecycle hooks on scale-in; supports several policy types (target tracking, step, scheduled, predictive); has termination policies; keeps activity history and notifications. Names: EC2 Auto Scaling group (AWS), Virtual Machine Scale Set with autoscale (Azure), autoscaled managed instance group (Google Cloud); check current documentation for exact features.
