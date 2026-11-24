# L24 Knowledge Check — Answers

**C17-L24 — Cost management and billing**

---

**Q1. What is the difference between a Compute Savings Plan and an EC2 Instance Savings Plan?**

A Compute Savings Plan applies to any EC2 instance (any family, region, OS), Fargate, and Lambda — the most flexible option, up to 66% discount. An EC2 Instance Savings Plan applies to a specific instance family in a specific region, but allows any size/AZ/OS within that family, offering up to 72% discount in exchange for less flexibility.

---

**Q2. What are Cost Allocation Tags, and why must you activate them in the billing console?**

Cost Allocation Tags are resource tags explicitly activated in the billing console (Billing → Cost Allocation Tags). Once activated, the tag key appears as a filter dimension in Cost Explorer. Without activation, the tags exist on the resource but are not surfaced in billing reports. Activation takes up to 24 hours and must be done once per tag key per account.

---

**Q3. What AWS service identifies idle EC2 instances and underutilised EBS volumes?**

AWS Trusted Advisor (Cost Optimisation category) identifies: idle EC2 instances (CPU < 10% for 14 days), underutilised EBS volumes (< 1 IOPS/day for 7 days), low-utilisation RDS instances (CPU < 5% for 14 days), unassociated Elastic IPs, and idle NAT Gateways.

---

**Q4. Why are cross-AZ data transfer costs often larger than expected?**

AWS charges $0.01/GB in each direction between AZs. This applies not just to EC2-to-EC2 traffic but also to: EC2 to RDS in a different AZ, EC2 to an Interface VPC endpoint in a different AZ, EC2 to NAT Gateway in a different AZ, and EC2 to ElastiCache cluster nodes in a different AZ. High-throughput applications accumulate significant cross-AZ transfer costs.

---

**Q5. What is AWS Cost Explorer's rightsizing recommendation, and what metric does it use?**

Rightsizing recommendations identify EC2 instances where average CloudWatch CPU utilisation over 14 days is below a threshold and suggest a smaller instance type. It shows monthly savings and projected utilisation on the smaller instance. It does not consider memory utilisation by default (requires CloudWatch Agent for memory-based rightsizing).

---

**Q6. How do AWS Budgets forecast alerts differ from actual spend alerts?**

Actual alerts fire when cumulative spend crosses the threshold (e.g., $160 of $200 spent). Forecast alerts fire when AWS projects, based on current pace, that total monthly spend will exceed the threshold — even if actual is lower. Forecast alerts give you time to investigate and reduce spend before exceeding the budget.

---

**Q7. What is the CUR, and how does it differ from Cost Explorer?**

The Cost and Usage Report (CUR) exports hourly, resource-level cost data (every charge, every ARN, every tag) to S3 in gzip CSV. It is the most granular billing data available, queryable with Athena for custom analysis and third-party tools. Cost Explorer is a managed visualisation tool using aggregated data — better for quick overviews, Savings Plans recommendations, and rightsizing; CUR is better for resource-level and team-level analysis.

---

**Q8. What is S3 Intelligent-Tiering, and when should you use it?**

S3 Intelligent-Tiering automatically moves objects between storage classes (Frequent Access, Infrequent Access, Archive Instant Access) based on actual access patterns, with no retrieval fee. It charges a small monthly monitoring fee. Use Intelligent-Tiering when access patterns are unpredictable. Use manual lifecycle rules when access patterns are predictable (e.g., logs never accessed after 30 days) to minimise per-object monitoring costs.
