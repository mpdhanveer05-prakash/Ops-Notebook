# C17-L07 — Egress options: NAT Gateway, VPC Endpoints and PrivateLink: Knowledge Check Hints

**Q1 hint:** You need a private path to S3 that does not touch the NAT Gateway. Which endpoint type adds a route to your existing route table, and what service is it free for?

**Q2 hint:** Interface endpoints use private DNS to resolve service hostnames to private IPs. What three things must all be enabled for private DNS to work correctly?

**Q3 hint:** SSM Session Manager uses three API services. The main SSM API is one — what are the other two, and which endpoint type do all three use?

**Q4 hint:** AWS Gateway Endpoints do not charge per hour or per GB. What is the billing model for Gateway Endpoints vs Interface Endpoints?

**Q5 hint:** PrivateLink is a private backbone technology. Does it require an Internet Gateway, NAT Gateway, or VPC peering for the consumer to reach the producer service?

**Q6 hint:** An endpoint policy is a resource policy on the endpoint itself. What action does it block when a principal tries to access an S3 bucket outside the allowed pattern?

**Q7 hint:** Think about what each endpoint type adds to your VPC: does it add IP addresses and ENIs, or does it only change route table entries?

**Q8 hint:** VPC peering requires non-overlapping CIDRs. What networking requirement does PrivateLink remove, and what access scope does it provide compared to peering?
