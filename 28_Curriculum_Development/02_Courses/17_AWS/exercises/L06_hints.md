# C17-L06 — VPC fundamentals: subnets, route tables and gateways: Knowledge Check Hints

**Q1 hint:** Look at the target of the `0.0.0.0/0` route. Does it start with `igw-` or `nat-`? Each prefix has a specific meaning for the subnet's access pattern.

**Q2 hint:** Count the reserved addresses: AWS takes 5 from every subnet (first four and last). Start with the total for a /24 and subtract.

**Q3 hint:** "Stateful" means the firewall tracks connection state. If inbound traffic is allowed, what does the firewall automatically allow for the same connection?

**Q4 hint:** NACLs evaluate rules in number order and stop at the first match. Which rule number is lower: 90 or 100?

**Q5 hint:** Each NAT Gateway needs exactly one Elastic IP, and each AZ should have its own NAT Gateway. How many AZs are in the question?

**Q6 hint:** If a NAT Gateway is in AZ-a, only the route tables that reference that NAT Gateway are affected by an AZ-a failure. How many route tables point to a single NAT Gateway in a VPC with one NAT Gateway total?

**Q7 hint:** AWS security group source rules accept either a CIDR range OR a security group ID. What advantage does using a security group ID give you over using an IP range?

**Q8 hint:** Think about defence in depth. If a database's configuration accidentally exposes port 5432, what network-level protection prevents it from being reachable from the internet when there is no `0.0.0.0/0` route?
