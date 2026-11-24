# C17-L11 — EC2: instance types, launch templates and autoscaling: Knowledge Check Hints

**Q1 hint:** Break the name into four parts: family letter(s), generation number, processor variant letter(s), and size. What does each part tell you about the instance's hardware profile?

**Q2 hint:** Which pricing model gives the biggest discount for committed, predictable usage? Which model is not suitable for production because it can be terminated without notice?

**Q3 hint:** A launch template is reused every time the ASG launches an instance. What happens to consistency and versioning if each launch is configured manually instead?

**Q4 hint:** Target tracking calculates required capacity using the formula: needed_instances = current_instances × (current_metric / target). Round up to the nearest integer.

**Q5 hint:** AWS sends Spot interruption notices 2 minutes before termination. What application behaviors are compatible with 2-minute warnings, and what behaviors are not?

**Q6 hint:** Think of min, desired, and max as a range with a current position. Scaling policies move desired within that range. What is the hard floor and ceiling?

**Q7 hint:** Launch template updates only affect future launches. What specific ASG operation forces existing instances to be replaced with the new template version?

**Q8 hint:** Savings Plans apply a discounted rate to actual usage up to the commitment amount. What rate applies to usage above that commitment?
