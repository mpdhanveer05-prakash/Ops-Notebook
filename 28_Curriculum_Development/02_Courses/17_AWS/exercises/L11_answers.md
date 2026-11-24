# C17-L11 — EC2: instance types, launch templates and autoscaling: Knowledge Check Answers

**Q1:** What do the components of the instance type name `c6g.4xlarge` tell you?

**A1:** `c` = Compute optimized family (high CPU-to-RAM ratio). `6` = 6th generation (newer silicon, better price-performance). `g` = Graviton (ARM-based AWS chip, typically 10–20% cheaper than x86 at same performance). `4xlarge` = 4 × large = 16 vCPU, 32 GB RAM (the multiplier doubles with each size step from large).

---

**Q2:** You want to run Brewbase on the cheapest possible compute for a production baseline that runs 24/7. Which pricing model should you use?

**A2:** 1-year or 3-year Reserved Instances (or Compute Savings Plans) provide the best discount (40–60%) for steady 24/7 workloads. Spot instances would be cheaper but are not suitable for production baselines because they can be interrupted. Savings Plans offer similar discounts to Reserved Instances but with more flexibility (apply to EC2, Fargate, and Lambda, and to any region).

---

**Q3:** What is a launch template and why is it preferred over manually specifying parameters each time?

**A3:** A launch template is a versioned EC2 configuration document containing AMI, instance type, security groups, IAM profile, user data, and other parameters. It is preferred because: (1) it ensures consistent configuration across all instances in an ASG; (2) it supports versioning so you can update and roll back configuration; (3) it supports Mixed Instances Policies and Spot; (4) launch configurations (the older alternative) are deprecated. Auto Scaling Groups require a launch template or configuration; launch templates are the modern standard.

---

**Q4:** An ASG has min=1, max=10, desired=3. A target tracking policy targets 70% CPU. Load increases and all 3 instances are at 90% CPU. What does the ASG do?

**A4:** The ASG launches additional instances to bring CPU utilization down to 70%. It calculates the number of instances needed: if 3 instances at 90% CPU need to become 70%, it needs approximately 3 × (90/70) ≈ 3.9 → 4 instances. The ASG launches 1 new instance (bringing total to 4) and monitors the effect. If CPU is still above 70% after the scale-out cooldown, it may launch another. This continues until CPU is at or below the target, or until max=10 is reached.

---

**Q5:** What is the 2-minute notice, and which workloads must handle it?

**A5:** When AWS reclaims a Spot instance, it sends a termination notice 2 minutes before the instance is stopped. The notice is available via EC2 instance metadata (`/latest/meta-data/spot/termination-time`) and as an EventBridge event. Workloads that must handle it: any stateful or long-running Spot jobs (batch processors, data pipelines). Stateless workloads (web servers behind an ALB) handle it automatically via connection draining. Workloads that cannot handle it should NOT use Spot: databases, session stores, or anything without checkpoint/retry logic.

---

**Q6:** What is the difference between desired capacity, minimum capacity, and maximum capacity in an ASG?

**A6:** Minimum capacity: the ASG will never go below this number of instances, even if scaling policies suggest scaling to 0. Maximum capacity: the hard ceiling; the ASG will never launch more than this number, even if CPU is at 100%. Desired capacity: the current target number of instances; the ASG launches or terminates to reach this number. Scaling policies and scheduled actions change desired capacity (within the min/max bounds). Manually setting desired capacity overrides what scaling policies have set.

---

**Q7:** You update the AMI in a launch template to version 2. Do existing instances in the ASG use the new AMI immediately?

**A7:** No. Existing running instances are not affected by launch template updates. The new AMI only applies to instances launched after the update. To roll out the new AMI to the entire fleet, you must perform an instance refresh (`aws autoscaling start-instance-refresh`) or manually terminate and replace instances. Instance refresh performs a rolling replacement with configurable health check grace periods.

---

**Q8:** A Savings Plan covers 70% of your Brewbase compute spend (EC2 and Fargate). What happens to the remaining 30%?

**A8:** The remaining 30% is charged at on-demand rates. Savings Plans provide a commitment ($/hr) that is applied to EC2, Fargate, and Lambda usage in the order: EC2 first (highest discount), then Fargate, then Lambda. Any usage above the commitment amount is charged on-demand. To fully cover compute spend, you would need to increase the Savings Plan commitment to cover 100% of the baseline; burst capacity above the commitment is charged on-demand.
