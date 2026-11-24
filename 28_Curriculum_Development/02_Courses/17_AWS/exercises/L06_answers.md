# C17-L06 — VPC fundamentals: subnets, route tables and gateways: Knowledge Check Answers

**Q1:** A subnet has a route to `0.0.0.0/0 → nat-0abc123`. Is it a public or private subnet? How can you tell?

**A1:** It is a private subnet. A public subnet routes `0.0.0.0/0` to an Internet Gateway (`igw-xxx`). A route to a NAT Gateway (`nat-xxx`) means the subnet is private — traffic can go out through the NAT Gateway, but the internet cannot initiate connections inbound.

---

**Q2:** You create a VPC with CIDR `10.0.0.0/16` and a subnet with CIDR `10.0.1.0/24`. How many IPs are usable in the subnet?

**A2:** 251 usable IPs. A `/24` subnet contains 256 addresses. AWS reserves 5: the network address (10.0.1.0), the VPC router (10.0.1.1), the DNS server (10.0.1.2), reserved for future use (10.0.1.3), and the broadcast address (10.0.1.255). 256 − 5 = 251.

---

**Q3:** You add an inbound allow rule for port 443 in a security group. Do you need an outbound rule for the return traffic?

**A3:** No. Security groups are stateful — return traffic for allowed inbound connections is automatically permitted without an explicit outbound rule. This is the key difference from NACLs, which are stateless and require explicit outbound rules for return traffic.

---

**Q4:** Your NACL has these inbound rules: Rule 90: Deny all from 203.0.113.0/24; Rule 100: Allow all from 0.0.0.0/0. A packet arrives from 203.0.113.5. Is it allowed or denied?

**A4:** Denied. NACLs are evaluated in ascending rule number order. Rule 90 (Deny) is evaluated before Rule 100 (Allow). Since 203.0.113.5 matches Rule 90, the packet is denied before Rule 100 is reached.

---

**Q5:** What is the minimum number of Elastic IPs needed for a highly available Brewbase VPC with two AZs, each with its own NAT Gateway?

**A5:** Two. Each NAT Gateway requires one Elastic IP. With one NAT Gateway per AZ (best practice for HA), you need two Elastic IPs. Elastic IPs are free when associated with a running NAT Gateway or EC2 instance; they cost $0.005/hour when unattached.

---

**Q6:** What happens to internet connectivity for private subnet resources if the NAT Gateway's AZ becomes unavailable?

**A6:** All private subnet resources whose route table points to that NAT Gateway lose outbound internet access. If you have one NAT Gateway for the whole VPC, all private subnets lose internet. If you have one NAT Gateway per AZ (best practice), only the resources in that AZ's private subnets lose internet — the other AZ continues normally.

---

**Q7:** A security group allows inbound port 5432 (PostgreSQL) from the application security group SG-APP. Is `0.0.0.0/0` referenced? Why not?

**A7:** No. Security group rules can reference other security groups (not just IP ranges) as the source. By specifying SG-APP as the source, only ENIs (EC2 instances, ECS tasks) with SG-APP attached can connect on port 5432 — regardless of their IP addresses. This is more secure than IP-range rules because it tracks identity (which security group), not just network location.

---

**Q8:** Why should data subnets have no route to `0.0.0.0/0`?

**A8:** Data subnets host databases (RDS, Valkey) that should never initiate or accept internet connections. Having no `0.0.0.0/0` route means even if a database is misconfigured to listen on a public endpoint, it has no network path to reach the internet. This is a defence-in-depth measure: network isolation as a backstop to access control.
