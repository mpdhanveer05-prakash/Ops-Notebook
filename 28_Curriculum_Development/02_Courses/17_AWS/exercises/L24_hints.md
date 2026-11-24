# L24 Knowledge Check — Hints

**C17-L24 — Cost management and billing**

---

**Q1.** Both are commitment-based discounts. The key difference is flexibility: one applies to any compute (EC2 + Fargate + Lambda in any region/family), the other is locked to a specific instance family and region. Which one would still apply if you migrate from EC2 to Fargate?

**Q2.** You apply tags to resources every day. But Cost Explorer has a separate activation step in the billing console. What happens in Cost Explorer if you skip that step?

**Q3.** Think of a service that runs automated checks across your account. It has categories: cost optimisation, security, fault tolerance, performance, service limits. Which one? What specific checks does the cost category run?

**Q4.** $0.01/GB each direction sounds small. At 100 GB/day cross-AZ, what does that cost per month? What drives cross-AZ traffic beyond just EC2-to-EC2?

**Q5.** Cost Explorer looks at CloudWatch CPU metrics over 14 days. If a `m5.xlarge` averages 15% CPU, what would Cost Explorer suggest? Does it consider memory utilisation by default?

**Q6.** Both actual and forecast alerts exist for a reason. If you only set an actual alert at 80%, when does it fire relative to month end? What would a forecast alert tell you that the actual alert does not?

**Q7.** The CUR is raw data at resource level (every AWS charge per resource per hour). Cost Explorer is a UI that shows aggregated data. Which would you use to find out exactly which S3 bucket is costing $50/month?

**Q8.** A lifecycle rule moves objects after a fixed number of days. Intelligent-Tiering monitors access and moves them based on actual use. Which is simpler to set up? Which saves more money for unpredictable access patterns?
