# L20 Knowledge Check — Answers

**C17-L20 — Auto Scaling Groups and launch templates**

---

**Q1. What is the difference between minimum capacity and desired capacity in an ASG?**

Minimum capacity is the floor — the ASG will never have fewer instances than this. Desired capacity is the target the ASG tries to maintain when no scaling action is active. If the desired capacity is 3 and an instance terminates, the ASG launches a replacement to return to 3. The desired capacity must always be between minimum and maximum (inclusive).

---

**Q2. When should you use ELB health checks vs. EC2 health checks for an ASG?**

Use ELB health checks whenever the ASG is attached to a load balancer. EC2 health checks only detect instance failures at the hypervisor level. If the application process crashes or returns HTTP 500 errors, the EC2 health check still passes. ELB health checks use the load balancer's own health check result, so the ASG replaces the instance when the application is unhealthy. Use EC2 health checks only for ASGs not behind a load balancer (worker pools).

---

**Q3. What is an instance refresh, and when would you use it?**

An instance refresh is a rolling update of ASG instances to the latest launch template version. The ASG replaces instances one at a time (or in batches), waiting for new instances to pass health checks before replacing the next batch. Use it when you update the AMI (new OS patches), change user data (new application version), or modify instance type.

---

**Q4. What is the warm-up period, and what happens if it is set too short?**

The warm-up period is the time (in seconds) the ASG waits after launching a new instance before including that instance's metrics in scaling decisions. If too short, the ASG sees the new instance's high CPU (as the application starts) and may trigger another scale-out before the first new instance is ready. This causes runaway scaling.

---

**Q5. What does target-tracking scaling do differently from step scaling?**

Target-tracking scaling manages both scale-out and scale-in alarms automatically. You specify a target metric value (e.g., 60% CPU), and the ASG calculates how many instances to add or remove. Step scaling requires you to define thresholds and step sizes manually. Target tracking is simpler and self-adjusting; step scaling gives more control but requires more maintenance.

---

**Q6. What is a scale-in cooldown, and why should it be longer than the scale-out cooldown?**

A cooldown period is the time the ASG waits after a scaling action before allowing another. Scale in should be more conservative because: (1) you want new instances to stabilise before deciding to remove one; (2) if CPU drops briefly and you scale in, then load returns, you trigger another scale-out cycle (thrashing). A longer scale-in cooldown prevents premature removal.

---

**Q7. How does an ASG distribute instances across AZs?**

The ASG distributes instances evenly across all configured AZs by default. If the ASG has 2 instances and 2 AZs, it places 1 in each AZ. When increasing desired capacity by 2, it adds 1 to each AZ. If an AZ is unavailable, the ASG launches all instances in the available AZ until the unavailable AZ recovers, then rebalances.

---

**Q8. Why should you enforce IMDSv2 in the launch template?**

IMDSv2 requires a PUT request to get a session token before making metadata requests. This prevents SSRF attacks: an attacker cannot trick the application into exfiltrating IAM credentials via a simple GET to `http://169.254.169.254/`. With IMDSv1 (default), a single GET to the metadata endpoint is enough to steal IAM role credentials. Set `MetadataOptions.HttpTokens=required` in every launch template.
