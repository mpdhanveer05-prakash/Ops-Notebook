# L20 Knowledge Check — Hints

**C17-L20 — Auto Scaling Groups and launch templates**

---

**Q1.** One is a floor (never go below); the other is a target (aim for this number right now). Both must be between minimum and maximum.

**Q2.** Think about what EC2 health checks actually check: is the instance running? What do ELB health checks check instead? Which one knows if the application inside the instance is working?

**Q3.** An instance refresh does to ASG instances what `kubectl rollout restart` does to pods — replaces them one at a time. When would you need to roll out a change to all existing instances?

**Q4.** A new instance's CPU is high as it starts up and warms its cache. If the scaling system sees that high CPU, what will it do? The warm-up period hides the new instance's metrics until it has settled.

**Q5.** Target tracking: you say what you want the CPU to be, and AWS figures out how many instances to add or remove. Step scaling: you say "if CPU is X, do Y." Which requires more configuration?

**Q6.** Imagine CPU drops from 80% to 40% briefly (a 1-minute quiet period). Without a long scale-in cooldown, the ASG removes an instance, then CPU jumps back to 80%, so it adds one back. This cycle repeats — it is called thrashing.

**Q7.** The ASG has a list of subnets (one per AZ). It distributes instances across those subnets as evenly as possible. What happens if one of the AZs goes down and the ASG needs to maintain the minimum?

**Q8.** IMDSv2 is a two-step process: (1) get a token with a PUT request, (2) use the token in the GET request. Why does requiring a session token protect against SSRF? What can an attacker do with IMDSv1 that they cannot do with IMDSv2?
